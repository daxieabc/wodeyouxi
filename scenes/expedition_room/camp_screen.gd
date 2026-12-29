extends Control
## A persistent camp view: navigation never spends the room action.
const Rules = preload("res://custom_nodes/expedition_v03.gd")
const Training = preload("res://custom_nodes/camp_training_rules.gd")
const Preview = preload("res://custom_nodes/camp_training_preview.gd")
const Painting := preload("res://scenes/expedition_room/camp_painting.gd")
const HomeLayout := preload("res://scenes/expedition_room/camp_home_layout.gd")
const ActivityLayout := preload("res://scenes/expedition_room/camp_activity_layout.gd")
const PixelStyle := preload("res://scenes/ui/pixel_style.gd")
const Paint := preload("res://scenes/ui/waypoint_art.gd")
const ATTRIBUTE_LABELS := {
	"max_health": "最大生命", "attack": "攻击力", "power": "法术强度",
	"attack_speed": "攻击速度", "armor": "护甲", "magic_resist": "魔法抗性",
}
const ATTRIBUTE_BASIS_TOOLTIP := "（星级基础＋固定加成）×（1＋百分比加成之和）。包含训练、永久成长、装备、领袖与常驻祝福；不含临时战斗效果。"

var host: Control
var room: Room
var current_view := "home"
var selected_id := ""
var background: Painting
var home_panel: Control
var rest_panel: Control
var training_panel: Control
var rest_entrance: Button
var training_entrance: Button
var back_button: Button
var continue_button: Button
var rest_button: Button
var training_buttons: Dictionary = {}
var owned_entries: Array[Dictionary] = []
var animal_buttons: Dictionary = {}
var selected_key := ""
var selected_kind := "attack"
var selected_name: Label
var confirm_button: Button
var preview: Dictionary = {}
var stat_rows: Dictionary = {}
var animal_portrait: Control
var formation_selector: Control
var _selected_stats: UnitStats
var status_label: Label
var gold_label: Label
var home_gold_label: Label
var _title: Label
var _activities: Control
var _activity_layout: ActivityLayout
var _activity_chapter := -1
var _home_chapter := -1
var _heal_label: Label
var _morale_preview: Label
var _resupply := false
var _target_label: Label
var _target_hint: Label
var _animal_caption: Label
var _status_panel: Panel
var _built := false
var _refreshing := false
var _last_confirm_frame := -1


func setup(new_host: Control, new_room: Room) -> void:
	var changed := room != new_room
	host = new_host
	room = new_room
	if changed:
		current_view = "home"
		selected_id = ""
		selected_key = ""
		selected_kind = "attack"
		_selected_stats = null
		_last_confirm_frame = -1
		if _built: show_message("")
	if is_node_ready(): refresh()


func _ready() -> void:
	name = "CampScreen"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = MapArt.paper_theme()
	_build()
	resized.connect(_fit_screen)
	PlayerStats.player_gold_changed.connect(refresh_wallet)
	PlayerStats.player_hp_changed.connect(refresh_wallet)
	refresh()
	_fit_screen()

func _fit_screen() -> void:
	if _built:
		ActivityLayout.fit(self)


func _build() -> void:
	var fallback := ColorRect.new()
	fallback.color = Color("c0d8b8")
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fallback)
	fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background = Painting.new()
	background.name = "SceneBackground"
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	home_panel = _layer("CampHome")
	_build_home()
	_build_activities()
	_built = true


func _build_activities() -> void:
	var chapter := clampi(room.chapter_index, 0, 2) if room else 0
	if _activities:
		if chapter == _activity_chapter:
			return
		remove_child(_activities)
		_activities.queue_free()
	_activity_chapter = chapter
	_activity_layout = ActivityLayout.new(chapter)
	_activities = _layer("CampActivities")
	stat_rows.clear()
	training_buttons.clear()
	rest_panel = _layer("RestScene", _activities)
	training_panel = _layer("TrainingScene", _activities)
	_activity_layout.build_rest(self)
	_activity_layout.build_training(self)
	_activity_layout.build_header(self, _layer("RoomHeading", _activities))
	back_button = _button(_activities, "BackToCamp", "← 返回营地", Rect2(1008, 640, 216, 49), show_view.bind("home"))
	_activity_layout.style_principal_button(back_button)

	var palette := _activity_layout.palette
	_status_panel = Panel.new()
	_status_panel.name = "CampStatus"
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.add_theme_stylebox_override("panel", Paint.frame(Color(palette.ground, 0.86), palette.edge))
	_activities.add_child(_status_panel)
	status_label = _label(_status_panel, "StatusMessage", "", Rect2(14, 4, 650, 41), 16, palette.ink)
	_status_panel.hide()


