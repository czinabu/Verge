extends RefCounted
## The walk, the slow run and the run (each empty-handed and with a gun up) and the sprint are keyed at the speed the game plays them
## (Caleb: the jog and run look completely off). A body's shape changes
## with its speed, not only its tempo: the first mocap cycles were a jogger
## at 3.4 m/s and a runner at 4.2, played 1.6 times faster with the stride
## stretched to cover 6 and 9.5 m/s, which reads as a jogger in a hurry.
## `tools/blender/clips/gait.py` now keys each at its own pace (`pace`), so
## here each is played close to its own speed, at its own stride, and at a
## runner's cadence.

const Locomotion := preload("res://core/visual/locomotion.gd")

## How far from its own speed a clip may be played (1 is as keyed).
## What the walk and the slow run are for: a stroll, and a gun aimed down its
## sights (`Gun.ads_move_mult`).
const PACES := {"walk": 1.5, "walk_gun": 1.5, "jog": 3.3, "jog_gun": 3.3,
	"jog_back": 3.3, "jog_back_gun": 3.3}
## The clips that go backward.
const BACK: Array[String] = ["run_back", "run_back_gun", "jog_back", "jog_back_gun"]
const PLAYBACK := [0.9, 1.15]
## Steps a second: a runner at 6 m/s takes a little over three, a sprinter
## a little under five.
const CADENCE := {"walk": [1.7, 2.2], "walk_gun": [1.7, 2.2], "jog": [2.5, 3.0], "jog_gun": [2.5, 3.0],
	"run": [2.9, 3.8], "move_gun": [2.9, 3.8], "sprint": [4.0, 5.0],
	"run_back": [3.4, 4.2], "run_back_gun": [3.4, 4.2], "jog_back": [2.7, 3.3], "jog_back_gun": [2.7, 3.3]}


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
	for key: String in ["walk", "walk_gun", "jog", "jog_gun", "run", "move_gun", "sprint"] + BACK:
		var speed: float = PACES.get(key, p.sprint_speed if key == "sprint" else p.walk_speed)
		var got: Dictionary = loco.choose(Vector3(0, 0, speed if key in BACK else -speed), key in Locomotion.GUN_KEYS, "", 1.0, key == "sprint")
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
	# Between them no clip is far off its own speed, and each is one body: the
	# same pick with the gun up is its twin.
	var worst := 1.0
	for i in 60:
		var speed := 1.2 + i * 0.1
		var way := Vector3(0, 0, -speed)
		var bare: Dictionary = loco.choose(way, false)
		var up: Dictionary = loco.choose(way, true)
		var off: float = speed / loco.gaits[bare["key"]].length()
		worst = maxf(worst, maxf(off, 1.0 / off))
		if Locomotion.GUN_KEYS.get(up["key"]) != bare["key"]:
			t.check(false, "%.1f m/s: %s with the gun up for %s" % [speed, up["key"], bare["key"]])
	t.check(worst <= 1.5, "from 1.2 to 7 m/s a clip is never played further than %.2f times off its own speed" % worst)
	# Backing up from a slow run's pace on, always a clip of its own.
	for i in 40:
		var speed := 2.5 + i * 0.1
		var bare: Dictionary = loco.choose(Vector3(0, 0, speed), false)
		var up: Dictionary = loco.choose(Vector3(0, 0, speed), true)
		var off: float = speed / loco.gaits[bare["key"]].length()
		if bare["key"] not in BACK or Locomotion.GUN_KEYS.get(up["key"]) != bare["key"] or maxf(off, 1.0 / off) > 1.5:
			t.check(false, "backing up at %.1f m/s: %s, %s with the gun up, %.2f times its speed" % [speed, bare["key"], up["key"], off])
	# A diagonal is the run (ahead or back) with the hips turned, whatever
	# played before it, at every pace.
	for speed: float in [3.3, p.walk_speed]:
		for armed: bool in [false, true]:
			for side: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					for before: String in ["", "run_left", "run_right", "run", "run_back"]:
						var got: Dictionary = loco.choose(Vector3(side, 0, z).normalized() * speed, armed, before)
						var want: String = ("run" if z < 0.0 else "run_back") if speed > 5.0 else ("jog" if z < 0.0 else "jog_back")
						var key: String = Locomotion.GUN_KEYS.get(got["key"], got["key"])
						var turned: float = absf(rad_to_deg(float(got["twist"])))
						if key != want or absf(turned - 45.0) > 1.0:
							t.check(false, "%s diagonal at %.1f m/s after %s: %s turned %.0f deg" % ["ahead" if z < 0.0 else "back",
									speed, before, got["key"], turned])
	# Sped up through its pace or slowing to a stop the run plays on, and
	# near a border the clip playing now is kept.
	t.check(loco.choose(Vector3(0, 0, -3.3), false, "run", 1.0, false, p.walk_speed).get("key") == "run",
			"speeding up to a run never flashes the slow run")
	t.check(loco.choose(Vector3(0, 0, -3.3), false, "run", 1.0, false, 0.0).get("key") == "run",
			"stopping from a run never flashes the slow run")
	var border: float = sqrt(loco.gaits["jog"].length() * loco.gaits["run"].length())
	t.check(loco.choose(Vector3(0, 0, -border * 1.03), false, "jog").get("key") == "jog"
			and loco.choose(Vector3(0, 0, -border * 1.03), false, "run").get("key") == "run",
			"near the border the clip playing now is kept")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
