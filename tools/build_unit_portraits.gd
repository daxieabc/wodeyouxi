extends SceneTree
## godot --headless --path . --script res://tools/build_unit_portraits.gd
## Add -- --check to compare the committed atlases to every source without writing.

const Portraits := preload("res://data/roster/unit_portraits.gd")
const BORDER := 2
const PREVIEW_SIZE := 256
const FOLDERS := {
	Portraits.ANIMALS: "res://assets/animals/",
	Portraits.ENEMIES: "res://assets/units/core/enemies/",
	Portraits.EQUIPMENT: "res://assets/equipment/icons/",
}

func _initialize() -> void:
	var check_only := "--check" in OS.get_cmdline_user_args()
	if not check_only:
		var err := DirAccess.make_dir_recursive_absolute(Portraits.ANIMALS.get_base_dir())
		if err != OK:
			push_error(error_string(err))
			quit(1)
			return
	for path: String in FOLDERS:
		if not _process_sheet(path, check_only):
			quit(1)
			return
	quit()

func _process_sheet(path: String, check_only: bool) -> bool:
	var folder: String = FOLDERS[path]
	var equipment := path == Portraits.EQUIPMENT
	var enemy := path == Portraits.ENEMIES
	var ids := PackedStringArray()
	var images: Array[Image] = []
	var cell := Vector2i.ZERO
	var entries := DirAccess.get_files_at(folder) if equipment else DirAccess.get_directories_at(folder)
	entries.sort()
	for entry in entries:
		if equipment and entry.get_extension() != "tres":
			continue
		var id := entry.get_basename() if equipment else entry
		var source := folder + entry if equipment else folder + id + "/portrait.tres"
		if not FileAccess.file_exists(source):
			continue
		var image := _read_portrait(source, enemy)
		if image == null or not image.get_used_rect().has_area():
			push_error("Empty portrait: " + source)
			return false
		cell = cell.max(image.get_size())
		ids.append(id)
		images.append(image)
	if ids.is_empty():
		push_error("No portraits found in " + folder)
		return false
	cell += Vector2i.ONE * (2 * BORDER)
	var cols := ceili(sqrt(ids.size()))
	var rows := ceili(float(ids.size()) / cols)
	var sheet := Image.create_empty(cols * cell.x, rows * cell.y, false, Image.FORMAT_RGBA8)
	var regions := {}
	for i in ids.size():
		@warning_ignore("integer_division")
		var origin := Vector2i(i % cols, i / cols) * cell + Vector2i.ONE * BORDER
		var size := images[i].get_size()
		sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, size), origin)
		regions[ids[i]] = Rect2(origin, size)
	sheet.set_meta("regions", regions)
	if not _matches(path, sheet):
		if check_only:
			push_error("Atlas pixels or regions differ: " + path)
			return false
		if not _publish(path, sheet):
			return false
	for id in ids:
		var preview := (Portraits.get_equipment_preview(id) if equipment else Portraits.get_preview(id, enemy)) as AtlasTexture
		if preview == null or preview.region != regions[id] or not preview.filter_clip or preview.get_size() != regions[id].size:
			push_error("Unexpected preview: " + id)
			return false
	if (Portraits.get_equipment_preview("__missing__") if equipment else Portraits.get_preview("__missing__", enemy)) != null:
		push_error("Missing previews should return null")
		return false
	print("Checked %d portraits in %s (%s)" % [ids.size(), path, sheet.get_size()])
	return true

func _matches(path: String, sheet: Image) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var saved := ResourceLoader.load(path, "Image", ResourceLoader.CACHE_MODE_IGNORE) as Image
	return saved != null and saved.get_size() == sheet.get_size() \
		and saved.get_meta("regions", {}) == sheet.get_meta("regions") and saved.get_data() == sheet.get_data()

func _publish(path: String, sheet: Image) -> bool:
	# Avoid exposing a partially written compressed resource to a running game.
	var staged := path.get_basename() + ".building.res"
	var err := ResourceSaver.save(sheet, staged, ResourceSaver.FLAG_COMPRESS)
	if err == OK:
		err = DirAccess.rename_absolute(staged, path) if _matches(staged, sheet) else ERR_FILE_CORRUPT
	if err != OK:
		push_error("Could not publish " + path + ": " + error_string(err))
		return false
	return true

func _read_portrait(path: String, enemy: bool) -> Image:
	var portrait := load(path) as AtlasTexture
	if portrait == null or portrait.atlas == null:
		push_error("Expected an AtlasTexture: " + path)
		return null
	var image := portrait.atlas.get_image()
	if image == null or not Rect2i(Vector2i.ZERO, image.get_size()).encloses(Rect2i(portrait.region)):
		push_error("Invalid source image or bounds: " + path)
		return null
	image = image.get_region(Rect2i(portrait.region))
	image.convert(Image.FORMAT_RGBA8)
	if portrait.margin != Rect2():
		var padded := Image.create_empty(portrait.get_width(), portrait.get_height(), false, Image.FORMAT_RGBA8)
		padded.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(portrait.margin.position))
		image = padded
	var longest := maxi(image.get_width(), image.get_height())
	if not enemy and longest > PREVIEW_SIZE:
		var scale := float(PREVIEW_SIZE) / longest
		image.resize(maxi(1, roundi(image.get_width() * scale)), maxi(1, roundi(image.get_height() * scale)), Image.INTERPOLATE_LANCZOS)
		# Some source atlases contain noisy RGB even at zero alpha. Discard
		# those invisible pixels, then extend only the outline for sampling.
		var clean := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
		clean.blit_rect_mask(image, image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
		clean.fix_alpha_edges()
		return clean
	return image
