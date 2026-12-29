extends CanvasLayer
## Visual receipt only: currency/XP are already committed by BattleReward.
class FlightDrawing extends Node2D:
	var receipt: Node
	func _draw() -> void:
		receipt.draw_particles(self)

var drawing: Node2D
var reward: Control
var elapsed := 0.0
var particles: Array[Dictionary] = []
var destinations: Array[Control] = []
var gold := 0
var xp := 0
var finished := false
var previous_xp_ratio := 0.0
var previous_level := 1
var xp_bar: ProgressBar
var final_xp_value := 0.0

func _ready() -> void:
	name = "RewardFeedback"
	reward = get_parent()
	# The shop and leader record live on canvas layer 1.
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	drawing = FlightDrawing.new()
	drawing.receipt = self
	drawing.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(drawing)
	gold = reward.reward_gold
	xp = reward.reward_xp
	reward.visibility_changed.connect(_visibility_changed)
	GameSettings.settings_changed.connect(_settings_changed)
	PlayerStats.player_xp_changed.connect(_experience_changed)
	_start.call_deferred()

func _start() -> void:
	if finished: return
	if GameSettings.values.get("reduce_motion",false) or not reward.is_visible_in_tree():
		finish()
		return
	var arena := reward.get_parent()
	var shop := arena.get_node_or_null("UI/CardShop")
	var wallet: Control = shop.get_node_or_null("%GoldLabel") if shop else null
	var leader_status := arena.get_node_or_null("UI/BattleControls/LeaderStatus")
	xp_bar = leader_status.xp_bar if leader_status and leader_status.is_visible_in_tree() else null
	var xp_target: Control = xp_bar
	if xp_bar:
		final_xp_value = xp_bar.value
		if xp > 0: xp_bar.value = previous_xp_ratio*xp_bar.max_value
	for pair in [[reward.gold_label,wallet,gold,Color("ffd37d")],[reward.xp_label,xp_target,xp,Color("a8e3c6")]]:
		if int(pair[2]) <= 0 or not is_instance_valid(pair[1]) or not pair[1].is_visible_in_tree(): continue
		destinations.append(pair[1])
		var start := _center(pair[0])
		var end := _center(pair[1])
		for index in mini(5,maxi(2,int(pair[2]))):
			particles.append({"from":start,"to":end,"delay":index*.045,"color":pair[3],"gold":pair[0] == reward.gold_label})
	_update_labels(0.0)

func _center(control: Control) -> Vector2:
	var screen_point := control.get_global_transform_with_canvas() * (control.size*.5)
	return drawing.get_global_transform_with_canvas().affine_inverse() * screen_point

func _update_labels(progress: float) -> void:
	reward.gold_label.text = "+%d" % roundi(gold*progress)
	reward.xp_label.text = "+%d" % roundi(xp*progress)

func _process(delta: float) -> void:
	if finished: return
	elapsed += delta / maxf(Engine.time_scale,.001)
	_update_labels(1.0-pow(1.0-clampf(elapsed/.6,0,1),3))
	if is_instance_valid(xp_bar) and xp > 0:
		var t := clampf(elapsed/.8,0,1)
		if PlayerStats.level > previous_level:
			xp_bar.value = lerpf(previous_xp_ratio*xp_bar.max_value,xp_bar.max_value,t*2) if t < .5 else lerpf(0.0,final_xp_value,(t-.5)*2)
		else:
			xp_bar.value = lerpf(previous_xp_ratio*xp_bar.max_value,final_xp_value,1.0-pow(1.0-t,3))
	if elapsed >= 1.05:
		for control in destinations:
			if is_instance_valid(control): preload("res://scenes/ui/ui_motion.gd").emphasize(control)
		finish()
	drawing.queue_redraw()

func finish() -> void:
	if finished: return
	finished = true
	_update_labels(1.0)
	if is_instance_valid(xp_bar): xp_bar.value = final_xp_value
	particles.clear()
	hide()
	set_process(false)
	queue_free()

func _settings_changed() -> void:
	if GameSettings.values.get("reduce_motion",false): finish()

func _experience_changed() -> void:
	# A later authoritative XP update owns the bar from this point on.
	xp_bar = null
	finish()

func _visibility_changed() -> void:
	if not reward.is_visible_in_tree(): finish()

func draw_particles(canvas: Node2D) -> void:
	for particle in particles:
		var t := clampf((elapsed-particle.delay)/.75,0,1)
		if elapsed < particle.delay or t >= 1.0: continue
		var at: Vector2 = particle.from.lerp(particle.to,t*t*(3-2*t)) + Vector2(0,-sin(t*PI)*50)
		var color: Color = particle.color
		color.a = minf(1.0,(1.0-t)*5)
		if particle.gold:
			canvas.draw_circle(at.round(),5,Color("725b37"))
			canvas.draw_circle(at.round(),4,color)
			canvas.draw_line(at+Vector2(0,-2),at+Vector2(0,2),Color("fff0b8"),1)
		else:
			canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(-4,0),at+Vector2(0,-5),at+Vector2(4,0),at+Vector2(0,5)]),color)
