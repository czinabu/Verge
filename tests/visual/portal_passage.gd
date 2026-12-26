extends RefCounted
## `-- <output_dir> --portal-passage-only [--view third]`, a mode
## `visual_check.gd` finds by itself. The way through a portal, as the game
## plays it (`Main._plunge`, `Main._emerge`, `PortalVeil`): from your base,
## into its door's portal, the lane opening in it and coming up to fill the
## view, the trip to the Concourse over a server of your own, and the way
## out, the Concourse opening through the lane ahead of you. One picture a
## drawn frame through the way in (`passage_in_NN.png`) and the way out
## (`passage_out_NN.png`), and a few of the lane between
## (`passage_lane_NN.png`). The passage steps by at most a 30th of a second
## a frame, so a slow computer still shows every step of it. `--from gate`
## then walks into a Concourse gate to a world (`Main.use_portal`) and
## shoots that way in too (`gate_in_NN.png`, `gate_lane_NN.png`).

const ACCOUNTS := "user://passage_shot_accounts"
const PORT := 24995


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var third := args.find("--view") >= 0 and args.find("--view") + 1 < args.size() and args[args.find("--view") + 1] == "third"
	var tree := vc.get_tree()
	_wipe(ACCOUNTS)
	Profile.tour_on_reset = false
	Profile.reset()
	Profile.home_server = ""
	Profile.player_name = "Wren"
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.host_port = PORT
	main.host_args = PackedStringArray(["--accounts", ACCOUNTS, "--bots", "0"])
	vc.add_child(main)
	for i in 90:
		await tree.process_frame
	Look.in_play = true
	if main.base == null:
		print("passage: no base")
		return
	var view := _controller(main.base)
	if third and view != null and not view.is_third_person():
		view.toggle_view()
	# Stand back from the door, facing it, and walk in as a player would.
	var base: HomeBase = main.base
	var door: Node3D = base.door
	var inward: Vector3 = door.global_transform.basis.z
	var foot := Vector3(door.global_position.x, base.global_position.y + 0.1, door.global_position.z)
	base.player.global_position = foot + inward * 3.2
	base.player.cmd.yaw = atan2(inward.x, inward.z)
	if view != null:
		view.yaw = base.player.cmd.yaw
		view.pitch = 0.0
	for i in 20:
		await tree.process_frame
	await _shot(vc, out_dir, "passage_in_00")
	# The step in: the door's walk-in fires, and the way in plays.
	var shot := 1
	base.player.global_position = foot + inward * 0.6
	while shot < 40:
		await RenderingServer.frame_post_draw
		await _shot(vc, out_dir, "passage_in_%02d" % shot)
		shot += 1
		if main._cover.color.a >= 0.99 and (main._veil == null or not is_instance_valid(main._veil)):
			break
	# The lane, until the Concourse stands.
	var lane_shots := 0
	var waited := 0
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 120_000:
		await tree.process_frame
		waited += 1
		if waited % 60 == 0 and lane_shots < 3:
			await _shot(vc, out_dir, "passage_lane_%02d" % lane_shots)
			lane_shots += 1
		if main.raid != null and main.raid.player != null and main._veil != null and is_instance_valid(main._veil):
			break
	if main._veil == null:
		print("passage: the way out never began (standing %s)" % (main.raid != null and main.raid.player != null))
		return
	var out := 0
	while out < 40 and main._veil != null and is_instance_valid(main._veil):
		await _shot(vc, out_dir, "passage_out_%02d" % out)
		out += 1
		await tree.process_frame
	await _shot(vc, out_dir, "passage_out_%02d" % out)
	print("passage: %d frames in, %d out" % [shot, out + 1])
	if args.find("--from") >= 0 and args.find("--from") + 1 < args.size() and args[args.find("--from") + 1] == "gate":
		await _through_gate(vc, main, out_dir, third)
	main.queue_free()
	for i in 10:
		await tree.process_frame


## In the Concourse once it stands: up to a gate to a world this server
## runs, and through it.
static func _through_gate(vc: Node, main: Node, out_dir: String, third: bool) -> void:
	var tree := vc.get_tree()
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 60_000 and (main._travelling or Look.is_dressing() or main._veil != null):
		await tree.process_frame
	var raid: Raid = main.raid
	if raid == null or raid.player == null:
		print("passage: no Concourse to walk through a gate in")
		return
	var gate: Node3D = null
	var sheet: Node3D = null
	for node in tree.get_nodes_in_group("portal"):
		var portal := node as Node3D
		var where: String = portal.get_meta("destination", "")
		if portal != null and raid.map.is_ancestor_of(portal) and where.begins_with("world:") \
				and not main._route(where.trim_prefix("world:")).is_empty() and portal.get_node_or_null("Glimpse") != null:
			gate = portal
			sheet = portal.get_node("Glimpse")
			break
	if gate == null:
		print("passage: no open gate")
		return
	var view := _controller(main)
	if third and view != null and not view.is_third_person():
		view.toggle_view()
	# Walked up to it (the server places your body online, so it is walked,
	# not put there), steering at its doorway, the last steps into it shot.
	var target := gate.global_position
	var going := str(gate.get_meta("destination", ""))
	var walked := Time.get_ticks_msec()
	var first := true
	Input.action_press("move_forward")
	Input.action_press("sprint")
	while Time.get_ticks_msec() - walked < 90_000 and main._veil == null and main._cover.color.a < 0.99:
		var gap := target - raid.player.global_position
		gap.y = 0.0
		if view != null and gap.length() > 0.3:
			view.yaw = atan2(-gap.x, -gap.z)
			view.pitch = 0.0
		if gap.length() < 9.0 and first:
			first = false
			Input.action_release("sprint")
			await _shot(vc, out_dir, "gate_in_00")
		await tree.process_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if main._veil == null:
		print("passage: never reached the gate")
		return
	var shot := 1
	while shot < 40:
		await _shot(vc, out_dir, "gate_in_%02d" % shot)
		shot += 1
		if main._cover.color.a >= 0.99 and (main._veil == null or not is_instance_valid(main._veil)):
			break
	for i in 2:
		for f in 20:
			await tree.process_frame
		await _shot(vc, out_dir, "gate_lane_%02d" % i)
	print("passage: through the %s gate, %d frames in" % [going, shot])


static func _shot(vc: Node, out_dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	vc.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


static func _controller(root: Node) -> PlayerController:
	for node in root.find_children("*", "PlayerController", true, false):
		return node as PlayerController
	return null


static func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
