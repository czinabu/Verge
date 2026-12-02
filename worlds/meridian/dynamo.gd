extends RefCounted
## Dynamo, Meridian's Circuit track (DESIGN.md section 9, "Circuit class"):
## a flat, 20 m wide road for the cars, the Kestrel and the Bastion, north
## of Coilrun's hairpin. Off the line the long Turbine Straight runs east
## past the pits for the Bastion; the fast Armature sweeper bends north,
## the Commutator loops back over the top, and the tight infield, the Spark
## esses and Brush Hairpin, is where the Kestrel wins it back before the
## run onto the straight again.
##
## The track is data like Coilrun's (`CONTROL`, `CHECKPOINTS`, `LINE`, all
## from `AT`); the road is laid along the same centre line with collision,
## so what you drive is what is judged. Wide enough for two cars to pass
## anywhere and three abreast on the straight. Lit like Coilrun at night:
## road lamps along it and lit signs back from it (`lamp_spots`,
## `sign_spots`), placed from the track alone so the server and a client
## stand the same solid poles. Gantry, arches and board carry the meta
## "track" so `RaceView` keeps them apart. Built by the map
## (`worlds/meridian/map.gd`); decoration only where `Look` is on.

const TRACK_ID := "dynamo"
const TRACK_NAME := "Dynamo"
const WIDTH := 20.0
const LAPS := 3
## Where the track's own coordinates start: the middle of the infield.
const AT := Vector3(160, 0, -220)
## The centre line's control points, clockwise, from `AT`.
const CONTROL := [
	Vector3(-100, 0, 130), Vector3(0, 0, 130), Vector3(90, 0, 130), Vector3(125, 0, 105), Vector3(130, 0, 50),
	Vector3(108, 0, 5), Vector3(118, 0, -40), Vector3(100, 0, -110), Vector3(45, 0, -140), Vector3(0, 0, -110),
	Vector3(-15, 0, -70), Vector3(24, 0, -52), Vector3(10, 0, -10), Vector3(45, 0, 25), Vector3(5, 0, 52),
	Vector3(-60, 0, 30), Vector3(-92, 0, -25), Vector3(-126, 0, -32), Vector3(-134, 0, 8), Vector3(-140, 0, 90),
]
const LINE := Vector3(-30, 0, 130)
const CHECKPOINTS := [Vector3(130, 0, 50), Vector3(45, 0, -140), Vector3(-60, 0, 30)]
## Pit row, south of the straight: the wall, the bays and where a finished
## racer is set down, from `AT`.
const PIT_WALL_Z := 144.0
const BAY_Z := 162.0
const PIT := Vector3(30, 0, 153)
## The car bays along pit row: four Kestrels then four Bastions.
const BAY_FROM := 0.0
const BAY_EVERY := 8.0
## The board past the bays, facing the straight.
const BOARD := Vector3(100, 0, 160)
## The stand on the infield side of the straight, facing the pits.
const STAND := Vector3(10, 0, 112.5)
const STAND_LENGTH := 120.0
const STAND_ROWS := 12
## The street dressing, as Coilrun's: road lamps spaced and set out as
## map.gd's `LAMP_EVERY` and `LAMP_OFF` say, on alternate sides, and lit
## signs from their own seed.
const STREET_SEED := 5303
## A circuit's floodlights (Caleb: "night time tracks need more light"):
## `FLOOD_COUNT` masts round the lap, `FLOOD_BACK` metres back from the
## road on the outside of the bend, `FLOOD_HEIGHT` tall, each throwing a
## wide pool on the road at night (`dress`). The mast is solid on every
## machine (a spectacle box); its light only where `Look` is on.
const FLOOD_COUNT := 16
const FLOOD_BACK := 14.0
const FLOOD_HEIGHT := 22.0
const FLOOD_ENERGY := 14.0
const FLOOD_REACH := 80.0
const FLOOD_COLOR := Color(0.92, 0.95, 1.0)
const SIGN_COUNT := 14
const BOARD_COUNT := 3
const SIGN_WORDS := ["DYNAMO", "HIGH VOLTAGE", "AMPS", "LIVE WIRE", "GRID", "CHARGE", "SPARK PLUGS", "MOTEL",
		"BODY SHOP", "ALL NIGHT", "TURBO", "OIL"]
