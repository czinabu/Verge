class_name KitMesh
extends RefCounted
## Big scenery built from many placed pieces of a model kit (the Modular
## Sci-Fi Megakit in `assets/props/megakit`) and plain boxes, merged into
## one mesh with one surface a material, so a whole building or a mile of
## wall costs a few draw calls and nothing a frame.
##
## Kit models' own materials are dropped: each surface is sorted into a key
## by its material's name (`key_of`: "t1", "t2", "t3" for the kit's three
## trim sheets, "glow" and "dark"; anything else, decals and collision
## shapes, is left out), and `build` dresses each key with the material the
## caller gives (`Look.kit_trim` for a trim sheet). Positions, normals and
## the kit's UVs are kept.
## View only: never collision, never built on a server.

const DIR := "res://assets/props/megakit/"
## Kit material names (prefixes) for each key, tried in this order.
const KEYS_BY_NAME := [
	["glow", ["MI_Trim_03_Cables", "M_Glass", "M_Light"]],
	["dark", ["M_Black"]],
	["t1", ["MI_Trim_01"]],
	["t2", ["MI_Trim_02", "MI_PaddedWall"]],
	["t3", ["MI_Trim_03"]],
	["crates", ["MI_Props_Crates"]],
	["props", ["MI_Props_Batch1"]],
]
## The kit's texture sheets, by key (`Look.kit_trim`).
const SHEETS := {"t1": "Trim_01", "t2": "Trim_02", "t3": "Trim_03"}
const PROP_SHEETS := {"crates": "Props_Crates", "props": "Props_Batch1"}

## What was added and is not merged yet, in order: [key, a surface's arrays,
## where it sits (null: its corners are placed already)].
var _added: Array[Array] = []
## key -> [verts, normals, uvs, indices], in the order keys were first used.
var _surfaces := {}
## Each model's drawable surfaces, read once a run: file -> [[mesh, surface, key, xform], ...].
static var _parts := {}


## Adds every drawable surface of kit model `file` at `xform`; returns the
## bounds it covers. `recolor` maps a key to another ("plate" -> "dark").
func add(file: String, xform: Transform3D, recolor := {}) -> AABB:
	var box := AABB(xform.origin, Vector3.ZERO)
	var first := true
	for part: Array in model_parts(file):
		var placed := xform * (part[3] as Transform3D)
		var drawn := placed * (part[0] as Mesh).get_aabb()
		box = drawn if first else box.merge(drawn)
		first = false
		add_mesh(str(recolor.get(part[2], part[2])), part[0], part[1], placed)
	return box


## A plain box of `size` at `xform` on surface `key`.
func add_box(key: String, size: Vector3, xform: Transform3D) -> void:
	add_mesh(key, _unit_box(), 0, xform * Transform3D(Basis.IDENTITY.scaled(size), Vector3.ZERO))


## Adds one surface of `mesh` at `xform` to surface `key`.
func add_mesh(key: String, mesh: Mesh, surface: int, xform: Transform3D) -> void:
	_added.append([key, MeshArrays.of(mesh, surface), xform])


## Adds ready-placed triangles to surface `key` (`uvs` left out: all zero).
## They are kept as they are until merged: never change them afterwards.
func add_arrays(key: String, verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, uvs := PackedVector2Array()) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_added.append([key, arrays, null])


func is_empty() -> bool:
	return _added.is_empty() and _surfaces.is_empty()


## Merges what was added. The long part of a kit: thousands of corners to
## place and turn (Ashfront's wrecks, 60 ms). Numbers only, so any thread may.
func merge() -> void:
	for part: Array in _added:
		_merge_in(part[0], part[1], part[2])
	_added.clear()


## `merge` on another thread while decoration is spread over frames
## (`Look.off_thread`), so `build` has only the mesh to make. Awaited before
## `build` or `node` (`raised` does it itself); false if `art` went
## meanwhile. Add nothing until then.
func merged(art: Node) -> bool:
	return await all_merged(art, [self])


## `merged` for several kits, in one job.
static func all_merged(art: Node, kits: Array) -> bool:
	# The job holds them: whoever waits may be gone before it is done.
	var job := func() -> bool:
		for kit: KitMesh in kits:
			kit.merge()
		return true
	return await Look.off_thread(art, job) == true


