class_name ShooterBattleLighting
extends Node2D
## Owns the battle canvas ambient, pooled local lights and batched additive glow.
## Only descendants of the controller's parent participate.

const TERRAIN_LIGHT_MASK := 2
const SOFT_LIGHT := preload("res://resources/vfx/light-particle-pack-v1/radial_soft_256.png")
const ROOMS := preload("res://scripts/rogue_rooms.gd")
const POINT_BUDGET := 7
const SELECTION_PERIOD := 0.15
const KEEP_DISTANCE := 24.0
const DARK_GLOW := Color("#8a839e")
const WHITE_GLOW := Color("#e4edfa")
const GOLD_GLOW := Color("#f2c14e")
const TEAL_GLOW := Color("#8fe3d6")

enum Kind { PLAYER, ELITE, ENEMY, PROJECTILE, PICKUP, UNLIT }

var ambient_color := Color(0.56, 0.58, 0.62):
	set(value):
		ambient_color = value
		_update_ambient()
var lighting_enabled: bool:
	get:
		return _lighting_enabled
	set(value):
		set_lighting_enabled(value)

var _lighting_enabled := true

var _world: Node
var _ambient: CanvasModulate
var _unshaded := CanvasItemMaterial.new()
var _sources: Dictionary[Node2D, Kind] = {}
var _point_lights: Array[PointLight2D] = []
var _targets: Array[Node2D] = []
var _player: ShooterPlayer
var _selection_left := 0.0


func _ready() -> void:
	_world = get_parent()
	# Keep the light overlay above the arena and below world items at the same Z.
	_world.move_child.call_deferred(self, mini(1, get_index()))
	_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var additive := CanvasItemMaterial.new()
	additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive
	_ambient = CanvasModulate.new()
	_ambient.name = "Ambient"
	add_child(_ambient)
	_update_ambient()
	for index in POINT_BUDGET:
		var light := PointLight2D.new()
		light.texture = SOFT_LIGHT
		light.range_item_cull_mask = TERRAIN_LIGHT_MASK
		light.enabled = false
		add_child(light)
		_point_lights.append(light)
		_targets.append(null)
	_scan_initial(_world)
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)
	set_process(lighting_enabled)


func _exit_tree() -> void:
	for source in _sources:
		if is_instance_valid(source) and source.material == _unshaded:
			source.material = null
	get_tree().node_added.disconnect(_on_node_added)
	get_tree().node_removed.disconnect(_on_node_removed)
	_sources.clear()


func set_lighting_enabled(enabled: bool) -> void:
	_lighting_enabled = enabled
	_update_ambient()
	_selection_left = 0.0
	set_process(enabled)
	for source in _sources:
		_update_material(source)
	if enabled and _point_lights.size() == POINT_BUDGET:
		_select_targets()
		_update_point_lights()
	elif not enabled:
		for light in _point_lights:
			light.enabled = false
	queue_redraw()


func emitter_count() -> int:
	var count := 0
	for kind in _sources.values():
		if kind != Kind.UNLIT:
			count += 1
	return count


func active_point_light_count() -> int:
	var count := 0
	for light in _point_lights:
		if light.enabled:
			count += 1
	return count


func _update_ambient() -> void:
	if is_instance_valid(_ambient):
		_ambient.color = ambient_color if lighting_enabled else Color.WHITE


func _scan_initial(node: Node) -> void:
	for child in node.get_children():
		_on_node_added(child)
		if child != self and not child is Viewport and not child is CanvasLayer:
			_scan_initial(child)


func _on_node_added(node: Node) -> void:
	if not node is Node2D or not _world.is_ancestor_of(node):
		return
	if node.get_viewport() != get_viewport():
		return
	var kind := _source_kind(node)
	if kind < 0:
		return
	_sources[node as Node2D] = kind as Kind
	_update_material(node)
	if node is ShooterPlayer:
		_player = node
		_selection_left = 0.0
	queue_redraw()