const BOARD_WORDS := ["FOUR WHEELS · NO MERCY", "DYNAMO NIGHTS", "CIRCUIT CLASS"]
## The dead launch works' gantry crane east of the track (skyline.gd): no
## lamp or sign stands within `CRANE_CLEAR` of its middle.
const CRANE := Vector3(360, 0, -200)
const CRANE_CLEAR := 60.0
const LIME := Color(0.55, 1.0, 0.35)
## Centre line samples in each piece of the road's drawn top.
const ROAD_PIECE := 40
const KESTREL := Color(0.95, 0.55, 0.2)
const BASTION := Color(0.3, 0.8, 0.75)

var map: Node3D
var track: RaceTrack


func _init(p_map: Node3D) -> void:
	map = p_map


## The centre line's control points, in the world.
static func control() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: Vector3 in CONTROL:
		out.append(AT + p)
	return out


static func build_track() -> RaceTrack:
	var spots: Array[Vector3] = []
	for p: Vector3 in CHECKPOINTS:
		spots.append(AT + p)
	var t := RaceTrack.build(TRACK_ID, TRACK_NAME, control(), WIDTH, spots, AT + LINE, LAPS)
	t.race_class = "circuit"
	t.pit = AT + PIT
	return t


## Builds what the race needs everywhere, a server included: the road, the
## pits and their bays, the gantry, the arches and the board.
func build(p_track: RaceTrack) -> void:
	track = p_track
	_build_road()
	_build_pits()
	map.call("_build_gantry", track, TRACK_ID, LIME)
	map.call("_build_gates", track, TRACK_ID, LIME)


func _build_road() -> void:
	var road := Look.surface("asphalt", {"tint": Color(1.0, 1.0, 1.05), "grime": 0.1, "scale": 0.25, "blend": "concrete", "blend_amount": 0.45})
	# Damp, not soaked: a soaked road mirrors the black sky and the lamps
	# and floodlights pool on it unseen (Caleb: "hard to see").
	Look.wet_at_night(road, 0.35)
	# The road's top in pieces of `ROAD_PIECE` samples, so each piece is
	# lit by the lamps and floodlights near it (a renderer that lights an
	# object by a few lights only would leave one long road dark).
	var tops: Array[SurfaceTool] = []
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kerb_lit := SurfaceTool.new()
	kerb_lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kerb_white := SurfaceTool.new()
	kerb_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var pts := track.points
	var n := pts.size()
	var lift := Vector3(0, 0.06, 0)
	var half := WIDTH * 0.5
	for i in n:
		var j := (i + 1) % n
		var a := pts[i] + lift
		var b := pts[j] + lift
		var sa := track.side(i) * half
		var sb := track.side(j) * half
		var q := [a - sa, a + sa, b + sb, b - sb]
		if i % ROAD_PIECE == 0:
			tops.append(SurfaceTool.new())
			tops.back().begin(Mesh.PRIMITIVE_TRIANGLES)
		var top: SurfaceTool = tops.back()
		for v: Vector3 in [q[0], q[2], q[1], q[0], q[3], q[2]]:
			top.set_normal(Vector3.UP)
			top.set_uv(Vector2(v.x, v.z) * 0.25)
			top.add_vertex(v)
			faces.append(v)
		# Glowing edge lines.
		for s: float in [-1.0, 1.0]:
			var oa := track.side(i) * s * (half - 0.4)
			var ob := track.side(j) * s * (half - 0.4)
			var wa := track.side(i) * 0.2
			var wb := track.side(j) * 0.2
			var up := Vector3(0, 0.01, 0)
			var e := [a + oa - wa + up, a + oa + wa + up, b + ob + wb + up, b + ob - wb + up]
			for v: Vector3 in [e[0], e[2], e[1], e[0], e[3], e[2]]:
				lines.set_normal(Vector3.UP)
				lines.add_vertex(v)
		# Kerbs on the outside of the bends, lit and white by turns: flat,
		# so a car runs over them.
		var bend := track.forward(i).cross(track.forward((i + 6) % n)).y
		if absf(bend) > 0.1:
			var out := -signf(bend)
			var k0 := a + track.side(i) * out * half
			var k1 := b + track.side(j) * out * half
			var w0 := track.side(i) * out * 1.4
			var w1 := track.side(j) * out * 1.4
			var up := Vector3(0, 0.04, 0)
			var kerb := kerb_lit if (i / 2) % 2 == 0 else kerb_white
			for v: Vector3 in [k0 + up, k1 + up, k1 + w1 + up, k0 + up, k1 + w1 + up, k0 + w0 + up]:
				kerb.set_normal(Vector3.UP)
				kerb.add_vertex(v)
	var body := StaticBody3D.new()
	body.name = "DynamoRoad"
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	col.shape = shape
	body.add_child(col)
	for top in tops:
		top.generate_tangents()
		var top_node := MeshInstance3D.new()
		top_node.mesh = top.commit()
		top_node.mesh.surface_set_material(0, road)
		body.add_child(top_node)
	for spec: Array in [[lines, map.call("_glow", LIME, 2.5)], [kerb_lit, map.call("_glow", LIME, 1.6)],
			[kerb_white, map.call("_glow", Color(0.9, 0.9, 0.95), 0.6)]]:
		var mesh := (spec[0] as SurfaceTool).commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.mesh.surface_set_material(0, spec[1])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(node)
	map.nav_region.add_child(body)
	# The line and the grid boxes behind it, a car's length back.
	var line_i: int = track.gates[0].index
	map.call("_box", Vector3(WIDTH, 0.03, 1.0), pts[line_i] + Vector3(0, 0.08, 0), map.call("_glow", Color.WHITE, 3.0),
			track.heading(line_i), false)
	for slot in track.start_slots:
		map.call("_box", Vector3(3.0, 0.03, 0.3), slot.origin + slot.basis * Vector3(0, 0.08, -2.8),
				map.call("_glow", Color(0.9, 0.9, 1.0), 1.2), slot.basis.get_euler().y, false)


