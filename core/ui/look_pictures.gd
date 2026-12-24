extends PictureSheet
## Small pictures of whole looks for the Mirror app's saved looks
## (docs/systems/ui-phone-watch.md): the person's own body from boots to
## hair, standing, in the clothes and colours of the look.
##
## Load with `const LookPictures := preload("res://core/ui/look_pictures.gd")`.

const Human := preload("res://core/visual/human.gd")
const ShowForm := preload("res://core/visual/show_form.gd")

## A picture on the sheet, in pixels: about twice the size a card shows it.
const CELL := Vector2i(128, 256)
const COLUMNS := 6
const ROOM := 18
## The camera: how far off, how far round to the side, how narrow, and the
## height it looks at.
const CAMERA_AT := 6.0
const TURN := 0.35
const VIEW := 19.0
const MIDDLE := 0.93

static var _shared: PictureSheet


## The one sheet the whole game shares, made on first use. Null headless.
static func shared(tree: SceneTree) -> PictureSheet:
	if DisplayServer.get_name() == "headless" or tree == null:
		return null
	if not is_instance_valid(_shared):
		_shared = new()
		_shared.name = "LookPictures"
		tree.root.add_child.call_deferred(_shared)
	return _shared


func _init() -> void:
	super(CELL, COLUMNS, ROOM)


func _furnish(room: SubViewport, camera: Camera3D) -> void:
	ItemPictures.ItemCard.Preview.light(room)
	camera.fov = VIEW
	camera.near = 0.1
	camera.far = CAMERA_AT * 2.0
	camera.position = Vector3(sin(TURN) * CAMERA_AT, MIDDLE, cos(TURN) * CAMERA_AT)
	camera.rotation = Vector3(0, TURN, 0)


func _files(id: String) -> Array:
	return [Human.rig_path(JSON.parse_string(id)["build"])]


func _make(id: String) -> Node3D:
	var made: Dictionary = Look.character(Look.DEFAULT_SKIN, Human.sanitize(JSON.parse_string(id)))
	if made.is_empty():
		return null
	var model: Node3D = made["model"]
	ShowForm.pose(model, model.find_child("Skeleton3D", true, false) as Skeleton3D)
	return model


## A place for a saved look: its picture, or a "+" on the place the next one
## would take, or an empty outline.
class Card:
	extends PictureSheet.Thumb

	signal tapped

	const CUT := 9.0
	const BACK := Color(0.08, 0.1, 0.115)

	## The look here is the one worn.
	var worn := false
	## Nothing here yet, and a tap would keep the look worn.
	var adds := false
	var tint := Color.WHITE
	var _hover := false

	func _init(look: Dictionary, wide: float) -> void:
		super(FacePictures.id_of(look))
		name = "SavedLook"
		custom_minimum_size = Vector2(wide, wide * CELL.y / CELL.x)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_set_hover.bind(true))
		mouse_exited.connect(_set_hover.bind(false))

	func sheet() -> PictureSheet:
		return load("res://core/ui/look_pictures.gd").shared(get_tree())

	func _set_hover(on: bool) -> void:
		_hover = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			tapped.emit()

	func _draw() -> void:
		var shape := PackedVector2Array([Vector2(CUT, 0), Vector2(size.x, 0), Vector2(size.x, size.y - CUT),
				Vector2(size.x - CUT, size.y), Vector2(0, size.y), Vector2(0, CUT)])
		var live := id != "" or adds
		draw_colored_polygon(shape, BACK.lerp(tint, 0.28 if worn else 0.12 if _hover and live else 0.0))
		super()
		if adds:
			var middle := size * 0.5
			for arm: Vector2 in [Vector2(9, 0), Vector2(0, 9)]:
				draw_line(middle - arm, middle + arm, tint, 2.5)
		var edge := shape.duplicate()
		edge.append(shape[0])
		draw_polyline(edge, Color(tint, 1.0 if worn else 0.6 if live else 0.18), 2.0, true)
