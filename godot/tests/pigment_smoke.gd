extends SceneTree

const EXPERIMENT := preload("res://scenes/pigment_experiment.tscn")
const WHITE := ShooterColor.Hue.WHITE
const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const BLUE := ShooterColor.Hue.BLUE
const BLACK := ShooterColor.Hue.BLACK

var _round: Node2D
var _player: ShooterPlayer
var _enemies: Node2D
var _pickups: Node2D
var _projectiles: Node2D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func() -> void: quit(1))
	if change_scene_to_packed(EXPERIMENT) != OK:
		quit(1)
		return
	await scene_changed
	_bind_round()
	_check_matrix()
	await _check_switch_and_knife()
	await _check_shield_and_projectiles()
	await _check_replenishment()
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		_set_pigment(hue, 0.0)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == WHITE and is_zero_approx(_player.player_state.switch_cooldown),
		"With all pigment empty, Shift leaves the white fallback active")
	_player.take_damage(_player.health)
	await _key(KEY_R)
	_bind_round()
	_check(_player.combat_color == WHITE and _player.health == 100.0
		and _pickups.get_child_count() == 6, "Restart restores the white start and all barrels")
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		_check(_player.pigment_amount(hue) == 100.0, "Restart refills pigment %d" % hue)
	print("Pigment smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _bind_round() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_enemies = _round.get_node("World/Enemies")
	_pickups = _round.get_node("World/Pickups")
	_projectiles = _round.get_node("World/Projectiles")
	var timer: Timer = _round.get_node("World/SpawnTimer")
	timer.stop()


func _check_matrix() -> void:
	var matrix := [
		[2.5, 10.0, 10.0, 10.0, 5.0],
		[10.0, 2.5, 20.0, 5.0, 5.0],
		[10.0, 5.0, 2.5, 20.0, 5.0],
		[10.0, 20.0, 5.0, 2.5, 5.0],
		[15.0, 20.0, 20.0, 20.0],
	]
	for attack: ShooterColor.Hue in [WHITE, RED, GREEN, BLUE, BLACK]:
		for target: ShooterColor.Hue in [WHITE, RED, GREEN, BLUE, BLACK]:
			if attack == BLACK and target == BLACK:
				continue
			_check(ShooterColor.pigment_damage(10, attack, target) == matrix[attack][target],
				"Stage 1 matchup %d against %d" % [attack, target])


func _check_switch_and_knife() -> void:
	_check(_player.combat_color == WHITE and _player.move_speed == 260.0,
		"The player starts white at the existing movement speed")
	_check(_enemies.get_child_count() == 0, "Random mode starts clean until its first timed spawn")
	var white := _spawn(Vector2(298, 135), false, WHITE)
	var black := _spawn(Vector2(930, 135), false, BLACK)
	_check(white.combat_color == WHITE and white.health == 40.0 and white.attack_damage == 8
		and black.combat_color == BLACK and black.health == 60.0 and black.attack_damage == 12
		and black.move_speed == 80.0 and white.move_speed == 80.0, "White and black controls use the planned melee stats")
	for node in _enemies.get_children():
		node.queue_free()

	_player.position = Vector2(144, 283)
	await _ticks(2)
	_check(_player.combat_color == WHITE, "Standing in an old color zone does not switch color")
	_player.position = Vector2(512, 354)
	await _key(KEY_SHIFT, KEY_LOCATION_RIGHT)
	_check(_player.combat_color == WHITE, "Right Shift does not switch color")
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == RED and _player.pigment_amount(RED) == 100.0,
		"Left Shift switches immediately without spending pigment")
	var started_cooldown: float = _player.player_state.switch_cooldown
	_check(started_cooldown > 0.45 and started_cooldown <= 0.5,
		"A successful switch starts the half-second cooldown")
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == RED, "The cooldown rejects an early second switch")
	await _key(KEY_ESCAPE)
	var paused_cooldown: float = _player.player_state.switch_cooldown
	await _ticks(8)
	_check(paused and _player.player_state.switch_cooldown == paused_cooldown,
		"The visible cooldown is driven by the paused gameplay timer")
	await _key(KEY_ESCAPE)

	var target := _spawn(Vector2(570, 354), false, GREEN)
	_aim(target.position)
	_set_pigment(RED, 1.0)
	await _click_knife()
	_check(target.health == 20.0 and _player.pigment_amount(RED) == 0.0 and _player.combat_color == WHITE,
		"One point still pays for a full red knife hit before returning white")
	await _ticks(32)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == GREEN, "Empty red is skipped")
	target.combat_color = BLUE
	_set_pigment(GREEN, 2.0)
	await _click_knife()
	_check(not is_instance_valid(target) and _player.pigment_amount(GREEN) == 0.0
		and _player.combat_color == WHITE, "Exactly two points allow the last complete green hit")
	await _ticks(33)
	_aim(Vector2(580, 354))
	Input.action_press("melee")
	await _ticks(2)
	Input.action_release("melee")
	_check(_projectiles.get_child_count() == 0 and _player.get("_attack_cooldown") == 0.0,
		"The old right-click attack and left-click shot are inactive")

	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == BLUE, "With red and green empty, the cycle reaches blue")
	_player.position = Vector2(420, 365)
	_aim(Vector2(350, 365))
	await _click_knife()
	_check(_player.pigment_amount(BLUE) == 98.0, "A missed knife attack still spends two pigment")
	await _ticks(31)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == BLUE and is_zero_approx(_player.player_state.switch_cooldown),
		"When blue is the only available color, Shift keeps it without starting cooldown")
	_set_pigment(RED, 1.0)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == RED, "Blue wraps directly to red")
	_set_pigment(RED, 0.0)


