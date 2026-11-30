extends SceneTree

const AUTOMATIC := preload("res://resources/weapons/automatic.tres")
const SHOTGUN := preload("res://resources/weapons/shotgun.tres")
const SWORD := preload("res://resources/weapons/sword.tres")
const ROOMS := preload("res://scripts/rogue_rooms.gd")

var _round: Node2D
var _player: ShooterPlayer
var _hud: ShooterRogueHUD
var _count := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(30).timeout.connect(func() -> void: quit(1))
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	await scene_changed
	_bind()
	await _inspect_hud()
	await _inspect_input()
	_inspect_color_wheel()
	await _inspect_route()
	print("Rogue HUD smoke checks: %d total, %d failed" % [_count, _failed])
	quit(1 if _failed != 0 else 0)


func _bind() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("BattleViewport/World/Player")
	_hud = _round.get_node("HUD/RogueHUD")


func _inspect_hud() -> void:
	var viewport := _round.get_node("BattleViewport") as SubViewport
	var field: Rect2 = _round.call("playfield_canvas_rect")
	_check(viewport.size == Vector2i(1024, 720) and viewport.world_2d != root.world_2d
		and field.size == Vector2(936, 624), "Battle viewport isolates the unchanged logical playfield")
	_check(field.get_center() == Vector2(root.content_scale_size) * 0.5, "The actual battle map is centered on both axes")
	_check(ShooterRogueHUD.PANEL_BOUNDS.end.x < field.position.x
		and ShooterRogueHUD.PANEL_BOUNDS.size.x < 220.0, "The left panel fits beside the centered map")
	_check(ShooterRogueHUD.ROUTE_BOUNDS.end.y <= ShooterRogueHUD.ROOM_TITLE_BOUNDS.position.y
		and ShooterRogueHUD.ROOM_TITLE_BOUNDS.end.y <= ShooterRogueHUD.BOSS_BOUNDS.position.y
		and ShooterRogueHUD.BOSS_BOUNDS.end.y < field.position.y, "Compact top HUD rows stay outside the arena")
	_check(_round.call("battle_pointer_position", field.position) == RogueArena.ROOM.position
		and _round.call("battle_pointer_position", field.end) == RogueArena.ROOM.end, "Both board corners map into world coordinates")
	var stats := _hud.get_node("WeaponStats") as Label
	_check(stats.text.contains("小刀"), "Initial weapon appears in HUD")
	# 教学房默认只持有小刀和手枪，模拟之后取得其他常驻武器。
	_player.player_state.weapons.append_array([SWORD, SHOTGUN, AUTOMATIC])
	_player.equip_slot(_player.weapon_slots().find(SWORD))
	await process_frame
	await process_frame
	var sword := _player.configured_weapon()
	_check(stats.text.contains("剑") and stats.text.contains("攻击前摇  %s" % ShooterRogueHUD._number(sword.windup)),
		"Sword shows configured windup")
	_player.equip_slot(_player.weapon_slots().find(SHOTGUN))
	await process_frame
	await process_frame
	var shotgun := _player.configured_weapon()
	_check(stats.text.contains("%s / 颗 · %d 颗" % [ShooterRogueHUD._number(shotgun.damage), shotgun.projectile_count]),
		"Shotgun shows damage per pellet and count")
	_player.equip_slot(_player.weapon_slots().find(AUTOMATIC))
	_player.player_state.weakness_left = 1.8
	_player.player_state.splash_left = 1.25
	await process_frame
	await process_frame
	var statuses := _hud.get_node("CombatStatuses") as Label
	var automatic := _player.configured_weapon()
	var fire_speed := _player.move_speed * automatic.firing_move_scale
	var weak_damage := automatic.damage * _player.experiment_settings.weakness_dealt
	_check(stats.text.contains("攻击时移速  %s" % ShooterRogueHUD._number(fire_speed))
		and stats.text.contains("攻击力  %s" % ShooterRogueHUD._number(weak_damage))
		and statuses.text.contains("虚弱") and statuses.text.contains("溅色锁色"), "Live stats show active damage penalty and automatic fire movement limit")
	_check(ShooterRogueHUD.PANEL_BOUNDS.encloses(stats.get_rect())
		and ShooterRogueHUD.PANEL_BOUNDS.encloses(statuses.get_rect()), "Live readouts fit in the narrower panel")
	_player.player_state.weakness_left = 0.0
	_player.player_state.splash_left = 0.0
	await process_frame
	await process_frame
	_check(stats.text.contains("攻击力  %s" % ShooterRogueHUD._number(automatic.damage))
		and statuses.text.is_empty(), "Expired effects clear and restore normal output")
	_check(not _hud.get_node("BossStatus").visible, "Ordinary rooms keep boss row empty")
	_hud.set_boss("测试目标", 35.0, 70.0, "阶段 2")
	_check(_hud.get_node("BossStatus").text.contains("35 / 70") and _hud.get_node("BossStatus").visible,
		"Independent boss row accepts name, health and phase")
	_hud.set_boss("", 0.0, 0.0, "")


