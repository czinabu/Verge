extends RefCounted
## The shaders Godot makes for its own materials, kept when the place they
## were drawn in goes and made ahead of the first trip to a new one
## (`MaterialKinds`). `-- --groups material_kinds` runs just these.

const Kinds := preload("res://core/visual/material_kinds.gd")


static func run(t: Node) -> void:
	print("Kinds of material")
	var were := Kinds._kept
	Kinds._kept = {}
	_check_kind(t)
	_check_kept(t)
	_check_opened(t)
	_check_written(t)
	await _check_ahead(t)
	await _check_lists(t)
	Kinds._kept = were


static func _check_kind(t: Node) -> void:
	var red := StandardMaterial3D.new()
	red.albedo_color = Color.RED
	red.roughness = 0.2
	red.albedo_texture = GradientTexture2D.new()
	t.check(Kinds.of(red).is_empty(), "a colour, a number and a picture are no kind of their own")
	red.emission_enabled = true
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var kind := Kinds.of(red)
	t.check(kind == {"transparency": BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "cull_mode": BaseMaterial3D.CULL_DISABLED, "emission_enabled": true},
			"what it has turned on is (%s)" % kind)
	var packed := ORMMaterial3D.new()
	t.check(Kinds.of(packed) != Kinds.of(StandardMaterial3D.new()) and Kinds.bare(Kinds.of(packed)) is ORMMaterial3D,
			"and so is a material that reads its three maps from one")
	var bare := Kinds.bare(kind)
	t.check(Kinds.of(bare) == kind and bare.albedo_texture == null and bare.albedo_color == Color.WHITE, "a bare one of the same kind has nothing else")
	t.check(Kinds.make(kind) and not Kinds.make(Kinds.of(red)), "a kind is kept once")
	t.check(not Kinds.make(JSON.parse_string(JSON.stringify(kind))), "also when it was read from a file")
	t.check(Kinds.make({"emission_enabled": true, "no_such_option": 3}) and not Kinds.make({"emission_enabled": true}),
			"an option Godot has since dropped is passed over")


## Everything a place can be drawn in, found on its way out.
static func _check_kept(t: Node) -> void:
	Kinds._kept = {}
	var place := Node3D.new()
	var kinds := []
	var next := func() -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		var n := kinds.size() + 1
		material.emission_enabled = n & 1
		material.normal_enabled = n & 2
		material.rim_enabled = n & 4
		material.uv1_triplanar = n & 8
		kinds.append(Kinds.of(material))
		return material
	var boxed := func() -> BoxMesh:
		var box := BoxMesh.new()
		box.material = next.call()
		return box
	var shape := MeshInstance3D.new()
	shape.mesh = boxed.call()
	shape.material_overlay = next.call()
	shape.material_overlay.next_pass = next.call()
	place.add_child(shape)
	var over := MeshInstance3D.new()
	over.mesh = BoxMesh.new()
	over.set_surface_override_material(0, next.call())
	shape.add_child(over)
	var whole := MeshInstance3D.new()
	whole.material_override = next.call()
	place.add_child(whole)
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.mesh = boxed.call()
	place.add_child(many)
	var spray := GPUParticles3D.new()
	spray.draw_passes = 2
	spray.draw_pass_2 = boxed.call()
	spray.process_material = ParticleProcessMaterial.new()
	place.add_child(spray)
	var puffs := CPUParticles3D.new()
	puffs.mesh = boxed.call()
	place.add_child(puffs)
	var own := MeshInstance3D.new()
	own.mesh = BoxMesh.new()
	own.material_override = ShaderMaterial.new()
	(own.material_override as ShaderMaterial).shader = load("res://assets/shaders/portal_surface.gdshader")
	place.add_child(own)
	var written := MeshInstance3D.new()
	written.material_override = ShaderMaterial.new()
	(written.material_override as ShaderMaterial).shader = Shader.new()
	place.add_child(written)
	var seen := {}
	Kinds.keep(place, seen)
	t.check(kinds.size() == 8 and kinds.all(func(kind: Dictionary) -> bool: return Kinds._kept.has(kind.hash())),
			"a place's kinds are kept, whatever they are drawn on (%d)" % kinds.size())
	t.check(Kinds._kept.has("res://assets/shaders/portal_surface.gdshader") and Kinds._kept.values().has(spray.process_material)
			and Kinds._kept.size() == kinds.size() + 2, "a shader of our own by its file, particles as they are, and one written in a script not at all")
	t.check(Kinds.under(place, seen).is_empty(), "nothing is looked at twice")
	place.free()