func _check_shield_and_projectiles() -> void:
	await _ticks(31)
	_set_pigment(RED, 100.0)
	_player.position = Vector2(512, 354)
	var first_hit := _player.health
	_round.call("_spawn_projectile", Vector2(494, 354), Vector2.RIGHT, false, 10, RED)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == RED and _player.health == first_hit - 2.5
		and _player.pigment_amount(RED) == 92.5, "The same-frame shift precedes projectile impact")
	var health_text: Label = _round.get_node("HUD/Status/HealthText")
	_check(health_text.text.contains("97.5"), "HUD shows fractional health")

	_set_pigment(RED, 7.5)
	_player.receive_attack(10, RED, Vector2.LEFT)
	_check(_player.health == first_hit - 5.0 and _player.combat_color == WHITE
		and _player.pigment_amount(RED) == 0.0, "Exact shield depletion absorbs 7.5 and returns white")
	_set_pigment(RED, 4.0)
	await _ticks(181)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_player.receive_attack(10, RED, Vector2.LEFT)
	_check(_player.health == first_hit - 11.0 and _player.combat_color == WHITE
		and _player.pigment_amount(RED) == 0.0, "Four pigment absorbs four of the incoming ten")

	await _ticks(181)
	_player.position = Vector2(512, 354)
	var ranged := _spawn(Vector2(350, 354), true, GREEN)
	_check(ranged.health == 30.0 and ranged.attack_damage == 8 and ranged.attack_interval == 1.5
		and ranged.move_speed == 80.0, "Ranged experiment stats follow the plan")
	ranged.facing = Vector2.RIGHT
	ranged.call("_attack")
	var projectile := _projectiles.get_child(0) as ShooterProjectile
	ranged.combat_color = RED
	_check(projectile.combat_color == GREEN, "Projectile keeps the launch color")
	_set_pigment(GREEN, 10.0)
	await _ticks(18)
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	await _ticks(17)
	_check(_player.combat_color == GREEN and _player.health == first_hit - 13.0
		and _player.pigment_amount(GREEN) == 4.0, "Impact reads the defender's new color")
	ranged.queue_free()


