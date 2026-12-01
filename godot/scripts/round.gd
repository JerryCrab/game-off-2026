extends Node2D

const MELEE_ENEMY := preload("res://scenes/melee_enemy.tscn")
const RANGED_ENEMY := preload("res://scenes/ranged_enemy.tscn")

static var _tuning := ShooterTuning.new()
static var _session_spawn_settings: ShooterTuning.SpawnSettings
static var _experiment_settings := ShooterExperimentSettings.new()

@export_range(0.1, 30.0, 0.05) var first_spawn_delay := 1.2
@export_range(0.1, 30.0, 0.05) var spawn_interval := 2.0
@export_range(1, 24, 1) var max_enemies := 8
@export_range(50.0, 500.0) var spawn_safe_distance := 240.0
@export var spawn_mode := ShooterTuning.SpawnMode.MIXED
@export var pigment_experiment := false

@onready var _world: Node2D = $World
@onready var _arena: ShooterArena = $World/Arena
@onready var _player: ShooterPlayer = $World/Player
@onready var _enemies: Node2D = $World/Enemies
@onready var _projectiles: Node2D = $World/Projectiles
@onready var _pickups: Node2D = $World/Pickups
@onready var _spawn_timer: Timer = $World/SpawnTimer
@onready var _health_text: Label = $HUD/Status/HealthText
@onready var _health_bar: ProgressBar = $HUD/Status/HealthBar
@onready var _color_text: Label = $HUD/Status/PlayerColor
@onready var _coin_text: Label = $HUD/Status/Coins
@onready var _pigments: HBoxContainer = $HUD/Pigments
@onready var _weapon_text: Label = $HUD/Status/Weapon
@onready var _weapon_hint: Label = $HUD/WeaponHint
@onready var _end_screen: Control = $HUD/EndScreen
@onready var _pause_menu: ShooterPauseMenu = $HUD/PauseMenu
@onready var _experiment_menu: ShooterExperimentMenu = get_node_or_null("HUD/ExperimentMenu")
@onready var _spawn_status: Label = get_node_or_null("HUD/SpawnStatus")
@onready var _spawn_defaults := ShooterTuning.SpawnSettings.new(spawn_interval, max_enemies, spawn_mode)

var _rng := RandomNumberGenerator.new()
var _loot_rng := RandomNumberGenerator.new()
var _spawn_shape := CircleShape2D.new()
var _finished := false
var _coins := 0
var _fixed_batch_started := false
var _enemy_skill_effects: ShooterEnemySkillEffects
var _battle_audio: ShooterBattleAudio
var _pigment_labels: Dictionary[ShooterColor.Hue, Label]
var _pigment_bars: Dictionary[ShooterColor.Hue, ProgressBar]


func _ready() -> void:
	GameText.translate_tree(self)
	get_window().content_scale_size = Vector2i(1024, 720)
	_spawn_shape.radius = ShooterArena.BODY_RADIUS + 4.0
	_player.tuning = _tuning
	_player.arena = _arena
	_setup_battle_audio()
	if not pigment_experiment and _session_spawn_settings != null:
		_apply_spawn_settings(_session_spawn_settings)
	_pause_menu.continue_requested.connect(_resume)
	_player.health_changed.connect(_update_health)
	_player.color_changed.connect(_update_color)
	_player.died.connect(_finish)
	_player.projectile_requested.connect(_spawn_projectile)
	_spawn_timer.timeout.connect(_try_spawn)
	if pigment_experiment:
		_setup_pigment_experiment()
	_update_health(_player.health, _player.max_health)
	_update_color(_player.combat_color)
	if pigment_experiment and _experiment_settings.strategy == ShooterExperimentSettings.SpawnStrategy.FIXED:
		_spawn_fixed_batch()
	else:
		_spawn_timer.start(first_spawn_delay)
	_update_spawn_status()


func _setup_battle_audio() -> void:
	_battle_audio = ShooterBattleAudio.new()
	_battle_audio.name = "BattleAudio"
	add_child(_battle_audio)
	_player.weapon_fired.connect(_battle_audio.play_weapon)
	_player.battle_cue_requested.connect(_battle_audio.play_cue)
	_player.damaged.connect(_battle_audio.play_cue.bind(ShooterBattleAudio.Cue.PLAYER_HURT))


