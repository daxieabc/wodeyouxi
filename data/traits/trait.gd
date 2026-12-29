class_name Trait
extends Resource

const HIGHLIGHT_COLOR_CODE := Color("fafa82")

@export var name: String
@export_enum("species", "specialty") var kind: String = "specialty"
@export var link_id: String
@export var required_ids: Array[String] = []
@export var beneficiary_ids: Array[String] = []
@export var icon: Texture
@export_multiline var description: String

@export_range(1, 5) var levels: int
@export var unit_requirements: Array[int]
@export var trait_bonuses: Array[TraitBonus]


static func get_unique_traits_for_units(units: Array) -> Array[Trait]:
	var traits: Array[Trait] = []
	
	for unit: Node in units:
		if not _eligible(unit):
			continue
		for trait_data: Trait in unit.stats.traits:
			if not traits.has(trait_data):
				traits.append(trait_data)
	
	return traits


static func get_trait_names(traits: Array[Trait]) -> PackedStringArray:
	var trait_names: PackedStringArray = []
	
	for current_trait in traits:
		trait_names.append(current_trait.name)
		
	return trait_names


func get_unique_unit_count(units: Array) -> int:
	var unique_units: Array[String] = []
	
	for unit: Node in units:
		if not _eligible(unit):
			continue
		var id: String = unit.stats.get_unit_id()
		var belongs: bool = required_ids.has(id) if not required_ids.is_empty() else unit.stats.traits.has(self)
		if belongs and not unique_units.has(id):
			unique_units.append(id)
	
	return unique_units.size()


func is_visible_for_units(units: Array) -> bool:
	if kind == "species": return true
	return units.any(func(unit): return _eligible(unit) and unit.stats.get_unit_id() in beneficiary_ids)


static func _eligible(unit: Node) -> bool:
	return is_instance_valid(unit) and not unit.is_queued_for_deletion() and unit.get("stats") != null and unit.stats.team == UnitStats.Team.PLAYER


func is_active_for_units(units: Array) -> bool:
	if kind == "species": return is_active(get_unique_unit_count(units))
	return bool(get_link_status(units).active)


func get_unlocked_beneficiary_count(units: Array) -> int:
	return int(get_link_status(units).unlocked_count)


## Preparation view of the same per-recipient contract as battle link_status.
## Battle UI should prefer the combat service's frozen opening bindings.
func get_link_status(units: Array, actor: Node = null) -> Dictionary:
	var bound := _selected_link_units(units)
	var paired := not required_ids.is_empty() and required_ids.all(func(id): return bound.has(id))
	var unlocked: bool = _eligible(actor) and actor.stats.tier >= 3 and actor.stats.get_unit_id() in beneficiary_ids
	var selected: bool = paired and _eligible(actor) and bound.get(actor.stats.get_unit_id()) == actor
	var unlocked_count := 0
	var pair_alive := paired
	if paired:
		for member: Node in bound.values():
			pair_alive = pair_alive and _link_alive(member)
			if member.stats.tier >= 3 and member.stats.get_unit_id() in beneficiary_ids: unlocked_count += 1
	var result := {"active":false,"paired":paired,"selected":selected,"unlocked":unlocked,"unlocked_count":unlocked_count,"beneficiary":selected and unlocked,"role":"unbound","status":"missing_partner","partner":null,"text":"未配对 · 缺少上阵搭档"}
	if not paired: return result
	if is_instance_valid(actor):
		for id: String in required_ids:
			if id != actor.stats.get_unit_id(): result.partner = bound.get(id)
		if not selected:
			result.merge({"status":"duplicate","text":"未绑定 · 同种最高星伙伴已占用"},true)
			return result
	else:
		unlocked = unlocked_count > 0
		result.unlocked = unlocked
	if not pair_alive:
		result.merge({"role":"beneficiary" if unlocked else "locked","status":"partner_dead","text":"失效 · 绑定搭档阵亡"},true)
	elif not unlocked:
		result.merge({"role":"locked","status":"star_locked","text":"已配对 · 自身三星解锁" if is_instance_valid(actor) else "已配对 · 三星解锁"},true)
	else:
		result.merge({"active":true,"role":"beneficiary","status":"active","text":"已激活 · 搭档连携"},true)
	return result


func _selected_link_units(units: Array) -> Dictionary:
	var bound := {}
	for unit: Node in units:
		if not _eligible(unit) or unit.get_meta("temporary_unit",false) or unit.get_meta("enemy_counter_spirit",false) or unit.get_meta("enemy_repeated_product",false): continue
		var id: String = unit.stats.get_unit_id()
		if id not in required_ids: continue
		var current: Node = bound.get(id)
		if current == null or unit.stats.tier > current.stats.tier or (unit.stats.tier == current.stats.tier and _link_stable_less(unit,current)):
			bound[id] = unit
	return bound


static func _link_alive(unit: Node) -> bool:
	return _eligible(unit) and unit.get("is_dying") != true and (not unit is BattleUnit or unit.stats.health > 0)


static func _link_stable_less(first: Node, second: Node) -> bool:
	if first is Node2D and second is Node2D:
		if not is_equal_approx(first.global_position.y,second.global_position.y): return first.global_position.y < second.global_position.y
		if not is_equal_approx(first.global_position.x,second.global_position.x): return first.global_position.x < second.global_position.x
	return first.get_instance_id() < second.get_instance_id()


func get_active_bonus(unit_count: int) -> TraitBonus:
	var reached_levels := _get_reached_levels(unit_count)
	if reached_levels.is_empty() or trait_bonuses.size() < reached_levels.size():
		return null
	
	return trait_bonuses[reached_levels.size()-1]


func get_levels_bbcode(unit_count: int) -> String:
	var code: PackedStringArray = []
	var reached_levels := _get_reached_levels(unit_count)
	
	for i: int in levels:
		if i == (reached_levels.size()-1):
			code.append("[color=#%s]%s[/color]" % [HIGHLIGHT_COLOR_CODE.to_html(false), unit_requirements[i]])
		else:
			code.append(str(unit_requirements[i]))
		
	return "/".join(code)


func is_active(unique_unit_count: int) -> bool:
	return not unit_requirements.is_empty() and unique_unit_count >= unit_requirements[0]


func get_kind_label() -> String:
	return "族群" if kind == "species" else "搭档连携"


func get_level(unit_count: int) -> int:
	return _get_reached_levels(unit_count).size()


func next_requirement(unit_count: int) -> int:
	for requirement: int in unit_requirements:
		if unit_count < requirement: return requirement
	return unit_requirements[-1] if not unit_requirements.is_empty() else 0


func _get_reached_levels(unit_count: int) -> Array[int]:
	return unit_requirements.filter(
		func(requirement: int):
			return unit_count >= requirement
	)


func _to_string() -> String:
	return "Trait: %s" % name
