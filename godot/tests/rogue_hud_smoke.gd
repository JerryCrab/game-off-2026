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
	var previous_language := GameText.language()
	change_scene_to_file("res://scenes/title_screen.tscn")
	await scene_changed
	var title_language := current_scene.find_child("Language", true, false) as OptionButton
	var start := current_scene.find_child("StartGame", true, false) as Button
	title_language.select(1)
	title_language.item_selected.emit(1)
	_check(start.text == "进入游戏", "The title picker switches the title menu to Chinese")
	_inspect_bundled_glyphs(start)
	_inspect_title_credits(start)
	title_language.select(0)
	title_language.item_selected.emit(0)
	_check(start.text == "PLAY", "The title picker switches back to English")
	await _inspect_sfx_volume()
	if DisplayServer.get_name() != "headless":
		if Engine.is_embedded_in_editor():
			_inspect_embedded_window_settings()
		else:
			await _inspect_window_presets()
	change_scene_to_file("res://scenes/rogue_demo.tscn")
	await scene_changed
	await scene_changed
	_bind()
	await _inspect_hud()
	await _inspect_input()
	await _inspect_pause_and_weapon_scroll()
	await _inspect_battle_audio()
	_inspect_color_wheel()
	await _inspect_route()
	await _inspect_audio_showcase()
	GameText.set_language(previous_language)
	print("Rogue HUD smoke checks: %d total, %d failed" % [_count, _failed])
	quit(1 if _failed != 0 else 0)


func _inspect_bundled_glyphs(start: Button) -> void:
	var chinese := preload("res://resources/fonts/NotoSansSC-Regular.otf")
	_check(start.get_theme_font("font").fallbacks.has(chinese)
		and ThemeDB.fallback_font.fallbacks.has(chinese),
		"Menus and canvas text share the bundled Chinese fallback")
	var required := "进入游戏设置制作人名单简体中文余乃风辰紫是也亦凛①"
	var missing := ""
	for index in required.length():
		if not chinese.has_char(required.unicode_at(index)):
			missing += required[index]
	_check(missing.is_empty(), "The bundled font covers the menu and tutorial glyphs: %s" % missing)


func _inspect_title_credits(start: Button) -> void:
	var credits := current_scene.find_child("Credits", true, false) as Button
	var page := current_scene.find_child("CreditsPage", true, false) as Control
	credits.pressed.emit()
	var lines: Array[String] = []
	for child in page.get_children():
		if child is Label:
			lines.append(child.text)
	_check(page.visible and not start.is_visible_in_tree()
		and lines == ["制作人名单", "余乃风辰紫是也", "亦凛"],
		"The title opens the credits with the shared names and current language")
	(page.get_node("Back") as Button).pressed.emit()
	_check(start.is_visible_in_tree() and not page.visible, "Back returns to the title options")


func _inspect_sfx_volume() -> void:
	(current_scene.find_child("Settings", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	var apply := current_scene.find_child("ApplyDisplay", true, false) as Button
	var back := current_scene.find_child("BackDisplay", true, false) as Button
	_check(back.get_global_rect().position.x - apply.get_global_rect().end.x >= 16.0
		and apply.size.x < 180.0 and back.size.x < 180.0,
		"Title settings keep the preview and back buttons compact and spaced")
	var slider := current_scene.find_child("SfxVolume", true, false) as HSlider
	var value := current_scene.find_child("SfxVolumeValue", true, false) as Label
	var bus := AudioServer.get_bus_index(ShooterBattleAudio.BUS)
	var original := slider.value
	_check(bus >= 0 and slider.editable and slider.max_value == 100.0, "Title settings expose the SFX bus")
	if bus >= 0:
		slider.value = 0.0
		_check(AudioServer.is_bus_mute(bus) and value.text == "0%", "Zero percent mutes sound effects")
		slider.value = 40.0
		_check(not AudioServer.is_bus_mute(bus) and is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.4))
			and value.text == "40%", "Changing volume updates the SFX bus immediately")
	slider.value = original
	back.pressed.emit()


