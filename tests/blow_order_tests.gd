extends RefCounted
## A blow goes from the ground up (melee.md "Hips, chest, hand"): in every
## turning punch and katana cut the hips are half way round before the chest
## is, and the chest before the hand is half way through its strike. Read off
## the clips themselves, for a man's body and a woman's.

const Human := preload("res://core/visual/human.gd")

## Each blow and the hand that throws it.
const BLOWS := {
	"Verge_Fists_Cross": "R", "Verge_Fists_Hook": "L", "Verge_Fists_Haymaker": "R", "Verge_Fists_Opener": "R", "Verge_Fists_Body": "L",
	"Verge_Katana_Light_R": "R", "Verge_Katana_Light_L": "R", "Verge_Katana_Heavy": "R", "Verge_Katana_Opener": "R", "Verge_Katana_Finish": "R",
}
## The least each goes before the next, in clip frames (30 a second).
const APART := 0.4
const STEP := 0.1


static func run(t: Node) -> void:
	print("Punches and katana cuts go hips, chest, hand")
	Look.enabled = true
	for build: String in ["m", "f"]:
		_blows(t, build)
	Look.enabled = false


static func _blows(t: Node, build: String) -> void:
	var appearance: Dictionary = Human.for_name("Runner")
	appearance["build"] = build
	var rig: Node3D = Human.build(Look, appearance)
	# In the tree, or the skeleton never works its bones out.
	t.add_child(rig)
	var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	for blow: String in BLOWS:
		var set_name := blow.get_slice("_", 1).to_lower()
		var path := "res://assets/characters/humans/clips/verge_%s_%s.glb" % [set_name, build]
		var marks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".marks.json"))["clips"][blow]
		var from := (load(path) as PackedScene).instantiate()
		var clip := (from.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation(blow)
		var hips: Array[float] = []
		var chest: Array[float] = []
		var gone: Array[float] = [0.0]
		var last := Vector3.INF
		var frames: Array[float] = []
		for i in int(float(marks["follow_end"]) / STEP) + 1:
			_pose(skeleton, clip, i * STEP / 30.0)
			hips.append(_yaw(skeleton, "Hips"))
			chest.append(_yaw(skeleton, "Chest"))
			# How far the hand has come since the strike began.
			var hand := skeleton.get_bone_global_pose(skeleton.find_bone("Wrist." + BLOWS[blow])).origin
			if last != Vector3.INF:
				gone.append(gone[-1] + (hand.distance_to(last) if i * STEP > float(marks["lead"]) else 0.0))
			last = hand
			frames.append(i * STEP)
		from.free()
		var at := [_half(hips, frames), _half(chest, frames), _half(gone, frames)]
		t.check(at[1] - at[0] >= APART and at[2] - at[1] >= APART,
				"%s (%s): hips, chest, hand each after the last (half way at frames %.1f, %.1f, %.1f)" % [blow, build, at[0], at[1], at[2]])
	rig.free()


static func _pose(skeleton: Skeleton3D, clip: Animation, at: float) -> void:
	for track in clip.get_track_count():
		var bone := skeleton.find_bone(String(clip.track_get_path(track)).get_slice(":", 1))
		if bone < 0:
			continue
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			skeleton.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, at))
		elif clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
			skeleton.set_bone_pose_position(bone, clip.position_track_interpolate(track, at))


## Which way a bone has turned from its rest, seen from above (radians).
static func _yaw(skeleton: Skeleton3D, bone: String) -> float:
	var i := skeleton.find_bone(bone)
	var turned := skeleton.get_bone_global_pose(i).basis.orthonormalized() * skeleton.get_bone_global_rest(i).basis.orthonormalized().inverse()
	return atan2(turned.z.x, turned.z.z)


## The frame a part is half way through its longest turn one way.
static func _half(way: Array[float], frames: Array[float]) -> float:
	var best := [0, 0]
	for sign: float in [1.0, -1.0]:
		var low := 0
		for i in way.size():
			if way[i] * sign < way[low] * sign:
				low = i
			if absf(way[i] - way[low]) > absf(way[best[1]] - way[best[0]]):
				best = [low, i]
	var middle := (way[best[0]] + way[best[1]]) * 0.5
	for i in range(best[0], best[1]):
		if (way[i] - middle) * (way[i + 1] - middle) <= 0.0:
			return frames[i]
	return frames[best[1]]
