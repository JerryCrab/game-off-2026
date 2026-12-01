extends SceneTree

const Round := preload("res://scripts/rogue_round.gd")
const Rooms := preload("res://scripts/rogue_rooms.gd")
const Settings := preload("res://scripts/rogue_settings.gd")
const Generator := preload("res://scripts/endless_rooms.gd")
const Difficulty := preload("res://scripts/endless_difficulty.gd")
const Victory := "res://scenes/victory_screen.tscn"
const Game := "res://scenes/rogue_demo.tscn"
const Title := "res://scenes/title_screen.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(func() -> void: quit(2))
	Round.defaults_loaded = true
	Settings.current()["globals"]["spawn_warning"] = 0.08
	_test_difficulty()
	_test_generation()
	_test_description_pools()
	Round.prepare_new_run()
	change_scene_to_file(Game)
	await scene_changed
	current_scene.call("_choose_room", Rooms.index_of(Rooms.FINAL_BOSS_ROOM))
	await scene_changed
	var hero := _player()
	hero.player_state.upgrades.grant(Round.DEFAULT_UPGRADE_POOL[0])
	hero.health = 63.0
	hero.equip_slot(2)
	var equipped := hero.weapon
	hero._set_pigment(ShooterColor.Hue.RED, 32.0)
	hero.combat_color = ShooterColor.Hue.RED
	var campaign_room := current_scene
	var campaign_arena := campaign_room.get("_rogue_arena") as RogueArena
	var door := RogueArena.EXIT_DOOR.get_center() - Vector2(12, 0)
	hero.global_position = door
	var late_loot := campaign_room.call("_add_pigment_pickup", RogueArena.ROOM.get_center(),
		ShooterColor.Hue.WHITE, 11, ShooterPickup.Kind.HEALTH) as ShooterPickup
	late_loot.attract(1.7)
	var core := current_scene.get("_boss") as ShooterRogueCoreBoss
	core.phase = 2
	core.take_damage(core.health)
	if not await _until(func() -> bool: return campaign_room.get("_cleared") and not paused, true):
		_finish()
		return
	_check(is_instance_valid(late_loot) and campaign_room.get_node_or_null("HUD/VictoryScreen") == null
		and not campaign_arena.exit_open, "Final rewards can be chosen while the room still absorbs loot")
	if not await _until(func() -> bool: return campaign_room.get_node_or_null("HUD/VictoryScreen") != null, true):
		_finish()
		return
	_check(not is_instance_valid(late_loot) and (campaign_room.get("_pickups") as Node).get_child_count() == 0
		and hero.health >= 74.0 and paused, "Victory freezes the room only after all loot was absorbed")
	_test_victory_credits(campaign_room.get_node("HUD/VictoryScreen"))
	var next := current_scene.find_child("ContinuePlaying", true, false) as Button
	_check(next != null and next.is_visible_in_tree(), "Campaign victory offers to continue")
	if next == null:
		_finish()
		return
	next.pressed.emit()
	for frame in 20:
		await physics_frame
	_check(current_scene == campaign_room and not paused and campaign_arena.exit_open and Round.endless_stage == 0,
		"Continuing opens the exit without advancing while standing in its trigger")
	Input.action_press("move_left")
	for frame in 25:
		await physics_frame
	Input.action_release("move_left")
	_check(hero.global_position.x < door.x - 40.0 and not campaign_room.call("_player_at_exit"),
		"The same player can move out of the door after continuing")
	var campaign_id := campaign_room.get_instance_id()
	Input.action_press("move_right")
	var entered_endless := await _until(func() -> bool: return _in_scene(Game) and current_scene.get_instance_id() != campaign_id)
	Input.action_release("move_right")
	if not entered_endless:
		_finish()
		return
	var hud := _hud()
	_check(_stage() == 1 and _step() == 0 and (hud.get("_route") as Array).size() == 5,
		"Walking into the exit enters the first room of the five-node endless route")
	hero = _player()
	_check(hero.health >= 63.0 and hero.player_state.upgrades.stacks(&"attack") > 0,
		"Continuing retains health and upgrades")
	_check(hero.weapon == equipped and hero.combat_color == ShooterColor.Hue.RED
		and hero.pigment_amount(ShooterColor.Hue.RED) >= 32.0, "Continuing retains the equipped weapon and pigment")
	_check(not current_scene.call("_is_tutorial") and not current_scene.get("_room").get("branch", false),
		"Endless starts without a tutorial or branch")
	_check(_wave_count() == 3, "The first fight contains three waves")
	var first_room: Dictionary = current_scene.get("_room")
	var entry_health := hero.health
	hero.health -= 10.0
	current_scene.call("_restart_endless_room")
	await scene_changed
	_check(current_scene.get("_room") == first_room and is_equal_approx(_player().health, entry_health),
		"Restart preserves the seeded room and restores the entry snapshot")
	var room := current_scene
	if not await _until(func() -> bool: return not room.get("_pending").is_empty()):
		_finish()
		return
	var telegraphed: Array = room.get("_pending").duplicate(true)
	var arena := room.get("_rogue_arena") as RogueArena
	var marks := arena.spawn_marks.duplicate()
	var safe_position := _player().global_position
	_player().global_position = telegraphed[0]["pos"]
	for frame in 20:
		await physics_frame
	_check(_enemies().get_child_count() == 0 and int(room.get("_active_wave")) < 1
		and room.get("_pending") == telegraphed and arena.spawn_marks == marks,
		"Standing on an advertised spawn delays the wave without moving its marks")
	_player().global_position = safe_position
	var first_boss: int
	for step in 5:
		room = current_scene
		Round.god_mode = true
		var encounter: Rooms.Encounter = room.get("_room")["encounter"]
		var details := _hud().find_child("RoomDetails", true, false) as Label
		var descriptions: Array = Generator.ROOM_DESCRIPTIONS[encounter]
		_check(details.text in descriptions.map(GameText.t),
			"Endless room %d draws a description for its encounter" % (step + 1))
		if step in [0, 2]:
			_check(_wave_count() == 3, "Each combat room rolls three waves")
			if not await _clear_combat():
				_finish()
				return
		else:
			var boss := room.get("_boss") as ShooterRogueBoss
			_check(is_instance_valid(boss) and (boss.variant == Rooms.Encounter.CORE if step == 4 else boss.variant in Rooms.MID_BOSS_CHOICES),
				"Expected Boss for endless room %d" % (step + 1))
			if not is_instance_valid(boss):
				_finish()
				return
			if step == 1:
				first_boss = boss.variant
			var description := details.text
			room.call("_boss_phase_changed", 2)
			_check(details.text == description, "A Boss phase update keeps the drawn description")
			if boss is ShooterRogueCoreBoss:
				_player().global_position = RogueArena.EXIT_DOOR.get_center() - Vector2(22, 0)
				boss.phase = 2
			boss.take_damage(boss.health)
			if not await _until(func() -> bool: return _ready_to_leave(room), true):
				_finish()
				return
		if step == 4:
			var drops := get_nodes_in_group(&"shooter_weapon_pickups")
			_check(drops.size() == 1 and (drops[0] as ShooterWeaponPickup).weapon.kind == ShooterWeapon.Kind.RAINBOW,
				"The Void Core drops one rainbow gun for an unarmed player")
			if drops.is_empty():
				_finish()
				return
			_player()._take_weapon(drops[0] as ShooterWeaponPickup)
			_check(_player().player_state.rainbow_ammo == 100 and not room.call("_drop_reward_weapon"),
				"A new rainbow gun has 100 rounds and a held gun prevents another drop")
			_player()._fire_weapon()
			for frame in 20:
				await physics_frame
			var carousel := _hud().get_node("WeaponCarousel") as ShooterWeaponCarousel
			_check(carousel.rainbow_ammo == 99, "The weapon carousel tracks shots spent")
			var remains := is_instance_valid(room) and current_scene == room and _stage() == 1 and _step() == 4
			_check(remains and (room.get("_rogue_arena") as RogueArena).exit_open,
				"After the Core's rewards, stay in the cleared room with the exit open")
			if not remains:
				_finish()
				return
			_player().global_position = RogueArena.EXIT_DOOR.get_center() - Vector2(120, 0)
			await physics_frame
			await physics_frame
			_check(current_scene == room, "Stepping out of an occupied exit does not advance the stage")
		_player().global_position = RogueArena.EXIT_DOOR.get_center() - Vector2(12, 0)
		await scene_changed
		if step < 4:
			_check(_stage() == 1 and _step() == step + 1, "The exit advances one endless node")
		else:
			_check(_stage() == 2 and _step() == 0 and _in_scene(Game),
				"Walking into the fifth room's exit advances to the next stage")
	_check(first_boss in Rooms.MID_BOSS_CHOICES and _player().player_state.upgrades.stacks(&"attack") > 0,
		"Stage transition preserves the build")
	_check(_player().weapon.kind == ShooterWeapon.Kind.RAINBOW and _player().player_state.rainbow_ammo == 99,
		"Walking into the next act preserves both the rainbow gun and its remaining rounds")
	if not await _clear_combat():
		_finish()
		return
	Round.god_mode = false
	var dead := _player()
	var shots := current_scene.get("_projectiles") as Node
	for index in 99:
		dead._fire_weapon()
	var final_shot := shots.get_child(-1) as ShooterProjectile
	_check(final_shot.rainbow and dead.player_state.rainbow_ammo == 0 and dead.player_state.special_weapon == null
		and dead.weapon == dead.weapon_slots()[0], "The last round fires as a rainbow shot and the empty gun is removed")
	dead.player_state.upgrades.remove(ShooterUpgrade.RARE_REVIVE)
	dead.take_damage(dead.health)
	if not await _until(func() -> bool: return _in_scene(Victory)):
		_finish()
		return
	_check(current_scene.find_child("ContinuePlaying", true, false) == null,
		"An endless defeat ends the run without another continue button")
	var progress := current_scene.find_child("EndlessProgress", true, false) as Label
	_check(progress != null and progress.text.contains(GameText.t("到达第 %d 大关 · 第 %d/5 小关").split("%d")[0] + "2"), "The defeat page reports the last stage reached")
	var replay := current_scene.find_child("PlayAgain", true, false) as Button
	replay.pressed.emit()
	await scene_changed
	_check(_stage() == 0 and Round.room_index == Rooms.index_of("1") and _player().player_state.upgrades.snapshot().is_empty(),
		"Starting a fresh campaign clears endless progress and upgrades")
	current_scene.call("_open_test_menu")
	var debug_menu := current_scene.get_node("HUD/RogueMenu")
	(debug_menu.find_child("EndlessStage", true, false) as SpinBox).get_line_edit().text = "50"
	(debug_menu.find_child("EndlessSeed", true, false) as LineEdit).text = "739149"
	(debug_menu.find_child("StartEndlessTest", true, false) as Button).pressed.emit()
	await scene_changed
	_check(_stage() == 50 and _step() == 0 and Round.endless_seed == 739149,
		"Test settings can jump to a reproducible high stage")
	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	root.push_input(escape)
	var pause_menu := current_scene.get_node("HUD/RoguePauseMenu")
	var return_button := pause_menu.find_child("ReturnToTitle", true, false) as Button
	_check(paused and return_button != null and return_button.is_visible_in_tree(),
		"Esc pauses play and offers a return to the title")
	if return_button == null:
		_finish()
		return
	return_button.pressed.emit()
	await scene_changed
	_check(_in_scene(Title) and not paused and Round.endless_stage == 0,
		"Returning to the title ends the run and unpauses the tree")
	(current_scene.find_child("StartGame", true, false) as Button).pressed.emit()
	await scene_changed
	_check(_in_scene(Game) and _stage() == 0 and _step() == 0, "The title starts a fresh campaign")
	_finish()


