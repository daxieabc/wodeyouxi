extends RefCounted
## Build once on room entry. Opening an offer never spends anything. Only
## a visible leaf may commit, and its targets are checked again on the live save.
const CATALOG := preload("res://custom_nodes/adventure_event_catalog.gd")
const TX := preload("res://custom_nodes/adventure_event_transactions.gd")
const RUNTIME := preload("res://custom_nodes/adventure_event_runtime.gd")
const OFFERS := preload("res://custom_nodes/adventure_event_offers.gd")
const ECONOMY := preload("res://custom_nodes/expedition_economy.gd")

static func result(ok: bool, message: String) -> Dictionary:
	return {"ok":ok,"message":message,"encounter":false,"portal":false}

static func prepare(room: Room) -> bool:
	if not room or room.type != Room.Type.EVENT or not room.event_state.is_empty() or room.event_resolved: return false
	var source := OFFERS.new(room)
	var progress := PlayerStats.event_progress
	var seen: Array = progress.get("seen", [])
	var forced := RUNTIME.forced_event_for_chapter(room.chapter_index)
	var entry := CATALOG.get_event(forced if not forced.is_empty() else room.event_kind)
	var cards: Array = []
	if entry.is_empty():
		var pool := CATALOG.entries().filter(func(e): return e.id != "owl_council" and room.chapter_index in CATALOG.chapters(e))
		var unseen := pool.filter(func(e): return e.id not in seen)
		var draw := source.draw(unseen)
		if draw.is_empty(): draw = source.draw(pool)
		if not draw.is_empty():
			entry = CATALOG.get_event(draw.id)
			cards = draw.cards
		else:
			entry = CATALOG.get_event("road_bell")
	if cards.is_empty(): cards = source.sheet(entry)
	room.event_kind = entry.id
	room.event_state = {"stage":"main","cards":cards,"step":0}
	if entry.id not in seen: seen.append(entry.id)
	progress.seen = seen
	progress.last_focus = entry.focus
	if entry.id == "owl_council": progress.lantern_key = false
	return true

static func _visible_cards(room: Room) -> Array:
	if room.event_resolved or room.expedition_completed: return []
	var state := room.event_state
	if state.get("battle_pending",false): return []
	var cards: Array = state.get("cards",[])
	if state.get("stage","") == "pick":
		for card: Dictionary in cards:
			if card.id == state.branch: return card.choices
		return []
	return cards

static func _reason(card: Dictionary) -> String:
	if card.has("choices"):
		for child: Dictionary in card.choices:
			if TX.validate(child.grant).is_empty(): return ""
		return "已没有符合条件的目标。"
	return TX.validate(card.grant)

static func _describe(card: Dictionary) -> Dictionary:
	var grant: Dictionary = card.grant
	var reason := _reason(card)
	var badges: Array = []
	var details: Array[String] = []
	for spec in [["gold","金币 +%d"],["rolls","免费刷新 ×%d"],["heal","士气 +%d"],["xp","经验 +%d"],["cost","支付 %d 金币"]]:
		var amount := int(grant.get(spec[0],0))
		if amount <= 0: continue
		var text := str(spec[1]) % amount
		badges.append({"text":text,"kind":"cost" if spec[0] == "cost" else "reward"})
		details.append(text)
	var description := str(card.detail)
	var cost := int(grant.get("cost",0))
	if cost > 0 and ECONOMY.interest_for(PlayerStats.gold) > ECONOMY.interest_for(PlayerStats.gold-cost):
		description += " 下层利息少1金。"
	details.append(description)
	var option := {"id":card.id,"label":card.label,"enabled":reason.is_empty(),"reason":reason,"detail":" · ".join(details),
		"presentation":{"icon_kind":card.icon_kind,"description":description,"badges":badges}}
	var recipes := []
	for child: Dictionary in card.get("choices", [card]):
		if child.has("recipe_result") and TX.validate(child.grant).is_empty():
			recipes.append({"received":child.grant.gear, "result":child.recipe_result})
	if not recipes.is_empty(): option.recipes = recipes
	if grant.has("unit_id"):
		var stats := UnitStats.get_template(grant.unit_id)
		if grant.has("target"): stats = TX.find_unit(grant.target).get("stats", stats)
		option.icon = stats.get_portrait()
	elif grant.has("gear"):
		option.icon = TX.ITEMS.create(grant.gear).sprite_texture
	elif grant.has("remove_items"):
		option.icon = TX.ITEMS.create(grant.remove_items[0].id).sprite_texture
	return option

