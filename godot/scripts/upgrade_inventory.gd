class_name ShooterUpgradeInventory
extends RefCounted

signal changed

var _definitions: Dictionary[StringName, ShooterUpgrade]
var _stacks: Dictionary[StringName, int]
var _modifiers: Dictionary[StringName, float]


func stacks(id: StringName) -> int:
	return _stacks.get(id, 0)


func definition(id: StringName) -> ShooterUpgrade:
	return _definitions.get(id)


func modifier(stat: StringName) -> float:
	return _modifiers.get(stat, 0.0)


func can_grant(upgrade: ShooterUpgrade) -> bool:
	return upgrade != null and not upgrade.id.is_empty() and (
		upgrade.max_stacks == 0 or stacks(upgrade.id) < upgrade.max_stacks)


func grant(upgrade: ShooterUpgrade) -> bool:
	if not can_grant(upgrade):
		return false
	_definitions[upgrade.id] = upgrade
	_stacks[upgrade.id] = stacks(upgrade.id) + 1
	_recalculate()
	return true


func remove(id: StringName) -> bool:
	if not _stacks.has(id):
		return false
	_stacks[id] -= 1
	if _stacks[id] == 0:
		_stacks.erase(id)
		_definitions.erase(id)
	_recalculate()
	return true


func clear() -> void:
	_stacks.clear()
	_definitions.clear()
	_recalculate()


func snapshot() -> Dictionary[StringName, int]:
	return _stacks.duplicate()


func restore(saved: Dictionary, catalog: Array[ShooterUpgrade]) -> void:
	_definitions.clear()
	_stacks.clear()
	for upgrade in catalog:
		if upgrade != null and not upgrade.id.is_empty() and saved.has(upgrade.id):
			_definitions[upgrade.id] = upgrade
	for id in saved:
		if not _definitions.has(id):
			continue
		var count := int(saved[id])
		var limit := definition(id).max_stacks
		if limit > 0:
			count = mini(count, limit)
		if count > 0:
			_stacks[id] = count
		else:
			_definitions.erase(id)
	_recalculate()


func draw_pair(pool: Array[ShooterUpgrade]) -> Array[ShooterUpgrade]:
	var candidates: Array[ShooterUpgrade] = []
	var seen: Dictionary[StringName, bool]
	for upgrade in pool:
		if can_grant(upgrade) and not seen.has(upgrade.id):
			seen[upgrade.id] = true
			candidates.append(upgrade)
	if candidates.size() < 2:
		return []
	candidates.shuffle()
	return candidates.slice(0, 2)


func _recalculate() -> void:
	_modifiers.clear()
	for id in _stacks:
		var modifiers := definition(id).get_modifiers(_stacks[id])
		for stat in modifiers:
			_modifiers[stat] = modifier(stat) + modifiers[stat]
	changed.emit()