func _test_victory_credits(overlay: Node) -> void:
	var shade := overlay.get_node("VictoryShade") as ColorRect
	_check(shade.color.a > 0.0 and shade.color.a < 1.0 and paused,
		"The result has a translucent shade and its controls are active")
	if DisplayServer.get_name() != "headless":
		var snapshot := overlay.get_node_or_null("FrozenRoom") as TextureRect
		_check(snapshot != null and snapshot.texture is ImageTexture and snapshot.texture.get_width() > 0,
			"The native result holds a still image of the previous viewport")
		if snapshot != null and snapshot.texture != null:
			var image := snapshot.texture.get_image()
			var colors := {}
			for x in range(1, 10):
				for y in range(1, 10):
					colors[image.get_pixel(image.get_width() * x / 10, image.get_height() * y / 10)] = true
			_check(colors.size() > 4, "The captured frame contains rendered room content")
	var credits := overlay.find_child("Credits", true, false) as Button
	var page := overlay.find_child("CreditsPage", true, false) as VBoxContainer
	credits.pressed.emit()
	var names: Array[String] = []
	for child in page.get_children():
		if child is Label:
			names.append(child.text)
	_check(page.is_visible_in_tree() and not credits.is_visible_in_tree()
		and names == [GameText.t("制作人名单"), "余乃风辰紫是也", "亦凛"], "Credits shows the two names from the resource")
	(page.get_node("Back") as Button).pressed.emit()
	_check(not page.is_visible_in_tree() and credits.is_visible_in_tree(), "Back restores the result actions")


