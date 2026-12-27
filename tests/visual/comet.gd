extends RefCounted
## `--comet-only`, a mode `visual_check.gd` finds by itself: the Comet
## (`bike_comet`) on the Test Range, for its look against its concept.
## `-- <output_dir> --comet-only` saves, to `<output_dir>/comet/`: "side" and
## "front" (the concept's two views, with a rider), "back", "parked" (nobody
## on it), "beside" (next to the Scrapper), "stopped" (a foot down), "turn" (leaning into a bend),
## and the rider's own "first" and "third" person views,
## and "first_down" (a glance at the controls).
## Run it with `--fixed-fps 60`. `--ride <item id>` seats them on another vehicle,
## `--views a,b` takes only those.

const RangeShots := preload("res://tests/visual/range.gd")

## Where the camera stands from the bike, in its own frame, and what it
## looks at: [name, offset, look].
const VIEWS := [
	["side", Vector3(5.6, 0.95, 0.0), Vector3(0, 0.72, 0)],
	["front", Vector3(-3.4, 1.15, -4.4), Vector3(0, 0.7, 0)],
	["back", Vector3(-3.0, 1.7, 4.2), Vector3(0, 0.7, 0)],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join(RangeShots._arg(args, "--dir", "comet"))
	DirAccess.make_dir_recursive_absolute(dir)
	var only: PackedStringArray = RangeShots._arg(args, "--views", "").split(",", false)
	var wanted := func(shot: String) -> bool: return only.is_empty() or shot in only
	var ride_id: String = RangeShots._arg(args, "--ride", "bike_comet")
	var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine", "pistol_service", "plate_light"])
	var raid: Raid = staged.raid
	var player: Actor = staged.player
	var controller: PlayerController = staged.controller
	(staged.hud as CanvasLayer).visible = false
	var at := player.global_position + Vector3(0, 0.2, -4.0)
	var bike: Node3D = raid.spawn_vehicle(ride_id, at, 0.0)
	await _wait(v, 20)
	var cam := Camera3D.new()
	cam.fov = 30.0
	raid.add_child(cam)
	cam.make_current()
	player.visible = false
	if wanted.call("parked"):
		await _from(v, cam, bike, VIEWS[1], dir.path_join("parked.png"))
	if wanted.call("beside"):
		await _beside(v, raid, cam, bike, at, dir)
	player.visible = true
	bike.crash_from = INF  # The shots set its speed at once: no crash.
	bike.mount(player)
	player.active_weapon_index = -1
	player._refresh_weapon_visuals()
	bike.set_physics_process(false)
	if wanted.call("stopped"):
		await _wait(v, 50)
		await _from(v, cam, bike, ["stopped", Vector3(-4.0, 1.2, -2.6), Vector3(0, 0.7, 0)], dir.path_join("stopped.png"))
	# Rolling a little, so both feet are up on the pegs.
	bike.speed = 12.0
	await _wait(v, 50)
	for view: Array in VIEWS:
		if not wanted.call(view[0]):
			continue
		await _from(v, cam, bike, view, dir.path_join(str(view[0]) + ".png"))
	if wanted.call("turn"):
		# Into a right-hand bend, turning on the spot so the camera can follow.
		bike.speed = bike.max_speed
		for i in 40:
			bike.heading -= bike.turn_rate / 60.0
			bike.rotation.y = bike.heading
			await _wait(v, 1)
		await _from(v, cam, bike, ["turn", Vector3(0.6, 1.0, -6.0), Vector3(0, 0.7, 0)], dir.path_join("turn.png"), false)
		bike.heading = 0.0
		bike.rotation.y = 0.0
		bike.speed = 12.0
		await _wait(v, 50)
	(staged.hud as CanvasLayer).visible = true
	controller.set_physics_process(true)
	controller.camera.make_current()
	controller.yaw = bike.heading
	for shot: Array in [["third", PlayerController.ViewMode.THIRD, -0.05], ["first", PlayerController.ViewMode.FIRST, -0.05],
			["first_down", PlayerController.ViewMode.FIRST, -0.6]]:
		if not wanted.call(shot[0]):
			continue
		controller.ride_view = shot[1]
		controller.pitch = shot[2]
		await _wait(v, 40)
		await v._shot(dir.path_join(str(shot[0]) + ".png"))
	raid.queue_free()


## The bike next to the Scrapper.
static func _beside(v: Node, raid: Raid, cam: Camera3D, bike: Node3D, at: Vector3, dir: String) -> void:
	var other: Node3D = raid.spawn_vehicle("bike_scrapper", at + Vector3(1.6, 0, 0), 0.0)
	await _wait(v, 20)
	await _from(v, cam, bike, ["beside", Vector3(-3.2, 1.5, 5.4), Vector3(0.7, 0.55, 0)], dir.path_join("beside.png"))
	other.global_position += Vector3(40, 0, 0)


## Waits `frames`, drawing only the last few: undrawn ones cost next to
## nothing without a graphics card. Run with `--fixed-fps 60`, so each is a
## sixtieth of a second of game time however fast it goes by. Remove the
## switch if the shots ever need GPU particles, which only move when drawn.
static func _wait(v: Node, frames: int) -> void:
	if frames > 5:
		RenderingServer.render_loop_enabled = false
		await v._settle(frames - 5)
		RenderingServer.render_loop_enabled = true
	await v._settle(mini(frames, 5))


static func _from(v: Node, cam: Camera3D, bike: Node3D, view: Array, path: String, settle := true) -> void:
	cam.global_position = bike.global_position + bike.global_basis * (view[1] as Vector3)
	cam.look_at(bike.global_position + bike.global_basis * (view[2] as Vector3))
	await _wait(v, 4 if settle else 1)
	await v._shot(path)
