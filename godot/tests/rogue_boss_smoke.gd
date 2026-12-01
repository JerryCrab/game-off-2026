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
	create_timer(90).timeout.connect(func() -> void: quit(1))
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	await scene_changed
	_bind()
	await _test_route()
	await _test_triangle()
	await _test_tide()
	await _test_vine()
	_test_config()
	print("Rogue boss smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _bind() -> void:
	_round = current_scene as Node2D
	_world = _round.get_node("BattleViewport/World")
	_player = _world.get_node("Player")
	# Isolate Boss mechanics from randomized ability bonuses and pigment-drop healing.
	var no_upgrades: Array[ShooterUpgrade] = []
	_round.set("upgrade_pool", no_upgrades)
	_round.set("rare_pool", no_upgrades)
	CFG.current()["globals"]["boss_shed_step"] = 0.0
	_boss = _round.get("_boss")


func _visit(choice: ROOMS.Encounter) -> void:
	_round.call("_choose_encounter", choice)
	await scene_changed
	_bind()


func _test_route() -> void:
	_round.call("_choose_room", ROOMS.index_of("2"))
	await scene_changed
	_bind()
	_player.health = 73.0
	_round.call("_leave_room", false)
	await scene_changed
	_bind()
	var rolled := _boss.variant
	var arena := _world.get_node("Arena") as RogueArena
	var entry_health := maxf(73.0, ceilf(_player.max_health * CFG.value("boss_entry_heal") / 100.0))
	_check(rolled in ROOMS.MID_BOSS_CHOICES and _round.get("room_index") == ROOMS.index_of("3")
		and arena.cover_boxes().is_empty() and not arena.exit_open and _player.health == entry_health,
		"Main route enters its rolled stage-three Boss with the configured entry healing and a locked exit")
	_round.call("_respawn_at_checkpoint")
	await scene_changed
	_bind()
	_check(_boss.variant == rolled, "Checkpoint retries the same roll")
	var menu := _round.find_child("MidBossEncounter", true, false) as OptionButton
	var pick := ROOMS.Encounter.RING if rolled != ROOMS.Encounter.RING else ROOMS.Encounter.VINE
	menu.select(menu.get_item_index(pick))
	var start := _round.find_child("StartMidBossEncounter", true, false) as Button
	start.pressed.emit()
	await scene_changed
	_bind()
	_check(_boss.variant == pick, "Esc can override the rolled boss")
	_round.call("_choose_room", ROOMS.index_of("3"))
	await scene_changed
	_bind()
	_check(_boss.variant == pick, "Room restart keeps the chosen override")
	await _visit(ROOMS.Encounter.NORMAL)
	_check(_boss.variant == rolled, "Returning to random mode restores this run's draw")
	await _visit(ROOMS.Encounter.TRIANGLE)
	var death_point := _boss.global_position
	_boss.take_damage(_boss.health)
	var bursts := _world.get_children().filter(func(node: Node) -> bool: return node is ShooterDeathBurst)
	var burst := bursts.front() as ShooterDeathBurst if not bursts.is_empty() else null
	var palette := (burst.process_material as ParticleProcessMaterial).color_initial_ramp as GradientTexture1D if burst else null
	_check(burst != null and burst.global_position.is_equal_approx(death_point)
		and burst.amount > 24 and palette != null and palette.gradient.get_point_count() == 4,
		"Triangle defeat emits a larger two-color GPU burst")
	await _ticks(4)
	_check((_world.get_node("Arena") as RogueArena).exit_open, "Boss defeat opens the stage-three exit")
	_player.global_position = RogueArena.EXIT_DOOR.get_center() - Vector2(12, 0)
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("4") and _boss == null,
		"Stage-three exit leads to Black Tide")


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
	_player.refill_pigments()
	for side in [-10.0, 10.0]:
		var pigment := BLUE if side < 0.0 else GREEN
		var defense := RED if side < 0.0 else BLUE
		var remaining := _player.pigment_amount(pigment)
		before = _boss.health
		var shot := _round.call("_spawn_projectile", origin + Vector2(-74, side), Vector2.RIGHT, true, 10.0, WHITE) as ShooterProjectile
		shot.rainbow = true
		shot.shooter = _player
		await _ticks(8)
		var damage := 10.0 * float(_player.experiment_settings.damage_multipliers[pigment][defense])
		var cost := damage * _player.experiment_settings.pigment_per_damage
		_check(is_equal_approx(before - _boss.health, damage) and is_equal_approx(_player.pigment_amount(pigment), remaining - cost),
			"Rainbow shot counters the actual triangle half and charges the pigment for the damage dealt")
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
		and _boss.attack_projectiles.is_empty(), "Wall recovery blocks both fire techniques")
	_check(walked > 1.0 and walked < 8.0, "Boss moves away from the wall at the reduced walk speed")
	await _until_state(State.REST, 100)
	_boss.global_position = RogueArena.tile_to_px(15, 8)
	_player.global_position = RogueArena.tile_to_px(4, 8)
	_boss.force_move(Move.FIRE_RING)
	await _until_state(State.REST, 100)
	_check(_boss.attack_projectiles.size() > 0, "Triangle fires a projectile ring")
	_boss.force_move(Move.FIREBALLS)
	var first_tint := _boss.warning_hue
	var fire := _boss.attack_root.get_child(0) as ShooterRogueBossField
	_check(_boss.attack_root.get_child_count() == 5 and fire.hue == first_tint,
		"Phase one launches five fireballs and snapshots their warning color")
	_boss.take_damage(_boss.health - _boss.max_health * 0.5)
	before = _boss.health
	_boss.receive_attack(100, WHITE)
	_check(_boss.phase == 2 and _boss.state == State.TRANSITION and _boss.health == before
		and _boss.attack_projectiles.is_empty(), "Half HP interrupts attacks and adds transition immunity synchronously")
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
	for shot in _boss.attack_projectiles:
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
	var weak_target := _boss.attack_root.get_child(1) as ShooterRogueBossBubble
	_check(bubble != null and _boss.attack_root.get_child_count() == 4 and bubble.duration > 7.9,
		"Tide releases four targetable bubbles with an eight-second lifetime")
	if bubble != null:
		bubble.receive_attack(99, WHITE)
		await _ticks(2)
		_check(not is_instance_valid(bubble), "Damage breaks a bubble")
	if weak_target != null:
		weak_target.receive_attack(1.0, BLUE)
		await _ticks(2)
		_check(not is_instance_valid(weak_target), "Any single hit pops a bubble, even 1 same-color damage")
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
	minion.receive_attack(1.0, GREEN)
	_check(minion.one_hit and minion.health == 0.0, "A summoned minion dies to any single hit, even 1 same-color damage")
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
	var stray := _round.call("_spawn_projectile", _player.global_position + Vector2(200, 0), Vector2.LEFT, false,
		5.0, GREEN) as ShooterProjectile
	_boss.take_damage(_boss.health)
	_check(_round.call("_alive_count") == 0 and stray != null and stray.is_queued_for_deletion(),
		"Boss defeat clears the living minions and enemy bullets at once")
	await _ticks(220)
	_check(attacks.get_child_count() == 0 and not _round.get("_summon_pending") and arena.exit_open,
		"Boss defeat cancels pending reinforcements and opens the exit")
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


