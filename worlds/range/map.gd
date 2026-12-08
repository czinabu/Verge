extends Node3D
## The Test Range's map: a flat square of concrete with its floor at the
## origin (no `Terrain`, no horizon, no scatter), so it builds and bakes in a
## moment. Everything stands round the stage, where players arrive facing
## north (-Z):
##   - the stage at `STAGE`, with grid markings on the ground (a line every
##     metre on the pad round it, every `GRID_STEP` beyond, drawn only where
##     `Look` draws), so distances read off a render;
##   - a lane of target dummies straight ahead at `DUMMY_RANGES` metres, and
##     a line of them across at 8 m ("spawn_guard", faction "dummy");
##   - cover walls to the west, low (waist) and high (head), with a gap,
##     and a chest-high block to mantle;
##   - a ledge and a rooftop to the east, with a ramp up, for throws, drops
##     and take-offs;
##   - a roofed hall to the north-west, tall enough to fly a rig inside
##     ("indoors" marker), for hovering under a roof;
##   - bot pens far north-west (gunners) and north-east (blades), as
##     "spawn_bot" markers of those factions;
##   - a vehicle row to the south-east, one bay per vehicle in `ItemDB`
##     ("spawn_vehicle", "vehicle:<id>"), and racks by the stage ("rigs",
##     "guns", "kit" and "new" caches);
##   - the camera rig: "camera_rig" markers round the stage (meta "name"),
##     fixed spots for before-and-after renders (`tests/visual/range.gd`).
## Gameplay shapes are plain boxes that `Look` dresses; the grid is view
## only.

## Half the floor's side, in metres; a wall stands round it.
const HALF := 90.0
## Where players arrive and what the camera rig looks at.
const STAGE := Vector3(0.0, 0.0, 20.0)
## The fine grid's pad round the stage (half its side) and the coarse step.
const PAD := 20.0
const GRID_STEP := 5.0
## Target dummies straight ahead of the stage, by distance.
const DUMMY_RANGES := [10.0, 25.0, 50.0, 80.0]
## Cover walls: size, then centre on the floor (x, z).
const WALLS := [
	[Vector3(4.0, 1.0, 0.5), Vector2(-22.0, 14.0)],
	[Vector3(4.0, 2.2, 0.5), Vector2(-16.0, 14.0)],
	[Vector3(4.0, 1.0, 0.5), Vector2(-22.0, 4.0)],
	[Vector3(4.0, 2.2, 0.5), Vector2(-16.0, 4.0)],
	[Vector3(0.5, 2.2, 4.0), Vector2(-28.0, 9.0)],
	# Chest high and deep: mantled onto (`Actor._try_vault`), where the
	# waist-high walls are vaulted.
	[Vector3(3.0, 1.3, 3.0), Vector2(-22.0, -4.0)],
]
## The ledge (a step up) and the rooftop: centre on the floor and size.
const LEDGE_AT := Vector2(22.0, 10.0)
const LEDGE_SIZE := Vector3(8.0, 3.0, 8.0)
const ROOF_AT := Vector2(34.0, 10.0)
const ROOF_SIZE := Vector3(10.0, 8.0, 10.0)
## The hall: centre on the floor, inside size (across, up, deep). Its door
## faces the stage (south).
const HALL_AT := Vector2(-34.0, -30.0)
const HALL_SIZE := Vector3(24.0, 9.0, 24.0)
const HALL_DOOR := 6.0
## The bot pens and the vehicle row.
const GUNNER_PEN := Vector2(-55.0, -60.0)
const BLADE_PEN := Vector2(55.0, -60.0)
const BAYS_FROM := Vector2(30.0, 45.0)
const BAY_STEP := 9.0
## The camera rig: name, then offset from the stage (x right, z toward the
## camera's side, the stage faces -Z) and the height it looks at.
const RIG := [
	["front", Vector3(1.4, 1.5, -3.4), 1.2],
	["side", Vector3(3.6, 1.3, 0.0), 1.1],
	["back", Vector3(-1.0, 1.9, 3.6), 1.3],
	["high", Vector3(5.0, 6.0, -5.0), 0.9],
	["wide", Vector3(9.0, 3.0, 9.0), 1.0],
]

