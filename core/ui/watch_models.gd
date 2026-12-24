extends SubViewport
## The watch hologram's small solid models of what you carry
## (docs/systems/ui-phone-watch.md "The layered card"): one picture sheet, in
## a small world of its own, that the card draws its pieces from. An item's
## model (`ItemCard.model_for`) is built the first time a page asks for it
## (`want`), at most one a frame, dressed as shaded light and laid side on in
## a cell of its own; the sheet is drawn again only then, never while the
## card just stands there. View only: headless there are no models, and
## `region` stays empty.
##
## Load with `const WatchModels := preload("res://core/ui/watch_models.gd")`.

const ItemCard := preload("res://core/ui/item_card.gd")

## An item's cell on the sheet, in pixels, and how the cells lie.
const CELL := Vector2i(264, 132)
const COLUMNS := 4
const ROWS := 6
## Pixels to one metre of the sheet's world, and how far off its camera is.
const PER_METRE := 100.0
const CAMERA_AT := 6.0
## How much of its cell a model fills.
const FILL := 0.94
## Every model is one thing to look at: solid, lit from up and to the left,
## pale on its upper edges and deep cyan down its sides.
const MODEL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// How pale the piece is in the world, so parts still tell apart.
instance uniform float tone = 0.5;
void fragment() {
	vec3 n = normalize(NORMAL);
	float lit = dot(n, normalize(vec3(-0.35, 0.85, 0.4))) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.004, 0.024, 0.034), vec3(0.055, 0.26, 0.32), smoothstep(0.1, 0.8, lit));
	c = mix(c, vec3(0.36, 0.78, 0.86), smoothstep(0.78, 1.0, lit));
	// Where two faces meet, a fine line of light, as on a carved thing.
	float crease = smoothstep(0.25, 0.9, length(fwidth(n)));
	ALBEDO = c * mix(0.85, 1.4, tone) + vec3(0.1, 0.3, 0.34) * crease;
}
"""

## Item id -> its cell's number.
var _cells := {}
## The ids drawn at least once, so their cells can be read.
var _drawn := {}
## The ids in the order they were last asked for, oldest first.
var _asked: Array[String] = []
var _holders := {}
var _queue: Array[String] = []
## Built last frame: dressed and drawn this one (`Look` dresses a model as it
## enters the tree).
var _fresh := ""
var _material: ShaderMaterial


func _init() -> void:
	name = "Models"
	size = Vector2i(CELL.x * COLUMNS, CELL.y * ROWS)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var shader := Shader.new()
	shader.code = MODEL_SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size.y / PER_METRE
	camera.position = Vector3(0, 0, CAMERA_AT)
	camera.near = 0.1
	camera.far = CAMERA_AT * 2.0
	camera.current = true
	add_child(camera)


## Has the models of `ids` built, the first of them first. Asking again for
## what is there costs nothing.
func want(ids: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for id: String in ids.slice(0, COLUMNS * ROWS):
		if _cells.has(id):
			_asked.erase(id)
			_asked.append(id)
		elif id not in _queue:
			_queue.append(id)


## Where `id`'s model is on the sheet, in pixels; empty until it is drawn.
func region(id: String) -> Rect2:
	if not _drawn.has(id):
		return Rect2()
	var at: int = _cells[id]
	return Rect2(Vector2(at % COLUMNS, at / COLUMNS) * Vector2(CELL), CELL)


func _process(_delta: float) -> void:
	if _fresh != "":
		if _holders.has(_fresh):
			_dress(_holders[_fresh])
			_drawn[_fresh] = true
			render_target_update_mode = SubViewport.UPDATE_ONCE
		_fresh = ""
	if not _queue.is_empty():
		_build(_queue.pop_front())


func _build(id: String) -> void:
	var cell := _cells.size()
	if cell >= COLUMNS * ROWS:
		# Full: the one longest unasked for gives up its cell.
		var old: String = _asked.pop_front()
		cell = _cells[old]
		_cells.erase(old)
		_drawn.erase(old)
		(_holders[old] as Node).queue_free()
		_holders.erase(old)
	_cells[id] = cell
	_asked.append(id)
	var holder := Node3D.new()
	_holders[id] = holder
	var middle := (Vector2(cell % COLUMNS, cell / COLUMNS) + Vector2(0.5, 0.5)) * Vector2(CELL) - Vector2(size) * 0.5
	holder.position = Vector3(middle.x, -middle.y, 0.0) / PER_METRE
	add_child(holder)
	var model: Node3D = ItemCard.model_for(id)
	if model == null:
		return
	# A hologram of the thing, not the thing: `Look` leaves it alone.
	model.remove_meta("display_item")
	# It hangs under the player it belongs to, so none of its pieces may
	# answer to a worn thing's name (a jetpack's heat gauge).
	for piece in model.find_children("*", "", true, false):
		piece.name = "Piece"
	holder.add_child(laid(model, id, Vector2(CELL) * FILL / PER_METRE))
	_fresh = id


## `model` centred, turned to show its best side and scaled to fit `room`
## (metres): a weapon side on, its muzzle to the right, anything else three
## quarters on. `ItemPictures` lays its models out the same way.
static func laid(model: Node3D, id: String, room: Vector2) -> Node3D:
	var lay := Node3D.new()
	lay.add_child(model)
	var box := ItemCard.Preview._bounds(model, lay)
	model.position -= box.get_center()
	var turn := Basis.IDENTITY
	if ItemDB.has_tag(id, "firearm") or ItemDB.has_tag(id, "melee"):
		match box.get_longest_axis_index():
			Vector3.AXIS_Y:
				turn = Basis(Vector3.BACK, -PI * 0.5)
			Vector3.AXIS_Z:
				turn = Basis(Vector3.UP, -PI * 0.5)
		# Its broad side to you: a blade is never seen edge on.
		var stood := (Transform3D(turn, Vector3.ZERO) * AABB(-box.size * 0.5, box.size)).size
		if stood.z > stood.y:
			turn = Basis(Vector3.RIGHT, PI * 0.5) * turn
		var tilt := 0.35 if ItemDB.has_tag(id, "melee") else 0.12
		turn = Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, 0.15) * turn
	else:
		var front := PI if ItemDB.has_tag(id, "helmet") or ItemDB.has_tag(id, "armor") or ItemDB.has_tag(id, "vehicle") else 0.0
		turn = Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.UP, front + 0.55)
	var seen := Transform3D(turn, Vector3.ZERO) * AABB(-box.size * 0.5, box.size)
	var grow := minf(room.x / maxf(seen.size.x, 0.001), room.y / maxf(seen.size.y, 0.001))
	# Deep things (a vehicle) stay inside the camera's reach.
	lay.transform = Transform3D(turn.scaled(Vector3.ONE * grow), Vector3.ZERO)
	return lay


## Draws everything under `holder` as shaded light, leaving out what is not a
## solid piece (sparks, words, glow cards) and any far-off stand-in mesh.
func _dress(holder: Node3D) -> void:
	for node in holder.find_children("*", "VisualInstance3D", true, false):
		var part := node as MeshInstance3D
		if part == null or part.visibility_range_begin > 0.0 or _is_glow(part):
			(node as VisualInstance3D).visible = false
			continue
		part.visibility_range_end = 0.0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.material_overlay = null
		var mat := part.get_active_material(0) as BaseMaterial3D if part.mesh != null and part.mesh.get_surface_count() > 0 else null
		var pale := sqrt(mat.albedo_color.get_luminance()) if mat != null else 0.5
		part.material_override = _material
		part.set_instance_shader_parameter("tone", clampf(pale, 0.0, 1.0))


static func _is_glow(part: MeshInstance3D) -> bool:
	if part.mesh == null or part.mesh.get_surface_count() == 0:
		return false
	var mat := part.get_active_material(0) as BaseMaterial3D
	return mat != null and (mat.blend_mode != BaseMaterial3D.BLEND_MODE_MIX \
			or mat.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED)
