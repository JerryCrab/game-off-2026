extends SceneTree

const ROOMS := preload("res://scripts/rogue_rooms.gd")
const CFG := preload("res://scripts/rogue_settings.gd")
const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const BLUE := ShooterColor.Hue.BLUE
const WHITE := ShooterColor.Hue.WHITE
const Move := ShooterRogueBoss.Move
const State := ShooterRogueBoss.State

var _round: Node2D
var _player: ShooterPlayer
var _boss: ShooterRogueBoss
var _world: Node2D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(1))
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	_bind()
	await _test_route()
	await _test_triangle()
	await _test_tide()
	_test_config()
	print("Rogue boss smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _bind() -> void:
	_round = current_scene as Node2D
	_world = _round.get_node("BattleViewport/World")
	_player = _world.get_node("Player")
	_boss = _round.get("_boss")


func _visit(choice: ROOMS.Encounter) -> void:
	_round.call("_choose_encounter", choice)
	await scene_changed
	_bind()


func _test_route() -> void:
	for id in ["3A", "3C"]:
		_round.call("_choose_room", ROOMS.index_of(id))
		await scene_changed
		_bind()
		_player.health = 73.0
		_round.call("_leave_room", false)
		await scene_changed
		_bind()
		var arena := _world.get_node("Arena") as RogueArena
		_check(_boss.variant == ROOMS.Encounter.TRIANGLE and arena.cover_boxes().is_empty()
			and _player.health == 73.0, "Both tier-3 exits reach open test room, preserve HP, default to triangle")
	await _visit(ROOMS.Encounter.NORMAL)
	await _ticks(66)
	_check(_boss == null and _round.call("_alive_count") == 3, "Normal encounter launches deterministic wave")
	_round.call("_kill_all_enemies")
	await _ticks(4)
	_check((_world.get_node("Arena") as RogueArena).exit_open, "Normal test room clears through standard path")
	_round.call("_leave_room", false)
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("1"), "Leaving test room finishes and restarts the run")


