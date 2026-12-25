class_name GroundDress
extends RefCounted
## Dressing for open ground, view only and built where `Look` is on: marks
## draped over the ground (burnt earth, ash drifts, wet patches, frost
## glaze) and fields of small debris (rubble, plates, rebar, shards). A map
## says where and how much; this never names a world. Nothing here
## collides: the marks lie flat and the debris is smaller than a step
## (`DEBRIS_TALL`), so both carry the "walk_through" meta.
##
## Each call makes one mesh (marks) or one MultiMesh per kind of piece
## (debris), so a map's thousands of pieces cost a handful of draws.
## Debris uses Blender-built meshes where `SCANS` names a piece for its
## kind (`tools/blender/props/build_props.py`), each mesh its own
## MultiMesh sharing Verge's CC0 PBR textures in `assets/textures/`, and a
## field is cut into `DEBRIS_CELL` squares drawn only within `DEBRIS_REACH`,
## so their detail costs nothing far off.

const MARK_SHADER := preload("res://assets/shaders/ground_mark.gdshader")

## Mark kinds, as the shader reads them (UV.y).
const PLAIN := 0.0
const BURNT := 1.0
const GLAZED := 2.0
## Wheel ruts and boot prints along a "path" (`_trail`).
const TRAIL := 3.0
## A trail's half width, and the metres between its cross sections.
const TRAIL_HALF := 1.3
const TRAIL_STEP := 0.8

## Metres between rings of a mark's disc, so it follows the ground's bumps.
const MARK_STEP := 1.4
## How high a mark floats over the ground, enough to stay clear of the
## ground's own triangles between samples.
const MARK_LIFT := 0.08
## Nothing in a debris field stands taller than this.
const DEBRIS_TALL := 0.35
## Where the scanned debris lives, and the scans of each kind (a kind with
## none, or a scan that is missing, falls back to the made piece). A
## field's pieces of a kind take its scans in turn.
const DEBRIS_DIR := "res://assets/props/debris/"
const SCANS := {
	"chunk": ["chunk_concrete_a", "chunk_concrete_b", "chunk_cinder"],
	"slab": ["slab_concrete", "slab_asphalt"],
	"plate": ["plate_sheet", "plate_scrap"],
	"rod": ["rod_bar", "rod_beam"],
	"pile": ["pile_bricks", "pile_construction", "pile_concrete", "pile_ruin"],
	# Flat spills of broken concrete and brick, and litter: each litter
	# kind one scan, so a map can lay it at its real size.
	"spill": ["pile_spill", "pile_brick_spill"],
	"ammo": ["litter_ammo"],
	"box": ["litter_box"],
	"crate": ["litter_crate"],
	"crate_long": ["litter_crate_long"],
	"wheel": ["litter_wheel"],
	"tank": ["litter_tank"],
}
## Metres a side of a debris field's squares, and how far one is drawn.
const DEBRIS_CELL := 96.0
const DEBRIS_REACH := 150.0


## One mesh of `marks` draped on the ground. Each mark is a Dictionary:
## "at" (Vector2), "radius", "color" (Color, sRGB like any other), and optionally "kind" (PLAIN,
## BURNT, GLAZED), "strength" (0 to 1, how far its middle covers) and
## "stretch" (Vector2, x along "turn" radians, for a long drift or a
## skid) and "lift" (metres over the ground, `MARK_LIFT` by default: one
## mark laid over another lies a little higher, or the two flicker). `height_of(x, z)` is the ground's height. `detail` is a texture
## folder in assets/textures whose scan marks the colour. A mark with a
## "path" (PackedVector2Array) instead of "at" and "radius" is a trail worn
## along it, fading out over its last "fade" metres at each end.
static func marks(list: Array, height_of: Callable, detail := "Ground110", tear := 0.55) -> MeshInstance3D:
	return marks_from(mark_arrays(list, height_of), detail, tear)