## The pits, south of the straight: a wall, the bays of stock cars facing
## the track, a tuning bench behind each car's bays, and the board.
func _build_pits() -> void:
	var dark := map.call("_metal", Color(0.14, 0.14, 0.17), 0.2) as Material
	map.call("_box", Vector3(90, 1.1, 0.8), AT + Vector3(BAY_FROM + 28.0, 0.55, PIT_WALL_Z),
			map.call("_metal", Color(0.5, 0.5, 0.55)))
	for k in 8:
		var x := BAY_FROM + k * BAY_EVERY
		var kestrel := k < 4
		var color: Color = KESTREL if kestrel else BASTION
		var marker := Marker3D.new()
		marker.add_to_group("spawn_vehicle")
		marker.set_meta("loot_source", "bay_kestrel" if kestrel else "bay_bastion")
		marker.position = AT + Vector3(x, 0.1, BAY_Z)
		map.add_child(marker)
		map.call("_box", Vector3(5.0, 0.04, 7.0), AT + Vector3(x, 0.03, BAY_Z), map.call("_glow", color, 0.8, 0.5), 0.0, false)
		var tag := Label3D.new()
		tag.text = "KESTREL" if kestrel else "BASTION"
		tag.font_size = 64
		tag.pixel_size = 0.009
		tag.modulate = color
		tag.position = AT + Vector3(x, 0.05, BAY_Z + 4.2)
		tag.rotation = Vector3(-PI / 2.0, PI, 0)
		map.add_child(tag)
	# The tuning benches, behind each car's bays.
	map.call("_tune_bench", AT + Vector3(BAY_FROM + 1.5 * BAY_EVERY, 0, BAY_Z + 7.0), TRACK_ID, "car_kestrel", KESTREL, 1.0)
	map.call("_tune_bench", AT + Vector3(BAY_FROM + 5.5 * BAY_EVERY, 0, BAY_Z + 7.0), TRACK_ID, "car_bastion", BASTION, 1.0)
	# The board on two legs past the bays, facing the track.
	var at := AT + BOARD
	for x: float in [-11.0, 11.0]:
		map.call("_box", Vector3(1.2, 16, 1.2), at + Vector3(x, 8, 0), dark)
	map.call("_box", Vector3(26, 13, 0.8), at + Vector3(0, 18, 0), dark)
	var screen := MeshInstance3D.new()
	screen.mesh = QuadMesh.new()
	screen.mesh.size = Vector2(25, 12)
	screen.mesh.material = map.call("_glow", Color(0.02, 0.05, 0.08), 0.6)
	screen.position = at + Vector3(0, 18, -0.45)
	screen.rotation.y = PI
	map.add_child(screen)
	var head := Label3D.new()
	head.text = "%s  ·  CIRCUIT  ·  TIME TRIAL" % TRACK_NAME.to_upper()
	head.font_size = 96
	head.pixel_size = 0.012
	head.modulate = LIME
	head.position = at + Vector3(0, 22.6, -0.5)
	head.rotation.y = PI
	map.add_child(head)
	var rows := Label3D.new()
	rows.name = "DynamoBoard"
	rows.add_to_group("race_board")
	rows.set_meta("track", TRACK_ID)
	rows.text = "No times yet"
	rows.font_size = 72
	rows.pixel_size = 0.012
	rows.line_spacing = 8
	rows.modulate = Color(0.6, 0.9, 1.0)
	rows.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.position = at + Vector3(0, 17.0, -0.5)
	rows.rotation.y = PI
	map.add_child(rows)