static func view(room: Room) -> Dictionary:
	prepare(room)
	var entry := CATALOG.get_event(room.event_kind)
	var options: Array = []
	var state := room.event_state
	var picking: bool = state.get("stage","") == "pick"
	for card: Dictionary in _visible_cards(room): options.append(_describe(card))
	if not room.event_resolved and not room.expedition_completed and not state.get("battle_pending",false):
		options.append({"id":"cancel" if picking else "leave","label":"返回重选" if picking else "放弃并离开","enabled":true,"detail":"不消耗资源。"})
	var body := "上阵上限 %d   ·   本幕免费刷新 %d\n下层预计利息 +%d 金币" % [PlayerStats.get_population_limit(),PlayerStats.free_rerolls,ECONOMY.interest_for(PlayerStats.gold)]
	if room.event_resolved: body = str(state.get("message",""))
	return {"id":room.event_kind,"title":entry.get("title","旅途见闻"),"story":entry.get("story",""),"body":body,
		"heading":state.get("heading","旅途抉择"),"options":options,"art_path":"res://assets/environments/events/%s.png" % entry.get("art","")}

static func choose(room: Room, choice: String, _target: Dictionary = {}) -> Dictionary:
	if not room or room.type != Room.Type.EVENT: return result(false,"这里没有事件。")
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return result(false,"本次远征已经结束。")
	if room.event_resolved or room.expedition_completed: return result(false,"这次见闻已经结算。")
	prepare(room)
	var state := room.event_state
	if state.get("battle_pending",false): return result(false,"请先完成计时挑战。")
	if choice == "cancel" and state.stage == "pick":
		state.stage = "main"
		state.erase("branch")
		state.erase("heading")
		return result(true,"已经返回，没有消耗资源。")
	if choice == "leave" and state.stage == "main":
		_seal(room,choice,"放弃本次补给","队伍继续前进。")
		return result(true,state.message)
	for card: Dictionary in _visible_cards(room):
		if card.id != choice: continue
		var error := _reason(card)
		if not error.is_empty(): return result(false,error)
		if card.has("choices"):
			state.stage = "pick"
			state.branch = choice
			state.heading = card.label
			return result(true,"")
		if card.grant.has("drill"): return _begin_drill(room)
		return _commit(room,card)
	return result(false,"该选择当前不可用。")

static func _seal(room: Room, choice: String, label: String, detail: String) -> void:
	room.event_choice = choice
	room.event_resolved = true
	var state := room.event_state
	state.stage = "done"
	state.receipt_label = label
	state.receipt_detail = detail
	state.message = "本次见闻已记入旅程。"
	state.erase("cards")
	state.erase("branch")

