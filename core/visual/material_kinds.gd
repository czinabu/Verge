extends RefCounted
## Keeps the shaders Godot makes for its own materials. It makes one for each
## kind of material in use (which of its options are on, never its colours,
## numbers or pictures), draws every material of that kind with it, and throws
## it away with the last of them. Making one holds the renderer up, even read
## from its cache on disk (6 to 26 ms in a test run, where one of a kind
## already there takes 0.1), so a place taken down with its kinds had every
## later visit wait for them all again. One bare material of each kind is
## kept for good instead (`keep`), and those of a place nobody has been to yet
## can be made ahead of the trip (`make`).

## What tells one kind from another: the options of a `BaseMaterial3D` that
## are on or off or picked from a list, as they are on a new one.
static var _plain := {}
## Those that only set a number in the shader.
const NUMBERS: Array[String] = ["heightmap_min_layers", "heightmap_max_layers", "particles_anim_h_frames",
		"particles_anim_v_frames", "particles_anim_loop", "ao_texture_channel", "metallic_texture_channel",
		"refraction_texture_channel", "stencil_reference"]
## What is kept, by kind: a bare material, or what else holds a shader (one
## of our own from its file, by its path, or written in a script, by its code).
static var _kept := {}


static func _options() -> Dictionary:
	if _plain.is_empty():
		var fresh := StandardMaterial3D.new()
		for option: Dictionary in ClassDB.class_get_property_list("BaseMaterial3D", true):
			var named: String = option["name"]
			if option["type"] in [TYPE_BOOL, TYPE_INT] and int(option["usage"]) & PROPERTY_USAGE_STORAGE and named not in NUMBERS:
				_plain[named] = fresh.get(named)
	return _plain


## `material`'s kind: its options that are not as they are on a new one, by
## name. Plain enough for a JSON file (`WorldDef.art_kinds`).
static func of(material: BaseMaterial3D) -> Dictionary:
	var plain := _options()
	var kind := {}
	for option: String in plain:
		var value: Variant = material.get(option)
		if value != plain[option]:
			kind[option] = value
	if material is ORMMaterial3D:
		kind["orm"] = true
	return kind


## A material of `kind` (`of`, or read from a file, which has its numbers as
## fractions) with nothing else set: no colour, no picture.
static func bare(kind: Dictionary) -> BaseMaterial3D:
	var plain := _options()
	var out: BaseMaterial3D = ORMMaterial3D.new() if kind.has("orm") else StandardMaterial3D.new()
	for option: String in kind:
		if plain.has(option):
			out.set(option, int(kind[option]) if plain[option] is int else bool(kind[option]))
	return out


## Keeps a bare material of `kind`, its shader made there and then. False if
## one is kept already.
static func make(kind: Dictionary) -> bool:
	var material := bare(kind)
	var key := of(material).hash()
	if _kept.has(key):
		return false
	# Asking for it has the shader made now and not at the end of the frame,
	# by when whatever the kind was taken from may be gone, its shader with it.
	material.get_rid()
	_kept[key] = material
	return true


## Keeps the shader of everything `root` and what is under it is drawn in,
## all about to be freed. `seen` holds the materials looked at already, so a
## place taken down piece by piece asks once about those its pieces share.
static func keep(root: Node, seen: Dictionary) -> void:
	for material in under(root, seen):
		if material is BaseMaterial3D:
			var kind := of(material)
			if not _kept.has(kind.hash()):
				make(kind)
		elif material is ShaderMaterial:
			# One written in a script is kept from the start (`written`).
			var shader := (material as ShaderMaterial).shader
			if shader != null and shader.resource_path != "":
				_kept[shader.resource_path] = shader
		elif material is ParticleProcessMaterial:
			_kept[_particles(material)] = material


## The shader written in `code`, one for all who draw with it and kept for
## good: a `Shader.new()` of one's own is made again each time, however many
## are the same (the watch, the visor and the phone put up 14 every trip).
## Never change its `code`.
static func written(code: String) -> Shader:
	if not _kept.has(code):
		var shader := Shader.new()
		shader.code = code
		_kept[code] = shader
	return _kept[code]


## The materials `root` and what is under it are drawn in, but for those in
## `seen`, which it adds them to.
static func under(root: Node, seen := {}) -> Array[Material]:
	var out: Array[Material] = []
	var nodes := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		nodes.append(root)
	for node: GeometryInstance3D in nodes:
		var mesh: Mesh = null
		_add(node.material_override, seen, out)
		_add(node.material_overlay, seen, out)
		if node is MeshInstance3D:
			var shape := node as MeshInstance3D
			mesh = shape.mesh
			for s in shape.get_surface_override_material_count():
				_add(shape.get_surface_override_material(s), seen, out)
		elif node is MultiMeshInstance3D:
			var many := (node as MultiMeshInstance3D).multimesh
			mesh = many.mesh if many != null else null
		elif node is GPUParticles3D:
			var spray := node as GPUParticles3D
			_add(spray.process_material, seen, out)
			for p in spray.draw_passes:
				_add_mesh(spray.get_draw_pass_mesh(p), seen, out)
		elif node is CPUParticles3D:
			mesh = (node as CPUParticles3D).mesh
		_add_mesh(mesh, seen, out)
	return out


static func _add_mesh(mesh: Mesh, seen: Dictionary, out: Array[Material]) -> void:
	if mesh == null or seen.has(mesh.get_instance_id()):
		return
	seen[mesh.get_instance_id()] = true
	for s in mesh.get_surface_count():
		_add(mesh.surface_get_material(s), seen, out)


static func _add(material: Material, seen: Dictionary, out: Array[Material]) -> void:
	while material != null and not seen.has(material.get_instance_id()):
		seen[material.get_instance_id()] = true
		out.append(material)
		material = material.next_pass


## What tells one kind of particles from another: their options, and which
## of their curves and ramps there are.
static func _particles(material: ParticleProcessMaterial) -> int:
	var kind := []
	for option: Dictionary in ClassDB.class_get_property_list("ParticleProcessMaterial", true):
		if int(option["usage"]) & PROPERTY_USAGE_STORAGE:
			match int(option["type"]):
				TYPE_BOOL, TYPE_INT:
					kind.append(material.get(option["name"]))
				TYPE_OBJECT:
					kind.append(material.get(option["name"]) != null)
	return kind.hash()


## Lets go of them all, at quit.
static func let_go() -> void:
	_kept.clear()
