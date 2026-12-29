extends SceneTree
## All three campaign pools, including secondary clocks and warning cleanup.
var art: Script
var rules_db: Script
const BOSS_CASTS := {
	"skull_boss": ["王杖重击"], "briar_matriarch": [], "goblin_king": ["通缉令"],
	"sand_priest": ["沙棺封葬", "黄沙归葬"], "dune_devourer": ["吞沙引潮"],
	"scarab_pharaoh": ["王陵裁决"], "plague_king": ["疫种播撒", "疫冕汲取"],
	"bell_abomination": ["镇魂钟鸣"], "pale_archivist": ["禁狱复写"]
}
var failures: Array[String] = []
var counter: Node
var boss: Node
var caster: Node2D
var target: Node2D
var layer: Node2D
var covered := {}
var natural := 0
var magic := 0
var reactive := 0
var checked := 0


func _initialize() -> void:
	_run.call_deferred()


func _unit(path: String, at: Vector2) -> Node2D:
	var unit := load("res://scenes/battle_unit/battle_unit.tscn").instantiate() as Node2D
	unit.stats = load(path).duplicate()
	root.add_child(unit)
	unit.stats.reset_health()
	unit.position = at
	return unit


func _run() -> void:
	# The overlay references BattleUnit, which needs the project autoloads.
	art = load("res://components/enemy_skill_marks.gd")
	layer = art.new()
	rules_db = load("res://data/enemies/enemy_counter_rules.gd")
	_check_flanks()
	var catalog := load("res://data/enemies/enemy_catalog.gd")
	caster = _unit("res://data/enemies/goblin_raider.tres", Vector2(312, 212))
	target = _unit("res://data/units/orange_cat.tres", Vector2(460, 300))
	counter = load("res://custom_nodes/enemy_counter_combat.gd").new()
	root.add_child(counter)
	counter.active = true
	counter.set_physics_process(false)
	boss = load("res://custom_nodes/enemy_boss_combat.gd").new()
	counter.add_child(boss)
	counter.boss_combat = boss
	boss.counter = counter
	boss.active = true
	counter.add_child(layer)
	layer.follow(counter)
	for chapter in 3:
		for id: String in catalog.ids_for_chapter(chapter):
			caster.stats.unit_id = id
			var rules: Dictionary = rules_db.rules_for_id(id)
			var before := natural + magic
			for action: Dictionary in rules.get("actions", []):
				_check_action(id, action.kind, action)
			for kind in ["death_burst", "summon"]:
				if rules.has(kind):
					_check_action(id, kind, rules[kind] if kind == "summon" else {})
			if rules.has("boss"):
				_check_boss(id)
			if natural + magic == before:
				_expect(rules.has("reflect") or rules.has("revive") or rules.has("reanimate"), id + " missing windup")
				reactive += 1
			checked += 1
	_expect(checked == 114 and reactive == 10, "formal campaign and trigger-only count")
	_expect(covered.size() == 29, "all distinct enemy warning names: " + str(covered.keys()))
	_check_cleanup()
	counter.queue_free()
	caster.queue_free()
	target.queue_free()
	await process_frame
	print("ENEMY WARNING COVERAGE ", JSON.stringify({"catalog": checked, "reactive_only": reactive,
		"nature": natural, "magic": magic, "kinds": covered.size(), "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _check_flanks() -> void:
	var formation: Array[Vector2] = []
	_expect(rules_db.flank_anchors(formation).is_empty(), "no target before deployment")
	formation.append(Vector2(416,352))
	_expect(rules_db.flank_anchors(formation) == formation, "both wings share a lone target")
	formation.append_array([Vector2(288,288),Vector2(32,224),Vector2(352,288)])
	_expect(rules_db.flank_anchors(formation) == [Vector2(352,288),Vector2(416,352)], "two backmost cells")
	formation.append_array([Vector2(32,352),Vector2(224,352)])
	_expect(rules_db.flank_anchors(formation) == [Vector2(32,352),Vector2(416,352)], "outside of back row")
	formation.reverse()
	_expect(rules_db.flank_anchors(formation) == [Vector2(32,352),Vector2(416,352)], "independent of deployment order")


func _check_action(id: String, kind: String, rules: Dictionary) -> void:
	var duration := float(rules.get("warning", 1.))
	if kind == "blink": duration = counter.TELEGRAPH_BLINK
	if kind == "seal": duration = counter.TELEGRAPH_SEAL
	var row := {"kind":kind, "actor":weakref(caster), "target":weakref(target), "time":duration * .5,
		"rules":rules, "position":target.get_battle_center(), "direction":Vector2.RIGHT}
	counter.pending.append(row)
	_check_warning(kind, id == "fungal_zombie")
	counter.pending.clear()


func _check_boss(id: String) -> void:
	_expect(BOSS_CASTS.has(id), "unknown boss " + id)
	var p: Dictionary = rules_db.boss_params(id)
	var state := {"id":id, "p":p, "actor":weakref(caster), "infections":[], "products":[],
		"phase":"idle", "imbalance":0.0}
	boss.states.append(state)
	for kind: String in BOSS_CASTS.get(id, []):
		var row := {"kind":kind, "state":state, "actor":weakref(caster), "target":weakref(target),
			"warning_duration":2.0, "time":1., "direction":Vector2.RIGHT, "sun":true,
			"position":target.get_battle_center(), "corpses":[{"stats":target.stats, "position":target.position}]}
		boss.pending.append(row)
		_check_warning(kind)
		if kind == "王陵裁决":
			row.sun = false
			_check_warning(kind)
			_expect(not layer.marks.is_empty() and layer.marks[0].angle == 1., "moon phase")
		boss.pending.clear()
	match id:
		"briar_matriarch":
			state.products.append({"kind":"bud", "actor":weakref(target), "time":p.mature * .5})
			_check_warning("孢子盛放")
			state.products[0].time = p.mature * .1
			_expect(is_equal_approx(art.collect(counter)[0].progress, .9), "bud maturation")
		"plague_king":
			state.infections.append({"actor":weakref(target), "spread_done":false, "spread":p.spread_delay * .5, "initial":true})
			_check_warning("疫种播撒")
			state.infections[0].initial = false
			_check_warning("疫种蔓延")
			state.infections[0].spread_done = true
			_expect(art.collect(counter).is_empty(), "spent spread zone disappears")
		"bell_abomination":
			state.phase = "echoes"
			for n in [2, 1]:
				state.echoes = n
				state.echo_timer = (p.echo_interval + (p.silence if n == 2 else 0.)) * .5
				_check_warning("余音回荡")
	boss.states.clear()


func _check_warning(kind: String, fungal := false) -> void:
	layer._process(0.0)
	if layer.marks.is_empty():
		_expect(false, "no local warning " + kind)
		return
	for mark in layer.marks:
		_expect(mark.a.is_finite() and mark.b.is_finite() and mark.radius >= 0.0
			and mark.progress >= 0.0 and mark.progress <= 1.0, "warning geometry " + kind)
	var row: Dictionary = layer.marks[0]
	_expect(row.kind == kind and is_equal_approx(row.progress, .5), "cast clock " + kind)
	_expect(row.get("fungal", false) == fungal, "mushroom seal is caster specific")
	var style: Script = art.painter_for(kind, row.shape, fungal)
	_expect(style != null, "missing painter for " + kind)
	if style == art.NATURE: natural += 1
	elif style == art.MAGIC: magic += 1
	if kind == "seal":
		_expect(style == (art.NATURE if fungal else art.MAGIC), "seal style")
	covered[kind] = true


func _check_cleanup() -> void:
	caster.stats.unit_id = "fungal_zombie"
	var seal := {"actor":weakref(caster),"target":weakref(target),"kind":"seal","time":.05}
	counter.pending.append(seal)
	_expect(counter.try_interrupt(caster), "interrupt accepted")
	layer._process(0.0)
	_expect(layer.marks.is_empty() and layer.tails.is_empty(), "interrupted cast has no release")
	counter._finish_action_warning(seal)
	layer._process(0.0)
	_expect(layer.marks.is_empty() and layer.tails.size() == 1 and layer.tails[0].fungal
		and layer.tails[0].progress == 1.0 and layer.tails[0].release_age == 0., "resolved casts only leave particles")
	counter.stop()
	layer._process(0.0)
	_expect(counter.skill_fx_tails().is_empty() and layer.marks.is_empty() and layer.tails.is_empty(), "no visuals after stop")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)
