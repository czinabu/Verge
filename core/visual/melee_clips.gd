extends Node
## Plays the hand-keyed melee clips made in Blender on a person's body (the
## sword's and the bare hands' sets, `tools/blender/clips/`, Caleb's pass: arms keyed by
## their joints so the shoulder, elbow, forearm and wrist work together, a
## full-body swing with footwork, the edge leading the cut). Owned by the
## skin, which builds one for a person and steps it with each pose.
##
## A clip is never just played through: each frame the melee state picks a
## clip and a frame of it (`wanted`), timed to the weapon's own phases
## (the windup, the swing's lead into the hit, the follow-through and the
## recovery, `MeleeWeapon.swing_arc`), so the hit in the clip lands when the
## blow does whatever the weapon's timing. The clip's pose is laid over the
## body in two hooks:
##   "ClipBody" right after the relaxed legs (`Locomotion._stand_legs`):
##     the hips, spine and collarbones, and the legs while standing (on
##     the move the gait keeps them). What comes after still works on it:
##     the lower body turned to the travel, a crouch, the head onto the aim.
##   "ClipReach" just before the weapon arm keeps its reach clear of the
##     trunk: both arms as the clip has them, its wrists and elbows then
##     the reach's targets (`WeaponArm.clip_reach`, the off arm's in
##     "ClipOffReach"), so the arms still keep out of the trunk and its
##     armor and never lock out straight.
##   "ClipSteps" once the legs are laid: the feet of a set that "steps"
##     stand where they are on the ground while the blow carries the body
##     over them, and step after it one at a time (`_step_feet`).
##   "ClipHands" after the arms have reached, before the fist closes: the
##     wrists turned as the clip has them, its fingers, and the weapon put
##     back in the clip's hand (`WeaponArm.clip_hands`).
## View only, the same body in both views; nothing here reaches the
## simulation, and a headless server never builds a skin.

const WeaponArm := preload("res://core/visual/weapon_arm.gd")
const FightSteps := preload("res://core/visual/fight_steps.gd")

## The clip sets and their clips, by the set's name: a swing for each side
## a blow comes from (`MeleeWeapon.Dir`) and "heavy", a guard for each side,
## the parry, and the clips whose cut is a backhand (the knuckles face away
## from the way the blade travels, so the blade is held turned the other way
## round in the fist and its striking face still leads, `WeaponArm.clip_edge`).
## "sword" is a one-handed blade's (`tools/blender/clips/sword.py`); "fists"
## the bare hands' "box" technique (`clips/fists.py`): the jab, the cross
## and the hook as a combo's three blows, a haymaker for the heavy, the back
## hand's hook and a blow to the body for a string's two endings, one high
## guard for every side.
static var SETS := {
	"sword": {
		"swings": {
			MeleeWeapon.Dir.RIGHT: "Verge_Sword_Light_R",
			MeleeWeapon.Dir.LEFT: "Verge_Sword_Light_L",
			MeleeWeapon.Dir.OVERHEAD: "Verge_Sword_Overhead",
			"heavy": "Verge_Sword_Heavy",
			# A string's two endings (`MeleeWeapon.ending`): the backhand
			# beat that knocks a guard open, and the big stepping cut.
			"opener": "Verge_Sword_Opener",
			"finish": "Verge_Sword_Finish",
		},
		"guards": {
			MeleeWeapon.Dir.RIGHT: "Verge_Sword_Guard_R",
			MeleeWeapon.Dir.LEFT: "Verge_Sword_Guard_L",
			MeleeWeapon.Dir.OVERHEAD: "Verge_Sword_Guard_Up",
		},
		"parry": "Verge_Sword_Parry",
		"backhands": ["Verge_Sword_Light_L", "Verge_Sword_Opener"],
		"thrusts": ["Verge_Sword_Heavy"],
		# The stance the cuts start and end in, kept only for a while after
		# one (seconds): then the blade goes back to being carried ready.
		"ready": "Verge_Sword_Ready",
		"ready_for": 1.6,
		"steps": true,
	},
	"fists": {
		"swings": {
			MeleeWeapon.Dir.RIGHT: "Verge_Fists_Jab",
			MeleeWeapon.Dir.LEFT: "Verge_Fists_Cross",
			MeleeWeapon.Dir.OVERHEAD: "Verge_Fists_Hook",
			"heavy": "Verge_Fists_Haymaker",
			"opener": "Verge_Fists_Opener",
			"finish": "Verge_Fists_Body",
		},
		"guards": {
			MeleeWeapon.Dir.RIGHT: "Verge_Fists_Guard",
			MeleeWeapon.Dir.LEFT: "Verge_Fists_Guard",
			MeleeWeapon.Dir.OVERHEAD: "Verge_Fists_Guard",
		},
		"parry": "Verge_Fists_Parry",
		"backhands": [],
		# Between blows the fists stand in the stance every clip starts and
		# ends in, so a blow never snaps out of a plain stand and the legs
		# never jump back to one after it. It loops: the weight shifts from
		# foot to foot, never a held frame.
		"ready": "Verge_Fists_Ready",
		"steps": true,
		# The blows thrown off the back foot: on the move they land as that
		# one is set down, the rest as the lead foot is.
		"back_foot": ["Verge_Fists_Cross", "Verge_Fists_Haymaker", "Verge_Fists_Opener"],
	},
	"katana": _whole_set("Katana", ["Heavy"]),
	"spear": _whole_set("Spear", ["Light_R", "Light_L", "Heavy", "Finish"]),
	"hammer": _whole_set("Hammer"),
	"axe": _whole_set("Axe", [], ["Hook"]),
	"knife": _whole_set("Knife", ["Light_L", "Overhead", "Heavy", "Finish"]),
}
## The set of each weapon with a technique of its own (`ActionPose.technique`).
const WEAPON_SETS := {"slash": "sword", "cut": "katana", "thrust2": "spear", "chop2": "hammer", "chop": "axe",
		"knife": "knife"}
## The sets held in one hand with nothing in the other: between fights that
## arm swings with the walk like anyone's (`WeaponArm.free_hand`).
const FREE_HANDED := ["sword", "axe", "knife"]

## A set made whole for one weapon (`tools/blender/clips/<name>.py`), its
## clips named alike: a cut from each side, the heavy and a string's two
## endings; a guard for each side a blow comes to and two for going back and
## in with none to meet (`_guard_shown`); a blow stopped and one turned aside
## on each side. Drawn and standing, or with a foe near, the weapon is held in
## its stance ("stands"); only going somewhere is it carried. `thrusts` are
## the blows that go in point first, `abilities` those with a clip of their own.
static func _whole_set(name: String, thrusts: Array = [], abilities: Array = []) -> Dictionary:
	var by_side := func(kind: String) -> Dictionary:
		return {
			MeleeWeapon.Dir.RIGHT: "Verge_%s_%sR" % [name, kind],
			MeleeWeapon.Dir.LEFT: "Verge_%s_%sL" % [name, kind],
			MeleeWeapon.Dir.OVERHEAD: "Verge_%s_%sUp" % [name, kind],
		}
	var swings: Dictionary = by_side.call("Light_")
	swings[MeleeWeapon.Dir.OVERHEAD] = "Verge_%s_Overhead" % name
	var guards: Dictionary = by_side.call("Guard_")
	for own: String in ["Heavy", "Opener", "Finish"] + abilities:
		swings[own.to_lower()] = "Verge_%s_%s" % [name, own]
	for way: String in ["Back", "In"]:
		guards[way.to_lower()] = "Verge_%s_Guard_%s" % [name, way]
	return {
		"swings": swings,
		"guards": guards,
		"blocks": by_side.call("Block_"),
		"parries": by_side.call("Parry_"),
		"backhands": [],
		"thrusts": thrusts.map(func(blow: String) -> String: return "Verge_%s_%s" % [name, blow]),
		"ready": "Verge_%s_Ready" % name,
		"ready_for": 1.6,
		"stands": true,
		"steps": true,
	}


## The abilities the body shows itself (`ActionPose`), whatever set is held.
const NOT_KEYED := ["pound", "vault"]
## The swing style the fists' set is (`MeleeWeapon.swing_style`).
const BOX := "box"
## Bones the hooks leave alone: the root (where the body stands), and the
## neck and head, which look where their owner aims (`Locomotion._look_pose`).
const SKIPPED: Array[String] = ["Root", "Neck", "Head"]

