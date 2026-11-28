class_name ShooterWeapon
extends Resource

## RAINBOW 彩虹枪：子弹命中时自动变成克制目标的颜色（扣那种颜料），目标是白色、黑色或没有那种颜料时按白色算。
enum Kind { KNIFE, SWORD, PISTOL, AUTOMATIC, SHOTGUN, RAINBOW }

@export var title: String
@export var kind: Kind
@export var damage: int
@export var interval: float
@export var pigment_cost: int
@export var reach: float
@export var projectile_count: int
@export var projectile_speed: float
@export var spread_degrees: float
@export var sweep_degrees: float
@export var windup: float
@export var player_displacement: float
## 命中时把敌人推开的距离（px）。knockback_stack 大于 1 时，这是一次射击里
## knockback_stack 颗都打中同一个敌人的总击退，每颗贡献 knockback / knockback_stack，按命中颗数叠加。
@export var knockback: float
## 击退按命中弹数叠加的满额颗数。1 为不叠加：同一时刻多次命中只取最大的一次。
@export var knockback_stack := 1
## 命中后敌人停顿的秒数，停顿期间不移动、不推进攻击和技能。
@export var hit_stun: float
## 命中后敌人减速：移速降低的比例（0.5 为减半）和持续秒数，和颜色无关。0 为不减速。
@export_range(0.0, 0.9, 0.05) var hit_slow := 0.0
@export var slow_time := 0.0
@export_range(0.05, 1.0, 0.01) var firing_move_scale := 1.0
@export_range(0.01, 5.0, 0.01) var spread_ramp_time := 0.6