func _build_home() -> void:
	var chapter := clampi(room.chapter_index,0,2) if room else 0
	if _home_chapter == chapter: return
	_home_chapter = chapter
	for child in home_panel.get_children():
		home_panel.remove_child(child)
		child.queue_free()
	HomeLayout.build(self, chapter)


func _rebuild_roster() -> void:
	formation_selector.setup(owned_entries,selected_key)
	animal_buttons = formation_selector.animal_buttons


func _selected_entry() -> Dictionary:
	for entry: Dictionary in owned_entries:
		if str(entry.key) == selected_key: return entry
	return {}


func _rematch_entry(previous: Dictionary, previous_party: Array[Dictionary]) -> String:
	if previous.is_empty(): return ""
	for entry: Dictionary in owned_entries:
		if entry.stats == previous.get("stats"): return str(entry.key)
	var party_id := str(previous.get("party_id",""))
	if not party_id.is_empty():
		for entry: Dictionary in owned_entries:
			if str(entry.get("party_id","")) == party_id and entry.id == previous.id: return str(entry.key)
	var matching := owned_entries.filter(func(entry): return entry.id == previous.get("id",""))
	for entry: Dictionary in matching:
		if entry.pos == previous.get("pos",Vector2.INF) and entry.pos != Vector2.ZERO: return str(entry.key)
	# Another high-star copy may already exist. Follow the member that actually
	# changed tier in this transaction, including an eventual three-star cascade.
	var upgraded: Array[Dictionary] = []
	for candidate: Dictionary in matching:
		for old: Dictionary in previous_party:
			if old.id != candidate.id: continue
			var old_id := str(old.get("party_id",""))
			var same_member: bool = (not old_id.is_empty() and old_id == str(candidate.get("party_id",""))) or (old.pos != Vector2.ZERO and old.pos == candidate.pos)
			if same_member and candidate.stats.tier > old.stats.tier:
				upgraded.append(candidate)
				break
	if upgraded.size() == 1: return str(upgraded[0].key)
	# If an irregular save cannot identify a unique successor, require a fresh
	# click instead of silently targeting another animal of the same species.
	return str(matching[0].key) if matching.size() == 1 else ""


func _select_entry(key: String) -> void:
	selected_key = key
	_update_animal()
	_refresh_training_actions()


func _select_kind(kind: String) -> void:
	if kind not in training_buttons or training_buttons[kind].disabled: return
	selected_kind = kind
	_update_animal()
	_refresh_training_actions()


func _refresh_card_styles() -> void:
	formation_selector.select_key(selected_key)


func _refresh_training_actions() -> void:
	var entry := _selected_entry()
	var unavailable := Training.availability_error(room)
	for kind: String in training_buttons:
		var button: Button = training_buttons[kind]
		var comparison := Preview.compare(entry,kind)
		button.disabled = not unavailable.is_empty() or not comparison.get("trainable",false)
		# The base grant can be multiplied or capped on this particular partner.
		var metric: String = Training.DEFINITIONS[kind].metric
		var gain: Label = button.get_node("TrainingGain")
		var change: float = comparison.delta[metric]
		gain.text = GameLocale.text(ATTRIBUTE_LABELS[metric])
		if not button.disabled and change > 0.001:
			gain.text += " +" + _stat_number(change, metric)
		button.tooltip_text = unavailable if not unavailable.is_empty() else str(comparison.get("reason",""))
		button.modulate = Color(1.0, 1.0, 1.0, 0.58) if button.disabled else Color.WHITE
		button.set_pressed_no_signal(selected_kind == kind)
		_activity_layout.choice_style(button, selected_kind == kind)
	var reason := Training.purchase_error(room,entry,selected_kind)
	confirm_button.disabled = not reason.is_empty()
	confirm_button.text = "确认训练"
	if not room or room.expedition_completed: confirm_button.text = "已离开营地"
	elif room.expedition_choice == Training.REST: confirm_button.text = "已选择休息"
	elif room.expedition_choice == Training.RESUPPLY: confirm_button.text = "已整备"
	elif Training.training_used(room): confirm_button.text = "本营地已训练"
	confirm_button.tooltip_text = reason


func _render_comparison() -> void:
	var before: Dictionary = preview.get("before", {})
	var after: Dictionary = preview.get("after", {})
	var palette := _activity_layout.palette
	for key: String in stat_rows:
		var row: Dictionary = stat_rows[key]
		if not before.has(key) or not after.has(key):
			row.before.text = "—"
			row.after.text = "—"
			row.delta.text = "—"
			row.highlight.hide()
			continue
		var difference := float(after[key]) - float(before[key])
		var improved := difference > 0.001
		row.before.text = _stat_number(float(before[key]), key)
		row.after.text = _stat_number(float(after[key]), key)
		row.delta.text = "+" + _stat_number(difference, key) if improved else "—"
		row.after.add_theme_color_override("font_color", palette.accent if improved else palette.ink)
		row.highlight.visible = improved


