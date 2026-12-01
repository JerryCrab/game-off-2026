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
	_inspect_pause_and_weapon_scroll()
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
	_check(ShooterRogueHUD.BOSS_BOUNDS.end.y < field.position.y
		and ShooterRogueHUD.SIDE_BOUNDS.position.x > field.end.x
		and ShooterRogueHUD.FOOTER_BOUNDS.position.y > field.end.y, "Combat information stays beyond the arena edges")
	_check(_round.call("battle_pointer_position", field.position) == RogueArena.ROOM.position
		and _round.call("battle_pointer_position", field.end) == RogueArena.ROOM.end, "Both board corners map into world coordinates")
	var stats := _hud.get_node("WeaponStats") as Label
	_check(_hud.get_node("WeaponThumbnails/WeaponSlot1").tooltip_text == GameText.t("小刀"), "Initial weapon thumbnail identifies the knife")
	_check(stats.text.contains(GameText.f("攻击间隔  %s s", "0.3")), "Weapon attack interval uses the s unit")
	# 教学房默认只持有小刀和手枪，模拟之后取得其他常驻武器。
	_player.player_state.weapons.append_array([SWORD, SHOTGUN, AUTOMATIC])
	_player.equip_slot(_player.weapon_slots().find(SWORD))
	await process_frame
	await process_frame
	var sword := _player.configured_weapon()
	_check(_hud.get_node("WeaponThumbnails/WeaponSlot3").tooltip_text == GameText.t("剑") and stats.text.contains(GameText.f("\n攻击前摇  %s 秒", ShooterRogueHUD._number(sword.windup))),
		"Sword shows configured windup")
	_player.equip_slot(_player.weapon_slots().find(SHOTGUN))
	await process_frame
	await process_frame
	var shotgun := _player.configured_weapon()
	_check(stats.text.contains(ShooterRogueHUD._number(shotgun.damage) + GameText.f(" / 颗 · %d 颗", shotgun.projectile_count)),
		"Shotgun shows damage per pellet and count")
	_player.equip_slot(_player.weapon_slots().find(AUTOMATIC))
	_player.player_state.weakness_left = 1.8
	_player.player_state.splash_left = 1.25
	await process_frame
	await process_frame
	var status_scroll := _hud.get_node("CombatStatusScroll") as ScrollContainer
	var statuses := status_scroll.get_node("CombatStatuses") as Label
	var automatic := _player.configured_weapon()
	var fire_speed := _player.move_speed * automatic.firing_move_scale
	var weak_damage := automatic.damage * _player.experiment_settings.weakness_dealt
	_check(stats.text.contains(GameText.f("\n攻击时移速  %s px/s", ShooterRogueHUD._number(fire_speed)))
		and stats.text.contains(GameText.f("攻击力  %s", ShooterRogueHUD._number(weak_damage)))
		and statuses.text.contains(GameText.t("虚弱")) and statuses.text.contains(GameText.t("溅色锁色")), "Live stats show active damage penalty and automatic fire movement limit")
	_check(ShooterRogueHUD.PANEL_BOUNDS.encloses(stats.get_rect())
		and ShooterRogueHUD.PANEL_BOUNDS.encloses(status_scroll.get_rect()), "Live readouts fit in the narrower panel")
	var last_bar_bottom := ShooterRogueHUD.PANEL_BOUNDS.position.y + ShooterRogueHUD.PIGMENT_BAR_TOP \
		+ 2.0 * ShooterRogueHUD.PIGMENT_ROW_HEIGHT + ShooterRogueHUD.PIGMENT_BAR_HEIGHT
	var heading := _hud.get_node("WeaponHeading") as Label
	var weapons := _hud.get_node("WeaponThumbnails") as GridContainer
	_check(is_equal_approx(heading.position.y - last_bar_bottom, ShooterRogueHUD.GROUP_GAP)
		and is_equal_approx(stats.position.y - weapons.get_rect().end.y, ShooterRogueHUD.GROUP_GAP)
		and is_equal_approx(status_scroll.position.y - stats.get_rect().end.y, ShooterRogueHUD.GROUP_GAP),
		"Pigments, weapon slots, weapon stats and combat status use the same visible gap")
	var upgrade_heading := _hud.get_node("UpgradeHeading") as Label
	var upgrades := _hud.get_node("UpgradeInventory") as ScrollContainer
	_check(is_equal_approx(upgrade_heading.position.y - status_scroll.get_rect().end.y, ShooterRogueHUD.GROUP_GAP)
		and ShooterRogueHUD.PANEL_BOUNDS.encloses(upgrades.get_rect()), "Upgrades follow active statuses inside the sidebar")
	var footer := _round.get_node("HUD/RoomMessageScroll") as ScrollContainer
	var footer_banner := footer.get_node("RoomMessages/RoomBanner") as Label
	_check(footer.get_rect() == ShooterRogueHUD.FOOTER_BOUNDS and footer_banner.get_theme_font_size("font_size") > 16,
		"Room messages use larger type inside a bounded footer")
	var saved_banner := footer_banner.text
	footer_banner.text = "连续多行教学说明\n".repeat(8).strip_edges()
	await process_frame
	await process_frame
	var scrollbar := footer.get_v_scroll_bar()
	_check(footer.get_rect() == ShooterRogueHUD.FOOTER_BOUNDS and scrollbar.max_value > scrollbar.page,
		"Wrapped messages stay within the screen and remain reachable through scrolling")
	footer_banner.text = saved_banner
	_player.player_state.weakness_left = 0.0
	_player.player_state.splash_left = 0.0
	await process_frame
	await process_frame
	_check(stats.text.contains(GameText.f("攻击力  %s", ShooterRogueHUD._number(automatic.damage)))
		and statuses.text.is_empty(), "Expired effects clear and restore normal output")
	_check(is_equal_approx(upgrade_heading.position.y - stats.get_rect().end.y, ShooterRogueHUD.GROUP_GAP),
		"Upgrades move into the freed status space")
	var inventory := ShooterUpgradeInventory.new()
	for upgrade: ShooterUpgrade in _round.get("upgrade_pool") + _round.get("rare_pool"):
		inventory.grant(upgrade)
	_hud.refresh_upgrades(inventory)
	await process_frame
	await process_frame
	var grid := upgrades.get_child(0) as GridContainer
	_check(grid.get_child_count() >= 12 and upgrades.size.y >= (grid.get_child(4) as Control).get_rect().end.y,
		"At least two full upgrade rows are visible with the automatic weapon's expanded stats")
	_player.equip_slot(0)
	await process_frame
	await process_frame
	_check(upgrades.size.y >= (grid.get_child(8) as Control).get_rect().end.y,
		"Three full upgrade rows are visible with the starting weapon's stats")
	_hud.refresh_upgrades(_player.player_state.upgrades)
	_player.equip_slot(_player.weapon_slots().find(AUTOMATIC))
	_check(not _hud.get_node("BossStatus").visible, "Ordinary rooms keep boss row empty")
	_hud.set_boss("测试目标", 35.0, 70.0, "阶段 2")
	var phase := _hud.find_child("RoomPhase", true, false) as Label
	_check(_hud.get_node("BossStatus").text.contains("35 / 70") and _hud.get_node("BossStatus").visible
		and phase.text.contains("阶段 2") and phase.visible, "Boss health is above the map and phase is in the right column")
	var previous_title := _hud.room_label.text
	_hud.room_label.text = "第 3 关 · 双色 Boss\n1/1 波"
	await process_frame
	await process_frame
	_check(_hud.room_label.get_line_count() >= 3 and _hud.room_label.get_rect().end.y < phase.position.y,
		"A wrapped room title does not overlap the phase text")
	_hud.room_label.text = previous_title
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


