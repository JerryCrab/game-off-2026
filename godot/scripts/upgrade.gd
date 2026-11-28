class_name ShooterUpgrade
extends Resource

const ATTACK_DAMAGE := &"attack_damage"
const ATTACK_RATE := &"attack_rate"
const MOVE_SPEED := &"move_speed"

@export var id: StringName
@export var title: String
@export_multiline var description: String
@export var icon: Texture2D
## 0 表示可继续叠加。
@export_range(0, 99) var max_stacks := 1
@export var attack_damage := 0.0
@export var attack_rate := 0.0
@export var move_speed := 0.0


func get_modifiers(stacks: int) -> Dictionary[StringName, float]:
	return {
		ATTACK_DAMAGE: attack_damage * stacks,
		ATTACK_RATE: attack_rate * stacks,
		MOVE_SPEED: move_speed * stacks,
	}