## The mesh arrays of `marks`, or [] for none: plain data and no nodes, so a
## map may work them out on another thread (`Look.off_thread`) while the
## lane between worlds runs (Ashfront's scars were half a second a frame).
## `height_of` must then only read.
static func mark_arrays(list: Array, height_of: Callable) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var tags := PackedVector2Array()
	var ways := PackedVector2Array()
	var indices := PackedInt32Array()
	for mark: Dictionary in list:
		if mark.has("path"):
			ways.resize(verts.size())
			_trail(mark, height_of, verts, normals, tangents, colors, tags, ways, indices)
			continue
		var at: Vector2 = mark["at"]
		var radius: float = mark["radius"]
		var stretch: Vector2 = mark.get("stretch", Vector2.ONE)
		var turn := float(mark.get("turn", 0.0))
		var color: Color = mark["color"]
		var strength := float(mark.get("strength", 1.0))
		var tag := Vector2(fposmod(at.x * 0.137 + at.y * 0.071, 1.0), float(mark.get("kind", PLAIN)))
		var rings := maxi(int(ceilf(radius * maxf(stretch.x, stretch.y) / MARK_STEP)), 2)
		var spokes := clampi(int(radius * 2.0), 12, 28)
		var lift := float(mark.get("lift", MARK_LIFT))
		var first := verts.size()
		# The middle, then each ring outwards.
		_mark_vertex(at, height_of, lift, verts, normals, tangents)
		colors.append(Color(color, strength))
		tags.append(tag)
		for r in rings:
			var t := float(r + 1) / rings
			for s in spokes:
				var a := TAU * s / spokes
				var local := Vector2(cos(a) * stretch.x, sin(a) * stretch.y) * radius * t
				_mark_vertex(at + local.rotated(turn), height_of, lift, verts, normals, tangents)
				# Full strength out to half way, then falling to nothing at the rim.
				colors.append(Color(color, strength * (1.0 - smoothstep(0.35, 1.0, t))))
				tags.append(tag)
		for s in spokes:
			indices.append_array([first, first + 1 + s, first + 1 + (s + 1) % spokes])
		for r in rings - 1:
			var inner := first + 1 + r * spokes
			var outer := inner + spokes
			for s in spokes:
				var s1 := (s + 1) % spokes
				indices.append_array([inner + s, outer + s, inner + s1, inner + s1, outer + s, outer + s1])
	if indices.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = tags
	if not ways.is_empty():
		ways.resize(verts.size())
		arrays[Mesh.ARRAY_TEX_UV2] = ways
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## A trail draped along `mark["path"]`: strips across it every `TRAIL_STEP`,
## each vertex told how far it is from the middle and along the way.
static func _trail(mark: Dictionary, height_of: Callable, verts: PackedVector3Array, normals: PackedVector3Array,
		tangents: PackedFloat32Array, colors: PackedColorArray, tags: PackedVector2Array, ways: PackedVector2Array,
		indices: PackedInt32Array) -> void:
	var curve := Curve2D.new()
	curve.bake_interval = 0.4
	var path: PackedVector2Array = mark["path"]
	for i in path.size():
		# Smoothed through its points, as wheels turn.
		var pull := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) * 0.2
		curve.add_point(path[i], -pull, pull)
	var length := curve.get_baked_length()
	var steps := maxi(int(length / TRAIL_STEP), 2)
	var fade := float(mark.get("fade", 6.0))
	var color: Color = mark["color"]
	var strength := float(mark.get("strength", 1.0))
	var lift := float(mark.get("lift", MARK_LIFT))
	var across := 6
	var first := verts.size()
	for i in steps + 1:
		var d := length * i / steps
		var p := curve.sample_baked(d)
		var way := (curve.sample_baked(minf(d + 0.5, length)) - curve.sample_baked(maxf(d - 0.5, 0.0))).normalized()
		var shows := strength * smoothstep(0.0, fade, minf(d, length - d) + 0.01)
		for s in across + 1:
			var x := lerpf(-TRAIL_HALF, TRAIL_HALF, float(s) / across)
			_mark_vertex(p + way.orthogonal() * x, height_of, lift, verts, normals, tangents)
			colors.append(Color(color, shows))
			tags.append(Vector2(0.37, TRAIL))
			ways.append(Vector2(x, d))
	for i in steps:
		for s in across:
			var a := first + i * (across + 1) + s
			var b := a + across + 1
			for tri: Array in [[a, a + 1, b], [a + 1, b + 1, b]]:
				# Wound to face up whichever way the path runs.
				var up := (verts[tri[1]] - verts[tri[0]]).cross(verts[tri[2]] - verts[tri[0]]).y
				indices.append_array(tri if up < 0.0 else [tri[0], tri[2], tri[1]])


## The marks' node from `mark_arrays`.
static func marks_from(arrays: Array, detail := "Ground110", tear := 0.55) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "GroundMarks"
	node.set_meta("walk_through", "marks painted on the ground")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if arrays.is_empty():
		return node
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mark_material(detail, tear))
	node.mesh = mesh
	return node


