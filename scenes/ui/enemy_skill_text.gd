extends RefCounted
## Concise player-facing effects, derived from the actual combat parameters.
const RULES := preload("res://data/enemies/enemy_counter_rules.gd")
const MENDING := preload("res://scenes/_abilities/goblin_mending.gd")

static func description(stats: UnitStats) -> String:
	if not stats or stats.team != UnitStats.Team.ENEMY: return ""
	if stats.name.ends_with("（幽体）"): return GameLocale.text("幽体：仅普攻，存活14秒；不可再次复活，无掉落。")
	var lines: Array[String] = []
	var native := _native_skill(stats)
	if not native.is_empty(): lines.append(GameLocale.text(native))
	var counter := format_mechanisms(RULES.for_stats(stats))
	if not counter.is_empty(): lines.append(counter)
	if stats.counter_skills_enabled:
		var room := _room_support(stats.get_unit_id())
		if not room.is_empty(): lines.append(GameLocale.text(room))
	if lines.is_empty(): lines.append(GameLocale.text("普通攻击：无额外机制。"))
	return "\n".join(lines)

static func _native_skill(stats: UnitStats) -> String:
	if not stats.ability: return ""
	if stats.ability.resource_path == "res://scenes/_abilities/goblin_mending.tscn":
		return "疗愈：满%d法力施法，%s秒后为范围内生命比例最低的友军回复%s最大生命，可选自己。" % [stats.max_mana, _n(MENDING.HEAL_TIME), _pct(MENDING.HEAL_RATIO)]
	return "主动技能：满%d法力自动施放。" % stats.max_mana

static func format_mechanisms(rules: Dictionary) -> String:
	var lines: Array[String] = []
	if rules.has("boss"):
		var boss := _boss_description(str(rules.boss))
		if not boss.is_empty(): lines.append(boss)
	if rules.has("reflect"):
		var text := "反伤：返还%s实际生命伤害，单次最多%d点真实伤害；护盾吸收不触发。" % [_pct(rules.reflect), int(rules.get("reflect_cap",18))]
		lines.append(GameLocale.text(text))
		if rules.has("ranged_reflect_multiplier"):
			lines[-1] += _space() + GameLocale.format("远程反伤为近战的%s。", _pct(rules.ranged_reflect_multiplier))
	if rules.has("revive"): lines.append("回魂：将1名阵亡的非首领友军唤回为幽体，保留%s生命、50%%攻击，仅普攻，存活14秒。幽体不可再复活。（冷却%s秒）" % [_pct(rules.revive),_n(rules.get("soul_cooldown",12.0))])
	if rules.has("reanimate"): lines.append("役魂：将1名阵亡动物的影子变为敌方幽体，保留%s生命、50%%攻击，仅普攻，存活14秒。不改变原动物。（冷却%s秒）" % [_pct(rules.reanimate),_n(rules.get("soul_cooldown",12.0))])
	if rules.has("death_burst"): lines.append("余爆：阵亡1秒后爆炸，对附近动物造成%s攻击的魔法伤害。" % _pct(rules.death_burst))
	for action: Dictionary in rules.get("actions",[]):
		var text := _action_description(action)
		if not text.is_empty(): lines.append(text)
	if rules.has("summon"): lines.append(_summon_description(rules.summon))
	return "\n".join(lines.map(GameLocale.text))

