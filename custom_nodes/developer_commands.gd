extends RefCounted
## Fixed commands only: never evaluates expressions, scripts, paths or node names.

const LIMIT := 1_000_000
const SPEED_OPTIONS: Array[String] = ["1", "1.5", "2"]
const HERO = preload("res://custom_nodes/hero_progression.gd")
const PROFILES = preload("res://custom_nodes/save_profiles.gd")
const COLLECTION = preload("res://custom_nodes/animal_collection.gd")
const DIFFICULTY = preload("res://custom_nodes/difficulty_progress.gd")
const ENEMIES = preload("res://data/enemies/enemy_catalog.gd")
const DISCOVERY = preload("res://custom_nodes/enemy_discovery.gd")
const MORALE = preload("res://custom_nodes/morale_rules.gd")
const ATTRIBUTES: Array[String] = ["gold", "xp", "morale", "hp", "max_hp", "level", "free_rerolls"]
const COMMANDS: Array[String] = ["help", "stats", "get", "set", "add", "add_coins", "unlock_all", "speed", "heal", "save", "clear", "close"]
const ALIASES := {"money": "gold", "exp": "xp", "experience": "xp", "morale": "hp", "health": "hp", "maxhp": "max_hp", "max_health": "max_hp", "lvl": "level", "rerolls": "free_rerolls"}
const LABELS := {"gold": "金币", "xp": "经验", "hp": "士气", "max_hp": "士气上限", "level": "等级", "free_rerolls": "免费刷新"}
const HELP := {
	"help": "help [命令]：查看命令用法。",
	"stats": "stats：查看当前远征的金币、经验、士气、等级和免费刷新。",
	"get": "get <属性>：查看一个属性，例如 get gold。",
	"set": "set <属性> <整数>：设置属性，例如 set gold 100。",
	"add": "add <属性> <正负整数>：增减属性，例如 add xp 8 或 add gold -10。",
	"add_coins": "add_coins <正整数>：给当前档案增加远征币，例如 add_coins 1000；单次最多1000000，自动保存。",
	"unlock_all": "unlock_all：当前档案解锁全部动物（每种至少1张）、全部领队、N0–N5 和全部敌人图鉴，自动保存；请先领取待选伙伴。",
	"heal": "heal：将当前士气恢复至7格。",
	"speed": "speed [1|1.5|2] 在战斗外设置并保存战斗倍速。1 为正常，1.5 为快速，2 仅用于调试。",
	"save": "save：立即保存当前远征。",
	"clear": "clear：清空控制台记录。",
	"close": "close：关闭控制台。",
}

