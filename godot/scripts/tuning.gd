class_name ShooterTuning
extends RefCounted

enum SpawnMode { MIXED, MELEE_ONLY, RANGED_ONLY }

class SpawnSettings:
	var interval: float
	var limit: int
	var mode: SpawnMode

	func _init(spawn_interval: float, spawn_limit: int, spawn_mode: SpawnMode) -> void:
		interval = spawn_interval
		limit = spawn_limit
		mode = spawn_mode


var enemy_move_speed := 1.0
var enemy_attack_speed := 1.0
var enemy_health := 1.0
var enemy_damage := 1.0
var player_shot_damage := 1.0
var player_melee_damage := 1.0
var drop_chance := 50
var health_drop_share := 40
var heal_amount := 25
var coin_amount := 1


static func scaled_stat(base: int, multiplier: float) -> int:
	return maxi(1, roundi(base * multiplier))
