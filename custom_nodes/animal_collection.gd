extends RefCounted
## Search grants and exchange share one atomic wallet/collection profile file.
const HERO = preload("res://custom_nodes/hero_progression.gd")
const SPECIES = preload("res://data/roster/animal_species.gd")
const SEARCH_COUNT := 5
const PRICE_PER_ANIMAL := 60

static func status() -> Dictionary:
	var config := HERO._read()
	return {"coins": maxi(0, int(config.get_value("collection", "coins", 0))),
		"free_searches": int(config.get_value("collection", "free_searches", 0)),
		"copies": config.get_value("collection", "copies", {}).duplicate(true),
		"pending": config.get_value("collection", "pending", {}).duplicate(true),
		"unlocked_count": HERO._shared_ids(config).size(), "error": config.get_meta("storage_error", OK)}

static func _all_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(HERO.STARTER_IDS)
	ids.append_array(HERO.COLLECTION_IDS)
	var unique: Array[String] = []
	for id: String in ids:
		if id not in unique: unique.append(id)
	return unique

static func _pool(config: ConfigFile, mode: String, species := "") -> Array[String]:
	var result: Array[String] = []
	# New/owned pools remain readable to claim already-paid legacy choices.
	if mode not in ["search", "new", "owned"]: return result
	var copies: Dictionary = config.get_value("collection", "copies", {})
	for id: String in _all_ids():
		var count := int(copies.get(id, 0))
		if mode == "search" and count >= HERO.MAX_COPIES: continue
		if (mode == "new" and count > 0) or (mode == "owned" and (count <= 0 or count >= HERO.MAX_COPIES)): continue
		if not species.is_empty() and SPECIES.get_species_for(id).get("id", "") != species: continue
		result.append(id)
	return result

static func eligible_ids(mode: String, species := "") -> Array[String]:
	return _pool(HERO._read(), mode, species)

static func search_quote(species := "") -> Dictionary:
	return _search_quote(HERO._read(), species)

static func _search_quote(config: ConfigFile, species := "") -> Dictionary:
	var count := mini(SEARCH_COUNT, _pool(config, "search", species).size())
	var free: bool = count > 0 and int(config.get_value("collection", "free_searches", 0)) > 0 \
		and config.get_meta("storage_error", OK) == OK and config.get_value("collection", "pending", {}).is_empty()
	return {"count": count, "price": 0 if free else count * PRICE_PER_ANIMAL, "free": free}

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}

static func _commit(config: ConfigFile) -> Dictionary:
	var error := HERO._save(config)
	return {"ok": true} if error == OK else _failure("保存失败，请重试。")

static func begin_draw(mode: String, species := "") -> Dictionary:
	var config := HERO._read()
	if config.get_meta("storage_error", OK) != OK: return _failure("档案读取失败，请重试。")
	var pending: Dictionary = config.get_value("collection", "pending", {})
	if not pending.is_empty(): return _failure("请先领取待选伙伴。")
	if mode != "search": return _failure("请选择搜寻动物。")
	var pool := _pool(config, mode, species)
	if pool.is_empty(): return _failure("全部动物已收藏满。")
	var coins := int(config.get_value("collection", "coins", 0))
	var quote := _search_quote(config, species)
	var price: int = quote.price
	if coins < price: return _failure("远征币不足。")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var offers: Array[String] = []
	var owned := HERO._shared_ids(config)
	# A new profile's gift always unlocks a new animal when this pool has one.
	if quote.free:
		var new_animals := pool.filter(func(id): return id not in owned)
		if not new_animals.is_empty():
			var id: String = new_animals[rng.randi_range(0, new_animals.size() - 1)]
			offers.append(id)
			pool.erase(id)
	while offers.size() < SEARCH_COUNT and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		offers.append(pool[index])
		pool.remove_at(index)
	config.set_value("collection", "coins", coins - price)
	if quote.free:
		config.set_value("collection", "free_searches", int(config.get_value("collection", "free_searches", 0)) - 1)
	for id: String in offers: _add_copy(config, id)
	var result := _commit(config)
	if result.ok:
		result["animals"] = offers
		result["new_animals"] = offers.filter(func(id): return id not in owned)
		result["price"] = price
		result["free"] = quote.free
	return result

static func _add_copy(config: ConfigFile, id: String) -> void:
	var copies: Dictionary = config.get_value("collection", "copies", {}).duplicate(true)
	copies[id] = int(copies.get(id, 0)) + 1
	config.set_value("collection", "copies", copies)
	var owned := HERO._shared_ids(config)
	if id not in owned: owned.append(id)
	config.set_value("collection", "unlocked_ids", owned)

static func claim(token: String, id: String) -> Dictionary:
	var config := HERO._read()
	var pending: Dictionary = config.get_value("collection", "pending", {})
	if pending.is_empty() or pending.get("token", "") != token or id not in pending.get("offers", []): return _failure("该选择已失效，请重新打开。")
	if id not in _pool(config, str(pending.mode)): return _failure("该选择已失效，请重新打开。")
	_add_copy(config, id)
	config.set_value("collection", "pending", {})
	return _commit(config)

static func exchange_price(_id: String) -> int:
	return PRICE_PER_ANIMAL

static func exchange(id: String) -> Dictionary:
	var config := HERO._read()
	if config.get_meta("storage_error", OK) != OK: return _failure("档案读取失败，请重试。")
	if id not in _all_ids(): return _failure("没有符合条件的伙伴。")
	if not config.get_value("collection", "pending", {}).is_empty(): return _failure("请先领取待选伙伴。")
	var copies := int(config.get_value("collection", "copies", {}).get(id, 0))
	if copies <= 0: return _failure("只能兑换已拥有的动物，请先搜寻解锁。")
	if copies >= HERO.MAX_COPIES: return _failure("该伙伴已达到收藏上限。")
	var price := PRICE_PER_ANIMAL
	var coins := int(config.get_value("collection", "coins", 0))
	if coins < price: return _failure("远征币不足。")
	config.set_value("collection", "coins", coins - price)
	_add_copy(config, id)
	return _commit(config)