static func execute(line: String, context: Node) -> Dictionary:
	if line.length() > 256:
		return _result(false, "命令过长，请使用单行命令。")
	for index in line.length():
		var code := line.unicode_at(index)
		if code < 32 and code != 9 or code == 127:
			return _result(false, "只支持单行命令，不能包含控制字符。")
	var tokens := line.strip_edges().replace("\t", " ").to_lower().split(" ", false)
	if tokens.is_empty():
		return _result(false, "请输入命令；输入 help 查看用法。")
	var command: String = tokens[0]
	if command not in COMMANDS:
		return _result(false, "未知命令：%s。输入 help 查看用法。" % command)
	var count := 2 if command in ["get", "add_coins"] else 3 if command in ["set", "add"] else 1
	if command == "help":
		if tokens.size() > 2:
			return _result(false, HELP.help)
		if tokens.size() == 2:
			return _result(HELP.has(tokens[1]), HELP.get(tokens[1], "未知帮助主题；输入 help 查看全部命令。"))
		return _result(true, "\n".join(HELP.values()) + "\n属性：gold、xp、morale（或hp）、max_hp（只读）、level、free_rerolls。\n经验沿当前升级曲线结算；设置等级会清空当前经验。\n士气范围为0到7格，0格会结束远征；其他数值上限为1000000。")
	if command == "speed":
		if tokens.size() == 1:
			return _result(true, GameLocale.format("已保存的战斗速度为 ×%s。", [GameSettings.get_battle_speed()]))
		if tokens.size() != 2 or tokens[1] not in SPEED_OPTIONS:
			return _result(false, HELP.speed)
		var error := GameSettings.set_battle_speed(float(tokens[1]))
		if error == ERR_BUSY:
			return _result(false, "战斗中无法调整")
		if error != OK:
			return _result(false, "倍速保存失败（%s），未做修改。" % error_string(error))
		return _result(true, GameLocale.format("已保存的战斗速度为 ×%s。", [GameSettings.get_battle_speed()]))
	if tokens.size() != count:
		return _result(false, HELP[command])
	if command in ["clear", "close"]:
		return {"ok": true, "text": "", "action": command}
	if command in ["add_coins", "unlock_all"]:
		return _profile_command(command, tokens)
	if not _is_run(context):
		return _result(command == "stats", "当前没有进行中的远征。请先从主菜单开始游戏或继续存档。")
	var run := context as Run
	if command == "stats":
		return _result(true, _stats())
	var attribute := ""
	if command in ["get", "set", "add"]:
		attribute = str(ALIASES.get(tokens[1], tokens[1]))
		if attribute not in ATTRIBUTES:
			return _result(false, "未知属性：%s。可用属性：gold、xp、morale、hp、max_hp（只读）、level、free_rerolls。" % tokens[1])
	if command == "get":
		return _result(true, "%s（%s）= %d" % [LABELS[attribute], attribute, PlayerStats.get(attribute)])
	if attribute == "max_hp":
		return _result(false, "士气上限固定为7格，max_hp是只读属性；未做修改。")
	var blocked := _mutation_error(run)
	if not blocked.is_empty():
		return _result(false, blocked)
	if command == "save":
		return _saved(run._checkpoint_now(), "保存成功。", false)
	if command == "heal":
		PlayerStats.hp = PlayerStats.max_hp
		return _saved(run._checkpoint_now(), "士气已恢复至 %d / %d 格。" % [PlayerStats.hp, PlayerStats.max_hp])
	var number := _integer(tokens[2])
	if not number.ok:
		return number
	var value: int = number.value
	if command == "add":
		value += int(PlayerStats.get(attribute))
	var minimum := 1 if attribute == "level" else 0
	var maximum: int = PlayerStats.MAX_LEVEL if attribute == "level" else MORALE.MAXIMUM if attribute == "hp" else LIMIT
	if value < minimum or value > maximum:
		return _result(false, "%s必须在 %d 到 %d 之间；未做修改。" % [LABELS[attribute], minimum, maximum])
	match attribute:
		"level":
			PlayerStats.xp = 0
			PlayerStats.level = value
		"free_rerolls":
			PlayerStats.free_rerolls = value
			PlayerStats.recruit_changed.emit()
		_:
			PlayerStats.set(attribute, value)
	if attribute == "hp" and value == 0:
		var error := run.complete_console_health_change()
		if error != OK:
			return _result(false, "士气已归零，但结算保存失败（%s）。请在结算页重试保存结算。" % error_string(error))
		return _result(true, "士气已归零，远征已结束。")
	var message := "%s已更新为 %d。" % [LABELS[attribute], PlayerStats.get(attribute)]
	if attribute in ["xp", "level"]:
		message = "等级 %d，当前经验 %d。" % [PlayerStats.level, PlayerStats.xp]
	return _saved(run._checkpoint_now(), message)

static func _profile_command(command: String, tokens: PackedStringArray) -> Dictionary:
	var amount := 0
	if command == "add_coins":
		var number := _integer(tokens[1])
		if not number.ok: return number
		amount = int(number.value)
		if amount <= 0: return _result(false, "增加的远征币必须在 1 到 1000000 之间；未做修改。")
	var error := PROFILES.ensure_migrated()
	if error != OK: return _profile_save_error(error)
	var slot := PROFILES.selected()
	if not PROFILES.has_profile(slot):
		return _result(false, "请先创建或选择一个档案，再使用档案命令。")
	var config := HERO._read()
	error = config.get_meta("storage_error", OK)
	if error != OK: return _profile_save_error(error)
	var profile_name := PROFILES.profile_name(slot)
	if command == "add_coins":
		var coins: int = config.get_value("collection", "coins", 0)
		if coins > 0x7fffffffffffffff - amount:
			return _result(false, "远征币余额过大，无法继续增加；未做修改。")
		config.set_value("collection", "coins", coins + amount)
		error = HERO._save(config)
		if error != OK: return _profile_save_error(error)
		return {"ok": true, "profile_changed": true, "text": "档案「%s」增加 %d 远征币，现有 %d，已保存。" % [profile_name, amount, coins + amount]}
	if not config.get_value("collection", "pending", {}).is_empty():
		return _result(false, "请先领取待选伙伴，再执行全解锁；未做修改。")
	# Stage difficulty before committing animals, so a bad path cannot cause a
	# misleading partial success. Never synthesize victory/settlement receipts.
	var difficulty := ConfigFile.new()
	var difficulty_path := DIFFICULTY.profile_path
	error = difficulty.load(difficulty_path)
	if error != OK and error != ERR_FILE_NOT_FOUND: return _profile_save_error(error)
	difficulty.set_value("difficulty", "unlocked", 5)
	error = difficulty.save(difficulty_path + ".pending")
	if error != OK: return _profile_save_error(error)
	var ids := COLLECTION._all_ids()
	var copies: Dictionary = config.get_value("collection", "copies", {}).duplicate(true)
	for id: String in ids: copies[id] = maxi(1, int(copies.get(id, 0)))
	config.set_value("collection", "copies", copies)
	config.set_value("collection", "unlocked_ids", ids)
	config.set_value("onboarding", "unlocked_heroes", HERO.HERO_IDS.duplicate())
	error = HERO._save(config)
	if error != OK:
		DirAccess.remove_absolute(difficulty_path + ".pending")
		return _profile_save_error(error)
	error = DirAccess.rename_absolute(difficulty_path + ".pending", difficulty_path)
	if error != OK:
		return {"ok": false, "profile_changed": true, "text": "动物和领队已保存，但难度保存失败（%s）。请重试 unlock_all。" % error_string(error)}
	var enemy_ids: Array[String] = []
	for chapter in ENEMIES.BIOMES.size():
		# Include every difficulty tier, independently of current encounter pools.
		enemy_ids.append_array(ENEMIES.ids_for_chapter(chapter))
	error = DISCOVERY.record_ids(enemy_ids)
	if error != OK:
		return {"ok": false, "profile_changed": true, "text": "动物、领队和难度已保存，但敌人图鉴保存失败（%s）。请重试 unlock_all。" % error_string(error)}
	return {"ok": true, "profile_changed": true, "text": "档案「%s」已解锁全部 %d 种动物、%d 位领队、N0–N5 和 %d 种敌人图鉴；每种动物至少1张，已保存。" % [profile_name, ids.size(), HERO.HERO_IDS.size(), enemy_ids.size()]}