func _test_description_pools() -> void:
	var encounters := [Rooms.Encounter.NORMAL, Rooms.Encounter.TRIANGLE, Rooms.Encounter.RING,
		Rooms.Encounter.VINE, Rooms.Encounter.CORE]
	var descriptions := {}
	for encounter in encounters:
		var pool: Array = Generator.ROOM_DESCRIPTIONS.get(encounter, [])
		_check(pool.size() == 3, "Each endless encounter offers three descriptions")
		for description: String in pool:
			descriptions[description] = true
	_check(descriptions.size() == 15, "All endless descriptions are distinct")


func _clear_combat() -> bool:
	for wave in range(1, 4):
		if _step() == 0 and ((_stage() == 1 and wave == 2) or (_stage() == 2 and wave == 3)):
			if not await _test_moving_during_warning(wave):
				return false
		if not await _until(func() -> bool: return current_scene.get("_active_wave") == wave and _enemies().get_child_count() > 0, true):
			return false
		if _stage() == 1 and _step() == 0 and wave == 1:
			var enemy := _enemies().get_child(0) as ShooterEnemy
			var base := Settings.type_stats(str(enemy.get_meta("rogue_type")))
			_check(enemy.max_health > float(base["hp"]) and enemy.attack_damage > float(base["damage"]),
				"The first endless stage is already stronger than campaign")
		for enemy: ShooterEnemy in _enemies().get_children():
			enemy.take_damage(enemy.health)
	return await _until(func() -> bool: return _ready_to_leave(current_scene), true)