# --- The street dressing: solid poles everywhere, light where `Look` is on ------

## Whether a lamp or sign at `p` would stand in something already there:
## a gate's arch, the pits and board, the stand, the crane, or within
## `near_track` of Dynamo's road or `near_other` of another track's.
func _street_blocked(p: Vector3, near_track: float, near_other := 12.0) -> bool:
	for spot: Vector3 in CHECKPOINTS + [LINE]:
		if p.distance_to(AT + spot) < WIDTH + 6.0:
			return true
	var local := p - AT
	if local.x > BAY_FROM - 20.0 and local.x < BOARD.x + 18.0 and local.z > PIT_WALL_Z - 2.0 and local.z < BAY_Z + 16.0:
		return true
	if absf(local.x - STAND.x) < STAND_LENGTH * 0.5 + 6.0 and local.z < STAND.z + 4.0 and local.z > STAND.z - 30.0:
		return true
	if Vector2(p.x - CRANE.x, p.z - CRANE.z).length() < CRANE_CLEAR:
		return true
	for other: RaceTrack in map.call("race_tracks"):
		if other.id == TRACK_ID:
			if other.offset(p, other.locate(p)) < near_track:
				return true
		elif other.offset(p, other.locate(p)) < other.width * 0.5 + near_other:
			return true
	return false


## Where Dynamo's road lamps stand: every `LAMP_EVERY` metres along the
## line, on alternate sides, each turned so its head leans out over the road.
func lamp_spots() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var pts := track.points
	var step := maxi(int(float(map.get("LAMP_EVERY")) / RaceTrack.STEP), 1)
	var off := WIDTH * 0.5 + float(map.get("LAMP_OFF"))
	var k := 0
	for i in range(0, pts.size(), step):
		k += 1
		var side := track.side(i) * (1.0 if k % 2 == 0 else -1.0)
		var at := Vector3(pts[i].x, 0.0, pts[i].z) + side * off
		if _street_blocked(at, off - 0.6):
			continue
		out.append(Transform3D(Basis(Vector3.UP, atan2(-side.x, -side.z)), at))
	return out


## Dynamo's lit signs and long boards, back from the road and facing it,
## from their own seeded RNG (`STREET_SEED`), clear of the lamps, of each
## other and of the other tracks. The same shape as Coilrun's
## (map.gd `sign_spots`).
func sign_spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = STREET_SEED
	var lamps := lamp_spots()
	for mast: Transform3D in flood_spots():
		lamps.append(mast)
	var pts := track.points
	var neon: Array = map.get("NEON")
	var tries := 0
	while out.size() < SIGN_COUNT + BOARD_COUNT and tries < 2000:
		tries += 1
		var board := out.size() < BOARD_COUNT
		var i := rng.randi_range(0, pts.size() - 1)
		var side := track.side(i) * (1.0 if rng.randf() < 0.5 else -1.0)
		var width := rng.randf_range(24.0, 30.0) if board else rng.randf_range(6.0, 11.0)
		var back := WIDTH * 0.5 + (rng.randf_range(12.0, 18.0) if board else rng.randf_range(6.0, 12.0))
		var at := Vector3(pts[i].x, 0.0, pts[i].z) + side * back
		var lift := rng.randf_range(6.0, 8.0) if board else rng.randf_range(4.5, 11.0)
		var pick := rng.randi()
		if _street_blocked(at, back - 1.0, 8.0):
			continue
		# The whole face must stand clear of the road too.
		var along := track.forward(i) * width * 0.5
		if _street_blocked(at + along, back - 3.0, 4.0) or _street_blocked(at - along, back - 3.0, 4.0):
			continue
		var crowded := false
		for lamp: Transform3D in lamps:
			crowded = crowded or lamp.origin.distance_to(at) < width * 0.5 + 4.0
		for other: Dictionary in out:
			crowded = crowded or (other.at as Vector3).distance_to(at) < (width + float(other.width)) * 0.5 + 6.0
		if crowded:
			continue
		var posts: Array[float] = [0.0]
		if board:
			posts = [-width * 0.4, 0.0, width * 0.4]
		elif width > 8.0:
			posts = [-width * 0.3, width * 0.3]
		out.append({
			"at": at, "yaw": atan2(side.x, side.z), "width": width, "lift": lift, "posts": posts,
			"text": BOARD_WORDS[out.size() % BOARD_WORDS.size()] if board else SIGN_WORDS[pick % SIGN_WORDS.size()],
			"color": neon[pick % neon.size()],
		})
	return out