static func _profile_save_error(error: Error) -> Dictionary:
	return _result(false, "档案读写失败（%s），未做修改。请修复后重试原命令。" % error_string(error))

static func suggestions(prefix: String) -> Array[String]:
	var result: Array[String] = []
	if prefix.length() > 256 or prefix.contains("\n") or prefix.contains("\r"):
		return result
	var normalized := prefix.to_lower().replace("\t", " ").strip_edges(true, false)
	var tokens := normalized.split(" ", false)
	if tokens.size() <= 1 and not normalized.ends_with(" "):
		for command in COMMANDS:
			if command.begins_with(normalized): result.append(command)
		return result
	if tokens.is_empty() or tokens.size() > 2:
		return result
	var command: String = tokens[0]
	var partial: String = tokens[1] if tokens.size() > 1 else ""
	if tokens.size() == 2 and normalized.ends_with(" "): return result
	var options: Array[String] = COMMANDS if command == "help" else ATTRIBUTES if command in ["get", "set", "add"] else SPEED_OPTIONS if command == "speed" else []
	for option in options:
		if option == "max_hp" and command in ["set", "add"]: continue
		if option.begins_with(partial): result.append(command + " " + option)
	return result

static func _integer(token: String) -> Dictionary:
	var digits := token.substr(1) if token.begins_with("+") or token.begins_with("-") else token
	if digits.is_empty() or digits.length() > 7:
		return _result(false, "数值必须是整数，最多 7 位数字，绝对值不能超过 1000000。")
	for index in digits.length():
		if digits.unicode_at(index) < 48 or digits.unicode_at(index) > 57:
			return _result(false, "数值必须是整数，最多 7 位数字，绝对值不能超过 1000000。")
	var value := token.to_int()
	if absi(value) > LIMIT:
		return _result(false, "数值必须是整数，最多 7 位数字，绝对值不能超过 1000000。")
	return {"ok": true, "value": value}

static func _is_run(context: Node) -> bool:
	return is_instance_valid(context) and context is Run and context.is_inside_tree() and context.is_node_ready() and not context.is_queued_for_deletion() and context.save_data != null

static func _mutation_error(run: Run) -> String:
	if run._finished or PlayerStats.run_finished:
		return "远征已经结束，不能修改属性或重新保存。"
	if run._restoring or run._changing_chapter or run._saving:
		return "正在载入、切换章节或保存，请稍后重试。"
	if PlayerStats.hp <= 0:
		return "士气已经耗尽，不能修改属性或重新保存。"
	return ""

static func _stats() -> String:
	return "金币 %d\n等级 %d\n经验 %d\n士气 %d / %d 格\n免费刷新 %d" % [PlayerStats.gold, PlayerStats.level, PlayerStats.xp, PlayerStats.hp, PlayerStats.max_hp, PlayerStats.free_rerolls]

static func _saved(error: Error, message: String, changed := true) -> Dictionary:
	if error != OK:
		return _result(false, ("修改已生效，但保存失败（%s）。请重试 save。" if changed else "保存失败（%s）。请重试 save。") % error_string(error))
	return _result(true, message)

static func _result(ok: bool, text: String) -> Dictionary:
	return {"ok": ok, "text": text}
