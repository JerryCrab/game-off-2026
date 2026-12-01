extends SceneTree

const MAIN := preload("res://scenes/main.tscn")
const MELEE := preload("res://scenes/melee_enemy.tscn")
const RANGED := preload("res://scenes/ranged_enemy.tscn")

var _round: Node2D
var _player: ShooterPlayer
var _arena: ShooterArena
var _enemies: Node2D
var _shots: Node2D
var _timer: Timer
var _mouse_position: Vector2
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(_timeout)
	var result := change_scene_to_packed(MAIN)
	if result != OK:
		push_error("Could not load the main scene")
		quit(1)
		return
	await scene_changed
	_bind_round()
	_test_color_matrix()
	await _test_player()
	await _restart_round()
	await _test_crowd_push()
	await _restart_round()
	await _test_melee_enemy()
	await _restart_round()
	await _test_ranged_enemy_and_spawns()
	await _restart_round()
	await _test_pause_tuning()
	await _test_pause_spawn_settings()
	await _test_enemy_colors()
	await _test_color_combat()
	await _restart_round()
	_check(_player.tuning.player_shot_damage == 0.75,
		"Restart resets color while keeping the round's combat tuning")
	await _test_colored_loot()
	print("Combat smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _timeout() -> void:
	push_error("Combat smoke tests did not finish")
	quit(1)


func _bind_round() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_arena = _round.get_node("World/Arena")
	_enemies = _round.get_node("World/Enemies")
	_shots = _round.get_node("World/Projectiles")
	_timer = _round.get_node("World/SpawnTimer")


func _test_color_matrix() -> void:
	var hues := [ShooterColor.Hue.WHITE, ShooterColor.Hue.RED,
		ShooterColor.Hue.GREEN, ShooterColor.Hue.BLUE]
	var expected := [
		[20, 20, 20, 20],
		[20, 10, 40, 0],
		[20, 0, 10, 40],
		[20, 40, 0, 10],
	]
	for attack: ShooterColor.Hue in hues:
		for target: ShooterColor.Hue in hues:
			_check(ShooterColor.damage(20, attack, target) == expected[attack][target],
				"Damage matrix for %s against %s" % [attack, target])
	var red := ShooterColor.Hue.RED
	_check(ShooterColor.damage(15, red, red) == 8 and ShooterColor.damage(1, red, red) == 1,
		"Same-color damage rounds positive halves up")
	_check(ShooterColor.damage(15, ShooterColor.Hue.GREEN, red) == 0,
		"An inverse matchup stays at zero after rounding")


func _test_player() -> void:
	_timer.stop()
	var start := _player.position
	_aim(Vector2(900, 354))
	_set_key(KEY_D, true)
	await _ticks(12)
	_set_key(KEY_D, false)
	var straight := _player.position.distance_to(start)
	_check(_player.position.x > start.x and _player.facing.dot(Vector2.RIGHT) > 0.95,
		"D moves the player right while the mouse controls aim")
	_player.position = start
	_set_key(KEY_D, true)
	_set_key(KEY_W, true)
	await _ticks(12)
	_set_key(KEY_D, false)
	_set_key(KEY_W, false)
	var diagonal := _player.position - start
	_check(diagonal.x > 0.0 and diagonal.y < 0.0 and absf(diagonal.length() - straight) < 0.3,
		"Diagonal and straight movement cover the same distance")

	_player.position = Vector2(62, 354)
	_set_key(KEY_A, true)
	await _ticks(30)
	_set_key(KEY_A, false)
	_check(_player.position.x >= ShooterArena.FIELD.position.x + ShooterArena.BODY_RADIUS - 0.2,
		"Left boundary blocks the player")

	_player.position = Vector2(210, 225)
	_set_key(KEY_D, true)
	await _ticks(30)
	_set_key(KEY_D, false)
	_check(_player.position.x < 229.0, "An obstacle blocks player movement")
	_player.position = Vector2(300, 184)
	var covered := _fixture(MELEE, Vector2(300, 270))
	_aim(covered.position)
	await _ticks(2)
	await _click(MOUSE_BUTTON_LEFT)
	await _ticks(15)
	_check(covered.health == covered.max_health and _shots.get_child_count() == 0,
		"A wall absorbs a player shot")
	var reach: float = _player.melee_range
	_player.melee_range = 110.0
	await _click(MOUSE_BUTTON_RIGHT)
	_check(covered.health == covered.max_health, "A wall blocks melee even when in reach")
	_player.melee_range = reach
	covered.queue_free()

	_player.position = Vector2(420, 365)
	var close := _fixture(MELEE, Vector2(477, 365))
	var far := _fixture(MELEE, Vector2(604, 365))
	var behind := _fixture(MELEE, Vector2(366, 365))
	var ranged_only := _fixture(MELEE, Vector2(510, 407))
	_aim(far.position)
	await _ticks(31)
	await _click(MOUSE_BUTTON_RIGHT)
	await _ticks(11)
	_check(close.health == close.max_health - _player.melee_damage,
		"One swing applies exactly one hit to its nearby target")
	_check(far.health == far.max_health and behind.health == behind.max_health,
		"Melee excludes distant targets and targets behind the player")
	await _click(MOUSE_BUTTON_LEFT)
	await _ticks(11)
	_check(not is_instance_valid(close), "A left-click shot kills and removes a wounded enemy")
	_check(far.health == far.max_health, "A projectile disappears at the first target")
	ranged_only.position = Vector2(584, 407)
	_aim(ranged_only.position)
	await _ticks(13)
	await _click(MOUSE_BUTTON_LEFT)
	await _ticks(16)
	_check(ranged_only.health == ranged_only.max_health - _player.shot_damage,
		"A shot reaches targets beyond melee range")
	print("Round 1: movement, cover, melee reach and projectile hits")


func _test_crowd_push() -> void:
	_timer.stop()
	var start := Vector2(460, 385)
	var gap := ShooterArena.BODY_RADIUS * 2.0 + 0.2
	_player.position = start
	var front := _fixture(MELEE, start + Vector2(gap, 0))
	var middle := _fixture(RANGED, start + Vector2(gap * 2.0, 0))
	var last := _fixture(MELEE, start + Vector2(gap * 3.0, 0))
	var above := _fixture(MELEE, start + Vector2(0, -gap))
	var below := _fixture(MELEE, start + Vector2(0, gap))
	var behind := _fixture(MELEE, start + Vector2(-gap, 0))
	await _ticks(3)
	_check(front.position.is_equal_approx(start + Vector2(gap, 0)),
		"A stationary player does not shove enemies")
	_set_key(KEY_D, true)
	await _ticks(30)
	_set_key(KEY_D, false)
	_check(_player.position.x > start.x + 48.0,
		"A surrounded player can move through a path blocked by a chain of enemies")
	_check(front.position.x > start.x + gap + 44.0
		and middle.position.x > start.x + gap * 2.0 + 44.0
		and last.position.x > start.x + gap * 3.0 + 44.0,
		"Both melee and ranged enemies yield in a packed chain")
	_check(above.position.is_equal_approx(start + Vector2(0, -gap))
		and below.position.is_equal_approx(start + Vector2(0, gap))
		and behind.position.is_equal_approx(start + Vector2(-gap, 0)),
		"The player only pushes the enemies obstructing movement")
	for enemy in [front, middle, last, above, below, behind]:
		enemy.queue_free()
	await _ticks(2)

	var wall_x := ShooterArena.FIELD.end.x - ShooterArena.BODY_RADIUS
	_player.position = Vector2(wall_x - gap - 5.0, 410)
	var at_wall := _fixture(MELEE, Vector2(wall_x - 5.0, 410))
	await _ticks(2)
	_set_key(KEY_D, true)
	await _ticks(16)
	_set_key(KEY_D, false)
	_check(at_wall.position.x > wall_x - 2.0 and at_wall.position.x <= wall_x + 0.2
		and _player.position.x <= wall_x - gap + 0.4, "Pushing stops at the wall without interpenetration")
	_set_key(KEY_W, true)
	await _ticks(16)
	_set_key(KEY_W, false)
	_check(_player.position.y < 360.0, "A wall-pinned enemy does not prevent sideways escape")
	at_wall.queue_free()
	await _ticks(2)

	_player.position = start
	_player.pigment_experiment = true
	_player.apply_experiment_settings(ShooterExperimentSettings.new(), true)
	var chasing: Array[ShooterEnemy] = []
	for direction: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2.LEFT]:
		var enemy := _fixture(MELEE, start + direction * gap)
		enemy.attack_range = 0.0
		enemy.set_physics_process(true)
		chasing.append(enemy)
	await _ticks(3)
	_set_key(KEY_D, true)
	await _ticks(36)
	_set_key(KEY_D, false)
	_check(_player.position.x > start.x + 65.0 and chasing[0].position.x > start.x + gap + 55.0,
		"With inertial movement the player can still escape actively pushing enemies")



