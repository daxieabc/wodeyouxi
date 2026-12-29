extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or AudioServer.get_driver_name() != "Dummy":
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_line("Godot Engine " + str(Engine.get_version_info().string))
	file.store_line(Engine.get_license_text())
	file.store_line("\nThird-party components distributed with Godot\n")
	for info: Dictionary in Engine.get_copyright_info():
		file.store_line("\n" + str(info.name))
		for part: Dictionary in info.parts:
			file.store_line("Files: " + ", ".join(part.files))
			for notice: String in part.copyright:
				file.store_line("Copyright " + notice)
			file.store_line("License: " + str(part.license))
	var licenses := Engine.get_license_info()
	for name: String in licenses:
		file.store_line("\n" + name + "\n")
		file.store_line(licenses[name])
	file.close()
	quit()
