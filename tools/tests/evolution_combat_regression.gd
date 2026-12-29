extends "res://tools/tests/test_animal_combat_fx_runtime.gd"
## Formal BattleUnit, CombatEffects and SynergyCombat. Run with an isolated
## APPDATA and LOCALAPPDATA containing "combat_qa" and --audio-driver Dummy.
var catalog
var combat: Node
var ledger: Node
var units: Array[Node] = []
var checked := 0
var routes := 0


func check(ok: bool, message: String) -> void:
	checked += 1
	super.check(ok, message)


func _run() -> void:
	check(OS.get_user_data_dir().contains("combat_qa"), "isolated combat QA user data")
	if not failures.is_empty():
		finish()
		return
	UNIT = load("res://scenes/battle_unit/battle_unit.tscn")
	catalog = load("res://data/roster/evolutions.gd")
	root.get_node("PlayerStats").hero_id = "warrior"
	root.get_node("PlayerStats").hp = 3
	root.get_node("PlayerStats").design_version = "expedition_v0.3"
	_all_branches()
	_fire_cat()
	_volt_cat()
	_heal_guard()
	_cleanse()
	_damage_and_shields()
	_poison_cleanup()
	_real_skills()
	_no_choice()
	_ordinary_roster()
	_silence_and_area_damage()
	_non_attacking_support()
	_second_battle()
	await process_frame
	print("Evolution combat: %d branches, %d checks, %d failures" % [routes, checked, failures.size()])
	finish()


func _actor(id: String, branch := -1, at := Vector2.ZERO, enemy := false) -> Node:
	var actor: Node = UNIT.instantiate()
	var stats = load("res://data/units/" + id + ".tres").duplicate()
	stats.team = 1 if enemy else 0
	stats.tier = 3
	stats.evolution_branch = branch
	stats.max_health.assign([1000, 1000, 1000])
	stats.armor = 0
	stats.magic_resist = 0
	actor.stats = stats
	actor.position = at
	root.add_child(actor)
	actor.stats.reset_health()
	actor.add_to_group("enemy_units" if enemy else "player_units")
	actor.collision_layer = 0
	actor.hurt_box.collision_layer = 0
	actor.hurt_box.collision_mask = 0
	units.append(actor)
	return actor


func _begin() -> void:
	combat = load("res://custom_nodes/synergy_combat.gd").new()
	root.add_child(combat)
	ledger = load("res://custom_nodes/combat_statistics.gd").new()
	root.add_child(ledger)
	ledger.begin_battle()
	for actor in units:
		if actor.stats.team == 0: ledger.register_unit(actor, null)
		else: ledger.register_enemy_unit(actor)
	combat.prepare_team(get_nodes_in_group("player_units"), get_nodes_in_group("enemy_units"), 73)


func _end() -> void:
	combat.stop()
	combat.free()
	ledger.free()
	for actor in units:
		actor.free()
	units.clear()


func _hit(actor: Node, target: Node, damage := 1.0) -> void:
	var source: Dictionary = actor.combat_source()
	source.merge({"normal_attack": true, "damage_kind": "physical", "ad_snapshot": damage}, true)
	target._on_hurt(damage, source)


