class_name PictureSheet
extends Node
## One texture of small colour pictures, made as they are asked for and drawn
## from by every row that shows one (docs/systems/ui-phone-watch.md). What a
## picture is of is the subclass's to say (`ItemPictures`: an item's model,
## `FacePictures`: a person's face): it is built once, photographed in a tiny
## studio and printed onto the sheet, then let go. So a list of fifty rows
## costs fifty bits of one texture, never fifty models, and a page opened
## again has its pictures at once. A picture is made only when a row that can
## be seen asks for it, one at a time, over a few frames, with its big files
## loaded on a thread first; the printing stays on the graphics card (nothing
## is read back). View only: headless there is no sheet.

## Rows this close to a list's window have theirs made too, in pixels.
const AHEAD := 120.0
## The print replaces what its cell held, clear glass and all.
const PRINT_SHADER := "shader_type canvas_item;\nrender_mode unshaded, blend_disabled;"

## `id`'s picture is on the sheet, or has just given up its place there.
signal printed(id: String)

## A picture on the sheet, in pixels, and how many the sheet holds.
var _cell: Vector2i
var _columns: int
var _room: int
var _studio: SubViewport
var _sheet: SubViewport
var _print: TextureRect
## Picture id -> its cell's number, once printed, oldest first.
var _cells := {}
## The `Thumb`s waiting for a picture.
var _waiting: Array = []
## What is in the studio, its model, and how far along it is (0 none, 1
## built, 2 photographed, 3 printed, 4 its files still loading).
var _id := ""
var _model: Node3D
var _step := 0
var _printing := 0
## The files being loaded for it, and those loaded, kept until it is built.
var _loading: Array[String] = []
var _loaded: Array[Resource] = []


func _init(cell: Vector2i, columns: int, room: int) -> void:
	_cell = cell
	_columns = columns
	_room = room
	_studio = SubViewport.new()
	_studio.size = cell
	_studio.own_world_3d = true
	_studio.transparent_bg = true
	_studio.msaa_3d = Viewport.MSAA_4X
	_studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_studio)
	var camera := Camera3D.new()
	camera.current = true
	_studio.add_child(camera)
	_furnish(_studio, camera)
	_sheet = SubViewport.new()
	_sheet.size = Vector2i(columns, ceili(room / float(columns))) * cell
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
	_print.size = cell
	_print.material = ink
	_print.texture = _studio.get_texture()
	_sheet.add_child(_print)


## Lights the studio and places its camera.
func _furnish(_room_view: SubViewport, _camera: Camera3D) -> void:
	pass


## The files `id`'s model needs, to load on a thread before it is built.
func _files(_picture: String) -> Array:
	return []


## The model to photograph for `id`, or null for a blank picture.
func _make(_picture: String) -> Node3D:
	return null


func texture() -> Texture2D:
	return _sheet.get_texture()


## Where `id`'s picture is on the sheet, in pixels; empty until printed.
func region(id: String) -> Rect2:
	if not _cells.has(id):
		return Rect2()
	return Rect2(_corner(_cells[id]), _cell)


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
			_printing = _free_cell()
			_print.position = _corner(_printing)
			_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE
			_step = 3
			return
		3:
			_cells[_id] = _printing
			_model.queue_free()
			_model = null
			_step = 0
			printed.emit(_id)
	var next := _next()
	if next != "":
		_load(next)
	elif _waiting.is_empty():
		set_process(false)


## A cell to print on: the next empty one, or on a full sheet the oldest
## picture's, whose rows are told (`printed`) so none shows the new one.
func _free_cell() -> int:
	if _cells.size() < _room:
		return _cells.size()
	var oldest: String = _cells.keys()[0]
	var cell: int = _cells[oldest]
	_cells.erase(oldest)
	printed.emit(oldest)
	return cell


## The first picture waited for by a row that can be seen, or "".
func _next() -> String:
	_waiting = _waiting.filter(func(thumb: Variant) -> bool:
		return is_instance_valid(thumb) and thumb.is_visible_in_tree() and not _cells.has(thumb.id))
	for thumb: Thumb in _waiting:
		if thumb.near_window(AHEAD):
			return thumb.id
	return ""


func _load(id: String) -> void:
	_id = id
	_step = 4
	for path: String in _files(id):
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
	var made := _make(_id)
	if made != null:
		_model.add_child(made)
	_loaded.clear()
	_step = 1


func _corner(cell: int) -> Vector2:
	return Vector2(cell % _columns, cell / _columns) * Vector2(_cell)


## A picture in a row. Blank until it is printed.
class Thumb:
	extends Control

	var id := "":
		set(value):
			id = value
			queue_redraw()
	var _window: ScrollContainer

	func _init(p_id := "") -> void:
		name = "Picture"
		id = p_id
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## The sheet it draws from, null where there is none (headless).
	func sheet() -> PictureSheet:
		return null

	func _enter_tree() -> void:
		var up := get_parent()
		while up != null and not up is ScrollContainer:
			up = up.get_parent()
		_window = up as ScrollContainer

	## True where its list shows it now, or would within `ahead` pixels.
	func near_window(ahead: float) -> bool:
		return _window == null or _window.get_global_rect().grow(ahead).intersects(get_global_rect())

	## Where the picture is on the sheet; empty until it is printed, which
	## this asks for. Called only as the row is drawn, so a page nobody opens
	## asks for nothing.
	func region() -> Rect2:
		var pictures := sheet()
		if pictures == null or id == "":
			return Rect2()
		var from := pictures.region(id)
		if not pictures.printed.is_connected(_on_printed):
			pictures.printed.connect(_on_printed)
		if not from.has_area():
			pictures.want(self)
		return from

	func _draw() -> void:
		var from := region()
		if from.has_area():
			draw_texture_rect_region(sheet().texture(), Rect2(Vector2.ZERO, size), from)

	func _on_printed(which: String) -> void:
		if which == id:
			queue_redraw()
