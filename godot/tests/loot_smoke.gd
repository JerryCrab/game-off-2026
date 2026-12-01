extends SceneTree

const MAIN := preload("res://scenes/main.tscn")

var _round: Node2D
var _player: ShooterPlayer
var _pickups: Node2D
var _enemies: Node2D
var _timer: Timer
var _coin_label: Label
var _pause_menu: ShooterPauseMenu
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func() -> void: quit(1))
	if change_scene_to_packed(MAIN) != OK:
		quit(1)
		return
	await scene_changed
	_bind_round()
	_check(_coin_label.text == GameText.f("金币  %d", 0), "A round starts with no coins")

	await _key(KEY_ESCAPE)
	_loot_input("drop_chance").value = 0
	_check(_player.tuning.drop_chance == 50, "Drop edits are pending during pause")
	await _key(KEY_ESCAPE)
	var enemy := _spawn(ShooterTuning.SpawnMode.MELEE_ONLY)
	enemy.take_damage(enemy.health)
	await _ticks(2)
	_check(_pickups.get_child_count() == 0, "Zero chance disables drops")

	await _key(KEY_ESCAPE)
	_loot_input("drop_chance").value = 100
	_loot_input("health_drop_share").value = 100
	_loot_input("heal_amount").value = 37
	await _key(KEY_ESCAPE)
	enemy = _spawn(ShooterTuning.SpawnMode.MELEE_ONLY)
	var drop_point := enemy.global_position
	_player.global_position = drop_point - Vector2(60, 80)
	var expected_scale := sqrt(clampf(enemy.scale.x, 0.7, 1.2))
	var world := _enemies.get_parent()
	var bursts_before := world.get_children().filter(func(node: Node) -> bool: return node is ShooterDeathBurst).size()
	enemy.take_damage(enemy.health)
	enemy.take_damage(enemy.max_health)
	var bursts := world.get_children().filter(func(node: Node) -> bool: return node is ShooterDeathBurst)
	var burst := bursts.back() as ShooterDeathBurst if not bursts.is_empty() else null
	_check(bursts.size() == bursts_before + 1 and burst != null and burst.one_shot
		and burst.global_position.is_equal_approx(drop_point),
		"One lethal hit emits exactly one GPU burst at the enemy position")
	var material := burst.process_material as ParticleProcessMaterial if burst else null
	_check(material != null and material.direction.is_equal_approx(Vector3(0.6, 0.8, 0.0)) and material.spread < 90.0,
		"Death fragments fan away from the player at the time of the kill")
	_check(material != null and is_equal_approx(material.scale_min, 1.04 * expected_scale)
		and is_equal_approx(material.scale_max, 2.20 * expected_scale), "Death fragments have double their previous size")
	var health_drop := _pickups.get_child(0) as ShooterPickup
	_check(_pickups.get_child_count() == 1 and health_drop.kind == ShooterPickup.Kind.HEALTH
		and health_drop.amount == 37 and health_drop.global_position == drop_point,
		"A lethal hit creates one configured health pickup at the enemy's position")
	_player.position = drop_point
	await _ticks(2)
	_check(is_instance_valid(health_drop), "Full health leaves the health pickup available")
	await _key(KEY_ESCAPE)
	_player.take_damage(50)
	await _ticks(3)
	_check(is_instance_valid(health_drop) and _player.health == _player.max_health - 50,
		"Pickups do not collect while paused")
	await _key(KEY_ESCAPE)
	_check(not is_instance_valid(health_drop) and _player.health == _player.max_health - 13,
		"Resuming collects the health pickup once")
	var health_bar: ProgressBar = _round.get_node("HUD/Status/HealthBar")
	_check(health_bar.value == _player.health, "Healing updates the health HUD")

	enemy = _spawn(ShooterTuning.SpawnMode.RANGED_ONLY)
	_player.position = enemy.global_position
	enemy.take_damage(enemy.health)
	await _ticks(2)
	_check(_player.health == _player.max_health and _pickups.get_child_count() == 0,
		"Healing clamps at maximum health")

	await _key(KEY_ESCAPE)
	_loot_input("health_drop_share").value = 0
	_loot_input("coin_amount").value = 3
	await _key(KEY_ESCAPE)
	_player.position = Vector2(512, 354)
	enemy = _spawn(ShooterTuning.SpawnMode.RANGED_ONLY)
	enemy.position = Vector2(615, 354)
	enemy.take_damage(enemy.health - 1)
	await _ticks(2)
	_aim(enemy.position)
	Input.action_press("shoot")
	await _ticks(2)
	Input.action_release("shoot")
	await _ticks(12)
	_check(not is_instance_valid(enemy) and _pickups.get_child_count() == 1,
		"A normal player shot triggers loot on a ranged enemy kill")
	var coin := _pickups.get_child(0) as ShooterPickup
	_check(coin.kind == ShooterPickup.Kind.COIN and coin.amount == 3 and _coin_label.text == GameText.f("金币  %d", 0),
		"Coin value is awarded only at pickup")
	Input.action_press("move_right")
	await _ticks(22)
	Input.action_release("move_right")
	_check(not is_instance_valid(coin) and _coin_label.text == GameText.f("金币  %d", 3),
		"Walking over a coin increments the HUD once")

	enemy = _spawn(ShooterTuning.SpawnMode.MELEE_ONLY)
	enemy.take_damage(enemy.health)
	_check(_pickups.get_child_count() == 1, "A second kill leaves an uncollected pickup")
	_player.take_damage(_player.health)
	_check(not _player.heal(50), "A dead player cannot be revived by healing")
	await _key(KEY_R)
	_bind_round()
	_check(_coin_label.text == GameText.f("金币  %d", 0) and _pickups.get_child_count() == 0,
		"Restart clears pickups and the run's coin count")
	await _key(KEY_ESCAPE)
	_check(_loot_input("drop_chance").value == 100 and _loot_input("heal_amount").value == 37
		and _loot_input("health_drop_share").value == 0 and _loot_input("coin_amount").value == 3,
		"Restart preserves all drop settings")
	var reset: Button = _pause_menu.get_node("%Reset")
	reset.pressed.emit()
	await _key(KEY_ESCAPE)
	_check(_player.tuning.drop_chance == 50 and _player.tuning.heal_amount == 25
		and _player.tuning.health_drop_share == 40 and _player.tuning.coin_amount == 1,
		"Restore defaults applies the original drop settings")

	print("Loot smoke checks: %d total, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _bind_round() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_pickups = _round.get_node("World/Pickups")
	_enemies = _round.get_node("World/Enemies")
	_timer = _round.get_node("World/SpawnTimer")
	_timer.stop()
	_coin_label = _round.get_node("HUD/Status/Coins")
	_pause_menu = _round.get_node("HUD/PauseMenu")


func _spawn(mode: ShooterTuning.SpawnMode) -> ShooterEnemy:
	_round.set("spawn_mode", mode)
	_round.call("_try_spawn")
	_timer.stop()
	var enemy := _enemies.get_child(-1) as ShooterEnemy
	enemy.set_physics_process(false)
	return enemy


func _loot_input(field: String) -> SpinBox:
	return _pause_menu.get_node("%LootFields").get_node(field)


func _aim(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _ticks(1)


func _ticks(count: int) -> void:
	for _frame in range(count):
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error("FAILED: " + description)
