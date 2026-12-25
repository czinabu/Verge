extends RefCounted
## The Concourse's finishing dressing, view only and built where `Look` is
## on (`map.gd _dress` calls `dress`): the planters' greenery, the stages'
## lit edges, rigs and holograms, strings of lights over Market Row and the
## floating signs that point each way from the plaza. Kept out of `map.gd`
## so its parts read on their own, like `megacity.gd`. Nothing here
## collides: what could be bumped into (a stage's rig posts) is made solid
## by the map's own gameplay pass (`map.gd _build_spire`).
##
## Each kind of piece is one MultiMesh or one merged mesh, so the whole of
## it is a few dozen draws however many planters and bulbs there are.

const FOLIAGE_SHADER := preload("res://assets/shaders/foliage.gdshader")
const SIGN_SHADER := preload("res://assets/shaders/holo_sign.gdshader")
const HALO_SHADER := preload("res://assets/shaders/halo_ring.gdshader")

const PLAZA_KIT := preload("res://worlds/plaza/plaza_kit.gd")

const CYAN := Color(0.25, 0.9, 1.0)
const MAGENTA := Color(1.0, 0.3, 0.85)
const AMBER := Color(1.0, 0.7, 0.35)
const WARM := Color(1.0, 0.88, 0.72)

## Leaves in one planter's clump.
const LEAVES := 26


## The floor's stone (`concourse_stone.gdshader`), `deep` for the open deck
## beside the paving.
static func paving(deep := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/concourse_stone.gdshader")
	mat.set_shader_parameter("ground", 1.0 if deep else 0.0)
	return mat


## Standing stone (`concourse_wall.gdshader`): `flute` metres a groove (0
## plain), `wash` how brightly it is lit from its foot.
static func wall(flute: float, wash: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/concourse_wall.gdshader")
	mat.set_shader_parameter("flute", flute)
	mat.set_shader_parameter("wash", wash)
	return mat


## The Concourse's bronze: more paint than mirror, or it reflects the night
## sky and reads as black.
static func bronze() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.48, 0.385, 0.225)
	mat.metallic = 0.35
	mat.roughness = 0.42
	mat.emission_enabled = true
	mat.emission = Color(0.48, 0.385, 0.225)
	mat.emission_energy_multiplier = 0.05
	return mat


## Follow the octagon's taper so each ribbon stays on its own face.
static func spire_light(shaft: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var face := Basis(Vector3.UP, k * TAU / 8.0)
		for j in shaft.size() - 1:
			for corner: int in [0, 1, 3, 0, 3, 2]:
				var band: Array = shaft[j + (corner >> 1)]
				var u := float(corner & 1)
				var radius := float(band[1])
				st.set_uv(Vector2(u, band[0]))
				st.add_vertex(face * Vector3((u - 0.5) * radius * 0.82, band[0], radius + 0.11))
	var node := MeshInstance3D.new()
	node.name = "SpireLight"
	node.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/spire_light.gdshader")
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("walk_through", "light on the spire")
	return node


## Stretch each half of a cylinder apart, leaving semicircular ends.
## The three layers share the map's original four by one metre seat footprint.
static func seats(art: Node3D, places: Array[Transform3D]) -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.70, 0.625, 0.525)
	stone.roughness = 0.55
	var metal := bronze()
	for layer: Array in [[0.0, 0.12, 0.42, metal], [0.12, 0.155, 0.45, _glow_mat(AMBER, 2.0)],
			[0.155, 0.5, 0.5, stone]]:
		var drum := CylinderMesh.new()
		drum.radial_segments = 32
		drum.top_radius = layer[2]
		drum.bottom_radius = layer[2]
		drum.height = layer[1] - layer[0]
		var arrays := MeshArrays.copy_of(drum, 0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i].x += 1.5 if verts[i].x > 0.001 else -1.5
			verts[i].y += (layer[1] + layer[0]) * 0.5
		arrays[Mesh.ARRAY_VERTEX] = verts
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, layer[3])
		art.add_child(_multi(mesh, places, []))
	# Grasses and ferns along the whole of it.
	PLAZA_KIT.place(art, "bed", places)


## Dresses `map`'s Concourse under `art`. `planters` is [[at, yaw, accent]]
## (and a scale, if not 1) for each planter, `stages` [[at, yaw, size]] for each stage.
static func dress(art: Node3D, planters: Array, stages: Array, row: Dictionary, ways: Array) -> void:
	art.add_child(greenery(planters))
	for stage: Array in stages:
		_stage(art, stage[0], float(stage[1]), stage[2])
	art.add_child(festoons(float(row["from"]), float(row["to"]), float(row["half"]), float(row["height"])))
	for way: Array in ways:
		_way_sign(art, way[0], float(way[1]), str(way[2]), way[3])