func _inspect_battle_audio() -> void:
	var audio := _round.get_node("BattleAudio") as ShooterBattleAudio
	var heard: Array[ShooterBattleAudio.Cue] = []
	var record := func(cue: ShooterBattleAudio.Cue) -> void: heard.append(cue)
	audio.cue_played.connect(record)
	var previous := _player.weapon_slots().find(_player.weapon)
	_player.equip_slot(_player.weapon_slots().find(SHOTGUN))
	var projectile_count := (_round.get("_projectiles") as Node).get_child_count()
	_player._fire_weapon()
	_check(heard.count(ShooterBattleAudio.Cue.SHOTGUN) == 1
		and (_round.get("_projectiles") as Node).get_child_count() > projectile_count + 1,
		"A shotgun volley produces multiple pellets and one sound")
	_player.equip_slot(previous)
	var old_health := _player.health
	_player.take_damage(4.0)
	_player.heal(4.0)
	_check(heard.count(ShooterBattleAudio.Cue.PLAYER_HURT) == 1 and is_equal_approx(_player.health, old_health),
		"Damage produces one player hurt cue and healing produces none")
	paused = true
	audio.play_cue(ShooterBattleAudio.Cue.SPIN)
	paused = false
	_check(not heard.has(ShooterBattleAudio.Cue.SPIN), "Paused combat does not start new sound effects")
	var world := _round.get("_world") as Node
	var weapon_pickup := ShooterWeaponPickup.new()
	weapon_pickup.weapon = AUTOMATIC
	weapon_pickup.add_to_group(&"shooter_weapon_pickups")
	world.add_child(weapon_pickup)
	_player._take_weapon(weapon_pickup)
	var pickup_voice := audio._voices.get(ShooterBattleAudio.Cue.PICKUP) as AudioStreamPlayer
	_check(heard.count(ShooterBattleAudio.Cue.PICKUP) == 1 and pickup_voice != null
		and pickup_voice.stream == ShooterBattleAudio.CLIPS[ShooterBattleAudio.Cue.PICKUP],
		"Taking a weapon uses the single pickup sample")
	await process_frame
	var ability_pickup := ShooterUpgradePickup.new()
	ability_pickup.upgrade = _round.get("upgrade_pool")[0]
	world.add_child(ability_pickup)
	_round.call("_collect_ability", ability_pickup)
	_check(heard.count(ShooterBattleAudio.Cue.PICKUP) == 2
		and audio._voices.get(ShooterBattleAudio.Cue.PICKUP) == pickup_voice,
		"Taking a ground ability reuses the weapon pickup voice")
	audio.cue_played.disconnect(record)


func _inspect_audio_showcase() -> void:
	change_scene_to_file("res://scenes/visual_lab.tscn")
	await scene_changed
	var tabs := current_scene.find_children("*", "TabContainer", true, false).front() as TabContainer
	tabs.current_tab = tabs.get_tab_count() - 1
	var playback := current_scene.find_child("PreviewAudio", true, false) as ShooterBattleAudio
	var cue_name := "AudioCue%d" % ShooterBattleAudio.Cue.LASER_FIRE
	var button := current_scene.find_child(cue_name, true, false) as Button
	var buttons := current_scene.find_children("AudioCue*", "Button", true, false)
	_check(playback != null and button != null and buttons.size() == ShooterBattleAudio.CLIPS.size(),
		"The showcase exposes a preview button for every battle sound")
	if playback != null and button != null:
		var heard: Array[ShooterBattleAudio.Cue] = []
		playback.cue_played.connect(func(cue: ShooterBattleAudio.Cue) -> void: heard.append(cue))
		for click in 4:
			button.pressed.emit()
			await process_frame
		var voice := playback._voices.get(ShooterBattleAudio.Cue.LASER_FIRE) as AudioStreamPlayer
		_check(heard == [ShooterBattleAudio.Cue.LASER_FIRE, ShooterBattleAudio.Cue.LASER_FIRE,
			ShooterBattleAudio.Cue.LASER_FIRE, ShooterBattleAudio.Cue.LASER_FIRE]
			and voice.stream == ShooterBattleAudio.CLIPS[ShooterBattleAudio.Cue.LASER_FIRE],
			"Every preview click plays the same laser firing sample as combat")
	tabs.current_tab = 0
	await process_frame
	await process_frame


