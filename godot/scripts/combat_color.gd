class_name ShooterColor
extends RefCounted

enum Hue { WHITE, RED, GREEN, BLUE, BLACK }

const PALETTE: Array[Color] = [
	Color("#f2f5ff"),
	Color("#ff7279"),
	Color("#6de5a3"),
	Color("#70b4ff"),
	Color("#101219"),
]
const LABELS: Array[String] = ["白", "红", "绿", "蓝", "黑"]
const PIGMENTS: Array[Hue] = [Hue.RED, Hue.GREEN, Hue.BLUE]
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


static func damage(base: float, attack: Hue, target: Hue) -> int:
	return roundi(base * MULTIPLIERS[attack][target])


static func pigment_damage(base: float, attack: Hue, target: Hue) -> float:
	return base * PIGMENT_MULTIPLIERS[attack][target]
