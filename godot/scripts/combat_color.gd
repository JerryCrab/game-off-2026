class_name ShooterColor
extends RefCounted

enum Hue { WHITE, RED, GREEN, BLUE }

const PALETTE: Array[Color] = [
	Color("#f2f5ff"),
	Color("#ff7279"),
	Color("#6de5a3"),
	Color("#70b4ff"),
]
const LABELS: Array[String] = ["白", "红", "绿", "蓝"]
const MULTIPLIERS := [
	[1.0, 1.0, 1.0, 1.0],
	[1.0, 0.5, 2.0, 0.0],
	[1.0, 0.0, 0.5, 2.0],
	[1.0, 2.0, 0.0, 0.5],
]


static func damage(base: int, attack: Hue, target: Hue) -> int:
	return roundi(base * MULTIPLIERS[attack][target])