func _stat_number(value: float, key: String) -> String:
	if key == "attack_speed": return "%.2f" % value
	if is_equal_approx(value,roundf(value)): return str(roundi(value))
	return ("%.2f" % value).trim_suffix("0")


func refresh() -> void:
	if not _built or not room or _refreshing: return
	_refreshing = true
	_build_activities()
	_build_home()
	var previous := _selected_entry()
	var previous_party: Array[Dictionary] = owned_entries.duplicate()
	owned_entries = Preview.owned_entries()
	# Recruit transactions duplicate stats even without a merge. Match stable
	# identity/location first, then the selected species' merge survivor.
	selected_key = _rematch_entry(previous,previous_party)
	if not owned_entries.any(func(entry): return str(entry.key) == selected_key):
		selected_key = str(owned_entries[0].key) if previous.is_empty() and not owned_entries.is_empty() else ""
	_rebuild_roster()
	_update_animal()
	_refreshing = false
	refresh_wallet()
	show_view(current_view)


func refresh_wallet() -> void:
	if not _built or not room: return
	gold_label.text = "金币 %d" % PlayerStats.gold
	home_gold_label.text = "金币 %d" % PlayerStats.gold
	# Keep the committed action on screen when healing just filled the last heart.
	_resupply = room.expedition_choice == Training.RESUPPLY or (room.expedition_choice != Training.REST and PlayerStats.hp >= PlayerStats.max_hp)
	rest_button.disabled = Training.rest_used(room)
	_heal_label.mouse_filter = Control.MOUSE_FILTER_PASS
	if _resupply:
		var rolls := PlayerStats.free_rerolls
		_heal_label.text = "已整备" if room.expedition_choice == Training.RESUPPLY else "本幕免费刷新 +%d" % Training.FREE_REROLLS
		_heal_label.tooltip_text = "士气已满。免费刷新仅限本幕战斗商店。"
		_morale_preview.text = str(rolls) if rest_button.disabled else "%d  →  %d" % [rolls, rolls + Training.FREE_REROLLS]
		rest_button.text = "已整备" if rest_button.disabled else "确认整备"
	else:
		var healing := _rest_recovery()
		var current := "%d / %d" % [PlayerStats.hp, PlayerStats.max_hp]
		_heal_label.text = "休整完成" if room.expedition_choice == Training.REST else "恢复 %d 格士气" % healing
		_heal_label.tooltip_text = preload("res://scenes/ui/morale_display.gd").description(PlayerStats.hp)
		_morale_preview.text = current if rest_button.disabled else "%s  →  %d / %d" % [current, PlayerStats.hp + healing, PlayerStats.max_hp]
		rest_button.text = "已休整" if rest_button.disabled else "休息"
	if room.expedition_completed: rest_button.text = "已离开营地"
	elif Training.training_used(room): rest_button.text = "已选择训练"
	_refresh_entrances()
	_refresh_training_actions()


func _rest_recovery() -> int:
	return mini(PlayerStats.max_hp - PlayerStats.hp, PlayerStats.healing_amount(Rules.rest_amount()))


func _refresh_entrances() -> void:
	if not room: return
	rest_entrance.disabled = Training.rest_used(room)
	training_entrance.disabled = not Training.availability_error(room).is_empty()
	HomeLayout.emphasize_exit(continue_button, _home_chapter, rest_entrance.disabled and training_entrance.disabled)
	var rest_hint: Label = rest_entrance.get_node("EntranceHint")
	var training_hint: Label = training_entrance.get_node("EntranceHint")
	rest_entrance.accessibility_name = "篝火整备" if _resupply else "篝火休息"
	rest_entrance.get_node("EntranceTitle").text = rest_entrance.accessibility_name
	rest_hint.text = "本幕免费刷新 +%d" % Training.FREE_REROLLS if _resupply else "恢复 %d 格士气" % _rest_recovery()
	training_hint.text = "强化一只动物"
	if room.expedition_completed:
		rest_hint.text = "已离开营地"
		training_hint.text = "已离开营地"
	elif Training.training_used(room):
		rest_hint.text = "已选择训练"
		training_hint.text = "本营地已训练"
	elif room.expedition_choice == Training.RESUPPLY:
		rest_hint.text = "已整备"
		training_hint.text = "已整备"
	elif room.expedition_choice == Training.REST:
		rest_hint.text = "已休整"
		training_hint.text = "已选择休息"
	for entrance: Button in [rest_entrance,training_entrance]:
		entrance.modulate = Color(1,1,1,0.5) if entrance.disabled else Color.WHITE
		entrance.tooltip_text = ""
		if room.expedition_completed: entrance.tooltip_text = "已离开营地"
		elif entrance == training_entrance and entrance.disabled: entrance.tooltip_text = Training.availability_error(room)
		elif entrance == rest_entrance and not entrance.disabled: entrance.tooltip_text = _heal_label.tooltip_text