## How quickly a clip takes the body and gives it back (a second's share),
## and how long a change of clip blends from the last pose shown.
var take_rate := 13.0
var give_rate := 7.0
## The most clip frames a second the recovery plays: a short recovery is
## blended into what comes next rather than rushed through.
var recover_rate := 66.0
## How long the body goes another way before a held guard changes to that
## way's, and how long the change takes, seconds.
var guard_change_after := 0.08
var guard_change_time := 0.20
## The most frames a second of it runs once the weapon is free again: nothing
## waits for it any more, so the arm comes home at the pace it was keyed.
var home_rate := 36.0
## How quickly the stance after a cut is given up for the carry (a second's
## share), slower than a clip that something else takes over from.
var relax_rate := 3.0
## Snappy between the blows of a combo, relaxed back into the stance.
var blend_time := 0.09
var settle_time := 0.22
## How much sooner than the rest an off hand is where the new clip has it on
## the shaft: carried back with the weapon hand at first, it went out and back
## in a frame.
var slide_haste := 2.0
## The same cut thrown again: the blade has its whole arc to go back over.
var again_time := 0.13
## A windup that has to take the weapon hand further than this pace (m/s, from
## none of it to all of it) spreads the way evenly over its time (`_drawn`).
## Run through as keyed, a linked blow's short windup threw the hand 50 cm in
## one tick (into a sword's overhead) and little in the next.
var even_pace := Vector2(1.0, 3.0)
## How far into the heavy's windup a charge draws the blade, as a share of
## the windup, at a full charge, and the charge threshold before committing
## from light-windup preview to the heavy clip (eliminates tap-to-charge snap).
var charge_share := 0.6
var charge_heavy_from := 0.35
## The most of a blow's windup that may be skipped by coming into it part way
## (`_entry`).
var entry_most := 0.7
## Below this speed (m/s) the clip has the legs; above it the gait has them.
var still_speed := 0.6
var legs_give_time := 0.14
## Steps (`_step_feet`): a foot left more than `step_from` m behind where the
## stance has it steps there, one foot at a time, the one on the side the
## body goes to first; a small one left behind once the body is still is made
## up past `step_rest`. A step takes `step_time` s (a longer one no longer,
## only quicker), lifts `step_lift` m and `step_lift_far` more for each metre
## it covers, and lands `step_ahead` s of the body's travel in front. Neither
## foot trails by more than `step_most` m: past it both are off the ground at
## once, a lunge.
var step_from := 0.05
var step_rest := 0.03
var step_time := 0.13
var step_lift := 0.025
var step_lift_far := 0.12
## How high (metres) a step of a set made whole goes for each metre it moves in
## a tick, and how fast (m/s) it comes down from there.
var step_lift_pace := 0.3
var step_lift_down := 1.2
var step_ahead := 0.05
var step_most := 0.32
## How fast a foot that leaves the ground in a hop (`_hopping`) comes from
## where it stood to where the clip has it, a second.
var hop_rate := 22.0
## Fighting on the move (`FightSteps`): the clips keep the legs and the body
## shuffles in its stance while a blow or a guard is on, for `fight_linger` s
## after it, and as long as a foe is in front within `fight_near` m (looked for
## every `fight_look` s).
var fight_linger := 1.2
var fight_near := 7.0
## How quickly the shuffle takes the legs out of a run (a second's share).
var fight_take_rate := 8.0
var fight_look := 0.2
## Circling faster than the first (m/s) with no blow on, the feet begin to pass
## each other, and by the second they do; and how much of the way it goes is
## sideways then (0..1).
var pass_from := Vector2(2.6, 4.2)
var pass_aside := Vector2(0.35, 0.65)
## How quickly the pace it had is forgotten as it slows down, m/s^2.
var pass_forget := 12.0
## How far a heel comes up in a passing step (radians) as the body goes from
## the first of `push_from` past the foot to the second (metres), and how fast
## it comes down again (radians a second).
var push_heel := 0.6
var push_from := Vector2(0.05, 0.42)
var heel_down := 5.0
## How far the hips are turned (radians) once the back's joints share its turn
## evenly.
var spine_even := 0.3
## How high a foot is before its toes point down after its raised heel, metres.
var toes_clear := 0.08
## The most of its length a leg left behind reaches, so its knee eases into
## the bend it keeps and never locks.
var leg_reach := 0.985

var actor: Actor
var skeleton: Skeleton3D
var arm: WeaponArm
var locomotion: Node
## How far the clips have the body now (0..1), and its legs.
var weight := 0.0
var legs := 0.0
## The clip and frame shown, "" for none.
var clip := ""
var frame := 0.0

var _anims := {}
## The set shown now (a key of `SETS`), "" for none.
var _set := ""
## The hips and the spine's bones over them, and each clip's track turning
## the hips (`_lay_body`).
var _hips := -1
var _spine: Array[int] = []
var _hips_track := {}
## The shoulders (the weapon arm's and the off arm's), which carry the fists'
## places on the move (`reach_places`).
var _shoulders := [-1, -1]
var _marks := {}
## Clip name -> each frame's wrists and elbows as the whole clip puts them
## (`keyer.reach_track`: 21 numbers a frame, the weapon wrist and elbow, the
## off ones, the hips and the two shoulders, in the skeleton's space; the
## first 15 only in a set not exported since the shoulders were added).
var _reach := {}
## Clip name -> each frame's place of the off hand along a weapon in both
## (`keyer.slide_track`), and the one last shown, with what is left of the
## last clip's (`_left`).
var _slides := {}
var _slide_shown := 0.0
var _slide_left := 0.0
## The places last aimed at, [] while standing, and what carried them then:
## the hips' height and the middle of the shoulders, as posed. (Between two
## poses the skeleton has the gait's own back, without the lean or the clip:
## measured from that, a punch at a run began 5 cm out along its way and
## the fists came home the same way.)
var _places_shown := []
var _carriers := [Vector3.ZERO, Vector3.ZERO]
## How long the blend now running takes (`blend_time` or `settle_time`).
var _blend_len := 0.06
var _fps := 30.0
## Clip name -> [[bone, track, type, part]], part 0 the trunk, 1 the legs,
## 2 the arms, 3 the fingers.
var _tracks := {}
## The pose last laid over the body, bone -> [position, rotation]. What is
## left of it over the clip now shown, bone -> [shift, turn] (the pose itself
## when `_left_whole`) and the places', fades as `_blend` goes to 1 (`_leave`).
var _shown := {}
var _left := {}
var _left_whole := false
var _places_left := []
var _blend := 1.0
## Bone -> the turn from the body's pose to the clip's as last taken
## (`_toward`).
var _way := {}
## Where the windup started from (a charge leaves the heavy part drawn), the
## clip it was for, and how long the guard or the parry has been held.
var _windup_from := 0.0
var _windup_clip := ""
## How far the weapon hand has gone by each of `DRAWN_STEPS` even steps of the
## windup shown, m, and which windup that is (`_drawn`).
const DRAWN_STEPS := 12
var _drawn_way := PackedFloat32Array()
var _drawn_of := ""
var _drawn_from := -1.0
## Where the clip now charged or wound up was come into (`_entry`), and which.
var _entry_at := 0.0
var _entry_clip := ""
## The clip of the last blow wound up.
var _struck := ""
var _guard_clock := 0.0
## The guard held, and how long the body has asked for another by the way it
## moves (`_guard_shown`).
var _guard_clip := ""
var _guard_asked := 0.0
var _guard_step := 0.0
## How long the stance between blows has been stood in (its loop's clock).
var _ready_clock := 0.0
## How long ago the last blow or guard was shown.
var _since_blow := INF
var _relaxing := false
var _steps: Array[Step] = [Step.new(), Step.new()]
var _step_delta := 0.0
var _walk := FightSteps.new()
var _fight_left := 0.0
var _look_left := 0.0
var _near_foe := false
## How far each heel is up in the shuffle, radians.
var _heels := [0.0, 0.0]
## How fast it has lately gone in it, m/s.
var _brisk := 0.0
## Whether the clips have anything to show, so the legs to give.
var _asked := false
## The clip recovering, the frame its follow-through had reached and how far
## the recovery already was then.
var _recover_clip := ""
var _recover_from := 0.0
var _recover_at := 0.0
## The parry's or the block's clip playing, and how much of it is left.
var _met_clip := ""
var _met_left := 0.0