var nav_region: NavigationRegion3D
var _floor_mat: Material
var _wall_mat: Material
var _metal_mat: Material


func _ready() -> void:
	_floor_mat = Look.surface("concrete", {"tint": Color(0.62, 0.62, 0.6), "grime": 0.15, "scale": 0.3})
	_wall_mat = Look.surface("concrete", {"tint": Color(0.5, 0.52, 0.55), "grime": 0.3, "scale": 0.3})
	_metal_mat = Look.surface("metal", {"tint": Color(0.45, 0.46, 0.48), "grime": 0.4, "scale": 0.3})
	# A plain, steady midday: the same light in every render.
	Look.atmosphere(self, {"sun_angles": Vector3(-50, 35, 0), "fog_density": 0.0008})
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Geometry"
	add_child(nav_region)
	_build_floor()
	_build_stage()
	_build_dummies()
	_build_cover()
	_build_heights()
	_build_hall()
	_build_pens()
	_build_bays()
	_build_rig()
	_dress()


func bake_navigation() -> void:
	var navmesh := NavigationMesh.new()
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = Actor.LAYER_WORLD
	navmesh.cell_size = 0.5
	navmesh.cell_height = 0.25
	navmesh.agent_radius = 0.5
	navmesh.agent_height = 1.75
	navmesh.agent_max_climb = 0.5
	navmesh.agent_max_slope = 42.0
	nav_region.navigation_mesh = navmesh
	nav_region.bake_navigation_mesh(false)


## The stage: where the camera rig looks, on the floor.
func stage() -> Vector3:
	return STAGE


## A camera rig spot by name: {at, look} in world space, or {} if none.
func rig_spot(rig_name: String) -> Dictionary:
	for marker in get_tree().get_nodes_in_group("camera_rig"):
		if is_ancestor_of(marker) and str(marker.get_meta("name", "")) == rig_name:
			return {"at": (marker as Node3D).global_position, "look": marker.get_meta("look") as Vector3}
	return {}


# --- Places ------------------------------------------------------------------

func _build_floor() -> void:
	_box(Vector3(HALF * 2.0, 1.0, HALF * 2.0), Vector3(0, -0.5, 0), _floor_mat)
	for side: Vector3 in [Vector3(0, 0, -HALF), Vector3(0, 0, HALF), Vector3(-HALF, 0, 0), Vector3(HALF, 0, 0)]:
		var size := Vector3(HALF * 2.0 + 1.0, 6.0, 1.0) if side.x == 0.0 else Vector3(1.0, 6.0, HALF * 2.0 + 1.0)
		_box(size, side + Vector3(0, 3.0, 0), _wall_mat).add_to_group("map_edge")


## Players arrive on the stage facing north, and the racks stand beside it.
func _build_stage() -> void:
	for i in 4:
		_marker("spawn_player", STAGE + Vector3((i - 1.5) * 1.5, 0.05, 0.0))
	var racks := ["rigs", "guns", "kit", "new"]
	for i in racks.size():
		_marker("spawn_cache", STAGE + Vector3(-6.0 + i * 1.6, 0.1, 5.0)).set_meta("loot_source", racks[i])


## Dummies down the lane ahead and a line of them across nearer in.
func _build_dummies() -> void:
	for metres: float in DUMMY_RANGES:
		_dummy(STAGE + Vector3(0, 0, -metres))
	for x: float in [-6.0, -3.0, 3.0, 6.0]:
		_dummy(STAGE + Vector3(x, 0, -8.0))


func _dummy(at: Vector3) -> void:
	var marker := _marker("spawn_guard", at)
	marker.set_meta("faction", "dummy")
	marker.set_meta("radius", 0.5)
	# Back in plain view soon after it falls (`WorldDef.guard_respawn_time`).
	marker.set_meta("refill_clear", 0.0)