static var _mark_materials := {}


static func mark_material(detail: String, tear: float) -> ShaderMaterial:
	var key := "%s:%.2f" % [detail, tear]
	if _mark_materials.has(key):
		return _mark_materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = MARK_SHADER
	mat.set_shader_parameter("noise_tex", Look._noise_texture())
	mat.set_shader_parameter("detail_albedo", load(Look.TEXTURES + detail + "/Color.jpg"))
	mat.set_shader_parameter("detail_normal", load(Look.TEXTURES + detail + "/NormalGL.jpg"))
	mat.set_shader_parameter("tear", tear)
	_mark_materials[key] = mat
	return mat


static func _mark_vertex(p: Vector2, height_of: Callable, lift: float, verts: PackedVector3Array, normals: PackedVector3Array,
		tangents: PackedFloat32Array) -> void:
	var h: float = height_of.call(p.x, p.y)
	verts.append(Vector3(p.x, h + lift, p.y))
	var dx: float = float(height_of.call(p.x + 1.0, p.y)) - float(height_of.call(p.x - 1.0, p.y))
	var dz: float = float(height_of.call(p.x, p.y + 1.0)) - float(height_of.call(p.x, p.y - 1.0))
	var n := Vector3(-dx, 2.0, -dz).normalized()
	normals.append(n)
	var t := Vector3(1, 0, 0) - n * n.x
	t = t.normalized()
	tangents.append_array([t.x, t.y, t.z, 1.0])


## A field of debris: `pieces` is an Array of [kind, Transform3D] with kind
## one of "chunk" (a broken lump of concrete), "slab" (a flat shard of
## it), "plate" (a bent scrap of hull plate), "rod" (rebar or a pipe),
## "brick" and "pile" (a low heap of rubble, a metre across at scale 1).
## `looks` maps a kind to its material for the made pieces, and
## "scan_tint" to a colour the scans are worn in (white by default). One
## MultiMesh a kind, scan and square; a piece is squashed where its scale
## would stand it taller than `DEBRIS_TALL`.
static func debris(pieces: Array, looks: Dictionary) -> Node3D:
	return _debris_from(_debris_squares(pieces, _debris_heights(pieces)), looks)


## `debris` laid on `art`, where it lies worked out on another thread while
## decoration is spread over frames (`Look.off_thread`: Ashfront's thousands
## of pieces were 37 ms). Awaited.
static func lay_debris(art: Node3D, pieces: Array, looks: Dictionary) -> void:
	var squares: Variant = await Look.off_thread(art, _debris_squares.bind(pieces, _debris_heights(pieces)))
	if squares != null:
		art.add_child(_debris_from(squares, looks))


## How tall each kind in `pieces` is: kind -> a height a scan.
static func _debris_heights(pieces: Array) -> Dictionary:
	var out := {}
	for piece: Array in pieces:
		var kind: String = piece[0]
		if out.has(kind):
			continue
		# The shared mesh, never a copy: Ashfront lays thousands, and a copy
		# of a scan each was a 10 s frame on the way in.
		var tall := PackedFloat64Array()
		for variant in maxi(scans_of(kind).size(), 1):
			tall.append(_debris_shared(kind, variant).get_aabb().size.y)
		out[kind] = tall
	return out


## Each MultiMesh of a field and where its copies stand: [kind, scan,
## `MeshArrays.places`]. Numbers only, so any thread may work it out.
static func _debris_squares(pieces: Array, heights: Dictionary) -> Array:
	var groups := {}
	var turn := {}
	for piece: Array in pieces:
		var kind: String = piece[0]
		var xf: Transform3D = piece[1]
		var scans: PackedFloat64Array = heights[kind]
		var variant := int(turn.get(kind, 0)) % scans.size()
		turn[kind] = variant + 1
		var tall := scans[variant] * xf.basis.get_scale().y
		if tall > DEBRIS_TALL:
			xf.basis = xf.basis.scaled_local(Vector3(1.0, DEBRIS_TALL / tall, 1.0))
		var cell := Vector2i(floori(xf.origin.x / DEBRIS_CELL), floori(xf.origin.z / DEBRIS_CELL))
		var key := [kind, variant, cell]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(xf)
	var out := []
	for key: Array in groups:
		out.append([key[0], key[1], MeshArrays.places(groups[key])])
	return out