func _source_kind(node: Node2D) -> int:
	if node is ShooterPlayer:
		return Kind.PLAYER
	if node is ShooterRogueBoss or (node is ShooterEnemy and node.elite):
		return Kind.ELITE
	if node is ShooterEnemy or node is ShooterRogueBossBubble:
		return Kind.ENEMY
	if node is ShooterProjectile:
		return Kind.PROJECTILE
	if node is ShooterPickup or node is ShooterWeaponPickup or node is ShooterUpgradePickup:
		return Kind.PICKUP
	if node is ShooterRogueBossField or node is ShooterRogueVineField or node is ShooterEnemySkillEffects \
			or node is ShooterRingFx or node is ShooterDeathBurst or node is ShooterPlayerClone:
		return Kind.UNLIT
	return -1


func _on_node_removed(node: Node) -> void:
	if not node is Node2D or not _sources.erase(node):
		return
	if node.material == _unshaded:
		node.material = null
	for index in POINT_BUDGET:
		if _targets[index] == node:
			_targets[index] = null
			_point_lights[index].enabled = false
	if node == _player:
		_player = null
	queue_redraw()


func _update_material(source: Node2D) -> void:
	if lighting_enabled and source.material == null and not source.use_parent_material:
		source.material = _unshaded
	elif not lighting_enabled and source.material == _unshaded:
		source.material = null


func _process(delta: float) -> void:
	_selection_left -= delta
	if _selection_left <= 0.0:
		_selection_left = SELECTION_PERIOD
		_select_targets()
	_update_point_lights()
	queue_redraw()


func _update_point_lights() -> void:
	for index in POINT_BUDGET:
		var target := _targets[index]
		var light := _point_lights[index]
		light.enabled = is_instance_valid(target) and _visible_source(target)
		if not light.enabled:
			continue
		var kind := _sources[target]
		var tint := _glow_color(target)
		var profile := Vector2(168.0, 0.56) if target is ShooterRogueBoss else _point_profile(kind)
		light.position = to_local(target.global_position)
		light.color = tint
		light.energy = profile.y
		light.texture_scale = profile.x / float(SOFT_LIGHT.get_width())


func _select_targets() -> void:
	var origin := _player.global_position if is_instance_valid(_player) else global_position
	var previous := _targets.duplicate()
	_targets.fill(null)
	if is_instance_valid(_player) and _visible_source(_player):
		_targets[0] = _player
	_select_group(Kind.ELITE, 1, 2, origin, previous)
	_select_group(Kind.ENEMY, 2, 5, origin, previous)
	_select_group(Kind.PROJECTILE, 5, POINT_BUDGET, origin, previous)


func _select_group(kind: Kind, first: int, end: int, origin: Vector2, previous: Array[Node2D]) -> void:
	for index in range(first, end):
		var best := INF
		for source in _sources:
			if _sources[source] != kind or source in _targets or not _visible_source(source):
				continue
			var distance := source.global_position.distance_to(origin)
			# Keep existing slots until another nearby source is meaningfully closer.
			var score := distance - (KEEP_DISTANCE if source in previous else 0.0)
			if score < best:
				best = score
				_targets[index] = source


func _visible_source(source: Node2D) -> bool:
	return source.is_visible_in_tree() and (not source is ShooterFighter or source.health > 0.0)


func _point_profile(kind: Kind) -> Vector2:
	match kind:
		Kind.PLAYER: return Vector2(140.0, 0.44)
		Kind.ELITE: return Vector2(145.0, 0.34)
		Kind.ENEMY: return Vector2(86.0, 0.22)
		_: return Vector2(32.0, 0.12)


