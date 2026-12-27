extends RefCounted
## `--outrider-only`, a mode `visual_check.gd` finds by itself: the Outrider
## (`bike_outrider`) on the Test Range with a driver and a gunner.
## `-- <output_dir> --outrider-only` saves, to `<output_dir>/outrider/`:
## "side" and "front" (the concept's two views), "back", "aim_right",
## "aim_left" (at the end of the gun's arc, aiming past it) and "aim_up",
## "bars", "bars_right" and "bars_left" (the gunner's hands, close),
## "parked" and "beside" (next to the Scrapper), and what the gunner sees,
## "gunner_first", "gunner_right" and "gunner_third", then the driver,
## "driver_first" and "driver_third". Run it with `--fixed-fps 60`;
## `--views side,front` saves only those.

const RangeShots := preload("res://tests/visual/range.gd")
const Comet := preload("res://tests/visual/comet.gd")

## Where the camera stands from the bike, what it looks at, and where the
## gunner aims: [name, offset, look, degrees right, degrees up].
const VIEWS := [
	["side", Vector3(6.2, 1.1, 0.0), Vector3(0, 0.75, 0), 0.0, 0.0],
	["front", Vector3(3.6, 1.3, -4.6), Vector3(0, 0.75, 0), 0.0, 0.0],
	["back", Vector3(3.2, 2.0, 4.6), Vector3(0, 0.75, 0), 0.0, 0.0],
	["left", Vector3(-6.0, 1.3, -1.6), Vector3(0, 0.75, 0), 0.0, 0.0],
	["aim_right", Vector3(3.6, 1.9, -4.2), Vector3(0, 0.75, 0), 90.0, 0.0],
	["aim_left", Vector3(2.6, 2.4, -4.6), Vector3(0, 0.75, 0), -60.0, 0.0],
	["bars", Vector3(1.9, 2.0, 1.5), Vector3(0.36, 1.0, 0.2), 0.0, 0.0],
	["bars_right", Vector3(1.0, 2.6, -1.1), Vector3(0.36, 1.0, 0.5), 90.0, 0.0],
	["bars_left", Vector3(1.9, 2.0, 1.5), Vector3(0.36, 1.0, 0.2), -20.0, 0.0],
	["aim_up", Vector3(5.6, 1.3, -1.6), Vector3(0, 0.75, 0), 30.0, 30.0],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join("outrider")
	DirAccess.make_dir_recursive_absolute(dir)
	var only: String = RangeShots._arg(args, "--views", "")
	var wanted := func(shot: String) -> bool: return only == "" or shot in only.split(",")
	var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine", "pistol_service", "plate_light"])
	var raid: Raid = staged.raid
	var player: Actor = staged.player
	var controller: PlayerController = staged.controller
	var hud: CanvasLayer = staged.hud
	hud.visible = false
	var at := player.global_position + Vector3(0, 0.2, -4.0)
	var bike: Node3D = raid.spawn_vehicle("bike_outrider", at, 0.0)
	var mate := Actor.new()
	raid.add_child(mate)
	mate.global_position = player.global_position + Vector3(2, 0, 2)
	await Comet._wait(v, 20)
	mate.set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 30.0
	raid.add_child(cam)
	cam.make_current()
	player.visible = false
	mate.visible = false
	if wanted.call("parked"):
		await Comet._from(v, cam, bike, VIEWS[1], dir.path_join("parked.png"))
	if wanted.call("beside"):
		var other: Node3D = raid.spawn_vehicle("bike_scrapper", at + Vector3(2.1, 0, 0), 0.0)
		await Comet._wait(v, 20)
		await Comet._from(v, cam, bike, ["beside", Vector3(-3.4, 1.8, 6.0), Vector3(0.9, 0.55, 0)], dir.path_join("beside.png"))
		other.global_position += Vector3(40, 0, 0)
	player.visible = true
	mate.visible = true
	bike.crash_from = INF  # The shots set its speed at once: no crash.
	bike.mount(mate)
	bike.mount(player, true)
	mate.active_weapon_index = -1
	mate._refresh_weapon_visuals()
	bike.set_physics_process(false)
	bike.speed = 12.0
	await Comet._wait(v, 50)
	for view: Array in VIEWS:
		if wanted.call(view[0]):
			# The controller turns its player every frame, so aim through it.
			controller.yaw = bike.heading - deg_to_rad(view[3])
			controller.pitch = deg_to_rad(view[4])
			player.rotation.y = controller.yaw
			await Comet._wait(v, 40)
			await Comet._from(v, cam, bike, view, dir.path_join(str(view[0]) + ".png"))
	hud.visible = true
	controller.set_physics_process(true)
	controller.camera.make_current()
	for shot: Array in [["gunner_first", PlayerController.ViewMode.FIRST, 0.0, -0.05], ["gunner_right", PlayerController.ViewMode.FIRST, 70.0, -0.05],
			["gunner_third", PlayerController.ViewMode.THIRD, 20.0, -0.05], ["driver_first", PlayerController.ViewMode.FIRST, 0.0, -0.2],
			["driver_third", PlayerController.ViewMode.THIRD, 0.0, -0.05]]:
		if not wanted.call(shot[0]):
			continue
		if str(shot[0]).begins_with("driver") and bike.rider != player:
			bike.dismount_all()
			bike.mount(player)
			bike.mount(mate, true)
		controller.ride_view = shot[1]
		controller.yaw = bike.heading - deg_to_rad(shot[2])
		controller.pitch = shot[3]
		player.rotation.y = controller.yaw
		await Comet._wait(v, 50)
		await v._shot(dir.path_join(str(shot[0]) + ".png"))
	raid.queue_free()
