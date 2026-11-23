class_name ShooterWeapon
extends Resource

enum Kind { KNIFE, SWORD, PISTOL, AUTOMATIC, SHOTGUN }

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
@export var knockback: float
@export_range(0.05, 1.0, 0.01) var firing_move_scale := 1.0
@export_range(0.01, 5.0, 0.01) var spread_ramp_time := 0.6