static func _action_description(action: Dictionary) -> String:
	var power := float(action.get("power",0.0))
	var text := ""
	match str(action.get("kind","")):
		"seal": text = "封印：使最高星动物停止行动%s秒；同星优先高费。" % _n(power)
		"blink": text = "闪现：瞬移至最远动物身旁。"
		"mend": text = "疗愈：受伤后回复自身%s最大生命。" % _pct(power) if str(action.get("target",""))=="self" else "疗愈：为生命比例最低的受伤友军回复%s最大生命，可选自己。" % _pct(power)
		"ward": text = "护盾：为生命比例最低的最多%d名%s友军提供%s最大生命的护盾%s秒。" % [int(action.get("recipients",2)),"受伤" if action.get("injured_only",false) else "",_pct(power),_n(action.get("duration",5.0))]
		"rally": text = "分组号令：交替指挥最多%d名近战或远程友军。近战连击两次，每次65%%攻击；远程齐射一次，85%%攻击。额外攻击不回蓝，发令可打断。" % int(action.get("recipients",2))
		"slow": text = "迟缓：最近动物攻速降低%s，持续%s秒，可净化。" % [_pct(power),_n(action.get("duration",4.0))]
		"sunder": text = "破甲：最近动物护甲降低%s，持续%s秒，可净化。" % [_pct(power),_n(action.get("duration",5.0))]
		"blight": text = "枯萎：当前生命最高的动物受到治疗降低%s，持续%s秒，可净化。" % [_pct(power),_n(action.get("duration",6.0))]
		"volley":
			if action.has("wing"):
				text = GameLocale.format("两翼轰击 · 首轮锁定后排初始位置，之后瞄准最近动物。落点周围1.5格内造成攻击力%s的魔法伤害。", _pct(power))
			else:
				text = "轰击：锁定最近动物的位置，造成周围%s攻击的魔法伤害；不追踪移动。" % _pct(power)
		"drain":
			if action.get("target", "") == "rear":
				text = "汲取：优先锁定最远的远程伙伴，造成%s攻击的魔法伤害。相邻近战可代受，伤害减半。按实际伤害回血。" % _pct(power)
			else:
				text = "汲取：对最近动物造成%s攻击的魔法伤害，按实际生命伤害等量回血。" % _pct(power)
		"pull": text = "拉取：近身无动物时，钩中前方第一只动物并拉近，造成%s攻击的物理伤害；前排可挡钩。" % _pct(power)
		"siphon": text = "蚀能：优先攻击有法力的动物，造成%s攻击的魔法伤害，并按实际生命伤害吸取法力，最多%d点。" % [_pct(power),int(action.get("mana_cap",18))]
		"soul_link": text = "护魂挽歌：引导%s秒，为生命上限最高的其他友军分担%s生命伤害；控制或任一方阵亡断链。" % [_n(action.get("duration",5.0)),_pct(power)]
		"damage_boost": text = "催魂战鼓：引导%s秒，使生命上限最高的其他友军普攻和技能伤害提高%s；控制或任一方阵亡时结束。" % [_n(action.get("duration",5.0)),_pct(power)]
	if text.is_empty(): return ""
	# Translate each independent template before joining its cooldown.
	return GameLocale.text(text).replace("  ", " ") + _space() + GameLocale.text(_schedule(action)).strip_edges()

static func _space() -> String:
	return " " if GameLocale.uses_wide_layout() else ""

static func _schedule(action: Dictionary) -> String:
	return "（冷却%s秒）" % _n(action.get("interval",12.0))

static func _summon_description(summon: Dictionary) -> String:
	var trigger := "冷却%s秒" % _n(summon.get("interval",18.0))
	return "召唤：%s，召出%d只随从（生命%d／攻击%d），仅普攻；最多在场%d只。主人阵亡时消失，无掉落。" % [trigger,(summon.get("ids",[]) as Array).size(),int(summon.get("health",0)),int(summon.get("attack",0)),int(summon.get("active_cap",2))]

static func _room_support(id: String) -> String:
	match id:
		"goblin_raider": return "林王房：按通缉令追击指定动物。"
		"goblin_herbalist": return "林王房：仅治疗国王，每次回复%s最大生命；国王阵亡后停止。" % _pct(RULES.boss_params("goblin_king").heal)
		"scarab_guard": return "法老房：随日月圣甲交替减少%s物理或魔法伤害。" % _pct(RULES.boss_params("scarab_pharaoh").protection)
		"mummy","mummy_archer": return "祭司房：阵亡后复苏为%s生命、%s攻击的沙躯，仅普攻；沙躯不再复苏，祭司阵亡时消失。" % [_pct(RULES.boss_params("sand_priest").sand_health),_pct(RULES.boss_params("sand_priest").sand_attack)]
	return ""