func _test_moving_during_warning(wave: int) -> bool:
	var room := current_scene
	var telegraphed := func() -> bool:
		return room.get("_endless_planned_wave") == wave and not room.get("_pending").is_empty()
	if not await _until(telegraphed, true):
		return false
	var arena := room.get("_rogue_arena") as RogueArena
	var marks := arena.spawn_marks.duplicate()
	var nearby := _find_position_near_warning(arena, room.get("_pending"))
	_check(nearby != Vector2.INF, "Found room to move toward a warned cluster without standing on a mark")
	if nearby == Vector2.INF:
		return false
	var spawned: Array[Vector2] = []
	var capture := func(node: Node) -> void: spawned.append((node as Node2D).global_position)
	_enemies().child_entered_tree.connect(capture)
	var stage := _stage()
	_player().global_position = nearby
	var unchanged := true
	for frame in 150:
		if room.get("_active_wave") == wave:
			break
		unchanged = unchanged and arena.spawn_marks == marks
		await physics_frame
	_enemies().child_entered_tree.disconnect(capture)
	_check(unchanged and spawned == marks, "Stage %d wave %d spawns exactly where its first warning appeared" % [stage, wave])
	return room.get("_active_wave") == wave


func _find_position_near_warning(arena: RogueArena, pending: Array) -> Vector2:
	var centers: Array[Vector2] = []
	for spec: Dictionary in pending:
		var center: Vector2 = spec["cluster_center"]
		if center in centers:
			continue
		centers.append(center)
		for direction in 12:
			var candidate := center + Vector2.from_angle(direction * TAU / 12.0) * 128.0
			if RogueArena.ROOM.grow(-30).has_point(candidate) \
					and arena.cover_boxes().all(func(box: Rect2) -> bool: return not box.grow(16).has_point(candidate)) \
					and arena.spawn_marks.all(func(mark: Vector2) -> bool: return mark.distance_to(candidate) > 60.0):
				return candidate
	return Vector2.INF


func _test_difficulty() -> void:
	var base := Settings.type_stats("M05")
	var first := Difficulty.enemy_stats(base, 1)
	var high := Difficulty.enemy_stats(base, 50)
	_check(first["damage"] == ceili(float(base["damage"]) * 1.12)
		and first["hp"] == ceili(float(base["hp"]) * 1.18), "Stage one uses d = 1")
	_check(high["hp"] > first["hp"] and high["damage"] > first["damage"]
		and Difficulty.cooldown_multiplier(50) > 0.45
		and Difficulty.cooldown_multiplier(50) < Difficulty.cooldown_multiplier(1)
		and is_equal_approx(Difficulty.cooldown_multiplier(1), 0.45 + 0.55 / 1.16),
		"Global scaling continues after discrete counts reach their limits")
	var core := Settings.boss_stats("core")
	var saved := core.duplicate(true)
	var hardened := Difficulty.boss_settings(core, 50, Rooms.Encounter.CORE)
	_check(core == saved and hardened["health"] > core["health"] and hardened["cooldown"] < core["cooldown"],
		"Boss health and cooldown are copied and scaled without editing campaign settings")
	_check(hardened["fan_count"] <= 9 and hardened["ring_count"] <= 32 and hardened["bubble_count"] <= 6
		and hardened["barrage_ring_waves"] == core["barrage_ring_waves"], "The Core's numbers respect caps and preserve the transition")


