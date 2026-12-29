extends RefCounted
## Per-inn, deterministic games. A paid outcome and wallet commit before animation.
const Blackjack := preload("res://custom_nodes/expedition_v03.gd")
const GAMES := ["blackjack","wheel","dice","lottery"]
const NAMES := {"blackjack":"21点", "wheel":"幸运转盘", "dice":"猜骰子", "lottery":"幸运抽签"}
const WHEEL_MULTIPLIERS := [0,1,0,2,0,1,0,4]
static var _committing := false

static func prepare(room: Room) -> bool:
	if not room or room.type != Room.Type.SHOP or not room.gambler_game.is_empty(): return false
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 64477
	room.gambler_game = GAMES[rng.randi_range(0,GAMES.size()-1)]
	return true

static func title(room: Room) -> String:
	return NAMES.get(room.gambler_game,"21点")

static func limit(room: Room) -> int:
	return 2 if room.gambler_game in ["blackjack","lottery"] else 3

static func used(room: Room) -> int:
	return room.blackjack_hands if room.gambler_game == "blackjack" else room.gambler_plays

static func fee(room: Room) -> int:
	return [5,10,15][clampi(room.chapter_index,0,2)]

static func summary(room: Room) -> String:
	var price := GameLocale.text("下注上限 %d 金币") % Blackjack.max_bet(room) if room.gambler_game == "blackjack" else GameLocale.text("每次 %d 金币") % fee(room)
	return GameLocale.text("%s · 剩余 %d / %d 次") % [price, maxi(0, limit(room) - used(room)), limit(room)]

static func rules_text(room: Room) -> String:
	var common := GameLocale.text("\n\n%s\n返还含本金。返回大厅或读档不会更换游戏或重置次数。") % summary(room)
	match room.gambler_game:
		"blackjack":
			return GameLocale.text("不超过21点且高于庄家即赢。超过21点即输，庄家爆牌则你赢。\n\nA算1或11，J、Q、K算10，其余按牌面。庄家补到至少17点，软17也停牌。\n\n赢返2倍，平局退本金，输无返还。起手21点也返2倍，双方起手21点则平局。中途离开视为认输。") + common
		"wheel":
			return GameLocale.text("8格等概率，按指针停留位置返还。\n0倍占4格，1倍占2格，2倍和4倍各占1格。") + common
		"dice":
			return GameLocale.text("两枚六面骰的点数之和，2～6为小，8～12为大。\n猜中返2倍，猜错或掷出7点无返还。") + common
		_:
			return GameLocale.text("三张签随机排列，抽到0倍、1倍或2倍的概率各为三分之一。") + common

static func error(room: Room) -> String:
	var reason := Blackjack._table_error(room)
	if not reason.is_empty(): return reason
	if room.gambler_game not in ["wheel","dice","lottery"]: return "请使用21点的下注操作。"
	if PlayerStats.gambling_active: return "请先结算当前牌局。"
	if used(room) >= limit(room): return "本处游戏次数已用完。"
	if PlayerStats.gold < fee(room): return "金币不足，需要 %d 金币。" % fee(room)
	return ""

static func play(room: Room, choice: int = 0) -> Dictionary:
	if _committing: return {"ok":false,"message":"正在结算本次游戏。"}
	var reason := error(room)
	if not reason.is_empty(): return {"ok":false,"message":reason}
	var max_choice := 2 if room.gambler_game == "lottery" else 1 if room.gambler_game == "dice" else 0
	if choice < 0 or choice > max_choice: return {"ok":false,"message":"请先选择有效的选项。"}
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 49391 + room.gambler_plays*7919 + GAMES.find(room.gambler_game)*3571
	var receipt := {"choice":choice,"cost":fee(room),"payout":0,"round":room.gambler_plays+1}
	match room.gambler_game:
		"wheel":
			receipt.slot = rng.randi_range(0,7)
			receipt.payout = fee(room)*WHEEL_MULTIPLIERS[receipt.slot]
		"dice":
			receipt.dice = [rng.randi_range(1,6),rng.randi_range(1,6)]
			var total: int = receipt.dice[0]+receipt.dice[1]
			var won := total < 7 if choice == 0 else total > 7
			receipt.payout = fee(room)*2 if won else 0
		"lottery":
			var tickets := [0,1,2]
			for index in range(2,0,-1):
				var swap := rng.randi_range(0,index)
				var value: int = tickets[index]
				tickets[index] = tickets[swap]
				tickets[swap] = value
			receipt.tickets = tickets
			receipt.payout = fee(room)*tickets[choice]
	# Observers of the gold setter see the complete receipt, not a partial payment.
	_committing = true
	room.gambler_result = receipt
	room.gambler_plays += 1
	PlayerStats.gold += int(receipt.payout)-int(receipt.cost)
	_committing = false
	return {"ok":true,"message":outcome_text(room)}

static func outcome_text(room: Room) -> String:
	var result := room.gambler_result
	if result.is_empty(): return ""
	var payout := int(result.payout)
	var net := payout-int(result.cost)
	return "返还 %d 金币 · %s" % [payout,"净赢 %d" % net if net > 0 else "返还本金" if net == 0 else "失去 %d" % -net]