func _test_vine() -> void:
	await _visit(ROOMS.Encounter.VINE)
	var boss := _boss as ShooterRogueVineBoss
	var center := RogueArena.ROOM.get_center()
	var attacks := boss.attack_root
	var colors_are_correct := true
	for index in ShooterRogueVineBoss.CELLS.size():
		var cell: Vector2 = ShooterRogueVineBoss.CELLS[index]
		colors_are_correct = colors_are_correct and boss.defense_hue_at(center + cell) == (GREEN if index % 2 == 0 else RED)
	_check(boss.global_position == center and colors_are_correct and boss.get_child_count() == 9,
		"Vine starts in the middle with nine independently colored, solid cells")
	_round.set("god_mode", false)
	_player.health = 100.0
	_player.combat_color = WHITE
	var starting_rotation := boss.rotation
	boss.time_left = 10.0
	await _ticks(24)
	# The first physics_frame signal may precede the first boss tick after a scene switch.
	var rotated := rad_to_deg(boss.rotation - starting_rotation)
	_check(boss.global_position == center and absf(rotated - 4.8) <= 0.21,
		"Vine rotates at twelve degrees per second around a fixed center")
	var damage_table := _player.experiment_settings.damage_multipliers
	for row in [0.0, -44.0]:
		var at := boss.to_global(Vector2(-160, row))
		var direction := Vector2.RIGHT.rotated(boss.global_rotation)
		var expected_color := RED if row == 0.0 else GREEN
		var melee := boss.melee_hit_position(at, direction, 150.0)
		var melee_color := boss.defense_hue_at(melee)
		var before := boss.health
		_round.call("_spawn_projectile", at, direction, true, 10.0, RED)
		await _ticks(14)
		_check(melee_color == expected_color
			and is_equal_approx(before - boss.health, 10.0 * float(damage_table[RED][expected_color])),
			"Player projectile and melee ray use the actual rotating cell color")
	await _test_vine_barriers(boss)
	await _test_vine_seeds(boss, 1)
	boss._move_cooldowns[Move.VINES] = 10.0
	boss._move_cooldowns[Move.SEEDS] = 10.0
	await _test_vine_lasers(boss, GREEN)
	_player.global_position = center + Vector2(-300, 0)
	boss._choose_move()
	_check(boss.state == State.REST, "Vine cannot select the sweep outside its trigger distance")
	_player.global_position = center + Vector2(-125, 0)
	_player.health = 100.0
	boss._choose_move()
	_check(boss.state == State.WARNING and boss.active_move == Move.SWEEP, "Vine can select the sweep at close range")
	await _until_state(State.REST, 55)
	var sweep_damage := float(boss.settings["sweep_damage"]) * float(damage_table[GREEN][WHITE])
	_check(is_equal_approx(_player.health, 100.0 - sweep_damage) and _player.player_state.push_left > 0.0 and _player.player_state.stagger_left == 0.0
		and boss.time_left == 0.0 and boss._move_cooldowns[Move.SWEEP] == 7.0,
		"Sweep knocks the player back and starts a long cooldown with zero Boss recovery")
	boss.take_damage(boss.health - boss.max_health * 0.5)
	_check(boss.phase == 2 and boss.global_position == center
		and is_equal_approx(boss._move_cooldowns[Move.SWEEP], 7.0 * 0.65),
		"Phase two leaves Vine centered and shortens its sweep cooldown")
	await _until_state(State.REST, 110)
	_round.set("god_mode", true)
	_player.global_position = center + Vector2(-265, 0)
	boss.force_move(Move.VINES)
	var first_hue := boss.warning_hue
	await _until_state(State.REST, 110)
	var four_vines := attacks.get_children()
	var opposite := RED if first_hue == GREEN else GREEN
	var correct_waves := four_vines.size() == 4
	for index in four_vines.size():
		var vine := four_vines[index] as ShooterRogueVineField
		correct_waves = correct_waves and vine.hue == (first_hue if index < 2 else opposite) and _vine_spans_room(vine)
	_check(correct_waves and is_equal_approx(boss._move_cooldowns[Move.VINES] - boss.time_left, 2.5 * 0.65),
		"Both phase-two colors span the room and use the shorter cooldown")
	boss.clear_attacks()
	await _ticks(2)
	await _test_vine_seeds(boss, 2)
	boss._rng.seed = 1
	await _test_vine_lasers(boss, GREEN)
	boss._rng.seed = 2
	await _test_vine_lasers(boss, RED)
	boss.take_damage(boss.health)
	await _ticks(4)
	_check(attacks.get_child_count() == 0 and (_world.get_node("Arena") as RogueArena).exit_open,
		"Vine defeat clears hazards and opens the exit")