func _merge_in(key: String, arrays: Array, at: Variant) -> void:
	if not _surfaces.has(key):
		_surfaces[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
	var into: Array = _surfaces[key]
	var v_out: PackedVector3Array = into[0]
	var n_out: PackedVector3Array = into[1]
	var u_out: PackedVector2Array = into[2]
	var i_out: PackedInt32Array = into[3]
	var start := v_out.size()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals := PackedVector3Array()
	if arrays[Mesh.ARRAY_NORMAL] != null:
		normals = arrays[Mesh.ARRAY_NORMAL]
	# A mirroring transform turns faces inside out: wind them the other way.
	var flip := false
	if at == null:
		v_out.append_array(verts)
		n_out.append_array(normals)
	else:
		var xform: Transform3D = at
		var turn := xform.basis.inverse().transposed()
		flip = xform.basis.determinant() < 0.0
		v_out.append_array(xform * verts)
		var turned := Transform3D(turn, Vector3.ZERO) * normals
		for k in turned.size():
			turned[k] = turned[k].normalized()
		n_out.append_array(turned)
	for k in range(n_out.size(), v_out.size()):
		n_out.append(Vector3.UP)
	if arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == verts.size():
		u_out.append_array(arrays[Mesh.ARRAY_TEX_UV])
	else:
		u_out.resize(v_out.size())
	var from := i_out.size()
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices = PackedInt32Array(range(verts.size()))
	i_out.resize(from + indices.size())
	if flip:
		for k in range(0, indices.size() - 2, 3):
			i_out[from + k] = start + indices[k]
			i_out[from + k + 1] = start + indices[k + 2]
			i_out[from + k + 2] = start + indices[k + 1]
	else:
		for k in indices.size():
			i_out[from + k] = start + indices[k]
	into[0] = v_out
	into[1] = n_out
	into[2] = u_out
	into[3] = i_out


## The merged mesh: one surface a key, in `order` (keys not in it follow),
## each with `materials[key]`. Clears what was added.
func build(materials: Dictionary, order: Array = []) -> ArrayMesh:
	merge()
	var mesh := ArrayMesh.new()
	for key: String in _keys(order):
		_add_surface(mesh, key, materials)
	_surfaces.clear()
	return mesh


func _keys(order: Array) -> Array:
	var keys: Array = order.filter(func(k: Variant) -> bool: return _surfaces.has(k))
	for key: String in _surfaces:
		if not keys.has(key):
			keys.append(key)
	return keys


func _add_surface(mesh: ArrayMesh, key: String, materials: Dictionary) -> void:
	var parts: Array = _surfaces[key]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = parts[0]
	arrays[Mesh.ARRAY_NORMAL] = parts[1]
	arrays[Mesh.ARRAY_TEX_UV] = parts[2]
	arrays[Mesh.ARRAY_INDEX] = parts[3]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, materials.get(key))


## `build` wrapped in a node that casts no shadow unless `shadow`.
func node(title: String, materials: Dictionary, order: Array = [], shadow := false) -> MeshInstance3D:
	return _shown(title, build(materials, order), shadow)


## `node` with nothing long in one frame while decoration is spread: merged
## on another thread (`merged`), then a surface a turn (Ashfront's wrecks,
## half a million corners, took 33 ms to hand over at once). Awaited; null
## if `art` went meanwhile. Add nothing until then.
func raised(art: Node, title: String, materials: Dictionary, order: Array = [], shadow := false) -> MeshInstance3D:
	if not await merged(art):
		return null
	var mesh := ArrayMesh.new()
	for key: String in _keys(order):
		if not await Look.breathe(art):
			return null
		_add_surface(mesh, key, materials)
	_surfaces.clear()
	return _shown(title, mesh, shadow)


static func _shown(title: String, mesh: Mesh, shadow: bool) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.name = title
	shown.mesh = mesh
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return shown


## A kit model's drawable surfaces with their place in the model, read once
## a run: [mesh, surface, key, transform].
static func model_parts(file: String) -> Array:
	if _parts.has(file):
		return _parts[file]
	var found: Array = []
	var scene := load(DIR + file + ".glb") as PackedScene
	if scene == null:
		push_warning("KitMesh: missing model %s" % file)
		_parts[file] = found
		return found
	var root := scene.instantiate() as Node3D
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var piece := child as MeshInstance3D
		if str(piece.name).contains("colonly") or piece.mesh == null:
			continue
		var xform := Transform3D.IDENTITY
		var walk: Node = piece
		while walk != root and walk is Node3D:
			xform = (walk as Node3D).transform * xform
			walk = walk.get_parent()
		for s in piece.mesh.get_surface_count():
			var key := key_of(piece.mesh.surface_get_material(s))
			if key != "":
				found.append([piece.mesh, s, key, xform])
	root.free()
	_parts[file] = found
	return found


## The bounds of a kit model as drawn (no collision shapes).
static func model_box(file: String) -> AABB:
	var box := AABB()
	var first := true
	for part: Array in model_parts(file):
		var placed := (part[3] as Transform3D) * (part[0] as Mesh).get_aabb()
		box = placed if first else box.merge(placed)
		first = false
	return box


## Which key a kit material becomes ("" to leave it out).
static func key_of(material: Material) -> String:
	if material == null:
		return ""
	var named := material.resource_name
	for entry: Array in KEYS_BY_NAME:
		for prefix: String in entry[1]:
			if named.begins_with(prefix):
				return entry[0]
	return ""


## Materials for the three trim sheets, each tinted `tint`, and `suffix` on
## their keys (for a second set, say rusted, in the same mesh).
static func trims(tint: Color, suffix := "") -> Dictionary:
	var out := {}
	for key: String in SHEETS:
		out[key + suffix] = Look.kit_trim(SHEETS[key], tint)
	return out


## Materials for the kit's prop sheets (crates, barrels), tinted `tint`.
static func prop_trims(tint: Color) -> Dictionary:
	var out := {}
	for key: String in PROP_SHEETS:
		out[key] = Look.kit_trim(PROP_SHEETS[key], tint, 0.8, 0.2)
	return out


static var _box_mesh: BoxMesh

static func _unit_box() -> BoxMesh:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
	return _box_mesh