func _test_triangle() -> void:
	await _visit(ROOMS.Encounter.TRIANGLE)
	_player.health = 100.0
	_boss.facing = Vector2.RIGHT
	_boss.rotation = 0.0
	var origin := _boss.global_position
	_check(_boss.defense_hue_at(origin + Vector2(0, -10)) == RED
		and _boss.defense_hue_at(origin + Vector2(0, 10)) == BLUE
		and _boss.defense_hue_at(origin + Vector2(15, 0)) == RED, "Split triangle uses deterministic red centerline")
	var before := _boss.health
	_boss.receive_attack(12, GREEN, Vector2.DOWN, origin + Vector2(0, -10))
	var red_hit := before - _boss.health
	before = _boss.health
	_boss.receive_attack(12, GREEN, Vector2.UP, origin + Vector2(0, 10))
	_check(red_hit < before - _boss.health, "Damage uses the contacted defensive half")
	_player.global_position = origin + Vector2(-100, 0)
	_player.facing = _player.global_position.direction_to(origin + Vector2(-28, -20))
	before = _boss.health
	_player._swing(12, GREEN, 144.0, 0.7)
	var red_swing := before - _boss.health
	before = _boss.health
	_player.facing = _player.global_position.direction_to(origin + Vector2(-28, 20))
	_player._swing(12, GREEN, 144.0, 0.7)
	_check(red_swing == red_hit and red_swing < before - _boss.health,
		"Aiming a swing at opposite sides from one position chooses the actual hit point")
	var start := Vector2(355, 360)
	_boss.global_position = start
	_player.global_position = Vector2(540, 360)
	_boss.force_move(Move.DASH)
	_player.global_position.y += 20.0
	await _until_state(State.WALL_RECOVERY, 160)
	_check(_boss._dash_hit and _player.health == 100.0 - float(_boss.settings["dash_damage"])
		and _boss.global_position.x > 900.0 and _boss.time_left > 1.3, "Swept charge hits once, then enters a long wall recovery")
	var first_recovery := _boss.time_left
	_check(is_equal_approx(_boss._move_cooldowns[Move.DASH] - first_recovery, 2.5),
		"Phase one retains its base cooldown")
	var wall_position := _boss.global_position
	_player.global_position = Vector2(540, 360)
	_boss.force_move(Move.FIRE_RING)
	_boss.force_move(Move.FIREBALLS)
	await _ticks(12)
	var walked := _boss.global_position.distance_to(wall_position)
	_check(_boss.state == State.WALL_RECOVERY and _boss.attack_root.get_child_count() == 0
		and _boss.ring_projectiles.is_empty(), "Wall recovery blocks both fire techniques")
	_check(walked > 1.0 and walked < 8.0, "Boss moves away from the wall at the reduced walk speed")
	await _until_state(State.REST, 100)
	_boss.global_position = RogueArena.tile_to_px(15, 8)
	_player.global_position = RogueArena.tile_to_px(4, 8)
	_boss.force_move(Move.FIRE_RING)
	await _until_state(State.REST, 100)
	_check(_boss.ring_projectiles.size() > 0, "Triangle fires a projectile ring")
	_boss.force_move(Move.FIREBALLS)
	var first_tint := _boss.warning_hue
	var fire := _boss.attack_root.get_child(0) as ShooterRogueBossField
	_check(_boss.attack_root.get_child_count() == 5 and fire.hue == first_tint,
		"Phase one launches five fireballs and snapshots their warning color")
	_boss.take_damage(_boss.health - _boss.max_health * 0.5)
	before = _boss.health
	_boss.receive_attack(100, WHITE)
	_check(_boss.phase == 2 and _boss.state == State.TRANSITION and _boss.health == before
		and _boss.ring_projectiles.is_empty(), "Half HP interrupts attacks and adds transition immunity synchronously")
	await _ticks(4)
	_check(_boss.attack_root.get_child_count() == 0, "Phase change clears pending fireballs")
	await _until_state(State.REST, 110)
	_boss.force_move(Move.FIRE_RING)
	first_tint = _boss.warning_hue
	var first_gap := _boss.gap_angle
	await _ticks(52)
	_check(_boss.state == State.WARNING and _boss.warning_hue != first_tint and _boss.gap_angle != first_gap,
		"Second ring previews the alternate hue and shifted gap")
	await _until_state(State.REST, 130)
	var second_cooldown := float(_boss.settings["cooldown"]) * float(_boss.settings["phase_two_cooldown_scale"])
	_check(is_equal_approx(_boss._move_cooldowns[Move.FIRE_RING] - _boss.time_left, second_cooldown),
		"Phase-two ring uses the shortened cooldown")
	var matching_shot := false
	for shot in _boss.ring_projectiles:
		if is_instance_valid(shot) and shot.combat_color == _boss.warning_hue:
			matching_shot = true
	_check(matching_shot, "Second ring fires its preview hue")
	_boss.force_move(Move.FIREBALLS)
	var fire_hue := _boss.warning_hue
	var first_landing := (_boss.attack_root.get_child(0) as Node2D).global_position
	_player.global_position = RogueArena.ROOM.end - Vector2(20.0, 20.0)
	await _ticks(54)
	var fireballs := _boss.attack_root.get_children()
	_check(_boss.state == State.WARNING and fireballs.size() == 10,
		"Phase two starts a second five-fireball volley before completing the cast")
	if fireballs.size() == 10:
		var positions: Array[Vector2] = []
		var correct_hues := _boss.warning_hue != fire_hue
		for index in range(fireballs.size()):
			var field := fireballs[index] as ShooterRogueBossField
			correct_hues = correct_hues and field.hue == (fire_hue if index < 5 else _boss.warning_hue)
			if index >= 5 and RogueArena.ROOM.has_point(field.global_position) and not positions.has(field.global_position):
				positions.append(field.global_position)
		_check(correct_hues, "Each wave snapshots a different color for all five hazards")
		_check(positions.size() == 5 and positions[0].distance_to(first_landing) > 60.0,
			"Second wave re-aims and keeps five distinct landing points inside the room near a corner")
	_player.global_position = Vector2(180, 230)
	await _until_state(State.REST, 90)
	_check(_boss.attack_root.get_child_count() == 10
		and is_equal_approx(_boss._move_cooldowns[Move.FIREBALLS] - _boss.time_left, second_cooldown),
		"Phase-two fireball cast stops at two waves and uses the shorter cooldown")
	_boss.clear_attacks()
	_player.health = 100.0
	_player.combat_color = WHITE
	_boss.global_position = Vector2(355, 360)
	_player.global_position = Vector2(540, 360)
	_boss.force_move(Move.DASH)
	_player.global_position.y += 20.0
	var dash_damage := float(_boss.settings["dash_damage"])
	for tick in range(160):
		if _boss._second_wave or _boss.state == State.WALL_RECOVERY:
			break
		await physics_frame
	var turn_position := _boss.global_position
	_check(_boss.state == State.DASH and _boss._second_wave and _boss.time_left == 0.0
		and _boss._move_cooldowns.get(Move.DASH, 0.0) == 0.0 and turn_position.x > 900.0,
		"First wall impact starts the second dash without warning, recovery or cooldown")
	_check(_player.health == 100.0 - dash_damage and not _boss._dash_hit
		and _boss.collision_mask == (ShooterArena.WORLD | ShooterArena.PLAYER)
		and _boss.facing.is_equal_approx(turn_position.direction_to(_player.global_position)),
		"Second charge re-aims at the player and resets collision after the first hit")
	await _ticks(1)
	_check(_boss.global_position.x < turn_position.x - 8.0, "Second dash moves at charge speed on the next physics tick")
	await _until_state(State.WALL_RECOVERY, 160)
	_check(_boss.state == State.WALL_RECOVERY and _boss.time_left < first_recovery
		and _boss.global_position.x < 120.0 and _boss._dash_hit and _player.health == 100.0 - 2.0 * dash_damage
		and is_equal_approx(_boss.time_left, 0.9)
		and is_equal_approx(_boss._move_cooldowns[Move.DASH] - _boss.time_left, second_cooldown),
		"Second dash can hit again and then starts phase-two wall recovery and cooldown")