func _test_melee_enemy() -> void:
	_timer.stop()
	_player.position = Vector2(321, 287)
	var melee := _fixture(MELEE, Vector2(321, 167))
	melee.set_physics_process(true)
	await _ticks(160)
	_check(_player.health < _player.max_health,
		"A melee enemy routes around an obstacle and lands an attack")
	var health_bar: ProgressBar = _round.get_node("HUD/Status/HealthBar")
	var health_text: Label = _round.get_node("HUD/Status/HealthText")
	_check(health_bar.value == _player.health and health_text.text.contains(str(roundi(_player.health))),
		"The player HUD matches health after an enemy hit")
	print("Round 2: melee pathfinding, windup and player health")


func _test_ranged_enemy_and_spawns() -> void:
	_timer.stop()
	_round.set("spawn_safe_distance", 2000.0)
	_round.call("_try_spawn")
	_check(_enemies.get_child_count() == 0, "An empty candidate list skips the spawn")
	_round.set("spawn_safe_distance", 240.0)
	await _test_spawn_timer()
	_timer.stop()
	for enemy in _enemies.get_children():
		enemy.queue_free()
	for shot in _shots.get_children():
		shot.queue_free()
	await _ticks(2)

	_round.set("max_enemies", 2)
	var observed: Array[int] = []
	for mode in [1, 2, 0]:
		_round.set("spawn_mode", mode)
		_round.call("_try_spawn")
		await _ticks(1)
		if mode != 0 and _enemies.get_child_count() == mode:
			var enemy := _enemies.get_child(mode - 1) as ShooterEnemy
			observed.append(enemy.kind)
			_check(enemy.position.distance_to(_player.position) >= 240.0,
				"Enemy spawns outside the initial safety radius")
	_check(observed == [ShooterEnemy.Kind.MELEE, ShooterEnemy.Kind.RANGED],
		"Both enemy kinds can spawn in their isolated observation modes")
	_check(_enemies.get_child_count() == 2, "A full round refuses additional spawns")
	_timer.stop()
	for enemy in _enemies.get_children():
		enemy.queue_free()
	await _ticks(2)

	_player.position = Vector2(690, 364)
	var ranged := _fixture(RANGED, Vector2(690, 147))
	ranged.move_speed = 0.0
	ranged.set_physics_process(true)
	await _ticks(60)
	_check(_shots.get_child_count() == 0 and _player.health == _player.max_health,
		"A ranged enemy does not shoot through an obstacle")

	_player.position = Vector2(512, 357)
	ranged.position = Vector2(512, 157)
	await _ticks(34)
	_check(_shots.get_child_count() == 1, "A clear aim produces an enemy projectile after windup")
	_set_key(KEY_D, true)
	await _ticks(33)
	_set_key(KEY_D, false)
	_check(_player.health == _player.max_health, "Moving sideways dodges a committed shot")
	_player.position = Vector2(512, 357)
	await _ticks(125)
	_check(_player.health < _player.max_health, "An enemy bullet hits a stationary player")
	print("Round 3: spawn rules, cover, ranged windup and dodging")


