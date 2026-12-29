extends Control

signal chosen(id: String)

const Service := preload("res://data/campaign/blessing_service.gd")
const LAYOUT := preload("res://scenes/blessing_picker/blessing_list_layout.gd")
const MOTION_PATH := "res://scenes/ui/ui_motion.gd"
const GUIDES := [
	{
		"name": "苔枝 · 老巡林人", "title": "林间的馈赠",
		"greeting": "林子记得每一位旅人。挑一份礼物吧，和伙伴们一起走到沙海的那一边。",
		"reply": "好，就带上这份心意。沙海里的萨芙会为你们指路。",
		"background": "res://assets/ui/blessings/gouache/forest.png",
	},
	{
		"name": "萨芙 · 沙海向导", "title": "沙海的约定",
		"greeting": "苔枝说你们会来。风沙正大，选份补给，我送你们走上通往旧墓园的路。",
		"reply": "准备好了。顺着暮色前行，阿灯的灯火会为你们守住方向。",
		"background": "res://assets/ui/blessings/gouache/desert_safra_character.png",
	},
	{
		"name": "阿灯 · 守灯人", "title": "长夜前的灯火",
		"greeting": "你们终于来了。萨芙托我留一盏灯，再收下这份祝福，就能走完最后一程。",
		"reply": "带着它去吧。我会把灯留着，等你们和所有伙伴一起回来。",
		"background": "res://assets/ui/blessings/gouache/graveyard.png",
	},
]

var chapter_index := 0
var map_seed := 0
var offers: Array[Dictionary] = []
var choice_panel: Control
var confirm_button: Button
var dialogue_label: Label
var guide_name: Label
var cards: Dictionary = {}
var selected_id := ""
var _committed := false

func configure(chapter: int, seed_value: int) -> void:
	chapter_index = clampi(chapter, 0, 2)
	map_seed = seed_value

func _ready() -> void:
	theme = MapArt.paper_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	offers = Service.enter_chapter(chapter_index, map_seed)
	_build()
	preload("res://scenes/ui/screen_layout.gd").center_fixed_children(choice_panel)
	_animate_entrance()

func _build() -> void:
	LAYOUT.build(self)

func select_blessing(id: String) -> void:
	if not cards.has(id) or _committed:
		return
	selected_id = id
	for card_id in cards:
		var card: Button = cards[card_id]
		var is_selected: bool = id == card_id
		card.set_pressed_no_signal(is_selected)
		card.get_node("SelectedMark").visible = is_selected
	dialogue_label.text = GUIDES[chapter_index].reply
	confirm_button.disabled = false

func _confirm() -> void:
	if _committed or selected_id.is_empty():
		return
	if not Service.choose(chapter_index, selected_id):
		dialogue_label.text = "本幕祝福已经领取。" if Service.is_chapter_ready(chapter_index) else "这份补给已无法领取，请改选另一份。"
		confirm_button.disabled = true
		return
	_committed = true
	chosen.emit(selected_id)
	queue_free()

func _input(event: InputEvent) -> void:
	if preload("res://custom_nodes/console_input_guard.gd").owns_event(self, event): return
	if event is InputEventKey and event.pressed and not event.echo and event.is_action_pressed("pause"):
		# Keep the mandatory choice open until confirmation; do not reveal the map.
		get_viewport().set_input_as_handled()

func _animate_entrance() -> void:
	_motion("enter", [choice_panel.get_node("ChapterHeading"), 0.0, Vector2(0, 10)])
	_motion("enter", [choice_panel.get_node("GuideDialogue"), 0.06, Vector2(0, 10)])
	_motion("stagger", [cards.values()])

func _motion(method: String, arguments: Array) -> void:
	# The shared motion module is optional during asset import and component loading.
	if ResourceLoader.exists(MOTION_PATH):
		var motion = load(MOTION_PATH)
		motion.callv(method, arguments)

