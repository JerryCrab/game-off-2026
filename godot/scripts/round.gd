extends Node2D

const MELEE_ENEMY := preload("res://scenes/melee_enemy.tscn")
const RANGED_ENEMY := preload("res://scenes/ranged_enemy.tscn")

static var _tuning := ShooterTuning.new()
static var _session_spawn_settings: ShooterTuning.SpawnSettings

@export_range(0.1, 30.0, 0.05) var first_spawn_delay := 1.2
@export_range(0.1, 30.0, 0.05) var spawn_interval := 2.0
@export_range(1, 24, 1) var max_enemies := 8
@export_range(50.0, 500.0) var spawn_safe_distance := 240.0
@export var spawn_mode := ShooterTuning.SpawnMode.MIXED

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
@onready var _end_screen: Control = $HUD/EndScreen
@onready var _pause_menu: ShooterPauseMenu = $HUD/PauseMenu
@onready var _spawn_defaults := ShooterTuning.SpawnSettings.new(spawn_interval, max_enemies, spawn_mode)

var _rng := RandomNumberGenerator.new()
var _loot_rng := RandomNumberGenerator.new()
var _spawn_shape := CircleShape2D.new()
var _finished := false
var _coins := 0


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
	_update_health(_player.health, _player.max_health)
	_update_color(_player.combat_color)
	_spawn_timer.start(first_spawn_delay)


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
	var scene := RANGED_ENEMY if use_ranged else MELEE_ENEMY
	var enemy := scene.instantiate() as ShooterEnemy
	enemy.position = candidates[_rng.randi_range(0, candidates.size() - 1)]
	enemy.target = _player
	enemy.arena = _arena
	enemy.tuning = _tuning
	enemy.combat_color = _rng.randi_range(ShooterColor.Hue.RED, ShooterColor.Hue.BLUE) as ShooterColor.Hue
	enemy.projectile_requested.connect(_spawn_projectile)
	enemy.died.connect(_enemy_died.bind(enemy))
	_enemies.add_child(enemy)


func _enemy_died(enemy: ShooterEnemy) -> void:
	if not _finished and _loot_rng.randi_range(1, 100) <= _tuning.drop_chance:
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


func _collect_coins(amount: int) -> void:
	_coins += amount
	_coin_text.text = "金币  %d" % _coins


func _spawn_projectile(
	origin: Vector2, direction: Vector2, from_player: bool, damage: int, attack_color: ShooterColor.Hue
) -> void:
	if _finished:
		return
	var projectile := ShooterProjectile.new()
	projectile.position = _projectiles.to_local(origin)
	projectile.direction = direction
	projectile.from_player = from_player
	projectile.damage = damage
	projectile.combat_color = attack_color
	_projectiles.add_child(projectile)


func _update_health(current: int, maximum: int) -> void:
	_health_text.text = "生命  %d / %d" % [current, maximum]
	_health_bar.max_value = maximum
	_health_bar.value = current


func _update_color(hue: ShooterColor.Hue) -> void:
	_color_text.text = "颜色  " + ShooterColor.LABELS[hue]
	_color_text.add_theme_color_override("font_color", ShooterColor.PALETTE[hue])


func _finish() -> void:
	_finished = true
	_spawn_timer.stop()
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_end_screen.show()