func _draw() -> void:
	if not lighting_enabled:
		return
	for source in _sources:
		var kind := _sources[source]
		if kind == Kind.UNLIT or not _visible_source(source):
			continue
		var at := to_local(source.global_position)
		var tint := _glow_color(source)
		var alpha := 0.15
		var diameter := 76.0
		match kind:
			Kind.PLAYER:
				diameter = 88.0
				alpha = 0.17
			Kind.ELITE:
				diameter = 134.0 if source is ShooterRogueBoss else 118.0
				alpha = 0.26 if source is ShooterRogueBoss else 0.17
			Kind.ENEMY:
				diameter = 72.0
				alpha = 0.13
			Kind.PROJECTILE:
				diameter = 45.0 if source.wave else 30.0
				alpha = 0.08 if source in _targets else 0.15
			Kind.PICKUP:
				diameter = 82.0 if source is ShooterUpgradePickup or source is ShooterWeaponPickup else 57.0
				if source is ShooterPickup and source.kind == ShooterPickup.Kind.PIGMENT_BARREL:
					diameter = 72.0
				alpha = 0.15
		if source is ShooterRogueBoss and source.variant == ROOMS.Encounter.TRIANGLE:
			_draw_glow(to_local(source.to_global(Vector2(0, -21))), 88.0, _hue_color(ShooterColor.Hue.RED), alpha)
			_draw_glow(to_local(source.to_global(Vector2(0, 21))), 88.0, _hue_color(ShooterColor.Hue.BLUE), alpha)
		elif source is ShooterRogueVineBoss:
			for index in ShooterRogueVineBoss.CELLS.size():
				var hue := ShooterColor.Hue.GREEN if index % 2 == 0 else ShooterColor.Hue.RED
				var cell := to_local(source.to_global(ShooterRogueVineBoss.CELLS[index]))
				_draw_glow(cell, 72.0, _hue_color(hue), alpha * 0.72)
		elif source is ShooterRogueBoss and source.variant == ROOMS.Encounter.RING and source.phase == 1:
			_draw_glow(at, 134.0, _hue_color(ShooterColor.Hue.GREEN), alpha)
			_draw_glow(at, 72.0, _hue_color(ShooterColor.Hue.BLUE), alpha)
		elif source is ShooterProjectile and source.rainbow:
			for index in ShooterColor.PIGMENTS.size():
				var tail: Vector2 = source.global_position - source.direction * (index * 5.0)
				_draw_glow(to_local(tail), 24.0, _hue_color(ShooterColor.PIGMENTS[index]), alpha * 0.5)
		else:
			_draw_glow(at, diameter, tint, alpha)


func _draw_glow(at: Vector2, diameter: float, tint: Color, alpha: float) -> void:
	var size := Vector2.ONE * diameter
	draw_texture_rect(SOFT_LIGHT, Rect2(at - size * 0.5, size), false, Color(tint, alpha))


func _glow_color(source: Node2D) -> Color:
	if source is ShooterRogueBossBubble:
		return _hue_color(source.hue)
	if source is ShooterFighter:
		return _hue_color(source.combat_color)
	if source is ShooterProjectile:
		return WHITE_GLOW if source.rainbow else _hue_color(source.combat_color)
	if source is ShooterPickup:
		match source.kind:
			ShooterPickup.Kind.HEALTH: return ShooterPickup.HEALTH_COLOR
			ShooterPickup.Kind.COIN: return ShooterPickup.COIN_COLOR
			_: return _hue_color(source.pigment_color)
	if source is ShooterWeaponPickup:
		return GOLD_GLOW if source.lost or (source.weapon != null and source.weapon.special) else WHITE_GLOW
	if source is ShooterUpgradePickup:
		return GOLD_GLOW if source.upgrade != null and source.upgrade.rarity == ShooterUpgrade.RARE else TEAL_GLOW
	return WHITE_GLOW


func _hue_color(hue: ShooterColor.Hue) -> Color:
	match hue:
		ShooterColor.Hue.BLACK: return DARK_GLOW
		ShooterColor.Hue.WHITE: return WHITE_GLOW
		_: return ShooterColor.PALETTE[hue]
