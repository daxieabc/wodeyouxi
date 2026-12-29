extends RefCounted
## Warm only the artwork for the next choices, never scene scripts or save data.
## All request bookkeeping and resource handoff happen on the main thread.

const MAX_READY := 16
const MAX_LOADING := 3
static var _waiting: Array[String] = []
static var _loading: Dictionary = {}
static var _ready: Dictionary = {}

static func pending(path: String) -> bool:
	return _loading.has(path) or path in _waiting

static func request(path: String) -> void:
	# No drawable frames to warm in simulation workers. Loading on demand in
	# take() also keeps dummy texture creation on the main thread.
	if DisplayServer.get_name() == "headless": return
	if path.is_empty() or _ready.has(path) or pending(path):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if not tree: return
	if _waiting.size() >= MAX_READY: _waiting.pop_front()
	_waiting.append(path)
	if not tree.process_frame.is_connected(_pump):
		tree.process_frame.connect(_pump)
		tree.root.tree_exiting.connect(_shutdown, CONNECT_ONE_SHOT)

static func _shutdown() -> void:
	_waiting.clear()
	for path: String in _loading:
		ResourceLoader.load_threaded_get(path)
	_loading.clear()
	_ready.clear()

static func _pump() -> void:
	for path: String in _loading.keys():
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_loading.erase(path)
		var art := ResourceLoader.load_threaded_get(path)
		if art:
			if _ready.size() >= MAX_READY: _ready.erase(_ready.keys()[0])
			_ready[path] = art
	while _loading.size() < MAX_LOADING and not _waiting.is_empty():
		var path: String = _waiting.pop_front()
		if ResourceLoader.load_threaded_request(path) == OK:
			_loading[path] = true
	if _loading.is_empty() and _waiting.is_empty():
		var tree := Engine.get_main_loop() as SceneTree
		tree.process_frame.disconnect(_pump)
		tree.root.tree_exiting.disconnect(_shutdown)

static func take(path: String) -> Resource:
	if _ready.has(path):
		var resource: Resource = _ready[path]
		_ready.erase(path)
		return resource
	if _loading.erase(path):
		return ResourceLoader.load_threaded_get(path)
	_waiting.erase(path)
	return load(path)
