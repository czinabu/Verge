## Writes where the game closes the weapon hand on each melee model, for the
## Blender grip fitter (`make_grips.py`): the same holder `Look._melee_model`
## builds, read back as metres up from the model's foot to the hand, and
## each model as it is drawn (its handle slimmed, `Look.slim_handle`) beside
## the file, for Blender to fit the fingers to.
##   godot --headless --path . -s tools/blender/game_grips.gd -- <out.json>
extends SceneTree

var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var look: Node = root.get_node("Look")
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "user://game_grips.json"
	var out_dir := path.get_base_dir()
	var out := {}
	var rows: Array = look.MELEE_MODELS.duplicate()
	rows.append(look.DEFAULT_MELEE)
	for pick: Array in rows:
		if pick[1] == "":
			continue
		var model: Node3D = look._instance(look.melee_path(pick[1]))
		if model == null:
			continue
		var holder := Node3D.new()
		holder.add_child(model)
		look._fit(model, look.melee_path(pick[1]), pick[2], true)
		model.transform = Transform3D(look.strike_turn(pick[6]), Vector3.ZERO) * model.transform
		holder.position.y = -pick[3]
		var key := "%s@%.2f" % [pick[1], pick[2]]
		look._fit_hands(holder, key, false, look.haft_grip(pick))
		look.slim_handle(holder, key, look.melee_path(pick[1]))
		# The model as drawn (its handle slimmed), its foot at the origin on
		# the handle's line, y up the handle: the hand closes `grip` metres
		# up that line.
		var grip := -holder.position.y
		holder.position.y = 0.0
		var scene := Node3D.new()
		scene.add_child(holder)
		var glb := out_dir.path_join("%s_%d.glb" % [pick[1].get_basename(), roundi(pick[2] * 100.0)])
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_scene(scene, state)
		doc.write_to_filesystem(state, glb)
		out[key] = {"file": pick[1], "length": pick[2], "grip": grip, "glb": ProjectSettings.globalize_path(glb)}
		scene.free()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	print("wrote ", path)
	quit(0)
	return true