func _test_vine_lasers(boss: ShooterRogueVineBoss, first_hue: ShooterColor.Hue) -> void:
	_round.set("god_mode", false)
	_player.health = 100.0
	_player.global_position = boss.to_global(Vector2(220, -170))
	if boss.phase == 1:
		boss._choose_move()
	else:
		boss.force_move(Move.LASER)
	var attacks := boss.attack_root
	var first := attacks.get_child(0) as ShooterRogueVineField
	var first_cell := 2 if first_hue == GREEN else 5
	_check(boss.active_move == Move.LASER and boss._laser_cell == first_cell and first.hue == first_hue
		and first.radius == 4.0 and not first.blocks_player and first.warning_left > 0.0
		and attacks.get_child_count() == 1, "The nearest matching outer cell warns one laser")
	var origin := first.start
	var end_point := first.end
	_player.global_position = boss.to_global(Vector2(-220, 170))
	await _ticks(20)
	_check(first.start == origin and first.end == end_point and first.warning_left > 0.0,
		"Laser warning remains fixed as the player moves and the emitter rotates")
	_player.global_position = origin.lerp(end_point, 0.5)
	await _until_state(State.LASER_FIRE, 55)
	var cell_position := boss.to_global(ShooterRogueVineBoss.CELLS[first_cell])
	_check(cell_position.distance_to(first.start) < 0.6, "Laser activates from the rotating emitter's current position")
	await _ticks(3)
	var damage_table := _player.experiment_settings.damage_multipliers
	var laser_damage := float(boss.settings["laser_damage"])
	var after_first := 100.0 - laser_damage * float(damage_table[first_hue][WHITE])
	_check(is_equal_approx(_player.health, after_first) and attacks.get_child_count() == 1, "The locked laser deals one hit")
	_player.global_position = boss.to_global(Vector2(-240, 165))
	if boss.phase == 2:
		await _until_state(State.WARNING, 35)
		var second := attacks.get_child(0) as ShooterRogueVineField
		var second_hue := RED if first_hue == GREEN else GREEN
		var second_cell := 3 if second_hue == RED else 6
		_check(not is_instance_valid(first) and attacks.get_child_count() == 1 and second.warning_left > 0.0
			and second.hue == second_hue and boss._laser_cell == second_cell,
			"Second laser waits for the first to expire and chooses the nearest outer cell of the other color")
		_player.global_position = second.start.lerp(second.end, 0.5)
		await _until_state(State.LASER_FIRE, 55)
		await _ticks(3)
		var after_second := after_first - laser_damage * float(damage_table[second_hue][WHITE])
		_check(is_equal_approx(_player.health, after_second), "The second laser fires along its own warned path")
	await _until_state(State.REST, 40)
	var cooldown := 4.5 if boss.phase == 1 else 4.5 * 0.65
	_check(attacks.get_child_count() == 0 and is_equal_approx(boss._move_cooldowns[Move.LASER] - boss.time_left, cooldown),
		"Laser enters cooldown after the phase's final shot")