## One foot of a set that "steps" (`_step_feet`).
class Step extends RefCounted:
	## Where its ball stands on the ground, INF when nothing holds it.
	var at := Vector3.INF
	## How far through a step it is (0..1), below 0 standing, and how far
	## from where the stance has it the step began.
	var through := -1.0
	var from := Vector3.ZERO
	## Where it was shown last, and how high its pace carries it.
	var shown := Vector3.INF
	var air := 0.0


## Learns the clips made for this body's build; false when there are none
## (another body, or the clips missing), and nothing is hooked.
func setup(build: String, look: Node) -> bool:
	if skeleton == null or look == null or not look.has_method("melee_clips"):
		return false
	var book := _book(build, look)
	if book.is_empty():
		return false
	_anims = book["anims"]
	_marks = book["marks"]
	_reach = book["reach"]
	_slides = book["slides"]
	_fps = book["fps"]
	_tracks = book["tracks"]
	_hips_track = book["hips_track"]
	_hips = skeleton.find_bone("Hips")
	_spine = [skeleton.find_bone("Abdomen"), skeleton.find_bone("Torso"), skeleton.find_bone("Chest")]
	_shoulders = [skeleton.find_bone("UpperArm.R"), skeleton.find_bone("UpperArm.L")]
	_hook("ClipBody", _lay_body, "StandLegs", 1)
	_hook("ClipSteps", _step_feet, "PlantFeet", 0)
	_hook("ClipReach", _lay_arms, "ClearReach", 0)
	_hook("ClipOffReach", _reach_off, "ClearOffReach", 0)
	_hook("ClipHands", _lay_hands, "Grip", 0)
	return true


## What every body of `build` on this rig reads alike (`make_book`), shared by
## them all (`Look.melee_books`). {} when there are no clips.
func _book(build: String, look: Node) -> Dictionary:
	var key := book_key(build, skeleton)
	var books: Dictionary = look.melee_books
	if not books.has(key):
		var sets := {}
		for set_name: String in SETS:
			sets[set_name] = look.melee_clips(set_name, build)
		books[key] = make_book(sets, skeleton)
	return books[key]


static func book_key(build: String, skel: Skeleton3D) -> String:
	return "%s@%d" % [build, JointLimits.rig_key(skel)]


## The `sets` (name -> `Look.melee_clips`) in one: their clips, marks, reach
## and slides, and which of a clip's tracks turns which bone of `skel`, only
## read from then on. Over a hundred clips, so a worker does it ahead of the
## first body of a build where it can (`Look.learn_build`). Any thread.
static func make_book(sets: Dictionary, skel: Skeleton3D) -> Dictionary:
	var book := {"anims": {}, "marks": {}, "reach": {}, "slides": {}, "fps": 30.0, "tracks": {}, "hips_track": {}}
	for set_name: String in SETS:
		var found: Dictionary = sets[set_name]
		if found.is_empty():
			continue
		(book["anims"] as Dictionary).merge(found["anims"])
		(book["marks"] as Dictionary).merge(found["marks"])
		(book["reach"] as Dictionary).merge(found.get("reach", {}))
		(book["slides"] as Dictionary).merge(found.get("slide", {}))
		book["fps"] = found["fps"]
	if (book["anims"] as Dictionary).is_empty():
		return {}
	_find_tracks(book, skel)
	return book


## Fills in a book's "tracks" and "hips_track" (`_tracks`, `_hips_track`).
static func _find_tracks(book: Dictionary, skel: Skeleton3D) -> void:
	# Which part each bone is of, asked once a bone and not once a track.
	var hips := skel.find_bone("Hips")
	var parts := PackedInt32Array()
	for bone in skel.get_bone_count():
		var part := 0
		if bone == hips or _under(skel, bone, ["UpperLeg.L", "UpperLeg.R"]):
			part = 1
		elif _under(skel, bone, ["Wrist.L", "Wrist.R"]) and not skel.get_bone_name(bone).begins_with("Wrist."):
			part = 3
		elif _under(skel, bone, ["UpperArm.L", "UpperArm.R"]):
			part = 2
		parts.append(part)
	for clip_name: String in book["anims"]:
		var anim: Animation = book["anims"][clip_name]
		var tracks := []
		for track in anim.get_track_count():
			var type := anim.track_get_type(track)
			if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
				continue
			var bone_name := String(anim.track_get_path(track)).get_slice(":", 1)
			var bone := skel.find_bone(bone_name)
			if bone < 0 or bone_name in SKIPPED:
				continue
			# Positions only for the hips: everything else keeps its length.
			if type == Animation.TYPE_POSITION_3D and bone != hips:
				continue
			tracks.append([bone, track, type, parts[bone]])
			if bone == hips and type == Animation.TYPE_ROTATION_3D:
				book["hips_track"][clip_name] = track
		book["tracks"][clip_name] = tracks


static func _under(skel: Skeleton3D, bone: int, roots: Array) -> bool:
	while bone >= 0:
		if skel.get_bone_name(bone) in roots:
			return true
		bone = skel.get_bone_parent(bone)
	return false


## A hook running `run` just before (`after` 0) or after (1) the modifier
## named `beside`, or last when there is none.
func _hook(hook_name: String, run: Callable, beside: String, after: int) -> void:
	var hook := WeaponArm.Hook.new()
	hook.name = hook_name
	hook.run = run
	skeleton.add_child(hook)
	var next := skeleton.get_node_or_null(beside)
	if next != null:
		skeleton.move_child(hook, next.get_index() + after)


## True when the clips show `melee`'s attacks and guards, so the skin
## leaves its old whole-body swing clip out.
func covers(melee: MeleeWeapon) -> bool:
	return set_for(melee) != ""


## The set that shows `melee` (a key of `SETS`), "" for none: the bare hands
## (the "box" style) the fists', a one-handed blade of the sword's own
## style the sword's (a weapon with a style the techniques have no table
## for falls back to "slash" there, so it is never taken for a sword).
func set_for(melee: MeleeWeapon) -> String:
	if _anims.is_empty() or melee == null:
		return ""
	var name := ""
	if melee.swing_style == BOX:
		name = "fists"
	elif melee.visual != null:
		var technique := ActionPose.of(actor).technique(melee)
		if technique != "slash" or melee.swing_style == technique:
			name = WEAPON_SETS.get(technique, "")
	return name if name != "" and _anims.has(SETS[name]["guards"][MeleeWeapon.Dir.RIGHT]) else ""


## A blade this body holds turned a blow aside: the parry's beat plays.
func parried() -> void:
	var melee := actor.get_active_weapon() as MeleeWeapon if actor != null else null
	_met(melee, "parries", "parry")


## A blade this body holds stopped a blow without turning it aside.
func blocked() -> void:
	_met(actor.get_active_weapon() as MeleeWeapon if actor != null else null, "blocks", "")


func _met(melee: MeleeWeapon, by_side: String, any_side: String) -> void:
	var name := set_for(melee)
	if name == "":
		return
	var found: String = (SETS[name].get(by_side, {}) as Dictionary).get(melee.guard_dir, SETS[name].get(any_side, ""))
	if _anims.has(found):
		_met_clip = found
		_met_left = _anims[found].length


## Picks the clip and frame for this pose and eases the weights, `delta`
## after the last pose.
func step(delta: float) -> void:
	_met_left = maxf(_met_left - delta, 0.0)
	_step_delta += delta
	var melee := actor.get_active_weapon() as MeleeWeapon if actor != null else null
	var want := wanted(melee, delta)
	_asked = not want.is_empty()
	_follow_fight(melee, delta)
	if not want.is_empty():
		if weight > 0.01 and (want[0] != clip or want[1] < frame - 1.0):
			# From whatever was shown, so a string of cuts flows into the
			# next, the same one thrown again too (every light from one side
			# in a strafe).
			_leave(want[0], want[1])
			_blend = 0.0
			_blend_len = settle_time if _set != "" and want[0] == SETS[_set].get("ready", "") else blend_time
			if want[0] == _guard_clip and clip in SETS.get(_set, {}).get("guards", {}).values():
				_blend_len = guard_change_time
			if want[0] == clip and SETS.get(_set, {}).has("ready_for"):
				_blend_len = again_time
		clip = want[0]
		frame = want[1]
	_blend = minf(_blend + delta / maxf(_blend_len, 0.001), 1.0)
	var give := relax_rate if _relaxing else give_rate
	weight = move_toward(weight, 0.0 if want.is_empty() else 1.0, delta * (give if want.is_empty() else take_rate))
	if weight <= 0.0:
		clip = ""
		_way.clear()
	var still := not want.is_empty() and actor.vehicle == null and not actor.crouched and not actor.is_sliding() \
			and actor.airborne_time <= 0.0 \
			and (Vector2(actor.velocity.x, actor.velocity.z).length() < still_speed \
			or (melee.is_lunging() and melee.lunge_walk < still_speed) or _carried_by_blow(melee) or shuffles())
	# The legs come to the clip at once, and go back to the gait over
	# `legs_give_time`, so a blow that ends on the move never snaps them.
	var take := take_rate if not shuffles() else fight_take_rate
	legs = move_toward(legs, weight if still else 0.0, delta * (take if still else 1.0 / maxf(legs_give_time, 0.001)))
	if arm != null:
		arm.clip_weight = weight
		arm.free_hand = set_for(melee) in FREE_HANDED
		arm.clip_lean = _fades()
		arm.clip_edge = -1.0 if _set != "" and clip in SETS[_set]["backhands"] else 1.0
		arm.clip_thrust = _set != "" and clip in SETS[_set].get("thrusts", [])
		if _slides.has(clip):
			_slide_shown = _slide_of(clip, frame) + _slide_left * (1.0 - smoothstep(0.0, 1.0, _blend * slide_haste))
			arm.clip_slide = _slide_shown
	if locomotion != null:
		locomotion.set("clip_legs", legs)


