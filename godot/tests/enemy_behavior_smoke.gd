extends SceneTree

const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const BLUE := ShooterColor.Hue.BLUE
const WHITE := ShooterColor.Hue.WHITE
const State := ShooterEnemyBehavior.State
const Preset := ShooterEnemyBehavior.Preset

var _round: Node2D
var _player: ShooterPlayer
var _settings: ShooterExperimentSettings
var _menu: ShooterExperimentMenu
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(35.0).timeout.connect(func() -> void: quit(1))
	change_scene_to_file("res://scenes/pigment_experiment.tscn")
	await scene_changed
	_bind()
	await _test_presets()
	await _test_dash()
	await _test_recolor()
	await _test_menu()
	print("Enemy behavior smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _bind() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_menu = _round.get_node("HUD/ExperimentMenu")
	_settings = _round.get("_experiment_settings")
	_round.get_node("World/SpawnTimer").stop()


func _test_presets() -> void:
	_player.position = Vector2(490, 360)
	var ranged := _spawn(Vector2(670, 360), true)
	await _ticks(30)
	_check(ranged.behavior.state == State.ATTACK and ranged.position == Vector2(670, 360)
		and _round.get_node("World/Projectiles").get_child_count() > 0, "Ranged enemy fires from a valid position")
	await _clear()
	var ranged_config := _settings.behavior_config(true, RED)
	ranged_config.preset = Preset.RANGED_INTERMITTENT
	ranged_config.pursuit_chance = 100.0
	ranged = _spawn(Vector2(670, 360), true)
	await _ticks(32)
	_check(ranged.behavior.state == State.CHASE and ranged.position.x < 670,
		"100% post-attack pursuit moves a ranged enemy before its next shot")
	await _clear()
	var melee := _spawn(Vector2(750, 360))
	await _ticks(12)
	_check(melee.behavior.state == State.CHASE and melee.position.x < 750, "Melee default chases immediately")
	await _clear()
	var melee_config := _settings.behavior_config(false, RED)
	melee_config.preset = Preset.MELEE_ALERT
	melee_config.alert_distance = 120.0
	melee = _spawn(Vector2(750, 360))
	await _ticks(12)
	_check(melee.behavior.state == State.IDLE and melee.position.x == 750, "Alert guard waits outside its radius")
	_player.position = Vector2(655, 360)
	await _ticks(4)
	_player.position = Vector2(480, 360)
	await _ticks(8)
	_check(melee.behavior.state == State.CHASE and melee.position.x < 740, "Alert guard stays active after a one-time wakeup")
	await _clear()
	melee_config.preset = Preset.WANDER_DISCOVERY
	melee_config.discovery_distance = 420.0
	melee_config.lose_sight_time = 0.10
	melee_config.wander_radius = 12.0
	_player.position = Vector2(200, 226)
	melee = _spawn(Vector2(420, 226))
	await _ticks(6)
	_check(melee.behavior.state == State.WANDER, "Wall blocks detection inside discovery range")
	_player.position = Vector2(510, 226)
	await _ticks(6)
	_check(melee.behavior.state == State.CHASE, "Visible target activates a wandering enemy")
	_player.position = Vector2(200, 226)
	await _ticks(8)
	_check(melee.behavior.state == State.WANDER, "Sustained loss of sight returns the enemy to wandering")
	await _clear()


func _test_dash() -> void:
	var config := _settings.behavior_config(false, RED)
	config.preset = Preset.MELEE_CHASE
	config.dash.enabled = true
	config.dash.chance = 100.0
	_player.position = Vector2(500, 365)
	var enemy := _spawn(Vector2(730, 365))
	await _ticks(12)
	_check(enemy.behavior.state == State.DASH_CHARGE, "Entered dash range outside ordinary attack reach")
	var charge_left := enemy.behavior.time_left
	paused = true
	await _ticks(10)
	_check(enemy.behavior.time_left == charge_left, "Pause freezes skill charging")
	paused = false
	var health := _player.health
	_player.position = Vector2(605, 365)
	await _ticks(71)
	_check(enemy.behavior.state == State.STUN and _player.health == health - config.dash_damage,
		"Dash connects once and enters stun")
	var stun_position := enemy.position
	await _ticks(10)
	_check(enemy.position == stun_position and _player.health == health - config.dash_damage,
		"Stun stops movement and additional attacks")
	await _clear()
	config.dash.requires_sight = false
	config.dash.minimum_distance = 0.0
	_player.position = Vector2(200, 226)
	enemy = _spawn(Vector2(430, 226))
	config.dash.maximum_distance = 240.0
	health = _player.health
	await _ticks(77)
	_check(enemy.behavior.state == State.STUN and absf(enemy.position.x - 408.0) < 0.3 and _player.health == health,
		"Swept dash stops at an obstacle before touching player")
	await _clear()
	config.dash.chance = 0.0
	_player.position = Vector2(510, 365)
	enemy = _spawn(Vector2(705, 365))
	await _ticks(10)
	_check(enemy.behavior.state == State.CHASE, "Zero probability keeps dash inactive")
	await _clear()
	var ranged_config := _settings.behavior_config(true, RED)
	ranged_config.dash.enabled = true
	ranged_config.dash.chance = 100.0
	enemy = _spawn(Vector2(705, 365), true)
	await _ticks(6)
	_check(enemy.behavior.state == State.ATTACK, "Remote enemy cannot dash even with enabled data")
	await _clear()


func _test_recolor() -> void:
	var config := _settings.behavior_config(true, WHITE)
	config.recolor.enabled = true
	config.recolor.chance = 100.0
	_player.position = Vector2(530, 365)
	_player.combat_color = RED
	var enemy := _spawn(Vector2(705, 365), true, WHITE)
	await _ticks(12)
	_check(enemy.behavior.state == State.RECOLOR_CHARGE and enemy.combat_color == WHITE,
		"Recolor charge preserves color while counting down")
	_player.combat_color = GREEN
	await _ticks(118)
	_check(enemy.combat_color == RED, "Recolor uses the hue present at charge completion")
	var original_profile := enemy.max_health
	enemy.apply_experiment_stats(_settings)
	_check(enemy.max_health == original_profile, "Recolor preserves birth stats profile when settings reapply")
	enemy.take_damage(999)
	var drops := _round.get_node("World/Pickups")
	var drop := drops.get_child(drops.get_child_count() - 1) as ShooterPickup
	_check(drop.kind == ShooterPickup.Kind.PIGMENT and drop.pigment_color == RED, "Drop hue follows latest enemy color")
	await _clear()
	_player.combat_color = WHITE
	enemy = _spawn(Vector2(705, 365), true, WHITE)
	await _ticks(128)
	_check(enemy.combat_color == WHITE and enemy.behavior.state != State.RECOLOR_CHARGE,
		"White target leaves the enemy unchanged and consumes its charge")
	await _clear()
	enemy = _spawn(Vector2(705, 365), true, WHITE)
	await _ticks(3)
	enemy.take_damage(999)
	await _ticks(3)
	_check(not is_instance_valid(enemy), "Death removes an enemy before its charge can finish")


func _test_menu() -> void:
	var present := _spawn(Vector2(730, 360), false, BLUE)
	paused = true
	_menu.open(_settings, "")
	var types: OptionButton = _menu.find_child("BehaviorType", true, false)
	var preset: OptionButton = _menu.find_child("BehaviorPreset", true, false)
	types.select(BLUE)
	types.item_selected.emit(BLUE)
	preset.select(preset.get_item_index(Preset.MELEE_ALERT))
	var dash: CheckBox = _menu.find_child("DashEnabled", true, false)
	dash.button_pressed = true
	var dash_chance: SpinBox = _menu.find_child("DashChance", true, false)
	dash_chance.value = 100
	var dash_min: SpinBox = _menu.find_child("DashMinDistance", true, false)
	var dash_max: SpinBox = _menu.find_child("DashMaxDistance", true, false)
	dash_min.value = 330
	dash_max.value = 200
	_check(dash_max.value == 330.0, "Distance range clamps the far edge to the near edge")
	var ranged_blue := BLUE + ShooterColor.LABELS.size()
	types.select(ranged_blue)
	types.item_selected.emit(ranged_blue)
	_check(preset.get_item_index(Preset.MELEE_ALERT) == -1, "Ranged menu only lists compatible presets")
	_check(not dash.get_parent().get_parent().visible, "Ranged menu hides all dash controls")
	_round.call("_apply_experiment_menu", false)
	var next := _spawn(Vector2(730, 400), false, BLUE)
	_check(present.behavior.config.preset == Preset.MELEE_CHASE and next.behavior.config.preset == Preset.MELEE_ALERT,
		"Continue keeps present behavior and changes new spawns by birth type")
	_check(next.behavior.config.dash.enabled and next.behavior.config.dash.chance == 100.0
		and next.behavior.config.dash.maximum_distance == 330.0,
		"Switching type in the menu preserves the draft skill settings")
	paused = true
	_menu.open(_round.get("_experiment_settings"), "")
	var reset: Button = _menu.find_child("Reset", true, false)
	reset.pressed.emit()
	_round.call("_apply_experiment_menu", true)
	await scene_changed
	_bind()
	next = _spawn(Vector2(730, 400), false, BLUE)
	_check(next.behavior.config.preset == Preset.MELEE_CHASE and not next.behavior.config.dash.enabled,
		"Restore defaults and restart apply the original preset and skill state")


func _spawn(position: Vector2, ranged := false, hue := RED) -> ShooterEnemy:
	return _round.call("_spawn_enemy", position, ranged, hue)


func _clear() -> void:
	_round.call("_clear_enemies_from_menu")
	await _ticks(2)


func _ticks(count: int) -> void:
	for tick in range(count):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAILED: " + message)