func _connect_enemy_audio(enemy: ShooterFighter) -> void:
	enemy.damaged.connect(_battle_audio.play_cue.bind(ShooterBattleAudio.Cue.ENEMY_HIT))


func _setup_pigment_experiment() -> void:
	_enemy_skill_effects = ShooterEnemySkillEffects.new()
	_enemy_skill_effects.name = "EnemySkillEffects"
	_world.add_child(_enemy_skill_effects)
	_arena.show_color_zones = false
	_arena.show_experiment_zones = true
	if not _experiment_settings.obstacles_enabled:
		_arena.disable_obstacles()
	first_spawn_delay = _experiment_settings.first_spawn_delay
	_player.pigment_experiment = true
	_apply_experiment_parameters(true)
	_experiment_menu.apply_requested.connect(_apply_experiment_menu)
	_experiment_menu.clear_enemies_requested.connect(_clear_enemies_from_menu)
	_experiment_menu.clear_drops_requested.connect(_clear_drops_from_menu)
	_experiment_menu.refill_requested.connect(_refill_from_menu)
	_player.process_physics_priority = -10
	_player.weapon_context_changed.connect(_update_weapon_hud)
	_player.weapon_projectile_requested.connect(_spawn_weapon_projectile)
	_weapon_text.show()
	_update_weapon_hud()
	_health_bar.step = 0.0
	_coin_text.hide()
	$HUD/Status/Controls.text = GameText.t("WASD  左键攻击  E 换装  左 Shift 换色  Esc")
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var slot := HBoxContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pigments.add_child(slot)
		var label := Label.new()
		label.custom_minimum_size.x = 85.0
		label.add_theme_color_override("font_color", ShooterColor.PALETTE[hue])
		slot.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 8.0
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.step = 0.0
		bar.max_value = _player.pigment_limit(hue)
		var fill := StyleBoxFlat.new()
		fill.bg_color = ShooterColor.PALETTE[hue]
		bar.add_theme_stylebox_override("fill", fill)
		slot.add_child(bar)
		_pigment_labels[hue] = label
		_pigment_bars[hue] = bar
		_update_pigment(hue, _player.pigment_amount(hue))
		var x := 512.0 + (hue - ShooterColor.Hue.GREEN) * 54.0
		for y in [133.0, 183.0]:
			_add_pigment_pickup(Vector2(x, y), hue, _experiment_settings.barrel_amount,
				ShooterPickup.Kind.PIGMENT_BARREL)
	_player.pigment_changed.connect(_update_pigment)
	_pigments.show()

func _input(event: InputEvent) -> void:
	if _finished or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if pigment_experiment:
		if not _experiment_menu.visible:
			get_tree().paused = true
			_experiment_menu.open(_experiment_settings, _spawn_status.text)
		elif not _experiment_menu.close_spawn_choices():
			_apply_experiment_menu(false)
	elif _pause_menu.visible:
		if not _pause_menu.close_spawn_choices():
			_resume()
	else:
		get_tree().paused = true
		var settings := ShooterTuning.SpawnSettings.new(spawn_interval, max_enemies, spawn_mode)
		_pause_menu.open(_tuning, settings, _spawn_defaults)