func _test_spawn_timer() -> void:
	_round.set("max_enemies", ShooterArena.SPAWN_POINTS.size() + 1)
	for point in ShooterArena.SPAWN_POINTS:
		_fixture(MELEE, point)
	await _ticks(2)
	_round.call("_try_spawn")
	_check(_enemies.get_child_count() == ShooterArena.SPAWN_POINTS.size(),
		"Occupied spawn points reject overlapping enemies")
	for enemy in _enemies.get_children():
		enemy.queue_free()
	await _ticks(2)

	var rng: RandomNumberGenerator = _round.get("_rng")
	rng.seed = 20261122
	_round.set("spawn_interval", 0.15)
	_timer.start(0.1)
	await _ticks(45)
	var kinds: Dictionary = {}
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		kinds[enemy.kind] = true
	_check(_enemies.get_child_count() >= 4 and kinds.size() == 2,
		"The physics timer spawns both kinds in seeded mixed mode")
	_round.set("spawn_interval", 2.0)


func _fixture(scene: PackedScene, at: Vector2) -> ShooterEnemy:
	var enemy := scene.instantiate() as ShooterEnemy
	enemy.position = at
	enemy.target = _player
	enemy.arena = _arena
	enemy.tuning = _player.tuning
	enemy.died.connect(enemy.queue_free)
	enemy.projectile_requested.connect(Callable(_round, "_spawn_projectile"))
	_enemies.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _test_pause_tuning() -> void:
	_player.position = Vector2(420, 365)
	var enemy := _fixture(MELEE, Vector2(520, 365))
	enemy.take_damage(4)
	_player.projectile_requested.emit(Vector2(900, 300), Vector2.DOWN, true,
		_player.shot_damage, _player.combat_color)
	var old_shot := _shots.get_child(0) as ShooterProjectile
	await _press_key(KEY_ESCAPE)
	var menu := _pause_menu()
	_check(paused and menu.visible and not _player.can_process(),
		"Escape pauses the arena and shows the menu")
	var old_position := old_shot.position
	var player_position := _player.position
	var time_left := _timer.time_left
	_set_key(KEY_D, true)
	Input.action_press("shoot")
	await _ticks(75)
	_set_key(KEY_D, false)
	_check(_player.position == player_position and old_shot.position == old_position
		and is_equal_approx(_timer.time_left, time_left) and _enemies.get_child_count() == 1,
		"Pause freezes movement, projectiles and spawning")

	_tuning_input(&"enemy_move_speed").value = 1.5
	_tuning_input(&"enemy_attack_speed").value = 2.0
	_tuning_input(&"enemy_health").value = 2.0
	_tuning_input(&"enemy_damage").value = 1.5
	_tuning_input(&"player_melee_damage").value = 1.5
	var shot_input := _tuning_input(&"player_shot_damage").get_line_edit()
	shot_input.grab_focus()
	shot_input.edit()
	await _ticks(2)
	shot_input.text = "2.50"
	_check(enemy.max_health == 55 and _player.tuning.player_shot_damage == 1.0,
		"Pending changes leave the paused round unchanged")
	await _press_key(KEY_ESCAPE)
	_check(_timer.time_left < time_left, "The spawn timer advances after resuming")
	_timer.stop()
	_check(not paused and not menu.visible and _player.can_process(), "Escape resumes the round")
	_check(enemy.health == 102 and enemy.max_health == 110,
		"Existing enemies keep their health ratio when maximum health changes")
	_check(old_shot.damage == _player.shot_damage and _shots.get_child_count() == 1,
		"Existing shots keep their damage and a held menu click does not shoot on resume")
	Input.action_release("shoot")
	old_shot.queue_free()

	_aim(enemy.position)
	await _ticks(2)
	await _click(MOUSE_BUTTON_LEFT)
	await _ticks(12)
	_check(enemy.health == 47, "The pending shot multiplier applies without pressing Enter")
	enemy.position = Vector2(477, 365)
	await _ticks(3)
	await _click(MOUSE_BUTTON_RIGHT)
	_check(not is_instance_valid(enemy), "The adjusted melee damage kills the remaining enemy")

	_round.set("spawn_mode", 1)
	_round.call("_try_spawn")
	_timer.stop()
	var spawned := _enemies.get_child(0) as ShooterEnemy
	_check(spawned.health == 110 and spawned.max_health == 110,
		"A newly spawned enemy uses the adjusted maximum health")
	await _ticks(3)
	_check(is_equal_approx(spawned.velocity.length(), spawned.move_speed * 1.5),
		"Enemy movement uses the adjusted speed")
	spawned.position = _player.position + Vector2(39.0, 0.0)
	await _ticks(12)
	_check(_player.health == _player.max_health - 23,
		"Enemy windup is faster and its attack uses the adjusted damage")

	await _restart_round()
	await _press_key(KEY_ESCAPE)
	_check(_tuning_input(&"enemy_health").value == 2.0
		and _tuning_input(&"player_shot_damage").value == 2.5,
		"Restart keeps the selected test parameters")
	var reset: Button = _pause_menu().get_node("%Reset")
	reset.pressed.emit()
	for field: StringName in ShooterPauseMenu.FIELDS:
		_check(_tuning_input(field).value == 1.0, "Reset restores %s to 1×" % field)
	await _press_key(KEY_ENTER)
	_check(not paused and not _pause_menu().visible and _player.tuning.enemy_health == 1.0,
		"The focused Continue button applies defaults and resumes")
	print("Pause menu: freeze, live tuning, restart persistence and reset")


