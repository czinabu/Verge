extends RefCounted
## `--ground-fit-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --ground-fit-only [tag=before] [held=rifle_carbine,]
## [only=slope_up,stairs_up] [film]` shows how the feet meet the ground: a
## body standing on the flat, on a slope and on stairs, and running over
## them, from a camera beside it. One picture a spot
## (`<tag>_<held>_<spot>.png`), or with `film` every frame of the runs
## (`<tag>_<held>_<spot>/NNN.jpg`). `tests/ground_fit_tests.gd` puts numbers
## on the same ground (`Ground`).

## [name, where it stands on the ground built (m), yaw, move command, frames run]
const SPOTS := [
	["flat", Vector3(0, 0, 8), 0.0, Vector2.ZERO, 0],
	["slope_up", Vector3(0, 0, -5), 0.0, Vector2.ZERO, 0],
	["slope_down", Vector3(0, 0, -5), PI, Vector2.ZERO, 0],
	["slope_across", Vector3(0, 0, -5), PI * 0.5, Vector2.ZERO, 0],
	["stair_up", Vector3(20, 0, -1.55), 0.0, Vector2.ZERO, 0],
	["stair_down", Vector3(20, 0, -1.55), PI, Vector2.ZERO, 0],
	["curb", Vector3(10, 0, -0.12), PI * 0.5, Vector2.ZERO, 0],
	["run_up", Vector3(0, 0, 0.5), 0.0, Vector2(0, 1), 70],
	["run_down", Vector3(0, 0, -9), PI, Vector2(0, 1), 70],
	["stairs_up", Vector3(20, 0, 2), 0.0, Vector2(0, 1), 80],
	["stairs_down", Vector3(20, 0, -5.5), PI, Vector2(0, 1), 80],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var names: PackedStringArray = []
	var tag := "now"
	var kits: PackedStringArray = ["", "rifle_carbine"]
	for arg in args:
		if arg.begins_with("only="):
			names = arg.substr(5).split(",")
		elif arg.begins_with("tag="):
			tag = arg.substr(4)
		elif arg.begins_with("held="):
			kits = arg.substr(5).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	for held in kits:
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(Worlds.get_world("range"), 42, [] if held == "" else [held])
		var p := raid.player
		p.protected_left = 0.0
		p.weapons_locked = false
		p._draw_weapon(-1 if held == "" else 0)
		var ground := Ground.new()
		raid.add_child(ground)
		ground.global_position = p.global_position + Vector3(0, 60, 0)
		var cam := Camera3D.new()
		raid.add_child(cam)
		cam.fov = 40.0
		for spot: Array in SPOTS:
			if names.is_empty() or String(spot[0]) in names:
				await _spot(v, p, cam, ground, spot, out_dir, "%s_%s_%s" % [tag, "bare" if held == "" else held, spot[0]], args.has("film"))
		raid.queue_free()
		await v.get_tree().process_frame


static func _spot(v: Node, p: Actor, cam: Camera3D, ground: Ground, spot: Array, dir: String, label: String, film: bool) -> void:
	RenderingServer.render_loop_enabled = false
	ground.stand(p, spot[1], spot[2])
	cam.current = true
	# In frame from the start: a body out of it is posed less often.
	cam.look_at_from_position(p.global_position + Vector3(4.2, 1.1, 0.6), p.global_position + Vector3(0, 0.75, 0))
	await v._settle(90)
	var frames: int = spot[4]
	p.cmd.move = spot[3]
	if film and frames > 0:
		DirAccess.make_dir_recursive_absolute(dir.path_join(label))
	elif frames > 0:
		await v._settle(frames)
	else:
		frames = 1
	for i in frames if film or spot[4] == 0 else 1:
		RenderingServer.render_loop_enabled = true
		await v.get_tree().process_frame
		# Always from the side of the slope or the stairs.
		var to := p.global_position + Vector3(0, 0.75 if spot[4] > 0 else 0.45, 0)
		cam.look_at_from_position(to + (Vector3(4.2, 0.35, 0.6) if spot[4] > 0 else Vector3(2.0, 0.3, 0.7)), to)
		await RenderingServer.frame_post_draw
		var shot := v.get_viewport().get_texture().get_image()
		if film and spot[4] > 0:
			shot.resize(960, 540)
			shot.save_jpg(dir.path_join(label).path_join("%03d.jpg" % i), 0.9)
		else:
			shot.save_png(dir.path_join(label + ".png"))
	p.cmd.move = Vector2.ZERO
	print("shot %s" % label)


## A flat floor with a 25 degree slope (x -4 to 4, from z 0 toward -z), a
## 25 cm curb (x 8 to 12) and a flight of stairs (x 16 to 24), ruled every
## half metre.
class Ground extends Node3D:
	const SLOPE := 25.0
	const RISE := 0.17
	const TREAD := 0.32
	const STEPS := 18
	const CURB := 0.25

	func _ready() -> void:
		_box(Vector3(80, 1, 80), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)))
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(SLOPE))
		_box(Vector3(8, 1, 30), Transform3D(tilt, tilt * Vector3(0, -0.5, -15)))
		_box(Vector3(4, 1, 20), Transform3D(Basis.IDENTITY, Vector3(10, CURB - 0.5, -10)))
		for i in STEPS:
			_box(Vector3(8, RISE * (i + 1), 20), Transform3D(Basis.IDENTITY, Vector3(20, RISE * (i + 1) * 0.5, -10.0 - TREAD * i)))

	## Puts a body on it at `at` (x and z; it is set down on what is there).
	func stand(p: Actor, at: Vector3, yaw: float) -> void:
		p.cmd.move = Vector2.ZERO
		p.cmd.yaw = yaw
		p.velocity = Vector3.ZERO
		var up := 0.0
		if absf(at.x) < 4.0:
			up = maxf(0.0, -at.z * tan(deg_to_rad(SLOPE)))
		elif at.x > 16.0:
			up = RISE * clampi(ceili(-at.z / TREAD), 0, STEPS)
		elif at.x > 8.0:
			up = CURB
		p.global_position = global_position + Vector3(at.x, up + 0.06, at.z)

	func _box(size: Vector3, at: Transform3D) -> void:
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = size
		body.add_child(shape)
		var slab := MeshInstance3D.new()
		slab.mesh = BoxMesh.new()
		(slab.mesh as BoxMesh).size = size
		slab.set_meta("look", "")
		var ruled := ShaderMaterial.new()
		ruled.shader = Shader.new()
		ruled.shader.code = """shader_type spatial;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 line = abs(fract(at.xz * 2.0) - 0.5);
	ALBEDO = mix(vec3(0.32), vec3(0.8, 0.45, 0.1), step(0.48, max(line.x, line.y)));
	ROUGHNESS = 0.9;
}"""
		slab.material_override = ruled
		body.add_child(slab)
		body.transform = at
		add_child(body)