## Whether a fight is on around `melee`, for the steps on the move.
func _follow_fight(melee: MeleeWeapon, delta: float) -> void:
	_fight_left = maxf(_fight_left - delta, 0.0)
	_look_left -= delta
	if melee == null or _set == "":
		_fight_left = 0.0
		_near_foe = false
		return
	if melee.is_busy() or melee.is_guard_shown() or ActionPose.charge_amount(melee) > 0.0 or actor.struck_left > 0.0:
		_fight_left = fight_linger
	if _look_left <= 0.0:
		_look_left = fight_look
		_near_foe = melee.foe_ahead(fight_near)


## True while the body goes in its fighting stance, a shuffle of short steps
## under the clips' own hips and legs, rather than at a run: the skin then
## plays no gait under it. (Never while the clips show nothing: with neither to
## carry them the legs were dragged along behind the body.)
func shuffles() -> bool:
	if _set == "" or not _asked or not SETS[_set].get("steps", false) or (_fight_left <= 0.0 and not _near_foe) \
			or (actor.cmd.move.length() < 0.1 and not _walk.running):
		return false
	return not actor.cmd.sprint and (locomotion == null or locomotion.get("plant_fine")) \
			and not actor.is_dead and actor.vehicle == null and not actor.crouched and not actor.is_sliding() \
			and actor.airborne_time <= 0.0 and actor.dodge_left <= 0.0 and actor.vault_left <= 0.0 \
			and actor.knocked_left <= 0.0 and actor.stagger_left <= 0.0


## Keeps how far the pose shown is from where clip `to` has it on its frame
## `at`: that difference is what fades, while the new clip already runs. Faded
## from the old pose itself, the clip's first frames hardly showed and a blow
## answered its button two frames late. (A set made whole keeps the old pose
## and is faded from it, `_fades`: its windups go so far that a hand still
## moves a hand's width in the first frame.)
func _leave(to: String, at: float) -> void:
	_left.clear()
	_left_whole = _fades()
	var anim: Animation = _anims[to]
	var time := clampf(at / _fps, 0.0, anim.length)
	for entry: Array in _tracks[to]:
		var bone: int = entry[0]
		if not _shown.has(bone):
			continue
		if not _left.has(bone):
			_left[bone] = [Vector3.ZERO, Quaternion.IDENTITY]
		if entry[2] == Animation.TYPE_ROTATION_3D:
			_left[bone][1] = _shown[bone][1] if _left_whole else (_shown[bone][1] as Quaternion) * anim.rotation_track_interpolate(entry[1], time).inverse()
		else:
			_left[bone][0] = _shown[bone][0] if _left_whole else (_shown[bone][0] as Vector3) - anim.position_track_interpolate(entry[1], time)
	_slide_left = _slide_shown - _slide_of(to, at) if _slides.has(to) and _slides.has(clip) else 0.0
	_places_left = []
	var places := _places_of(to, at)
	if places.size() == _places_shown.size():
		for i in places.size():
			_places_left.append((_places_shown[i] as Vector3) - (places[i] as Vector3))


## True for a set made whole: its arms go so far from one blow to the next
## that what was left of the last pose (`_left`), laid over a windup already on
## its way, threw the weapon out and back for a frame. Its blows are mixed with
## the pose they came from instead.
func _fades() -> bool:
	return SETS.get(_set, {}).get("stands", false)


func _slide_of(clip_name: String, on: float) -> float:
	var track: Array = _slides[clip_name]
	var at := clampf(on, 0.0, float(track.size() - 1))
	return lerpf(track[int(floor(at))], track[mini(int(floor(at)) + 1, track.size() - 1)], at - floor(at))


## True while a blow alone moves a body whose set steps under it: letting the
## gait have the legs for those few frames dragged the feet along the ground.
## (A blow that ends in a hop back is still going when its swing is over.)
func _carried_by_blow(melee: MeleeWeapon) -> bool:
	return SETS[_set].get("steps", false) and actor.cmd.move.length() < 0.1 \
			and (melee.is_winding_up() or melee.swing_arc() >= 0.0 or _marks.get(clip, {}).has("hop"))