static func _debris_from(squares: Array, looks: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Debris"
	root.set_meta("walk_through", "debris smaller than a step")
	var tint: Color = looks.get("scan_tint", Color.WHITE)
	for square: Array in squares:
		var kind: String = square[0]
		var variant: int = square[1]
		var scans := scans_of(kind)
		var look: Material = scan_material(scans[variant], tint) if not scans.is_empty() \
				else looks.get(kind, looks.get("chunk"))
		var node := MultiMeshInstance3D.new()
		node.name = "Debris_%s_%d" % [kind, variant]
		node.multimesh = MeshArrays.many(_debris_shared(kind, variant), square[2])
		# On the node, so every square shares the one mesh.
		node.material_override = look
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = DEBRIS_REACH + DEBRIS_CELL * 0.7
		root.add_child(node)
	return root


## The scans of a kind that are there (none headless or on a checkout
## without them: the made pieces stand in).
## Looked up once a kind: asking the disk for every piece laid was most of
## Ashfront's arrival on Windows.
static func scans_of(kind: String) -> Array:
	if _scans_found.has(kind):
		return _scans_found[kind]
	var out := []
	for name: String in SCANS.get(kind, []):
		if ResourceLoader.exists(DEBRIS_DIR + name + ".glb"):
			out.append(name)
	_scans_found[kind] = out
	return out


static var _scans_found := {}


static var _scan_materials := {}


## Look of one piece of debris or set-piece (`dir + name`): uses per-prop
## maps where present, or routes every CC0 Blender prop to its shared PBR
## material in `assets/textures/`. Cached per folder, name and tint.
static func scan_material(name: String, tint := Color.WHITE, dir := DEBRIS_DIR) -> StandardMaterial3D:
	var key := "%s%s:%s" % [dir, name, tint.to_html()]
	if _scan_materials.has(key):
		return _scan_materials[key]
	var m := StandardMaterial3D.new()
	var color_path := dir + name + "_Color.jpg"
	var normal_path := dir + name + "_NormalGL.jpg"
	var rough_path := dir + name + "_Rough.jpg"
	var metal_path := dir + name + "_Metal.jpg"
	if ResourceLoader.exists(color_path):
		m.albedo_texture = load(color_path)
		m.albedo_color = tint
		m.normal_enabled = true
		m.normal_texture = load(normal_path)
		m.roughness_texture = load(rough_path)
		m.roughness = 1.0
		if ResourceLoader.exists(metal_path):
			m.metallic_texture = load(metal_path)
			m.metallic = 1.0
	else:
		var spec := _cc0_prop_surface(name)
		var folder: String = spec["folder"]
		var ext: String = spec.get("ext", "jpg")
		var tex_dir := Look.TEXTURES + folder + "/"
		m.albedo_texture = load(tex_dir + "Color." + ext)
		m.albedo_color = tint * (spec.get("tint", Color.WHITE) as Color)
		var norm := tex_dir + "NormalGL." + ext
		if ResourceLoader.exists(norm):
			m.normal_enabled = true
			m.normal_texture = load(norm)
		var rough := tex_dir + "Roughness." + ext
		if ResourceLoader.exists(rough):
			m.roughness_texture = load(rough)
			m.roughness = 1.0
		else:
			m.roughness = float(spec.get("roughness", 0.85))
		m.metallic = float(spec.get("metallic", 0.0))
	_scan_materials[key] = m
	return m


static func _cc0_prop_surface(name: String) -> Dictionary:
	if name == "litter_wheel":
		return {"folder": "gear/rubber", "ext": "png", "roughness": 0.88}
	if name == "slab_asphalt":
		return {"folder": "Asphalt021"}
	if name in ["pile_bricks", "pile_brick_spill", "ruin_wall_a", "ruin_wall_b"]:
		return {"folder": "Bricks097"}
	if name in ["plate_sheet", "cover_sheet_a", "cover_sheet_b"]:
		return {"folder": "CorrugatedSteel009", "metallic": 0.55}
	if name in ["litter_crate", "litter_crate_long"]:
		return {"folder": "WoodPlanks"}
	if name in ["cover_sandbag_a", "cover_sandbag_b", "litter_box"]:
		var sand_tint := Color(0.84, 0.78, 0.66) if name.begins_with("cover_sandbag") else Color(0.76, 0.68, 0.54)
		return {"folder": "Ground037", "tint": sand_tint}
	if name.begins_with("tree_burnt_"):
		return {"folder": "Ground031", "tint": Color(0.26, 0.24, 0.22), "roughness": 0.92}
	if name in ["plate_scrap", "rod_bar", "rod_beam", "litter_ammo", "litter_tank",
			"scrap_generator", "scrap_fuel_tank", "scrap_drum", "barrel_a", "barrel_b", "ruin_pipe"]:
		var metal := 0.55 if name in ["barrel_a", "barrel_b", "scrap_fuel_tank"] else 0.72
		return {"folder": "SteelWorn", "metallic": metal}
	return {"folder": "Concrete035"}


static var _debris_meshes := {}


## One piece of debris, about a unit across, its foot at y = 0: the
## kind's `variant`th scan, or else a lump with its corners knocked off,
## not a box.
static func debris_mesh(kind: String, variant := 0) -> ArrayMesh:
	return _debris_shared(kind, variant).duplicate()


## The one mesh of a piece, shared by everything that lays it: never change
## it (`debris_mesh` gives a copy that may be).
static func _debris_shared(kind: String, variant := 0) -> ArrayMesh:
	var scans := scans_of(kind)
	if not scans.is_empty():
		var name: String = scans[variant % scans.size()]
		if not _debris_meshes.has(name):
			var scene: Node = (load(DEBRIS_DIR + name + ".glb") as PackedScene).instantiate()
			var found := scene.find_children("*", "MeshInstance3D", true, false)
			_debris_meshes[name] = (found[0] as MeshInstance3D).mesh
			scene.free()
		return _debris_meshes[name]
	if _debris_meshes.has(kind):
		return _debris_meshes[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"slab":
			_lump(st, Vector3(1.0, 0.16, 0.8), 0.25, 11)
		"plate":
			# A bent sheet: two panels meeting at a crease.
			for up: float in [1.0, -1.0]:
				var o := Vector3(0, up, 0)
				_panel(st, Vector3(-0.5, 0.02, -0.35), Vector3(0.05, 0.02, -0.35), Vector3(0.05, 0.02, 0.35), Vector3(-0.5, 0.02, 0.35), o)
				_panel(st, Vector3(0.05, 0.02, -0.35), Vector3(0.5, 0.2, -0.3), Vector3(0.5, 0.2, 0.3), Vector3(0.05, 0.02, 0.35), o)
		"rod":
			_lump(st, Vector3(0.05, 0.05, 1.0), 0.0, 3)
		"brick":
			_lump(st, Vector3(0.24, 0.08, 0.12), 0.15, 5)
		"pile":
			_lump(st, Vector3(1.0, 0.3, 0.8), 0.4, 13)
		"spill":
			_lump(st, Vector3(1.0, 0.08, 0.9), 0.4, 17)
		_:
			_lump(st, Vector3(0.7, 0.45, 0.6), 0.35, 7)
	st.generate_normals()
	var mesh := st.commit()
	_debris_meshes[kind] = mesh
	return mesh


## A box `size` with each corner pulled in by up to `chip` of its size, by
## a fixed hash of `salt`, so it reads as broken. Its foot is at y = 0.
static func _lump(st: SurfaceTool, size: Vector3, chip: float, salt: int) -> void:
	var c: Array[Vector3] = []
	for i in 8:
		var corner := Vector3(1.0 if i & 1 else -1.0, 1.0 if i & 2 else 0.0, 1.0 if i & 4 else -1.0)
		var h := float((i * 7 + salt * 13) % 11) / 10.0
		var pull := Vector3.ONE - Vector3(h, 1.0 - h, (h * 3.0) - floorf(h * 3.0)) * chip
		c.append(Vector3(corner.x * 0.5 * size.x * pull.x, corner.y * size.y * pull.y, corner.z * 0.5 * size.z * pull.z))
	# Faces as corner indices, wound outward.
	var middle := Vector3(0, size.y * 0.5, 0)
	for f: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6]]:
		var face_mid: Vector3 = (c[f[0]] + c[f[1]] + c[f[2]] + c[f[3]]) * 0.25
		_panel(st, c[f[0]], c[f[1]], c[f[2]], c[f[3]], face_mid - middle)


## A four-cornered face, each triangle wound to face `out` (Godot draws a
## triangle whose (b - a) x (c - a) points away from the viewer).
static func _panel(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var p: Vector3 = tri[0]
		var q: Vector3 = tri[1]
		var r: Vector3 = tri[2]
		if (q - p).cross(r - p).dot(out) > 0.0:
			var swap := q
			q = r
			r = swap
		st.add_vertex(p)
		st.add_vertex(q)
		st.add_vertex(r)