# --- The spire's halos -------------------------------------------------------------

## The rings of light round the spire (`map.gd` `SPIRE_HALOS`, [height,
## radius] each): a bright tube with a faint ribbon of scan lines under it,
## pulses running round both; the crest over its cap, three rings wheeling
## round each other (turned on the GPU, `halo_ring.gdshader`'s `tumble`);
## and the rings the flight club's races start through (`starts`: [centre,
## facing, radius, colour] each). Light only: nothing here is solid. Each
## ring is one draw.
static func spire_halos(halos: Array, crest: Array, starts: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "SpireHalos"
	root.set_meta("walk_through", "rings of light, not things")
	var tube := _halo_material(CYAN, 2.4, 0.0)
	var band := _halo_material(CYAN, 1.8, 1.0)
	for k in halos.size():
		var halo: Array = halos[k]
		var y: float = halo[0]
		var r: float = halo[1]
		var phase := k * 0.37
		root.add_child(_ring(r, 0.7, Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), tube, phase))
		var sheet := CylinderMesh.new()
		sheet.top_radius = r - 0.05
		sheet.bottom_radius = r - 0.05
		sheet.height = 2.4
		sheet.cap_top = false
		sheet.cap_bottom = false
		sheet.radial_segments = 96
		sheet.rings = 1
		var node := MeshInstance3D.new()
		node.mesh = sheet
		node.material_override = band
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = Vector3(0, y - 1.5, 0)
		node.set_instance_shader_parameter("phase", phase)
		root.add_child(node)
	var white := _halo_material(CYAN.lerp(Color.WHITE, 0.55), 2.6, 0.0)
	var y: float = crest[0]
	var reach: float = crest[1]
	for k in 3:
		var ring := _ring(reach * (1.0 - k * 0.16), 0.35, Transform3D(Basis(Vector3.UP, k * PI / 3.0),
				Vector3(0, y, 0)), white, k * 2.1)
		ring.set_instance_shader_parameter("tumble", [0.35, -0.5, 0.7][k])
		root.add_child(ring)
	for start: Array in starts:
		if not start.is_empty():
			root.add_child(_ring(float(start[2]), 0.2, Transform3D(start[1], start[0]), _halo_material(start[3], 2.4, 0.0), 0.0))
	return root


## A ring of light `radius` round, its tube `thick` across, lying in its
## frame's xz plane.
static func _ring(radius: float, thick: float, place: Transform3D, material: Material, phase: float) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick * 0.5
	mesh.outer_radius = radius + thick * 0.5
	mesh.rings = maxi(48, int(radius * 6.0))
	mesh.ring_segments = 6
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.transform = place
	node.set_instance_shader_parameter("phase", phase)
	return node


static func _halo_material(color: Color, glow: float, ribbon: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HALO_SHADER
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("ribbon", ribbon)
	return mat


# --- Greenery -------------------------------------------------------------------

## Every planter's clump of leaves, one MultiMesh, each clump turned and
## sized a little differently and its tips glowing in the planter's colour.
static func greenery(planters: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = clump_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE_SHADER
	mat.set_shader_parameter("leaf_color", Color(0.27, 0.46, 0.24))
	mm.mesh.surface_set_material(0, mat)
	mm.instance_count = planters.size()
	for i in planters.size():
		var p: Array = planters[i]
		var at: Vector3 = p[0]
		# A fourth entry scales a clump (a balcony's trough is smaller).
		var size := (0.9 + 0.25 * float((i * 7) % 5) / 4.0) * (float(p[3]) if p.size() > 3 else 1.0)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(p[1]) + i * 1.7).scaled(Vector3.ONE * size), at))
		mm.set_instance_color(i, p[2])
	var node := MultiMeshInstance3D.new()
	node.name = "Greenery"
	node.multimesh = mm
	# Low leaves in a pot: their shadow in the dusk is not worth its draws.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("walk_through", "leaves in a planter")
	return node