## The clip and frame `melee`'s state asks for now, [name, frame], or []
## when the clips do not show it (the arm and the old poses do).
func wanted(melee: MeleeWeapon, delta := 0.0) -> Array:
	_set = set_for(melee)
	_guard_step = delta
	_since_blow += delta
	_relaxing = false
	if _set == "" or actor.is_dead \
			or actor.knocked_left > 0.0 or actor.stagger_left > 0.0 or actor.vehicle != null:
		return []
	var pose := ActionPose.of(actor)
	if pose.rolling() or melee.is_kicking() or melee._slamming or melee.showing_back_strike() \
			or melee._shown_kind in NOT_KEYED or pose.inspect_for("melee") > 0.0:
		return []
	var clips: Dictionary = SETS[_set]
	var swings: Dictionary = clips["swings"]
	var ends := ActionPose.shown_ending(melee)
	var side: Variant = melee.attack_dir
	if side == MeleeWeapon.Dir.OVERHEAD and not melee._slamming and ActionPose.is_heavy(melee):
		side = "heavy"
	if swings.has(melee._shown_kind) and melee._shown_kind != "heavy":
		# An ability with a clip of its own ("hook").
		side = melee._shown_kind
	var key: Variant = swings.get(ends if swings.has(ends) else side, "")
	var arc := melee.swing_arc()
	if melee.is_winding_up():
		_struck = str(key)
	elif arc >= 0.0 and _marks.has(_struck):
		# The blow that landed, whatever is asked for next: with the button
		# down again before its follow-through was done, the string's ending
		# it would bring was shown from its hit on, and the hand jumped 58 cm.
		key = _struck
	if arc >= 0.0 and _marks.has(key):
		_guard_clock = 0.0
		_since_blow = 0.0
		_recover_clip = ""
		return [key, swing_frame(_marks[key], arc)]
	if melee.is_winding_up() and _marks.has(key):
		_guard_clock = 0.0
		_since_blow = 0.0
		var m: Dictionary = _marks[key]
		if _windup_clip != key:
			# Drawn on from where a charge left it, else from the start.
			# (Not from the same blow's end: run back through its hit, the arm
			# shot out and in again before each jab of a strafe.)
			_windup_from = frame if clip == key and frame <= float(m["lead"]) else _entry(key)
			_windup_clip = key
		return [key, _drawn(key, _windup_from, float(m["lead"]), melee)]
	_windup_clip = ""
	if _met_left > 0.0 and _anims.has(_met_clip):
		return [_met_clip, (_anims[_met_clip].length - _met_left) * _fps]
	if melee.is_guard_shown():
		_since_blow = 0.0
		var guard := _guard_shown(melee, clips["guards"])
		if _marks.has(guard):
			# From one held guard straight into the next, never by way of the
			# stance they are both raised from.
			if guard != _guard_clip and _guard_clock > 0.0:
				_guard_clock = float(_marks[guard].get("up", 0)) / _fps
			_guard_clip = guard
			_guard_clock += delta
			return [guard, minf(_guard_clock * _fps, float(_marks[guard].get("up", 0)))]
	_guard_clock = 0.0
	var charge := ActionPose.charge_amount(melee)
	if charge > 0.0:
		# So short a hold may still be a tap: the light it would bring is
		# begun. Never `key`, which is the heavy's own by now: drawn on that
		# clip and then from its start again, the hand jumped back 40 cm in a
		# frame, 80 ms into every held heavy.
		var light: String = swings.get(MeleeWeapon.swing_from(melee.next_stance(actor.cmd.move.x)), "")
		if charge < charge_heavy_from and _marks.has(light):
			var drawn := float(_marks[light]["lead"]) * 0.45 * charge / maxf(charge_heavy_from, 0.01)
			return [light, maxf(_come_into(light), drawn)]
		# Drawn toward the heavy it would be: a string's ending, or the plain one.
		var heavy: String = swings.get(ends, swings["heavy"])
		if _marks.has(heavy):
			var hc := clampf((charge - charge_heavy_from) / maxf(1.0 - charge_heavy_from, 0.01), 0.0, 1.0)
			return [heavy, lerpf(_come_into(heavy), float(_marks[heavy]["lead"]) * charge_share, hc)]
	_entry_clip = ""
	var back := ActionPose.recover_left(melee)
	if melee.recover_progress() >= 0.0 and _marks.has(key):
		# On from the frame the swing got to, never a jump to the end of the
		# follow-through: a light's recovery starts before its arc is done.
		var m: Dictionary = _marks[key]
		if _recover_clip != key:
			_recover_clip = key
			_recover_from = frame if clip == key else float(m["follow_end"])
			_recover_at = 1.0 - back
		var done := clampf((1.0 - back - _recover_at) / maxf(1.0 - _recover_at, 0.01), 0.0, 1.0)
		var to := lerpf(_recover_from, float(m["ready"]), done)
		if clips.has("ready_for") and clip == key:
			# A blade keeps moving at the pace it was keyed: held to the
			# weapon's own recovery it hung at the end of its cut, then hurried.
			return [key, maxf(frame, minf(float(m["ready"]), frame + home_rate * delta))]
		return [key, minf(to, maxf(frame, _recover_from) + recover_rate * delta) if clip == key else to]
	if _recover_clip != "":
		# A recovery shorter than its clip plays out, back to where the
		# clip meets the stance: let go of part way, the hand turned over.
		var end := float(_marks[_recover_clip]["ready"])
		if clip == _recover_clip and frame < end - 0.01:
			_since_blow = 0.0
			var pace := home_rate if clips.has("ready_for") else recover_rate
			return [clip, minf(end, frame + pace * delta)]
		_recover_clip = ""
	var ready: String = clips.get("ready", "")
	# (With a foe in front any set that "steps" stands ready: its feet need the
	# stance's legs, `shuffles`.)
	var stood: bool = (clips.get("steps", false) and _near_foe) or (clips.get("stands", false) and actor.cmd.move.length() < 0.1)
	if _since_blow > float(clips.get("ready_for", INF)) and is_finite(float(clips.get("ready_for", INF))) and not stood:
		_relaxing = true
		return []
	if ready != "" and _anims.has(ready) and not actor.cmd.sprint and not actor.crouched \
			and not actor.is_sliding() and actor.airborne_time <= 0.0:
		_ready_clock = _ready_clock + delta if clip == ready else 0.0
		return [ready, fposmod(_ready_clock * _fps, maxf(float(_marks[ready].get("loop", 1)), 1.0))]
	return []


## The guard to hold. A set with more than one a side holds one by the way the
## body goes until a blow comes to be met (`MeleeWeapon.guard_dir`): the side it
## circles to, "back" giving ground, "in" closing. Kept a moment, so a tap of a
## key never throws the blade about.
func _guard_shown(melee: MeleeWeapon, guards: Dictionary) -> String:
	var met: String = guards.get(melee.guard_dir, "")
	if not guards.has("back") or melee.guard_dir != MeleeWeapon.Dir.OVERHEAD or _met_left > 0.0:
		return met
	var move := actor.cmd.move
	var want: String = met
	if move.length() > 0.1:
		if absf(move.x) >= absf(move.y) * 0.9:
			want = guards[MeleeWeapon.Dir.RIGHT if move.x > 0.0 else MeleeWeapon.Dir.LEFT]
		else:
			want = guards["back" if move.y > 0.0 else "in"]
	if _guard_clip == "" or _guard_clock <= 0.0 or want == _guard_clip:
		_guard_asked = 0.0
		return want
	_guard_asked += _guard_step
	if _guard_asked < guard_change_after:
		return _guard_clip
	_guard_asked = 0.0
	return want


## Where a blow's clip is come into: the frame of its windup whose weapon arm
## is nearest the one shown, so a cut goes on from where the last one ended
## (the forehand's end is nearly the backhand's load) instead of by way of the
## stance. At most `entry_most` of the windup is skipped: some is always seen.
func _entry(to: String) -> float:
	var track: Array = _reach.get(to, [])
	var shown := _places_of(clip, frame) if clip != "" and weight > 0.5 else []
	if track.is_empty() or shown.is_empty() or not SETS[_set].has("ready_for"):
		return 0.0
	var best := INF
	var at := 0.0
	for f in range(0, int(float(_marks[to]["lead"]) * entry_most) + 1):
		var there := _places_of(to, f)
		var off: float = (there[0] as Vector3).distance_to(shown[0]) + (there[1] as Vector3).distance_to(shown[1])
		if off < best - 0.005:
			best = off
			at = f
	return at


## The frame of `to`'s windup shown now, on its way from `from` to `lead`: as
## it was keyed when there is time for that, else with the hands going the same
## way every tick (`even_pace`).
func _drawn(to: String, from: float, lead: float, melee: MeleeWeapon) -> float:
	var coil := melee.windup_coil()
	var keyed := lerpf(from, lead, coil)
	var span := melee.coil_time()
	if span <= 0.0 or lead - from < 1.0 or coil <= 0.0 or coil >= 1.0:
		return keyed
	if _drawn_of != to or _drawn_from != from:
		_drawn_of = to
		_drawn_from = from
		_drawn_way.clear()
		var gone := 0.0
		var last := _places_of(to, from)
		_drawn_way.append(0.0)
		for i in range(1, DRAWN_STEPS + 1):
			var there := _places_of(to, lerpf(from, lead, float(i) / DRAWN_STEPS))
			if not last.is_empty():
				gone += (there[0] as Vector3).distance_to(last[0])
			_drawn_way.append(gone)
			last = there
	var whole := _drawn_way[DRAWN_STEPS]
	var hurry := smoothstep(even_pace.x, even_pace.y, whole / span)
	if hurry <= 0.0:
		return keyed
	var want := whole * coil
	var at := 1
	while at < DRAWN_STEPS and _drawn_way[at] < want:
		at += 1
	var part := inverse_lerp(_drawn_way[at - 1], _drawn_way[at], want) if _drawn_way[at] > _drawn_way[at - 1] else 1.0
	return lerpf(keyed, lerpf(from, lead, (at - 1 + clampf(part, 0.0, 1.0)) / DRAWN_STEPS), hurry)


## `_entry` of a clip charged, kept for as long as it is.
func _come_into(to: String) -> float:
	if _entry_clip != to:
		_entry_at = _entry(to)
		_entry_clip = to
	return _entry_at


## The frame of a swing's clip `arc` (`MeleeWeapon.swing_arc`) of the way
## through it: the swing's lead into the hit, then the follow-through. The
## arc is eased as the weapon shows it; the clip has its own easing keyed
## in, so the arc's is taken back out and the clip runs at its own pace
## between its marks.
static func swing_frame(m: Dictionary, arc: float) -> float:
	var lead := float(m["lead"])
	var hit := float(m["hit"])
	var follow := float(m["follow_end"])
	if arc < 0.5:
		var into := pow(clampf(arc * 2.0, 0.0, 1.0), 1.0 / MeleeWeapon.SWING_EASE_IN)
		return lerpf(lead, hit, into)
	var after := 1.0 - sqrt(clampf(1.0 - (arc * 2.0 - 1.0), 0.0, 1.0))
	return lerpf(hit, follow, after)