func show_view(view: String) -> void:
	if view not in ["home","rest","training"]: return
	current_view = view
	if not _built: return
	home_panel.visible = view == "home"
	_activities.visible = view != "home"
	rest_panel.visible = view == "rest"
	training_panel.visible = view == "training"
	back_button.visible = view != "home"
	continue_button.visible = view == "home"
	_refresh_entrances()
	_title.text = "动物训练" if view == "training" else rest_entrance.accessibility_name
	background.show_painting(_activity_chapter, view)
	background.modulate = Color.WHITE
	_status_panel.visible = view != "home" and not status_label.text.is_empty()
	_fit_screen()


func show_message(text: String, ok: bool = true) -> void:
	if not _built: return
	status_label.text = text
	var ink: Color = _activity_layout.palette.ink if ok else Color("ffc5a3")
	status_label.add_theme_color_override("font_color", ink)
	_status_panel.visible = current_view != "home" and not text.is_empty()


func _update_animal() -> void:
	var entry := _selected_entry()
	var stats: UnitStats = entry.get("stats")
	_selected_stats = stats
	selected_id = stats.get_unit_id() if stats else ""
	animal_portrait.setup(stats, true)
	_refresh_card_styles()
	_target_label.visible = stats != null
	_target_hint.visible = stats != null
	if not stats:
		selected_name.text = "未选中伙伴"
		_target_label.text = ""
		_target_hint.text = ""
		_animal_caption.text = ""
		preview = {}
		_render_comparison()
		return
	selected_name.text = stats.name
	_target_label.text = "%s · %s" % ["★".repeat(stats.tier),_location_caption(entry)]
	_animal_caption.text = "已训练" if Training.is_trained(stats) else ""
	preview = Preview.compare(entry, selected_kind)
	if room.expedition_completed:
		preview.after = preview.before.duplicate(true)
		_target_hint.text = "已离开营地"
	elif room.expedition_choice in [Training.REST, Training.RESUPPLY]:
		preview.after = preview.before.duplicate(true)
		_target_hint.text = Training.availability_error(room)
	elif Training.training_used(room):
		preview.after = preview.before.duplicate(true)
		_target_hint.text = "本营地已训练 · 下个营地可继续"
	else:
		_target_hint.text = "仅此动物生效 · 本营地免费一次"
	for metric: String in preview.delta:
		preview.delta[metric] = preview.after[metric] - preview.before[metric]
	_render_comparison()


func _location_caption(entry: Dictionary) -> String:
	var location: Dictionary = formation_selector.get_entry_location(str(entry.key))
	var tile: Vector2i = location.get("tile",Vector2i.ZERO)
	match location.get("area", "unplaced"):
		"board": return "战场 · 第%d排第%d格" % [tile.y-2,tile.x+1]
		"bench": return "备选席 · 第%d格" % [tile.x+1]
	return "待归位"


func _confirm_training() -> void:
	_train(selected_kind)


func _train(kind: String) -> void:
	if not is_instance_valid(host) or not room: return
	# Coalesce duplicate input signals; the shared rules also reject later repeats.
	var frame := Engine.get_process_frames()
	if _last_confirm_frame == frame: return
	_last_confirm_frame = frame
	var result := Training.train(room,_selected_entry(),kind)
	host._show_result(result, &"training")
	show_message(result.message,result.ok)


func _rest() -> void:
	if not is_instance_valid(host) or not room: return
	var result := Rules.rest(room, _resupply)
	host._show_result(result, &"rest")
	show_message(result.message,result.ok)


func _continue() -> void:
	if is_instance_valid(host): host.leave_room()


func _layer(node_name: String, parent: Control = null) -> Control:
	var node := Control.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else self).add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return node


func _label(parent: Node, node_name: String, text: String, rect: Rect2, font_size: int, color: Color, centered := false) -> Label:
	var node := Label.new()
	node.name = node_name
	node.text = text
	node.position = rect.position
	node.size = rect.size
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color",color)
	parent.add_child(node)
	preload("res://scenes/ui/localized_layout.gd").bind(node, rect.size, font_size)
	return node


func _button(parent: Node, node_name: String, text: String, rect: Rect2, callback: Callable) -> Button:
	var node := Button.new()
	node.name = node_name
	node.text = text
	node.position = rect.position
	node.size = rect.size
	node.add_theme_font_size_override("font_size",16)
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.pressed.connect(callback)
	parent.add_child(node)
	preload("res://scenes/ui/localized_layout.gd").bind(node, rect.size, 16)
	return node


