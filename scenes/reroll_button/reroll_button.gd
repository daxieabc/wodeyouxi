class_name RerollButton
extends Button

signal reroll_requested
@export var reroll_sound: AudioStream
var refresh_locked := false
const RECRUIT = preload("res://custom_nodes/recruit_service.gd")


func _ready() -> void:
	theme = MapArt.paper_theme()
	PlayerStats.player_gold_changed.connect(_on_player_stats_changed)
	PlayerStats.player_level_changed.connect(_on_player_stats_changed)
	PlayerStats.recruit_changed.connect(_on_player_stats_changed)
	_on_player_stats_changed()


func _on_player_stats_changed() -> void:
	disabled = refresh_locked or not RECRUIT.can_reroll() or (PlayerStats.gold < RECRUIT.reroll_price() and PlayerStats.free_rerolls <= 0)
	text = "免费刷新 %d" % PlayerStats.free_rerolls if PlayerStats.free_rerolls > 0 else "刷新 %d金" % RECRUIT.reroll_price()
	if PlayerStats.animal_free_refresh: text = "凯旋免费刷新"
	var effective_level: int = RECRUIT.BLESSING.effective_level()
	var odds: Array = PlayerStats.ROLL_CHANCES[effective_level]
	tooltip_text = GameLocale.text("招募等级 %d · 基础概率\n1费 %d%%　2费 %d%%　3费 %d%%\n4费 %d%%　5费 %d%%") % [
		effective_level, odds[0], odds[1], odds[2], odds[3], odds[4]]
	if effective_level != PlayerStats.level:
		tooltip_text += "\n" + GameLocale.text("远方来客：招募按高1级概率，人口等级不变。")
	if PlayerStats.animal_free_refresh: tooltip_text += "\n" + GameLocale.text("龙猫凯旋预备仅限本店首次刷新。")


func _on_pressed() -> void:
	if refresh_locked or not RECRUIT.reroll():
		return
	UISounds.play_stream(reroll_sound)
	reroll_requested.emit()
