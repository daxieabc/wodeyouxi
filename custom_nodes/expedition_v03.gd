extends RefCounted
## Room transactions use their own stored seed and commit exactly once.
const GEAR = preload("res://custom_nodes/equipment_catalog.gd")
const EVENT_HISTORY = preload("res://custom_nodes/expedition_event_history.gd")
const CAMP := preload("res://custom_nodes/camp_training_rules.gd")
const TACTICS := preload("res://custom_nodes/adventure_event_runtime.gd")
const TACTIC_COST := 5
const TAVERN_ORDERS := ["front", "back"]
const EQUIPMENT = GEAR.CATALOG
const TRAINING := {"attack":"武艺训练 · 攻击力 +8%","health":"体能训练 · 最大生命 +10%","power":"灵性训练 · 法术强度 +10"}

static func result(ok: bool, message: String) -> Dictionary:
	return {"ok":ok,"message":message}

static func prepare(room: Room) -> bool:
	var changed := GEAR.migrate_room(room)
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 6121
	if room.type == Room.Type.SHOP and not room.tavern_prepared:
		room.npc_stock.append_array(GEAR.tavern_offers(room.chapter_index, rng))
		room.tavern_prepared = true
		changed = true
	elif room.type == Room.Type.SHOP and not room.expedition_completed:
		# Add the two new wall mounts to legacy shops without replacing stock or receipts.
		var additions := GEAR.tavern_offers(room.chapter_index, rng, room.npc_stock)
		if not additions.is_empty():
			room.npc_stock.append_array(additions)
			changed = true
	if preload("res://custom_nodes/apothecary_service.gd").prepare(room): changed = true
	if load("res://custom_nodes/gambler_service.gd").prepare(room): changed = true
	if room.type == Room.Type.EVENT:
		if preload("res://custom_nodes/adventure_event_service.gd").prepare(room): changed = true
	if EVENT_HISTORY.remember(room, PlayerStats.run_records): changed = true
	PlayerStats.gambling_active = room.type==Room.Type.SHOP and room.blackjack.get("phase","")=="playing"
	PlayerStats.recruit_changed.emit()
	return changed

static func equipment(offer: Dictionary) -> Item:
	return GEAR.from_offer(offer)

static func offer_name(offer: Dictionary) -> String:
	return equipment(offer).name

static func offer_description(offer: Dictionary) -> String:
	return equipment(offer).description

static func purchase_error(room: Room, index: int) -> String:
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return "本次远征已经结束。"
	if room.expedition_completed or room.type!=Room.Type.SHOP: return "酒馆已经离开。"
	if room.blackjack.get("phase","")=="playing": return "请先结算当前牌局。"
	if index<0 or index>=room.npc_stock.size(): return "商品不存在。"
	var offer := room.npc_stock[index]
	if offer.sold: return "这件商品已售出。"
	if PlayerStats.gold<int(offer.price): return "金币不足。"
	if offer.get("kind") != "equipment": return "商品已下架。"
	if not GEAR.from_offer(offer, true): return "商品已下架。"
	if PlayerStats.bench_items_info.size() >= preload("res://custom_nodes/combat_loot.gd").saved_storage_capacity(PlayerStats.bench_items_info):
		return "装备仓库已满。"
	return ""

static func buy(room: Room, index: int) -> Dictionary:
	var error := purchase_error(room,index)
	if not error.is_empty(): return result(false,error)
	var offer := room.npc_stock[index]
	var item := equipment(offer)
	# Commit each physical offer exactly once, regardless of its effect scope.
	PlayerStats.gold -= int(offer.price)
	offer.sold = true
	PlayerStats.bench_items_info.append({"item":item})
	return result(true,"%s已收入装备仓库。" % item.name)

static func unit_id(stats: UnitStats) -> String:
	return String(stats.unit_id)

static func training_candidates() -> Dictionary:
	var choices: Dictionary = {}
	for info in PlayerStats.current_units_info:
		var stats = info.get("state")
		if stats is UnitStats and not unit_id(stats).is_empty() and not PlayerStats.training_by_id.has(unit_id(stats)):
			choices[unit_id(stats)] = stats
	return choices

