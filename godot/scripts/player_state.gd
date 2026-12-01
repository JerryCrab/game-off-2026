class_name ShooterPlayerState
extends ShooterFighterState

var weapon: ShooterWeapon
## 肉鸽测试的武器栏：常驻武器按获得顺序排列（1、2、3…），特殊武器单独占最后一格。
var weapons: Array[ShooterWeapon] = []
var special_weapon: ShooterWeapon
var rainbow_ammo := 0
var pigments: Array[float] = [0.0, 0.0, 0.0]
var switch_cooldown := 0.0
var weakness_left := 0.0
var stagger_left := 0.0
var splash_left := 0.0
var push_left := 0.0
## 剑旋转结束后的眩晕：不能移动、攻击、换色和换武器。
var dizzy_left := 0.0
## 流血：每 0.5 秒直接扣 bleed_damage 生命（不看颜色），持续 bleed_left 秒。
var bleed_left := 0.0
## 招架硬直（双方剑互相打中）：不能移动、攻击、换色、换武器，结束时被弹开。
var parry_left := 0.0
var bleed_damage := 0.0
var upgrades := ShooterUpgradeInventory.new()


func slots() -> Array[ShooterWeapon]:
	var result := weapons.duplicate()
	if special_weapon != null:
		result.append(special_weapon)
	return result


func owned_weapon(kind: ShooterWeapon.Kind) -> ShooterWeapon:
	for owned in weapons:
		if owned.kind == kind:
			return owned
	return null


func configured_weapon() -> ShooterWeapon:
	return experiment_settings.weapon_stats[weapon.kind] if experiment_settings != null else weapon


func movement_speed(attacking: bool) -> float:
	var speed := maxf(0.0, move_speed + upgrades.modifier(ShooterUpgrade.MOVE_SPEED))
	speed *= maxf(0.1, 1.0 + upgrades.modifier(ShooterUpgrade.MOVE_SCALE))
	return speed * configured_weapon().firing_move_scale if attacking else speed


## 一次攻击的伤害：（基础 + 固定加成）× 伤害倍率 × 虚弱，最后乘「完美主义」。
func weapon_output(attack_weapon: ShooterWeapon) -> float:
	var damage := maxf(0.0, attack_weapon.damage + upgrades.modifier(ShooterUpgrade.ATTACK_DAMAGE))
	damage *= maxf(0.0, 1.0 + upgrades.modifier(ShooterUpgrade.DAMAGE_SCALE))
	if weakness_left > 0.0:
		damage *= experiment_settings.weakness_dealt
	if perfect():
		damage *= 2.0
	return damage


## 稀有「完美主义」：满血且三色颜料全满。
func perfect() -> bool:
	if upgrades.stacks(ShooterUpgrade.RARE_PERFECT) <= 0 or experiment_settings == null or health < max_health:
		return false
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		if pigments[hue - ShooterColor.Hue.RED] < pigment_limit(hue) - 0.01:
			return false
	return true


func has_rare(id: StringName) -> bool:
	return upgrades.stacks(id) > 0


## 受到伤害的倍率（「受到伤害 −6%」每层），最低 40%。
func damage_taken_scale() -> float:
	return maxf(0.4, 1.0 + upgrades.modifier(ShooterUpgrade.DAMAGE_TAKEN))


## 每点伤害耗颜料的倍率（「颜料消耗 −8%」每层），最低 20%。
func pigment_cost_scale() -> float:
	return maxf(0.2, 1.0 + upgrades.modifier(ShooterUpgrade.PIGMENT_COST))


## 打出的击退距离倍率（「击退距离 +15%」每层）。
func knockback_dealt_scale() -> float:
	return maxf(0.0, 1.0 + upgrades.modifier(ShooterUpgrade.KNOCKBACK_SCALE))


func attack_rate_multiplier() -> float:
	return maxf(0.01, 1.0 + upgrades.modifier(ShooterUpgrade.ATTACK_RATE))


func attack_interval(attack_weapon: ShooterWeapon) -> float:
	return attack_weapon.interval / attack_rate_multiplier()


func attack_windup(attack_weapon: ShooterWeapon) -> float:
	return attack_weapon.windup / attack_rate_multiplier()


func pigment_limit(hue: ShooterColor.Hue) -> float:
	return experiment_settings.pigment_limits[hue - ShooterColor.Hue.RED]


func timed_combat_statuses() -> Dictionary[String, float]:
	return {GameText.t("破韧硬直"): stagger_left, GameText.t("虚弱"): weakness_left, GameText.t("溅色锁色"): splash_left, GameText.t("受击位移"): push_left, GameText.t("眩晕"): dizzy_left, GameText.t("流血"): bleed_left, GameText.t("招架硬直"): parry_left}