func _pause_menu() -> ShooterPauseMenu:
	return _round.get_node("HUD/PauseMenu")


func _test_pause_spawn_settings() -> void:
	await _press_key(KEY_ESCAPE)
	var interval: SpinBox = _pause_menu().get_node("%SpawnInterval")
	var limit: SpinBox = _pause_menu().get_node("%SpawnLimit")
	var mode: OptionButton = _pause_menu().get_node("%SpawnMode")
	_check(interval.value == 2.0 and limit.value == 8.0
		and mode.get_selected_id() == ShooterTuning.SpawnMode.MIXED,
		"The menu starts with the scene's spawn defaults")
	mode.show_popup()
	await _ticks(2)
	_check(mode.get_popup().visible, "The spawn dropdown opens while paused")
	await _press_key(KEY_ESCAPE)
	_check(paused and not mode.get_popup().visible, "Escape closes only the open dropdown")

	interval.value = 0.2
	limit.value = 3
	mode.select(mode.get_item_index(ShooterTuning.SpawnMode.MELEE_ONLY))
	_check(_round.get("spawn_interval") == 2.0 and _round.get("max_enemies") == 8,
		"Spawn settings are pending until the round resumes")
	await _press_key(KEY_ESCAPE)
	_check(_timer.time_left > 0.0 and _timer.time_left <= 0.2 and _enemies.get_child_count() == 0,
		"Changing the interval starts a new countdown with the chosen duration")
	await _ticks(47)
	_check(_enemies.get_child_count() == 3, "The chosen cap limits automatic spawns")
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		_check(enemy.kind == ShooterEnemy.Kind.MELEE, "Melee-only mode spawns melee enemies")

	await _press_key(KEY_ESCAPE)
	limit.value = 1
	mode.select(mode.get_item_index(ShooterTuning.SpawnMode.RANGED_ONLY))
	await _press_key(KEY_ESCAPE)
	await _ticks(16)
	_check(_enemies.get_child_count() == 3,
		"Changing type and lowering the cap preserve enemies already on the field")
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		enemy.take_damage(enemy.max_health)
	await _ticks(18)
	var ranged := _enemies.get_child(0) as ShooterEnemy if _enemies.get_child_count() == 1 else null
	_check(ranged != null and ranged.kind == ShooterEnemy.Kind.RANGED,
		"Ranged-only mode fills the freed slot with a ranged enemy")

	await _restart_round()
	await _press_key(KEY_ESCAPE)
	interval = _pause_menu().get_node("%SpawnInterval")
	limit = _pause_menu().get_node("%SpawnLimit")
	mode = _pause_menu().get_node("%SpawnMode")
	_check(is_equal_approx(interval.value, 0.2) and limit.value == 1.0
		and mode.get_selected_id() == ShooterTuning.SpawnMode.RANGED_ONLY,
		"Restart carries the interval, limit and mode into the new round")
	var reset: Button = _pause_menu().get_node("%Reset")
	reset.pressed.emit()
	_check(interval.value == 2.0 and limit.value == 8.0
		and mode.get_selected_id() == ShooterTuning.SpawnMode.MIXED,
		"Reset restores all three scene defaults")
	await _press_key(KEY_ESCAPE)
	_check(_round.get("spawn_interval") == 2.0 and _round.get("max_enemies") == 8
		and _round.get("spawn_mode") == ShooterTuning.SpawnMode.MIXED,
		"Resuming after reset restores mixed spawning and the original cadence and cap")
	print("Pause spawn settings: cadence, cap, types and round persistence")