func _inspect_window_presets() -> void:
	(current_scene.find_child("Settings", true, false) as Button).pressed.emit()
	var picker := current_scene.find_child("WindowResolution", true, false) as OptionButton
	var mode := current_scene.find_child("DisplayMode", true, false) as OptionButton
	var apply := current_scene.find_child("ApplyDisplay", true, false) as Button
	var previous_mode := mode.selected
	var previous_preset := picker.selected
	mode.select(0)
	mode.item_selected.emit(0)
	for preset in [Vector2i(960, 540), Vector2i(1024, 768)]:
		var index := ShooterRogueDisplayMenu.RESOLUTIONS.find(preset)
		if picker.is_item_disabled(index):
			continue
		picker.select(index)
		apply.pressed.emit()
		await _ticks(3)
		_check(root.size == preset and root.unresizable and root.content_scale_size == ShooterRogueHUD.DESIGN_SIZE,
			"Applying %s sets the native window size without changing the game canvas" % preset)
	mode.select(1)
	mode.item_selected.emit(1)
	apply.pressed.emit()
	await _ticks(5)
	_check(picker.disabled and root.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN],
		"Fullscreen uses the display's actual mode")
	mode.select(0)
	mode.item_selected.emit(0)
	picker.select(previous_preset)
	apply.pressed.emit()
	await _ticks(5)
	_check(root.mode == Window.MODE_WINDOWED, "The windowed preset applies again after fullscreen")
	if previous_mode == 1:
		mode.select(1)
		mode.item_selected.emit(1)
		apply.pressed.emit()
	(current_scene.find_child("BackDisplay", true, false) as Button).pressed.emit()


func _inspect_embedded_window_settings() -> void:
	(current_scene.find_child("Settings", true, false) as Button).pressed.emit()
	var display := current_scene.find_child("DisplaySettings", true, false) as ShooterRogueDisplayMenu
	_check(display._mode.disabled and display._resolution.disabled
		and (display.find_child("ApplyDisplay", true, false) as Button).disabled
		and display._note.text == GameText.t(ShooterRogueDisplayMenu.EMBEDDED_NOTE),
		"Embedded play disables window controls and explains how to test them")
	var original_size := root.size
	display._mode.select(1)
	display._apply_edits()
	_check(root.mode == Window.MODE_WINDOWED and root.size == original_size,
		"Embedded play skips native window changes even if Apply is called directly")
	(current_scene.find_child("BackDisplay", true, false) as Button).pressed.emit()


func _bind() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("BattleViewport/World/Player")
	_hud = _round.get_node("HUD/RogueHUD")