## The trunk, and the legs while standing.
func _lay_body() -> void:
	if not _lay([0, 1]) or _hips < 0 or _spine.has(-1):
		return
	# On the move the gait keeps the hips: the turn the clip has in them
	# goes onto the spine instead, so the chest (and the arms and blade
	# on it) is where the clip has it, still against the stride's bob.
	var keep := smoothstep(0.0, 1.0, weight) * (1.0 - smoothstep(0.0, 1.0, legs))
	var track: int = _hips_track.get(clip, -1)
	if keep <= 0.0 or track < 0:
		return
	var anim: Animation = _anims[clip]
	var wanted := anim.rotation_track_interpolate(track, clampf(frame / _fps, 0.0, anim.length))
	var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_hips)).basis.get_rotation_quaternion()
	var fix := above * wanted * (above * skeleton.get_bone_pose_rotation(_hips)).inverse()
	# Shared by the spine's joints: one alone was turned further than a back
	# goes, and `JointLimits` took it back after the arms had reached.
	var part := Quaternion.IDENTITY.slerp(-fix if fix.w < 0.0 else fix, keep / _spine.size())
	for bone in _spine:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(part) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


## The feet under a set that "steps", standing still or carried by a blow:
## each ball stays where it stands on the ground, the foot pivoting on it as
## the clip turns it, while the body goes over it; then steps after. How far
## a blow carries the body is the game's (a jab's 20 cm, a lunge's metre), so
## the steps are worked out here and never keyed.
func _step_feet() -> void:
	var delta := _step_delta
	_step_delta = 0.0
	var toes: Array = locomotion.get("_toes") if locomotion != null else []
	if legs <= 0.01 or toes.size() != 2 or _set == "" or not SETS[_set].get("steps", false):
		for step: Step in _steps:
			step.at = Vector3.INF
			step.through = -1.0
		_walk.stop()
		return
	var share := smoothstep(0.0, 1.0, legs)
	var to_world := skeleton.global_transform
	var to_skeleton := to_world.affine_inverse()
	var carried := actor.get_platform_velocity() * delta
	var going := actor.velocity - actor.get_platform_velocity()
	going.y = 0.0
	var turning: Array = locomotion.get("_foot_step")
	var limbs := [locomotion.get("_lead"), locomotion.get("_trail")]
	var hopping := _hopping()
	var wants: Array[Vector3] = []
	for i in 2:
		var ball := to_world * skeleton.get_bone_global_pose(toes[i]).origin
		wants.append(ball)
		var step := _steps[i]
		if step.at == Vector3.INF or float(turning[i]) >= 0.0 or step.at.distance_to(ball) > 2.0:
			step.at = ball
			step.through = -1.0
		step.at += carried
		step.shown += carried
		step.at.y = ball.y
		if hopping:
			# Off the ground a foot goes with the body, not with the floor.
			step.at = ball + (step.at + going * delta - ball) * exp(-hop_rate * delta)
			step.through = -1.0
	if _walk.running and maxf(_walk.at[0].distance_to(wants[0]), _walk.at[1].distance_to(wants[1])) > 2.0:
		# Put somewhere else (a portal, a respawn): set down where it stands.
		_walk.stop()
		for i in 2:
			_steps[i].at = wants[i]
			_steps[i].through = -1.0
	if _walks(going):
		_walk_feet(wants, going, carried, delta, share)
		return
	if _walk.running:
		for i in 2:
			_steps[i].at = _walk.at[i]
			# (One in the air starts its way home from where it is, as high as
			# it is: taken up part way through, it jumped 18 cm in a frame.)
			_steps[i].through = 0.0 if _walk.up[i] else -1.0
			_steps[i].from = _walk.at[i] - wants[i]
			# (Shown last before the steps on the move, it read as a leap from
			# there, and the leg was flung up to the chest as the body stopped.)
			_steps[i].shown = _walk.at[i]
			_steps[i].air = _walk.lift[i]
		_walk.stop()
	if not hopping:
		_choose_step(wants, going)
	# The body still coming up out of the steps it stopped in, its feet left
	# where they stand.
	var stood: Array[Transform3D] = []
	var settling := _walk.settle(delta)
	if settling:
		for i in 2:
			if (limbs[i] as Array).size() != 3:
				return
			for bone: int in [limbs[i][0], limbs[i][1], limbs[i][2], toes[i]]:
				stood.append(skeleton.get_bone_global_pose(bone))
		_carry_body(share)
	# (Its feet and knees come back round with the hips.)
	var turn := Basis((to_skeleton.basis * Vector3.UP).normalized(), _walk.turned * share) if settling else Basis.IDENTITY
	for i in 2:
		var step := _steps[i]
		var shift := step.at - wants[i]
		var lift := 0.0
		if step.through >= 0.0:
			step.through += delta / maxf(step_time, 0.01)
			var ahead := to_world.basis * _landing(limbs[i], to_skeleton.basis * going * step_ahead)
			shift = step.from.lerp(ahead, smoothstep(0.0, 1.0, step.through))
			lift = sin(clampf(step.through, 0.0, 1.0) * PI) * (step_lift + step_lift_far * step.from.distance_to(ahead))
			step.at = wants[i] + shift
			if step.through >= 1.0:
				step.through = -1.0
				lift = 0.0
			if _fades():
				# The two feet of one blow change places for the next while it
				# comes in: the faster one goes, the higher it is carried, and
				# never through the ground the legs are mixed down into.
				var gone := step.at - step.shown
				step.air = maxf(Vector2(gone.x, gone.z).length() * step_lift_pace, step.air - delta * step_lift_down)
				lift = maxf(lift, step.air) + maxf(actor.global_position.y + 0.02 - step.at.y, 0.0)
		if not _fades() and step.air > 0.0:
			step.air = maxf(step.air - delta * step_lift_down, 0.0)
			lift = maxf(lift, step.air)
		step.shown = step.at
		var leg: Array[int] = limbs[i]
		if leg.size() != 3:
			continue
		if shift.dot(going) > 0.0:
			shift = to_world.basis * _landing(leg, to_skeleton.basis * shift)
		var by := (shift + Vector3.UP * lift) * share
		if by.length_squared() < 0.000001 and not settling:
			continue
		var foot := stood[i * 4 + 2] if settling else skeleton.get_bone_global_pose(leg[2])
		var toe := stood[i * 4 + 3] if settling else skeleton.get_bone_global_pose(toes[i])
		var hip := skeleton.get_bone_global_pose(leg[0]).origin
		var knee := turn * (stood[i * 4 + 1].origin - stood[i * 4].origin) if settling else skeleton.get_bone_global_pose(leg[1]).origin - hip
		if settling:
			foot = Transform3D(turn * foot.basis, toe.origin + turn * (foot.origin - toe.origin))
			toe.basis = turn * toe.basis
		var posed := hip.distance_to(foot.origin)
		if (_fades() or settling) and posed > 0.001:
			# The way the knee stands out from the leg as it is posed: measured
			# against the leg moved forward, a knee bent ahead lay on its line
			# and swung out to the side for a frame.
			var along := (foot.origin - hip) / posed
			knee -= along * knee.dot(along)
		foot.origin += to_skeleton.basis * by
		toe.origin += to_skeleton.basis * by
		# Left further behind than the clip has it, the leg eases short of
		# straight and the heel comes up over the ball, the toes still on the
		# ground. (One set down in front stays flat, `_landing`.)
		var out := hip.distance_to(foot.origin)
		# (A heel up as the steps stopped comes down from there.)
		_heels[i] = maxf(_heels[i] - heel_down * delta, 0.0)
		var heel: float = _heels[i]
		var sole := toe.origin - foot.origin
		var up := (to_skeleton.basis * Vector3.UP).normalized()
		var side := up.cross(sole - up * up.dot(sole)).normalized()
		if out > posed and shift.dot(going) <= 0.0:
			var length: float = locomotion.call("_leg_length", leg)
			var room := maxf(length * leg_reach - posed, 0.005)
			heel = maxf(heel, locomotion.call("_heel_up", hip, toe.origin, sole, side, posed + room * (1.0 - exp((posed - out) / room))))
		if heel > 0.0:
			var roll := Basis(side, heel)
			foot = Transform3D(roll * foot.basis, toe.origin - roll * sole)
		locomotion.call("_reach", leg, foot.origin, knee)
		foot.origin = skeleton.get_bone_global_pose(leg[2]).origin
		skeleton.set_bone_global_pose(leg[2], foot)
		if heel > 0.0:
			skeleton.set_bone_global_pose(toes[i], Transform3D(toe.basis, skeleton.get_bone_global_pose(toes[i]).origin))