func _test_tide() -> void:
	await _visit(ROOMS.Encounter.RING)
	_player.health = 100.0
	_player.combat_color = WHITE
	var room := RogueArena.ROOM
	var center := room.get_center()
	var base_speed := float(_boss.settings["move_speed"])
	_check(_boss.defense_hue_at(_boss.global_position + Vector2(40, 0)) == GREEN
		and is_equal_approx(_boss.melee_hit_position(_boss.global_position + Vector2(100, 0)).distance_to(_boss.global_position), 46.0),
		"Tide has an enlarged green defense collider in phase one")
	_boss.global_position = center
	_boss.facing = Vector2.RIGHT
	_player.global_position = center + Vector2(126, 0)
	_boss._tick_tide_motion(0.25)
	var contact_damage := float(_boss.settings["contact_damage"])
	_check(is_equal_approx(_boss.global_position.x - center.x, base_speed * 0.25)
		and _player.health == 100.0 - contact_damage, "Tide sweeps through the player's contact radius at constant speed")
	_boss._tick_tide_motion(1.0 / 60.0)
	_check(_player.health == 100.0 - contact_damage, "Contact cooldown prevents per-frame damage")
	_boss.global_position = Vector2(room.end.x - ShooterRogueBoss.TIDE_RADIUS - 2.0, center.y)
	_boss.facing = Vector2.RIGHT
	_boss._tick_tide_motion(0.1)
	_check(_boss.facing.x < 0.0 and _boss.global_position.x < room.end.x - ShooterRogueBoss.TIDE_RADIUS,
		"Tide bounces inward and spends the remaining movement after a wall impact")
	_boss.settings["contact_damage"] = 0.0
	_player.health = 100.0
	var seen_axes: Array[int] = []
	_boss._rng.seed = 513
	for attempt in range(12):
		_boss.force_move(Move.WATER_WALL)
		var wall := _boss.attack_root.get_child(-1) as ShooterRogueBossField
		if seen_axes.has(wall.wall_axis):
			_boss.clear_attacks()
			await _ticks(2)
			continue
		seen_axes.append(wall.wall_axis)
		var dodge := center
		dodge[1 - wall.wall_axis] = wall.gap_center
		_player.global_position = dodge
		await _ticks(250)
		_check(_player.health == 100.0 and not is_instance_valid(wall), "Water wall gap skips damage on its cross axis")
		if seen_axes.size() == 2:
			break
	_check(seen_axes.size() == 2, "Phase-one water wall can sweep across either axis")
	_boss.force_move(Move.BUBBLES)
	await _until_state(State.REST, 90)
	var bubble := _boss.attack_root.get_child(0) as ShooterRogueBossBubble
	_check(bubble != null and _boss.attack_root.get_child_count() == 4 and bubble.duration > 7.9,
		"Tide releases four targetable bubbles with an eight-second lifetime")
	if bubble != null:
		bubble.receive_attack(99, WHITE)
		await _ticks(2)
		_check(not is_instance_valid(bubble), "Damage breaks a bubble")
	_boss.clear_attacks()
	await _ticks(2)
	_player.global_position = center
	var vortex_seed := _boss._rng.state
	_boss.force_move(Move.VORTEX)
	var vortex := _boss.attack_root.get_child(0) as ShooterRogueBossField
	var landing := vortex.global_position
	_boss.clear_attacks()
	await _ticks(2)
	_player.global_position = room.position + Vector2(45, 45)
	_boss._rng.state = vortex_seed
	_boss.force_move(Move.VORTEX)
	vortex = _boss.attack_root.get_child(0) as ShooterRogueBossField
	_check(vortex.global_position == landing and room.grow(-vortex.radius + 0.01).has_point(landing)
		and vortex.radius == 90.0 and vortex.core_radius == 22.0,
		"Smaller vortex lands entirely inside the room, independently of the player's position")
	var initial_health := _player.health
	_player.global_position = landing + Vector2(75, 0)
	var outer_position := _player.global_position
	await _ticks(60)
	_check(vortex.hue == BLUE and _player.global_position.x < outer_position.x and _player.health == initial_health,
		"Blue vortex pulls at its outer edge without doing damage")
	_round.set("god_mode", true)
	_player.global_position = room.position + Vector2(45, 45)
	await _until_state(State.REST, 55)
	for cast in range(2):
		_boss.force_move(Move.BUBBLES)
		await _until_state(State.REST, 55)
	_check(is_instance_valid(vortex) and _boss.attack_root.get_child_count() >= 5,
		"Vortex remains active across two later skill releases")
	_check(is_instance_valid(vortex) and vortex.lifetime == 8.0, "Vortex uses the shortened eight-second lifetime")
	for tick in range(510):
		if not is_instance_valid(vortex):
			break
		await physics_frame
	_check(not is_instance_valid(vortex), "Vortex expires independently of the boss's active skill")
	_boss.take_damage(_boss.health - _boss.max_health * 0.5)
	_check(_boss.phase == 2 and _boss.combat_color == BLUE and _round.get("_summon_pending"),
		"Tide phase changes to blue defense and warns the initial green summons")
	_boss.global_position = center
	_boss.facing = Vector2.RIGHT
	_boss._tick_tide_motion(0.1)
	_check(is_equal_approx(_boss.global_position.x - center.x, base_speed * 1.35 * 0.1),
		"Phase two increases constant movement speed")
	await _until_state(State.REST, 110)
	await _test_tide_double_casts()
	var attacks := _boss.attack_root
	var arena := _world.get_node("Arena") as RogueArena
	var enemies := _world.get_node("Enemies")
	var green := true
	for enemy: ShooterEnemy in enemies.get_children():
		green = green and (enemy == _boss or enemy.combat_color == GREEN)
	_check(not arena.exit_open and _round.call("_alive_count") == 5 and green, "Four green reinforcements join the boss")
	var minion := enemies.get_child(1) as ShooterEnemy
	minion.take_damage(minion.health)
	await _ticks(65)
	_check(_round.call("_alive_count") == 4 and not _round.get("_summon_pending"),
		"A dead minion leaves a vacancy during the random wait")
	await _ticks(148)
	_check(_round.call("_alive_count") == 5, "A delayed replacement restores four green minions")
	minion = enemies.get_child(1) as ShooterEnemy
	minion.take_damage(minion.health)
	for tick in range(160):
		if _round.get("_summon_pending"):
			break
		await physics_frame
	_check(_round.get("_summon_pending"), "Replacement uses a spawn warning after the random wait")
	_boss.take_damage(_boss.health)
	await _ticks(220)
	_check(not arena.exit_open and attacks.get_child_count() == 0 and _round.call("_alive_count") == 3,
		"Boss defeat cancels pending reinforcements and leaves three living minions")
	_round.call("_kill_all_enemies")
	await _ticks(3)
	_check(arena.exit_open, "Defeating remaining minions unlocks the exit")
	_round.call("_respawn_at_checkpoint")
	await scene_changed
	_bind()
	_check(_boss.phase == 1 and _boss.variant == ROOMS.Encounter.RING and _boss.attack_root.get_child_count() == 0,
		"Checkpoint restores the original encounter and removes stale attacks")


