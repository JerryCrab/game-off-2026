extends RefCounted
## 肉鸽测试的可调参数：敌人类型数值、每个房间的规则（含是否存档点）和几项全局设置。
## 存在静态变量里，换房间、重开房间时保留；Esc 设置菜单读写它，并随配置文件导出。

const RogueRooms := preload("res://scripts/rogue_rooms.gd")
const TYPE_FIELDS := ["hp", "speed", "damage", "interval", "windup", "range", "shots", "spread", "splash", "push", "kb"]
const ROOM_FIELDS := ["next_wave", "drop", "pigment_r", "pigment_g", "pigment_b", "checkpoint"]
const GLOBAL_DEFAULTS := {"spawn_warning": 0.9, "shift_hint_delay": 3.0, "patrol_detect": 234.0}

static var state: Dictionary = {}


static func defaults() -> Dictionary:
	var types := {}
	for id: String in RogueRooms.TYPES:
		var source: Dictionary = RogueRooms.TYPES[id]
		types[id] = {
			"hp": float(source["hp"]), "speed": float(source["speed"]), "damage": float(source["damage"]),
			"interval": float(source["interval"]), "windup": float(source["windup"]),
			"range": float(source["range"]), "shots": float(source.get("shots", 1)),
			"spread": float(source.get("spread", 0.0)), "splash": float(source.get("splash", 0.0)),
			"push": float(source.get("push", 0.0)), "kb": float(source.get("kb", 1.0)),
		}
	var rooms := {}
	for room: Dictionary in RogueRooms.ROOMS:
		var pigments: Array = room["pigments"]
		rooms[room["id"]] = {
			"next_wave": float(room["next_wave"]), "drop": float(room["drop"]),
			"pigment_r": float(pigments[0]), "pigment_g": float(pigments[1]), "pigment_b": float(pigments[2]),
			"checkpoint": bool(room.get("checkpoint", false)),
		}
	return {"types": types, "rooms": rooms, "globals": GLOBAL_DEFAULTS.duplicate(),
		"bosses": ShooterRogueBossTuning.defaults()}


static func current() -> Dictionary:
	if state.is_empty():
		state = defaults()
	return state


static func type_stats(id: String) -> Dictionary:
	return current()["types"][id]


static func room_rules(id: String) -> Dictionary:
	return current()["rooms"][id]


static func value(key: String) -> float:
	return float(current()["globals"][key])


static func boss_stats(id: String) -> Dictionary:
	return current()["bosses"][id]