func _test_vine_barriers(boss: ShooterRogueVineBoss) -> void:
	# The first roll runs nearly vertically so the test can approach it along both walls.
	boss._rng.seed = 518
	boss.force_move(Move.VINES)
	var attacks := boss.attack_root
	var vine := attacks.get_child(0) as ShooterRogueVineField
	var other := attacks.get_child(1) as ShooterRogueVineField
	_check(vine.hue == GREEN and other.hue == GREEN and vine.active_left == 8.0
		and vine.start != other.start and vine._barrier.collision_layer == 0,
		"Phase-one vines warn two distinct green lines with an eight-second lifetime")
	_check(_vine_spans_room(vine) and _vine_spans_room(other), "Both phase-one vines meet the room boundary at both ends")
	other.queue_free()
	var midpoint := (vine.start + vine.end) * 0.5
	var normal := vine.start.direction_to(vine.end).orthogonal()
	var warning_shot := _round.call("_spawn_projectile", midpoint + normal * 45.0, -normal,
		true, 10.0, WHITE) as ShooterProjectile
	warning_shot.set_physics_process(false)
	warning_shot._physics_process(0.14)
	_check(not warning_shot.is_queued_for_deletion() and (warning_shot.global_position - midpoint).dot(normal) < 0.0,
		"Player projectiles pass through the warning before the vine becomes solid")
	_check(is_equal_approx(vine.health, 60.0), "Warning vines start at full health")
	warning_shot.queue_free()
	_player.global_position = midpoint + normal * 45.0
	await _until_state(State.REST, 80)
	var collision := _player.move_and_collide(-normal * 90.0)
	_check(collision != null and collision.get_collider() == vine._barrier, "Active vine blocks the player")
	await _ticks(6)
	var vine_damage := float(boss.settings["vine_damage"]) * float(_player.experiment_settings.damage_multipliers[GREEN][WHITE])
	_check(is_equal_approx(_player.health, 100.0 - vine_damage), "Touching a solid vine deals one tick of color damage")
	var shot := _round.call("_spawn_projectile", midpoint + normal * 45.0, -normal,
		true, 10.0, WHITE) as ShooterProjectile
	shot.set_physics_process(false)
	shot._physics_process(0.14)
	_check(shot.is_queued_for_deletion(), "The solid vine intercepts a player projectile")
	_check(is_equal_approx(vine.health, 50.0), "The first projectile damages the vine without removing it")
	_player.global_position = midpoint + normal * 120.0
	await _ticks(2)
	var hostile := _round.call("_spawn_projectile", midpoint + normal * 45.0, -normal,
		false, 10.0, WHITE) as ShooterProjectile
	hostile.set_physics_process(false)
	hostile._physics_process(90.0 / hostile.launch_speed)
	_check(not hostile.is_queued_for_deletion() and (hostile.global_position - midpoint).dot(normal) < 0.0,
		"Enemy bullets can still pass through the vine")
	hostile.queue_free()
	var walkable := RogueArena.ROOM.grow(-ShooterFighter.BODY_RADIUS - 0.25)
	for wall_y in [walkable.position.y, walkable.end.y]:
		var cross_at: Vector2 = Geometry2D.segment_intersects_segment(vine.start, vine.end,
			Vector2(walkable.position.x, wall_y), Vector2(walkable.end.x, wall_y))
		_player.global_position = cross_at - Vector2(45, 0)
		var wall_collision := _player.move_and_collide(Vector2(90, 0), true)
		_check(wall_collision != null and wall_collision.get_collider() == vine._barrier,
			"Walking next to the room wall cannot bypass the vine endpoint")


