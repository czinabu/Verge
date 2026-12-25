extends RefCounted
## When things happen in a reload: the one timetable that the hand
## (`ReloadMotion`), the gun's moving parts (`GunAction`) and the reload's
## sounds (`Gun.reload_step`) all read, so what is heard is what the hand is
## seen doing. Shares of the reload (0 to 1), so a quicker reload keeps the
## same order. It never changes how long a reload takes or what it loads.
##
## The keys are [share of the reload, spot]: "fore" the fore end, "mag" the
## magazine's base seated, "out" that pulled out, "pouch" the chest pouch,
## "under" the new magazine lined up below the well, "charge" the charging
## handle and "racked" that pulled back; a shotgun's shells go to "gate"
## (under the loading port) and "gated" (pushed in), and the hand is back on
## its fore end to pump it. A reload with rounds still in keeps its time for the
## hand to come back; one from empty spends it working the action.

const TACTICAL := [[0.0, "fore"], [0.13, "mag"], [0.24, "out"], [0.42, "pouch"], [0.48, "pouch"],
		[0.62, "under"], [0.72, "mag"], [0.76, "mag"], [0.92, "fore"], [1.0, "fore"]]
const EMPTY := [[0.0, "fore"], [0.1, "mag"], [0.19, "out"], [0.34, "pouch"], [0.39, "pouch"],
		[0.51, "under"], [0.6, "mag"], [0.63, "mag"], [0.72, "charge"], [0.78, "racked"],
		[0.8, "racked"], [0.92, "fore"], [1.0, "fore"]]
## When the old magazine is let go of, and when the new one is in the hand
## and seated.
const DROP_AT := {"tactical": 0.26, "empty": 0.2}
const TAKE_AT := {"tactical": 0.42, "empty": 0.34}
const SEAT_AT := {"tactical": 0.72, "empty": 0.6}
## The action worked by hand after an empty reload: drawn back from the
## first to the second, held to the third and home by the fourth.
const RACK := [0.72, 0.78, 0.8, 0.824]
## A shotgun's shells: the first trip to the pouch starts here, the last
## shell is in by here, and no trip takes longer than this share.
const FEED_FROM := 0.05
const FED_BY := {"tactical": 0.86, "empty": 0.68}
const LONGEST_TRIP := 0.45
## A gun looked over (`ActionPose.LOOKS`): the off hand draws the magazine
## out, holds it up to the eyes ("look") and seats it, then
## eases the action back and home, not far enough to throw the round. Shares of the check,
## not of a reload. A gun with no magazine to draw keeps the hand on its fore end.
const CHECK := [[0.0, "fore"], [0.12, "mag"], [0.2, "out"], [0.32, "look"], [0.46, "look"], [0.57, "out"],
		[0.64, "mag"], [0.66, "mag"], [0.76, "charge"], [0.82, "racked"], [0.88, "racked"], [0.98, "fore"], [1.0, "fore"]]
const CHECK_HELD := [[0.0, "fore"], [1.0, "fore"]]
const CHECK_RACK := [0.76, 0.82, 0.88, 0.905]
const CHECK_RACK_SHARE := 0.6
const CHECK_MAG := [0.12, 0.64]
## Shells brought in one hand, and the most trips a reload has time for.
const HANDFUL := 2
const MOST_TRIPS := 3
## A revolver's cylinder: open by the first pair, shut by the second (after
## the rounds are seated).
const CYLINDER_OPENS := 0.05
const CYLINDER_SHUTS := [0.03, 0.08]
## Which set of sounds and which hand work a gun has, by its `Gun.fx`. A gun
## not named reloads like a rifle.
const KINDS := {"rifle": "rifle", "smg": "smg", "pistol": "pistol", "marksman": "marksman",
		"shotgun": "shotgun", "hand_cannon": "revolver", "launcher": "heavy", "mortar": "heavy",
		"rail": "heavy", "pulse": "heavy", "cell": "cell", "flak": "heavy"}


static func kind_of(fx: String) -> String:
	return str(KINDS.get(fx, "rifle"))


static func mood(empty: bool) -> String:
	return "empty" if empty else "tactical"


