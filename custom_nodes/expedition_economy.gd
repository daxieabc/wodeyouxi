extends RefCounted
## One interest payment on first arrival at each new campaign floor.

static func interest_for(gold: int) -> int:
	var principal := maxi(0, gold)
	principal = mini(principal, 40 if PlayerStats.blessings.has("compound_interest") else 30)
	return principal / 10

static func rule_description() -> String:
	if PlayerStats.blessings.has("compound_interest"):
		return "复利契约 · 每进入一层，每10金币获得1金币利息。最多按40金币计息，每层最多4金币。"
	return "前进新层每10金币生1金币，最多按30金币计息（每层最多3金）。"

static func enter_floor(chapter: int, row: int) -> int:
	if PlayerStats.run_finished or PlayerStats.hp <= 0:
		return 0
	var destination := chapter * MapGenerator.FLOORS + row
	if destination <= PlayerStats.interest_floor:
		return 0
	var income := interest_for(PlayerStats.gold) if PlayerStats.interest_floor >= 0 else 0
	var bonus := preload("res://data/campaign/blessing_service.gd").floor_bonus(PlayerStats.gold)
	PlayerStats.interest_floor = destination
	PlayerStats.last_interest = income
	PlayerStats.interest_total += income
	PlayerStats.gold += income + bonus
	return income + bonus

static func wallet_hint() -> String:
	return rule_description() + "\n按进入新层前的金币计算，当前预计 +%d 金币。\n最近一次 +%d；本局累计 +%d。重进、首领重试和读档不重复领取。" % [interest_for(PlayerStats.gold), PlayerStats.last_interest, PlayerStats.interest_total]
