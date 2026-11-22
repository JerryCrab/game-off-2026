class_name ShooterTuning
extends RefCounted

var enemy_move_speed := 1.0
var enemy_attack_speed := 1.0
var enemy_health := 1.0
var enemy_damage := 1.0
var player_shot_damage := 1.0
var player_melee_damage := 1.0


static func scaled_stat(base: int, multiplier: float) -> int:
	return maxi(1, roundi(base * multiplier))
