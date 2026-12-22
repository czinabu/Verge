extends RefCounted
## `--foot-plant-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --foot-plant-only [only=start,strafe] [tag=before]
## [held=rifle_carbine] [follow] [aim]` films the feet as a body sets off, pulls up, strafes
## and turns back on the Test Range, from real commands, by a camera that
## stands still beside a floor ruled in half metre squares: a foot that
## slides shows against the lines. With `follow` it travels close by instead,
## for the shape of the body (the strafes, `tools/blender/clips/gait.py`), and
## with `aim` the weapon is up. Each frame of the game is saved as
## `<tag>/<row>/NNN.jpg` (`tests/anim_bench.gd` puts numbers on the same moves).

## [row, move run in with, sprint, frames of it filmed, move after, frames, where the camera stands]
const ROWS := [
	["start", Vector2.ZERO, false, 10, Vector2(0, 1), 40, Vector3(5.5, 0.9, -1.8)],
	["stop", Vector2(0, 1), false, 14, Vector2.ZERO, 50, Vector3(4.6, 0.9, -1.0)],
	["stop_sprint", Vector2(0, 1), true, 14, Vector2.ZERO, 50, Vector3(5.5, 0.9, -1.8)],
	["strafe", Vector2(1, 0), false, 0, Vector2(1, 0), 50, Vector3(2.5, 0.9, -6.5)],
	["strafe_turn", Vector2(-1, 0), false, 12, Vector2(1, 0), 45, Vector3(0.0, 0.9, -6.5)],
	["strafe_left", Vector2(-1, 0), false, 0, Vector2(-1, 0), 50, Vector3(-2.5, 0.9, -6.5)],
	["back_diagonal", Vector2(1, 0), false, 10, Vector2(1, -1), 45, Vector3(0.0, 0.9, -6.5)],
	["turn_back", Vector2(0, 1), false, 12, Vector2(0, -1), 45, Vector3(5.5, 0.9, 0.0)],
]


static var _follow := false
static var _aim := false


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var names: PackedStringArray = []
	var tag := "now"
	var held := "rifle_carbine"
	for arg in args:
		if arg.begins_with("only="):
			names = arg.substr(5).split(",")
		elif arg.begins_with("tag="):
			tag = arg.substr(4)
		elif arg.begins_with("held="):
			held = arg.substr(5)
	_follow = args.has("follow")
	_aim = args.has("aim")
	for row: Array in ROWS:
		if names.is_empty() or String(row[0]) in names:
			await _film(v, row, held, out_dir.path_join(tag).path_join(row[0]))


static func _film(v: Node, row: Array, held: String, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if held == "" else [held])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1 if held == "" else 0)
	p.global_position = _floor(raid, p.global_position + Vector3(0, 60, 0))
	p.cmd.yaw = 0.0
	RenderingServer.render_loop_enabled = false
	await v._settle(60)
	p.cmd.move = row[1]
	p.cmd.sprint = row[2]
	p.cmd.secondary = _aim
	await v._settle(60)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 40.0
	var at := p.global_position
	cam.look_at_from_position(at + (row[6] as Vector3), at + Vector3((row[6] as Vector3).x * float(row[6].z < -6.0), 0.75, (row[6] as Vector3).z * float(row[6].z > -6.0)))
	RenderingServer.render_loop_enabled = true
	for i in int(row[3]) + int(row[5]):
		if i == int(row[3]):
			p.cmd.move = row[4]
			p.cmd.sprint = false
		await v.get_tree().process_frame
		if _follow:
			var body := p.global_position + Vector3(0, 0.95, 0)
			cam.look_at_from_position(body + (Vector3(row[6].x, 0.0, row[6].z) * Vector3(0.3, 0.0, 1.0)).normalized() * 3.6, body)
		await RenderingServer.frame_post_draw
		var shot := v.get_viewport().get_texture().get_image()
		shot.resize(960, 540)
		shot.save_jpg(dir.path_join("%03d.jpg" % i), 0.9)
	raid.queue_free()
	await v.get_tree().process_frame
	print("filmed %s" % row[0])


## A floor of its own, up over the range, ruled in half metre squares.
## Returns where to stand on it.
static func _floor(raid: Raid, at: Vector3) -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(120, 1, 120)
	body.add_child(shape)
	var slab := MeshInstance3D.new()
	slab.mesh = PlaneMesh.new()
	(slab.mesh as PlaneMesh).size = Vector2(120, 120)
	slab.position.y = 0.5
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
	slab.set_meta("look", "")
	body.add_child(slab)
	raid.add_child(body)
	body.global_position = at
	return at + Vector3(0, 0.52, 0)