static func train(room: Room, id: String, kind: String) -> Dictionary:
	if room.expedition_completed or room.expedition_choice!=-1: return result(false,"这处营地已经行动过。")
	if room.type not in [Room.Type.TREASURE,Room.Type.CAMPFIRE] or kind not in TRAINING: return result(false,"无法进行这项训练。")
	var candidates := training_candidates()
	if not candidates.has(id): return result(false,"请选一名拥有且尚未训练的动物。")
	if kind=="power" and candidates[id].ability_power>=250: return result(false,"法术强度已达上限，训练不会收益。")
	PlayerStats.training_by_id[id] = kind
	room.expedition_choice = 5 + ["attack","health","power"].find(kind)
	return result(true,"%s完成%s；本局所有同名动物共享，不改变星级。" % [candidates[id].name,TRAINING[kind]])

static func rest_amount() -> int:
	return 2 + preload("res://data/campaign/blessing_service.gd").camp_rest_bonus()

static func rest(room: Room, resupply := false) -> Dictionary:
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return result(false,"本次远征已经结束。")
	if not room or room.type not in [Room.Type.TREASURE,Room.Type.CAMPFIRE]: return result(false,"这里不是训练营地。")
	if CAMP.training_used(room): return result(false,"本营地已选择训练，无法休息。")
	if CAMP.rest_used(room): return result(false,"这处营地已休整或已离开。")
	if resupply:
		if PlayerStats.hp < PlayerStats.max_hp: return result(false,"士气已满时才能整备。")
		room.expedition_choice = CAMP.RESUPPLY
		PlayerStats.free_rerolls += CAMP.FREE_REROLLS
		return result(true,"已整备，本幕免费刷新 +%d。" % CAMP.FREE_REROLLS)
	if PlayerStats.hp>=PlayerStats.max_hp: return result(false,"士气已满。")
	room.expedition_choice = CAMP.REST
	# Commit the exclusive choice before healing emits checkpoint/UI signals.
	var amount := PlayerStats.heal(rest_amount())
	return result(true,"恢复 %d 格士气。" % amount)

static func hand_value(cards: Array) -> int:
	var total := 0
	var aces := 0
	for card in cards:
		if int(card)==1:
			aces += 1
			total += 11
		else: total += mini(10,int(card))
	while total>21 and aces>0:
		total -= 10
		aces -= 1
	return total

static func _table_error(room: Room, preview := false) -> String:
	if not room or room.expedition_completed or room.type != Room.Type.SHOP: return "酒馆已经离开。"
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return "本次远征已经结束。"
	var tree := Engine.get_main_loop() as SceneTree
	if not preview and tree and tree.paused: return "请先返回游戏。"
	return ""

static func tactic_error(room: Room, id: String, preview := false) -> String:
	var error := _table_error(room, preview)
	if not error.is_empty(): return error
	if id not in TAVERN_ORDERS: return "战术不可用。"
	if PlayerStats.gambling_active or room.blackjack.get("phase","") == "playing": return "请先结算当前牌局。"
	if room.event_state.has("tavern_order"): return "本店已选战术。"
	if TACTICS.has_order(id): return "该战术已生效。"
	if PlayerStats.gold < TACTIC_COST: return "金币不足。"
	return ""

static func buy_tactic(room: Room, id: String) -> Dictionary:
	var error := tactic_error(room, id)
	if not error.is_empty(): return result(false, error)
	var order := TACTICS.order(id)
	var effects: Array = PlayerStats.event_progress.get("effects", [])
	effects.append(order)
	PlayerStats.event_progress.effects = effects
	room.event_state["tavern_order"] = id
	PlayerStats.gold -= TACTIC_COST
	return result(true, "%s · 接下来%d战生效" % [order.label, order.remaining])