## The shells' trips: [[from, to, shells], ...], shares of the reload.
static func trips(rounds: int, empty: bool) -> Array:
	var count := clampi(ceili(float(rounds) / HANDFUL), 1, MOST_TRIPS)
	var by := float(FED_BY[mood(empty)])
	var each := minf((by - FEED_FROM) / count, LONGEST_TRIP)
	var out := []
	for i in count:
		var from := by - each * (count - i)
		out.append([from, from + each, clampi(rounds - i * HANDFUL, 1, HANDFUL)])
	return out


## The hand's keys through a reload of `rounds` rounds.
static func keys(kind: String, empty: bool, rounds: int) -> Array:
	if kind != "shotgun":
		return EMPTY if empty else TACTICAL
	var out := [[0.0, "fore"]]
	for trip: Array in trips(rounds, empty):
		var from: float = trip[0]
		var each: float = float(trip[1]) - from
		if out.size() == 1:
			out.append([from, "fore"])
		out.append_array([[from + each * 0.4, "pouch"], [from + each * 0.48, "pouch"],
				[from + each * 0.78, "gate"], [from + each, "gated"]])
	if empty:
		out.append([RACK[0], "fore"])
	out.append([0.94, "fore"])
	out.append([1.0, "fore"])
	return out


## What is heard and when: [[share, step], ...]. "out" the old magazine
## leaving (or the cylinder swinging out), "in" the fresh one seating,
## "shell" one shell pushed into the tube, "shut" a cylinder closing, "back"
## and "home" the action drawn and let go (a revolver's hammer only cocks).
static func steps(kind: String, empty: bool, rounds: int) -> Array:
	var out := []
	if kind == "shotgun":
		for trip: Array in trips(rounds, empty):
			var from: float = trip[0]
			var each: float = float(trip[1]) - from
			if int(trip[2]) > 1:
				out.append([from + each * 0.8, "shell"])
			out.append([from + each * 0.97, "shell"])
	else:
		out.append([0.13 if not empty else 0.1, "out"])
		out.append([float(SEAT_AT[mood(empty)]) - 0.01, "in"])
		if kind == "revolver":
			out.append([float(SEAT_AT[mood(empty)]) + float(CYLINDER_SHUTS[1]) - 0.01, "shut"])
	if empty:
		out.append([float(RACK[0]) + 0.02, "back"])
		if kind != "revolver":
			out.append([float(RACK[2]) + 0.01, "home"])
	return out


## What is heard of a check and when, like `steps`.
static func check_steps(kind: String) -> Array:
	match kind:
		"revolver":
			return [[CHECK_MAG[0], "out"], [CHECK_MAG[1] + 0.05, "shut"]]
		"shotgun":
			return [[CHECK_RACK[0] + 0.02, "back"], [CHECK_RACK[2] + 0.01, "home"]]
	return [[CHECK_MAG[0] + 0.02, "out"], [CHECK_MAG[1] - 0.01, "in"],
			[CHECK_RACK[0] + 0.02, "back"], [CHECK_RACK[2] + 0.01, "home"]]


## How far back the action is, `t` through a check (0 to 1).
static func check_rack(t: float) -> float:
	return CHECK_RACK_SHARE * smoothstep(CHECK_RACK[0], CHECK_RACK[1], t) * (1.0 - smoothstep(CHECK_RACK[2], CHECK_RACK[3], t))


## How far a revolver's cylinder is out, `t` through a check (0 to 1).
static func check_cylinder(t: float) -> float:
	return smoothstep(CHECK_MAG[0], CHECK_MAG[0] + 0.1, t) * (1.0 - smoothstep(CHECK_MAG[1], CHECK_MAG[1] + 0.08, t))


## How far back the hand has the action at `t` (0 to 1).
static func rack(empty: bool, t: float) -> float:
	if not empty or t < RACK[0] or t >= RACK[3]:
		return 0.0
	if t < RACK[1]:
		return smoothstep(RACK[0], RACK[1], t)
	return 1.0 - smoothstep(RACK[2], RACK[3], t)


## How far a revolver's cylinder is swung out at `t` (0 to 1).
static func cylinder(empty: bool, t: float) -> float:
	if t < 0.0:
		return 0.0
	var open: float = (EMPTY if empty else TACTICAL)[1][0]
	var seat := float(SEAT_AT[mood(empty)])
	return smoothstep(open - CYLINDER_OPENS * 0.5, open + CYLINDER_OPENS, t) \
			* (1.0 - smoothstep(seat + CYLINDER_SHUTS[0], seat + CYLINDER_SHUTS[1], t))
