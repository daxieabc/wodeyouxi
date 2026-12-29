extends RefCounted
## Paid, immediate tavern treatments. These never create combat consumables.

const DEFINITIONS := [
	{"id":"herbal_draught","name":"草药饮剂","price":6,"art":0,"description":"立即恢复1格士气，最多7格。士气已满时不能购买。"},
	{"id":"vitality_tonic","name":"活力药剂","price":10,"art":1,"description":"立即恢复2格士气，最多7格。士气已满时不能购买。"},
	{"id":"pack_vigor","name":"群兽强身剂","price":12,"art":2,"description":"本局所有动物最大生命+5%，包括之后招募的动物。不同酒馆的效果相加。"},
	{"id":"keenfang_elixir","name":"锐牙饮剂","price":12,"art":3,"bonus":"attack","amount":0.05,"description":"本局所有动物攻击力+5%，包括之后招募的动物。不同酒馆的效果相加。"},
	{"id":"stonehide_tonic","name":"岩肤药剂","price":14,"art":4,"bonus":"armor","amount":3.0,"description":"本局所有动物护甲+3，包括之后招募的动物。不同酒馆的效果相加。"},
	{"id":"spirit_infusion","name":"灵花萃露","price":12,"art":5,"bonus":"power","amount":8.0,"description":"本局所有动物法术强度+8，包括之后招募的动物。不同酒馆的效果相加。"},
	{"id":"swiftwind_dew","name":"轻风露","price":14,"art":6,"bonus":"speed","amount":0.05,"description":"本局所有动物攻击速度+5%，包括之后招募的动物。不同酒馆的效果相加。"},
	{"id":"moonveil_tonic","name":"月幕药剂","price":14,"art":7,"bonus":"resist","amount":3.0,"description":"本局所有动物魔法抗性+3，包括之后招募的动物。不同酒馆的效果相加。"},
]
const BONUS_NAMES := {"attack":"攻击力", "armor":"护甲", "power":"法术强度", "speed":"攻击速度", "resist":"魔法抗性"}
static var _purchasing := false

static func prepare(room: Room) -> bool:
	if not room or room.type != Room.Type.SHOP or room.apothecary_prepared:
		return false
	# Three staples and two distinct travelling recipes. The room's saved shelf
	# is the source of truth after the first visit; no return or reload rerolls it.
	var recipes: Array = DEFINITIONS.slice(3)
	var selected: Array = DEFINITIONS.slice(0,3)
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 83573
	for slot in 2:
		selected.append(recipes.pop_at(rng.randi_range(0,recipes.size()-1)))
	for definition: Dictionary in selected:
		var offer := definition.duplicate(true)
		offer.price = preload("res://custom_nodes/difficulty_rules.gd").equipment_price(int(definition.price),PlayerStats.difficulty_level)
		offer.merge({"kind":"medicine","sold":false})
		room.apothecary_stock.append(offer)
	room.apothecary_prepared = true
	return true

static func offers(room: Room) -> Array[Dictionary]:
	if not room or room.type != Room.Type.SHOP:
		return []
	prepare(room)
	return room.apothecary_stock.duplicate(true)

static func purchase_error(room: Room, index: int) -> String:
	if _purchasing: return "上一笔药剂交易正在结算。"
	if not room or room.type != Room.Type.SHOP or room.expedition_completed: return "药剂师已经离开。"
	if PlayerStats.run_finished or PlayerStats.hp <= 0: return "本次远征已经结束。"
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.paused: return "请先返回游戏。"
	if PlayerStats.gambling_active or room.blackjack.get("phase","") == "playing": return "请先结算当前牌局。"
	prepare(room)
	if index < 0 or index >= room.apothecary_stock.size(): return "药剂不存在。"
	var offer: Dictionary = room.apothecary_stock[index]
	if offer.get("sold",false): return "已售罄"
	if not DEFINITIONS.any(func(definition): return definition.id == offer.get("id","")): return "这款药剂已经下架。"
	if PlayerStats.gold < int(offer.price): return "金币不足。"
	if offer.id in ["herbal_draught", "vitality_tonic"] and PlayerStats.hp >= PlayerStats.max_hp: return "士气已满。"
	return ""

static func summary(offer: Dictionary) -> String:
	match str(offer.get("id","")):
		"herbal_draught": return "士气恢复 %d 格\n最多7格，购买后立即饮用" % mini(1, PlayerStats.max_hp - PlayerStats.hp)
		"vitality_tonic": return "士气恢复 %d 格\n最多7格，购买后立即饮用" % mini(2, PlayerStats.max_hp - PlayerStats.hp)
		"pack_vigor": return "全体动物生命 +5%\n本次远征持续生效"
	var key := str(offer.get("bonus",""))
	var amount := float(offer.get("amount",0))
	var value := "%d%%" % roundi(amount*100) if key in ["attack","speed"] else str(roundi(amount))
	return "全体动物%s +%s\n本次远征持续生效" % [BONUS_NAMES.get(key,"属性"),value]

static func morale_recovery(offer: Dictionary) -> int:
	match str(offer.get("id", "")):
		"herbal_draught": return 1
		"vitality_tonic": return 2
	return 0

static func buy(room: Room, index: int) -> Dictionary:
	var error := purchase_error(room,index)
	if not error.is_empty(): return {"ok":false,"message":error}
	_purchasing = true
	var offer: Dictionary = room.apothecary_stock[index]
	# Mark ownership before setters emit synchronous wallet/health callbacks.
	offer.sold = true
	PlayerStats.gold -= int(offer.price)
	var message := ""
	match offer.id:
		"herbal_draught":
			var recovered := PlayerStats.heal(morale_recovery(offer))
			message = "饮下草药饮剂，恢复%d格士气。" % recovered
		"vitality_tonic":
			var recovered := PlayerStats.heal(morale_recovery(offer))
			message = "饮下活力药剂，恢复%d格士气。" % recovered
		"pack_vigor":
			PlayerStats.animal_health_bonus += 0.05
			message = "所有动物本局最大生命+5%%，累计+%d%%。" % roundi(PlayerStats.animal_health_bonus * 100)
		_:
			var key := str(offer.bonus)
			PlayerStats.apothecary_bonuses[key] = float(PlayerStats.apothecary_bonuses.get(key,0)) + float(offer.amount)
			message = "饮下%s，%s。" % [offer.name, summary(offer).replace("\n","，")]
	_purchasing = false
	PlayerStats.recruit_changed.emit()
	return {"ok":true,"message":message}
