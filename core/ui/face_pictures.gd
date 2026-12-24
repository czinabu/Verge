class_name FacePictures
extends PictureSheet
## Small portraits of people for the phone's lists
## (docs/systems/ui-phone-watch.md): the person's own body (`Look.character`)
## with the look they wear, head and shoulders, photographed once a look.
## Bare headed: a helmet belongs to what they carry today, a face to them.

const Human := preload("res://core/visual/human.gd")
const ShowForm := preload("res://core/visual/show_form.gd")

## A portrait on the sheet, in pixels: about twice the size a row shows it.
const CELL := Vector2i(128, 128)
const COLUMNS := 8
const ROOM := 64
## The camera: how far off, how far round to the side, how narrow, and how
## far over the "Head" bone the picture's middle is.
const CAMERA_AT := 2.4
const TURN := 0.42
const VIEW := 10.5
const OVER_NECK := 0.045
## What of a look its portrait does not show.
const UNSEEN := ["paints", "trail", "drawn"]

static var _shared: FacePictures



## The one sheet the whole game shares, made on first use. Null headless.
static func shared(tree: SceneTree) -> FacePictures:
	if DisplayServer.get_name() == "headless" or tree == null:
		return null
	if not is_instance_valid(_shared):
		_shared = FacePictures.new()
		_shared.name = "FacePictures"
		tree.root.add_child.call_deferred(_shared)
	return _shared


## The picture of `look` (an appearance): two people who look the same
## share one, and a changed look is a new one.
static func id_of(look: Dictionary) -> String:
	if look.is_empty():
		return ""
	var seen := Human.sanitize(look)
	for key: String in UNSEEN:
		seen.erase(key)
	return JSON.stringify(seen)


func _init() -> void:
	super(CELL, COLUMNS, ROOM)


func _furnish(room: SubViewport, camera: Camera3D) -> void:
	ItemPictures.ItemCard.Preview.light(room)
	camera.fov = VIEW
	camera.near = 0.1
	camera.far = CAMERA_AT * 2.0


func _files(id: String) -> Array:
	return [Human.rig_path(JSON.parse_string(id)["build"])]


func _make(id: String) -> Node3D:
	var made: Dictionary = Look.character(Look.DEFAULT_SKIN, Human.sanitize(JSON.parse_string(id)))
	if made.is_empty():
		return null
	var model: Node3D = made["model"]
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	ShowForm.pose(model, skeleton)
	var neck := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var up: Node = skeleton
	while up != model:
		neck = (up as Node3D).transform * neck
		up = up.get_parent()
	model.position = -neck - Vector3(0, OVER_NECK, 0)
	var camera := _studio.get_camera_3d()
	camera.position = Vector3(sin(TURN), 0.0, cos(TURN)) * CAMERA_AT
	camera.rotation = Vector3(0, TURN, 0)
	return model


## A person's portrait: their face, or their initials until they have been
## seen. `tint` is its edge, and `faded` greys someone who is not here.
class Portrait:
	extends PictureSheet.Thumb

	const CUT := 0.16
	const BACK := Color(0.1, 0.13, 0.15)

	var initials := ""
	var tint := Color.WHITE
	var faded := false
	var font: Font

	func _init(who: String, look: Dictionary, side: float) -> void:
		super(FacePictures.id_of(look))
		name = "Portrait"
		initials = FacePictures.initials_of(who)
		custom_minimum_size = Vector2(side, side)

	func sheet() -> PictureSheet:
		return FacePictures.shared(get_tree())

	func _draw() -> void:
		var cut := size.x * CUT
		var shape := PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, size.y - cut),
				Vector2(size.x - cut, size.y), Vector2(0, size.y), Vector2(0, cut)])
		draw_colored_polygon(shape, BACK)
		var ink := Color(0.5, 0.5, 0.5) if faded else Color.WHITE
		var from := region()
		if from.has_area():
			var page := sheet().texture()
			var uvs := PackedVector2Array()
			for at in shape:
				uvs.append((from.position + at / size * from.size) / page.get_size())
			draw_polygon(shape, PackedColorArray([ink]), uvs, page)
		elif initials != "":
			var face := font if font != null else get_theme_default_font()
			var tall := int(size.y * 0.42)
			var wide := face.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
			draw_string(face, Vector2((size.x - wide) * 0.5, size.y * 0.5 + tall * 0.36), initials,
					HORIZONTAL_ALIGNMENT_LEFT, -1, tall, Color(ink, 0.85))
		var edge := shape.duplicate()
		edge.append(shape[0])
		draw_polyline(edge, tint, 2.0, true)


## "Ilse Tarn" is IT, "Vex" is V.
static func initials_of(who: String) -> String:
	var out := ""
	for word in who.split(" ", false).slice(0, 2):
		out += word.left(1).to_upper()
	return out
