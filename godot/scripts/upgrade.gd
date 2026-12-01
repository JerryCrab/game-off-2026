class_name ShooterUpgrade
extends Resource
## 肉鸽能力（v0.6.27 起的能力池见 dev_log v0.6.27）。
## 普通能力是数值，每层叠加：下面这些 @export 数值乘以层数后进入 ShooterUpgradeInventory 的加总。
## 稀有能力不靠数值，按 id 判断（RARE_* 常量），效果写在玩家 / 房间脚本里。

const ATTACK_DAMAGE := &"attack_damage"
const ATTACK_RATE := &"attack_rate"
const MOVE_SPEED := &"move_speed"
const DAMAGE_SCALE := &"damage_scale"
const COUNTER_BONUS := &"counter_bonus"
const MAX_HEALTH := &"max_health"
const DAMAGE_TAKEN := &"damage_taken"
const MOVE_SCALE := &"move_scale"
const PIGMENT_COST := &"pigment_cost"
const REFUND_BONUS := &"refund_bonus"
const KNOCKBACK_SCALE := &"knockback_scale"
const MAGNET_SCALE := &"magnet_scale"
const LIFESTEAL := &"lifesteal"
const PIGMENT_REGEN := &"pigment_regen"
const STATS: Array[StringName] = [ATTACK_DAMAGE, ATTACK_RATE, MOVE_SPEED, DAMAGE_SCALE, COUNTER_BONUS, MAX_HEALTH,
	DAMAGE_TAKEN, MOVE_SCALE, PIGMENT_COST, REFUND_BONUS, KNOCKBACK_SCALE, MAGNET_SCALE, LIFESTEAL, PIGMENT_REGEN]

## 稀有能力的 id。
const RARE_CLONE := &"rare_clone"
const RARE_SHOCKWAVE := &"rare_shockwave"
const RARE_CHAIN := &"rare_chain"
const RARE_BURST := &"rare_burst"
const RARE_LIFESTEAL := &"rare_lifesteal"
const RARE_PERFECT := &"rare_perfect"
const RARE_SWORD_WAVE := &"rare_sword_wave"
const RARE_ENDLESS_SPIN := &"rare_endless_spin"
const RARE_KNIFE := &"rare_knife"
const RARE_REGEN := &"rare_regen"
const RARE_REVIVE := &"rare_revive"

## 稀有度：普通能力主要是数值（普通怪掉），稀有能力是非数值效果（精英、Boss 掉，二选一）。
const COMMON := 0
const RARE := 1

@export var id: StringName
## 保存中文原文，显示时按当前语言查表。
@export var title: String
@export_multiline var description: String
@export var icon: Texture2D
@export_range(0, 1) var rarity := COMMON
## 0 表示可继续叠加。
@export_range(0, 99) var max_stacks := 1
## 每层的数值（未用到的保持 0）。
@export var attack_damage := 0.0
@export var attack_rate := 0.0
@export var move_speed := 0.0
## 伤害倍率加成（0.1 = +10%）。
@export var damage_scale := 0.0
## 克制伤害倍率加成（加在克制倍率上，0.2 = 2.0 → 2.2）。
@export var counter_bonus := 0.0
## 生命上限加成（拿到时同时回这么多血）。
@export var max_health := 0.0
## 受到伤害加成（−0.06 = 少受 6%）。
@export var damage_taken := 0.0
## 移速倍率加成（0.05 = +5%）。
@export var move_scale := 0.0
## 每点伤害耗颜料加成（−0.08 = 少耗 8%）。
@export var pigment_cost := 0.0
## 克制返还加成（百分点，10 = 75% → 85%）。
@export var refund_bonus := 0.0
## 打出的击退距离加成（0.15 = +15%）。
@export var knockback_scale := 0.0
## 掉落物吸附半径加成（0.2 = +20%）。
@export var magnet_scale := 0.0
## 吸血：造成伤害的这个比例回血（0.1 = 10%）。
@export var lifesteal := 0.0
## 三色颜料每秒自然恢复。
@export var pigment_regen := 0.0


func get_modifiers(stacks: int) -> Dictionary[StringName, float]:
	var result: Dictionary[StringName, float] = {}
	for stat in STATS:
		result[stat] = float(get(stat)) * stacks
	return result


func display_title() -> String:
	return GameText.t(title)


func display_description() -> String:
	return GameText.t(description)
