extends RefCounted

const Rooms := preload("res://scripts/rogue_rooms.gd")

const SIZE := 5
const WAVES := 3
const MAX_CLUSTERS := 6
const MAX_COMMON_PER_CLUSTER := 8
const MAX_ELITES_PER_CLUSTER := 2
const MAX_ELITES_PER_WAVE := 4
const MAX_ENEMIES_PER_WAVE := 28
const CLUSTER_SEPARATION := 4.0 * RogueArena.TILE
const PLAYER_CLEARANCE := 5.0 * RogueArena.TILE
const MEMBER_RADIUS := 1.5 * RogueArena.TILE
const MEMBER_SPACING := 32.0
const ENTRY := RogueArena.ORIGIN + Vector2(2.0, 8.0) * RogueArena.TILE

const ROOM_ORDER := ["2", Rooms.MID_BOSS_ROOM, "2", Rooms.MID_BOSS_ROOM, Rooms.FINAL_BOSS_ROOM]
static var ROOM_DESCRIPTIONS := {
	Rooms.Encounter.NORMAL: [
		GameText.t("【占位】小怪关说明 1"),
		GameText.t("【占位】小怪关说明 2"),
		GameText.t("【占位】小怪关说明 3"),
	],
	Rooms.Encounter.TRIANGLE: [
		GameText.t("【占位】赤焰三角说明 1"),
		GameText.t("【占位】赤焰三角说明 2"),
		GameText.t("【占位】赤焰三角说明 3"),
	],
	Rooms.Encounter.RING: [
		GameText.t("【占位】潮汐圆环说明 1"),
		GameText.t("【占位】潮汐圆环说明 2"),
		GameText.t("【占位】潮汐圆环说明 3"),
	],
	Rooms.Encounter.VINE: [
		GameText.t("【占位】藤蔓方阵说明 1"),
		GameText.t("【占位】藤蔓方阵说明 2"),
		GameText.t("【占位】藤蔓方阵说明 3"),
	],
	Rooms.Encounter.CORE: [
		GameText.t("【占位】虚色之核说明 1"),
		GameText.t("【占位】虚色之核说明 2"),
		GameText.t("【占位】虚色之核说明 3"),
	],
}
const LAYOUTS := [
	Rooms.LAYOUT_A, Rooms.LAYOUT_B, Rooms.LAYOUT_C,
	[[7, 3, 2, 4], [7, 10, 2, 3], [15, 3, 2, 4], [15, 10, 2, 3]],
	[[5, 4, 3, 2], [9, 10, 2, 2], [13, 6, 2, 3], [18, 3, 2, 2], [17, 11, 3, 2]],
]
const MELEE := ["M01", "M02", "M04", "M07", "M08"]
const RANGED := ["M03", "M05", "M06"]
const PRESETS := [
	{"key": "melee", "weight": 35, "count": Vector2i(3, 5), "ranged": Vector2i.ZERO},
	{"key": "mixed", "weight": 35, "count": Vector2i(3, 5), "ranged": Vector2i(1, 2)},
	{"key": "ranged", "weight": 15, "count": Vector2i(3, 4), "ranged": Vector2i(2, 3)},
	{"key": "elite", "weight": 15, "count": Vector2i(2, 3), "ranged": Vector2i(0, 1)},
]


static func pick_description(encounter: Rooms.Encounter) -> String:
	return ROOM_DESCRIPTIONS[encounter].pick_random()