## A clump of long arching leaves rising from a pot's soil at y = 0,
## about 2.5 m across and 1.3 m tall. UV.y is how far along a leaf.
static func clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in LEAVES:
		# A fixed spread, no RNG: the golden angle round, lengths and lifts
		# from the leaf's number.
		var a := k * 2.39996
		var length := 1.1 + 0.9 * fposmod(k * 0.618, 1.0)
		var lift := deg_to_rad(58.0 + 28.0 * fposmod(k * 0.382, 1.0))
		var base := Vector3(cos(a), 0, sin(a)) * (0.05 + 0.22 * fposmod(k * 0.271, 1.0))
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP).normalized()
		var width := 0.09 + 0.06 * fposmod(k * 0.53, 1.0)
		var steps := 5
		var points: Array[Vector3] = []
		var p := base
		var dir := (out * cos(lift) + Vector3.UP * sin(lift)).normalized()
		for s in steps + 1:
			points.append(p)
			p += dir * (length / steps)
			# Each step droops the leaf a little more.
			dir = (dir - Vector3.UP * 0.2).normalized()
		for s in steps:
			var t0 := float(s) / steps
			var t1 := float(s + 1) / steps
			var w0 := width * sin(PI * clampf(t0 * 0.9 + 0.1, 0.0, 1.0))
			var w1 := width * sin(PI * clampf(t1 * 0.9 + 0.1, 0.0, 1.0)) * (0.0 if s == steps - 1 else 1.0)
			var a0 := points[s] - side * w0
			var b0 := points[s] + side * w0
			var a1 := points[s + 1] - side * w1
			var b1 := points[s + 1] + side * w1
			for v: Array in [[a0, 0.0, t0], [b0, 1.0, t0], [b1, 1.0, t1], [a0, 0.0, t0], [b1, 1.0, t1], [a1, 0.0, t1]]:
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
	st.generate_normals()
	return st.commit()


# --- Stages -----------------------------------------------------------------------

## A stage dressed as one: a lit edge round its deck, a lighting rig over
## the back on two posts (made solid by the map), spot lamps along it and a
## tall hologram banner rising behind, so it reads from across the plaza.
static func _stage(art: Node3D, at: Vector3, yaw: float, size: Vector3) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var top := at.y + size.y * 0.5
	var edge := _glow_mat(CYAN, 1.6)
	var root := Node3D.new()
	root.name = "Stage"
	art.add_child(root)
	# The deck's lit lip and a darker inset floor.
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(size.x, 0.06, 0.08), Transform3D(turn, at + turn * Vector3(0, size.y * 0.5 - 0.04, side * (size.z * 0.5 + 0.01))), edge)
		_box(root, Vector3(0.08, 0.06, size.z), Transform3D(turn, at + turn * Vector3(side * (size.x * 0.5 + 0.01), size.y * 0.5 - 0.04, 0)), edge)
	var inset := StandardMaterial3D.new()
	inset.albedo_color = Color(0.09, 0.1, 0.13)
	inset.metallic = 0.6
	inset.roughness = 0.25
	_box(root, Vector3(size.x - 1.2, 0.02, size.z - 1.2), Transform3D(turn, at + turn * Vector3(0, size.y * 0.5 + 0.01, 0)), inset)
	# The rig: two posts at the back corners and a truss across, lamps on it.
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.22, 0.24, 0.29)
	steel.metallic = 0.8
	steel.roughness = 0.35
	var back := -size.z * 0.5 + 0.4
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(0.3, STAGE_RIG, 0.3), Transform3D(turn, Vector3(0, top, 0) * 0.0 + at + turn * Vector3(side * (size.x * 0.5 - 0.4), size.y * 0.5 + STAGE_RIG * 0.5, back)), steel)
	var truss_y := size.y * 0.5 + STAGE_RIG
	_box(root, Vector3(size.x, 0.35, 0.35), Transform3D(turn, at + turn * Vector3(0, truss_y, back)), steel)
	for k in 5:
		var x := (k - 2) * size.x * 0.2
		var lamp := Transform3D(turn * Basis(Vector3.RIGHT, -0.7), at + turn * Vector3(x, truss_y - 0.35, back + 0.2))
		_box(root, Vector3(0.3, 0.3, 0.4), lamp, steel)
		_box(root, Vector3(0.22, 0.22, 0.02), lamp * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.21)), _glow_mat(WARM if k % 2 == 0 else MAGENTA, 3.0))
	# The hologram: two crossed banners of scrolling light standing on the
	# truss, with a projector's ring glowing on the deck under them.
	for k in 2:
		var banner := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(size.x * 0.55, 6.0)
		banner.mesh = quad
		var mat := ShaderMaterial.new()
		mat.shader = SIGN_SHADER
		mat.set_shader_parameter("color", MAGENTA if k == 0 else CYAN)
		mat.set_shader_parameter("glow", 1.4)
		mat.set_shader_parameter("seed", at.x * 0.1 + k)
		mat.set_shader_parameter("haze_reach", 2000.0)
		banner.material_override = mat
		banner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		banner.transform = Transform3D(turn * Basis(Vector3.UP, (k - 0.5) * 0.5), at + turn * Vector3(0, truss_y + 3.4, back))
		root.add_child(banner)


## How tall a stage's rig posts stand over its deck. The map's solid posts
## use the same (`map.gd _build_spire`).
const STAGE_RIG := 4.2


