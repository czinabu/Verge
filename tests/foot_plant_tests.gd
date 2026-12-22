extends RefCounted
## A foot on the ground stays where it came down (`Locomotion._plant_feet`):
## setting off, pulling up, strafing and turning back, the feet step rather
## than slide over the floor with the body, and a steady run, whose clip
## already keeps its feet, is left as it is. `tests/anim_bench.gd` prints the
## same numbers for every move and weapon. `-- --groups foot_plant` runs these.

## [what, weapon held ("" none), run-in, move, frames, the most the feet may
## slide (m)]. Before the feet held the ground these slid 1.8, 2.4, 1.4, 0.7,
## 2.4, 3.8, 2.7, 3.5 and 0.1 m.
const MOVES := [
	["setting off", "", Vector2.ZERO, Vector2(0, 1), 50, 0.4],
	["setting off with a rifle", "rifle_carbine", Vector2.ZERO, Vector2(0, 1), 50, 0.7],
	["setting off with a blade", "blade_scrap", Vector2.ZERO, Vector2(0, 1), 50, 0.5],
	["pulling up", "", Vector2(0, 1), Vector2.ZERO, 50, 0.4],
	["strafing with a rifle", "rifle_carbine", Vector2(1, 0), Vector2(1, 0), 50, 0.4],
	["strafing with a blade", "blade_scrap", Vector2(1, 0), Vector2(1, 0), 50, 0.8],
	["a run into a strafe with a blade", "blade_scrap", Vector2(0, 1), Vector2(1, 0), 50, 0.8],
	["one strafe into the other with a blade", "blade_scrap", Vector2(-1, 0), Vector2(1, 0), 50, 0.8],
	["a steady run", "", Vector2(0, 1), Vector2(0, 1), 50, 0.2],
]


## Adds up how far each ankle goes over the ground while it is down.
class Watch extends RefCounted:
	var actor: Actor
	var sk: Skeleton3D
	var bones: Array[int] = []
	var stand := [INF, INF]
	var last: Array[Vector3] = []
	var slid := 0.0
	var on := false

	func _init(a: Actor) -> void:
		actor = a
		sk = a.get_node("Skin")._skeleton
		bones = [sk.find_bone("Foot.L"), sk.find_bone("Foot.R")]
		sk.skeleton_updated.connect(note)

	func note() -> void:
		var now: Array[Vector3] = []
		for i in 2:
			var at := sk.global_transform * sk.get_bone_global_pose(bones[i]).origin
			now.append(at)
			var up := at.y - actor.global_position.y
			if not on:
				stand[i] = minf(stand[i], up)
			elif last.size() == 2 and up < float(stand[i]) + 0.03 and absf(at.y - last[i].y) < 0.012:
				slid += Vector2(at.x - last[i].x, at.z - last[i].z).length()
		last = now


static func run(t: Node) -> void:
	print("Foot plant: feet hold the ground")
	var was := Look.enabled
	Look.enabled = true
	for held: String in ["", "rifle_carbine", "blade_scrap"]:
		var raid := Raid.new()
		t.add_child(raid)
		raid.start(Worlds.get_world("range"), 42, [] if held == "" else [held])
		await t.frames(3)
		for bot: Variant in raid.bots:
			(bot as Actor).get_node("Brain").set_physics_process(false)
			(bot as Actor).global_position += Vector3(0, -500, 0)
		var p := raid.player
		p.weapons_locked = false
		p._draw_weapon(-1 if held == "" else 0)
		p.cmd.yaw = 0.0
		var home := _floor(raid, p.global_position + Vector3(0, 300, 0))
		p.global_position = home
		await t.frames(60)
		for row: Array in MOVES:
			if row[1] != held:
				continue
			p.global_position = home
			p.velocity = Vector3.ZERO
			p.cmd.move = Vector2.ZERO
			var watch := Watch.new(p)
			await t.frames(60)
			p.cmd.move = row[2]
			await t.frames(75 if row[2] != Vector2.ZERO else 1)
			watch.on = true
			p.cmd.move = row[3]
			await t.frames(row[4])
			p.cmd.move = Vector2.ZERO
			watch.sk.skeleton_updated.disconnect(watch.note)
			t.check(watch.slid < float(row[5]), "%s: the feet slide %.0f cm (under %.0f)" % [row[0], watch.slid * 100.0, float(row[5]) * 100.0])
		raid.queue_free()
		await t.frames(2)
	Look.enabled = was


static func _floor(raid: Raid, at: Vector3) -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(600, 1, 600)
	body.add_child(shape)
	raid.add_child(body)
	body.global_position = at
	return at + Vector3(0, 0.52, 0)