func _inspect_pause_and_weapon_scroll() -> void:
	var slots := _player.weapon_slots()
	var field: Rect2 = _round.call("playfield_canvas_rect")
	var scroll := InputEventMouseButton.new()
	scroll.pressed = true
	scroll.position = field.get_center()
	scroll.button_index = MOUSE_BUTTON_WHEEL_DOWN
	_round.call("_input", scroll)
	_check(_player.weapon == slots[0], "Wheel down from the last slot wraps to the first")
	scroll.button_index = MOUSE_BUTTON_WHEEL_UP
	_round.call("_input", scroll)
	_check(_player.weapon == slots.back(), "Wheel up from the first slot wraps to the last")
	_round.call("_open_menu")
	var menu := _round.get_node("HUD/RoguePauseMenu") as Control
	var display := menu.find_child("RogueDisplayMenu", true, false) as Control
	var help := menu.find_child("ControlsPage", true, false) as Control
	_check(paused and menu.visible and help.visible and not display.visible, "Esc opens the shared pause window on controls")
	(menu.find_child("DisplaySettings", true, false) as Button).pressed.emit()
	_check(paused and menu.visible and display.visible and not help.visible, "Display settings switch pages in one window")
	_round.call("_input", scroll)
	_check(_player.weapon == slots.back(), "A menu wheel event never changes the weapon")
	(menu.find_child("TestConfiguration", true, false) as Button).pressed.emit()
	_check(paused and not menu.visible and _round.get_node("HUD/RogueMenu").visible, "Test controls have a separate entry")
	_round.call("_close_menu")