func _build_cover() -> void:
	for wall: Array in WALLS:
		var size: Vector3 = wall[0]
		var at: Vector2 = wall[1]
		_box(size, Vector3(at.x, size.y * 0.5, at.y), _wall_mat)


## A ledge you can climb by its ramp, and a rooftop beyond with a ramp of
## its own, to throw, drop and take off from.
func _build_heights() -> void:
	_box(LEDGE_SIZE, Vector3(LEDGE_AT.x, LEDGE_SIZE.y * 0.5, LEDGE_AT.y), _wall_mat)
	_ramp(Vector3(LEDGE_AT.x - LEDGE_SIZE.x * 0.5, LEDGE_SIZE.y, LEDGE_AT.y), Vector3.LEFT, 9.0, 3.0)
	_box(ROOF_SIZE, Vector3(ROOF_AT.x, ROOF_SIZE.y * 0.5, ROOF_AT.y), _wall_mat)
	_ramp(Vector3(ROOF_AT.x, ROOF_SIZE.y, ROOF_AT.y + ROOF_SIZE.z * 0.5), Vector3.BACK, 12.0, 3.0)
	# A parapet on the roof's far edge, to throw over.
	_box(Vector3(0.4, 1.0, ROOF_SIZE.z), Vector3(ROOF_AT.x + ROOF_SIZE.x * 0.5 - 0.2, ROOF_SIZE.y + 0.5, ROOF_AT.y), _wall_mat)
	_marker("range_ledge", Vector3(LEDGE_AT.x, LEDGE_SIZE.y, LEDGE_AT.y))
	_marker("range_roof", Vector3(ROOF_AT.x, ROOF_SIZE.y, ROOF_AT.y))


## The hall: four walls, a door facing the stage and a flat roof, tall
## enough to fly under.
func _build_hall() -> void:
	var w := HALL_SIZE.x
	var d := HALL_SIZE.z
	var h := HALL_SIZE.y
	var t := 0.6
	var at := Vector3(HALL_AT.x, 0.0, HALL_AT.y)
	_box(Vector3(w + t * 2.0, h, t), at + Vector3(0, h * 0.5, -d * 0.5 - t * 0.5), _wall_mat)
	_box(Vector3(t, h, d), at + Vector3(-w * 0.5 - t * 0.5, h * 0.5, 0), _wall_mat)
	_box(Vector3(t, h, d), at + Vector3(w * 0.5 + t * 0.5, h * 0.5, 0), _wall_mat)
	var side := (w - HALL_DOOR) * 0.5 + t
	for s: float in [-1.0, 1.0]:
		_box(Vector3(side, h, t), at + Vector3(s * (HALL_DOOR * 0.5 + side * 0.5), h * 0.5, d * 0.5 + t * 0.5), _wall_mat)
	var lintel := h - 4.0
	_box(Vector3(HALL_DOOR, lintel, t), at + Vector3(0, h - lintel * 0.5, d * 0.5 + t * 0.5), _wall_mat)
	_box(Vector3(w + t * 2.0, t, d + t * 2.0), at + Vector3(0, h + t * 0.5, 0), _metal_mat)
	var room := _marker("indoors", at)
	room.set_meta("size", HALL_SIZE)
	room.set_meta("heat", 0.0)
	room.set_meta("leak", 0.0)
	_marker("range_hall", at)
	if Look.enabled:
		var lamp := OmniLight3D.new()
		lamp.position = at + Vector3(0, h - 1.0, 0)
		lamp.omni_range = w
		lamp.light_energy = 1.2
		add_child(lamp)


