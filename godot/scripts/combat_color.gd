class_name ShooterColor
extends RefCounted

enum Hue { WHITE, RED, GREEN, BLUE, BLACK }
enum Relation { NEUTRAL, ADVANTAGE, DISADVANTAGE }

const PALETTE: Array[Color] = [
	Color("#f2f5ff"),
	Color("#ff7279"),
	Color("#6de5a3"),
	Color("#70b4ff"),
	Color("#101219"),
]
static var LABELS: Array[String]:
	get: return [GameText.t("白"), GameText.t("红"), GameText.t("绿"), GameText.t("蓝"), GameText.t("黑")]
const PIGMENTS: Array[Hue] = [Hue.RED, Hue.GREEN, Hue.BLUE]


static func relation(attack: Hue, target: Hue) -> Relation:
	var source := PIGMENTS.find(attack)
	var destination := PIGMENTS.find(target)
	if source < 0 or destination < 0 or source == destination:
		return Relation.NEUTRAL
	return Relation.ADVANTAGE if (source + 1) % PIGMENTS.size() == destination else Relation.DISADVANTAGE


const MULTIPLIERS := [
	[1.0, 1.0, 1.0, 1.0],
	[1.0, 0.5, 2.0, 0.0],
	[1.0, 0.0, 0.5, 2.0],
	[1.0, 2.0, 0.0, 0.5],
]
const PIGMENT_MULTIPLIERS := [
	[0.25, 1.0, 1.0, 1.0, 0.5],
	[1.0, 0.25, 2.0, 0.5, 0.5],
	[1.0, 0.5, 0.25, 2.0, 0.5],
	[1.0, 2.0, 0.5, 0.25, 0.5],
	[1.5, 2.0, 2.0, 2.0, 1.0],
]

## 击退与停顿倍率（攻 → 防）。白色攻击推不动任何人；同色和被克制推不动；克制推得更远、停得更久；
## 彩色推白色正常、推黑色减半；黑色推彩色加强。
const KNOCKBACK_MULTIPLIERS := [
	[0.0, 0.0, 0.0, 0.0, 0.0],
	[1.0, 0.0, 1.5, 0.0, 0.5],
	[1.0, 0.0, 0.0, 1.5, 0.5],
	[1.0, 1.5, 0.0, 0.0, 0.5],
	[1.0, 1.5, 1.5, 1.5, 0.0],
]


static func damage(base: float, attack: Hue, target: Hue) -> int:
	return roundi(base * MULTIPLIERS[attack][target])


static func pigment_damage(base: float, attack: Hue, target: Hue) -> float:
	return base * PIGMENT_MULTIPLIERS[attack][target]
