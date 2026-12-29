extends RefCounted
## Scene controls receive _input before autoloads. Yield the secret chord and
## open-console keystrokes without consuming them, so the console editor wins.
static func owns_event(node: Node, event: InputEvent) -> bool:
	var console := node.get_node_or_null("/root/DeveloperConsole")
	return console != null and (console.is_open() or console.is_toggle_event(event))
