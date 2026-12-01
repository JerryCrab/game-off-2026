extends SceneTree

const SCENE := preload("res://scenes/pigment_experiment.tscn")
const RED := ShooterColor.Hue.RED
const GREEN := ShooterColor.Hue.GREEN
const BLUE := ShooterColor.Hue.BLUE
const BLACK := ShooterColor.Hue.BLACK
const WHITE := ShooterColor.Hue.WHITE

var _round: Node2D
var _player: ShooterPlayer
var _enemies: Node2D
var _projectiles: Node2D
var _pickups: Node2D
var _timer: Timer
var _menu: ShooterExperimentMenu
var _tabs: TabContainer
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(func() -> void: quit(1))
	if change_scene_to_packed(SCENE) != OK:
		quit(1)
		return
	await scene_changed
	_bind()
	_check_map()
	await _test_fixed_batch_and_parameters()
	await _test_live_restart()
	await _test_random_and_reset()
	await _test_batch_cap_and_actions()
	await _test_extended_parameters()
	await _test_config_files()
	print("Experiment smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _bind() -> void:
	_round = current_scene as Node2D
	_player = _round.get_node("World/Player")
	_enemies = _round.get_node("World/Enemies")
	_projectiles = _round.get_node("World/Projectiles")
	_pickups = _round.get_node("World/Pickups")
	_timer = _round.get_node("World/SpawnTimer")
	_menu = _round.get_node("HUD/ExperimentMenu")
	_tabs = _menu.find_child("Tabs", true, false) as TabContainer


func _check_map() -> void:
	var samples: Node2D = _round.get_node("World/WeaponSamples")
	_check(samples.get_child_count() == 5 and _pickups.get_child_count() == 6,
		"Weapon zone has all five samples and supply zone has two barrels of each color")
	var counts := [0, 0, 0, 0]
	for node in _pickups.get_children():
		var barrel := node as ShooterPickup
		counts[barrel.pigment_color] += 1
	_check(counts == [0, 2, 2, 2], "All three barrel colors are represented")
	for point in ShooterArena.EXPERIMENT_SPAWN_POINTS + ShooterArena.FIXED_SPAWN_POINTS:
		var legal := ShooterArena.FIELD.grow(-ShooterArena.BODY_RADIUS).has_point(point)
		for obstacle in ShooterArena.OBSTACLES:
			legal = legal and not obstacle.grow(ShooterArena.BODY_RADIUS).has_point(point)
		for zone: Rect2 in ShooterArena.EXPERIMENT_ZONES:
			legal = legal and not zone.grow(50.0).has_point(point)
		_check(legal and point.distance_to(_player.position) >= 240.0,
			"Spawn point %s avoids obstacles, supply zones and the player start" % point)
	var right_side_only := true
	for point in ShooterArena.FIXED_SPAWN_POINTS:
		right_side_only = right_side_only and ShooterArena.FIXED_SPAWN_REGION.has_point(point)
	_check(ShooterArena.FIXED_SPAWN_POINTS.size() == 20 and right_side_only,
		"Exactly twenty fixed spawn points sit inside the single right-hand zone")


func _test_fixed_batch_and_parameters() -> void:
	_round.call("_try_spawn")
	_round.call("_spawn_projectile", Vector2(500, 160), Vector2.RIGHT, false, 8, RED)
	await _key(KEY_ESCAPE)
	_check(paused and _menu.visible and _tabs.get_tab_count() == 4, "Escape opens all four paused tabs")
	_set_option("Strategy", 1)
	_set_counts(12, 12, 0, 0, 0)
	_check(_spin("MeleeCount2").value == 8 and _menu.read_settings().batch_size() == 20,
		"The field caps an excessive increment immediately")

	_set_counts(1, 1, 0, 0, 1)
	_spin("RangedCount1").value = 1
	_tabs.current_tab = 1
	var speed_input := _spin("Speed0").get_line_edit()
	speed_input.grab_focus()
	speed_input.edit()
	await _ticks(2)
	speed_input.text = "180"
	_spin("Damage0").value = 14
	_spin("Health0").value = 50
	_spin("Interval0").value = 0.5
	_spin("Weapon0").value = 16
	_spin("PlayerSpeed").value = 280
	_tabs.current_tab = 0
	await _ticks(2)
	_check(_spin("MeleeCount1").value == 1.0 and _spin("RangedCount1").value == 1.0
		and _spin("MeleeCount4").value == 1.0,
		"Changing tabs preserves drafted counts")
	_press("QueueBatch")
	_press("Continue")
	var first := _snapshot()
	var expected := [
		[RED, ShooterEnemy.Kind.MELEE], [RED, ShooterEnemy.Kind.RANGED],
		[GREEN, ShooterEnemy.Kind.MELEE], [BLACK, ShooterEnemy.Kind.MELEE],
	]
	var types: Array = []
	for enemy: ShooterEnemy in _enemies.get_children():
		types.append([enemy.combat_color, enemy.kind])
	_check(not paused and _timer.is_stopped() and types == expected,
		"The fixed batch has the exact hues and deterministic type distribution")
	_check(_player.move_speed == 280.0 and _projectiles.get_child_count() == 0
		and _pickups.get_child_count() == 6, "Parameters apply and clean-up leaves no old shots or loot")
	_freeze_enemies()
	await _ticks(260)
	_check(_snapshot() == first and _timer.is_stopped(),
		"No extra enemies spawn after multiple random intervals")

	await _key(KEY_ESCAPE)
	_player.position = ShooterArena.FIXED_SPAWN_POINTS[0]
	_press("QueueBatch")
	_press("Continue")
	_check(paused and _snapshot() == first, "A blocked spawn point preserves the current batch")
	_player.position = Vector2(512, 354)
	_press("QueueBatch")
	_press("Continue")
	_check(_snapshot() == first, "Repeating a valid batch uses the same spawn positions and types")
	_freeze_enemies()

	var melee := _enemies.get_child(2) as ShooterEnemy
	_check(melee.move_speed == 180.0 and melee.attack_damage == 14
		and melee.max_health == 50 and melee.attack_interval == 0.5,
		"Melee values match the actual absolute entries from both tabs")
	_player.position = Vector2(465, 360)
	melee.position = Vector2(420, 360)
	melee.call("_move_toward", _player.global_position)
	_check(is_equal_approx(melee.velocity.length(), 180.0), "Actual chasing runs at 180 px/s")
	var player_health := _player.health
	melee.call("_attack")
	_check(_player.health == player_health - 14.0, "A neutral hit actually deals fourteen damage")
	_player.combat_color = RED
	var melee_health := melee.health
	var aim := InputEventMouseMotion.new()
	aim.position = melee.position
	aim.global_position = aim.position
	root.push_input(aim, true)
	Input.action_press("shoot")
	await _ticks(2)
	Input.action_release("shoot")
	_check(melee.health == melee_health - 32.0, "Sixteen knife damage is doubled by favorable red")
	await _ticks(18)
	_player.position = Vector2(465, 360)
	_player.combat_color = BLUE
	Input.action_press("shoot")
	await _ticks(2)
	Input.action_release("shoot")
	_check(melee.health == melee_health - 40.0, "The same green enemy takes eight from inverse blue")
	_player.position = Vector2(465, 360)
	_player.combat_color = GREEN
	_player.call("_set_pigment", GREEN, 4.0)
	player_health = _player.health
	melee.call("_attack")
	_check(_player.health == player_health - 10.0 and _player.combat_color == WHITE
		and _player.pigment_amount(GREEN) == 0.0,
		"The same enemy's fourteen damage empties four matching pigment and deals ten health damage")
	await _ticks(ceili(_player.experiment_settings.stagger_duration * 60.0))


func _test_live_restart() -> void:
	await _key(KEY_ESCAPE)
	_set_counts(0, 0, 0, 0, 0)
	_press("QueueBatch")
	_press("Continue")
	_check(_enemies.get_child_count() == 0 and _timer.is_stopped(), "Zero counts produce a quiet arena")

	_player.take_damage(12)
	_player.call("_set_pigment", RED, 30.0)
	var sample: ShooterWeaponPickup = _round.get_node("World/WeaponSamples/Shotgun")
	_player.position = sample.global_position - Vector2(20.0, 0.0)
	await _ticks(2)
	await _key(KEY_E)
	_pickups.get_child(0).queue_free()
	_round.call("_spawn_projectile", Vector2(450, 260), Vector2.RIGHT, true, 10, WHITE)
	await _key(KEY_ESCAPE)
	_check(_player.health > 0 and _player.weapon.kind == ShooterWeapon.Kind.SHOTGUN,
		"Restart is tested from a live round with a swapped weapon")
	_set_counts(1, 1, 0, 0, 1)
	_spin("RangedCount1").value = 1
	_tabs.current_tab = 1
	var speed := _spin("PlayerSpeed").get_line_edit()
	speed.grab_focus()
	speed.edit()
	await _ticks(2)
	speed.text = "300"
	_press("Restart")
	await scene_changed
	_bind()
	_check(not paused and not _menu.visible and _player.health == 100.0 and _player.combat_color == WHITE
		and _player.pigment_amount(RED) == 100.0 and _player.move_speed == 300.0
		and _player.weapon.kind == ShooterWeapon.Kind.KNIFE,
		"Living restart applies unsubmitted values and resets combat state")
	sample = _round.get_node("World/WeaponSamples/Shotgun")
	_check(_pickups.get_child_count() == 6 and _projectiles.get_child_count() == 0
		and _enemies.get_child_count() == 4 and _timer.is_stopped()
		and sample.weapon.kind == ShooterWeapon.Kind.SHOTGUN,
		"Fixed restart restores samples and barrels, clears shots, and starts exactly one batch")


func _test_random_and_reset() -> void:
	await _key(KEY_ESCAPE)
	_set_option("Strategy", 0)
	_set_option("EnemyType", 2)
	_spin("SpawnInterval").value = 0.10
	_spin("SpawnLimit").value = 2
	_press("Continue")
	_check(not paused and _enemies.get_child_count() == 0 and not _timer.is_stopped(),
		"Returning to random discards the fixed encounter and starts its timer")
	await _ticks(32)
	var correct_enemies := _enemies.get_child_count() == 2
	for enemy: ShooterEnemy in _enemies.get_children():
		correct_enemies = (correct_enemies and enemy.kind == ShooterEnemy.Kind.RANGED
			and enemy.combat_color in ShooterColor.PIGMENTS)
	_check(correct_enemies, "Random ranged mode respects type and the selected cap")

	await _key(KEY_ESCAPE)
	_set_option("EnemyType", 1)
	_spin("SpawnLimit").value = 1
	_press("Restart")
	await scene_changed
	_bind()
	_check(_enemies.get_child_count() == 0 and _timer.time_left > 1.0,
		"Random restart begins the original first-spawn delay")
	var rng: RandomNumberGenerator = _round.get("_rng")
	rng.seed = 14
	var saw_black := false
	for _attempt in range(20):
		_round.call("_try_spawn")
		_timer.stop()
		var enemy := _enemies.get_child(0) as ShooterEnemy
		saw_black = saw_black or (enemy.combat_color == BLACK and enemy.kind == ShooterEnemy.Kind.MELEE)
		enemy.queue_free()
		await _ticks(2)
	_check(saw_black, "Black melee enemies are in the random melee pool")

	await _key(KEY_ESCAPE)
	_press("Reset")
	_check(_spin("PlayerSpeed").value == 260.0 and _spin("Speed0").value == 160.0
		and _spin("Weapon0").value == 10.0 and _spin("SpawnInterval").value == 2.0
		and _spin("SpawnLimit").value == 8.0 and _spin("MeleeCount4").value == 0.0
		and _spin("RangedCount4").value == 0.0,
		"Restore defaults repopulates both tabs")
	_press("Continue")
	_check(_player.move_speed == 260.0 and _player.experiment_settings.weapon_stats[ShooterWeapon.Kind.KNIFE].damage == 10,
		"Continuing applies the restored defaults")


func _snapshot() -> Array:
	var result: Array = []
	for enemy: ShooterEnemy in _enemies.get_children():
		result.append([enemy.position, enemy.combat_color, enemy.kind])
	return result


func _test_batch_cap_and_actions() -> void:
	await _key(KEY_ESCAPE)
	_tabs.current_tab = 0
	_set_option("Strategy", 1)
	_set_counts(10, 0, 0, 0, 0)
	_spin("RangedCount4").value = 10
	var white_ranged := _spin("RangedCount0")
	white_ranged.get_line_edit().grab_focus()
	white_ranged.get_line_edit().edit()
	await _ticks(2)
	white_ranged.get_line_edit().text = "4"
	white_ranged.get_line_edit().text_changed.emit("4")
	await _ticks(2)
	_check(white_ranged.max_value == 0 and white_ranged.value == 0,
		"Typing into any field cannot exceed the shared limit")
	_spin("MeleeCount1").value = 9
	white_ranged.get_line_edit().text = "4"
	white_ranged.get_line_edit().text_changed.emit("4")
	await _ticks(2)
	_check(white_ranged.value == 1 and _menu.read_settings().batch_size() == 20,
		"Reducing one count restores capacity in every other field")
	_press("QueueBatch")
	_press("Continue")
	_check(_enemies.get_child_count() == 20 and _timer.is_stopped(),
		"A full batch uses twenty slots independently of the random cap")
	var black_ranged := _enemies.get_child(-1) as ShooterEnemy
	_check(black_ranged.kind == ShooterEnemy.Kind.RANGED and black_ranged.combat_color == BLACK
		and black_ranged.max_health == 60, "Black ranged uses ranged behavior and the black stat profile")
	_freeze_enemies()
	var victim := _enemies.get_child(0) as ShooterEnemy
	victim.take_damage(victim.health)
	await _ticks(2)
	_round.call("_spawn_projectile", Vector2(735, 360), Vector2.DOWN, false, 8, RED)
	_round.call("_spawn_projectile", Vector2(450, 390), Vector2.RIGHT, true, 8, RED)
	_player.combat_color = RED
	_player.call("_set_pigment", RED, 5.0)
	_player.call("_set_pigment", GREEN, 20.0)
	_player.take_damage(30.0)
	await _key(KEY_ESCAPE)
	_check(_pickups.get_child_count() == 7, "The arena contains existing loot before clearing")
	_press("ClearEnemies")
	_check(paused and _enemies.get_child_count() == 0 and _projectiles.get_child_count() == 1
		and _pickups.get_child_count() == 7, "Clear enemies removes hostile shots and creates no loot")
	_press("ClearDrops")
	_check(_pickups.get_child_count() == 6, "Clear loot preserves all six supply barrels")
	_press("RefillPigment")
	_check(_player.pigment_amount(RED) == 100.0 and _player.pigment_amount(GREEN) == 100.0
		and _player.pigment_amount(BLUE) == 100.0 and _player.health == 70.0
		and _player.combat_color == RED, "Refill restores pigment without healing or recoloring")
	_check(_menu.read_settings().batch_size() == 20, "Debug actions preserve menu drafts")
	_press("Continue")
	_check(_enemies.get_child_count() == 0 and _timer.is_stopped(),
		"Continuing after clearing a fixed batch does not respawn it")


func _test_extended_parameters() -> void:
	var arena := _player.arena
	_player.position = Vector2(185, 225)
	await _ticks(2)
	_check(not _player.has_clear_shot(Vector2(420, 225)), "The default obstacle blocks line of sight")
	var old_health_fraction := _player.health / _player.max_health
	await _key(KEY_ESCAPE)
	_spin("PlayerHealth").value = 200
	_spin("PigmentLimit1").value = 50
	_spin("InitialPigment1").value = 75
	_check(_spin("InitialPigment1").value == 50, "Opening pigment inputs clamp to their own limits")
	_spin("InitialPigment1").value = 20
	_spin("EnemyProjectileSpeed").value = 500
	_spin("ProjectileLifetime").value = 1.0
	_spin("Weapon2_projectile_speed").value = 800
	_spin("Weapon2_pigment_cost").value = 4
	_spin("EnemyWindup1").value = 0.25
	_spin("EnemyRange1").value = 200
	_spin("Multiplier1_2").value = 3
	_spin("Multiplier3_2").value = 0
	_spin("BarrelAmount").value = 45
	_spin("PigmentDropChance").value = 0
	(_menu.find_child("ObstaclesEnabled", true, false) as CheckBox).button_pressed = false
	_press("Continue")
	_check(_player.health == 200 * old_health_fraction and _player.pigment_amount(RED) == 50.0,
		"Continue preserves health fraction and clamps live pigment")
	_check(arena.obstacles_enabled and not _player.has_clear_shot(Vector2(420, 225)),
		"Continue leaves current obstacles operating")
	_check((_pickups.get_child(0) as ShooterPickup).amount == 45, "Existing barrels use the latest refills")
	await _key(KEY_ESCAPE)
	_set_counts(0, 0, 0, 0, 0)
	_press("Restart")
	await scene_changed
	_bind()
	arena = _player.arena
	_player.position = Vector2(185, 225)
	await _ticks(2)
	_check(_player.health == 200 and _player.pigment_amount(RED) == 20.0,
		"Restart applies opening health and pigment")
	_check(not arena.obstacles_enabled and arena.has_open_route(Vector2(185, 225), Vector2(420, 225))
		and _player.has_clear_shot(Vector2(420, 225)), "Disabled obstacles leave neither path nor ray blockers")
	_check(not _player.has_clear_shot(Vector2(0, 225)), "Outer walls survive the obstacle toggle")
	var enemy := _round.call("_spawn_enemy", Vector2(410, 225), true, GREEN) as ShooterEnemy
	enemy.set_physics_process(false)
	_check(enemy.windup_time == 0.25 and enemy.attack_range == 200, "Enemy windup and range are applied")
	enemy.facing = Vector2.LEFT
	enemy.call("_attack")
	var enemy_shot := _projectiles.get_child(0) as ShooterProjectile
	_check(enemy_shot.launch_speed == 500 and enemy_shot.lifetime == 1.0, "Enemy projectile tuning is copied")
	_player.weapon = ShooterExperimentSettings.WEAPONS[ShooterWeapon.Kind.PISTOL]
	_player.combat_color = RED
	_player.facing = Vector2.RIGHT
	_player.call("_fire_weapon")
	var player_shot := _projectiles.get_child(1) as ShooterProjectile
	_check(player_shot.launch_speed == 800 and player_shot.lifetime == 1.0
		and _player.pigment_amount(RED) == 16.0, "Weapon-specific cost and player projectile tuning are applied")
	for projectile in _projectiles.get_children():
		projectile.queue_free()
	enemy.receive_attack(5.0, RED)
	var large := _round.get_node("World/DamageNumber") as Label
	_check(large.text == "15" and large.get_theme_font_size("font_size") == 27
		and large.get_theme_color("font_color") == ShooterColor.PALETTE[RED],
		"Advantaged damage uses the attack color, modified damage and large type")
	enemy.receive_attack(10.0, BLUE)
	var feedback := _round.get_node("World").get_children().filter(
		func(node: Node) -> bool: return node is Label)
	var small := feedback.back() as Label
	_check(small.text == "0" and small.get_theme_font_size("font_size") == 14,
		"Disadvantaged zero damage is shown in small type")
	enemy.receive_attack(20.0, WHITE)
	feedback = _round.get_node("World").get_children().filter(func(node: Node) -> bool: return node is Label)
	var ordinary := feedback.back() as Label
	_check(ordinary.text == "20" and ordinary.get_theme_font_size("font_size") == 19,
		"A lethal neutral hit still has damage feedback in ordinary type")
	_check(_pickups.get_child_count() == 6, "Zero drop probability prevents pigment drops")
	await _ticks(44)
	_check(not is_instance_valid(large) and not is_instance_valid(ordinary),
		"Damage numbers stay after enemy death and expire on schedule")


func _test_config_files() -> void:
	await _key(KEY_ESCAPE)
	var folder := ProjectSettings.globalize_path("res://../tmp")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("config-smoke-%d.json" % OS.get_process_id())
	var copy := path.get_basename() + "-copy.json"
	var dialog: FileDialog = _menu.find_child("ConfigFileDialog", true, false)
	_set_option("Strategy", 1)
	_set_option("EnemyType", int(ShooterTuning.SpawnMode.RANGED_ONLY))
	_set_counts(1, 0, 0, 0, 0)
	_spin("RangedCount0").value = 2
	_spin("PigmentLimit1").value = 160
	_spin("InitialPigment1").value = 141
	_spin("PlayerSpeed").value = 317
	_spin("Weapon2_projectile_speed").value = 987
	_spin("Multiplier1_2").value = 1.37
	_spin("DashMinDistance").value = 180
	_spin("DashMaxDistance").value = 225
	_menu.find_child("DashEnabled", true, false).button_pressed = true
	var preset := ShooterEnemyBehavior.Preset.MELEE_ALERT
	_menu.find_child("PresetMelee%d_%d" % [RED, preset], true, false).button_pressed = true
	_press("ExportConfig")
	_check(dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE, "Export button opens a JSON save dialog")
	await _key(KEY_ESCAPE)
	_check(not dialog.visible and paused and _menu.visible, "Escape closes the dialog before resuming the round")
	_select_config_file(dialog, "ExportConfig", path)
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	_check(parsed is Dictionary, "Export writes valid JSON")
	if not parsed is Dictionary:
		return
	var values: Dictionary = parsed["settings"]
	_check(values["PlayerSpeed"] == 317.0 and values["RangedCount0"] == 2.0
		and values["DashEnabled"] == true and values["MeleePreset1"] == preset,
		"Export captures pending edits from all four pages")
	_press("Reset")
	_set_counts(0, 0, 0, 20, 0)
	_spin("DashMinDistance").value = 600
	var speed_before := _player.move_speed
	_press("QueueBatch")
	_select_config_file(dialog, "ImportConfig", path)
	var imported := _menu.read_settings()
	_check(paused and _menu.visible and not _menu.batch_queued and _player.move_speed == speed_before,
		"Import replaces drafts and clears pending generation without applying changes to the round")
	_check(imported.batch_size() == 3 and imported.strategy == ShooterExperimentSettings.SpawnStrategy.FIXED
		and imported.initial_pigments[0] == 141.0 and imported.weapon_stats[ShooterWeapon.Kind.PISTOL].projectile_speed == 987.0
		and imported.melee_presets[RED] == preset and imported.behavior_parameters.dash.minimum_distance == 180.0,
		"Import restores dependent values and behavior settings through the normal menu readback")
	_select_config_file(dialog, "ExportConfig", copy)
	_check(text == FileAccess.get_file_as_string(copy), "All exported configuration fields round-trip identically")

	var file := FileAccess.open(copy, FileAccess.WRITE)
	file.store_string("{invalid")
	file.close()
	_select_config_file(dialog, "ImportConfig", copy)
	_check((_menu.get("_message") as Label).text.contains(GameText.t("JSON 格式错误（第 %d 行）。").split("%d")[0]), "Invalid JSON has a visible error")
	parsed["version"] = 999
	file = FileAccess.open(copy, FileAccess.WRITE)
	file.store_string(JSON.stringify(parsed))
	file.close()
	_select_config_file(dialog, "ImportConfig", copy)
	_check((_menu.get("_message") as Label).text.contains(GameText.t("此配置文件版本不受支持。")), "Unsupported versions are rejected")
	parsed["version"] = 1
	values["RangedCount0"] = 20
	file = FileAccess.open(copy, FileAccess.WRITE)
	file.store_string(JSON.stringify(parsed))
	file.close()
	_select_config_file(dialog, "ImportConfig", copy)
	_check((_menu.get("_message") as Label).text.contains(GameText.t("固定批次敌人总数超出上限。"))
		and _menu.read_settings().batch_size() == 3, "Out-of-range batches leave the current draft intact")
	_press("Restart")
	await scene_changed
	_bind()
	_check(_player.move_speed == 317.0 and _player.pigment_amount(RED) == 141.0
		and _enemies.get_child_count() == 3,
		"Restart applies imported settings to a new round")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(copy)


func _select_config_file(dialog: FileDialog, button: String, path: String) -> void:
	_press(button)
	dialog.hide()
	dialog.file_selected.emit(path)


func _freeze_enemies() -> void:
	for enemy in _enemies.get_children():
		enemy.set_physics_process(false)


func _set_counts(red: int, green: int, blue: int, white: int, black: int) -> void:
	for hue in range(5):
		_spin("MeleeCount%d" % hue).value = 0
		_spin("RangedCount%d" % hue).value = 0
	for hue in range(5):
		_spin("MeleeCount%d" % hue).value = [white, red, green, blue, black][hue]


func _set_option(id: String, index: int) -> void:
	var option := _menu.find_child(id, true, false) as OptionButton
	option.select(index)
	option.item_selected.emit(index)


func _spin(id: String) -> SpinBox:
	return _menu.find_child(id, true, false) as SpinBox


func _press(id: String) -> void:
	var button := _menu.find_child(id, true, false) as Button
	button.pressed.emit()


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
		_failures += 1
		push_error("FAILED: " + description)
