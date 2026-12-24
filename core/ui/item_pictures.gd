class_name ItemPictures
extends Node
## Small colour pictures of items for the console lists
## (docs/systems/ui-phone-watch.md): each item's own model
## (`ItemCard.model_for`) is built once, photographed in a tiny studio and
## printed onto one sheet every list draws from, then let go. So a list of
## fifty rows costs fifty bits of one texture, never fifty models, and a
## screen opened again has its pictures at once. A picture is made only when
## a row that can be seen asks for it, one at a time, over a few frames, with a
## weapon's big files loaded on a thread first (`Look.weapon_files`); the
## printing stays on the graphics card (nothing is read back). View only:
## headless there is no sheet, and `shared` is null.

const ItemCard := preload("res://core/ui/item_card.gd")
const WatchModels := preload("res://core/ui/watch_models.gd")

## A picture on the sheet, in pixels: twice the size a row shows it at.
const CELL := Vector2i(176, 88)
const COLUMNS := 12
const PER_METRE := 100.0
const CAMERA_AT := 6.0
## How much of its picture a model fills.
const FILL := 0.92
## Rows this close to a list's window have theirs made too, in pixels.
const AHEAD := 120.0
## The print replaces what its cell held, clear glass and all.
const PRINT_SHADER := "shader_type canvas_item;\nrender_mode unshaded, blend_disabled;"

## `id`'s picture is on the sheet.
signal printed(id: String)

static var _shared: ItemPictures

var _studio: SubViewport
var _sheet: SubViewport
var _print: TextureRect
## Item id -> its cell's number, once printed.
var _cells := {}
## The `Thumb`s waiting for a picture.
var _waiting: Array = []
## The item in the studio, its model, and how far along it is (0 none, 1
## built, 2 photographed, 3 printed, 4 its files still loading).
var _id := ""
var _model: Node3D
var _step := 0
## The files being loaded for it, and those loaded, kept until it is built.
var _loading: Array[String] = []
var _loaded: Array[Resource] = []


## The one sheet the whole game shares, made on first use. Null headless.
static func shared(tree: SceneTree) -> ItemPictures:
	if DisplayServer.get_name() == "headless" or tree == null:
		return null
	if not is_instance_valid(_shared):
		_shared = ItemPictures.new()
		_shared.name = "ItemPictures"
		tree.root.add_child.call_deferred(_shared)
	return _shared


func _init() -> void:
	_studio = SubViewport.new()
	_studio.size = CELL
	_studio.own_world_3d = true
	_studio.transparent_bg = true
	_studio.msaa_3d = Viewport.MSAA_4X
	_studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_studio)
	ItemCard.Preview.light(_studio)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CELL.y / PER_METRE
	camera.position = Vector3(0, 0, CAMERA_AT)
	camera.near = 0.1
	camera.far = CAMERA_AT * 2.0
	camera.current = true
	_studio.add_child(camera)
	_sheet = SubViewport.new()
	_sheet.size = Vector2i(COLUMNS, ceili(ItemDB.all_ids().size() / float(COLUMNS))) * CELL
	_sheet.disable_3d = true
	_sheet.transparent_bg = true
	_sheet.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_sheet.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sheet)
	var shader := Shader.new()
	shader.code = PRINT_SHADER
	var ink := ShaderMaterial.new()
	ink.shader = shader
	_print = TextureRect.new()
	_print.size = CELL
	_print.material = ink
	_print.texture = _studio.get_texture()
	_sheet.add_child(_print)


func texture() -> Texture2D:
	return _sheet.get_texture()


## Where `id`'s picture is on the sheet, in pixels; empty until printed.
func region(id: String) -> Rect2:
	if not _cells.has(id):
		return Rect2()
	return Rect2(_corner(_cells[id]), CELL)


## Has the picture a `Thumb` shows made, once the row can be seen.
func want(thumb: Thumb) -> void:
	if thumb not in _waiting:
		_waiting.append(thumb)
	set_process(true)


func _process(_delta: float) -> void:
	match _step:
		4:
			if _files_ready():
				_build()
			return
		1:
			# `Look` has dressed it by now.
			_studio.render_target_update_mode = SubViewport.UPDATE_ONCE
			_step = 2
			return
		2:
			_print.position = _corner(_cells.size())
			_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
			_step = 3
			return
		3:
			_cells[_id] = _cells.size()
			_model.queue_free()
			_model = null
			_step = 0
			printed.emit(_id)
	var next := _next()
	if next != "":
		_load(next)
	elif _waiting.is_empty():
		set_process(false)


## The first item waited for by a row that can be seen, or "".
func _next() -> String:
	_waiting = _waiting.filter(func(thumb: Variant) -> bool:
		return is_instance_valid(thumb) and thumb.is_visible_in_tree() and not _cells.has(thumb.item_id))
	for thumb: Thumb in _waiting:
		if thumb.near_window(AHEAD):
			return thumb.item_id
	return ""


func _load(id: String) -> void:
	_id = id
	_step = 4
	for path in Look.weapon_files(id):
		if ResourceLoader.load_threaded_request(path) == OK:
			_loading.append(path)
	if _loading.is_empty():
		_build()


func _files_ready() -> bool:
	for path: String in _loading.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_loading.erase(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_loaded.append(ResourceLoader.load_threaded_get(path))
	return _loading.is_empty()


func _build() -> void:
	_model = Node3D.new()
	_studio.add_child(_model)
	var model: Node3D = ItemCard.model_for(_id)
	if model != null:
		_model.add_child(WatchModels.laid(model, _id, Vector2(CELL) * FILL / PER_METRE))
	_loaded.clear()
	_step = 1


func _corner(cell: int) -> Vector2:
	return Vector2(cell % COLUMNS, cell / COLUMNS) * Vector2(CELL)


## An item's picture in a row. Blank until its picture is printed.
class Thumb:
	extends Control

	const SIZE := Vector2(CELL) * 0.5

	var item_id := "":
		set(value):
			item_id = value
			queue_redraw()
	var _window: ScrollContainer

	func _init(id := "") -> void:
		name = "Picture"
		item_id = id
		custom_minimum_size = SIZE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _enter_tree() -> void:
		var up := get_parent()
		while up != null and not up is ScrollContainer:
			up = up.get_parent()
		_window = up as ScrollContainer

	## True where its list shows it now, or would within `ahead` pixels.
	func near_window(ahead: float) -> bool:
		return _window == null or _window.get_global_rect().grow(ahead).intersects(get_global_rect())

	# Drawn only while its page is on show, so a page nobody opens asks for
	# nothing.
	func _draw() -> void:
		var pictures := ItemPictures.shared(get_tree())
		if pictures == null or not ItemDB.has_item(item_id):
			return
		var from := pictures.region(item_id)
		if from.has_area():
			draw_texture_rect_region(pictures.texture(), Rect2(Vector2.ZERO, size), from)
			return
		if not pictures.printed.is_connected(_on_printed):
			pictures.printed.connect(_on_printed)
		pictures.want(self)

	func _on_printed(id: String) -> void:
		if id == item_id:
			queue_redraw()
