extends "res://scenes/tooltips/unit_tooltip.gd"
const LEADER_LINKS = preload("res://data/roster/leader_links.gd")
## Shop and board share the same interactive inspector and icon hover targets.
var offer: WeakRef
var purchase_note := ""
var footer: Label

func _build() -> void:
	super._build()
	footer = _text(get_child(0), "", 16, MUTED)
	footer.name = "RecruitmentNotes"
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A bookmark changes on click, independently of the periodic stat refresh.
	PlayerStats.recruit_changed.connect(_refresh_values, CONNECT_DEFERRED)

func configure(value: UnitStats, note: String) -> void:
	name = "ShopUnitHover"
	purchase_note = note
	stats = value

func _arena() -> Arena:
	var node: Node = offer.get_ref() if offer else null
	while is_instance_valid(node):
		if node is Arena: return node
		node = node.get_parent()
	return null

func _refresh_values() -> void:
	if not is_node_ready() or not stats: return
	var link_count := -1
	var source: UnitCard = offer.get_ref() if offer else null
	var team := {}
	if offer:
		if not is_instance_valid(source) or not source.can_inspect() or source.unit_stats != stats:
			_close()
			return
		purchase_note = source.purchase_hint.text
		link_count = int(source.formation_advice.get("leader_count", -1))
		team = source.formation_advice.get("recommendation", {})
	super._refresh_values()
	_equipment_row.hide()
	var price := preload("res://custom_nodes/blessing_recruit.gd").purchase_price(stats)
	context_label.text = GameLocale.format("%d 金",price) + " · " + GameLocale.text("招募属性")
	var lines: PackedStringArray = []
	if source:
		var matchup := str(source.formation_advice.get("matchup", ""))
		if not matchup.is_empty(): lines.append(GameLocale.text(matchup))
	if not purchase_note.is_empty(): lines.append(GameLocale.text(purchase_note))
	if not team.is_empty():
		lines.append(GameLocale.text(source.recommendation_role()) + " · " + LEADER_LINKS.team_progress(team, true))
	if link_count >= 0:
		lines.append(LEADER_LINKS.deployed(PlayerStats.hero_id, link_count))
		lines.append(LEADER_LINKS.detail(PlayerStats.hero_id))
	if source and source.can_mark_offer():
		var tracked := preload("res://custom_nodes/formation_advisor.gd").is_target(stats.get_unit_id())
		lines.append(GameLocale.text("右键取消目标" if tracked else "右键标记本局目标"))
	footer.text = "\n".join(lines)
	footer.visible = not footer.text.is_empty()
