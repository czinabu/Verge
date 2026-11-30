extends RefCounted
## `-- <output_dir> --arrival-only`, a mode `visual_check.gd` finds by itself.
## What a trip's arrival costs: for each world, how long a client takes to
## stand the world up (`Raid.start_client`) in one go, then the same with its
## decoration spread over frames as it is under the lane between worlds
## (`Look.spread_dressing`): the frame that builds it, the frame after it
## (`*_first_frame`), the longest frame
## after it, and how long the decoration takes to finish. Nothing is drawn
## (no camera), so the frames are the work alone. Run twice: the first visit
## is cold. Both ways must give the same decoration (`*_pieces`, the nodes
## under its `Dressing`). Add `--prepared` to work out each world's ground ahead first
## (`WorldDef.prepare_map`), as a trip through a gate does. Writes
## `arrival.json` to the output folder, and, with a display (not
## `--headless`), one picture of each world as it stands after the second
## pass, `arrival_<world>.png`, from its first player spawn. `--world <id>`
## measures one world; a safe zone is measured with its people (`PlazaView`).


const PLAZA_VIEW := preload("res://core/social/plaza_view.gd")


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var prepared := "--prepared" in args
	var out := {}
	var worlds: Array = Worlds.raid_worlds()
	worlds.append(Worlds.social_world())
	var only := args.find("--world")
	if only >= 0 and only + 1 < args.size():
		worlds = worlds.filter(func(w: WorldDef) -> bool: return w.id == args[only + 1])
	for pass_index in 2:
		for world: WorldDef in worlds:
			if prepared:
				world.prepare_map()
			var times := {}
			for spread: bool in [false, true]:
				var tag := "spread" if spread else "at_once"
				Look.spread_dressing = spread
				await vc.get_tree().process_frame
				var began := Time.get_ticks_usec()
				var raid := world.new_raid()
				vc.add_child(raid)
				raid.start_client(world)
				if world.safe_zone:
					# A safe zone's people come with it (`PlazaView`, its locals).
					var view: Node = PLAZA_VIEW.new()
					view.setup(raid, {}, {})
					raid.add_child(view)
				times[tag + "_build"] = (Time.get_ticks_usec() - began) / 1000.0
				# The frame after: what the build left for the end of its
				# frame (bodies are dressed there) lands in it.
				began = Time.get_ticks_usec()
				await vc.get_tree().process_frame
				times[tag + "_first_frame"] = (Time.get_ticks_usec() - began) / 1000.0
				var worst := 0.0
				var frames := 0
				var dressing := Time.get_ticks_usec()
				while Look.is_dressing() and frames < 2000:
					began = Time.get_ticks_usec()
					await vc.get_tree().process_frame
					worst = maxf(worst, (Time.get_ticks_usec() - began) / 1000.0)
					frames += 1
				var dressing_node := raid.find_child("Dressing", true, false)
				times[tag + "_pieces"] = dressing_node.get_child_count(true) + dressing_node.find_children("*", "", true, false).size() if dressing_node != null else 0
				if spread:
					times["spread_worst_frame"] = worst
					times["spread_frames"] = frames
					times["spread_dressed_ms"] = (Time.get_ticks_usec() - dressing) / 1000.0
				if spread and pass_index == 1:
					await _picture(vc, raid, out_dir.path_join("arrival_%s.png" % world.id))
				raid.queue_free()
				await vc._settle(3)
			Look.spread_dressing = false
			print("arrival %s pass %d: %s" % [world.id, pass_index + 1, JSON.stringify(times)])
			out["%s_%d" % [world.id, pass_index + 1]] = times
	var file := FileAccess.open(out_dir.path_join("arrival.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(out, "\t"))


## One picture of the world just stood up, from its first player spawn. Needs
## a display: a headless run draws nothing, so it says so and goes on.
static func _picture(vc: Node, raid: Raid, path: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("arrival: no display, no picture of ", raid.world.id)
		return
	var spawns := raid._map_nodes("spawn_player")
	var from := Vector3(0, 1.7, 0)
	if not spawns.is_empty():
		from = spawns[0].global_position + Vector3(0, 1.7, 0)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 1500.0
	raid.add_child(cam)
	cam.current = true
	var aim := Vector3(0, from.y, 0)
	if aim.distance_to(from) < 1.0:
		aim = from + Vector3(0, 0, -10)
	cam.look_at_from_position(from, aim)
	await vc._settle(5)
	await vc._shot(path)