func _apply_experiment_menu(restart: bool) -> void:
	var settings := _experiment_menu.read_settings()
	var fixed := settings.strategy == ShooterExperimentSettings.SpawnStrategy.FIXED
	var queue_batch := _experiment_menu.batch_queued and fixed
	if fixed and settings.batch_size() > ShooterArena.FIXED_SPAWN_POINTS.size():
		_experiment_menu.show_message(GameText.f("共 %d 只，固定出生点最多 %d 个。请减少数量。", [
			settings.batch_size(), ShooterArena.FIXED_SPAWN_POINTS.size(),
		]))
		return
	if queue_batch and not restart and not _fixed_points_clear(settings.batch_size()):
		_experiment_menu.show_message(GameText.t("玩家挡住了固定出生点。请用重开，或继续后移开再生成。"))
		_experiment_menu.batch_queued = false
		return

	var mode_changed := settings.strategy != _experiment_settings.strategy
	var interval_changed := not is_equal_approx(settings.spawn_interval, _experiment_settings.spawn_interval)
	_experiment_settings = settings
	if restart:
		get_tree().paused = false
		get_tree().reload_current_scene()
		return

	if mode_changed or queue_batch:
		_clear_encounter()
		_fixed_batch_started = false
	_apply_experiment_parameters()
	if fixed:
		_spawn_timer.stop()
		if queue_batch:
			_spawn_fixed_batch()
	elif mode_changed or interval_changed:
		_spawn_timer.start(spawn_interval)
	_update_spawn_status()
	_experiment_menu.hide()
	_player.resume_input()
	get_tree().paused = false


func _apply_experiment_parameters(opening := false) -> void:
	spawn_mode = _experiment_settings.spawn_mode
	spawn_interval = _experiment_settings.spawn_interval
	max_enemies = _experiment_settings.max_enemies
	spawn_safe_distance = _experiment_settings.spawn_safe_distance
	_player.apply_experiment_settings(_experiment_settings, opening)
	for node in _enemies.get_children():
		var enemy := node as ShooterEnemy
		enemy.apply_experiment_stats(_experiment_settings)
	for node in _pickups.get_children():
		var pickup := node as ShooterPickup
		match pickup.kind:
			ShooterPickup.Kind.PIGMENT:
				pickup.amount = _experiment_settings.pigment_drop_amount
				pickup.heal_amount = _experiment_settings.heal_amount
			ShooterPickup.Kind.PIGMENT_BARREL:
				pickup.amount = _experiment_settings.barrel_amount
	_update_weapon_hud()


func _fixed_points_clear(count: int) -> bool:
	var clearance := 2.0 * ShooterArena.BODY_RADIUS + 1.0
	for index in range(count):
		if _player.global_position.distance_squared_to(ShooterArena.FIXED_SPAWN_POINTS[index]) < clearance * clearance:
			return false
	return true


func _spawn_fixed_batch() -> void:
	var point_index := 0
	for hue: ShooterColor.Hue in ShooterExperimentSettings.BATCH_HUES:
		for _copy in range(_experiment_settings.melee_count_by_hue[hue]):
			_spawn_enemy(ShooterArena.FIXED_SPAWN_POINTS[point_index], false, hue)
			point_index += 1
		for _copy in range(_experiment_settings.ranged_count_by_hue[hue]):
			_spawn_enemy(ShooterArena.FIXED_SPAWN_POINTS[point_index], true, hue)
			point_index += 1
	_fixed_batch_started = true


func _clear_encounter() -> void:
	if _enemy_skill_effects != null:
		_enemy_skill_effects.clear()
	for enemy in _enemies.get_children():
		_enemies.remove_child(enemy)
		enemy.queue_free()
	for node in _projectiles.get_children():
		var projectile := node as ShooterProjectile
		if not projectile.from_player:
			_projectiles.remove_child(projectile)
			projectile.queue_free()


func _clear_enemies_from_menu() -> void:
	_clear_encounter()
	_update_spawn_status()
	_experiment_menu.show_message(GameText.t("已清除场上怪物和敌弹。"))


func _clear_drops_from_menu() -> void:
	for node in _pickups.get_children():
		var pickup := node as ShooterPickup
		if pickup.kind != ShooterPickup.Kind.PIGMENT_BARREL:
			_pickups.remove_child(pickup)
			pickup.queue_free()
	_experiment_menu.show_message(GameText.t("已清除掉落物，颜料桶保留。"))


func _refill_from_menu() -> void:
	_player.refill_pigments()
	_experiment_menu.show_message(GameText.t("三色颜料已补满。"))