func _test_tide_double_casts() -> void:
	var attacks := _boss.attack_root
	var cooldown := float(_boss.settings["cooldown"]) * float(_boss.settings["phase_two_cooldown_scale"])
	_boss.force_move(Move.BUBBLES)
	await _ticks(41)
	_check(attacks.get_child_count() == 4 and _boss.state == State.WARNING, "First bubble wave precedes the second warning")
	await _until_state(State.REST, 55)
	_check(attacks.get_child_count() == 8 and is_equal_approx(_boss._move_cooldowns[Move.BUBBLES] - _boss.time_left, cooldown),
		"Phase-two bubble cast releases two waves then uses the shortened cooldown")
	_boss.clear_attacks()
	await _ticks(2)
	_player.global_position = RogueArena.ROOM.get_center() + Vector2(220, 0)
	_boss.force_move(Move.VORTEX)
	var first := attacks.get_child(0) as ShooterRogueBossField
	_player.global_position = RogueArena.ROOM.get_center()
	await _ticks(51)
	var second := attacks.get_child(-1) as ShooterRogueBossField
	_check(first != second and first._warning_left == 0.0 and second._warning_left > 0.0
		and first.global_position != second.global_position and second.hue == BLUE,
		"Second vortex rolls a separate position while the first is active")
	await _until_state(State.REST, 55)
	_check(attacks.get_child_count() == 2 and is_equal_approx(_boss._move_cooldowns[Move.VORTEX] - _boss.time_left, cooldown),
		"Two vortexes coexist after release and their lifetime does not hold the caster")
	_boss.clear_attacks()
	await _ticks(2)
	_boss.force_move(Move.WATER_WALL)
	first = attacks.get_child(0) as ShooterRogueBossField
	var first_axis := first.wall_axis
	await _ticks(63)
	_check(_boss.state == State.WATER_SWEEP and attacks.get_child_count() == 1
		and is_instance_valid(first) and first._warning_left == 0.0,
		"Only the first water wall exists while it sweeps the room")
	await _until_state(State.WARNING, 190)
	second = attacks.get_child(-1) as ShooterRogueBossField
	_check(not is_instance_valid(first) and attacks.get_child_count() == 1 and second != null
		and first_axis != second.wall_axis and second._warning_left > 0.0,
		"Second wall previews the perpendicular sweep only after the first wall is gone")
	await _until_state(State.REST, 260)
	_check(attacks.get_child_count() == 0 and not is_instance_valid(second)
		and is_equal_approx(_boss._move_cooldowns[Move.WATER_WALL] - _boss.time_left, cooldown),
		"Water wall starts recovery and cooldown after the second sweep ends")