func _inspect_hud() -> void:
	var design := Vector2(root.content_scale_size)
	var viewport := _round.get_node("BattleViewport") as SubViewport
	var display := _round.get_node("HUD/BattleDisplay") as TextureRect
	_check(Vector2(viewport.size) == design and viewport.world_2d != root.world_2d
		and display.get_rect() == Rect2(Vector2.ZERO, design), "The isolated battle view fills the whole screen")
	_check(_round.get_node_or_null("HUD/RogueHUD/WeaponStats") == null and _round.get_node_or_null("HUD/RogueHUD/WeaponThumbnails") == null,
		"The old sidebar is gone")
	# 摄像机跟随玩家，但玩家在房间任何位置时整个房间（含一圈边）都在画面里。
	var camera := viewport.get_node("BattleCamera") as Camera2D
	var map := RogueArena.ROOM.grow((_round.get_script() as GDScript).get_script_constant_map()["CAMERA_MAP_MARGIN"])
	var view := design / camera.zoom
	var saved_position := _player.global_position
	var targets: Array[Vector2] = []
	var always_visible := true
	for corner in [RogueArena.ROOM.position, RogueArena.ROOM.end, Vector2(RogueArena.ROOM.position.x, RogueArena.ROOM.end.y),
			Vector2(RogueArena.ROOM.end.x, RogueArena.ROOM.position.y), RogueArena.ROOM.get_center()]:
		_player.global_position = corner
		var target: Vector2 = _round.call("camera_target")
		targets.append(target)
		always_visible = always_visible and Rect2(target - view * 0.5, view).grow(0.5).encloses(map)
	_check(camera.is_current() and camera.zoom.x > 1.0 and always_visible,
		"The zoomed camera keeps the whole room visible from every corner")
	_check(targets[0].x < targets[4].x and targets[1].x > targets[4].x and targets[0].y <= targets[4].y,
		"The camera follows the player toward each side")
	_player.global_position = RogueArena.ROOM.end - Vector2(30, 30)
	_round.call("_snap_camera")
	await process_frame
	await process_frame
	var room_on_screen := Rect2(_round.call("battle_canvas_position", RogueArena.ROOM.position), Vector2.ZERO)
	room_on_screen = room_on_screen.expand(_round.call("battle_canvas_position", RogueArena.ROOM.end))
	_check(Rect2(Vector2.ZERO, design).encloses(room_on_screen) and room_on_screen.size.x > RogueArena.ROOM.size.x,
		"After snapping to a far corner the enlarged room is still fully on screen")
	var world_point := RogueArena.ROOM.get_center() + Vector2(37, -21)
	var screen_point: Vector2 = _round.call("battle_canvas_position", world_point)
	_check((_round.call("battle_pointer_position", screen_point) as Vector2).is_equal_approx(world_point),
		"Screen and world coordinates map both ways through the camera")
	_player.global_position = saved_position
	_round.call("_snap_camera")
	# 左上：生命条和三条颜料槽，下面是强化图标。
	var vitals := _hud.get_node("PlayerVitals") as Control
	var health := vitals.get_node("PlayerHealth") as Label
	_check(vitals.get_rect().position == Vector2(ShooterRogueHUD.MARGIN, ShooterRogueHUD.MARGIN)
		and health.text == "%s / %d" % [ShooterRogueHUD._number(_player.health), _player.max_health]
		and vitals.get_node("PlayerPigment2") is Label, "Health and the three pigment bars sit in the top-left corner")
	_check(vitals.find_children("*", "Label", false, false).any(func(node: Node) -> bool: return (node as Label).text == GameText.t("血")),
		"The health bar is tagged like the sketch")
	var upgrades := _hud.get_node("UpgradeInventory") as GridContainer
	_check(upgrades.position.y >= vitals.get_rect().end.y and upgrades.position.x < 40.0,
		"Upgrade icons sit under the bars")
	var inventory := ShooterUpgradeInventory.new()
	for upgrade: ShooterUpgrade in _round.get("upgrade_pool") + _round.get("rare_pool"):
		inventory.grant(upgrade)
	inventory.grant(_round.get("upgrade_pool")[0])
	_hud.refresh_upgrades(inventory)
	await process_frame
	var first_badge := upgrades.get_child(0) as Control
	var first_upgrade: ShooterUpgrade = inventory.definition(StringName(first_badge.name))
	_check(upgrades.get_child_count() >= 12 and first_badge.mouse_filter == Control.MOUSE_FILTER_STOP
		and first_badge.tooltip_text.begins_with(first_upgrade.display_title())
		and first_badge.tooltip_text.contains(first_upgrade.display_description()),
		"Hovering an upgrade icon shows its name, stacks and description")
	_hud.refresh_upgrades(_player.player_state.upgrades)
	# 右下：武器轮换预览，切换时上下滚动。
	var carousel := _hud.get_node("WeaponCarousel") as ShooterWeaponCarousel
	_check(carousel.get_rect().end.is_equal_approx(design - Vector2(ShooterRogueHUD.MARGIN, ShooterRogueHUD.MARGIN))
		and carousel.slots == _player.weapon_slots() and carousel.current_index == 0, "The weapon preview sits in the bottom-right corner")
	_player.player_state.weapons.append_array([SWORD, SHOTGUN, AUTOMATIC])
	await process_frame
	var switched_forward := _player.cycle_weapon_slots(1)
	await process_frame
	await process_frame
	var forward := carousel.scroll
	await _ticks(30)
	_check(switched_forward and carousel.current_index == 1 and forward > 0.0 and is_zero_approx(carousel.scroll),
		"Switching to the next weapon scrolls the preview up into place")
	var switched_back := _player.cycle_weapon_slots(-1)
	await process_frame
	await process_frame
	var backward := carousel.scroll
	await _ticks(30)
	_check(switched_back and carousel.current_index == 0 and backward < 0.0 and is_zero_approx(carousel.scroll),
		"Switching back scrolls the other way")
	_player.equip_slot(_player.weapon_slots().size() - 1)
	await process_frame
	await process_frame
	_check(carousel.scroll < 0.0 and carousel.scroll >= -1.0, "Wrapping from the first to the last slot takes the short way round")
	await _ticks(30)
	## 后面的输入测试沿用旧流程：拿着最后一格的自动枪。
	_player.equip_slot(_player.weapon_slots().find(AUTOMATIC))
	await _ticks(30)
	# 玩家走到面板下面时面板变淡。
	for frame in 12:
		_hud.set_player_screen_position(Vector2(60, 40))
	var faded := vitals.modulate.a
	for frame in 12:
		_hud.set_player_screen_position(design - Vector2(60, 60))
	_check(faded < 0.5 and carousel.modulate.a < 0.5 and vitals.modulate.a > 0.9,
		"Panels fade while the player is underneath them")
	var footer := _round.get_node("HUD/RoomMessageScroll") as ScrollContainer
	var footer_banner := footer.get_node("RoomMessages/RoomBanner") as Label
	_check(footer.get_rect() == ShooterRogueHUD.FOOTER_BOUNDS and footer_banner.get_theme_font_size("font_size") > 16
		and not footer.get_rect().intersects(ShooterRogueHUD.CAROUSEL_BOUNDS), "Room messages use larger type in the bottom middle")
	var saved_banner := footer_banner.text
	footer_banner.text = "连续多行教学说明\n".repeat(12).strip_edges()
	await process_frame
	await process_frame
	var scrollbar := footer.get_v_scroll_bar()
	_check(footer.get_rect() == ShooterRogueHUD.FOOTER_BOUNDS and scrollbar.max_value > scrollbar.page,
		"Wrapped messages stay within the screen and remain reachable through scrolling")
	footer_banner.text = saved_banner
	_check(not _hud.get_node("BossStatus").visible, "Ordinary rooms keep boss row empty")
	var route_map := _hud.get_node("RouteMap") as Control
	_check(route_map.visible and route_map.get_rect().get_center().x == design.x * 0.5
		and route_map.get_rect().end.y < ShooterRogueHUD.BOSS_BOUNDS.position.y,
		"The campaign route is centered above the boss bar")
	_hud.set_boss("测试目标", 35.0, 70.0, "阶段 2")
	_check(_hud.get_node("BossStatus").text.contains("35 / 70") and _hud.get_node("BossStatus").text.contains("阶段 2")
		and _hud.get_node("BossStatus").visible and ShooterRogueHUD.BOSS_BOUNDS.get_center().x == design.x * 0.5,
		"Boss health and phase share the top-middle bar")
	_hud.set_boss("", 0.0, 0.0, "")
	_check(ShooterRogueHUD.ROOM_INFO_BOUNDS.end.x == design.x - ShooterRogueHUD.MARGIN and _hud.room_label.visible,
		"Room and wave status stay in the top-right corner")


