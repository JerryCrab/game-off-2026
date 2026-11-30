extends SceneTree

const ATTACK := preload("res://resources/upgrades/attack.tres")
const SPEED := preload("res://resources/upgrades/attack_rate.tres")
const MOVE := preload("res://resources/upgrades/move_speed.tres")
const AUTOMATIC := preload("res://resources/weapons/automatic.tres")
const SHOTGUN := preload("res://resources/weapons/shotgun.tres")
const SWORD := preload("res://resources/weapons/sword.tres")
const ROOMS := preload("res://scripts/rogue_rooms.gd")

var _round: Node2D
var _player: ShooterPlayer
var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		push_error("Upgrade test timed out")
		quit(1))
	_check_inventory()
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	await scene_changed
	_bind()
	_check_default_pool()
	await _clear_room([ATTACK, SPEED])
	var picks := _pickups()
	_check(picks.size() == 2, "Normal wave completion drops exactly two upgrades")
	if picks.size() != 2:
		quit(1)
		return
	_check(picks[0].upgrade.id != picks[1].upgrade.id, "Room offers have distinct IDs")
	_check(is_zero_approx(_player.player_state.upgrades.modifier(ShooterUpgrade.ATTACK_DAMAGE)),
		"Offering an upgrade does not apply it")
	await _press_collect()
	_check(_pickups().size() == 2, "Remote selection is rejected")
	await _take(ATTACK.id)
	_check(_pickups().is_empty() and not is_instance_valid(picks[0]) and not is_instance_valid(picks[1]),
		"Choosing one removes both pickups")
	_check(_stacks(ATTACK) == 1 and _stacks(SPEED) == 0, "Exactly one reward is granted")
	_check(_round.get_node("HUD/RogueHUD/UpgradeInventory").find_child("attack", true, false) != null,
		"Chosen reward shows its HUD icon")
	_round.set("carry_enabled", false)
	_player.global_position = RogueArena.EXIT_DOOR.get_center()
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("2") and _stacks(ATTACK) == 1,
		"Taking the exit advances and preserves upgrades with ordinary carry off")
	var speed_button := _round.get_node("HUD/RogueMenu").find_child("Grant_attack_rate", true, false) as Button
	_round.call("_open_menu")
	speed_button.pressed.emit()
	_round.call("_close_menu")
	_check(_stacks(SPEED) == 1, "Esc debug button grants the same inventory resource")
	_check_effective_stats()
	_round.call("_choose_room", ROOMS.index_of("2"))
	await scene_changed
	_bind()
	_check(_stacks(ATTACK) == 1 and _stacks(SPEED) == 0,
		"Room restart restores the independent entry snapshot")
	_round.call("_choose_room", ROOMS.index_of("1"))
	await scene_changed
	_bind()
	await _clear_room()
	_check(_pickups().is_empty(), "Revisiting a claimed room cannot grant another choice")
	_round.call("_choose_room", ROOMS.index_of("3"))
	await scene_changed
	_bind()
	_round.call("_grant_test_upgrade", SPEED.id)
	await _clear_room([ATTACK, SPEED])
	await _take(ATTACK.id)
	_check(_stacks(ATTACK) == 2 and _stacks(SPEED) == 1, "Room rewards stack after previous grants")
	_player.take_damage(_player.health)
	_round.call("_respawn_at_checkpoint")
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("3") and _stacks(ATTACK) == 1 and _stacks(SPEED) == 0,
		"Death restores the checkpoint inventory")
	await _clear_room([ATTACK, SPEED])
	_check(_pickups().size() == 2, "Checkpoint rollback restores reward eligibility")
	await _take(SPEED.id)
	_check(_stacks(SPEED) == 1 and _stacks(ATTACK) == 1, "Both reward types can be picked and coexist")
	_round.call("_choose_room", ROOMS.index_of("4"))
	await scene_changed
	_bind()
	await _clear_room()
	_player.global_position = RogueArena.BRANCH_DOOR.get_center()
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("S") and _stacks(SPEED) == 1 and _stacks(ATTACK) == 1,
		"Entering the hidden branch carries the upgrades")
	await _clear_room([SPEED, MOVE])
	_check(_pickups().size() == 2, "Clearing the optional vault also offers a reward")
	await _take(MOVE.id)
	_check(_stacks(MOVE) == 1 and _stacks(SPEED) == 1, "Picking move speed only adds the selected upgrade")
	_check(_round.get_node("HUD/RogueHUD/UpgradeInventory").find_child("move_speed", true, false) != null,
		"Move speed reward shows its HUD icon")
	_player.global_position = RogueArena.EXIT_DOOR.get_center()
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("5") and _stacks(MOVE) == 1,
		"Vault reward carries to the final boss")
	var move_button := _round.get_node("HUD/RogueMenu").find_child("Grant_move_speed", true, false) as Button
	_round.call("_open_menu")
	move_button.pressed.emit()
	_round.call("_close_menu")
	_player.weapon = AUTOMATIC
	var expected_speed := _player.move_speed * 1.1
	_check(_stacks(MOVE) == 2 and is_equal_approx(_player.movement_speed_limit(false), expected_speed),
		"The Esc button adds a second +5% stack")
	_check(is_equal_approx(_player.movement_speed_limit(true),
		expected_speed * _player.configured_weapon().firing_move_scale),
		"Firing applies the weapon multiplier to the boosted movement speed")
	Input.action_press("move_down")
	for frame in range(20):
		await physics_frame
	Input.action_release("move_down")
	var stats := _round.get_node("HUD/RogueHUD/WeaponStats") as Label
	_check(is_equal_approx(_player.velocity.y, expected_speed)
		and stats.text.contains("移速  %s px/s" % ShooterRogueHUD._number(expected_speed)),
		"Actual movement and the HUD agree on the boosted speed")
	_round.call("_start_new_run")
	await scene_changed
	_bind()
	_check(_player.player_state.upgrades.snapshot().is_empty(), "New run starts without upgrades")
	await _clear_room()
	_check(_pickups().size() == 2, "New run resets claimed-room markers")
	print("Rogue upgrade smoke checks: %d total, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _check_inventory() -> void:
	var inventory := ShooterUpgradeInventory.new()
	var capped := ShooterUpgrade.new()
	capped.id = &"capped"
	capped.attack_damage = 2.0
	var pool: Array[ShooterUpgrade] = [ATTACK, SPEED, capped, ATTACK]
	_check(inventory.grant(capped) and not inventory.grant(capped), "Resource stack cap is enforced")
	_check(inventory.grant(ATTACK) and inventory.grant(ATTACK)
		and inventory.modifier(ShooterUpgrade.ATTACK_DAMAGE) == 2.0
		and is_equal_approx(inventory.modifier(ShooterUpgrade.DAMAGE_SCALE), 0.2), "Stat modifiers accumulate across upgrades")
	var snapshot := inventory.snapshot()
	_check(inventory.remove(ATTACK.id) and inventory.stacks(ATTACK.id) == 1, "Removing one stack updates inventory")
	inventory.clear()
	inventory.restore(snapshot, pool)
	_check(inventory.stacks(ATTACK.id) == 2 and inventory.stacks(capped.id) == 1, "Snapshot restores by stable ID")
	var pair := inventory.draw_pair(pool)
	_check(pair.size() == 2 and pair[0].id != pair[1].id and capped not in pair,
		"Random draws filter duplicates and capped upgrades")


func _check_default_pool() -> void:
	var pool: Array[ShooterUpgrade] = _round.upgrade_pool
	_check(pool.size() == 10 and ATTACK in pool and SPEED in pool and MOVE in pool,
		"The production reward pool includes the ten common abilities")
	var combinations: Dictionary[String, bool]
	var distinct_pairs := true
	var inventory := _player.player_state.upgrades
	seed(524)
	for draw in range(64):
		var pair := inventory.draw_pair(pool)
		if pair.size() != 2 or pair[0].id == pair[1].id:
			distinct_pairs = false
			continue
		var ids: Array[String] = [String(pair[0].id), String(pair[1].id)]
		ids.sort()
		combinations["/".join(ids)] = true
	randomize()
	_check(distinct_pairs and combinations.size() >= 10,
		"Repeated draws from the default pool produce many distinct pairs")


func _check_effective_stats() -> void:
	for item: ShooterWeapon in [ShooterPlayer.DEFAULT_WEAPON, AUTOMATIC, SWORD, SHOTGUN]:
		_player.weapon = item
		var weapon := _player.configured_weapon()
		var state := _player.player_state
		_check(is_equal_approx(state.weapon_output(weapon), weapon.damage * 1.1)
			and is_equal_approx(state.attack_interval(weapon), weapon.interval / 1.1)
			and is_equal_approx(state.attack_windup(weapon), weapon.windup / 1.1),
			"Weapon %s uses its base stats plus active upgrades" % item.title)
	_player.weapon = AUTOMATIC
	var automatic := _player.configured_weapon()
	var shots: Array[float] = []
	_player.weapon_projectile_requested.connect(
		func(_at: Vector2, _aim: Vector2, damage: float, _hue: int, _speed: float, _reach: float) -> void:
			shots.append(damage))
	_player.call("_update_weapon_attack", 1.0 / 60.0, true)
	_check(not shots.is_empty() and is_equal_approx(shots[0], automatic.damage * 1.1)
		and is_equal_approx(_player.get("_attack_cooldown"), automatic.interval / 1.1),
		"Combat uses the boosted projectile damage and shortened cooldown")
	_player.player_state.weakness_left = 1.0
	_check(is_equal_approx(_player.weapon_output(automatic),
		automatic.damage * 1.1 * _player.experiment_settings.weakness_dealt),
		"Weakness scales upgraded damage")


func _bind() -> void:
	_round = current_scene as Node2D
	_round.set("god_mode", true)
	_player = _round.get_node("BattleViewport/World/Player")


func _clear_room(pool: Array[ShooterUpgrade] = []) -> void:
	# Pin the pool only for scenarios that must pick a particular upgrade.
	if not pool.is_empty():
		_round.upgrade_pool = pool
	for frame in range(720):
		if _round.get("_cleared"):
			return
		_player.refill_pigments()
		var boss := _round.get("_boss") as ShooterRogueBoss
		if is_instance_valid(boss) and boss.health > 0.0:
			boss.take_damage(boss.health)
		_round.call("_kill_all_enemies")
		await physics_frame
	_check(false, "Room should clear after all waves")


func _take(id: StringName) -> void:
	for pick in _pickups():
		if pick.upgrade.id == id:
			_player.global_position = pick.global_position
			await _press_collect()
			return
	_check(false, "Requested example should be offered")


func _press_collect() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.pressed = true
	Input.parse_input_event(key)
	await physics_frame
	await physics_frame
	key.pressed = false
	Input.parse_input_event(key)
	await physics_frame


func _pickups() -> Array[ShooterUpgradePickup]:
	return (_round.get("_upgrade_pickups") as Array[ShooterUpgradePickup]).duplicate()


func _stacks(upgrade: ShooterUpgrade) -> int:
	return _player.player_state.upgrades.stacks(upgrade.id)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error(description)