func _inspect_color_wheel() -> void:
	_player._open_wheel()
	_check(_player.wheel_open() and _player._wheel.get_viewport() == root
		and is_equal_approx(Engine.time_scale, _player.experiment_settings.wheel_time_scale),
		"Color wheel opens on the full HUD viewport and slows gameplay")
	_player._close_wheel(false)
	_check(not _player.wheel_open() and is_equal_approx(Engine.time_scale, 1.0),
		"Closing the wheel restores normal speed")


func _inspect_route() -> void:
	_check(_hud.room_label.text.contains(GameText.f("%d/%d 波", [1, 6])) and _hud._route_step == 0,
		"Initially spawned tutorial wave 0 appears as the first real wave")
	_round.call("_choose_room", ROOMS.index_of("4"))
	await scene_changed
	_bind()
	_check(_hud.room_label.text.contains(GameText.t("待开战")) and _hud._route[_hud._route_step]["id"] == "4",
		"Room jump updates the selected route while the first wave is pending")
	await _ticks(90)
	_check(_hud.room_label.text.contains(GameText.f("%d/%d 波", [1, 3])), "The HUD counts wave one after the enemies spawn")
	var arena := _round.find_child("Arena", true, false) as RogueArena
	var no_rare: Array[ShooterUpgrade] = []
	_round.set("rare_pool", no_rare)
	_round.set("upgrade_pool", no_rare)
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
	_check(_hud._route[_hud._route_step]["id"] == "4"
		and _hud._route.all(func(entry: Dictionary) -> bool: return entry["id"] != "S" and not entry.has("branch"))
		and _hud.room_label.text.begins_with("S"), "The vault keeps stage four active in the main-only route")
	await _ticks(66)
	_round.call("_kill_all_enemies")
	await _ticks(4)
	var choice := _round.get_node("HUD/AbilityChoice") as Control
	var first := choice.find_child("AbilityChoice1", true, false) as Button
	var second := choice.find_child("AbilityChoice2", true, false) as Button
	_check(paused and choice.visible and first != null and second != null and first.text != second.text,
		"Vault defeat opens a paused choice with distinct abilities")
	if first != null:
		first.pressed.emit()
		await process_frame
		await process_frame
	var common := choice.find_child("AbilityChoice1", true, false) as Button
	_check(paused and choice.visible and common != null and common != first,
		"Taking the rare ability immediately opens an independent room-clear choice")
	if common != null:
		common.pressed.emit()
		await process_frame
		await process_frame
	_check(not paused and not choice.visible, "Completing both choices resumes gameplay")
	var rewards := get_nodes_in_group(&"shooter_weapon_pickups")
	_check(rewards.any(func(node: Node) -> bool:
		return node is ShooterWeaponPickup and (node as ShooterWeaponPickup).weapon.kind == ShooterWeapon.Kind.RAINBOW),
		"Defeating the vault elite drops the rainbow gun")
	_player.global_position = RogueArena.EXIT_DOOR.get_center() - Vector2(12, 0)
	await scene_changed
	_bind()
	_check(_hud._route[_hud._route_step]["id"] == "5" and _round.get("branch_completed"),
		"Vault exit advances to stage five and records the completed branch")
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
