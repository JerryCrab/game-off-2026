extends SceneTree

const EXPERIMENT := preload("res://scenes/pigment_experiment.tscn")
const WHITE := ShooterColor.Hue.WHITE
const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const KIND := ShooterWeapon.Kind

var _round: Node2D
var _player: ShooterPlayer
var _samples: Node2D
var _enemies: Node2D
var _projectiles: Node2D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void: quit(1))
	if change_scene_to_packed(EXPERIMENT) != OK:
		quit(1)
		return
	await scene_changed
	_bind_round()
	for node in _enemies.get_children():
		node.queue_free()
	await _ticks(2)
	_check_resources()
	await _test_knife()
	await _test_pistol_and_swap_cooldown()
	await _test_automatic()
	await _test_sword()
	await _test_shotgun()
	await _test_weapon_damage_and_last_pigment()

	_player.take_damage(_player.health)
	await _key(KEY_R)
	_bind_round()
	_check(_player.weapon.kind == KIND.KNIFE and _sample("Shotgun").weapon.kind == KIND.SHOTGUN,
		"Restart restores the initial loadout and ground samples")
	print("Weapon smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _bind_round() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_samples = _round.get_node("World/WeaponSamples")
	_enemies = _round.get_node("World/Enemies")
	_projectiles = _round.get_node("World/Projectiles")
	var timer: Timer = _round.get_node("World/SpawnTimer")
	timer.stop()


func _check_resources() -> void:
	var values := {
		"Knife": [10, 0.30, 2, 72.0, 0, 0.0],
		"Sword": [18, 0.70, 4, 144.0, 0, 0.0],
		"Pistol": [10, 0.35, 3, 576.0, 1, 864.0],
		"Automatic": [4, 0.10, 1, 480.0, 1, 960.0],
		"Shotgun": [6, 0.90, 10, 240.0, 6, 720.0],
	}
	_check(_samples.get_child_count() == 5 and _player.weapon.kind == KIND.KNIFE,
		"All five weapons are present, with the knife equipped")
	for title: String in values:
		var weapon := _sample(title).weapon
		_check([weapon.damage, weapon.interval, weapon.pigment_cost, weapon.reach,
			weapon.projectile_count, weapon.projectile_speed] == values[title], title + " matches the plan")


func _test_knife() -> void:
	var origin := Vector2(400, 365)
	_player.position = origin
	await _key(KEY_E)
	_check(_player.weapon.kind == KIND.KNIFE, "E in empty space leaves the loadout alone")
	var hostile := _projectile_at(Vector2(450, 365), Vector2.LEFT, false)
	var friendly := _projectile_at(Vector2(455, 365), Vector2.RIGHT, true)
	var behind := _projectile_at(Vector2(350, 365), Vector2.LEFT, false)
	_aim(Vector2(530, 365))
	await _click()
	_check(not is_instance_valid(hostile) and is_instance_valid(friendly) and is_instance_valid(behind),
		"The knife intercepts only hostile shots inside its swing")
	_check(is_equal_approx(_player.position.x, origin.x + 16.0), "Knife swing dashes sixteen pixels")
	await _clear_projectiles()
	await _ticks(20)
	_player.position = Vector2(631, 260)
	var covered := _projectile_at(Vector2(650, 260), Vector2.RIGHT, false)
	covered.set_physics_process(false)
	_aim(Vector2(800, 260))
	await _click()
	_check(_player.position.x <= 636.1, "The knife dash stops against walls")
	_check(is_instance_valid(covered), "The knife cannot intercept a shot behind a wall")
	await _clear_projectiles()
	await _ticks(20)


func _test_pistol_and_swap_cooldown() -> void:
	var pistol := _sample("Pistol")
	_player.position = pistol.global_position
	await _ticks(2)
	var hint: Label = _round.get_node("HUD/WeaponHint")
	_check(hint.visible and hint.text.contains(GameText.t("手枪")) and hint.text.contains("3"),
		"The nearby pickup prompt names the handgun and its pigment cost")
	await _key(KEY_E)
	_check(_player.weapon.kind == KIND.PISTOL and pistol.weapon.kind == KIND.KNIFE,
		"Picking up the handgun leaves the original knife at that exchange point")
	await _key(KEY_E)
	_check(_player.weapon.kind == KIND.KNIFE and pistol.weapon.kind == KIND.PISTOL,
		"The player can recover the old weapon in place")
	await _key(KEY_E)
	var origin := Vector2(90, 400)
	_player.position = origin
	_player.combat_color = RED
	_set_red(50.0)
	_aim(Vector2(900, 400))
	await _click()
	var shot := _projectiles.get_child(0) as ShooterProjectile
	_check(shot.combat_color == RED and shot.damage == 10 and shot.launch_speed == 864.0
		and shot.direction.is_equal_approx(Vector2.RIGHT) and _player.pigment_amount(RED) == 47.0,
		"Handgun fires one accurate shot and spends three red pigment")
	await _equip("Automatic")
	_player.combat_color = WHITE
	Input.action_press("shoot")
	await _ticks(3)
	Input.action_release("shoot")
	_check(_projectiles.get_child_count() == 1, "Switching to automatic cannot bypass handgun cooldown")
	_check(shot.combat_color == RED and shot.damage == 10 and shot.launch_speed == 864.0,
		"Changing weapon and color leaves the existing shot intact")
	var target := _spawn_enemy(Vector2(705, 400), GREEN)
	await _ticks(48)
	_check(not is_instance_valid(shot) and target.health == target.max_health,
		"The handgun shot expires before an enemy beyond 576 pixels")
	target.queue_free()


func _test_automatic() -> void:
	_player.position = Vector2(140, 402)
	_aim(Vector2(900, 402))
	_player.combat_color = RED
	_set_red(100.0)
	var directions: Array[Vector2] = []
	var shot_times: Array[int] = []
	var collect := func(_p: Vector2, dir: Vector2, _d: float, _c: ShooterColor.Hue,
			_speed: float, _r: float) -> void:
		directions.append(dir)
		shot_times.append(Engine.get_physics_frames())
	_player.weapon_projectile_requested.connect(collect)
	seed(20261123)
	Input.action_press("move_right")
	Input.action_press("shoot")
	await _ticks(46)
	_check(is_equal_approx(_player.velocity.length(), 221.0), "Automatic fire reduces movement speed")
	Input.action_release("shoot")
	await _ticks(2)
	_check(is_equal_approx(_player.velocity.length(), 260.0), "Releasing fire restores movement speed")
	Input.action_release("move_right")
	var spread_widened := false
	var valid_cadence := true
	for index in range(1, directions.size()):
		var deviation := absf(rad_to_deg(directions[index].angle()))
		spread_widened = spread_widened or deviation > 0.2
		valid_cadence = valid_cadence and deviation <= 4.01 and shot_times[index] - shot_times[index - 1] == 6
	_check(directions.size() >= 7 and directions[0].is_equal_approx(Vector2.RIGHT)
		and spread_widened and valid_cadence, "Automatic shots widen within eight degrees at 0.1 s cadence")
	_check(_player.pigment_amount(RED) == 100.0 - directions.size(),
		"Automatic fire consumes one pigment per shot")
	await _ticks(8)
	await _click()
	_check(directions[-1].is_equal_approx(Vector2.RIGHT), "The next automatic burst starts with zero spread")
	_player.weapon_projectile_requested.disconnect(collect)
	await _clear_projectiles()
	await _ticks(10)


func _test_sword() -> void:
	await _equip("Sword")
	_player.position = Vector2(513, 300)
	_player.combat_color = WHITE
	_set_red(100.0)
	var enemy := _spawn_enemy(Vector2(622, 300), GREEN)
	_aim(enemy.position)
	await _click()
	_check(enemy.health == 40.0 and _player.get("_weapon_windup") > 0.0,
		"Sword starts a visible windup before applying damage")
	var nearby := _sample("Knife")
	var saved_position := nearby.position
	nearby.global_position = _player.global_position
	await _key(KEY_E)
	_check(_player.weapon.kind == KIND.SWORD, "E cannot cancel sword windup")
	nearby.position = saved_position
	await _key(KEY_SHIFT, KEY_LOCATION_LEFT)
	await _ticks(17)
	_check(_player.combat_color == RED and _player.pigment_amount(RED) == 96.0 and enemy.health == 4.0,
		"Sword uses the post-switch color and four pigment when its swing actually releases")
	# The target stays still until impact, then physics advances its knockback.
	enemy.set_physics_process(true)
	await _ticks(8)
	_check(enemy.position.x > 622.0 and enemy.position.x <= 636.1,
		"Sword knockback moves the enemy without pushing it through a wall")
	enemy.queue_free()
	await _ticks(35)


func _test_shotgun() -> void:
	await _equip("Shotgun")
	_player.position = Vector2(47, 400)
	_player.combat_color = RED
	_set_red(3.0)
	_aim(Vector2(900, 400))
	await _click()
	var all_red := true
	for node in _projectiles.get_children():
		var pellet := node as ShooterProjectile
		all_red = all_red and pellet.combat_color == RED and pellet.damage == 6 and pellet.launch_speed == 720.0
	_check(_projectiles.get_child_count() == 6 and all_red
		and _player.combat_color == WHITE and _player.pigment_amount(RED) == 0.0,
		"Three pigment pays for all six full red pellets before returning to white")
	var first := _projectiles.get_child(0) as ShooterProjectile
	var last := _projectiles.get_child(-1) as ShooterProjectile
	_check(is_equal_approx(rad_to_deg(first.direction.angle_to(last.direction)), 30.0),
		"Shotgun pellets occupy the full thirty-degree fan")
	_check(_player.position.x < 47.0 and _player.position.x >= 37.9,
		"Shotgun recoil moves back and stops at the wall")
	await _ticks(22)
	_check(_projectiles.get_child_count() == 0, "All pellets expire at shotgun range")


func _test_weapon_damage_and_last_pigment() -> void:
	await _ticks(60)
	for kind: ShooterWeapon.Kind in [KIND.KNIFE, KIND.SWORD, KIND.PISTOL, KIND.AUTOMATIC, KIND.SHOTGUN]:
		if _player.weapon.kind != kind:
			for node in _samples.get_children():
				var pickup := node as ShooterWeaponPickup
				if pickup.weapon.kind == kind:
					await _equip(String(pickup.name))
					break
		for hue: ShooterColor.Hue in [WHITE, RED]:
			_player.position = Vector2(120, 400)
			_player.combat_color = hue
			_set_red(0.5)
			var enemy := _spawn_enemy(Vector2(168, 400), GREEN)
			enemy.max_health = 200
			enemy.health = 200.0
			_aim(enemy.position)
			await _click()
			await _ticks(22)
			var damage := _player.weapon.damage * maxi(1, _player.weapon.projectile_count)
			var expected := 200.0 - damage * (2.0 if hue == RED else 1.0)
			var pigment_left := 0.0 if hue == RED else 0.5
			_check(enemy.health == expected and _player.combat_color == WHITE
				and _player.pigment_amount(RED) == pigment_left,
				"%s lands full damage using color %d and correct pigment" % [_player.weapon.title, hue])
			enemy.queue_free()
			await _clear_projectiles()
			await _ticks(56)


func _sample(path: String) -> ShooterWeaponPickup:
	return _samples.get_node(path)


func _equip(path: String) -> void:
	var pickup := _sample(path)
	var expected := pickup.weapon
	_player.position = pickup.global_position
	await _key(KEY_E)
	_check(_player.weapon == expected, "E equips the weapon at " + path)


func _spawn_enemy(at: Vector2, hue: ShooterColor.Hue) -> ShooterEnemy:
	var enemy := _round.call("_spawn_enemy", at, false, hue) as ShooterEnemy
	enemy.set_physics_process(false)
	return enemy


func _projectile_at(at: Vector2, heading: Vector2, friendly: bool) -> ShooterProjectile:
	_round.call("_spawn_projectile", at, heading, friendly, 10, WHITE)
	return _projectiles.get_child(-1) as ShooterProjectile


func _clear_projectiles() -> void:
	for node in _projectiles.get_children():
		node.queue_free()
	await _ticks(2)


func _set_red(amount: float) -> void:
	_player.call("_set_pigment", RED, amount)


func _aim(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _click() -> void:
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