static func _boss_description(id: String) -> String:
	var p: Dictionary = RULES.boss_params(id)
	if p.is_empty(): return ""
	var lines: Array[String] = []
	match id:
		"skull_boss":
			lines.append("白骨王权：每名盾尸提供%s减伤；两名盾尸阵亡后，破冠停顿%s秒，随后加快重击。" % [_pct(p.guard_reduction),_n(p.crown_break)])
			lines.append("王杖重击：轰击锁定落点，内圈造成%s、外圈%s攻击的物理伤害。" % [_pct(p.inner_power),_pct(p.outer_power)])
			lines.append(GameLocale.text(_boss_timing(p)) + _space() + GameLocale.format("孤王冷却%s秒。", _n(p.alone_interval)))
		"briar_matriarch":
			lines.append("荆棘花圃：开局%d枚花苞，每枚%d生命；可提前击破，母株阵亡时全部清除。" % [int(p.buds),int(p.bud_health)])
			lines.append("孢子盛放：花苞%s秒成熟，对全体造成%s攻击的魔法伤害后枯萎。" % [_n(p.mature),_pct(p.spore_power)])
			lines.append("培育：花苞清空后再生。（冷却%s秒，N0基础）" % _n(p.interval))
		"goblin_king":
			lines.append("通缉令：锁定累计伤害最高的动物，指挥两名斥候追击%s秒；后撤与喘息时冷却照常计时。" % _n(p.wanted_duration))
			lines.append("胆小的大王：被近身时边后撤边普攻，后撤期间免疫控制但仍会受伤；随后停攻喘息%s秒。（冷却%s秒）" % [_n(p.retreat_rest),_n(p.retreat_interval)])
			lines.append("巫医：仅治疗国王，每次回复%s最大生命。" % _pct(p.heal))
			lines.append(_boss_timing(p,"通缉结束后"))
		"sand_priest":
			lines.append("沙棺封葬：随机困住1～3只动物；生命低于%s增加到2只、不高于%s增加到3只，至少留1只可行动。" % [_pct(p.high_health),_pct(p.low_health)])
			lines.append("营救：沙棺%d生命、持续%s秒，每秒造成被困者%s最大生命的魔法伤害。队友自动营救，击破或到期释放；祭司阵亡时全体获救。" % [int(p.coffin_health),_n(p.coffin_duration),_pct(p.coffin_tick)])
			lines.append("黄沙归葬：引导%s秒后，将阵亡护卫唤回为%s生命、%s攻击的沙躯。可打断，沙躯不再复苏。" % [_n(p.rebirth_warning),_pct(p.sand_health),_pct(p.sand_attack)])
			lines.append(_boss_timing(p,"沙棺全部解除后"))
		"dune_devourer":
			lines.append("吞沙引潮：蓄力%s秒并吸引前方动物；期间损失%s最大生命即失衡，取消喷吐。" % [_n(p.charge),_pct(p.imbalance_ratio)])
			lines.append("喷沙怒潮：造成%s攻击的物理伤害并击退；随后暴露%s秒，失衡时延长至%s秒。暴露期间停攻、受伤提高%s。" % [_pct(p.spit_power),_n(p.exposed),_n(p.interrupted_exposed),_pct(p.vulnerability)])
			lines.append(_boss_timing(p,"暴露结束后"))
		"scarab_pharaoh":
			lines.append("日月圣甲：从日相开始交替切换；自身与卫士减伤%s，日相防物理、月相防魔法。" % _pct(p.protection))
			lines.append("王陵裁决：朝最远动物方向发出贯穿直线，造成%s攻击伤害；日为物理，月为魔法。" % _pct(p.power))
			lines.append(_boss_timing(p))
		"plague_king":
			lines.append("疫种播撒：随机感染一只动物%s秒，每秒造成%s攻击的魔法伤害；感染者%s秒后向近邻传播，可多代传染，同轮每只仅感染一次。" % [_n(p.infection_duration),_pct(p.tick_power),_n(p.spread_delay)])
			lines.append("疫冕汲取：感染阶段%s秒后引导%s秒，可打断。成功则清除疫病，每名仍感染动物回复主君%s最大生命，上限%s。" % [_n(p.recover_at),_n(p.recover_warning),_pct(p.recover_ratio),_pct(p.recover_cap)])
			lines.append(_boss_timing(p,"疫病消失后"))
		"bell_abomination":
			lines.append("镇魂钟鸣：蓄力%s秒后造成全体%s攻击的魔法伤害，沉默%s秒；仍可普攻和触发被动。" % [_n(p.warning),_pct(p.bell_power),_n(p.silence)])
			lines.append("余音回荡：沉默结束后，每隔%s秒追加一次全体%s攻击的魔法伤害，共2次；之后停攻喘息%s秒。" % [_n(p.echo_interval),_pct(p.echo_power),_n(p.rest)])
			lines.append("随从：鼓手使巨钟普攻和技能伤害提高%s；颂唱者分担巨钟伤害，均可打断。" % _pct(RULES.rules_for_id("funeral_drummer").actions[0].power))
			lines.append(_boss_timing(p,"喘息结束后"))
		"pale_archivist":
			lines.append("禁狱复写：随机复制最多%d只动物为囚影（生命%d／攻击%d），原动物照常行动。" % [int(p.shadows),int(p.shadow_health),int(p.shadow_attack)])
			lines.append("囚影：复制普攻和%s威力的普通主技能（冷却%s秒）；不复制装备、连携、成长、经济、复活或召唤。" % [_pct(p.shadow_skill_power),_n(p.shadow_skill_cooldown)])
			lines.append("反噬：击破每个囚影，对典狱长造成%s最大生命的真实伤害；典狱长阵亡时清影。" % _pct(p.backlash))
			lines.append(_boss_timing(p,"囚影全部消失后"))
	return "\n".join(lines.map(GameLocale.text))

static func _boss_timing(p: Dictionary, after := "本轮结束后") -> String:
	return "冷却%s秒（N0基础，%s计时）。" % [_n(p.interval),after]

static func _n(value: Variant) -> String:
	var text := String.num(float(value),3)
	return text.rstrip("0").rstrip(".") if text.contains(".") else text

static func _pct(value: Variant) -> String:
	return _n(float(value)*100.0)+"%"

