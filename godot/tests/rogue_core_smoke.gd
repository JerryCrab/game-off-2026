extends SceneTree

const Rooms := preload("res://scripts/rogue_rooms.gd")
const Move := ShooterRogueBoss.Move
const State := ShooterRogueBoss.State
const Barrage := ShooterRogueCoreBoss.Barrage
const Hue := ShooterColor.Hue
const CENTER := RogueArena.ORIGIN + RogueArena.ROOM.size * 0.5

var _round: Node2D
var _core: ShooterRogueCoreBoss
var _player: ShooterPlayer
var _shots: Array[Dictionary] = []
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60).timeout.connect(func() -> void: quit(1))
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	_round = current_scene
	var menu := _round.find_child("TestEncounter", true, false) as OptionButton
	_check(menu != null and menu.get_item_index(Rooms.Encounter.CORE) >= 0, "Core is selectable in the test room menu")
	_round.call("_choose_encounter", Rooms.Encounter.CORE)
	await scene_changed
	_round = current_scene
	_core = _round.get("_boss")
	_player = _round.find_child("Player", true, false)
	_core._rng.seed = 519
	_core.projectile_requested.connect(_record_shot)
	await _test_chase_and_dash()
	await _test_other_composites()
	await _test_interlude()
	await _test_second_phase()
	print("Rogue core smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _record_shot(at: Vector2, heading: Vector2, _player_shot: bool, _damage: float, hue: ShooterColor.Hue) -> void:
	_shots.append({"at": at, "heading": heading, "hue": hue, "frame": Engine.get_physics_frames()})


func _test_chase_and_dash() -> void:
	_round.set("god_mode", false)
	_core.time_left = 10.0
	_core.global_position = CENTER
	_player.global_position = CENTER + Vector2(-170, 0)
	await _ticks(12)
	_check(_core.global_position.x < CENTER.x - 19.0 and _core.combat_color == Hue.BLACK,
		"Black core advances at its initial chase speed")
	_player.global_position = _core.global_position + Vector2(-45, 0)
	await _ticks(4)
	_check(_player.health < 100.0 and _player.splash_time_left() == 0.0,
		"Phase-one contact damages without applying splash")
	_round.set("god_mode", true)
	_core.global_position = CENTER
	_player.global_position = CENTER + Vector2(250, 0)
	_core.force_move(Move.DASH)
	var before := _core.health
	_core.receive_attack(10, Hue.BLUE)
	_check(_core.combat_color == Hue.RED and _core.health == before - 20.0,
		"Red coating applies its vulnerability as soon as the dash warns")
	await _until(func() -> bool: return _core.state == State.DASH, 70)
	_player.global_position = CENTER + Vector2(115, 165)
	await _until(func() -> bool: return _core._second_wave, 110)
	_check(_core.state == State.DASH and _shots.size() == 10
		and _shots.all(func(shot: Dictionary) -> bool: return shot["hue"] == Hue.GREEN)
		and _shots[2]["heading"] == Vector2.RIGHT and _shots[7]["heading"].x < 0.0,
		"Two green fans fire along both charges, with a new heading at the wall")
	await _until(func() -> bool: return _core.state == State.REST, 160)
	_check(_core.state == State.REST and _core.combat_color == Hue.RED, "Red coating persists through dash recovery")
	_core.clear_attacks()
	await _ticks(2)


func _test_other_composites() -> void:
	_shots.clear()
	_core.force_move(Move.VORTEX)
	var vortex := _core._vortex
	var at := vortex.global_position
	await _until(func() -> bool: return _core._second_wave, 70)
	var second := _core._vortex
	_check(_core.combat_color == Hue.BLUE and second.global_position != at and second.hue == Hue.BLUE
		and RogueArena.ROOM.grow(-second.radius + 0.1).has_point(second.global_position)
		and _shots.size() > 0 and _shots.size() < int(_core.settings["ring_count"]),
		"Blue vortex pair uses distinct random spots and the first red ring has a gap")
	var red_ring := _shots.all(func(shot: Dictionary) -> bool:
		return shot["hue"] == Hue.RED and is_equal_approx(shot["at"].distance_to(at), ShooterRogueCoreBoss.CORE_RADIUS + 5.0))
	_check(red_ring,
		"Red ring spawns around the actual vortex center")
	var first_count := _shots.size()
	await _until(func() -> bool: return _core.state == State.REST, 70)
	_check(_shots.size() > first_count and _core.attack_root.get_child_count() == 2,
		"Second vortex emits another ring while both vortices persist")
	_core.clear_attacks()
	await _ticks(2)
	_core.force_move(Move.LASER)
	var beam := _core._laser
	var end := beam.end
	_player.global_position = CENTER + Vector2(-240, -180)
	await _until(func() -> bool: return _core.state == State.LASER_FIRE, 65)
	var bubbles := _core.attack_root.get_children().filter(func(child: Node2D) -> bool: return child is ShooterRogueBossBubble)
	_check(_core.combat_color == Hue.GREEN and beam.hue == Hue.GREEN and beam.end == end
		and bubbles.size() == 3 and bubbles.all(func(bubble: ShooterRogueBossBubble) -> bool: return bubble.hue == Hue.BLUE),
		"Green laser locks its aim and releases the blue homing bubbles")
	await _until(func() -> bool: return _core._second_wave, 40)
	_check(not is_instance_valid(beam) and _core._laser.hue == Hue.GREEN and _core._laser.warning_left > 0.0
		and _core._laser.end != end, "Second green laser re-aims after the first one ends")


func _test_interlude() -> void:
	_shots.clear()
	_core.global_position = CENTER + Vector2(220, 110)
	_core.receive_attack(10000, Hue.WHITE)
	_check(_core.phase == 1 and _core.state == State.TRANSITION and _core.health == _core.max_health * 0.5
		and _core.combat_color == Hue.BLACK, "Lethal burst locks health at half and starts the invulnerable return")
	_core.receive_attack(30, Hue.WHITE)
	_check(_core.health == _core.max_health * 0.5, "Core is invulnerable while moving to center")
	await _until(func() -> bool: return _core._barrage == Barrage.WARNING, 90)
	var beams := _core._barrage_beams
	_check(_core.global_position.is_equal_approx(CENTER) and beams.size() == 3
		and beams[0].hue == Hue.RED and beams[1].hue == Hue.GREEN and beams[2].hue == Hue.BLUE,
		"Core clears old hazards and warns three colored rays from room center")
	await _until(func() -> bool: return _core._barrage_elapsed >= 3.0, 330)
	var early := _core._barrage_angle
	var start := _core._barrage_start_angle
	_core.receive_attack(30, Hue.WHITE)
	_check(_core.health == _core.max_health * 0.5 and early > start, "Invulnerability holds during the forward sweep")
	await _until(func() -> bool: return _core._barrage_elapsed >= 5.0, 140)
	var peak := _core._barrage_angle
	await _until(func() -> bool: return _core._barrage_elapsed >= 8.0, 200)
	_check(peak - start > deg_to_rad(178.0) and _core._barrage_angle < peak and _core.phase == 1,
		"Lasers rotate half a turn forward, then back while the interlude continues")
	await _until(func() -> bool: return _core.phase == 2, 145)
	var rings: Array[ShooterColor.Hue] = []
	var by_frame := {}
	for shot in _shots:
		var key := Vector2i(shot["frame"], shot["hue"])
		by_frame[key] = int(by_frame.get(key, 0)) + 1
	for key: Vector2i in by_frame:
		if int(by_frame[key]) >= 48:
			rings.append(key.y as ShooterColor.Hue)
	_check(rings == ShooterColor.PIGMENTS and _shots.size() > 3 * 48,
		"Interlude mixes aimed fans with consecutive red, green and blue dense rings")
	var gap_per_radius := 2.0 * sin(PI / int(_core.settings["barrage_ring_count"]))
	var diameter := 2.0 * ShooterFighter.BODY_RADIUS
	_check(gap_per_radius * (ShooterRogueCoreBoss.CORE_RADIUS + 5.0) < diameter
		and gap_per_radius * 270.0 > diameter, "Dense rings only open navigable gaps after travelling outward")
	_check(_core.phase == 2 and _core.attack_root.get_child_count() == 0 and _core.attack_projectiles.is_empty(),
		"Surviving the full barrage removes the beams and starts phase two")
	var before := _core.health
	_core.receive_attack(20, Hue.WHITE)
	_check(_core.health < before and _core.combat_color == Hue.BLACK, "Core can be damaged again, with black defense")


func _test_second_phase() -> void:
	_core.time_left = 10.0
	_core.global_position = CENTER
	_player.global_position = CENTER + Vector2(-285, 0)
	await _ticks(12)
	_check(_core.global_position.x < CENTER.x - 28.0, "Phase-two chase is faster")
	_core.force_move(Move.DASH)
	_check(_core.state == State.REST, "Phase two cannot dash")
	_core.force_move(Move.SEEDS)
	_shots.clear()
	await _until(func() -> bool: return _core.state == State.REST, 65)
	var hues := {}
	for shot in _shots:
		hues[shot["hue"]] = true
	_check(_shots.size() == 5 and hues.size() >= 2 and _core.attack_projectiles.all(
		func(shot: ShooterProjectile) -> bool: return shot.splash_duration == 3.0),
		"Phase-two fan rolls each projectile hue and enables projectile splash")
	var center_shot := _core.attack_projectiles[2]
	for shot in _core.attack_projectiles:
		if shot != center_shot:
			shot.set_physics_process(false)
	var shot_hue := center_shot.combat_color
	_player.global_position = center_shot.global_position + center_shot.direction * 95.0
	_player.combat_color = Hue.WHITE
	_player.health = 100.0
	_round.set("god_mode", false)
	await _ticks(24)
	_check(_player.health < 100.0 and _player.combat_color == shot_hue and _player.splash_time_left() > 0.0,
		"An actual phase-two projectile hit splashes and locks the player")
	_round.set("god_mode", true)
	_core.clear_attacks()
	await _ticks(2)
	_core.force_move(Move.LASER)
	_check(_core._laser.splash_duration == 3.0 and _core._laser.hue in ShooterColor.PIGMENTS,
		"Phase-two aimed laser splashes its selected pigment")
	await _until(func() -> bool: return _core.state == State.REST, 90)
	_core.force_move(Move.BUBBLES)
	await _until(func() -> bool: return _core.state == State.REST, 65)
	_check(_core.attack_root.get_child_count() == 3 and _core.attack_root.get_children().all(
		func(bubble: ShooterRogueBossBubble) -> bool: return bubble.splash_duration == 3.0 and bubble.hue in ShooterColor.PIGMENTS),
		"Phase-two homing bubbles have colored splash")
	_core.clear_attacks()
	await _ticks(2)
	_core.force_move(Move.FIRE_RING)
	_shots.clear()
	await _until(func() -> bool: return _core.state == State.REST, 65)
	_check(_shots.size() == 24 and _shots.all(func(shot: Dictionary) -> bool: return shot["hue"] in ShooterColor.PIGMENTS),
		"Phase-two ring uses independently colored projectiles")
	_core.clear_attacks()
	await _ticks(2)
	await _test_fire_and_summons()


func _test_fire_and_summons() -> void:
	_core.settings["walk_speed"] = 0.0
	_core.time_left = 10.0
	_core.global_position = CENTER
	_player.global_position = CENTER + Vector2(-260, 0)
	_core._fire_left = 0.0
	await _ticks(2)
	var trails := _core._fire_trails
	var field := trails[0]
	_check(trails.size() == 1 and field.radius == 94.0 and field.splash_duration == 3.0 and field.warning > 0.0,
		"Periodic timer launches independently one large fireball with colored splash")
	_round.set("god_mode", false)
	_player.health = 100.0
	_player.combat_color = Hue.WHITE
	_player._splash_left = 0.0
	await _until(func() -> bool: return field.covers(field.global_position), 65)
	_check(_player.combat_color == field.hue and _player.splash_time_left() > 0.0 and _player.health < 100.0,
		"Fireball impact damages and splashes the player with its pigment")
	_player.global_position = CENTER + Vector2(250, 120)
	_core.global_position = field.global_position
	await _ticks(2)
	_check(_core.combat_color == field.hue, "Core adopts the active fire trail's defense color")
	_core.global_position = CENTER
	await _ticks(70)
	_check(_core.combat_color == field.hue, "Core keeps the stain briefly after leaving")
	await _ticks(90)
	_check(_core.combat_color == Hue.BLACK, "Core returns to black when the stain expires")
	_player.health = 100.0
	_player.combat_color = Hue.WHITE
	_player._splash_left = 0.0
	_player.global_position = CENTER + Vector2(46.0, 0.0)
	_core._contact_left = 0.0
	await _ticks(3)
	_check(_player.health == 82.0 and _player.splash_time_left() > 0.0
		and _player.combat_color in ShooterColor.PIGMENTS, "Black phase-two contact splashes a random primary pigment")
	_player.global_position = CENTER + Vector2(250.0, 120.0)
	_round.set("god_mode", true)
	_core.force_move(Move.SUMMON)
	await _until(func() -> bool: return _round.get("_summon_pending"), 70)
	var pending: Array = _round.get("_pending")
	var colored_summons := pending.all(func(spec: Dictionary) -> bool:
		return spec["hue"] in ShooterColor.PIGMENTS and float(spec["splash"]) == 3.0)
	_check(pending.size() == 2 and colored_summons, "Summon previews two normal enemies with random pigments and splash")
	await _until(func() -> bool: return _round.call("_alive_count") == 3, 75)
	_check(_round.call("_alive_count") == 3, "Both summoned enemies become live combatants")
	_core.take_damage(_core.health)
	await _ticks(3)
	var arena := _round.find_child("Arena", true, false) as RogueArena
	_check(not arena.exit_open and _round.call("_alive_count") == 2, "Surviving summons keep the exit closed after boss defeat")
	_round.call("_kill_all_enemies")
	await _ticks(4)
	_check(arena.exit_open, "Defeating the remaining summons opens the exit")


func _until(condition: Callable, limit: int) -> void:
	for frame in limit:
		if condition.call():
			return
		await physics_frame


func _ticks(count: int) -> void:
	for frame in count:
		await physics_frame


func _check(passed: bool, description: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		push_error("FAILED: " + description)