static func _commit(room: Room, card: Dictionary) -> Dictionary:
	var grant: Dictionary = card.grant
	var plan := {}
	if grant.has("animals"):
		plan = TX.plan_animals(grant.animals, grant.remove_units)
		if not plan.error.is_empty(): return result(false,plan.error)
	var trained: UnitStats
	if grant.has("train"): trained = TX.find_unit(grant.target).stats
	# Record the decision before synchronous wallet, roster or XP listeners run.
	_seal(room,card.id,card.label,_describe(card).detail)
	var blocked := PlayerStats.is_blocking_signals()
	PlayerStats.set_block_signals(true)
	var old_level := PlayerStats.level
	if not plan.is_empty(): TX.commit_animals(plan)
	TX.commit_equipment(grant)
	if trained:
		var gains := trained.personal_training.duplicate(true)
		gains[grant.train] = int(gains.get(grant.train,0)) + 1
		trained.personal_training = gains
	var progress := PlayerStats.event_progress
	if grant.has("order"):
		var orders: Array = progress.get("effects",[])
		orders.append(grant.order.duplicate(true))
		progress.effects = orders
	if grant.has("quest"):
		var quests: Array = progress.get("quests",[])
		quests.append(grant.quest.duplicate(true))
		progress.quests = quests
	if grant.has("key"): progress.lantern_key = true
	if grant.has("treasure"):
		progress.treasure_map = true
		progress.treasure_map_chapter = room.chapter_index
	PlayerStats.gold += int(grant.get("gold",0)) - int(grant.get("cost",0))
	PlayerStats.free_rerolls += int(grant.get("rolls",0))
	if grant.has("xp"): PlayerStats.xp += int(grant.xp)
	if grant.has("heal"): PlayerStats.heal(int(grant.heal))
	PlayerStats.set_block_signals(blocked)
	if trained: trained.emit_changed()
	if not blocked:
		if old_level != PlayerStats.level:
			PlayerStats.player_level_changed.emit()
			PlayerStats.player_population_changed.emit()
		if grant.has("xp"): PlayerStats.player_xp_changed.emit()
		if grant.has("heal"): PlayerStats.player_hp_changed.emit()
		if grant.has("gold") or grant.has("cost"): PlayerStats.player_gold_changed.emit()
		PlayerStats.recruit_changed.emit()
	return result(true,room.event_state.message)

static func _begin_drill(room: Room) -> Dictionary:
	var dummy := UnitStats.new()
	dummy.unit_id = "training_dummy"
	dummy.team = UnitStats.Team.ENEMY
	dummy.name = "训练木桩"
	dummy.skin_texture = load("res://assets/environments/battle/training_dummy.png")
	dummy.visual_scale = 58.0 / dummy.skin_texture.get_width()
	dummy.body_size = UnitStats.BodySize.MEDIUM
	dummy.max_health = [900,900,900]
	dummy.attack_damage = [0,0,0]
	dummy.attack_range = 1
	dummy.attack_speed = 1
	dummy.stationary = true
	dummy.counter_skills_enabled = false
	var battle := BattleStats.new()
	battle.enemy_bounty_enabled = false
	battle.encounter_id = "event_training_dummy"
	battle.encounter_name = "限时集火 · 15秒"
	battle.enemies.append(dummy)
	battle.enemies_position.append(Vector2i(3,2))
	battle.encounter_locked = true
	room.battle_stats = battle
	room.event_choice = "drill"
	room.event_state.merge({"stage":"battle","battle_pending":true,"battle_serial":1,"dummy":{"seconds":15}},true)
	var answer := result(true,"训练桩已就位，开战后开始计时。")
	answer.encounter = true
	return answer

static func battle_complete(room: Room, won: bool) -> Dictionary:
	if not room or not room.event_state.get("battle_pending",false): return {"return_to_event":false}
	room.event_state.battle_pending = false
	room.expedition_completed = false
	_seal(room,"drill","限时集火","挑战成功，获得7金币。" if won else "时间到，未获奖励。士气不变。")
	if won: PlayerStats.gold += RUNTIME.DRILL_GOLD
	return {"return_to_event":true,"message":room.event_state.receipt_detail}

static func pending_options() -> Array:
	return RUNTIME.pending_options()

static func claim_pending(choice: String, _selection: Dictionary = {}) -> Dictionary:
	for quest: Dictionary in PlayerStats.event_progress.get("quests",[]):
		if choice != "pending:"+str(quest.id) or not quest.ready or quest.claimed: continue
		quest.claimed = true
		var amount := int(quest.reward.gold)
		PlayerStats.gold += amount
		return result(true,"%s已兑现，获得%d金币。" % [quest.label,amount])
	return result(false,"没有可领取的约定。")