func _all_branches() -> void:
	check(catalog.ROUTES.size() == 65, "every species has an evolution")
	for id: String in catalog.ROUTES:
		for branch in 2:
			var route: Dictionary = catalog.effects_for(id, branch)
			var actor := _actor(id, branch, Vector2(96, 96))
			var ally := _actor(id, -1, Vector2(96, 160))
			var second := _actor(id, -1, Vector2(160, 160))
			var enemy := _actor("cow", -1, Vector2(96, 48), true)
			var left := _actor("cow", -1, Vector2(48, 48), true)
			var far := _actor("cow", -1, Vector2(224, 48), true)
			var reserve := _actor("cow", -1, Vector2(176, 48), true)
			var label := "%s/%d %s/%s" % [id, branch, route.trigger, route.effect]
			actor.stats.health = 800
			ally.stats.health = 660
			second.stats.health = 730
			actor.stats.mana = 0
			_begin()
			check(actor.stats.evolution_branch == branch and combat._forms.size() == 1, label + " duplicate animals remain independent")
			match route.trigger:
				"timer": combat.tick(route.every)
				"start": pass
				"hit", "ember_cat", "volt_cat":
					check(actor.stats.uses_attack_stats(), label + " can attack")
					for i in int(route.every): _hit(actor, enemy)
				"hurt":
					for i in int(route.every): _hit(enemy, actor)
				"half": _hit(enemy, actor, 360.0)
				"rescue": _hit(enemy, ally, 200.0)
				"kill": _hit(actor, enemy, 2000.0)
				"cast":
					check(actor.stats.ability != null and actor.stats.max_mana > 0, label + " has active skill")
					var cast := {"target": weakref(enemy), "cast_id": 1}
					combat.on_skill_complete(actor, cast)
					combat.on_skill_complete(actor, cast)
					check(combat._forms[actor.get_instance_id()].hits == 1, label + " one count per cast")
				"heal":
					for i in int(route.every): ally.heal(1, actor.combat_source())
					check(combat._forms[actor.get_instance_id()].hits == route.every, label + " secondary healing cannot recurse")
				_: check(false, label + " missing trigger")
			var affected := units.filter(func(actor_node): return actor_node.feedback._impact_element == route.element)
			check(affected.size() >= route.count, label + " verified targets and visual")
			if route.effect in ["burn", "poison", "regen", "burn_ap"]:
				var recipient: Node = enemy if route.trigger == "ember_cat" else affected.front()
				var before: int = recipient.stats.health
				combat.tick(1.0)
				check(recipient.stats.health > before if route.effect == "regen" else recipient.stats.health < before, label + " tick changes health")
			if route.effect in ["magic", "physical", "pierce", "arcane"]:
				check(ledger.get_damage_sources(enemy.combat_id).any(func(row): return row.kind.contains(route.name)) or
					[left, far, reserve].any(func(x): return x.stats.health < 1000), label + " damage resolves")
			if route.effect == "shield":
				check(affected.all(func(x): return x.effects.shield_points() > 0), label + " shields")
			if route.effect == "mana": check(actor.stats.mana == route.power, label + " mana")
			for recipient: Node in affected:
				match route.effect:
					"evade", "guard", "haste", "fury", "leech", "weaken":
						check(is_equal_approx(recipient.effects.strongest("evolution_" + route.effect), route.power), label + " multiplier")
					"sunder":
						recipient.stats.armor = 50
						recipient.stats.magic_resist = 50
						var reduced := 50.0 * (1.0 - float(route.power))
						check(is_equal_approx(recipient.get_resistance(), reduced) and is_equal_approx(recipient.get_resistance(true), reduced), label + " dual resistance reduction")
					"slow", "frost":
						check(is_equal_approx(recipient.effects.strongest("attack_slow"), route.power), label + " attack slow")
						if route.effect == "frost": check(is_equal_approx(recipient.get_movement_slow_multiplier(), 1.0 - route.power), label + " move slow")
					"wound":
						recipient.stats.health -= 150
						check(recipient.heal(100.0) == 100 - roundi(100 * route.power), label + " reduced healing")
					"cleanse":
						recipient.effects.add_debuff("test", {"stunned": 1.0}, 1.0)
						check(recipient.can_act(), label + " protected against new control")
					"stun":
						check(not recipient.can_act(), label + " unable to act")
					"swift":
						check(is_equal_approx(combat.movement_speed_multiplier(recipient), 1.0 + route.power) and is_equal_approx(combat.attack_speed_multiplier(recipient), 1.0 + route.power), label + " dual haste")
			combat.stop()
			check(combat._pulses.is_empty() and combat._forms.is_empty() and units.all(func(x): return not x.get_synergy()), label + " clean exit")
			_end()
			routes += 1
	check(routes == 130, "all 130 paths exercised")


func _fire_cat() -> void:
	var cat := _actor("orange_cat", 0)
	var target := _actor("cow", -1, Vector2(64, 0), true)
	var other := _actor("cow", -1, Vector2(128, 0), true)
	_begin()
	_hit(cat, target)
	combat.tick(0.6)
	_hit(cat, target)
	combat.tick(0.4)
	check(target.stats.health == 996, "fire refresh cannot indefinitely postpone a burn")
	_hit(cat, target)
	check(other.stats.health == 995, "every third strike splashes")
	check(ledger.records[cat.combat_id].damage == 10, "independent damage is attributed to the original cat")
	_hit(cat, target, 2000.0)
	combat.tick(1.0)
	check(other.stats.health == 993, "a burning enemy spreads the burn on death")
	combat.tick(3.0)
	check(other.stats.health == 991 and combat._pulses.is_empty(), "exactly two seconds of damage")
	_end()