func _test_config() -> void:
	var menu := _round.get_node("HUD/RogueSettingsMenu")
	menu.call("open_rogue", _player.experiment_settings, "Boss test")
	var field := menu.find_child("Rogue_boss_triangle_dash_damage", true, false) as SpinBox
	_check(field != null and field.value == float(CFG.boss_stats("triangle")["dash_damage"]), "Boss controls load default values")
	field.value = 38.0
	var settings: Dictionary = menu.call("read_rogue")
	_check(settings["bosses"]["triangle"]["dash_damage"] == 38.0, "Boss controls populate live settings")
	var repo := ProjectSettings.globalize_path("res://../")
	var temp_dir := repo.path_join("tmp")
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var export_path := temp_dir.path_join("boss-smoke-%d.json" % OS.get_process_id())
	var saved: String = menu.call("_save_rogue", export_path)
	field.value = 27.0
	var loaded: String = menu.call("_load_rogue_file", export_path)
	_check(saved.begins_with("已导出") and loaded.begins_with("肉鸽测试配置已导入") and field.value == 38.0,
		"Boss tuning round-trips through exported JSON")
	var default_path := repo.path_join("rogue-config.json")
	loaded = menu.call("_load_rogue_file", default_path)
	_check(loaded.begins_with("肉鸽测试配置已导入") and not loaded.contains("缺") and field.value == 24.0,
		"Checked-in team config provides every default")
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(default_path))
	var old_rogue: Dictionary = old["rogue"]
	for key: String in old_rogue.keys():
		if key.begins_with("Rogue_boss_") or key.begins_with("Rogue_room_TEST_"):
			old_rogue.erase(key)
	var file := FileAccess.open(export_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	field.value = 48.0
	loaded = menu.call("_load_rogue_file", export_path)
	_check(loaded.begins_with("肉鸽测试配置已导入") and loaded.contains("缺") and field.value == 48.0,
		"Older configs load and preserve current values for missing Boss fields")
	DirAccess.remove_absolute(export_path)


func _until_state(state: State, ticks: int) -> void:
	for tick in range(ticks):
		if _boss.state == state:
			return
		await physics_frame


func _ticks(count: int) -> void:
	for tick in range(count):
		await physics_frame


func _check(passed: bool, description: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		push_error("FAILED: " + description)