static func build_stage(seed: int, stage: int) -> Array[Dictionary]:
	var layout_rng := _rng(seed, "layout:%d" % stage)
	var first_layout := layout_rng.randi_range(0, LAYOUTS.size() - 1)
	var second_layout := (first_layout + layout_rng.randi_range(1, LAYOUTS.size() - 1)) % LAYOUTS.size()
	var result: Array[Dictionary] = []
	for step in SIZE:
		var base_id: String = ROOM_ORDER[step]
		var room: Dictionary = Rooms.ROOMS[Rooms.index_of(base_id)].duplicate(true)
		room["id"] = "endless:%d:%d" % [stage, step + 1]
		room["label"] = str(step + 1)
		room["stage"] = stage
		room["route_step"] = step
		room["seed"] = seed
		room["base_room_id"] = base_id
		room["group"] = GameText.f("无尽第 %d 大关", stage)
		room["checkpoint"] = false
		room["next_wave"] = 0
		room["encounter"] = Rooms.Encounter.NORMAL
		if base_id == "2":
			_configure_combat(room, first_layout if step == 0 else second_layout)
		elif base_id == Rooms.MID_BOSS_ROOM:
			var boss_rng := _rng(seed, "boss:%d:%d" % [stage, step])
			room["encounter"] = Rooms.MID_BOSS_CHOICES[boss_rng.randi_range(0, Rooms.MID_BOSS_CHOICES.size() - 1)]
		else:
			room["encounter"] = Rooms.Encounter.CORE
		result.append(room)
	return result


static func _configure_combat(room: Dictionary, layout: int) -> void:
	room["type"] = "combat"
	room["name"] = GameText.t("怪群遭遇")
	room["layout"] = layout
	room["cover"] = LAYOUTS[layout].duplicate(true)
	room["groups"] = []
	room["wave_weapons"] = {}
	room["hints"] = {}
	room["buckets"] = [[2, 4, "B", 40, 0], [2, 7, "R", 40, 1], [2, 11, "G", 40, 2]]


## Entries have world-space pos / cluster_center, a zero-based cluster_id and standard enemy spawn fields.
static func plan_wave(room: Dictionary, wave: int, arena: RogueArena, player_position: Vector2) -> Array[Dictionary]:
	if wave < 1 or wave > WAVES or room["encounter"] != Rooms.Encounter.NORMAL:
		return []
	var stage: int = room["stage"]
	var wave_key := "%s:%d" % [room["id"], wave]
	var composition_rng := _rng(room["seed"], "compose:" + wave_key)
	var placement_rng := _rng(room["seed"], "position:" + wave_key)
	var candidates := _candidate_centers(arena, player_position)
	_shuffle(candidates, placement_rng)
	var cluster_amount := mini(MAX_CLUSTERS, [2, 2, 3][wave - 1] + int((stage - 1) / 2.0))
	var centers: Array[Vector2] = []
	var specs: Array[Dictionary] = []
	var elite_total := 0
	for cluster_index in cluster_amount:
		var budget := MAX_ENEMIES_PER_WAVE - specs.size()
		if budget == 0:
			break
		# Reserve budget for later clusters before expanding the current pack.
		var members := _roll_members(stage, ceili(float(budget) / (cluster_amount - cluster_index)),
			MAX_ELITES_PER_WAVE - elite_total, composition_rng)
		var pack := _find_pack(candidates, centers, members.size(), arena, player_position, placement_rng)
		if pack.is_empty():
			break
		var center: Vector2 = pack["center"]
		var positions: Array = pack["positions"]
		centers.append(center)
		var hue := ShooterColor.PIGMENTS[composition_rng.randi_range(0, ShooterColor.PIGMENTS.size() - 1)]
		for member in positions.size():
			var type: String = members[member]
			var spec := _enemy_spec(type, hue, positions[member], center, cluster_index, composition_rng)
			specs.append(spec)
			if type == "E01":
				elite_total += 1
	return specs


static func spawn_is_clear(arena: RogueArena, pending: Array, player_position: Vector2) -> bool:
	if pending.is_empty():
		return false
	for spec: Dictionary in pending:
		var at: Vector2 = spec["pos"]
		var enemy_scale := float(Rooms.TYPES[spec["type"]].get("size", 1.0))
		var collision_distance := ShooterArena.BODY_RADIUS * (1.0 + enemy_scale)
		if at.distance_squared_to(player_position) < collision_distance * collision_distance \
				or not _body_is_clear(arena, at):
			return false
	return true


static func _candidate_centers(arena: RogueArena, player_position: Vector2) -> Array[Vector2]:
	var candidates: Array[Vector2] = []
	for row in range(2, RogueArena.ROWS - 1):
		for column in range(3, RogueArena.COLUMNS - 2):
			var point := RogueArena.tile_to_px(column, row)
			if point.distance_to(ENTRY) >= PLAYER_CLEARANCE and point.distance_to(player_position) >= PLAYER_CLEARANCE \
					and _body_is_clear(arena, point):
				candidates.append(point)
	return candidates


