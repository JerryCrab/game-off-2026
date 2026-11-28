extends SceneTree

const EXPERIMENT := preload("res://scenes/pigment_experiment.tscn")
const PISTOL := preload("res://resources/weapons/pistol.tres")
const SWORD := preload("res://resources/weapons/sword.tres")
const WHITE := ShooterColor.Hue.WHITE
const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const BLUE := ShooterColor.Hue.BLUE

var _round: Node2D
var _player: ShooterPlayer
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
	_bind()
	await _test_offensive_depletion()
	await _test_melee_break_and_weakness()
	await _test_projectile_break_at_wall()
	_player.take_damage(_player.health)
	await _key(KEY_R)
	_bind()
	_check(_player.player_state.weakness_left == 0.0 and _player.player_state.stagger_left == 0.0
		and _player.combat_color == WHITE, "A new round begins without guard break effects")
	print("Guard break smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _bind() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_projectiles = _round.get_node("World/Projectiles")
	var timer: Timer = _round.get_node("World/SpawnTimer")
	timer.stop()


func _test_offensive_depletion() -> void:
	_player.combat_color = RED
	_player.call("_set_pigment", RED, 1.0)
	await _shoot()
	_check(_player.combat_color == WHITE and _player.pigment_amount(RED) == 0.0,
		"The last colored attack still returns to white")
	_check(_player.player_state.weakness_left == 0.0 and _player.player_state.stagger_left == 0.0
		and _remaining("_break_ring_left") == 0.0, "Offensive depletion causes no guard break")


func _test_melee_break_and_weakness() -> void:
	await _ticks(20)
	var origin := Vector2(512, 365)
	_player.position = origin
	_player.combat_color = RED
	_player.call("_set_pigment", RED, 7.5)
	var red_melee := _enemy_at(Vector2(470, 365), RED)
	red_melee.facing = Vector2.RIGHT
	_player.weapon = SWORD
	await _shoot()
	red_melee.call("_attack")
	_check(_player.combat_color == WHITE and _player.pigment_amount(RED) == 0.0
		and _player.health == 97.5, "The breaking hit uses the pre-break damage rules")
	_check(_player.player_state.weakness_left == 3.0 and _player.player_state.stagger_left == 0.5
		and _remaining("_break_ring_left") > 0.0, "A guard break starts weakness, stagger and burst")
	_check(_remaining("_weapon_windup") == 0.0, "Guard break interrupts the unfinished sword swing")
	_player.receive_attack(10, RED)
	_check(_player.health == 82.5, "Stagger grants no immunity and weakness increases incoming damage")

	await _key(KEY_ESCAPE)
	var paused_weakness := _player.player_state.weakness_left
	var paused_stagger := _player.player_state.stagger_left
	var paused_position := _player.position
	await _ticks(8)
	_check(paused and paused_weakness == _player.player_state.weakness_left
		and paused_stagger == _player.player_state.stagger_left and _player.position == paused_position,
		"Pause freezes weakness and knockback")
	await _key(KEY_ESCAPE)

	_player.weapon = PISTOL
	Input.action_press("move_up")
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	await _shoot()
	_check(_player.combat_color == WHITE and _projectiles.get_child_count() == 0
		and _player.position.y == origin.y, "Stagger blocks switching, combat input and walking")
	Input.action_release("move_up")
	await _ticks(ceili(_player.experiment_settings.stagger_duration * 60.0))
	_check(is_equal_approx(_player.position.x, origin.x + 96.0) and _player.position.y == origin.y,
		"Melee guard break pushes the player 96 pixels away from the attacker")

	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	_check(_player.combat_color == GREEN and _player.player_state.weakness_left > 0.0
		and _player.player_state.stagger_left == 0.0,
		"After stagger the player can switch colors while weakness continues")
	var blue_enemy := _enemy_at(Vector2(730, 365), BLUE)
	_aim(blue_enemy.position)
	await _ticks(23)
	await _shoot()
	var weakened_shot := _projectiles.get_child(0) as ShooterProjectile
	_check(weakened_shot.damage == 7.5, "Weakness applies 0.75x damage without rounding")
	await _ticks(16)
	_check(blue_enemy.health == 25.0, "The weakened shot still gets the favorable color multiplier")
	await _ticks(181)
	_check(_player.player_state.weakness_left == 0.0 and _remaining("_break_ring_left") == 0.0,
		"The burst fades and weakness expires")
	await _shoot()
	await _ticks(16)
	_check(blue_enemy.health == 5.0, "Player damage returns to normal after expiry")
	red_melee.queue_free()
	blue_enemy.queue_free()


func _test_projectile_break_at_wall() -> void:
	_player.position = Vector2(45, 400)
	_player.combat_color = RED
	_player.call("_set_pigment", RED, 1.0)
	_round.call("_spawn_projectile", Vector2(68, 400), Vector2.LEFT, false, 10, RED)
	await _ticks(20)
	_check(_player.position.x < 45.0 and _player.position.x >= 37.9,
		"Projectile knockback uses bullet direction and stops at the wall")
	_check(_player.combat_color == WHITE and _player.player_state.weakness_left > 0.0,
		"A projectile can cause a guard break")
	_player.combat_color = GREEN
	_player.call("_set_pigment", GREEN, 4.0)
	var previous_health := _player.health
	_player.receive_attack(10, GREEN, Vector2.LEFT)
	_check(_player.health == previous_health - 9.0 and _player.combat_color == WHITE
		and _player.player_state.weakness_left == 3.0,
		"A repeat break magnifies unabsorbed damage and refreshes weakness")


func _remaining(field: String) -> float:
	return _player.get(field)


func _enemy_at(at: Vector2, hue: ShooterColor.Hue) -> ShooterEnemy:
	var enemy := _round.call("_spawn_enemy", at, false, hue) as ShooterEnemy
	enemy.set_physics_process(false)
	return enemy


func _aim(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _shoot() -> void:
	Input.action_press("shoot")
	await _ticks(1)
	Input.action_release("shoot")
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
