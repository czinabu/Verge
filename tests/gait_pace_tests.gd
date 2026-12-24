extends RefCounted
## The run (empty-handed and with a gun up) and the sprint are keyed at the speed the game plays them
## (Caleb: the jog and run look completely off). A body's shape changes
## with its speed, not only its tempo: the first mocap cycles were a jogger
## at 3.4 m/s and a runner at 4.2, played 1.6 times faster with the stride
## stretched to cover 6 and 9.5 m/s, which reads as a jogger in a hurry.
## `tools/blender/clips/gait.py` now keys each at its own pace (`pace`), so
## here each is played close to its own speed, at its own stride, and at a
## runner's cadence.

const Locomotion := preload("res://core/visual/locomotion.gd")

## How far from its own speed a clip may be played (1 is as keyed).
const PLAYBACK := [0.9, 1.15]
## Steps a second: a runner at 6 m/s takes a little over three, a sprinter
## a little under five.
const CADENCE := {"run": [2.9, 3.8], "move_gun": [2.9, 3.8], "sprint": [4.0, 5.0]}


static func run(t: Node) -> void:
	print("The run and the sprint play at their own speed")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await t.frames(20)
	var p := raid.player
	var skin = p.get_node_or_null("Skin")
	var loco: Locomotion = skin.locomotion if skin != null else null
	t.check(loco != null and loco.gaits.has("run") and loco.gaits.has("sprint"), "a person has a run and a sprint")
	if loco == null or not loco.gaits.has("run") or not loco.gaits.has("sprint"):
		Look.enabled = false
		raid.queue_free()
		return
	var player := skin.get("_player") as AnimationPlayer
	var anims: Dictionary = skin.get("_anims")
	for key: String in ["run", "move_gun", "sprint"]:
		var speed: float = p.sprint_speed if key == "sprint" else p.walk_speed
		var got: Dictionary = loco.choose(Vector3(0, 0, -speed), key == "move_gun", "", 1.0, key == "sprint")
		var clip: float = loco.gaits[key].length()
		var seconds: float = player.get_animation(anims[key]).length
		var steps: float = 2.0 * absf(float(got.get("speed", 0.0))) / maxf(seconds, 0.001)
		print("  %s at %.1f m/s: clip keyed at %.2f m/s, played at %.2f, stride %.2f, %.1f steps a second" % [key, speed, clip,
				got.get("speed", 0.0), got.get("stride", 0.0), steps])
		t.check(got.get("key") == key, "%s: going %.1f m/s plays the %s (%s)" % [key, speed, key, got.get("key")])
		t.check(float(got.get("speed", 0.0)) >= PLAYBACK[0] and float(got.get("speed", 0.0)) <= PLAYBACK[1],
				"%s: played near its own speed (%.2f, %.2f to %.2f; the clip goes %.2f m/s)" % [key, got.get("speed", 0.0),
				PLAYBACK[0], PLAYBACK[1], clip])
		t.check(absf(float(got.get("stride", 0.0)) - 1.0) < 0.02, "%s: at its own stride, not stretched (%.2f)" % [key,
				got.get("stride", 0.0)])
		var cadence: Array = CADENCE[key]
		t.check(steps >= cadence[0] and steps <= cadence[1], "%s: %.1f steps a second (%.1f to %.1f)" % [key, steps,
				cadence[0], cadence[1]])
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