static func _find_pack(candidates: Array[Vector2], centers: Array[Vector2], amount: int, arena: RogueArena,
		player_position: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var fallback := {}
	var rotation := rng.randf_range(0.0, TAU)
	for center in candidates:
		if centers.any(func(other: Vector2) -> bool: return other.distance_to(center) < CLUSTER_SEPARATION):
			continue
		if arena.route_to(player_position, center).is_empty():
			continue
		var positions: Array[Vector2] = [center]
		for shell in 9:
			if positions.size() >= amount:
				break
			var point := center + Vector2.from_angle(rotation + TAU * shell / 9.0) * (MEMBER_RADIUS - 6.0)
			if _body_is_clear(arena, point) and not arena.route_to(player_position, point).is_empty() \
					and centers.all(func(other: Vector2) -> bool: return other.distance_to(point) >= MEMBER_RADIUS + MEMBER_SPACING):
				positions.append(point)
		if positions.size() == amount:
			return {"center": center, "positions": positions}
		if fallback.is_empty() or positions.size() > (fallback["positions"] as Array).size():
			fallback = {"center": center, "positions": positions}
	return fallback


static func _body_is_clear(arena: RogueArena, point: Vector2) -> bool:
	if not RogueArena.ROOM.grow(-ShooterArena.CLEARANCE).has_point(point) \
			or RogueArena.EXIT_DOOR.grow(1.75 * RogueArena.TILE).has_point(point):
		return false
	return arena.cover_boxes().all(func(box: Rect2) -> bool:
		return not box.grow(ShooterArena.CLEARANCE).has_point(point))


static func _roll_members(stage: int, budget: int, elite_budget: int, rng: RandomNumberGenerator) -> Array[String]:
	var roll := rng.randi_range(1, 100)
	var choice: Dictionary = PRESETS[0]
	for preset: Dictionary in PRESETS:
		roll -= int(preset["weight"])
		if roll <= 0:
			choice = preset
			break
	var elite_count := 0
	if choice["key"] == "elite" and elite_budget > 0:
		elite_count = mini(mini(MAX_ELITES_PER_CLUSTER, elite_budget), 1 + int((stage - 1) / 4.0))
		elite_count = mini(elite_count, budget)
	var base: Vector2i = choice["count"]
	var count := mini(mini(MAX_COMMON_PER_CLUSTER, budget - elite_count),
		rng.randi_range(base.x, base.y) + int((stage - 1) / 2.0))
	var ranged: Vector2i = choice["ranged"]
	var ranged_count := mini(maxi(0, count - 1), rng.randi_range(ranged.x, ranged.y))
	var members: Array[String] = []
	for index in elite_count:
		members.append("E01")
	for index in count:
		var pool := RANGED if index < ranged_count else MELEE
		members.append(pool[rng.randi_range(0, pool.size() - 1)])
	return members


static func _enemy_spec(type: String, hue: ShooterColor.Hue, at: Vector2, center: Vector2,
		cluster_index: int, rng: RandomNumberGenerator) -> Dictionary:
	var ranged: bool = Rooms.TYPES[type]["ranged"]
	var spec := {"type": type, "pos": at, "hue": hue,
		"beh": "据守" if ranged else "追击", "cluster_center": center, "cluster_id": cluster_index}
	if type == "M07":
		spec["hue"] = ShooterColor.Hue.BLACK
	elif type == "M01":
		spec["hue"] = ShooterColor.Hue.WHITE
	elif type != "M08" and rng.randi_range(0, 3) == 0:
		spec["skill"] = "recolor" if ranged else "dash"
	return spec


static func _rng(seed: int, channel: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%s" % [seed, channel]).hash()
	return rng


static func _shuffle(items: Array[Vector2], rng: RandomNumberGenerator) -> void:
	for index in range(items.size() - 1, 0, -1):
		var chosen := rng.randi_range(0, index)
		var entry := items[index]
		items[index] = items[chosen]
		items[chosen] = entry
