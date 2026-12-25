extends RefCounted
## Our own guns and attachments, built in Blender for this game
## (`tools/blender/guns`, `tools/blender/build_guns.py`): every gun model of
## ours carries the markers the hands, the eye and the attachments go on,
## every attachment has a model of its own that `Look.dress_attachment`
## swaps in for its greybox, an optic's eye point lands on the gun's sight
## line, a scope's lens picture on its eyepiece, and a fitted optic folds
## the gun's iron sights away. `-- --groups own_guns` runs just these.

const MARKERS := ["Grip", "Trigger", "Sight", "Muzzle"]
## The long guns: a sidearm takes no attachments.
const GUNS := ["rifle_carbine", "rifle_scrap", "smg_stinger", "dmr_longshot", "shotgun_breacher", "launcher_flak"]


static func run(t: Node) -> void:
	print("Look: our own guns and attachments")
	var was := Look.enabled
	Look.enabled = true
	_check_models(t)
	_check_scrap(t)
	_check_attachment_files(t)
	for gun_id: String in GUNS:
		_check_gun(t, gun_id)
	for optic: String in ["optic_reflex", "optic_scope", "optic_longscope"]:
		_check_optic(t, optic)
	Look.enabled = was


## Every gun model of ours in `GUN_MODELS` loads and names its markers.
static func _check_models(t: Node) -> void:
	for entry: Array in Look.GUN_MODELS:
		var file := str(entry[1])
		if not file.begins_with(Look.OWN_GUN_PREFIX):
			continue
		var scene := load(Look.OWN_GUNS + file) as PackedScene
		t.check(scene != null, "%s loads" % file)
		if scene == null:
			continue
		var model := scene.instantiate()
		var missing: Array[String] = []
		for name: String in MARKERS:
			if model.find_child(name, true, false) == null:
				missing.append(name)
		t.check(missing.is_empty(), "%s has its markers (missing %s)" % [file, missing])
		model.free()


## The free starter rifle wears its own salvage model, merged to a mesh a
## material like the rest (a draw each).
static func _check_scrap(t: Node) -> void:
	var gun := Gun.new()
	gun.item_id = "rifle_scrap"
	var holder := Look.weapon_model(gun)
	gun.free()
	t.check(holder != null and str(holder.get_meta("gun_file", "")) == "Verge_Scrap.glb",
			"the scrap rifle wears Verge_Scrap.glb")
	if holder == null:
		return
	var mats := {}
	for m: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i)
			mats[mat.resource_name if mat != null else ""] = true
	t.check(mats.size() <= 7, "the scrap rifle keeps to seven materials (%s)" % [mats.keys()])
	holder.free()


## Every attachment's model stat has a model of ours.
static func _check_attachment_files(t: Node) -> void:
	for id: String in _attachments():
		var model := str(ItemDB.item_stats(id).get("model", ""))
		t.check(ResourceLoader.exists(Look.OWN_ATTACHMENTS + "Verge_Att_%s.glb" % model),
				"%s has its own model (%s)" % [id, model])


## Each gun with each attachment its slots take: dressed, on its mount, and
## no greybox left over.
static func _check_gun(t: Node, gun_id: String) -> void:
	for id: String in _attachments():
		if Loadout.attachment_slot(id) == "optic":
			continue
		var gun := HomeBase.bench_gun(gun_id, [id])
		var visual := gun.build_visual()
		var model := Look.weapon_model(gun)
		var what := "%s with %s" % [gun_id, id]
		if model == null:
			t.check(false, "%s: has a model" % what)
		else:
			visual.add_child(model)
			Look.mount_attachments(visual)
			var part := visual.get_node_or_null("Attachments/" + Loadout.attachment_slot(id)) as Node3D
			if gun_id == "shotgun_breacher" and Loadout.attachment_slot(id) == "magazine":
				# Fed from its tube: a box magazine counts but is not shown.
				t.check(part != null and not part.visible, "%s: fitted but unseen on a tube-fed gun" % what)
				visual.free()
				gun.free()
				continue
			t.check(part != null and part.has_meta("dressed"), "%s: wears its own model" % what)
			if part != null and Loadout.attachment_slot(id) == "magazine":
				# It hangs the way the gun's own magazine goes in: straight
				# down a rifle's well, down the grip of a grip-fed gun,
				# leaning forward out of the flak launcher.
				var down := -(part.basis * Vector3.UP)
				var want: float = {"smg_stinger": 0.25, "launcher_flak": -0.12}.get(gun_id, 0.0)
				t.check(down.y < -0.9 and absf(down.z - want) < 0.1, "%s: hangs raked with the gun's own (%s)" % [what, down])
			if part != null:
				var meshes := part.find_children("*", "MeshInstance3D", true, false)
				t.check(not meshes.is_empty() and meshes.size() <= 8,
						"%s: its parts merged to a few meshes (%d)" % [what, meshes.size()])
		visual.free()
		gun.free()


## An optic on the carbine: dressed, its eye on the irons' line (they share
## one), the irons folded away, and a scope's lens on its eyepiece.
static func _check_optic(t: Node, optic: String) -> void:
	var gun := HomeBase.bench_gun("rifle_carbine", [optic])
	var visual := gun.build_visual()
	var model := Look.weapon_model(gun)
	var what := "rifle_carbine with %s" % optic
	visual.add_child(model)
	Look.mount_attachments(visual)
	var part := visual.get_node_or_null("Attachments/optic") as Node3D
	t.check(part != null and part.has_meta("dressed"), "%s: wears its own model" % what)
	var key := "%s@%.3f" % [str(model.get_meta("gun_file")), float(model.get_meta("gun_length", Look.GUN_LENGTH))]
	var mounts: Dictionary = Look._gun_mounts[key]
	var sight := part.get_node_or_null("Sight") as Node3D if part != null else null
	if sight != null:
		var at := (part.get_parent() as Node3D).transform * part.transform * sight.position
		var irons: Vector3 = mounts["sight"]
		t.check(absf(at.y - irons.y) < 0.012 and absf(at.x - irons.x) < 0.002,
				"%s: the eye sits on the irons' line (%s, irons %s)" % [what, at, irons])
	var shown := 0
	for node in model.find_children("Iron*", "MeshInstance3D", true, false):
		shown += 1 if (node as Node3D).visible else 0
	t.check(shown == 0, "%s: the iron sights fold away" % what)
	if bool(ItemDB.item_stats(optic).get("lens", false)):
		var lens := part.get_node_or_null("Lens") as MeshInstance3D
		var eyepiece := (lens.position if lens != null else Vector3.ZERO)
		t.check(lens != null and eyepiece.z > 0.03 and eyepiece.z < sight.position.z,
				"%s: the lens picture sits on the eyepiece, before the eye (%s)" % [what, eyepiece])
	visual.free()
	gun.free()


static func _attachments() -> Array[String]:
	var out: Array[String] = []
	for id: String in ItemDB.all_ids():
		if ItemDB.has_tag(id, "attachment"):
			out.append(id)
	return out
