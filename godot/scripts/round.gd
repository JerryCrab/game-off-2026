extends Node2D

const MELEE_ENEMY := preload("res://scenes/melee_enemy.tscn")
const RANGED_ENEMY := preload("res://scenes/ranged_enemy.tscn")
const ENEMY_PIGMENT := 8
const BARREL_PIGMENT := 40

static var _tuning := ShooterTuning.new()
static var _session_spawn_settings: ShooterTuning.SpawnSettings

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
@onready var _spawn_defaults := ShooterTuning.SpawnSettings.new(spawn_interval, max_enemies, spawn_mode)

var _rng := RandomNumberGenerator.new()
var _loot_rng := RandomNumberGenerator.new()
var _spawn_shape := CircleShape2D.new()
var _finished := false
var _coins := 0
var _pigment_labels: Dictionary[ShooterColor.Hue, Label]
var _pigment_bars: Dictionary[ShooterColor.Hue, ProgressBar]


func _ready() -> void:
	_spawn_shape.radius = ShooterArena.BODY_RADIUS + 4.0
	_player.tuning = _tuning
	_player.arena = _arena
	if _session_spawn_settings != null:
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
	_spawn_timer.start(first_spawn_delay)


func _setup_pigment_experiment() -> void:
	_arena.show_color_zones = false
	_player.pigment_experiment = true
	_player.process_physics_priority = -10
	_player.weapon_context_changed.connect(_update_weapon_hud)
	_player.weapon_projectile_requested.connect(_spawn_weapon_projectile)
	_weapon_text.show()
	_update_weapon_hud()
	_health_bar.step = 0.0
	_coin_text.hide()
	$HUD/Status/Controls.text = "WASD  左键攻击  E 换装  左 Shift 换色  Esc"
	_pause_menu.configure_pigment_experiment()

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
		bar.max_value = ShooterPlayer.PIGMENT_MAX
		var fill := StyleBoxFlat.new()
		fill.bg_color = ShooterColor.PALETTE[hue]
		bar.add_theme_stylebox_override("fill", fill)
		slot.add_child(bar)
		_pigment_labels[hue] = label
		_pigment_bars[hue] = bar
		_update_pigment(hue, _player.pigment_amount(hue))
		var x := 512.0 + (hue - ShooterColor.Hue.GREEN) * 54.0
		_add_pigment_pickup(Vector2(x, 166), hue, BARREL_PIGMENT, ShooterPickup.Kind.PIGMENT_BARREL)
	_player.pigment_changed.connect(_update_pigment)
	_pigments.show()

	if spawn_mode != ShooterTuning.SpawnMode.RANGED_ONLY:
		_spawn_enemy(Vector2(298, 135), false, ShooterColor.Hue.WHITE)
		if max_enemies > 1:
			_spawn_enemy(Vector2(930, 135), false, ShooterColor.Hue.BLACK)


func _input(event: InputEvent) -> void:
	if _finished or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _pause_menu.visible:
		if not _pause_menu.close_spawn_choices():
			_resume()
	else:
		get_tree().paused = true
		var settings := ShooterTuning.SpawnSettings.new(spawn_interval, max_enemies, spawn_mode)
		_pause_menu.open(_tuning, settings, _spawn_defaults)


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
	_spawn_timer.start(spawn_interval)
	if _enemies.get_child_count() >= max_enemies:
		return
	var candidates: Array[Vector2] = []
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _spawn_shape
	query.collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER | ShooterArena.ENEMY
	var space := _arena.get_world_2d().direct_space_state
	for point in ShooterArena.SPAWN_POINTS:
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
	var last_hue := ShooterColor.Hue.BLACK if pigment_experiment and not use_ranged else ShooterColor.Hue.BLUE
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
		enemy.configure_pigment_stats()
	enemy.projectile_requested.connect(_spawn_projectile)
	enemy.died.connect(_enemy_died.bind(enemy))
	_enemies.add_child(enemy)
	return enemy


func _enemy_died(enemy: ShooterEnemy) -> void:
	if _finished:
		enemy.queue_free()
		return
	if pigment_experiment:
		if enemy.combat_color in ShooterColor.PIGMENTS:
			_add_pigment_pickup(enemy.global_position, enemy.combat_color,
				ENEMY_PIGMENT, ShooterPickup.Kind.PIGMENT, _tuning.heal_amount)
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


func _add_pigment_pickup(
	at: Vector2, hue: ShooterColor.Hue, amount: int, kind: ShooterPickup.Kind, heal_amount := 0
) -> void:
	var pickup := ShooterPickup.new()
	pickup.position = _pickups.to_local(at)
	pickup.player = _player
	pickup.kind = kind
	pickup.amount = amount
	pickup.heal_amount = heal_amount
	pickup.pigment_color = hue
	_pickups.add_child(pickup)


func _collect_coins(amount: int) -> void:
	_coins += amount
	_coin_text.text = "金币  %d" % _coins


func _spawn_projectile(
	origin: Vector2, direction: Vector2, from_player: bool, damage: int, attack_color: ShooterColor.Hue,
	speed := 0.0, reach := INF
) -> void:
	if _finished:
		return
	var projectile := ShooterProjectile.new()
	projectile.position = _projectiles.to_local(origin)
	projectile.direction = direction
	projectile.from_player = from_player
	projectile.damage = damage
	projectile.combat_color = attack_color
	projectile.launch_speed = speed
	projectile.distance_left = reach
	_projectiles.add_child(projectile)


func _spawn_weapon_projectile(
	origin: Vector2, direction: Vector2, damage: int, hue: ShooterColor.Hue, speed: float, reach: float
) -> void:
	_spawn_projectile(origin, direction, true, damage, hue, speed, reach)


func _update_weapon_hud() -> void:
	_weapon_text.text = "武器  " + _player.weapon.title
	var pickup := _player.nearby_weapon
	_weapon_hint.visible = pickup != null
	if pickup != null:
		_weapon_hint.text = "E 换为 %s  ·  每次消耗 %d 颜料" % [pickup.weapon.title, pickup.weapon.pigment_cost]


func _update_health(current: float, maximum: int) -> void:
	_health_text.text = "生命  %s / %d" % [String.num(current, 2).trim_suffix(".0"), maximum]
	_health_bar.max_value = maximum
	_health_bar.value = current


func _update_color(hue: ShooterColor.Hue) -> void:
	_color_text.text = "颜色  " + ShooterColor.LABELS[hue]
	_color_text.add_theme_color_override("font_color", ShooterColor.PALETTE[hue])


func _update_pigment(hue: ShooterColor.Hue, amount: float) -> void:
	_pigment_labels[hue].text = "%s  %s" % [
		ShooterColor.LABELS[hue], String.num(amount, 2).trim_suffix(".0"),
	]
	_pigment_bars[hue].value = amount


func _finish() -> void:
	_finished = true
	_spawn_timer.stop()
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_end_screen.show()
