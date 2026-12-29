extends RefCounted
## Share the PackedScene, never a visit's UI or gameplay state. Compile its
## scripts once on the main thread. Joining a script loader while entering
## a room or closing the window can otherwise block the main loop.

const PATH := "res://scenes/expedition_room/expedition_room.tscn"
static var _scene: PackedScene

static func resolve() -> PackedScene:
	if not _scene: _scene = load(PATH) as PackedScene
	return _scene