# --- Market Row's lights ---------------------------------------------------------

## Strings of bulbs slung across the street under the canopy, each sagging
## between the fronts, warm and coloured by turns: one MultiMesh of bulbs
## and one of wire.
static func festoons(from_z: float, to_z: float, half: float, height: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Festoons"
	root.set_meta("walk_through", "lights strung over head height")
	var bulbs: Array[Transform3D] = []
	var tints: Array[Color] = []
	var wires: Array[Transform3D] = []
	var palette := [WARM, AMBER, MAGENTA, WARM, CYAN]
	var z := from_z
	var line := 0
	while z <= to_z:
		var a := Vector3(-half, height, z)
		var b := Vector3(half, height, z + 3.0)
		var count := 16
		var prev := a
		for i in count + 1:
			var t := float(i) / count
			var p := a.lerp(b, t) - Vector3(0, sin(PI * t) * 0.9, 0)
			if i > 0:
				var mid := (prev + p) * 0.5
				var along := p - prev
				var basis := Basis.looking_at(along.normalized(), Vector3.UP).scaled(Vector3(0.02, 0.02, along.length()))
				wires.append(Transform3D(basis, mid))
				if i < count:
					bulbs.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.12), p - Vector3(0, 0.08, 0)))
					tints.append(palette[(i + line) % palette.size()])
			prev = p
		z += 8.0
		line += 1
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.5
	bulb_mesh.height = 1.0
	bulb_mesh.radial_segments = 8
	bulb_mesh.rings = 4
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.vertex_color_use_as_albedo = true
	lit.albedo_color = Color(2.2, 2.2, 2.2)
	bulb_mesh.material = lit
	root.add_child(_multi(bulb_mesh, bulbs, tints))
	var wire_mesh := BoxMesh.new()
	wire_mesh.size = Vector3.ONE
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	wire_mesh.material = dark
	root.add_child(_multi(wire_mesh, wires, []))
	return root


# --- Signs -----------------------------------------------------------------------

## A floating sign pointing the way, projected from a disc set flush in the
## floor: the place's name over an arrow, on a pane of light.
static func _way_sign(art: Node3D, at: Vector3, yaw: float, text: String, color: Color) -> void:
	var root := Node3D.new()
	root.name = "Way_" + text.replace(" ", "")
	root.position = at
	root.rotation.y = yaw
	root.set_meta("walk_through", "a hologram, and the flush disc it rises from")
	art.add_child(root)
	var pane := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4.6, 1.3)
	pane.mesh = quad
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.albedo_color = Color(color.r * 0.3, color.g * 0.3, color.b * 0.3, 0.45)
	pane.material_override = glass
	pane.position = Vector3(0, 4.2, 0)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pane)
	for side: float in [1.0, -1.0]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 64
		label.pixel_size = 0.0085
		label.outline_size = 6
		label.modulate = color.lightened(0.35)
		label.position = Vector3(0, 4.25, 0.02 * side)
		label.rotation.y = 0.0 if side > 0.0 else PI
		root.add_child(label)
	_box(root, Vector3(4.7, 0.05, 0.05), Transform3D(Basis.IDENTITY, Vector3(0, 4.88, 0)), _glow_mat(color, 2.0))
	_box(root, Vector3(4.7, 0.05, 0.05), Transform3D(Basis.IDENTITY, Vector3(0, 3.52, 0)), _glow_mat(color, 2.0))
	# The beam it stands on, and the disc in the floor.
	var beam := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.04
	tube.bottom_radius = 0.25
	tube.height = 3.5
	tube.cap_top = false
	tube.cap_bottom = false
	beam.mesh = tube
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.albedo_color = Color(color.r, color.g, color.b, 0.18)
	beam.material_override = light
	beam.position = Vector3(0, 1.75, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var disc := MeshInstance3D.new()
	var flat := CylinderMesh.new()
	flat.top_radius = 0.5
	flat.bottom_radius = 0.5
	flat.height = 0.02
	disc.mesh = flat
	disc.material_override = _glow_mat(color, 1.2)
	disc.position = Vector3(0, 0.035, 0)
	root.add_child(disc)


# --- Helpers ---------------------------------------------------------------------

static func _box(parent: Node3D, size: Vector3, xform: Transform3D, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = xform
	parent.add_child(node)
	return node


static var _glows := {}


static func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var key := "%s:%.2f" % [color.to_html(), energy]
	if _glows.has(key):
		return _glows[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color * 0.3
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	_glows[key] = mat
	return mat


static func _multi(mesh: Mesh, places: Array[Transform3D], tints: Array[Color]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not tints.is_empty()
	mm.mesh = mesh
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
		if not tints.is_empty():
			mm.set_instance_color(i, tints[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