func _tuning_input(field: StringName) -> SpinBox:
	return _pause_menu().get_node("%Fields").get_node(NodePath(field))


func _test_enemy_colors() -> void:
	_timer.stop()
	var rng: RandomNumberGenerator = _round.get("_rng")
	rng.seed = 20261122
	for mode: ShooterTuning.SpawnMode in [
		ShooterTuning.SpawnMode.MIXED, ShooterTuning.SpawnMode.MELEE_ONLY, ShooterTuning.SpawnMode.RANGED_ONLY
	]:
		_round.set("spawn_mode", mode)
		var melee_colors: Dictionary = {}
		var ranged_colors: Dictionary = {}
		for _sample in range(30):
			_round.call("_try_spawn")
			_timer.stop()
			var enemy := _enemies.get_child(0) as ShooterEnemy
			var seen := melee_colors if enemy.kind == ShooterEnemy.Kind.MELEE else ranged_colors
			seen[enemy.combat_color] = true
			enemy.queue_free()
			await _ticks(1)
		for hue: ShooterColor.Hue in [ShooterColor.Hue.RED, ShooterColor.Hue.GREEN, ShooterColor.Hue.BLUE]:
			_check(melee_colors.has(hue) == (mode != ShooterTuning.SpawnMode.RANGED_ONLY)
				and ranged_colors.has(hue) == (mode != ShooterTuning.SpawnMode.MELEE_ONLY),
				"Spawn mode %d supports the expected types for hue %d" % [mode, hue])
		_check(not melee_colors.has(ShooterColor.Hue.WHITE) and not ranged_colors.has(ShooterColor.Hue.WHITE),
			"Spawn mode %d never creates white enemies" % mode)
	_round.set("spawn_mode", ShooterTuning.SpawnMode.MIXED)