func _update_spawn_status() -> void:
	if not pigment_experiment:
		return
	var alive := 0
	for enemy in _enemies.get_children():
		if not enemy.is_queued_for_deletion():
			alive += 1
	if _experiment_settings.strategy == ShooterExperimentSettings.SpawnStrategy.RANDOM:
		_spawn_status.text = GameText.f("随机无限  ·  场上 %d / %d", [alive, max_enemies])
	elif _fixed_batch_started:
		_spawn_status.text = GameText.f("固定批次  ·  场上 %d 只", alive)
	else:
		_spawn_status.text = GameText.t("固定批次  ·  待生成")


func _resume() -> void:
	_session_spawn_settings = _pause_menu.apply_to(_tuning)
	_apply_spawn_settings(_session_spawn_settings)
	for child in _enemies.get_children():
		var enemy := child as ShooterEnemy
		enemy.update_max_health()
	_player.resume_input()
	get_tree().paused = false


func _apply_spawn_settings(settings: ShooterTuning.SpawnSettings) -> void:
	if not is_equal_approx(spawn_interval, settings.interval) and not _spawn_timer.is_stopped():
		_spawn_timer.start(settings.interval)
	spawn_interval = settings.interval
	max_enemies = settings.limit
	spawn_mode = settings.mode


func _unhandled_input(event: InputEvent) -> void:
	if _finished and event.is_action_pressed("restart"):
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()


func _try_spawn() -> void:
	if _finished:
		return
	if pigment_experiment and _experiment_settings.strategy == ShooterExperimentSettings.SpawnStrategy.FIXED:
		return
	_spawn_timer.start(spawn_interval)
	if _enemies.get_child_count() >= max_enemies:
		return
	var candidates: Array[Vector2] = []
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _spawn_shape
	query.collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER | ShooterArena.ENEMY
	var space := _arena.get_world_2d().direct_space_state
	var points := ShooterArena.EXPERIMENT_SPAWN_POINTS if pigment_experiment else ShooterArena.SPAWN_POINTS
	for point in points:
		if point.distance_squared_to(_player.global_position) < spawn_safe_distance * spawn_safe_distance:
			continue
		query.transform = Transform2D(0.0, point)
		if space.intersect_shape(query, 1).is_empty():
			candidates.append(point)
	if candidates.is_empty():
		return
	var use_ranged := spawn_mode == ShooterTuning.SpawnMode.RANGED_ONLY
	if spawn_mode == ShooterTuning.SpawnMode.MIXED:
		use_ranged = _rng.randi_range(0, 1) == 1
	var spawn_point := candidates[_rng.randi_range(0, candidates.size() - 1)]
	var last_hue := ShooterColor.Hue.BLUE
	if pigment_experiment:
		last_hue = ShooterExperimentSettings.last_random_hue(use_ranged)
	var hue := _rng.randi_range(ShooterColor.Hue.RED, last_hue) as ShooterColor.Hue
	_spawn_enemy(spawn_point, use_ranged, hue)


func _spawn_enemy(at: Vector2, use_ranged: bool, hue: ShooterColor.Hue) -> ShooterEnemy:
	var scene := RANGED_ENEMY if use_ranged else MELEE_ENEMY
	var enemy := scene.instantiate() as ShooterEnemy
	enemy.position = at
	enemy.target = _player
	enemy.arena = _arena
	enemy.tuning = _tuning
	enemy.combat_color = hue
	enemy.pigment_experiment = pigment_experiment
	if pigment_experiment:
		enemy.apply_experiment_stats(_experiment_settings)
		enemy.attack_received.connect(_show_damage_number.bind(enemy))
		enemy.dash_traveled.connect(_enemy_skill_effects.add_dash_travel)
		enemy.recolor_completed.connect(_enemy_skill_effects.add_recolor)
	enemy.projectile_requested.connect(_spawn_projectile)
	enemy.died.connect(_enemy_died.bind(enemy))
	_connect_enemy_audio(enemy)
	_enemies.add_child(enemy)
	_update_spawn_status()
	return enemy


