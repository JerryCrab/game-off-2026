class_name ShooterExperimentSettings
extends RefCounted

enum SpawnStrategy { RANDOM, FIXED }
enum Profile { COLOR_MELEE, COLOR_RANGED, WHITE, BLACK }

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
	preload("res://resources/weapons/rainbow.tres"),
]
const BATCH_HUES: Array[ShooterColor.Hue] = [
	ShooterColor.Hue.RED, ShooterColor.Hue.GREEN, ShooterColor.Hue.BLUE,
	ShooterColor.Hue.WHITE, ShooterColor.Hue.BLACK,
]

var strategy := SpawnStrategy.RANDOM
var spawn_interval := 2.0
var max_enemies := 8
var spawn_mode := ShooterTuning.SpawnMode.MIXED
var melee_count_by_hue: Array[int] = [0, 1, 1, 0, 0]
var ranged_count_by_hue: Array[int] = [0, 1, 0, 1, 0]
var player_speed := 260.0
var player_health := 100
## 移动惯性：起步时每秒加速多少 px/s，松开方向键后每秒减速多少 px/s。0 为立即到速 / 立即停下。
var player_acceleration := 2000.0
var player_deceleration := 1600.0
## 移动拖尾留存秒数，0 为关闭。
var player_trail_time := 0.2
var pigment_limits: Array[float] = [100.0, 100.0, 100.0]
var initial_pigments: Array[float] = [100.0, 100.0, 100.0]
var switch_interval := 0.5
## Shift：按住超过 shift_hold_time 秒呼出轮盘；两次单击间隔不超过 shift_double_time 秒算双击（切白色）。
var shift_hold_time := 0.22
var shift_double_time := 0.3
## 轮盘呼出期间的子弹时间倍率。
var wheel_time_scale := 0.2
## 颜料按造成的伤害扣：每点实际伤害消耗多少颜料，打空不扣。0 为按发射扣（用武器的每次消耗）。
var pigment_per_damage := 0.25
var stagger_duration := 0.5
var guard_break_distance := 96.0
## 击退位移用多少秒走完（敌我共用）；玩家被击退期间不能操作。
var knockback_time := 0.12
var weakness_duration := 3.0
var weakness_taken := 1.5
var weakness_dealt := 0.75
var enemy_windups: Array[float] = [0.30, 0.42]
var enemy_ranges: Array[float] = [48.0, 415.0]
var enemy_projectile_speed := 340.0
var projectile_lifetime := 2.5
var damage_multipliers: Array = ShooterColor.PIGMENT_MULTIPLIERS.duplicate(true)
## 击退倍率（攻 → 防），同时乘在击退距离和停顿时间上，敌我通用。
var knockback_multipliers: Array = ShooterColor.KNOCKBACK_MULTIPLIERS.duplicate(true)
var pigment_drop_chance := 100
var pigment_drop_amount := 8
var heal_amount := 25
var barrel_amount := 40
var obstacles_enabled := true
var first_spawn_delay := 1.2
var spawn_safe_distance := 240.0
var enemy_stats: Dictionary[Profile, EnemyStats] = {
	Profile.COLOR_MELEE: EnemyStats.new(160.0, 40, 10, 1.2),
	Profile.COLOR_RANGED: EnemyStats.new(80.0, 30, 8, 1.5),
	Profile.WHITE: EnemyStats.new(80.0, 40, 8, 1.2),
	Profile.BLACK: EnemyStats.new(80.0, 60, 12, 1.2),
}
var weapon_stats: Dictionary[ShooterWeapon.Kind, ShooterWeapon]
var melee_presets: Array[ShooterEnemyBehavior.Preset]
var ranged_presets: Array[ShooterEnemyBehavior.Preset]
var behavior_parameters := ShooterEnemyBehavior.Parameters.new()


func _init() -> void:
	for weapon in WEAPONS:
		weapon_stats[weapon.kind] = weapon.duplicate() as ShooterWeapon
	for hue in ShooterColor.LABELS:
		melee_presets.append(ShooterEnemyBehavior.Preset.MELEE_CHASE)
		ranged_presets.append(ShooterEnemyBehavior.Preset.RANGED_STATIONARY)


func behavior_preset(ranged: bool, birth_hue: ShooterColor.Hue) -> ShooterEnemyBehavior.Preset:
	return ranged_presets[birth_hue] if ranged else melee_presets[birth_hue]


func batch_size() -> int:
	var total := 0
	for hue in BATCH_HUES:
		total += melee_count_by_hue[hue] + ranged_count_by_hue[hue]
	return total


static func last_random_hue(ranged: bool) -> ShooterColor.Hue:
	return ShooterColor.Hue.BLUE if ranged else ShooterColor.Hue.BLACK


static func enemy_profile(ranged: bool, hue: ShooterColor.Hue) -> Profile:
	match hue:
		ShooterColor.Hue.WHITE:
			return Profile.WHITE
		ShooterColor.Hue.BLACK:
			return Profile.BLACK
	return Profile.COLOR_RANGED if ranged else Profile.COLOR_MELEE