func _volt_cat() -> void:
	var cat := _actor("orange_cat", 1)
	var first := _actor("cow", -1, Vector2(64, 0), true)
	var second := _actor("cow", -1, Vector2(64, 64), true)
	var third := _actor("cow", -1, Vector2(128, 0), true)
	_begin()
	for index in 5: _hit(cat, first)
	check(first.stats.health == 985 and is_equal_approx(combat.attack_speed_multiplier(cat), 1.2), "lightning on the fifth hit, maximum charge")
	_hit(cat, first, 2000.0)
	_hit(cat, second)
	check(is_equal_approx(combat.attack_speed_multiplier(cat), 1.2), "a kill retains attack speed through target change")
	combat.tick(3.1)
	_hit(cat, third)
	check(is_equal_approx(combat.attack_speed_multiplier(cat), 1.04), "retention expires")
	_end()


func _heal_guard() -> void:
	var rabbit := _actor("rabbit", 1)
	var shell := _actor("turtle", 0, Vector2(64, 0))
	var enemy := _actor("cow", -1, Vector2(128, 0), true)
	_begin()
	_hit(enemy, shell, 500)
	check(shell.stats.health == 730 and ledger.records[rabbit.combat_id].healing == 230, "moon rescue works exactly at half HP")
	_hit(enemy, shell, 500)
	check(shell.stats.health == 440, "stone guard reduces the next hit and rescue is one-shot")
	shell.effects.tick(6.1)
	_hit(enemy, shell, 50)
	check(shell.stats.health == 390, "guard expires once per battle")
	_end()


func _cleanse() -> void:
	var mouse := _actor("mouse", 0)
	var wolf := _actor("wolf", 0)
	var enemy := _actor("cow", -1, Vector2(64, 0), true)
	enemy.stats.is_boss = true
	_begin()
	for i in 4: _hit(mouse, enemy)
	check(combat._pulses.size() == 1 and combat._pulses.values()[0].layers == 3, "poison cap")
	for i in 4: _hit(wolf, enemy)
	check(enemy.effects.strongest("stunned") == 0.0 and is_equal_approx(enemy.effects.strongest("attack_slow"), 0.15), "boss controls remain soft")
	enemy.effects.cleanse()
	var hp: int = enemy.stats.health
	combat.tick(4.0)
	check(combat._pulses.is_empty() and enemy.stats.health == hp, "cleanse removes all pending poison ticks")
	_end()


func _damage_and_shields() -> void:
	var beagle := _actor("beagle", 0)
	var enemy := _actor("cow", -1, Vector2(64, 0), true)
	beagle.stats.attack_damage.assign([100, 100, 100])
	_begin()
	enemy.effects.add_shield("test", 52, 4.0)
	_hit(beagle, enemy)
	_hit(beagle, enemy)
	_hit(beagle, enemy, 10.0)
	check(enemy.effects.shield_total() == 0 and enemy.stats.health == 965, "pierce doubles only the part spent on the shield")
	_end()

	var bear := _actor("black_bear", 1)
	enemy = _actor("cow", -1, Vector2(64, 0), true)
	_begin()
	_hit(enemy, bear, 500.0)
	var packet: Dictionary = bear.combat_source()
	bear.effects.tick(9.0)
	enemy._on_hurt(100.0, packet)
	check(enemy.stats.health == 840, "projectile retains launch-time fury")
	_hit(bear, enemy, 100.0)
	check(enemy.stats.health == 740, "fury expires")
	_end()


func _poison_cleanup() -> void:
	var mouse := _actor("mouse", 0)
	var enemy := _actor("cow", -1, Vector2(64, 0), true)
	mouse.stats.attack_damage.assign([100, 100, 100])
	_begin()
	for i in 5: _hit(mouse, enemy)
	var ledger_id: int = mouse.combat_id
	mouse.free()
	units.remove_at(0)
	combat.tick(3.2)
	check(enemy.stats.health == 923, "lost caster still deals exactly three capped poison ticks")
	check(ledger.records[ledger_id].damage == 77, "delayed damage retains ledger attribution")
	check(enemy.effects.debuffs.is_empty(), "final poison tick clears its status")
	_end()


