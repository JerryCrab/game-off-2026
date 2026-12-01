extends SceneTree

const ATTACK := preload("res://resources/upgrades/attack.tres")
const SPEED := preload("res://resources/upgrades/attack_rate.tres")
const MOVE := preload("res://resources/upgrades/move_speed.tres")
const AUTOMATIC := preload("res://resources/weapons/automatic.tres")
const SHOTGUN := preload("res://resources/weapons/shotgun.tres")
const SWORD := preload("res://resources/weapons/sword.tres")
const ROOMS := preload("res://scripts/rogue_rooms.gd")
const CFG := preload("res://scripts/rogue_settings.gd")

var _round: Node2D
var _player: ShooterPlayer
var _checks := 0
var _failed := 0


## v0.6.47：文本查表换成英文，不显示的条目为空，英文删掉的占位符不报错。
func _check_game_text() -> void:
	var previous_language := GameText.language()
	GameText.set_language("en")
	_check(GameText.t("小刀") == "Knife" and SWORD.display_title() == "Sword" and ShooterColor.LABELS[ShooterColor.Hue.RED] == "Red",
		"Code literals, weapon resources and color constants read English from the text table")
	_check(GameText.t("射程比枪手远，站在掩体后一个个点掉") == "" and GameText.f("溅色 · 不能换色 %.1fs", 2.5) == "Stained · Can't change color",
		"Unticked entries are empty and dropped placeholders ignore their arguments")
	_check(GameText.f("第 %d 波", 3) == "Wave 3" and GameText.t("没有这条中文") == "没有这条中文",
		"Format strings keep their arguments and unknown text falls back to the original")
	GameText.set_language(previous_language)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		push_error("Upgrade test timed out")
		quit(1))
	_check_inventory()
	_check_game_text()
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	await scene_changed
	_bind()
	_check_default_pool()
	await _check_default_knife_attack()
	# Keep normal and elite random drops separate from the room-choice scenarios.
	CFG.current()["globals"]["ability_drop"] = 0.0
	CFG.current()["globals"]["elite_ability_drop"] = 0.0
	await _clear_room([ATTACK, SPEED])
	var picks := _options()
	_check(paused and picks.size() == 2, "Normal wave completion pauses with two upgrade options")
	if picks.size() != 2:
		quit(1)
		return
	_check(picks[0].id != picks[1].id, "Room offers have distinct IDs")
	_check(is_zero_approx(_player.player_state.upgrades.modifier(ShooterUpgrade.ATTACK_DAMAGE)),
		"Offering an upgrade does not apply it")
	var modal := _round.get_node("HUD/AbilityChoice") as Control
	_check(modal.visible and _round.get("_cleared"), "Choice is presented after clear settlement")
	var reward_audio := _round.get_node("BattleAudio") as ShooterBattleAudio
	var reward_sound_during_pause: Array[bool] = []
	reward_audio.cue_played.connect(func(cue: ShooterBattleAudio.Cue) -> void:
		if cue == ShooterBattleAudio.Cue.PICKUP:
			reward_sound_during_pause.append(paused))
	await _take(ATTACK.id)
	_check(reward_sound_during_pause == [true], "Accepting the reward plays a pickup cue while the choice is paused")
	_check(_options().is_empty() and not paused and not modal.visible,
		"Choosing one closes the modal and resumes")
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
	_round.call("_open_test_menu")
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
	_check(_options().is_empty(), "Revisiting a claimed room cannot grant another choice")
	_round.call("_choose_room", ROOMS.index_of("3"))
	await scene_changed
	_bind()
	_round.call("_grant_test_upgrade", SPEED.id)
	await _clear_room([ATTACK, SPEED])
	var first_attack := _stacks(ATTACK)
	var first_rate := _stacks(SPEED)
	_check(first_attack + first_rate == 3, "The Boss grants one common ability in addition to the room choice")
	await _take(ATTACK.id)
	_check(_stacks(ATTACK) == first_attack + 1 and _stacks(SPEED) == first_rate, "Room rewards stack after previous grants")
	_player.take_damage(_player.health)
	_round.call("_respawn_at_checkpoint")
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("3") and _stacks(ATTACK) == 1 and _stacks(SPEED) == 0,
		"Death restores the checkpoint inventory")
	await _clear_room([ATTACK, SPEED])
	_check(_options().size() == 2, "Checkpoint rollback restores reward eligibility")
	var carried_attack := _stacks(ATTACK)
	var carried_rate := _stacks(SPEED) + 1
	await _take(SPEED.id)
	_check(_stacks(SPEED) == carried_rate and _stacks(ATTACK) == carried_attack, "Both reward types can be picked and coexist")
	_round.call("_choose_room", ROOMS.index_of("4"))
	await scene_changed
	_bind()
	await _clear_room()
	var black_tide_options := _options()
	if not black_tide_options.is_empty():
		await _take(black_tide_options[0].id)
	carried_attack = _stacks(ATTACK)
	carried_rate = _stacks(SPEED)
	var carried_move := _stacks(MOVE)
	_player.global_position = RogueArena.BRANCH_DOOR.get_center()
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("S") and _stacks(SPEED) == carried_rate and _stacks(ATTACK) == carried_attack,
		"Entering the hidden branch carries the upgrades")
	_player.global_position = RogueArena.EXIT_DOOR.get_center()
	await scene_changed
	_bind()
	var returned_arena := _round.get("_rogue_arena") as RogueArena
	_check(_round.get("room_index") == ROOMS.index_of("4") and _round.get("_cleared") and _round.call("_alive_count") == 0
		and returned_arena.exit_open and returned_arena.branch_revealed and _stacks(SPEED) == carried_rate
		and _options().is_empty(),
		"Leaving the vault without beating the Weapon Master returns to the already cleared Stage 4")
	_player.global_position = RogueArena.BRANCH_DOOR.get_center()
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("S"), "The hidden door in the returned Stage 4 leads back into the vault")
	await _clear_room([SPEED, MOVE])
	_check(_options().size() == 2, "Clearing the optional vault also offers a reward")
	await _take(MOVE.id)
	_check(_stacks(MOVE) == carried_move + 1 and _stacks(SPEED) == carried_rate, "Picking move speed only adds the selected upgrade")
	_check(_round.get_node("HUD/RogueHUD/UpgradeInventory").find_child("move_speed", true, false) != null,
		"Move speed reward shows its HUD icon")
	_player.global_position = RogueArena.EXIT_DOOR.get_center()
	await scene_changed
	_bind()
	_check(_round.get("room_index") == ROOMS.index_of("5") and _stacks(MOVE) == carried_move + 1,
		"Vault reward carries to the final boss")
	var move_button := _round.get_node("HUD/RogueMenu").find_child("Grant_move_speed", true, false) as Button
	_round.call("_open_test_menu")
	move_button.pressed.emit()
	_round.call("_close_menu")
	_player.weapon = AUTOMATIC
	var expected_speed := _player.move_speed * (1.0 + 0.05 * (carried_move + 2))
	_check(_stacks(MOVE) == carried_move + 2 and is_equal_approx(_player.movement_speed_limit(false), expected_speed),
		"The Esc button adds another +5% stack")
	_check(is_equal_approx(_player.movement_speed_limit(true),
		expected_speed * _player.configured_weapon().firing_move_scale),
		"Firing applies the weapon multiplier to the boosted movement speed")
	Input.action_press("move_down")
	for frame in range(20):
		await physics_frame
	Input.action_release("move_down")
	_check(is_equal_approx(_player.velocity.y, expected_speed) and is_equal_approx(_player.movement_speed_limit(false), expected_speed),
		"Actual movement matches the boosted speed")
	_round.call("_start_new_run")
	await scene_changed
	_bind()
	_check(_player.player_state.upgrades.snapshot().is_empty(), "New run starts without upgrades")
	await _clear_room()
	_check(_options().size() == 2, "New run resets claimed-room markers")
	print("Rogue upgrade smoke checks: %d total, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _check_default_knife_attack() -> void:
	var enemies := _round.get("_enemies") as Node2D
	for frame in 90:
		if enemies.get_child_count() > 0:
			break
		await physics_frame
	if enemies.get_child_count() == 0:
		_check(false, "The tutorial spawns a target for the default knife")
		return
	var target := enemies.get_child(0) as ShooterEnemy
	var previous_player_position := _player.global_position
	var previous_health := target.health
	_player.global_position = target.global_position - Vector2(48, 0)
	var pointer: Vector2 = _round.call("battle_canvas_position", target.global_position)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = pointer
	click.global_position = pointer
	click.pressed = true
	_round.call("_input", click)
	Input.action_press("shoot")
	await physics_frame
	await physics_frame
	click.pressed = false
	_round.call("_input", click)
	Input.action_release("shoot")
	var knife := _player.configured_weapon()
	var projectiles := _round.get("_projectiles") as Node2D
	var sweep_direction: Vector2 = _player.get("_swing_direction")
	_check(knife.projectile_count == 0 and projectiles.get_child_count() == 0 and target.health < previous_health,
		"Clicking with the configured default knife damages a target without spawning a projectile")
	_check(float(_player.get("_swing_left")) > 0.0 and is_equal_approx(float(_player.get("_swing_reach")), knife.reach)
		and is_equal_approx(float(_player.get("_swing_half_angle")), deg_to_rad(knife.sweep_degrees) * 0.5)
		and sweep_direction.dot(Vector2.RIGHT) > 0.99, "The visible knife arc uses the clicked direction and attack geometry")
	_player.global_position = previous_player_position
	target.health = previous_health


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
	var no_rare: Array[ShooterUpgrade] = []
	_round.set("rare_pool", no_rare)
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
	var options := _options()
	for index in options.size():
		if options[index].id == id:
			var modal := _round.get_node("HUD/AbilityChoice")
			var choice := modal.find_child("AbilityChoice%d" % (index + 1), true, false) as Button
			choice.pressed.emit()
			await process_frame
			await process_frame
			return
	_check(false, "Requested example should be offered")


func _options() -> Array[ShooterUpgrade]:
	return (_round.get("_choice_options") as Array[ShooterUpgrade]).duplicate()


func _stacks(upgrade: ShooterUpgrade) -> int:
	return _player.player_state.upgrades.stacks(upgrade.id)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error(description)