static func start_hand(room: Room, bet: int = -1) -> Dictionary:
	var error := _table_error(room)
	if not error.is_empty(): return result(false,error)
	if room.blackjack.get("phase","")=="playing": return result(false,"当前牌局尚未结算。")
	if PlayerStats.gambling_active: return result(false,"请先结算当前牌局。")
	if not room.gambler_game.is_empty() and room.gambler_game != "blackjack": return result(false,"这处酒馆提供的是另一种游戏。")
	if room.blackjack_hands>=2: return result(false,"本次酒馆的两手牌已用完。")
	if bet == -1: bet = room.chapter_index+2
	if bet < 1 or PlayerStats.gold < bet: return result(false,"赌金须为1到当前金币之间的整数。")
	if bet > max_bet(room): return result(false,"本幕每手最多下注 %d 金币。" % max_bet(room))
	var deck: Array[int] = []
	for suit in 4:
		for rank in range(1,14): deck.append(rank)
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 9389 + room.blackjack_hands*7919
	for i in range(51,0,-1):
		var j := rng.randi_range(0,i)
		var saved := deck[i]
		deck[i] = deck[j]
		deck[j] = saved
	room.blackjack_hands += 1
	room.blackjack = {"deck":deck,"cursor":4,"player":[deck[0],deck[2]],"dealer":[deck[1],deck[3]],"bet":bet,"phase":"playing","outcome":""}
	PlayerStats.gambling_active = true
	PlayerStats.gold -= bet
	var player_natural := hand_value(room.blackjack.player)==21
	var dealer_natural := hand_value(room.blackjack.dealer)==21
	if player_natural or dealer_natural:
		return _settle(room,"draw" if player_natural and dealer_natural else "win" if player_natural else "loss")
	PlayerStats.recruit_changed.emit()
	return result(true,"已下注 %d 金币：要牌或停牌。" % bet)

static func max_bet(room: Room) -> int:
	return [15,30,50][clampi(room.chapter_index,0,2)]

static func hit(room: Room) -> Dictionary:
	var error := _table_error(room)
	if not error.is_empty(): return result(false,error)
	if room.blackjack.get("phase","")!="playing": return result(false,"请先下注。")
	room.blackjack.player.append(_draw_card(room))
	if hand_value(room.blackjack.player)>21: return _settle(room,"loss")
	return result(true,"当前 %d 点。" % hand_value(room.blackjack.player))

static func stand(room: Room) -> Dictionary:
	var error := _table_error(room)
	if not error.is_empty(): return result(false,error)
	if room.blackjack.get("phase","")!="playing": return result(false,"请先下注。")
	while hand_value(room.blackjack.dealer)<17: room.blackjack.dealer.append(_draw_card(room))
	var player := hand_value(room.blackjack.player)
	var dealer := hand_value(room.blackjack.dealer)
	return _settle(room,"win" if dealer>21 or player>dealer else "draw" if player==dealer else "loss")

static func surrender(room: Room) -> Dictionary:
	var error := _table_error(room)
	if not error.is_empty(): return result(false,error)
	if room.blackjack.get("phase","")!="playing": return result(false,"没有未完成牌局。")
	return _settle(room,"loss")

static func _draw_card(room: Room) -> int:
	var card: int = room.blackjack.deck[room.blackjack.cursor]
	room.blackjack.cursor += 1
	return card

static func _settle(room: Room, outcome: String) -> Dictionary:
	if room.blackjack.get("phase","")!="playing": return result(false,"这手牌已经结算。")
	room.blackjack.phase = "settled"
	room.blackjack.outcome = outcome
	PlayerStats.gambling_active = false
	var bet: int = room.blackjack.bet
	if outcome=="win": PlayerStats.gold += bet*2
	elif outcome=="draw": PlayerStats.gold += bet
	PlayerStats.recruit_changed.emit()
	return result(true,"获胜：净赢 %d 金币。" % bet if outcome=="win" else "平局：退回 %d 金币。" % bet if outcome=="draw" else "本手失去 %d 金币。" % bet)

