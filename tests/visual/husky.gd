extends RefCounted
## `--husky-only`, a mode `visual_check.gd` finds by itself: the Husky
## (`bike_husky`). `-- <output_dir> --husky-only` saves, to
## `<output_dir>/husky/`, what `--comet-only` does for the Comet, on the Test
## Range. With `--snow` it is in Frostline instead: "parked" where the valley
## has one by the lake, then ridden: "ride_side", "ride_front", "ride_back"
## (a turn on the ice, snow flying). `--views a,b` for a few of them. Run it
## with `--fixed-fps 60`.

const Comet := preload("res://tests/visual/comet.gd")
const RangeShots := preload("res://tests/visual/range.gd")

const RIDE := [
	["ride_side", Vector3(6.4, 1.2, 0.6), Vector3(0, 0.75, 0.6)],
	["ride_front", Vector3(-3.6, 1.2, -4.8), Vector3(0, 0.75, 0)],
	["ride_back", Vector3(2.6, 1.9, 6.6), Vector3(0, 0.7, 0)],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	if not args.has("--snow"):
		args = args.duplicate()
		args.append_array(["--ride", "bike_husky", "--dir", "husky"])
		await Comet.shoot(v, out_dir, args)
		return
	var dir := out_dir.path_join("husky")
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	await v._settle(5)
	var bike: Node3D = raid.vehicles[1]
	var player := raid.player
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.far = 2500.0
	raid.add_child(cam)
	cam.make_current()
	player.visible = false
	player.global_position = bike.global_position + Vector3(2.5, 0.2, 0)
	await Comet._wait(v, 30)
	await Comet._from(v, cam, bike, ["parked", Vector3(-3.6, 1.5, -4.8), Vector3(0, 0.7, 0)], dir.path_join("parked.png"))
	player.visible = true
	bike.mount(player)
	player.active_weapon_index = -1
	player._refresh_weapon_visuals()
	var only := RangeShots._arg(args, "--views", "")
	var view_scale: float = v.get_viewport().scaling_3d_scale
	for view: Array in RIDE:
		if only != "" and not str(view[0]) in only.split(","):
			continue
		# Up to speed in a gentle bend with every frame's snow drawn at the end.
		player.cmd.move = Vector2(0.25, 1.0)
		# The run-up is not drawn, and the snow's half second is drawn small.
		RenderingServer.render_loop_enabled = false
		v.get_viewport().scaling_3d_scale = 0.25
		for i in 80:
			if i == 40:
				RenderingServer.render_loop_enabled = true
			elif i == 77:
				v.get_viewport().scaling_3d_scale = view_scale
			cam.global_position = bike.global_position + bike.global_basis * (view[1] as Vector3)
			cam.look_at(bike.global_position + bike.global_basis * (view[2] as Vector3))
			await v._settle(1)
		await v._shot(dir.path_join(str(view[0]) + ".png"))
	raid.queue_free()