func _test_color_combat() -> void:
	var color_label: Label = _round.get_node("HUD/Status/PlayerColor")
	var outside := Vector2(420, 365)
	_check(_player.combat_color == ShooterColor.Hue.WHITE and color_label.text.ends_with(GameText.t("白")),
		"The player and HUD start white")
	for hue: ShooterColor.Hue in ShooterArena.COLOR_ZONES:
		var region: Rect2 = ShooterArena.COLOR_ZONES[hue]
		_player.position = Vector2(region.position.x - 24.0, region.get_center().y)
		_set_key(KEY_D, true)
		await _ticks(12)
		_set_key(KEY_D, false)
		_check(region.has_point(_player.position) and _player.combat_color == hue,
			"Walking into zone %d changes color without blocking movement" % hue)
		_check(color_label.text.ends_with(ShooterColor.LABELS[hue])
			and color_label.get_theme_color("font_color") == ShooterColor.PALETTE[hue],
			"The HUD updates to the color of zone %d" % hue)
		_player.position = outside
		await _ticks(2)
		_check(_player.combat_color == hue, "Leaving zone %d keeps its color" % hue)

	var blue_zone: Rect2 = ShooterArena.COLOR_ZONES[ShooterColor.Hue.BLUE]
	var zone_enemy := _fixture(RANGED, blue_zone.get_center())
	zone_enemy.combat_color = ShooterColor.Hue.RED
	zone_enemy.set_physics_process(true)
	await _ticks(2)
	_check(blue_zone.has_point(zone_enemy.position) and zone_enemy.combat_color == ShooterColor.Hue.RED,
		"Color zones leave enemies' colors unchanged")
	zone_enemy.queue_free()

	await _press_key(KEY_ESCAPE)
	_tuning_input(&"player_shot_damage").value = 0.75
	await _press_key(KEY_ESCAPE)
	await _enter_zone(ShooterColor.Hue.RED)
	var distant := _fixture(MELEE, Vector2(360, 283))
	distant.combat_color = ShooterColor.Hue.GREEN
	_aim(distant.position)
	await _click(MOUSE_BUTTON_LEFT)
	var shot := _shots.get_child(0) as ShooterProjectile
	_check(shot.combat_color == ShooterColor.Hue.RED, "A fired shot takes the player's color")
	await _enter_zone(ShooterColor.Hue.BLUE)
	_check(shot.combat_color == ShooterColor.Hue.RED, "An in-flight shot keeps its original color")
	await _ticks(20)
	_check(distant.health == distant.max_health - 34,
		"The red shot deals double tuned damage after the shooter turns blue")
	distant.queue_free()
	_player.position = outside
	var nearby := _fixture(MELEE, outside + Vector2(57, 0))
	nearby.combat_color = ShooterColor.Hue.GREEN
	_aim(nearby.position)
	await _ticks(2)
	await _click(MOUSE_BUTTON_LEFT)
	await _ticks(7)
	_check(nearby.health == nearby.max_health and _shots.get_child_count() == 0
		and nearby.immune_flash > 0.0,
		"An inverse projectile disappears and shows immunity without damage")
	await _click(MOUSE_BUTTON_RIGHT)
	_check(nearby.health == nearby.max_health, "Inverse melee also leaves enemy health unchanged")
	await _enter_zone(ShooterColor.Hue.RED)
	_player.position = outside
	await _ticks(31)
	await _click(MOUSE_BUTTON_RIGHT)
	_check(not is_instance_valid(nearby), "A favorable melee attack deals double damage")

	var melee := _fixture(MELEE, outside + Vector2(39, 0))
	melee.combat_color = ShooterColor.Hue.RED
	melee.set_physics_process(true)
	await _ticks(22)
	_check(_player.health == _player.max_health - 8,
		"A red melee enemy deals rounded half damage to the red player")
	melee.queue_free()

	_player.position = Vector2(blue_zone.position.x - 5.0, blue_zone.get_center().y)
	var ranged := _fixture(RANGED, Vector2(300, _player.position.y))
	ranged.combat_color = ShooterColor.Hue.GREEN
	ranged.set_physics_process(true)
	await _ticks(30)
	var enemy_shot := _shots.get_child(0) as ShooterProjectile
	_check(enemy_shot.combat_color == ShooterColor.Hue.GREEN,
		"A ranged enemy's projectile takes its color")
	_set_key(KEY_D, true)
	await _ticks(3)
	_set_key(KEY_D, false)
	await _ticks(35)
	_check(_player.combat_color == ShooterColor.Hue.BLUE and _player.health == _player.max_health - 8 - 24,
		"The green projectile uses the player's new blue color at impact")
	print("Color combat: all matchups, random colors, movement, melee and projectile snapshots")


