extends RefCounted

# Shared by heroes within the selected player profile.
const PROFILES = preload("res://custom_nodes/save_profiles.gd")
static var _profile_override := ""
static var profile_path: String:
	get: return _profile_override if not _profile_override.is_empty() else PROFILES.current_file("expedition_progress.cfg")
	set(value): _profile_override = value

static func _read(path := "") -> ConfigFile:
	var config := ConfigFile.new()
	config.load(profile_path if path.is_empty() else path)
	return config

static func get_unlocked_level(path := "") -> int:
	return clampi(int(_read(path).get_value("difficulty","unlocked",0)),0,5)

static func record_victory(level: int, run_id: String) -> Dictionary:
	var config := _read()
	var unlocked := clampi(int(config.get_value("difficulty","unlocked",0)),0,5)
	var recorded: Array = config.get_value("difficulty","completed_runs",[])
	if level < 0 or level > unlocked or run_id.is_empty():
		return {"ok":false,"new_unlock":-1,"error":"无法记录此难度的通关。"}
	if recorded.has(run_id): return {"ok":true,"new_unlock":-1}
	var next := maxi(unlocked,mini(5,level+1))
	recorded.append(run_id)
	# The run save is removed after a settled victory; retain a bounded receipt history.
	if recorded.size()>128: recorded = recorded.slice(recorded.size()-128)
	config.set_value("difficulty","unlocked",next)
	config.set_value("difficulty","completed_runs",recorded)
	var error := config.save(profile_path)
	return {"ok":error==OK,"new_unlock":next if next>unlocked and error==OK else -1,"error":error_string(error)}