func _inspect_input() -> void:
	var fired: Array[Vector2] = []
	_player.weapon_projectile_requested.connect(
		func(_position: Vector2, direction: Vector2, _damage: float, _hue: int, _speed: float, _reach: float) -> void:
			fired.append(direction))
	var in_board: Vector2 = _round.call("battle_canvas_position", _player.global_position + Vector2(120, 0))
	_press(Vector2(-30, 300), true)
	Input.action_press("shoot")
	await _ticks(8)
	_motion(in_board)
	await _ticks(8)
	_check(fired.is_empty(), "A press outside the window and hold into the board does not fire")
	_press(in_board, false)
	Input.action_release("shoot")
	await _ticks(2)
	_press(in_board, true)
	Input.action_press("shoot")
	await _ticks(8)
	_check(not fired.is_empty() and fired[0].is_equal_approx(Vector2.RIGHT), "A genuine board press aims from mapped world position")
	var shot_count := fired.size()
	_motion(Vector2(-30, -30))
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
	var display := menu.find_child("RogueDisplayMenu", true, false) as ShooterRogueDisplayMenu
	var help := menu.find_child("ControlsPage", true, false) as Control
	_check(paused and menu.visible and help.visible and not display.visible, "Esc opens the shared pause window on controls")
	(menu.find_child("DisplaySettings", true, false) as Button).pressed.emit()
	_check(paused and menu.visible and display.visible and not help.visible, "Display settings switch pages in one window")
	var previous_note := display._note_key
	display._note_key = ShooterRogueDisplayMenu.EMBEDDED_NOTE
	display.refresh_language()
	await _inspect_pause_layout(menu, display)
	_check((display.find_child("SfxVolume", true, false) as HSlider).editable,
		"Esc settings can control SFX volume")
	_round.call("_input", scroll)
	_check(_player.weapon == slots.back(), "A menu wheel event never changes the weapon")
	_check(menu.find_child("TestConfiguration", true, false) == null, "The pause menu has no test configuration entry")
	var resolution := display.find_child("WindowResolution", true, false) as OptionButton
	var mode := display.find_child("DisplayMode", true, false) as OptionButton
	_check(resolution.item_count == ShooterRogueDisplayMenu.RESOLUTIONS.size()
		and display.find_child("WindowWidth", true, false) == null, "Window size is chosen from fixed presets")
	_check(ShooterRogueDisplayMenu._nearest_preset(Vector2i(1408, 840), Vector2i(1500, 1000)) == Vector2i(1440, 900)
		and ShooterRogueDisplayMenu._nearest_preset(Vector2i(1920, 1080), Vector2i(1000, 700)) == Vector2i(960, 540),
		"Legacy window dimensions and larger preferences resolve to a supported preset that fits")
	mode.select(1)
	mode.item_selected.emit(1)
	_check(resolution.disabled, "Fullscreen uses the current display resolution")
	mode.select(0)
	mode.item_selected.emit(0)
	var position_before := _player.global_position
	var health_before := _player.health
	var language := menu.find_child("Language", true, false) as OptionButton
	language.select(1)
	language.item_selected.emit(1)
	_check(paused and display.visible and GameText.language() == "zh" and mode.get_item_text(0) == "窗口化"
		and _hud.room_label.text.contains("颜色与武器") and _player.weapon.display_title() == "自动枪"
		and _player.global_position == position_before and _player.health == health_before,
		"Pause language changes menus, room text and weapon names without changing the run")
	await _inspect_pause_layout(menu, display)
	display._note_key = previous_note
	language.select(0)
	language.item_selected.emit(0)
	_check(GameText.language() == "en" and not _hud.room_label.text.contains("颜色与武器"),
		"Changing back restores English in the same room")
	_round.call("_close_menu")


func _inspect_pause_layout(menu: Control, display: ShooterRogueDisplayMenu) -> void:
	await process_frame
	await process_frame
	var panel := menu.find_child("PausePanel", true, false) as PanelContainer
	var apply := display.find_child("ApplyDisplay", true, false) as Button
	var title := menu.find_child("ReturnToTitle", true, false) as Button
	var resume := menu.find_child("ResumeGame", true, false) as Button
	var footer_gap := resume.get_global_rect().position.x - title.get_global_rect().end.x
	_check(panel.size.y >= 450.0 and apply.get_global_rect().end.y + 16.0 <= title.get_global_rect().position.y
		and panel.get_global_rect().encloses(resume.get_global_rect()),
		"The %s pause panel contains its preview and footer without overlap" % GameText.language())
	_check(footer_gap >= 16.0 and title.size.x < 180.0 and resume.size.x < 180.0 and apply.size.x < 180.0,
		"The %s pause actions keep their compact width and gap" % GameText.language())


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
