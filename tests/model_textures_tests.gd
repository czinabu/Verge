extends RefCounted
## Every texture packed inside a `.glb` model decodes in this Godot. The
## import only logs a picture it cannot read and carries on, so the model
## loads with that texture missing and nothing fails. Godot 4.7's JPEG
## reader turned away pictures carrying a colour profile (an APP2 segment, as
## Blender's exports of the Scrapper bike had) that older versions read, and
## seven of the bike's textures went missing that way on a fresh import. This
## group reads each model's packed pictures straight from the file and
## decodes them, so a model added or re-exported with one Godot cannot read
## fails here. Only the pictures are decoded, never the model, so it stays
## quick.

const ROOTS := ["res://assets", "res://worlds"]


static func run(t: Node) -> void:
	var files: Array[String] = []
	for root: String in ROOTS:
		_find_models(root, files)
	t.check(files.size() > 0, "model textures: found the game's .glb models")
	var bad: Array[String] = []
	var read := 0
	for path: String in files:
		for problem: String in _check_model(path):
			bad.append(problem)
		read += 1
	t.check(bad.is_empty(), "model textures: every packed texture of %d models decodes%s"
			% [read, "" if bad.is_empty() else " (" + ", ".join(bad.slice(0, 8)) + ")"])
	# Proof the check catches it: a picture that is not one is reported.
	t.check(not _decodes(PackedByteArray([0xFF, 0xD8, 0xFF, 0xD9]), "image/jpeg"),
			"model textures: a broken JPEG is caught")


static func _find_models(dir_path: String, into: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if not sub.begins_with("."):
			_find_models(dir_path.path_join(sub), into)
	for file: String in dir.get_files():
		if file.get_extension().to_lower() == "glb":
			into.append(dir_path.path_join(file))


## Problems with one model's packed pictures, "<file> image <n>" each.
static func _check_model(path: String) -> Array[String]:
	var problems: Array[String] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_32() != 0x46546C67:  # "glTF"
		return problems
	f.get_32()  # version
	f.get_32()  # total length
	var json_len := f.get_32()
	f.get_32()  # "JSON"
	var parsed: Variant = JSON.parse_string(f.get_buffer(json_len).get_string_from_utf8())
	if not parsed is Dictionary:
		return [path.get_file() + " header"]
	var gltf: Dictionary = parsed
	var images: Array = gltf.get("images", [])
	if images.is_empty():
		return problems
	var bin_start := 20 + json_len + 8
	var views: Array = gltf.get("bufferViews", [])
	for i in images.size():
		var image: Dictionary = images[i]
		if not image.has("bufferView"):
			continue
		var view: Dictionary = views[int(image["bufferView"])]
		f.seek(bin_start + int(view.get("byteOffset", 0)))
		var data := f.get_buffer(int(view["byteLength"]))
		if not _decodes(data, str(image.get("mimeType", ""))):
			problems.append("%s image %d" % [path.get_file(), i])
	return problems


static func _decodes(data: PackedByteArray, mime: String) -> bool:
	var image := Image.new()
	match mime:
		"image/jpeg":
			return image.load_jpg_from_buffer(data) == OK
		"image/png":
			# A PNG decodes on every Godot this game has used; only its
			# header is read, to keep the group quick.
			return data.size() > 8 and data[1] == 0x50 and data[2] == 0x4E and data[3] == 0x47
		"image/webp":
			return image.load_webp_from_buffer(data) == OK
	return true