func _enemy_died(enemy: ShooterEnemy) -> void:
	if _finished:
		enemy.queue_free()
		return
	_show_enemy_death(enemy)
	if pigment_experiment:
		if (enemy.combat_color in ShooterColor.PIGMENTS
				and _loot_rng.randi_range(1, 100) <= _experiment_settings.pigment_drop_chance):
			_add_pigment_pickup(enemy.global_position, enemy.combat_color,
				_experiment_settings.pigment_drop_amount, ShooterPickup.Kind.PIGMENT, _experiment_settings.heal_amount)
	elif _loot_rng.randi_range(1, 100) <= _tuning.drop_chance:
		var pickup := ShooterPickup.new()
		pickup.position = _pickups.to_local(enemy.global_position)
		pickup.player = _player
		if _loot_rng.randi_range(1, 100) <= _tuning.health_drop_share:
			pickup.kind = ShooterPickup.Kind.HEALTH
			pickup.amount = _tuning.heal_amount
		else:
			pickup.kind = ShooterPickup.Kind.COIN
			pickup.amount = _tuning.coin_amount
			pickup.coins_collected.connect(_collect_coins)
		_pickups.add_child(pickup)
	enemy.queue_free()
	_update_spawn_status.call_deferred()


func _show_enemy_death(enemy: ShooterEnemy) -> void:
	var strength := 1.35 if enemy.elite else clampf(enemy.scale.x, 0.7, 1.2)
	ShooterDeathBurst.spawn(_world, enemy.global_position, _player.global_position, [enemy.combat_color], strength)


func _add_pigment_pickup(
	at: Vector2, hue: ShooterColor.Hue, amount: int, kind: ShooterPickup.Kind, heal_amount := 0
) -> ShooterPickup:
	var pickup := ShooterPickup.new()
	pickup.position = _pickups.to_local(at)
	pickup.player = _player
	pickup.kind = kind
	pickup.amount = amount
	pickup.heal_amount = heal_amount
	pickup.pigment_color = hue
	_pickups.add_child(pickup)
	return pickup


func _collect_coins(amount: int) -> void:
	_coins += amount
	_coin_text.text = GameText.f("金币  %d", _coins)


func _spawn_projectile(
	origin: Vector2, direction: Vector2, from_player: bool, damage: float, attack_color: ShooterColor.Hue,
	speed := 0.0, reach := INF
) -> ShooterProjectile:
	if _finished:
		return null
	var projectile := ShooterProjectile.new()
	projectile.position = _projectiles.to_local(origin)
	projectile.direction = direction
	projectile.from_player = from_player
	projectile.damage = damage
	projectile.combat_color = attack_color
	projectile.launch_speed = speed
	projectile.distance_left = reach
	if pigment_experiment:
		projectile.lifetime = _experiment_settings.projectile_lifetime
		if not from_player:
			projectile.launch_speed = _experiment_settings.enemy_projectile_speed
	_projectiles.add_child(projectile)
	if not from_player:
		_battle_audio.play_cue(ShooterBattleAudio.Cue.ENEMY_FIRE)
	return projectile


func _spawn_weapon_projectile(
	origin: Vector2, direction: Vector2, damage: float, hue: ShooterColor.Hue, speed: float, reach: float
) -> ShooterProjectile:
	var projectile := _spawn_projectile(origin, direction, true, damage, hue, speed, reach)
	if projectile != null and pigment_experiment:
		var stats := _experiment_settings.weapon_stats[_player.weapon.kind]
		projectile.knockback = stats.knockback
		projectile.hit_stun = stats.hit_stun
		projectile.knockback_stack = stats.knockback_stack
		projectile.shooter = _player
		projectile.volley = Engine.get_physics_frames() + 1
		projectile.rainbow = _player.weapon.kind == ShooterWeapon.Kind.RAINBOW
		projectile.hit_slow = stats.hit_slow
		projectile.slow_time = stats.slow_time
	return projectile


