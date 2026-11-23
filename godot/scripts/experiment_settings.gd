class_name ShooterExperimentSettings
extends RefCounted

enum SpawnStrategy { RANDOM, FIXED }
enum Profile { COLOR_MELEE, COLOR_RANGED, WHITE_MELEE, BLACK_MELEE }

class EnemyStats:
	var speed: float
	var health: int
	var damage: int
	var interval: float

	func _init(move_speed: float, max_health: int, attack_damage: int, attack_interval: float) -> void:
		speed = move_speed
		health = max_health
		damage = attack_damage
		interval = attack_interval


const WEAPONS: Array[ShooterWeapon] = [
	preload("res://resources/weapons/knife.tres"),
	preload("res://resources/weapons/sword.tres"),
	preload("res://resources/weapons/pistol.tres"),
	preload("res://resources/weapons/automatic.tres"),
	preload("res://resources/weapons/shotgun.tres"),
]
const BATCH_HUES: Array[ShooterColor.Hue] = [
	ShooterColor.Hue.RED, ShooterColor.Hue.GREEN, ShooterColor.Hue.BLUE,
	ShooterColor.Hue.WHITE, ShooterColor.Hue.BLACK,
]

var strategy := SpawnStrategy.RANDOM
var spawn_interval := 2.0
var max_enemies := 8
var spawn_mode := ShooterTuning.SpawnMode.MIXED
var count_by_hue: Array[int] = [0, 2, 1, 1, 0]
var player_speed := 260.0
var heal_amount := 25
var enemy_stats: Dictionary[Profile, EnemyStats] = {
	Profile.COLOR_MELEE: EnemyStats.new(158.0, 40, 10, 1.2),
	Profile.COLOR_RANGED: EnemyStats.new(122.0, 30, 8, 1.5),
	Profile.WHITE_MELEE: EnemyStats.new(158.0, 40, 8, 1.2),
	Profile.BLACK_MELEE: EnemyStats.new(158.0, 60, 12, 1.2),
}
var weapon_damage: Dictionary[ShooterWeapon.Kind, int]


func _init() -> void:
	for weapon in WEAPONS:
		weapon_damage[weapon.kind] = weapon.damage


func batch_size() -> int:
	var total := 0
	for count in count_by_hue:
		total += count
	return total


static func enemy_profile(ranged: bool, hue: ShooterColor.Hue) -> Profile:
	if ranged:
		return Profile.COLOR_RANGED
	match hue:
		ShooterColor.Hue.WHITE:
			return Profile.WHITE_MELEE
		ShooterColor.Hue.BLACK:
			return Profile.BLACK_MELEE
	return Profile.COLOR_MELEE
