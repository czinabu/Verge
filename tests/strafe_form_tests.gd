extends RefCounted
## The strafes are runs sideways, keyed at the speed the game plays them
## (`tools/blender/clips/gait.py`, `_sideways`): the hips and knees turn into
## the travel and the legs run under the body, while the chest stays on the
## aim. The library's strafe was a slow side shuffle with the hips turned
## away from the travel: sped up 2.3 times, the legs trailed the body by
## 30 to 40 cm and it toppled. `-- --groups strafe_form` runs these.

const Locomotion := preload("res://core/visual/locomotion.gd")

## Weapon held ("" none).
const HELD := ["", "rifle_carbine", "blade_scrap"]
## The hips turn at least this far into the travel, the chest at most this
## far off the aim (degrees, on average: a gun's hold blades it).
const HIPS_TURN := 30.0
const CHEST_TURN := 35.0
## How far the feet may trail or lead the hips on average (m).
const TRAIL := 0.16


## Adds up how the body holds itself over the frames watched.
class Watch extends RefCounted:
	var actor: Actor
	var sk: Skeleton3D
	var way := 1.0
	var frames := 0
	var trail := 0.0
	var hips := 0.0
	var chest := 0.0
	var knee_least := INF
	var apart_least := INF

	func _init(a: Actor, to_right: float) -> void:
		actor = a
		way = to_right
		sk = a.get_node("Skin")._skeleton
		sk.skeleton_updated.connect(note)

	func at(bone: String) -> Vector3:
		return actor.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin)

	## How far a bone is turned from its rest, about up (radians, left positive).
	func turned(bone: String) -> float:
		var id := sk.find_bone(bone)
		var to := (actor.global_basis.orthonormalized().inverse() * sk.global_basis.orthonormalized())
		var by := to * sk.get_bone_global_pose(id).basis.orthonormalized() * sk.get_bone_global_rest(id).basis.orthonormalized().inverse() * to.inverse()
		return Locomotion.heading(by * Vector3.FORWARD)

	func note() -> void:
		frames += 1
		var left := at("Foot.L")
		var right := at("Foot.R")
		trail += (at("Hips").x - (left.x + right.x) * 0.5) * way
		hips += -turned("Hips") * way
		chest += turned("Chest")
		for side: String in ["L", "R"]:
			var hip := at("UpperLeg." + side)
			var foot := at("Foot." + side)
			var knee := at("LowerLeg." + side)
			var line := (foot - hip).normalized()
			var bow := knee - hip - line * line.dot(knee - hip)
			knee_least = minf(knee_least, bow.x * way)
		# Facing right the left foot runs on the far side, ahead of the body.
		apart_least = minf(apart_least, (right.z - left.z) * way)


static func run(t: Node) -> void:
	print("Strafes: the legs run sideways under the body")
	var was := Look.enabled
	Look.enabled = true
	for held: String in HELD:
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
		var name := "bare hands" if held == "" else held
		if held == "":
			_check_clips(t, p)
		for way: float in [1.0, -1.0]:
			p.global_position = home
			p.cmd.move = Vector2(way, 0)
			await t.frames(60)
			var watch := Watch.new(p, way)
			await t.frames(64)
			watch.sk.skeleton_updated.disconnect(watch.note)
			p.cmd.move = Vector2.ZERO
			await t.frames(30)
			var n := maxi(watch.frames, 1)
			var side := "%s, strafing %s" % [name, "right" if way > 0.0 else "left"]
			t.check(absf(watch.trail / n) < TRAIL, "%s: the feet stay under the body (%.0f cm behind the hips on average, under %.0f)" % [side,
					watch.trail / n * 100.0, TRAIL * 100.0])
			t.check(rad_to_deg(watch.hips / n) > HIPS_TURN, "%s: the hips turn into the travel (%.0f degrees)" % [side, rad_to_deg(watch.hips / n)])
			t.check(absf(rad_to_deg(watch.chest / n)) < CHEST_TURN, "%s: the chest stays on the aim (%.0f degrees off)" % [side, rad_to_deg(watch.chest / n)])
			t.check(watch.knee_least > -0.03, "%s: the knees bend the way it goes (%.0f cm at the least)" % [side, watch.knee_least * 100.0])
			t.check(watch.apart_least > 0.05, "%s: the legs pass each other clear (%.0f cm at the least)" % [side, watch.apart_least * 100.0])
		raid.queue_free()
		await t.frames(2)
	Look.enabled = was


## Each strafe is played near the speed it is keyed at, at its own stride,
## and a backward diagonal takes the backpedal (the strafe's hips are turned
## as far as they go already).
static func _check_clips(t: Node, p: Actor) -> void:
	var loco: Locomotion = p.get_node("Skin").locomotion
	for way: float in [1.0, -1.0]:
		var key := "run_right" if way > 0.0 else "run_left"
		var got := loco.choose(Vector3(p.walk_speed * way, 0, 0), false)
		t.check(got.get("key") == key and absf(float(got.get("speed", 0.0)) - 1.0) < 0.1 and absf(float(got.get("stride", 0.0)) - 1.0) < 0.02,
				"%s plays as keyed (%s, %.2f times its speed, stride %.2f)" % [key, got.get("key"), got.get("speed", 0.0), got.get("stride", 0.0)])
		var back := loco.choose(Vector3(way, 0, 1).normalized() * p.walk_speed, false, key, 1.0)
		t.check(back.get("key") == "run_back", "going back and to the side out of %s backpedals (%s)" % [key, back.get("key")])


static func _floor(raid: Raid, at: Vector3) -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(600, 1, 600)
	body.add_child(shape)
	raid.add_child(body)
	body.global_position = at
	return at + Vector3(0, 0.52, 0)
