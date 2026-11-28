class_name ShooterPlayerState
extends ShooterFighterState

var weapon: ShooterWeapon
var pigments: Array[float] = [0.0, 0.0, 0.0]
var switch_cooldown := 0.0
var weakness_left := 0.0
var stagger_left := 0.0
var splash_left := 0.0
var push_left := 0.0
var upgrades := ShooterUpgradeInventory.new()


func configured_weapon() -> ShooterWeapon:
	return experiment_settings.weapon_stats[weapon.kind] if experiment_settings != null else weapon


func movement_speed(attacking: bool) -> float:
	var speed := maxf(0.0, move_speed + upgrades.modifier(ShooterUpgrade.MOVE_SPEED))
	return speed * configured_weapon().firing_move_scale if attacking else speed


func weapon_output(attack_weapon: ShooterWeapon) -> float:
	var damage := maxf(0.0, attack_weapon.damage + upgrades.modifier(ShooterUpgrade.ATTACK_DAMAGE))
	return damage * experiment_settings.weakness_dealt if weakness_left > 0.0 else damage


func attack_rate_multiplier() -> float:
	return maxf(0.01, 1.0 + upgrades.modifier(ShooterUpgrade.ATTACK_RATE))


func attack_interval(attack_weapon: ShooterWeapon) -> float:
	return attack_weapon.interval / attack_rate_multiplier()


func attack_windup(attack_weapon: ShooterWeapon) -> float:
	return attack_weapon.windup / attack_rate_multiplier()


func pigment_limit(hue: ShooterColor.Hue) -> float:
	return experiment_settings.pigment_limits[hue - ShooterColor.Hue.RED]


func timed_combat_statuses() -> Dictionary[String, float]:
	return {"破韧硬直": stagger_left, "虚弱": weakness_left, "溅色锁色": splash_left, "受击位移": push_left}