## Where the floodlight masts stand, each facing the road (-z toward the
## point it lights): spread evenly round the lap on the outside of the
## bend, moved along a little where something is in the way, clear of the
## lamps.
func flood_spots() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var pts := track.points
	var n := pts.size()
	var lamps := lamp_spots()
	var off := WIDTH * 0.5 + FLOOD_BACK
	for k in FLOOD_COUNT:
		var base := int(float(k) / FLOOD_COUNT * n + n / (FLOOD_COUNT * 4))
		for nudge: int in [0, 4, -4, 8, -8, 12, -12]:
			var i := posmod(base + nudge, n)
			var bend := track.forward(i).cross(track.forward((i + 6) % n)).y
			var out_side := -1.0 if bend > 0.0 else 1.0
			var at := Vector3(pts[i].x, 0.0, pts[i].z) + track.side(i) * out_side * off
			if _street_blocked(at, off - 1.0, 10.0):
				continue
			var crowded := false
			for lamp: Transform3D in lamps:
				crowded = crowded or lamp.origin.distance_to(at) < 6.0
			if crowded:
				continue
			var aim := Vector3(pts[i].x, 0.0, pts[i].z)
			out.append(Transform3D(Basis.looking_at(aim - at), at))
			break
	return out


# --- Decoration only -------------------------------------------------------------

## The stand along the straight, facing the pits, with its canopy and the
## track's name, and the section signs. `stands` is the map's spectacle
## builder.
func dress(stands: RefCounted) -> void:
	var xf := Transform3D(Basis(Vector3.UP, PI), AT + STAND)
	var depth: float = stands.call("stand", xf, STAND_LENGTH, STAND_ROWS)
	var top := 3.0 + STAND_ROWS * 0.9 + 6.0
	stands.call("canopy", xf, STAND_LENGTH, depth, top, 5.0)
	stands.call("label", "DYNAMO", xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, top + 5.0, -2.0)), 700, LIME, 0.025)
	_dress_floods(stands)
	for spec: Array in [["ARMATURE", Vector3(165, 14, 50), -PI * 0.5], ["COMMUTATOR", Vector3(45, 14, -175), 0.0],
			["BRUSH HAIRPIN", Vector3(-170, 12, -15), PI * 0.5]]:
		stands.call("section_sign", spec[0], Transform3D(Basis(Vector3.UP, spec[2]), AT + (spec[1] as Vector3)), LIME)


## The floodlight masts: a lattice-dark pole with a bank of lamps at its
## head, solid like every spectacle box, and where `Look` is on a wide
## pool of light on the road that comes up with the dark.
func _dress_floods(stands: RefCounted) -> void:
	var dark: Material = stands.get("dark")
	var lens: Material = Look.night_glow(FLOOD_COLOR, 6.0, 0.1) if Look.enabled else dark
	var root: Node3D = stands.get("root")
	for mast: Transform3D in flood_spots():
		var foot := Transform3D(Basis(Vector3.UP, mast.basis.get_euler().y), mast.origin)
		stands.call("box", Vector3(1.0, FLOOD_HEIGHT, 1.0), foot * Transform3D(Basis(), Vector3(0, FLOOD_HEIGHT * 0.5, 0)), dark)
		stands.call("box", Vector3(5.0, 2.2, 0.6), foot * Transform3D(Basis(), Vector3(0, FLOOD_HEIGHT + 0.6, -0.4)), dark)
		for x: float in [-1.6, 0.0, 1.6]:
			for y: float in [-0.5, 0.5]:
				stands.call("box", Vector3(1.3, 0.8, 0.1), foot * Transform3D(Basis(), Vector3(x, FLOOD_HEIGHT + 0.6 + y, -0.75)), lens)
		if not Look.enabled or root == null:
			continue
		var spot := SpotLight3D.new()
		spot.light_color = FLOOD_COLOR
		spot.set_meta(Look.NIGHT_ENERGY, FLOOD_ENERGY)
		spot.light_energy = FLOOD_ENERGY * Look.night
		spot.visible = Look.night > 0.02
		spot.spot_range = FLOOD_REACH
		spot.spot_angle = 38.0
		spot.spot_attenuation = 0.7
		spot.shadow_enabled = false
		spot.add_to_group(Look.NIGHT_GROUP)
		root.add_child(spot)
		var head := mast.origin + Vector3(0, FLOOD_HEIGHT + 0.6, 0)
		# Aimed at the middle of the road it stands by.
		var aim := mast.origin + (-mast.basis.z) * (WIDTH * 0.5 + FLOOD_BACK)
		spot.transform = Transform3D(Basis.looking_at(aim - head), head)
