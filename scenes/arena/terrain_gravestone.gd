extends BattleUnit
## Attackable terrain, not a loot-bearing enemy. Reuses production hit detection.
var countdown: Label

func _ready() -> void:
	super._ready()
	get_node("UnitTooltipHandler").queue_free()
	skin.star_effects_enabled = false
	tier_icon.disable_display()
	mana_bar.hide()
	countdown = Label.new()
	countdown.size = Vector2(44, 18)
	countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	preload("res://scenes/arena/battle_text.gd").apply(countdown, 12)
	countdown.add_theme_color_override("font_color", Color("f6edcf"))
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color("363747", .94)
	backing.border_color = Color("989f98")
	backing.set_border_width_all(1)
	countdown.add_theme_stylebox_override("normal", backing)
	countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown.z_index = 2
	add_child(countdown)
	# The battle handler places the stationary obstacle after its _ready().
	_layout_countdown.call_deferred()


func _layout_countdown() -> void:
	if not is_inside_tree(): return
	var top := health_bar.position.y - 21
	countdown.position = Vector2(-22, top)
	if position.y + top >= 2: return
	# The first row has no space for a vertical stack. Stay within the board.
	health_bar.position.y = maxf(health_bar.position.y, 2 - position.y)
	var board = preload("res://scenes/arena/battlefield_layout.gd")
	var right_space: float = board.CELL_SIZE.x * board.COLUMNS - position.x
	countdown.position = Vector2(19 if right_space >= 65 else -63, 2 - position.y)

func can_auto_attack() -> bool:
	return false

func heal(_amount: float, _source: Dictionary = {}) -> int:
	return 0

func _on_hurt(damage: float, _source: Dictionary = {}) -> void:
	if combat_finished or is_dying or damage <= 0: return
	# Structures cannot trigger thorns, healing, mana or kill-growth effects.
	var effective := mini(stats.health, maxi(1, roundi(damage)))
	stats.health -= effective

func _die() -> void:
	if is_dying: return
	is_dying = true
	CombatSounds.terrain(&"grave_crumble", self)
	set_deferred("collision_layer", 0)
	hurt_box.set_deferred("collision_layer", 0)
	hide()
	died.emit(self)
	queue_free()

func freeze_after_battle() -> void:
	super.freeze_after_battle()
	if countdown: countdown.hide()
