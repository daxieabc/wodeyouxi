extends RefCounted
## Reconstructs reveal entirely from saved Room.selected history; no new save fields.
const SHADER := preload("res://scenes/map/map_exploration.gdshader")
const STYLE := preload("res://scenes/map/map_cartographer_style.gd")
var material := ShaderMaterial.new()
var visited: Array[Room] = []
var links: Array = []

func attach(background: TextureRect) -> void:
	material.shader = SHADER
	background.material = material

func set_chapter(chapter: int) -> void:
	material.set_shader_parameter("shade_color", STYLE.palette(chapter).shade)

func rebuild(data: Array[Array]) -> void:
	visited.clear()
	links.clear()
	for floor_rooms in data:
		for room: Room in floor_rooms:
			if not room.selected: continue
			visited.append(room)
			for next: Room in room.next_rooms:
				if next.selected: links.append([room, next])

func update_transform(visuals: Node2D) -> void:
	var transform := visuals.get_global_transform_with_canvas()
	var nodes := PackedVector2Array()
	var edges := PackedVector4Array()
	nodes.resize(32)
	edges.resize(32)
	for index in mini(visited.size(), 32):
		nodes[index] = transform * visited[index].position
	for index in mini(links.size(), 32):
		var from: Vector2 = transform * links[index][0].position
		var to: Vector2 = transform * links[index][1].position
		edges[index] = Vector4(from.x, from.y, to.x, to.y)
	material.set_shader_parameter("visited_nodes", nodes)
	material.set_shader_parameter("visited_edges", edges)
	material.set_shader_parameter("node_count", mini(visited.size(), 32))
	material.set_shader_parameter("edge_count", mini(links.size(), 32))
	material.set_shader_parameter("graph_origin", transform.origin)
	material.set_shader_parameter("view_size", visuals.get_viewport_rect().size)