func _test_generation() -> void:
	var layouts: Array[Array] = []
	var final_keys: Dictionary[String, bool] = {}
	var entrance := RogueArena.tile_to_px(2.0, 8.0)
	var exit := RogueArena.tile_to_px(22.0, 8.0)
	for stage in [1, 5, 15, 50]:
		var route := Generator.build_stage(739149, stage)
		_check(route == Generator.build_stage(739149, stage) and route.size() == 5
			and route[0]["encounter"] == Rooms.Encounter.NORMAL and route[2]["encounter"] == Rooms.Encounter.NORMAL
			and route[1]["encounter"] in Rooms.MID_BOSS_CHOICES and route[3]["encounter"] in Rooms.MID_BOSS_CHOICES
			and route[4]["encounter"] == Rooms.Encounter.CORE, "Stages reproduce the expected five encounters")
		final_keys[str(route[4]["id"])] = true
		for step in [0, 2]:
			var room: Dictionary = route[step]
			var arena := RogueArena.new()
			root.add_child(arena)
			arena.build_room(room["cover"], [], false)
			_check(not arena.route_to(entrance, exit).is_empty(), "Obstacle presets leave the exit accessible")
			for wave in range(1, 4):
				var batch := Generator.plan_wave(room, wave, arena, entrance)
				_check(not batch.is_empty() and batch == Generator.plan_wave(room, wave, arena, entrance),
					"Wave sampling is deterministic and never schedules an empty wave")
				if batch.is_empty():
					continue
				_check(Generator.spawn_is_clear(arena, batch, entrance), "Legal spawn batch matches its warning")
				_check(not Generator.spawn_is_clear(arena, batch, batch[0]["pos"]), "Walking onto a spawn forces revalidation")
				_check(_valid_wave_budget(batch), "Cluster spacing and all wave and cluster budgets are enforced")
			arena.free()
	_check(final_keys.size() == 4, "Reward keys distinguish the same boss across stages")
	for seed in range(30):
		var route := Generator.build_stage(seed, 1)
		if route[0]["cover"] not in layouts:
			layouts.append(route[0]["cover"])
		if route[2]["cover"] not in layouts:
			layouts.append(route[2]["cover"])
	_check(layouts.size() == 5, "The five obstacle layouts are available")


func _valid_wave_budget(batch: Array[Dictionary]) -> bool:
	var centers: Array[Vector2] = []
	var ordinary: Dictionary = {}
	var elite: Dictionary = {}
	var elites := 0
	for member in batch:
		var center: Vector2 = member["cluster_center"]
		if center not in centers:
			for previous in centers:
				if previous.distance_to(center) < 4.0 * RogueArena.TILE - 0.01:
					return false
			centers.append(center)
		if Rooms.TYPES[member["type"]].get("elite", false):
			elite[center] = int(elite.get(center, 0)) + 1
			elites += 1
		else:
			ordinary[center] = int(ordinary.get(center, 0)) + 1
	for center in centers:
		if int(ordinary.get(center, 0)) > 8 or int(elite.get(center, 0)) > 2:
			return false
	return centers.size() <= 6 and elites <= 4 and batch.size() <= 28


func _until(predicate: Callable, choose := false) -> bool:
	for frame in 300:
		if predicate.call():
			return true
		if choose and _in_scene(Game) and paused:
			var button := current_scene.find_child("AbilityChoice1", true, false) as Button
			if button != null and button.is_visible_in_tree():
				button.pressed.emit()
		await physics_frame
	_check(false, "Timed out progressing the endless run")
	return false


func _ready_to_leave(room: Node) -> bool:
	return current_scene == room and is_instance_valid(room) and room.get("_cleared") and not paused


func _hud() -> ShooterRogueHUD:
	return current_scene.get_node("HUD/RogueHUD") as ShooterRogueHUD


func _stage() -> int:
	return int(_hud().get("_endless_stage"))


func _step() -> int:
	return int(_hud().get("_route_step"))


func _wave_count() -> int:
	return int(current_scene.get("_max_wave"))


func _enemies() -> Node2D:
	return current_scene.get_node("BattleViewport/World/Enemies") as Node2D


func _player() -> ShooterPlayer:
	return current_scene.get_node("BattleViewport/World/Player") as ShooterPlayer


func _in_scene(path: String) -> bool:
	return is_instance_valid(current_scene) and current_scene.scene_file_path == path


func _finish() -> void:
	print("Rogue endless smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAILED: " + message)