## What a model wears in its file may be painted over before anyone sees it.
## A gun an earlier group had in hand may have its worn surface on by now.
static func _check_opened(t: Node) -> void:
	Kinds._kept = {}
	var were := Look._files_opened
	Look._files_opened = {}
	var path := Look.OWN_GUNS + "Verge_Carbine.glb"
	var model := Look._instance(path)
	var worn := Kinds.under(model)
	model.free()
	t.check(not worn.is_empty() and worn.all(func(material: Material) -> bool: return Kinds._kept.has(
			Kinds.of(material).hash() if material is BaseMaterial3D else (material as ShaderMaterial).shader.resource_path)),
			"the kinds in a model's file are kept as it is first opened (%d)" % Kinds._kept.size())
	Kinds._kept = {}
	Look._instance(path).free()
	t.check(Kinds._kept.is_empty(), "and looked for that once")
	Look._files_opened = were


## Shaders written in a script: one each for good, however many draw with it.
static func _check_written(t: Node) -> void:
	Kinds._kept = {}
	var code := "shader_type spatial;\nrender_mode unshaded;"
	var first := Kinds.written(code)
	t.check(first.code == code and Kinds.written(code) == first and Kinds.written(code + "\n") != first, "a shader written in a script is made once")
	var watches: Array[Hud.Wrist] = [Hud.Wrist.new(), Hud.Wrist.new()]
	var lifts := watches.map(func(watch: Hud.Wrist) -> ShaderMaterial: return watch._layer_material(Hud.Wrist.LIFT_SHADER, true, 12))
	var under: ShaderMaterial = watches[0]._layer_material(Hud.Wrist.LIFT_SHADER, false, 12)
	t.check(lifts[0] != lifts[1] and lifts[0].shader == lifts[1].shader and under.shader != lifts[0].shader,
			"and the next life's watch is drawn with this one's")
	for watch in watches:
		watch.free()


static func _check_ahead(t: Node) -> void:
	Kinds._kept = {}
	var was := [Look.enabled, Look.kind_gap_ms, Look.spread_dressing]
	var kinds := [{"rim_enabled": true}, {"rim_enabled": true}, {"grow": true}, {"clearcoat_enabled": true}]
	Look.enabled = false
	Look.make_kinds(kinds)
	t.check(Kinds._kept.is_empty(), "nothing is made for a server")
	Look.enabled = true
	Look.kind_gap_ms = 30
	Look.make_kinds(kinds)
	Look.make_kinds([{"fixed_size": true}])
	t.check(Kinds._kept.size() == 1 and Kinds._kept.has({"rim_enabled": true}.hash()), "a place's kinds are made one at a time")
	var most := 0
	var give_up := Time.get_ticks_msec() + 20000
	while Look._making_kinds and Time.get_ticks_msec() < give_up:
		var before := Kinds._kept.size()
		await t.get_tree().process_frame
		most = maxi(most, Kinds._kept.size() - before)
	t.check(Kinds._kept.size() == 4 and most == 1, "never two in a frame (%d), and all come in the end (%d)" % [most, Kinds._kept.size()])
	Look.kind_gap_ms = 60000
	Look.spread_dressing = true
	Look.make_kinds([{"rim_enabled": true, "grow": true}, {"rim_enabled": true, "fixed_size": true}])
	for i in 3:
		await t.get_tree().process_frame
	t.check(Kinds._kept.size() == 6, "under the lane they follow one another")
	Look.enabled = was[0]
	Look.kind_gap_ms = was[1]
	Look.spread_dressing = was[2]


## The lists the game ships (`art_kinds.json`).
static func _check_lists(t: Node) -> void:
	for id: String in ["plaza", "ashfront", "frostline"]:
		Kinds._kept = {}
		var kinds: Array = Worlds.get_world(id).art_kinds()
		var known: Dictionary = Kinds._options()
		var strange := kinds.filter(func(kind: Dictionary) -> bool:
			return kind.keys().any(func(option: String) -> bool: return option != "orm" and not known.has(option)))
		var made := kinds.filter(func(kind: Dictionary) -> bool: return Kinds.make(kind)).size()
		t.check(made > 10 and made == kinds.size() and strange.is_empty(), "%s lists its kinds, each once (%d)" % [id, made])
	t.check(Worlds.get_world("range").art_kinds().is_empty(), "a world with no list has none")
	await t.frames(1)