func _update_weapon_hud() -> void:
	_weapon_text.text = GameText.t("武器  ") + _player.weapon.display_title()
	var pickup := _player.nearby_weapon
	_weapon_hint.visible = pickup != null
	if pickup != null and _player.weapon_inventory:
		var configured := _experiment_settings.weapon_stats[pickup.weapon.kind]
		if pickup.weapon.special:
			_weapon_hint.text = GameText.f("E 拿起特殊武器 %s  ·  单独占一格%s", [configured.display_title(),
				GameText.f("，手上的%s留在地上", _player.player_state.special_weapon.display_title()) if _player.player_state.special_weapon != null else ""])
			if pickup.weapon.kind == ShooterWeapon.Kind.RAINBOW:
				_weapon_hint.text += GameText.f(" · 剩余 %d 发，用尽后消失；子弹自动变成克制色", pickup.rainbow_ammo)
		elif _player.player_state.owned_weapon(pickup.weapon.kind) != null:
			_weapon_hint.text = GameText.f("%s 已在武器栏  ·  E 切过去", configured.display_title())
		else:
			_weapon_hint.text = GameText.f("E 拿起 %s  ·  之后一直持有，按 %d 或 Tab 切换", [configured.display_title(),
				_player.player_state.weapons.size() + 1])
	elif pickup != null:
		var configured := _experiment_settings.weapon_stats[pickup.weapon.kind]
		if pickup.weapon.kind == ShooterWeapon.Kind.RAINBOW:
			_weapon_hint.text = GameText.f("E 换为 %s · 剩余 %d 发，用尽后消失；子弹自动变成克制色并消耗对应颜料，对白色和黑色使用白弹",
				[configured.display_title(), pickup.rainbow_ammo])
		elif _experiment_settings.pigment_per_damage > 0.0:
			_weapon_hint.text = GameText.f("E 换为 %s  ·  颜料按打出的伤害扣，打空不扣", configured.display_title())
		else:
			_weapon_hint.text = GameText.f("E 换为 %s  ·  每次消耗 %d 颜料", [configured.display_title(), configured.pigment_cost])


func _update_health(current: float, maximum: int) -> void:
	_health_text.text = GameText.f("生命  %s / %d", [String.num(current, 2).trim_suffix(".0"), maximum])
	_health_bar.max_value = maximum
	_health_bar.value = current


func _update_color(hue: ShooterColor.Hue) -> void:
	_color_text.text = GameText.t("颜色  ") + ShooterColor.LABELS[hue]
	_color_text.add_theme_color_override("font_color", ShooterColor.PALETTE[hue])
	if pigment_experiment:
		for enemy: Node2D in _enemies.get_children():
			enemy.queue_redraw()


func _update_pigment(hue: ShooterColor.Hue, amount: float) -> void:
	_pigment_labels[hue].text = "%s  %s" % [
		ShooterColor.LABELS[hue], String.num(amount, 2).trim_suffix(".0"),
	]
	var bar := _pigment_bars[hue]
	bar.max_value = _player.pigment_limit(hue)
	bar.value = amount


func _show_damage_number(amount: float, hue: ShooterColor.Hue, enemy: ShooterEnemy) -> void:
	var label := make_damage_number(amount, hue, enemy.damage_feedback_hue())
	_world.add_child(label, true)
	label.position = _world.to_local(enemy.global_position) + Vector2(randf_range(-11.0, 11.0), -52.0)
	label.position.x -= label.get_combined_minimum_size().x * 0.5
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 28.0, 0.65)
	tween.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.30)
	tween.chain().tween_callback(label.queue_free)


static func make_damage_number(amount: float, hue: ShooterColor.Hue, defense_hue: ShooterColor.Hue) -> Label:
	var label := Label.new()
	label.name = "DamageNumber"
	label.text = String.num(amount, 4).trim_suffix(".0")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 3
	label.add_theme_color_override("font_color", ShooterColor.PALETTE[hue])
	label.add_theme_color_override("font_outline_color", Color("#0b1116"))
	label.add_theme_constant_override("outline_size", 4)
	var font_size := 19
	match ShooterColor.relation(hue, defense_hue):
		ShooterColor.Relation.ADVANTAGE:
			font_size = 27
		ShooterColor.Relation.DISADVANTAGE:
			font_size = 14
	label.add_theme_font_size_override("font_size", font_size)
	return label


func _finish() -> void:
	_finished = true
	_spawn_timer.stop()
	if _enemy_skill_effects != null:
		_enemy_skill_effects.clear()
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_end_screen.show()
