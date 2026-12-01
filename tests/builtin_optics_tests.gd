extends RefCounted
## Hero guns whose model carries an optic of its own (`Look.GUN_MOUNTS`
## "scope": the Ashfront Carbine's sight, the Longshot DMR's scope) never
## get a second optic stacked over it. A fitted optic stays fitted (its
## stats and slot) but shows no model: it works through the gun's own
## scope, with its eye point on that scope's axis and, for a lens scope or
## a closed scope, a "Lens" on the eyepiece for the picture.
## `-- --groups builtin_optics` runs just these.


static func run(t: Node) -> void:
	print("Look: optics built into hero guns")
	var was := Look.enabled
	Look.enabled = true
	for gun_id: String in ["rifle_carbine", "dmr_longshot"]:
		for optic: String in ["", "optic_reflex", "optic_scope", "optic_longscope"]:
			_check(t, gun_id, optic)
	Look.enabled = was


static func _check(t: Node, gun_id: String, optic: String) -> void:
	var gun := HomeBase.bench_gun(gun_id, [optic] if optic != "" else [])
	var visual := gun.build_visual()
	var model := Look.weapon_model(gun)
	var what := "%s with %s" % [gun_id, optic if optic != "" else "nothing fitted"]
	if model == null:
		t.check(false, "%s: has a model" % what)
		visual.free()
		gun.free()
		return
	visual.add_child(model)
	Look.mount_attachments(visual)
	var file := str(model.get_meta("gun_file", ""))
	var mounts: Dictionary = Look.GUN_MOUNTS.get(file, {})
	if not mounts.has("scope"):
		# Without the hero files the pack model stands in, and takes optics
		# as any gun does.
		t.check(not Look.HERO_GUNS.has(file), "%s: a hero model names its own scope" % what)
		visual.free()
		gun.free()
		return
	var key := "%s@%.3f" % [file, float(model.get_meta("gun_length", Look.GUN_LENGTH))]
	var measured: Dictionary = Look._gun_mounts[key]
	var eyepiece: Vector3 = measured["scope"]
	var closed: bool = measured["scope_closed"]
	var lens_scope := optic != "" and bool(ItemDB.item_stats(optic).get("lens", false))
	var fitted := visual.get_node_or_null("Attachments/optic") as Node3D
	if optic != "":
		t.check(fitted != null and gun.attachment_in("optic") == optic, "%s: the optic is still fitted" % what)
		t.check(fitted != null and fitted.find_children("*", "MeshInstance3D", true, false).is_empty(),
				"%s: no second optic stands over the gun's own" % what)
		var sight := visual.get_node_or_null("Attachments/optic/Sight") as Node3D
		if not lens_scope and not closed:
			t.check(sight == null, "%s: aimed from the gun's own eye point, as with nothing fitted" % what)
			visual.free()
			gun.free()
			return
		t.check(sight != null, "%s: the eye point is the gun's own scope" % what)
		if sight != null:
			var at := (fitted.get_parent() as Node3D).transform * fitted.transform * sight.position
			t.check(Vector2(at.x - eyepiece.x, at.y - eyepiece.y).length() < 0.001 and at.z > eyepiece.z + 0.03,
					"%s: the eye sits on the scope's axis, behind its eyepiece (%s, eyepiece %s)" % [what, at, eyepiece])
	else:
		t.check(visual.get_node_or_null("IronSights") == null, "%s: no iron sights perched on the scope" % what)
		if closed:
			var iron := visual.get_node_or_null("IronSight") as Node3D
			t.check(iron != null and iron.position.distance_to(eyepiece) < 0.001,
					"%s: aimed with nothing fitted, the eye looks through its own scope" % what)
			var bare := visual.get_node_or_null("ScopeSight") as Node3D
			t.check(bare != null and bare.position.distance_to(eyepiece + Vector3(0.0, 0.0, float(measured["scope_relief"]))) < 0.001,
					"%s: and from the same eye point as with an optic fitted" % what)
	var lens := visual.get_node_or_null("Lens") as MeshInstance3D
	var wants_lens := lens_scope or closed
	t.check((lens != null) == wants_lens, "%s: %s" % [what, "a lens picture on its eyepiece" if wants_lens else "looked through, no lens picture"])
	if lens != null:
		t.check(lens.position.distance_to(eyepiece) < 0.01 and lens.position.z >= eyepiece.z,
				"%s: the lens sits on the eyepiece, on the eye's side" % what)
		t.check(visual.find_children("Lens", "", true, false).size() == 1, "%s: one lens, not two" % what)
	visual.free()
	gun.free()