func _native_passives() -> Node:
	var passives: Node = load("res://custom_nodes/animal_passive_combat.gd").new()
	root.add_child(passives)
	passives.allow_progression = false
	passives.prepare_team(get_nodes_in_group("player_units"), get_nodes_in_group("enemy_units"), "combat_qa")
	return passives


func _real_skills() -> void:
	# Exercise native skill start, targeting, delayed strikes, zones and
	# healing-over-time in addition to the event-level matrix above.
	var count := 0
	for id: String in catalog.ROUTES:
		for branch in 2:
			var route: Dictionary = catalog.effects_for(id, branch)
			if route.trigger not in ["cast", "heal"]: continue
			var actor := _actor(id, branch, Vector2(160, 160))
			var ally := _actor("orange_cat", -1, Vector2(160, 216))
			var ranged := _actor("duck", -1, Vector2(208, 216))
			var target := _actor("cow", -1, Vector2(216, 160), true)
			_actor("cow", -1, Vector2(216, 112), true)
			_actor("cow", -1, Vector2(160, 112), true)
			_begin()
			var passives := _native_passives()
			actor.stats.health = 700
			ally.stats.health = 250
			ranged.stats.health = 550
			for index in (3 if route.trigger == "heal" else 1):
				actor.stats.mana = actor.stats.max_mana
				if id in ["raccoon", "ostrich"]: _hit(actor, target)
				if id == "lop_rabbit":
					for hit in 3: _hit(actor, target)
				else:
					var context: Dictionary = passives.start_skill(actor)
					check(not context.is_empty() and passives.resolve_skill(actor, context), id + " uses real skill")
				for tick in 6: passives.tick(1.0)
			check(units.any(func(piece): return piece.feedback._impact_element == route.element), "%s/%d native skill triggers evolution" % [id, branch])
			count += 1
			passives.free()
			_end()
	print("Native cast/healing branches: ", count)


func _no_choice() -> void:
	for id in ["orange_cat", "calico_cat", "black_cat", "tiger", "lion", "husky"]:
		_actor(id)
	var actor := _actor("goat", 0)
	actor.stats.tier = 2
	_begin()
	check(combat._forms.is_empty(), "unselected or two-star animals have no evolution")
	check(not combat.get_active_species_ids().is_empty(), "species bonuses are still computed")
	check(combat.get_active_link_ids().is_empty(), "fixed companion pairs remain retired")
	_end()


func _ordinary_roster() -> void:
	# With a lone unit there are no species thresholds. A dormant evolution
	# layer must therefore leave both damage packets and status pools alone.
	var examined := 0
	for id: String in catalog.ROUTES:
		for tier in [1, 2, 3]:
			var actor := _actor(id)
			actor.stats.tier = tier
			var enemy := _actor("cow", -1, Vector2(64, 0), true)
			var can_attack: bool = actor.can_auto_attack()
			var basic: float = actor.get_basic_attack_damage()
			var label := "%s tier %d unselected" % [id, tier]
			_begin()
			actor.stats.health = 500
			check(combat._forms.is_empty() and combat._timers.is_empty() and combat._rescuers.is_empty(), label + " no registration")
			check(actor.can_auto_attack() == can_attack and is_equal_approx(actor.get_basic_attack_damage(), basic), label + " base attack")
			check(is_equal_approx(combat.attack_speed_multiplier(actor), 1.0) and is_equal_approx(combat.movement_speed_multiplier(actor), 1.0), label + " speed")
			if can_attack:
				var attack: Dictionary = combat.before_attack(actor, enemy)
				check(not attack.source.has("evolution_multiplier") and not attack.source.has("evolution"), label + " native packet")
				for hit in 6: _hit(actor, enemy, 10.0)
			for hit in 6: _hit(enemy, actor, 10.0)
			for cast in 4:
				combat.on_skill_complete(actor, {"cast_id":cast, "target":weakref(enemy)})
				actor.heal(10.0, actor.combat_source())
			combat.tick(20.0)
			check(enemy.stats.health == (940 if can_attack else 1000) and actor.stats.health == 480, label + " exact health")
			check(combat._pulses.is_empty() and units.all(func(x): return x.feedback._impact_element == "" and x.effects.shield_total() == 0), label + " no effects")
			_end()
			examined += 1
	print("Unselected roster / tier checks: ", examined)


