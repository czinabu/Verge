extends SceneTree
## Checks that the import did what each picture's `.import` asks: one marked
## for video memory compression (`compress/mode=2`) is stored compressed. Now
## and then a full import leaves a few stored plain, and CI then saved that
## import in its cache and handed it to every later run (`body_seams` failed
## on pictures nobody had touched).
##
##   godot --headless --path . -s res://tools/import_check/import_check.gd
##
## Prints and deletes the bad ones, so the next `--import` makes them again,
## and exits 1 when there were any.

## Where the stored picture's format stands in a `.ctex`: past the file's
## header (36 bytes) and the picture's own data format, size and mip count.
const FORMAT_AT := 48


func _init() -> void:
	var bad := 0
	var seen := 0
	for path in _imports("res://"):
		var config := ConfigFile.new()
		if config.load(path) != OK or config.get_value("remap", "importer", "") != "texture" \
				or int(config.get_value("params", "compress/mode", 0)) != 2:
			continue
		for stored: String in config.get_value("deps", "dest_files", []):
			seen += 1
			if _compressed(stored):
				continue
			bad += 1
			print("stored plain or missing: %s" % path.trim_suffix(".import"))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(stored))
			# What says the picture is up to date.
			DirAccess.remove_absolute(ProjectSettings.globalize_path(stored.get_base_dir().path_join(
					"%s-%s.md5" % [path.get_file().trim_suffix(".import"), path.trim_suffix(".import").md5_text()])))
	print("import check: %d of %d compressed pictures are not" % [bad, seen])
	quit(1 if bad > 0 or seen == 0 else 0)


static func _compressed(stored: String) -> bool:
	var file := FileAccess.open(stored, FileAccess.READ)
	if file == null or file.get_length() < FORMAT_AT + 4:
		return false
	file.seek(FORMAT_AT)
	return file.get_32() > Image.FORMAT_RGBE9995


static func _imports(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".import"):
			out.append(dir.path_join(name))
	for name in DirAccess.get_directories_at(dir):
		if not name.begins_with("."):
			out.append_array(_imports(dir.path_join(name)))
	return out
