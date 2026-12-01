extends RefCounted

const Rooms := preload("res://scripts/rogue_rooms.gd")
const BOSS_QUANTITY_STAGES := 3


static func damage_multiplier(stage: int) -> float:
	return 1.0 + 0.12 * maxi(stage, 0)


static func health_multiplier(stage: int) -> float:
	return 1.0 + 0.18 * maxi(stage, 0)


static func cooldown_multiplier(stage: int) -> float:
	return 0.45 + 0.55 / (1.0 + 0.16 * maxi(stage, 0))


static func enemy_stats(base: Dictionary, stage: int) -> Dictionary:
	var stats := base.duplicate(true)
	if stage > 0:
		stats["hp"] = ceili(float(stats["hp"]) * health_multiplier(stage))
		stats["damage"] = ceili(float(stats["damage"]) * damage_multiplier(stage))
	return stats


static func boss_settings(base: Dictionary, stage: int, encounter: int) -> Dictionary:
	var settings := base.duplicate(true)
	if stage <= 0:
		return settings
	settings["health"] = ceili(float(settings["health"]) * health_multiplier(stage))
	for key: String in settings:
		if key.ends_with("_damage"):
			settings[key] = float(settings[key]) * damage_multiplier(stage)
		elif key.ends_with("_cooldown") or key in ["cooldown", "summon_interval", "fire_cycle"]:
			settings[key] = float(settings[key]) * cooldown_multiplier(stage)
	var tier := (stage - 1) / BOSS_QUANTITY_STAGES
	match encounter:
		Rooms.Encounter.TRIANGLE:
			settings["fireball_count"] = mini(5 + tier, 7)
			settings["ring_count"] = mini(int(settings["ring_count"]) + 2 * tier, 36)
		Rooms.Encounter.RING:
			settings["bubble_count"] = mini(int(settings["bubble_count"]) + tier, 7)
		Rooms.Encounter.VINE:
			settings["seed_count"] = mini(int(settings["seed_count"]) + tier, 8)
			settings["endless_laser_bonus"] = mini(tier, 2)
		Rooms.Encounter.CORE:
			settings["fan_count"] = mini(int(settings["fan_count"]) + tier, 9)
			settings["ring_count"] = mini(int(settings["ring_count"]) + 2 * tier, 32)
			settings["bubble_count"] = mini(int(settings["bubble_count"]) + tier, 6)
			settings["endless_laser_bonus"] = mini(tier, 1)
	return settings