func _check_replenishment() -> void:
	var baseline := _pickups.get_child_count()
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var enemy := _spawn(Vector2(850, 372), false, hue)
		var point := enemy.global_position
		enemy.take_damage(enemy.health)
		var drop := _pickups.get_child(-1) as ShooterPickup
		_check(drop.kind == ShooterPickup.Kind.PIGMENT and drop.pigment_color == hue
			and drop.amount == 8 and drop.heal_amount == 25 and drop.global_position == point,
			"Enemy hue %d drops eight matching pigment and twenty-five healing" % hue)
		_set_pigment(hue, 25.0)
		_player.take_damage(30.0)
		var before := _player.health
		_player.position = point
		await _ticks(2)
		_check(_player.pigment_amount(hue) == 33.0 and _player.combat_color == GREEN
			and _player.health == before + 25.0 and _pickups.get_child_count() == baseline,
			"Drops refill their own slots and heal once")
		_player.position = Vector2(512, 354)
		await _ticks(1)

	for hue: ShooterColor.Hue in [WHITE, BLACK]:
		var enemy := _spawn(Vector2(850, 372), false, hue)
		enemy.take_damage(enemy.health)
		await _ticks(2)
		_check(_pickups.get_child_count() == baseline, "Enemy hue %d yields no pigment" % hue)

	await _check_heal_only_drop()
	var barrels := _pickups.get_children()
	var health_before_barrels := _player.health
	for item in barrels:
		var barrel := item as ShooterPickup
		if barrel.kind != ShooterPickup.Kind.PIGMENT_BARREL:
			continue
		var hue := barrel.pigment_color
		_set_pigment(hue, 100.0)
		_player.position = barrel.position
		await _ticks(2)
		_check(is_instance_valid(barrel) and barrel.amount == 40, "A full slot leaves the barrel intact")
		if hue == RED:
			await _key(KEY_ESCAPE)
			_set_pigment(hue, 50.0)
			await _ticks(2)
			_check(paused and is_instance_valid(barrel) and _player.pigment_amount(hue) == 50.0,
				"Pause prevents contact from collecting a barrel")
			await _key(KEY_ESCAPE)
		else:
			_set_pigment(hue, 85.0)
		await _ticks(2)
		_check(not is_instance_valid(barrel)
			and _player.pigment_amount(hue) == (90.0 if hue == RED else 100.0),
			"Barrel adds up to forty once and caps at one hundred")
	_check(_player.health == health_before_barrels, "Barrels only refill pigment")


func _check_heal_only_drop() -> void:
	var point := Vector2(850, 372)
	_player.heal(100)
	_set_pigment(RED, 100.0)
	var enemy := _spawn(point, false, RED)
	enemy.take_damage(enemy.health)
	var drop := _pickups.get_child(-1) as ShooterPickup
	_player.position = point
	await _ticks(2)
	_check(is_instance_valid(drop), "Full health and full matching pigment leave the drop intact")
	_player.take_damage(10.0)
	await _ticks(2)
	_check(not is_instance_valid(drop) and _player.health == 100.0,
		"Full pigment still allows healing, capped at maximum health")

	enemy = _spawn(point, false, RED)
	enemy.take_damage(enemy.health)
	drop = _pickups.get_child(-1) as ShooterPickup
	_set_pigment(RED, 90.0)
	await _ticks(2)
	_check(not is_instance_valid(drop) and _player.health == 100.0
		and _player.pigment_amount(RED) == 98.0, "Full health still allows pigment pickup")

	await _key(KEY_ESCAPE)
	var menu: ShooterExperimentMenu = _round.get_node("HUD/ExperimentMenu")
	var tabs := menu.find_child("Tabs", true, false) as TabContainer
	tabs.current_tab = 1
	var healing := menu.find_child("DropHealing", true, false) as SpinBox
	_check(healing.is_visible_in_tree(), "The combined drop healing is adjustable in the pause menu")
	healing.value = 7
	await _key(KEY_ESCAPE)
	enemy = _spawn(point, false, RED)
	enemy.take_damage(enemy.health)
	drop = _pickups.get_child(-1) as ShooterPickup
	_player.take_damage(20.0)
	await _ticks(2)
	_check(not is_instance_valid(drop) and _player.health == 87.0
		and _player.pigment_amount(RED) == 100.0, "A new drop uses the adjusted healing value")


func _spawn(at: Vector2, ranged: bool, hue: ShooterColor.Hue) -> ShooterEnemy:
	var enemy := _round.call("_spawn_enemy", at, ranged, hue) as ShooterEnemy
	enemy.set_physics_process(false)
	return enemy


func _set_pigment(hue: ShooterColor.Hue, amount: float) -> void:
	_player.call("_set_pigment", hue, amount)


func _aim(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _click_knife() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await _ticks(1)


func _key(key: Key, location: KeyLocation = KEY_LOCATION_UNSPECIFIED) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.location = location
		event.pressed = pressed
		event.shift_pressed = key == KEY_SHIFT and pressed
		Input.parse_input_event(event)
		await _ticks(1)


func _ticks(count: int) -> void:
	for _frame in range(count):
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAILED: " + description)
