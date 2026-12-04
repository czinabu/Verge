extends RefCounted
## `--holo-survey-only`: lists every floating label `Look` gave a plate, in
## the base (fully upgraded), the Concourse and each world, with the size its
## words and its plate are drawn at in the world. Prints one line a label
## and writes `<dir>/holo_survey.txt`.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var lines: Array[String] = []
	var only := ""
	var at := args.find("--place")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	if only == "" or only == "base":
		var base := HomeBase.new()
		base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full(), BasePlan.clean(null))
		v.add_child(base)
		await v._settle(30)
		lines.append_array(_survey("base", base))
		base.queue_free()
		await v._settle(4)
	var places: Array = [["plaza", Worlds.social_world()]]
	for id: String in ["ashfront", "frostline", "marsh", "dunes", "meridian", "rift", "range"]:
		places.append([id, Worlds.get_world(id)])
	for place: Array in places:
		if only != "" and only != place[0]:
			continue
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(place[1], 7)
		if place[0] == "plaza":
			var view: CanvasLayer = load("res://core/social/plaza_view.gd").new()
			view.setup(raid, {"ashfront": 1, "frostline": 2, "meridian": 3}, {})
			raid.add_child(view)
		await v._settle(40)
		lines.append_array(_survey(str(place[0]), raid))
		raid.queue_free()
		await v._settle(4)
	var file := FileAccess.open(out_dir.path_join("holo_survey.txt"), FileAccess.WRITE)
	for line in lines:
		file.store_line(line)
		print(line)


static func _survey(place: String, root: Node) -> Array[String]:
	var out: Array[String] = []
	for node: Variant in root.find_children("*", "Label3D", true, false):
		var label := node as Label3D
		var plate := label.get_node_or_null(HoloText.PLATE_NAME) as MeshInstance3D
		if plate == null or not plate.visible:
			continue
		var s := label.global_transform.basis.get_scale().x
		var words := HoloText.words_size(label) * s
		var quad := (plate.mesh as QuadMesh).size
		var billboard := label.billboard != BaseMaterial3D.BILLBOARD_DISABLED
		var drawn := quad * s
		var line_h := label.font_size * label.pixel_size * s
		var flag := ""
		if billboard and absf(s - 1.0) > 0.05:
			flag += " SCALED"
		if drawn.x * drawn.y > 6.0:
			flag += " BIG"
		if line_h < 0.12:
			flag += " SMALL"
		out.append("%s\t%s\t\"%s\"\tscale %.3f\tline %.2f m\twords %.2fx%.2f\tplate %.2fx%.2f%s\t%s" % [
			place, "bb" if billboard else "flat", label.text.get_slice("\n", 0).left(28), s, line_h,
			words.x, words.y, drawn.x, drawn.y, flag, str(root.get_path_to(label))])
	return out