func _enter_zone(hue: ShooterColor.Hue) -> void:
	var region: Rect2 = ShooterArena.COLOR_ZONES[hue]
	_player.position = region.get_center()
	await _ticks(2)


func _test_colored_loot() -> void:
	_player.tuning.drop_chance = 100
	_player.tuning.health_drop_share = 0
	_round.call("_try_spawn")
	_timer.stop()
	var enemy := _enemies.get_child(0) as ShooterEnemy
	var pickups: Node2D = _round.get_node("World/Pickups")
	enemy.combat_color = ShooterColor.Hue.RED
	enemy.receive_attack(enemy.max_health, ShooterColor.Hue.GREEN)
	_check(enemy.health == enemy.max_health and pickups.get_child_count() == 0,
		"An inverse color matchup does not create loot")
	enemy.receive_attack(ceili(enemy.max_health / 2.0), ShooterColor.Hue.BLUE)
	_check(enemy.health == 0 and pickups.get_child_count() == 1,
		"A favorable color kill creates a configured pickup")
	await _ticks(2)


func _press_key(key: Key) -> void:
	_set_key(key, true)
	await _ticks(1)
	_set_key(key, false)
	await _ticks(1)


func _restart_round() -> void:
	var previous := _round
	_check(_player.health > 0, "The round remains active until a lethal hit")
	_player.projectile_requested.emit(_player.global_position, Vector2.RIGHT, true, 1, _player.combat_color)
	var surviving_shot := _shots.get_child(-1) as ShooterProjectile
	var frozen_position := surviving_shot.position
	_player.take_damage(_player.max_health)
	await _ticks(8)
	var overlay: Control = _round.get_node("HUD/EndScreen")
	_check(overlay.visible and _timer.is_stopped() and not _shots.can_process(),
		"Death shows the restart overlay and freezes spawning and combat")
	_check(surviving_shot.position == frozen_position, "Projectiles stop moving on death")
	await _press_key(KEY_ESCAPE)
	_check(not paused and not _pause_menu().visible, "Escape leaves the death screen available")
	_set_key(KEY_R, true)
	await _ticks(3)
	_set_key(KEY_R, false)
	if current_scene == null or current_scene == previous:
		push_error("Restart key did not reload the scene")
		quit(1)
		return
	_bind_round()
	_check(_player.health == _player.max_health and _enemies.get_child_count() == 0
		and _shots.get_child_count() == 0 and _timer.time_left > 1.0,
		"R resets health, enemies, shots and the first spawn timer")
	var color_label: Label = _round.get_node("HUD/Status/PlayerColor")
	_check(_player.combat_color == ShooterColor.Hue.WHITE and color_label.text.ends_with(GameText.t("白")),
		"R resets the player and color HUD to white")


func _aim(at: Vector2) -> void:
	_mouse_position = at
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _set_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _click(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = _mouse_position
	event.global_position = _mouse_position
	event.pressed = true
	Input.parse_input_event(event)
	await _ticks(2)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)


func _ticks(count: int) -> void:
	for _frame in range(count):
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAILED: " + description)