func _test_vine_destruction(vine: ShooterRogueVineField) -> void:
	var midpoint := vine.to_global((vine.start + vine.end) * 0.5)
	var normal := vine.start.direction_to(vine.end).orthogonal()
	_player.global_position = midpoint + normal * 45.0
	_player.strike_from(_player.global_position, -normal, 15.0, WHITE, 50.0, 0.6, null, true)
	_check(is_equal_approx(vine.health, 35.0), "A melee swing also damages the vine")
	var final_shot := _round.call("_spawn_projectile", midpoint + normal * 45.0, -normal,
		true, 35.0, WHITE) as ShooterProjectile
	final_shot.set_physics_process(false)
	final_shot._physics_process(0.14)
	_check(vine.is_queued_for_deletion() and final_shot.is_queued_for_deletion(), "A lethal hit destroys the vine")
	await _ticks(2)
	_check(not is_instance_valid(vine) and _player.move_and_collide(-normal * 90.0, true) == null,
		"The destroyed vine no longer blocks movement")


func _vine_spans_room(vine: ShooterRogueVineField) -> bool:
	var room := RogueArena.ROOM
	for point in [vine.to_global(vine.start), vine.to_global(vine.end)]:
		if not room.grow(0.05).has_point(point) or room.grow(-0.05).has_point(point):
			return false
	return true