func _silence_and_area_damage() -> void:
	var baseline: Array = []
	for branch in [-1, 1]:
		var duck := _actor("duck", branch, Vector2(112, 112))
		var targets := [
			_actor("cow", -1, Vector2(160, 112), true),
			_actor("cow", -1, Vector2(210, 112), true),
			_actor("cow", -1, Vector2(160, 184), true),
			_actor("cow", -1, Vector2(440, 184), true)]
		_begin()
		var passives := _native_passives()
		duck.stats.mana = duck.stats.max_mana
		duck.effects.add_debuff("test_silence", {"silenced":1.0}, 1.0)
		check(not passives.can_start_skill(duck) and duck.can_auto_attack(), "silence blocks the skill but leaves ordinary attacks available")
		check(targets.all(func(t): return t.stats.health == 1000), "no cast effect during silence")
		duck.effects.tick(1.1)
		check(passives.can_start_skill(duck), "skill becomes available after silence")
		var context: Dictionary = passives.start_skill(duck)
		check(not context.is_empty() and passives.resolve_skill(duck, context), "duck resolves native chain")
		var damage := targets.map(func(t): return 1000 - t.stats.health)
		if branch < 0:
			baseline = damage
			check(damage[0] > 0 and damage[1] > 0 and damage[2] == 0 and damage[3] == 0, "native chain affects two targets")
		else:
			var extra := roundi(duck.stats.get_ability_power() * 0.1)
			check(combat._form(duck).hits == 1, "a two-target cast grants only one evolution")
			for index in targets.size():
				check(damage[index] == baseline[index] + (extra if index < 3 else 0), "cluster strikes the three nearest enemies exactly once")
		passives.free()
		_end()


func _non_attacking_support() -> void:
	for branch in [-1, 0, 1]:
		var pig := _actor("pig", branch)
		var cat := _actor("orange_cat", -1, Vector2(60, 0))
		var other := _actor("duck", -1, Vector2(120, 0))
		_actor("cow", -1, Vector2(240, 0), true)
		_begin()
		var passives := _native_passives()
		check(not pig.can_auto_attack() and pig.gain_mana(99) == 0 and not passives.can_start_skill(pig), "pig retains non-attacking, manaless behavior")
		check(cat.can_auto_attack() and cat.gain_mana(99) == 0 and not passives.can_start_skill(cat), "cat retains manaless attacks")
		check([pig, cat, other].all(func(x): return x.effects.shield_total() == (100 if branch == 0 else 0)), "only the opening branch shields")
		cat.stats.health = 500
		other.stats.health = 100
		combat.tick(6.99)
		check(cat.stats.health == 500 and other.stats.health == 100, "support timer does not fire early")
		combat.tick(0.01)
		combat.tick(7.0)
		var restored := 120 if branch == 1 else 0
		check(cat.stats.health == 500 + restored and other.stats.health == 100 + restored, "only the periodic branch heals the two weakest allies twice")
		passives.free()
		_end()


func _second_battle() -> void:
	var fire := _actor("orange_cat", 0)
	var storm := _actor("orange_cat", 1, Vector2(0, 60))
	var enemy := _actor("cow", -1, Vector2(60, 0), true)
	_begin()
	for index in 4: _hit(storm, enemy)
	_hit(fire, enemy)
	check(combat._form(storm).hits == 4 and combat._form(fire).hits == 1 and combat._pulses.size() == 1, "two cats use independent counters")
	combat.prepare_team([fire, storm], [enemy], 74)
	combat.tick(3.1)
	check(enemy.stats.health == 995 and combat._pulses.is_empty() and enemy.effects.debuffs.is_empty(), "new combat discards old burn")
	check(combat._form(storm).hits == 0 and is_equal_approx(combat.attack_speed_multiplier(storm), 1.0), "new combat resets charges")
	var secondary: Dictionary = storm.combat_source()
	secondary.normal_attack = true
	for flag in ["extra_attack", "animal_proc", "dot", "transfer", "reflected", "reflection"]:
		secondary[flag] = true
		enemy._on_hurt(1.0, secondary)
		secondary.erase(flag)
	check(combat._form(storm).hits == 0, "secondary damage cannot advance charge")
	for index in 5: _hit(storm, enemy)
	_hit(fire, enemy)
	combat.tick(1.0)
	check(enemy.stats.health == 971 and combat._form(storm).hits == 5 and combat._form(fire).hits == 1, "both branches work again in the next encounter")
	_end()