## The pens: bots of each kind come from here (`WorldDef.bot_count` is 0,
## so only on purpose: the console's `bots`, or a test's `_add_bot`).
func _build_pens() -> void:
	for pen: Array in [[GUNNER_PEN, "gunners"], [BLADE_PEN, "blades"]]:
		var at: Vector2 = pen[0]
		for i in 3:
			_marker("spawn_bot", Vector3(at.x + (i - 1) * 3.0, 0.05, at.y)).set_meta("faction", pen[1])


## One bay per vehicle the game knows, in a row facing north.
func _build_bays() -> void:
	var ids := ItemDB.all_ids().filter(func(item: String) -> bool: return ItemDB.has_tag(item, "vehicle"))
	ids.sort()
	for i in ids.size():
		var bay := _marker("spawn_vehicle", Vector3(BAYS_FROM.x + (i % 6) * BAY_STEP, 0.5, BAYS_FROM.y + floorf(i / 6.0) * 14.0))
		bay.set_meta("loot_source", "vehicle:" + str(ids[i]))
		bay.set_meta("bay", str(ids[i]))


## The fixed camera spots round the stage.
func _build_rig() -> void:
	for spot: Array in RIG:
		var marker := _marker("camera_rig", STAGE + (spot[1] as Vector3))
		marker.set_meta("name", spot[0])
		marker.set_meta("look", STAGE + Vector3(0, float(spot[2]), 0))


## View only: the measuring grid on the floor, one mesh. Its lines sit a
## hair above the floor and never collide.
func _dress() -> void:
	if not Look.enabled:
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := 0.01
	var bright := Color(0.95, 0.78, 0.25)
	var faint := Color(0.55, 0.5, 0.36)
	var steps := int(HALF / GRID_STEP)
	for i in range(-steps, steps + 1):
		var at := i * GRID_STEP
		var wide := 0.2 if i % 5 == 0 else 0.1
		_strip(mesh, Vector3(at, lift, -HALF), Vector3(at, lift, HALF), wide, bright)
		_strip(mesh, Vector3(-HALF, lift, at), Vector3(HALF, lift, at), wide, bright)
	for i in range(int(-PAD), int(PAD) + 1):
		if i % int(GRID_STEP) == 0:
			continue
		_strip(mesh, STAGE + Vector3(i, lift, -PAD), STAGE + Vector3(i, lift, PAD), 0.05, faint)
		_strip(mesh, STAGE + Vector3(-PAD, lift, i), STAGE + Vector3(PAD, lift, i), 0.05, faint)
	mesh.surface_end()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var grid := MeshInstance3D.new()
	grid.name = "Grid"
	grid.mesh = mesh
	grid.material_override = mat
	grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grid)


## A flat strip from `a` to `b`, `wide` metres across, facing up, in `color`.
func _strip(mesh: ImmediateMesh, a: Vector3, b: Vector3, wide: float, color: Color) -> void:
	var across := (b - a).cross(Vector3.UP).normalized() * wide * 0.5
	for p: Vector3 in [a - across, b - across, b + across, a - across, b + across, a + across]:
		mesh.surface_set_normal(Vector3.UP)
		mesh.surface_set_color(color)
		mesh.surface_add_vertex(p)


# --- Helpers -----------------------------------------------------------------

func _marker(group: String, at: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.add_to_group(group)
	marker.position = at
	add_child(marker)
	return marker


## A ramp from `top` (the top of a wall's face, on the floor plan) out
## along `out` (flat) for `run` metres down to the floor.
func _ramp(top: Vector3, out: Vector3, run: float, wide: float) -> void:
	var length := Vector2(run, top.y).length()
	var body := _box(Vector3(length, 0.3, wide), top + out * run * 0.5 - Vector3(0, top.y * 0.5 + 0.1, 0), _metal_mat)
	var along := (-out * run + Vector3.UP * top.y).normalized()
	var side := Vector3.UP.cross(out).normalized()
	body.basis = Basis(along, side.cross(along), side)


## A solid greybox block (collision and a mesh `Look` dresses).
func _box(size: Vector3, at: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	body.add_child(mesh_node)
	nav_region.add_child(body)
	return body