func _inspect_input() -> void:
	var fired: Array[Vector2] = []
	_player.weapon_projectile_requested.connect(
		func(_position: Vector2, direction: Vector2, _damage: float, _hue: int, _speed: float, _reach: float) -> void:
			fired.append(direction))
	var field: Rect2 = _round.call("playfield_canvas_rect")
	var in_board := field.position + (_player.global_position - RogueArena.ROOM.position) + Vector2(120, 0)
	_press(ShooterRogueHUD.PANEL_BOUNDS.get_center(), true)
	Input.action_press("shoot")
	await _ticks(8)
	_motion(in_board)
	await _ticks(8)
	_check(fired.is_empty(), "Left panel press and hold into the board does not fire")
	_press(in_board, false)
	Input.action_release("shoot")
	await _ticks(2)
	_press(in_board, true)
	Input.action_press("shoot")
	await _ticks(8)
	_check(not fired.is_empty() and fired[0].is_equal_approx(Vector2.RIGHT), "A genuine board press aims from mapped world position")
	var shot_count := fired.size()
	_motion(field.end + Vector2(2, -250))
	await _ticks(12)
	_motion(in_board)
	await _ticks(12)
	_check(fired.size() == shot_count, "Leaving the board cancels automatic fire for the rest of the hold")
	_press(in_board, false)
	Input.action_release("shoot")
	paused = true
	_round.call("_open_menu")
	_press(in_board, true)
	Input.action_press("shoot")
	_round.call("_close_menu")
	await _ticks(10)
	_check(fired.size() == shot_count, "Paused menu clicks never leak into gameplay on continue")
	_press(in_board, false)
	Input.action_release("shoot")
	await _ticks(2)


func _inspect_color_wheel() -> void:
	_player._open_wheel()
	_check(_player.wheel_open() and _player._wheel.get_viewport() == root
		and is_equal_approx(Engine.time_scale, _player.experiment_settings.wheel_time_scale),
		"Color wheel opens on the full HUD viewport and slows gameplay")
	_player._close_wheel(false)
	_check(not _player.wheel_open() and is_equal_approx(Engine.time_scale, 1.0),
		"Closing the wheel restores normal speed")


func _inspect_route() -> void:
	_check(_hud.room_label.text.contains("1/6 波") and not _hud._route_branch,
		"Initially spawned tutorial wave 0 appears as the first real wave")
	_round.call("_choose_room", ROOMS.index_of("4"))
	await scene_changed
	_bind()
	_check(_hud.room_label.text.contains("待开战") and _hud._route[_hud._route_step]["id"] == "4",
		"Room jump updates the selected route while the first wave is pending")
	await _ticks(90)
	_check(_hud.room_label.text.contains("1/3 波"), "The HUD counts wave one after the enemies spawn")
	var arena := _round.find_child("Arena", true, false) as RogueArena
	_check(arena.branch_hidden and not arena.branch_open(), "Black Tide starts with its secret entrance hidden")
	_round.set("god_mode", true)
	for wave in range(3):
		_round.call("_kill_all_enemies")
		await _ticks(66)
	_player.global_position = RogueArena.BRANCH_DOOR.get_center() + Vector2(0, 85)
	await _ticks(4)
	_check(arena.exit_open and arena.branch_open(), "Clearing Black Tide and nearing the crack reveals the entrance")
	_player.global_position = RogueArena.BRANCH_DOOR.get_center() + Vector2(0, 15)
	await scene_changed
	_bind()
	_check(_hud._route_branch and _hud.room_label.text.begins_with("S"), "Vault highlights the active route branch")
	await _ticks(66)
	_round.call("_kill_all_enemies")
	await _ticks(4)
	var rewards := get_nodes_in_group(&"shooter_weapon_pickups")
	_check(rewards.any(func(node: Node) -> bool:
		return node is ShooterWeaponPickup and (node as ShooterWeaponPickup).weapon.kind == ShooterWeapon.Kind.RAINBOW),
		"Defeating the vault elite drops the rainbow gun")
	_player.global_position = RogueArena.EXIT_DOOR.get_center() - Vector2(12, 0)
	await scene_changed
	_bind()
	_check(not _hud._route_branch and _hud._route_step == 4 and _hud._branch_completed,
		"Vault exit restores main-route highlight and records the completed branch")
	_check(_round.get("_boss") is ShooterRogueCoreBoss and _hud.get_node("BossStatus").visible,
		"Vault exit leads to the final Boss with a real health bar")


func _press(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)


func _motion(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	root.push_input(event, true)


func _ticks(count: int) -> void:
	for tick in range(count):
		await physics_frame


func _check(passed: bool, description: String) -> void:
	_count += 1
	if not passed:
		_failed += 1
		push_error("FAILED: " + description)