func _test_vine_seeds(boss: ShooterRogueVineBoss, sets: int) -> void:
	var shots: Array[Vector2] = []
	var player_directions: Array[Vector2] = []
	var hues: Array[ShooterColor.Hue] = []
	var observe := func(_origin: Vector2, heading: Vector2, _player_shot: bool, _damage: float, hue: ShooterColor.Hue) -> void:
		shots.append(heading)
		player_directions.append(boss.global_position.direction_to(_player.global_position))
		hues.append(hue)
	boss.projectile_requested.connect(observe)
	var center := boss.global_position
	_player.global_position = center + Vector2(-300, 0)
	boss.force_move(Move.SEEDS)
	var first_hue := boss.warning_hue
	await _ticks(39)
	_check(shots.size() == 5 and shots[2].is_equal_approx(Vector2.LEFT) and shots[0] != shots[4],
		"First seed wave is a five-shot fan aimed at the player")
	_player.global_position = center + Vector2(0, 250)
	_player.health = 100.0
	await _until_state(State.REST, 200)
	var expected_shots := sets * 15
	var expected_hues := shots.size() == expected_shots
	var other_hue := RED if first_hue == GREEN else GREEN
	for index in hues.size():
		expected_hues = expected_hues and hues[index] == (first_hue if index < 15 else other_hue)
	_check(expected_hues and shots.size() >= 8 and shots[7].dot(Vector2.DOWN) > 0.98
		and shots[7].is_equal_approx(player_directions[7]),
		"Seeds re-aim on each wave and use one or two color sets by phase")
	if sets == 1:
		var vine := boss.attack_root.get_child(0) as ShooterRogueVineField if boss.attack_root.get_child_count() > 0 else null
		_check(vine != null and vine.active_left > 5.0, "Vine remains solid through a later attack")
		if vine != null:
			await _test_vine_destruction(vine)
	boss.projectile_requested.disconnect(observe)
	boss.clear_attacks()
	await _ticks(2)


func _test_config() -> void:
	var menu := _round.get_node("HUD/RogueSettingsMenu")
	menu.call("open_rogue", _player.experiment_settings, "Boss test")
	var field := menu.find_child("Rogue_boss_triangle_dash_damage", true, false) as SpinBox
	_check(field != null and field.value == float(CFG.boss_stats("triangle")["dash_damage"]), "Boss controls load default values")
	field.value = 38.0
	var ramp := menu.find_child("Weapon1_spin_ramp_time", true, false) as SpinBox
	ramp.value = ramp.min_value
	var settings: Dictionary = menu.call("read_rogue")
	_check(settings["bosses"]["triangle"]["dash_damage"] == 38.0, "Boss controls populate live settings")
	var repo := ProjectSettings.globalize_path("res://../")
	var temp_dir := repo.path_join("tmp")
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var export_path := temp_dir.path_join("boss-smoke-%d.json" % OS.get_process_id())
	var saved: String = menu.call("_save_rogue", export_path)
	field.value = 27.0
	ramp.value = 3.0
	var loaded: String = menu.call("_load_rogue_file", export_path)
	_check(saved == GameText.t("已导出肉鸽测试配置（含实验和肉鸽参数）。") and loaded.begins_with(GameText.t("肉鸽测试配置已导入，选择「继续」或「重开」应用。")) and field.value == 38.0
		and is_equal_approx(ramp.value, 0.01), "Boss tuning and the minimum sword spin ramp round-trip through exported JSON")
	var default_path := repo.path_join("rogue-config.json")
	loaded = menu.call("_load_rogue_file", default_path)
	var defaults: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(default_path))
	var default_dash_damage: float = defaults["rogue"]["Rogue_boss_triangle_dash_damage"]
	_check(loaded == GameText.t("肉鸽测试配置已导入，选择「继续」或「重开」应用。") and field.value == default_dash_damage,
		"Checked-in team config provides every default")
	var old := defaults.duplicate(true)
	var old_rogue: Dictionary = old["rogue"]
	for key: String in old_rogue.keys():
		if key.begins_with("Rogue_boss_") or key.begins_with("Rogue_room_3_"):
			old_rogue.erase(key)
	old_rogue["Rogue_boss_vine_vine_length"] = 260.0
	var file := FileAccess.open(export_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	field.value = 48.0
	loaded = menu.call("_load_rogue_file", export_path)
	_check(loaded.begins_with(GameText.t("肉鸽测试配置已导入，选择「继续」或「重开」应用。")) and loaded.length() > GameText.t("肉鸽测试配置已导入，选择「继续」或「重开」应用。").length() and field.value == 48.0,
		"Older configs ignore the retired vine length and preserve current values for missing Boss fields")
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