## True while the clip shown has both feet off the ground: between the frames
## it marks "hop" and "land" (the spear's spring back out of its finish).
func _hopping() -> bool:
	var m: Dictionary = _marks.get(clip, {})
	return m.has("hop") and frame >= float(m["hop"]) and frame < float(m["land"])


## True while the feet go on their own steps under a body on the move, not
## just after one carried by a blow or drifting to a stop.
func _walks(going: Vector3) -> bool:
	if not shuffles():
		return false
	if _walk.running:
		# (Turning straight back it stands still for a tick: stopped there, the
		# feet began again from nothing in the middle of a step.)
		return going.length() > still_speed * 0.5 or actor.cmd.move.length() >= 0.1
	return actor.cmd.move.length() >= 0.1 and going.length() > still_speed


## The shuffle (`FightSteps`): the hips sink and lean into the travel, and
## each leg reaches for where its foot stands or is stepping to.
func _walk_feet(wants: Array[Vector3], going: Vector3, carried: Vector3, delta: float, share: float) -> void:
	var toes: Array = locomotion.get("_toes")
	var limbs := [locomotion.get("_lead"), locomotion.get("_trail")]
	var to_world := skeleton.global_transform
	var to_skeleton := to_world.affine_inverse()
	if not _walk.running:
		var balls: Array[Vector3] = [_steps[0].at, _steps[1].at]
		var through: Array[float] = [_steps[0].through, _steps[1].through]
		_walk.start(balls, through, wants, going)
		_heels = [0.0, 0.0]
		_brisk = 0.0
	var melee := actor.get_active_weapon() as MeleeWeapon
	var until := -1.0
	var on := _walk.leading
	if melee != null and melee.is_winding_up():
		until = melee.windup_left()
		if SETS[_set].has("back_foot"):
			on = 1 if clip in SETS[_set]["back_foot"] else 0
	# (Turning back the other way it is slow for a moment only: it goes on
	# passing through that, or it closed up and opened out again each time.)
	_brisk = maxf(going.length(), _brisk - pass_forget * delta)
	var aside := absf((going.normalized() if going.length() > still_speed else _walk.way).dot(actor.global_basis.x))
	var passes := smoothstep(pass_from.x, pass_from.y, _brisk) * smoothstep(pass_aside.x, pass_aside.y, aside)
	if melee == null or melee.is_busy() or ActionPose.charge_amount(melee) > 0.0:
		passes = 0.0
	_walk.advance(delta, wants, actor.global_position, going, carried, aside,
			going.normalized().dot(-actor.global_basis.z), until, on, passes, -actor.global_basis.z)
	var up := (to_skeleton.basis * Vector3.UP).normalized()
	var turn := Basis(up, _walk.turned * share)
	var goals: Array[Transform3D] = []
	var knees: Array[Vector3] = []
	var soles: Array[Vector3] = []
	var toe_turns: Array[Basis] = []
	for i in 2:
		var step := _steps[i]
		step.at = _walk.at[i]
		step.through = -1.0
		var leg: Array[int] = limbs[i]
		if leg.size() != 3:
			return
		var foot := skeleton.get_bone_global_pose(leg[2])
		var toe := skeleton.get_bone_global_pose(toes[i])
		soles.append(toe.origin - foot.origin)
		toe_turns.append(toe.basis)
		# Which way the knee bows off its own leg, whatever way that leg goes.
		var from := skeleton.get_bone_global_pose(leg[0]).origin
		var line := (foot.origin - from).normalized()
		knees.append(turn * (skeleton.get_bone_global_pose(leg[1]).origin - from).slide(line).normalized())
		foot.origin += to_skeleton.basis * ((_walk.at[i] - wants[i] + Vector3.UP * _walk.lift[i]) * share)
		# Turned with the hips, on its ball.
		foot = Transform3D(turn * foot.basis, foot.origin + soles[i] - turn * soles[i])
		soles[i] = turn * soles[i]
		toe_turns[i] = turn * toe_turns[i]
		goals.append(foot)
	_carry_body(share)
	for i in 2:
		var leg: Array[int] = limbs[i]
		var foot := goals[i]
		var hip := skeleton.get_bone_global_pose(leg[0]).origin
		var ball := foot.origin + soles[i]
		var most: float = locomotion.call("_leg_length", leg) * leg_reach
		# Pushed off and still behind, a foot out of reach comes up after its
		# leg instead of trailing its toes through the ground.
		var out := (ball - hip).length()
		var can := most + soles[i].length() * 0.85
		if _walk.up[i] and out > can:
			ball = hip + (ball - hip) * can / out
			foot.origin = ball - soles[i]
		# A leg at its reach comes up on its ball, whichever way the foot is
		# from the body: a fighter's weight is on the balls of the feet.
		var side := up.cross(soles[i] - up * up.dot(soles[i])).normalized()
		var heel: float = locomotion.call("_heel_up", hip, ball, soles[i], side, most)
		# Passing, it pushes off: the heel comes up as the body goes on over it,
		# and down again on the way through the air, never in a frame.
		# (Along the foot itself: rolled sideways the ankle has no room.)
		var along := to_world.basis * soles[i]
		along.y = 0.0
		var behind := (actor.global_position - _walk.at[i]).dot(along.normalized())
		heel = maxf(heel, maxf(_walk.passing * push_heel * smoothstep(push_from.x, push_from.y, behind), _heels[i] - heel_down * delta))
		_heels[i] = heel
		if heel > 0.0:
			var roll := Basis(side, heel)
			foot = Transform3D(roll * foot.basis, ball - roll * soles[i])
		locomotion.call("_reach", leg, foot.origin, knees[i])
		foot.origin = skeleton.get_bone_global_pose(leg[2]).origin
		skeleton.set_bone_global_pose(leg[2], foot)
		# The toes stay flat under a raised heel, and point after it only once
		# they are clear of the ground.
		var flat := 1.0 - smoothstep(0.0, 1.0, _walk.lift[i] / toes_clear)
		if heel > 0.0 and flat > 0.0:
			var toe := skeleton.get_bone_global_pose(toes[i])
			toe.basis = Basis(toe.basis.get_rotation_quaternion().slerp(toe_turns[i].get_rotation_quaternion(), flat)) \
					* Basis.from_scale(toe.basis.get_scale())
			skeleton.set_bone_global_pose(toes[i], toe)


## The hips and the back over the steps (`FightSteps`), before the legs reach:
## how low they ride, the lean into the travel and the turn into it.
func _carry_body(share: float) -> void:
	var to_skeleton := skeleton.global_transform.affine_inverse()
	var up := (to_skeleton.basis * Vector3.UP).normalized()
	var turn := Basis(up, _walk.turned * share)
	var ahead := (to_skeleton.basis * actor.global_basis * Vector3.FORWARD).normalized()
	var hips := skeleton.get_bone_global_pose(_hips)
	# Going back it stays over its feet, never falling away from the foe.
	var tip := 0.0
	var across := Vector3.RIGHT
	if _walk.leaning.length_squared() > 0.000001:
		across = (to_skeleton.basis * _walk.leaning.cross(Vector3.UP)).normalized()
		tip = _walk.lean * _walk.leaning.length() * lerpf(0.3, 1.0, clampf(ahead.dot((to_skeleton.basis * _walk.leaning).normalized()) + 1.0, 0.0, 1.0))
	hips.basis = Basis(across, -tip * share) * turn * hips.basis
	hips.origin += to_skeleton.basis * Vector3.UP * _walk.height() * share
	skeleton.set_bone_global_pose(_hips, hips)
	# The back straightens over them, or every blow would be thrown low, and
	# turns back what the hips turned, so the chest stays on the foe.
	if _spine.has(-1):
		return
	# Each joint takes what the others leave it room for: a stance has most of
	# its own turn in one of them, and that one went past what a back does, so
	# `JointLimits` turned the chest away from its arms.
	var twists: Array[float] = []
	var mean := 0.0
	for bone in _spine:
		var bent := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion().inverse() * skeleton.get_bone_pose_rotation(bone)
		twists.append(wrapf(2.0 * atan2(bent.y, bent.w), -PI, PI))
		mean += twists[-1] / _spine.size()
	var even := smoothstep(0.0, spine_even, absf(_walk.turned)) * share
	for i in _spine.size():
		var pose := skeleton.get_bone_global_pose(_spine[i])
		var back := (mean - twists[i]) * even - _walk.turned * share / _spine.size()
		pose.basis = Basis(across, tip * share * 0.5 / _spine.size()) * Basis(up, back) * pose.basis
		skeleton.set_bone_global_pose(_spine[i], pose)


