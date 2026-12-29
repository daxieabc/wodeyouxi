extends RefCounted
## Rule data are immutable and language-neutral. A branch belongs to the
## individual animal; its index is 0 or 1, with -1 reserved for no choice.

const TEXT := preload("res://data/roster/evolution_text.gd")
const ROUTES := {
	"orange_cat": [
		{"element": "fire", "trigger": "ember_cat", "every": 3, "target": "victim", "count": 1, "effect": "burn", "power": 0.1, "duration": 2.0},
		{"element": "lightning", "trigger": "volt_cat", "every": 5, "target": "victim", "count": 1, "effect": "magic", "power": 0.6, "duration": 3.0},
	],
	"calico_cat": [
		{"element": "fire", "trigger": "hit", "every": 4, "target": "cluster", "count": 2, "effect": "burn", "power": 0.2, "duration": 3.0},
		{"element": "moon", "trigger": "start", "every": 1, "target": "self", "count": 1, "effect": "evade", "power": 0.38, "duration": 7.0},
	],
	"ragdoll": [
		{"element": "moon", "trigger": "heal", "every": 3, "target": "victim", "count": 1, "effect": "shield", "power": 0.09, "duration": 5.0},
		{"element": "sun", "trigger": "timer", "every": 6, "target": "ally", "count": 1, "effect": "haste", "power": 0.3, "duration": 4.0},
	],
	"lion": [
		{"element": "sun", "trigger": "cast", "every": 1, "target": "ally", "count": 2, "effect": "fury", "power": 0.25, "duration": 5.0},
		{"element": "metal", "trigger": "hit", "every": 3, "target": "cluster", "count": 2, "effect": "sunder", "power": 0.3, "duration": 4.0},
	],
	"snow_leopard": [
		{"element": "ice", "trigger": "cast", "every": 1, "target": "far", "count": 1, "effect": "stun", "power": 0.0, "duration": 2.0},
		{"element": "shadow", "trigger": "timer", "every": 5, "target": "wounded", "count": 1, "effect": "physical", "power": 1.02, "duration": 0.0},
	],
	"tiger": [
		{"element": "lightning", "trigger": "cast", "every": 1, "target": "victim", "count": 1, "effect": "magic", "power": 1.55, "duration": 0.0},
		{"element": "fire", "trigger": "hit", "every": 2, "target": "victim", "count": 1, "effect": "burn", "power": 0.32, "duration": 3.0},
	],
	"black_cat": [
		{"element": "shadow", "trigger": "kill", "every": 1, "target": "wounded", "count": 1, "effect": "physical", "power": 0.92, "duration": 0.0},
		{"element": "wind", "trigger": "hit", "every": 4, "target": "self", "count": 1, "effect": "evade", "power": 0.35, "duration": 3.0},
	],
	"beagle": [
		{"element": "metal", "trigger": "hit", "every": 3, "target": "victim", "count": 1, "effect": "pierce", "power": 0.55, "duration": 0.0},
		{"element": "wind", "trigger": "start", "every": 1, "target": "ally", "count": 1, "effect": "swift", "power": 0.32, "duration": 7.0},
	],
	"shiba": [
		{"element": "fire", "trigger": "kill", "every": 1, "target": "self", "count": 1, "effect": "fury", "power": 0.4, "duration": 7.0},
		{"element": "nature", "trigger": "hit", "every": 4, "target": "self", "count": 1, "effect": "heal", "power": 0.08, "duration": 0.0},
	],
	"corgi": [
		{"element": "sun", "trigger": "start", "every": 1, "target": "ally", "count": 1, "effect": "shield", "power": 0.19, "duration": 10.0},
		{"element": "fire", "trigger": "hurt", "every": 2, "target": "victim", "count": 1, "effect": "burn", "power": 0.29, "duration": 2.0},
	],
	"fennec": [
		{"element": "moon", "trigger": "hit", "every": 4, "target": "far", "count": 1, "effect": "arcane", "power": 0.15, "duration": 0.0},
		{"element": "wind", "trigger": "timer", "every": 6, "target": "back", "count": 1, "effect": "cleanse", "power": 0.0, "duration": 3.0},
	],
	"wolf": [
		{"element": "ice", "trigger": "hit", "every": 4, "target": "victim", "count": 1, "effect": "stun", "power": 0.0, "duration": 1.2},
		{"element": "moon", "trigger": "hit", "every": 3, "target": "wounded", "count": 1, "effect": "physical", "power": 0.63, "duration": 0.0},
	],
	"arctic_fox": [
		{"element": "ice", "trigger": "cast", "every": 1, "target": "cluster", "count": 3, "effect": "stun", "power": 0.0, "duration": 1.0},
		{"element": "fire", "trigger": "cast", "every": 1, "target": "cluster", "count": 3, "effect": "burn_ap", "power": 0.07, "duration": 3.0},
	],
	"husky": [
		{"element": "wind", "trigger": "hit", "every": 3, "target": "self", "count": 1, "effect": "haste", "power": 0.28, "duration": 4.0},
		{"element": "ice", "trigger": "hit", "every": 3, "target": "victim", "count": 1, "effect": "frost", "power": 0.31, "duration": 4.0},
	],
	"duck": [
		{"element": "ice", "trigger": "cast", "every": 1, "target": "cluster", "count": 2, "effect": "frost", "power": 0.28, "duration": 4.0},
		{"element": "water", "trigger": "cast", "every": 1, "target": "cluster", "count": 3, "effect": "arcane", "power": 0.1, "duration": 0.0},
	],
	"penguin": [
		{"element": "shadow", "trigger": "hit", "every": 3, "target": "far", "count": 1, "effect": "weaken", "power": 0.29, "duration": 4.0},
		{"element": "ice", "trigger": "cast", "every": 1, "target": "victim", "count": 1, "effect": "arcane", "power": 0.39, "duration": 0.0},
	],
	"crow": [
		{"element": "poison", "trigger": "hit", "every": 3, "target": "splash", "count": 2, "effect": "poison", "power": 0.17, "duration": 3.0},
		{"element": "shadow", "trigger": "hit", "every": 3, "target": "victim", "count": 1, "effect": "weaken", "power": 0.2, "duration": 4.0},
	],
	"rooster": [
		{"element": "sun", "trigger": "start", "every": 1, "target": "ally", "count": 2, "effect": "haste", "power": 0.22, "duration": 6.0},
		{"element": "fire", "trigger": "cast", "every": 1, "target": "cluster", "count": 3, "effect": "burn", "power": 0.18, "duration": 3.0},
	],
	"owl": [
		{"element": "moon", "trigger": "timer", "every": 5, "target": "self", "count": 1, "effect": "mana", "power": 18.0, "duration": 0.0},
		{"element": "metal", "trigger": "cast", "every": 1, "target": "victim", "count": 1, "effect": "sunder", "power": 0.36, "duration": 5.0},
	],
	"parrot": [
		{"element": "wind", "trigger": "cast", "every": 1, "target": "cluster", "count": 2, "effect": "weaken", "power": 0.23, "duration": 5.0},
		{"element": "lightning", "trigger": "hit", "every": 4, "target": "far", "count": 1, "effect": "stun", "power": 0.0, "duration": 1.3},
	],
	"ostrich": [
		{"element": "earth", "trigger": "hit", "every": 4, "target": "near", "count": 2, "effect": "sunder", "power": 0.3, "duration": 5.0},
		{"element": "lightning", "trigger": "cast", "every": 1, "target": "near", "count": 1, "effect": "pierce", "power": 1.45, "duration": 0.0},
	],
	"red_crowned_crane": [
		{"element": "sun", "trigger": "heal", "every": 3, "target": "victim", "count": 1, "effect": "cleanse", "power": 0.0, "duration": 4.0},
		{"element": "nature", "trigger": "rescue", "every": 1, "target": "weak", "count": 3, "effect": "regen", "power": 0.04, "duration": 5.0},
	],
	"black_bear": [
		{"element": "earth", "trigger": "hurt", "every": 3, "target": "victim", "count": 1, "effect": "physical", "power": 0.91, "duration": 0.0},
		{"element": "fire", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "fury", "power": 0.6, "duration": 8.0},
	],
	"panda": [
		{"element": "nature", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "regen", "power": 0.05, "duration": 5.0},
		{"element": "metal", "trigger": "start", "every": 1, "target": "self", "count": 1, "effect": "guard", "power": 0.32, "duration": 7.0},
	],
	"brown_bear": [
		{"element": "nature", "trigger": "cast", "every": 1, "target": "friends", "count": 3, "effect": "regen", "power": 0.03, "duration": 4.0},
		{"element": "earth", "trigger": "hurt", "every": 4, "target": "cluster", "count": 2, "effect": "weaken", "power": 0.22, "duration": 3.0},
	],
	"polar_bear": [
		{"element": "ice", "trigger": "hurt", "every": 4, "target": "near", "count": 3, "effect": "frost", "power": 0.3, "duration": 3.0},
		{"element": "metal", "trigger": "cast", "every": 1, "target": "self", "count": 1, "effect": "guard", "power": 0.3, "duration": 5.0},
	],
	"mouse": [
		{"element": "poison", "trigger": "hit", "every": 1, "target": "victim", "count": 1, "effect": "poison", "power": 0.08, "duration": 3.0},
		{"element": "shadow", "trigger": "hit", "every": 4, "target": "far", "count": 1, "effect": "physical", "power": 0.89, "duration": 0.0},
	],
	"squirrel": [
		{"element": "wind", "trigger": "hit", "every": 4, "target": "splash", "count": 2, "effect": "physical", "power": 0.49, "duration": 0.0},
		{"element": "metal", "trigger": "hit", "every": 3, "target": "victim", "count": 1, "effect": "sunder", "power": 0.21, "duration": 4.0},
	],
	"chinchilla": [
		{"element": "earth", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "shield", "power": 0.26, "duration": 6.0},
		{"element": "moon", "trigger": "timer", "every": 7, "target": "weak", "count": 1, "effect": "cleanse", "power": 0.0, "duration": 3.0},
	],
	"capybara": [
		{"element": "water", "trigger": "heal", "every": 5, "target": "weak", "count": 1, "effect": "heal", "power": 0.08, "duration": 0.0},
		{"element": "nature", "trigger": "cast", "every": 1, "target": "weak", "count": 2, "effect": "guard", "power": 0.22, "duration": 4.0},
	],
	"beaver": [
		{"element": "metal", "trigger": "cast", "every": 1, "target": "ally", "count": 1, "effect": "guard", "power": 0.3, "duration": 5.0},
		{"element": "water", "trigger": "timer", "every": 6, "target": "friends", "count": 2, "effect": "cleanse", "power": 0.0, "duration": 3.0},
	],
	"rabbit": [
		{"element": "nature", "trigger": "timer", "every": 6, "target": "weak", "count": 1, "effect": "regen", "power": 0.03, "duration": 4.0},
		{"element": "moon", "trigger": "rescue", "every": 1, "target": "victim", "count": 1, "effect": "heal", "power": 0.23, "duration": 0.0},
	],
	"lop_rabbit": [
		{"element": "nature", "trigger": "hit", "every": 3, "target": "ally", "count": 1, "effect": "heal", "power": 0.09, "duration": 0.0},
		{"element": "metal", "trigger": "heal", "every": 3, "target": "weak", "count": 1, "effect": "shield", "power": 0.1, "duration": 4.0},
	],
	"goat": [
		{"element": "earth", "trigger": "hurt", "every": 4, "target": "victim", "count": 1, "effect": "stun", "power": 0.0, "duration": 1.0},
		{"element": "nature", "trigger": "hurt", "every": 3, "target": "victim", "count": 1, "effect": "wound", "power": 0.48, "duration": 4.0},
	],
	"zebra": [
		{"element": "wind", "trigger": "start", "every": 1, "target": "self", "count": 1, "effect": "swift", "power": 0.3, "duration": 7.0},
		{"element": "lightning", "trigger": "hit", "every": 3, "target": "splash", "count": 1, "effect": "magic", "power": 0.72, "duration": 0.0},
	],
	"pig": [
		{"element": "metal", "trigger": "start", "every": 1, "target": "friends", "count": 3, "effect": "shield", "power": 0.1, "duration": 7.0},
		{"element": "nature", "trigger": "timer", "every": 7, "target": "weak", "count": 2, "effect": "heal", "power": 0.06, "duration": 0.0},
	],
	"deer": [
		{"element": "nature", "trigger": "heal", "every": 4, "target": "weak", "count": 2, "effect": "regen", "power": 0.02, "duration": 4.0},
		{"element": "moon", "trigger": "rescue", "every": 1, "target": "weak", "count": 1, "effect": "shield", "power": 0.34, "duration": 6.0},
	],
	"alpaca": [
		{"element": "wind", "trigger": "hurt", "every": 3, "target": "victim", "count": 1, "effect": "slow", "power": 0.34, "duration": 4.0},
		{"element": "fire", "trigger": "timer", "every": 5, "target": "far", "count": 1, "effect": "burn_ap", "power": 0.09, "duration": 3.0},
	],
	"sheep": [
		{"element": "sun", "trigger": "start", "every": 1, "target": "friends", "count": 2, "effect": "guard", "power": 0.2, "duration": 7.0},
		{"element": "ice", "trigger": "hurt", "every": 3, "target": "cluster", "count": 2, "effect": "frost", "power": 0.2, "duration": 3.0},
	],
	"cow": [
		{"element": "water", "trigger": "cast", "every": 1, "target": "weak", "count": 2, "effect": "cleanse", "power": 0.0, "duration": 4.0},
		{"element": "nature", "trigger": "heal", "every": 4, "target": "victim", "count": 1, "effect": "guard", "power": 0.25, "duration": 4.0},
	],
	"rhino": [
		{"element": "earth", "trigger": "cast", "every": 1, "target": "near", "count": 3, "effect": "sunder", "power": 0.28, "duration": 5.0},
		{"element": "metal", "trigger": "hurt", "every": 4, "target": "self", "count": 1, "effect": "shield", "power": 0.12, "duration": 4.0},
	],
	"hippo": [
		{"element": "water", "trigger": "half", "every": 1, "target": "near", "count": 3, "effect": "magic", "power": 1.2, "duration": 0.0},
		{"element": "earth", "trigger": "hurt", "every": 5, "target": "self", "count": 1, "effect": "guard", "power": 0.32, "duration": 4.0},
	],
	"elephant": [
		{"element": "earth", "trigger": "cast", "every": 1, "target": "near", "count": 3, "effect": "stun", "power": 0.0, "duration": 1.8},
		{"element": "nature", "trigger": "cast", "every": 1, "target": "weak", "count": 3, "effect": "heal", "power": 0.14, "duration": 0.0},
	],
	"giraffe": [
		{"element": "lightning", "trigger": "cast", "every": 1, "target": "far", "count": 1, "effect": "magic", "power": 1.25, "duration": 0.0},
		{"element": "wind", "trigger": "start", "every": 1, "target": "self", "count": 1, "effect": "haste", "power": 0.46, "duration": 8.0},
	],
	"gorilla": [
		{"element": "metal", "trigger": "cast", "every": 1, "target": "cluster", "count": 2, "effect": "pierce", "power": 0.82, "duration": 0.0},
		{"element": "fire", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "haste", "power": 0.63, "duration": 8.0},
	],
	"macaque": [
		{"element": "nature", "trigger": "hit", "every": 4, "target": "self", "count": 1, "effect": "leech", "power": 0.3, "duration": 4.0},
		{"element": "lightning", "trigger": "hit", "every": 5, "target": "victim", "count": 1, "effect": "magic", "power": 1.08, "duration": 0.0},
	],
	"golden_monkey": [
		{"element": "sun", "trigger": "cast", "every": 1, "target": "ally", "count": 2, "effect": "haste", "power": 0.36, "duration": 5.0},
		{"element": "moon", "trigger": "timer", "every": 6, "target": "back", "count": 2, "effect": "shield", "power": 0.15, "duration": 5.0},
	],
	"turtle": [
		{"element": "earth", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "guard", "power": 0.42, "duration": 6.0},
		{"element": "water", "trigger": "hurt", "every": 4, "target": "weak", "count": 2, "effect": "shield", "power": 0.09, "duration": 4.0},
	],
	"frog": [
		{"element": "ice", "trigger": "cast", "every": 1, "target": "cluster", "count": 2, "effect": "slow", "power": 0.3, "duration": 4.0},
		{"element": "poison", "trigger": "hit", "every": 4, "target": "victim", "count": 1, "effect": "wound", "power": 0.43, "duration": 5.0},
	],
	"gecko": [
		{"element": "shadow", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "evade", "power": 0.43, "duration": 5.0},
		{"element": "nature", "trigger": "half", "every": 1, "target": "self", "count": 1, "effect": "heal", "power": 0.2, "duration": 0.0},
	],
	"crocodile": [
		{"element": "poison", "trigger": "cast", "every": 1, "target": "victim", "count": 1, "effect": "poison", "power": 0.21, "duration": 6.0},
		{"element": "moon", "trigger": "cast", "every": 1, "target": "self", "count": 1, "effect": "leech", "power": 0.4, "duration": 6.0},
	],
	"otter": [
		{"element": "water", "trigger": "half", "every": 1, "target": "ally", "count": 2, "effect": "shield", "power": 0.13, "duration": 5.0},
		{"element": "sun", "trigger": "start", "every": 1, "target": "ally", "count": 1, "effect": "fury", "power": 0.25, "duration": 8.0},
	],
	"crab": [
		{"element": "metal", "trigger": "cast", "every": 1, "target": "victim", "count": 1, "effect": "pierce", "power": 0.85, "duration": 0.0},
		{"element": "ice", "trigger": "hurt", "every": 3, "target": "victim", "count": 1, "effect": "frost", "power": 0.3, "duration": 4.0},
	],
	"seal": [
		{"element": "water", "trigger": "hit", "every": 3, "target": "splash", "count": 2, "effect": "arcane", "power": 0.08, "duration": 0.0},
		{"element": "ice", "trigger": "cast", "every": 1, "target": "far", "count": 2, "effect": "frost", "power": 0.26, "duration": 4.0},
	],
	"dolphin": [
		{"element": "wind", "trigger": "cast", "every": 1, "target": "weak", "count": 2, "effect": "swift", "power": 0.24, "duration": 5.0},
		{"element": "moon", "trigger": "rescue", "every": 1, "target": "weak", "count": 2, "effect": "heal", "power": 0.18, "duration": 0.0},
	],
	"manatee": [
		{"element": "earth", "trigger": "rescue", "every": 1, "target": "weak", "count": 2, "effect": "guard", "power": 0.33, "duration": 5.0},
		{"element": "nature", "trigger": "heal", "every": 3, "target": "victim", "count": 1, "effect": "regen", "power": 0.04, "duration": 4.0},
	],
	"orca": [
		{"element": "shadow", "trigger": "cast", "every": 1, "target": "wounded", "count": 1, "effect": "arcane", "power": 1.14, "duration": 0.0},
		{"element": "water", "trigger": "hit", "every": 4, "target": "cluster", "count": 3, "effect": "weaken", "power": 0.24, "duration": 3.0},
	],
	"blue_whale": [
		{"element": "moon", "trigger": "cast", "every": 1, "target": "far", "count": 3, "effect": "arcane", "power": 0.58, "duration": 0.0},
		{"element": "ice", "trigger": "timer", "every": 7, "target": "near", "count": 4, "effect": "frost", "power": 0.32, "duration": 4.0},
	],
	"red_panda": [
		{"element": "wind", "trigger": "hit", "every": 4, "target": "self", "count": 1, "effect": "swift", "power": 0.24, "duration": 4.0},
		{"element": "fire", "trigger": "hurt", "every": 3, "target": "victim", "count": 1, "effect": "magic", "power": 0.84, "duration": 0.0},
	],
	"raccoon": [
		{"element": "shadow", "trigger": "hit", "every": 4, "target": "self", "count": 1, "effect": "mana", "power": 20.0, "duration": 0.0},
		{"element": "lightning", "trigger": "cast", "every": 1, "target": "splash", "count": 2, "effect": "magic", "power": 0.64, "duration": 0.0},
	],
	"sloth": [
		{"element": "nature", "trigger": "hurt", "every": 4, "target": "self", "count": 1, "effect": "heal", "power": 0.08, "duration": 0.0},
		{"element": "metal", "trigger": "timer", "every": 6, "target": "ally", "count": 1, "effect": "shield", "power": 0.14, "duration": 5.0},
	],
	"koala": [
		{"element": "nature", "trigger": "cast", "every": 1, "target": "self", "count": 1, "effect": "regen", "power": 0.04, "duration": 4.0},
		{"element": "moon", "trigger": "cast", "every": 1, "target": "near", "count": 1, "effect": "weaken", "power": 0.3, "duration": 5.0},
	],
	"kangaroo": [
		{"element": "sun", "trigger": "rescue", "every": 1, "target": "weak", "count": 2, "effect": "cleanse", "power": 0.0, "duration": 7.0},
		{"element": "earth", "trigger": "timer", "every": 7, "target": "weak", "count": 1, "effect": "shield", "power": 0.22, "duration": 5.0},
	],
	"hedgehog": [
		{"element": "metal", "trigger": "hurt", "every": 3, "target": "victim", "count": 1, "effect": "pierce", "power": 0.72, "duration": 0.0},
		{"element": "poison", "trigger": "hurt", "every": 2, "target": "victim", "count": 1, "effect": "poison", "power": 0.13, "duration": 3.0},
	],
	"meerkat": [
		{"element": "earth", "trigger": "hit", "every": 4, "target": "far", "count": 1, "effect": "sunder", "power": 0.26, "duration": 4.0},
		{"element": "sun", "trigger": "timer", "every": 5, "target": "wounded", "count": 1, "effect": "arcane", "power": 0.17, "duration": 0.0},
	],
}

static func effects_for(id: String, branch: int) -> Dictionary:
	if branch < 0 or branch > 1 or not ROUTES.has(id):
		return {}
	var data: Dictionary = ROUTES[id][branch].duplicate()
	data["name"] = TEXT.branch_name(id, branch)
	return data

static func branches(id: String) -> Array:
	if not ROUTES.has(id):
		return []
	var result := []
	for branch in 2:
		var data := effects_for(id, branch)
		data["description"] = TEXT.describe(data)
		result.append(data)
	return result
