extends RefCounted
## `--camera-walls-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --camera-walls-only [--move <name>]` (run with
## `--fixed-fps 60`) films the real third-person camera (the controller's
## own, not a chase camera) as the body walks, strafes, backs and flies
## along and into a wall, and through a gate whose lintel sits just over the
## head. Saves every other tick's frame to `camera_walls/<move>/NNN.png`
## and prints, for each move, how many frames had the camera inside a solid
## or behind it, and how many came out black: both must be 0.

## Each move: how many ticks it runs, whether it starts from a jetpack.
const MOVES := {
	"walk_along": {"ticks": 300},
	"strafe_into": {"ticks": 300},
	"back_into": {"ticks": 240},
	"gate": {"ticks": 300},
	"fly_along": {"ticks": 420, "rig": "jetpack_mk1"},
}
## Where the yard stands, high over the map so nothing else is near it.
const YARD := Vector3(0, 220, 0)
## A frame whose mean brightness is under this is counted black.
const BLACK := 0.03


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var only := ""
	var at := args.find("--move")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	var total := 0
	for move: String in MOVES:
		if only == "" or only == move:
			total += await _film(v, out_dir, move)
	print("camera walls: %d bad frames in all" % total)


static func _film(v: Node, out_dir: String, move: String) -> int:
	var spec: Dictionary = MOVES[move]
	var raid := Raid.new()
	v.add_child(raid)
	var kit := ["rifle_carbine", "frame_trooper"]
	if spec.has("rig"):
		kit.append(spec["rig"])
	raid.start(Worlds.get_world("ashfront"), 42, kit)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	var p := raid.player
	p.protected_left = 0.0
	var yard := _build_yard(raid)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await v._settle(10)
	# The test drives it, not the keyboard.
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.THIRD
	p._draw_weapon(p.weapon_for_key(1))
	var start := YARD + Vector3(0, 0.05, 0)
	if move == "gate":
		start = YARD + Vector3(0, 0.05, 4.0)
	p.global_position = start
	p.velocity = Vector3.ZERO
	var dir := out_dir.path_join("camera_walls").path_join(move)
	DirAccess.make_dir_recursive_absolute(dir)
	var space := p.get_world_3d().direct_space_state
	var inside := 0
	var black := 0
	for tick in int(spec["ticks"]):
		_controls(p.cmd, controller, move, tick)
		await v.get_tree().physics_frame
		await v.get_tree().process_frame
		if _wrong(space, p, controller.camera.global_position):
			inside += 1
		if tick % 2 != 0:
			continue
		await RenderingServer.frame_post_draw
		var img := v.get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		if _mean(img) < BLACK:
			black += 1
		img.save_png(dir.path_join("%03d.png" % (tick / 2)))
	print("camera walls %s: %d frames inside or behind a wall, %d black" % [move, inside, black])
	yard.queue_free()
	raid.queue_free()
	await v._settle(2)
	return inside + black


## The yard: a floor, a long wall on the right, a gate ahead with its lintel
## a hand over the head, and a tall block to fly along.
static func _build_yard(raid: Node) -> Node3D:
	var yard := Node3D.new()
	raid.add_child(yard)
	_box(yard, YARD + Vector3(0, -0.25, 0), Vector3(40, 0.5, 40), Color(0.45, 0.42, 0.38))
	_box(yard, YARD + Vector3(1.6, 2.0, -2.0), Vector3(0.5, 4.0, 16.0), Color(0.55, 0.5, 0.45))
	_box(yard, YARD + Vector3(-1.3, 1.25, -1.0), Vector3(0.6, 2.5, 0.6), Color(0.5, 0.48, 0.5))
	_box(yard, YARD + Vector3(0.75, 1.25, -1.0), Vector3(0.6, 2.5, 0.6), Color(0.5, 0.48, 0.5))
	_box(yard, YARD + Vector3(-0.3, 2.1, -1.0), Vector3(2.8, 0.5, 1.2), Color(0.5, 0.48, 0.5))
	_box(yard, YARD + Vector3(1.6, 7.0, -2.0), Vector3(0.5, 6.0, 16.0), Color(0.4, 0.45, 0.5))
	return yard


static func _box(parent: Node3D, at: Vector3, size: Vector3, colour: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	box.material = mat
	mesh.mesh = box
	body.add_child(mesh)
	parent.add_child(body)
	body.global_position = at


## The controls held at `tick` for `move` (60 a second); the view is turned
## through the controller, as the mouse would.
static func _controls(cmd: ActorCommand, controller: PlayerController, move: String, tick: int) -> void:
	cmd.move = Vector2.ZERO
	cmd.jump = false
	cmd.jump_pressed = false
	cmd.secondary = false
	var t := float(tick) / 60.0
	var yaw := 0.0
	var pitch := -0.1
	match move:
		"walk_along":
			# Up the wall on the right, rubbing it, the view swung into it
			# and away.
			cmd.move = Vector2(0.35, 1.0)
			yaw = 1.2 * sin(t * 1.4)
		"strafe_into":
			# Side to side, into the wall and out, looking along it.
			cmd.move = Vector2(1.0 if fmod(t, 2.0) < 1.0 else -0.6, 0.0)
			yaw = 0.3 * sin(t * 2.0)
			pitch = -0.1 + 0.3 * sin(t * 1.3)
		"back_into":
			# Facing away from the wall, backing into it, the view swinging.
			yaw = PI * 0.5 + 0.8 * sin(t * 1.5)
			cmd.move = Vector2(0.0, -1.0)
		"gate":
			# Through the gate and back, the view turning about under the lintel.
			cmd.move = Vector2(0.0, 1.0 if t < 2.5 else -1.0)
			yaw = 0.6 * sin(t * 1.7)
			pitch = 0.3 * sin(t * 1.1)
		"fly_along":
			# Up on the jetpack, a hover drifting into the wall and along it.
			cmd.jump_pressed = tick == 10
			cmd.jump = tick >= 10 and tick < 70
			cmd.secondary = tick >= 70
			cmd.move = Vector2(0.8, 0.6 * sin(t * 1.2)) if tick >= 90 else Vector2.ZERO
			yaw = 0.9 * sin(t * 1.1)
			pitch = -0.2 + 0.4 * sin(t * 0.9)
	controller.yaw = yaw
	controller.pitch = pitch
	cmd.yaw = yaw
	cmd.pitch = pitch
	cmd.aim_dir = Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD


## True when the camera at `at` is inside something solid or has no clear
## line back to the eyes.
static func _wrong(space: PhysicsDirectSpaceState3D, p: Actor, at: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.08
	query.shape = ball
	query.collision_mask = Actor.LAYER_WORLD
	query.transform = Transform3D(Basis.IDENTITY, at)
	if not space.intersect_shape(query, 1).is_empty():
		return true
	var ray := PhysicsRayQueryParameters3D.create(p.get_eye_position(), at, Actor.LAYER_WORLD)
	ray.hit_from_inside = true
	return not space.intersect_ray(ray).is_empty()


static func _mean(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(32, 18)
	var sum := 0.0
	for y in small.get_height():
		for x in small.get_width():
			sum += small.get_pixel(x, y).get_luminance()
	return sum / float(small.get_width() * small.get_height())