## How much of `ahead` (skeleton space) a step of `leg` lands in front: no
## further than it reaches with the foot flat. Further out the foot could
## only come down on tiptoe, and slapped flat as the body went over it.
func _landing(leg: Array[int], ahead: Vector3) -> Vector3:
	if leg.size() != 3 or ahead.length_squared() < 0.000001:
		return ahead
	var out := skeleton.get_bone_global_pose(leg[2]).origin - skeleton.get_bone_global_pose(leg[0]).origin
	var most: float = locomotion.call("_leg_length", leg) * leg_reach
	var room := most * most - out.length_squared()
	var along := out.dot(ahead) / ahead.length()
	if room <= 0.0:
		return Vector3.ZERO
	return ahead.limit_length(sqrt(along * along + room) - along)


## Lifts the foot whose turn it is to step after the body, if one is left
## behind where the stance has it (`wants`).
func _choose_step(wants: Array[Vector3], going: Vector3) -> void:
	var gaps: Array[Vector3] = [_steps[0].at - wants[0], _steps[1].at - wants[1]]
	for i in 2:
		if _steps[i].through < 0.0 and gaps[i].length() > step_most:
			_lift(i, gaps[i])
	if _steps[0].through >= 0.0 or _steps[1].through >= 0.0:
		return
	var from := step_from if going.length() > 0.3 else step_rest
	var way := going if going.length() > 0.3 else -(gaps[0] + gaps[1])
	# The foot already nearest the way it goes leads, so they never cross.
	var next := 0 if wants[0].dot(way) > wants[1].dot(way) else 1
	if gaps[next].length() < from or gaps[1 - next].length() > gaps[next].length() + 0.04:
		next = 1 - next
	if gaps[next].length() >= from:
		_lift(next, gaps[next])


func _lift(i: int, gap: Vector3) -> void:
	_steps[i].through = 0.0
	_steps[i].shown = _steps[i].at
	_steps[i].air = 0.0
	_steps[i].from = gap


## Both arms as the clip has them, just before the weapon arm reaches: the
## reach then takes the clip's wrists and elbows (`WeaponArm.clip_reach`),
## so the arms are still kept out of the trunk and its armor and never lock
## out straight (`WeaponArm._keep_clear`, `_soft_reach`), as every other
## pose is.
func _lay_arms() -> void:
	if _lay([2, 3]) and arm != null:
		# On the move the gait has the hips and legs, so the arms are aimed
		# at the clip's own wrists and elbows (`reach_places`).
		var moving := 1.0 - smoothstep(0.0, 1.0, legs)
		if moving <= 0.0:
			_places_shown = []
		arm.clip_reach(smoothstep(0.0, 1.0, weight), reach_places() if moving > 0.0 else [], moving)


## The clip's wrists and elbows on the frame shown, where the whole clip
## (its hips and legs too) puts them, in the skeleton's space: [weapon
## wrist, elbow, off wrist, elbow], or [] when the clip has no track.
func reach_places() -> Array:
	_carriers = [Vector3.ZERO, Vector3.ZERO]
	if _hips >= 0:
		_carriers[0].y = skeleton.get_bone_global_pose(_hips).origin.y
	for bone: int in _shoulders:
		if bone >= 0:
			_carriers[1] += skeleton.get_bone_global_pose(bone).origin * 0.5
	var out := _places_of(clip, frame)
	if _blend < 1.0 and _places_left.size() == out.size():
		for i in out.size():
			out[i] += (_places_left[i] as Vector3) * (1.0 - smoothstep(0.0, 1.0, _blend))
	_places_shown = out
	return out


## `reach_places` of any clip and frame, before what is left of the last one.
func _places_of(clip_name: String, on: float) -> Array:
	var track: Array = _reach.get(clip_name, [])
	if track.is_empty():
		return []
	var at := clampf(on, 0.0, float(track.size() - 1))
	var a: Array = track[int(floor(at))]
	var b: Array = track[mini(int(floor(at)) + 1, track.size() - 1)]
	var t: float = at - floor(at)
	var out := []
	# Carried up and down with the hips as the gait has them (a stride's
	# bounce), measured against where the clip has its own.
	var carry := Vector3.ZERO
	if a.size() >= 21 and _shoulders[0] >= 0 and _shoulders[1] >= 0 and SETS.get(_set, {}).get("steps", false):
		# Both fists go with the shoulders they are thrown from, lean and
		# all: left behind where the clip stood, the shoulders ran up on
		# them, a punch at a run stopped half bent and the elbows winged.
		carry = _carriers[1]
		for i in [15, 18]:
			carry -= Vector3(a[i], a[i + 1], a[i + 2]).lerp(Vector3(b[i], b[i + 1], b[i + 2]), t) * 0.5
	elif a.size() >= 15 and _hips >= 0:
		carry.y = _carriers[0].y - lerpf(float(a[13]), float(b[13]), t)
	for i in 4:
		var pa := Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
		var pb := Vector3(b[i * 3], b[i * 3 + 1], b[i * 3 + 2])
		out.append(pa.lerp(pb, t) + carry)
	return out


func _reach_off() -> void:
	if weight > 0.0 and clip != "" and arm != null:
		arm.clip_reach_off(smoothstep(0.0, 1.0, weight))


## Once the arms have reached: the wrists turned as the clip has them, the
## fingers its own, and the weapon back in the hand (`WeaponArm.clip_hands`).
func _lay_hands() -> void:
	if weight > 0.0 and clip != "" and arm != null:
		arm.clip_hands(smoothstep(0.0, 1.0, weight))
		_lay([3])
		arm.hold_weapon()


## Lays the clip's `parts` (0 the trunk, 1 the legs, 2 the arms, 3 the
## fingers) over the body; false when no clip has it.
func _lay(parts: Array) -> bool:
	if weight <= 0.0 or clip == "" or not _tracks.has(clip):
		return false
	var anim: Animation = _anims[clip]
	var time := clampf(frame / _fps, 0.0, anim.length)
	var w := smoothstep(0.0, 1.0, weight)
	var left := 1.0 - smoothstep(0.0, 1.0, _blend)
	for entry: Array in _tracks[clip]:
		var part: int = entry[3]
		if part not in parts:
			continue
		var amount := smoothstep(0.0, 1.0, legs) if part == 1 else w
		if amount <= 0.0:
			continue
		var bone: int = entry[0]
		if entry[2] == Animation.TYPE_ROTATION_3D:
			var q := anim.rotation_track_interpolate(entry[1], time)
			if left > 0.0 and _left.has(bone):
				q = q.slerp(_left[bone][1], left) if _left_whole else Quaternion.IDENTITY.slerp(_left[bone][1], left) * q
			_keep(bone, 1, q)
			skeleton.set_bone_pose_rotation(bone, _toward(bone, skeleton.get_bone_pose_rotation(bone), q, minf(amount, 1.0)))
		else:
			var p := anim.position_track_interpolate(entry[1], time)
			if left > 0.0 and _left.has(bone):
				p = p.lerp(_left[bone][0], left) if _left_whole else p + (_left[bone][0] as Vector3) * left
			_keep(bone, 0, p)
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(p, minf(amount, 1.0)))
	return true


## `from` turned `amount` of the way to `to`, going round the way it went
## last frame: a windup's arm moves so far while the clip is still coming in
## that the short way round can change sides, which threw the arm across.
func _toward(bone: int, from: Quaternion, to: Quaternion, amount: float) -> Quaternion:
	if amount >= 1.0:
		_way.erase(bone)
		return to
	var turn := from.inverse() * to
	if turn.w < 0.0:
		turn = -turn
	var last: Quaternion = _way.get(bone, turn)
	if last.dot(turn) < 0.0 and turn.w < 0.5:
		turn = -turn
	_way[bone] = turn
	var half := acos(clampf(turn.w, -1.0, 1.0))
	if half < 0.0005:
		return to
	var axis := Vector3(turn.x, turn.y, turn.z)
	if axis.length_squared() < 1e-9:
		return from.slerp(to, amount)
	return (from * Quaternion(axis.normalized(), half * 2.0 * amount)).normalized()


func _keep(bone: int, part: int, value: Variant) -> void:
	if not _shown.has(bone):
		_shown[bone] = [Vector3.ZERO, Quaternion.IDENTITY]
	_shown[bone][part] = value
