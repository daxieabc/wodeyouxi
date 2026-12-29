extends SceneTree
## The battle overlay keeps world coordinates and separates ground warnings from meters.

class Source extends Node2D:
	var active := true
	var rows: Array[Dictionary] = []

	func skill_fx_marks() -> Array[Dictionary]:
		return rows.duplicate()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var paint := load("res://components/enemy_skill_marks.gd")
	var source := Source.new()
	source.z_index = 110
	root.add_child(source)
	var layer: Node2D = paint.new()
	source.add_child(layer)
	layer.follow(source)
	var origin := Vector2(350, 160)
	var target := Vector2(460, 260)
	source.rows.append(paint.make_mark("王杖重击", "zone", target, target, 100.0, 0.0, .75, 48.0))
	source.rows.append(paint.make_mark("吞沙引潮", "cone", origin, target, 310.0, 1.2, .5))
	source.rows.append(paint.make_mark("王陵裁决", "lane", origin, target, 22.0, 1.0, .4))
	var badge := target - Vector2(0, 58)
	var meter := origin - Vector2(0, 86)
	source.rows.append(paint.make_mark("seal", "status", badge, badge, 6.0))
	source.rows.append(paint.make_mark("ward", "guard", target, target, 32.0))
	source.rows.append(paint.make_mark("吞沙引潮", "meter", meter, meter, 35.0, 0.0, .6))
	source.rows.append(paint.make_mark("not_a_skill", "zone", origin, target, 64.0))
	source.rows.append(paint.make_mark("sunder", "lane", origin, target, 20.0))
	layer._process(0.0)
	var fields: int = layer.marks.size()
	var valid := fields == 4
	if valid:
		var zone: Dictionary = layer.marks[0]
		var cone: Dictionary = layer.marks[1]
		var lane: Dictionary = layer.marks[2]
		var bar: Dictionary = layer.marks[3]
		valid = zone.shape == "zone" and zone.a == target and zone.radius == 100.0 and zone.inner == 48.0 \
			and cone.shape == "cone" and cone.a == origin and cone.b == target and cone.radius == 310.0 and cone.angle == 1.2 \
			and lane.shape == "lane" and lane.a == origin and lane.b == target and lane.radius == 22.0 \
			and bar.shape == "meter" and bar.b == meter and bar.progress == .6
	var interrupt_meter := layer.get_node_or_null("EnemyInterruptMeter") as Node2D
	valid = valid and not layer.z_as_relative and layer.z_index > -10 and layer.z_index < 0 \
		and interrupt_meter != null and not interrupt_meter.z_as_relative and interrupt_meter.z_index > 20
	source.active = false
	layer._process(0.0)
	valid = valid and layer.marks.is_empty() and layer.tails.is_empty()
	source.queue_free()
	await process_frame
	print("ENEMY SKILL MARKS ", JSON.stringify({"passed": valid, "fields": fields}))
	quit(0 if valid else 1)
