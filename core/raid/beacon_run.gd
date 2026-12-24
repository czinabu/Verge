extends RefCounted
## Beacon runs (DESIGN.md "Frostline", "The beacon run"): at a warm beacon a
## player either goes home or pushes on. Pushing on starts a leg to any beacon
## further up: the cold bites harder and enemies hit harder, that player
## alone, until they have done the leg's work (kills and caches, counted from
## when they pushed on) and stand at the next beacon, which pays a parcel of
## parts kept for them. Each leg is worth more than the last. The legs, their
## weight and their pay are the world's (`WorldDef.run_legs`); the order is
## the map's ("beacon" markers' meta "run", 1 for the first).
##
## Only the authority runs it (`tick`, `use`). What the player sees travels in
## their life's counters (`Actor.tally`: `AT`, `LEG`, `WORK`, `DEPTH`), which
## the server already sends their owner, so a client's prompts and watch line
## read the same numbers.
##
## Load with `const BeaconRun := preload("res://core/raid/beacon_run.gd")`.

## The counters in `Actor.tally`: the furthest beacon reached or pushed on
## from, the leg under way (0 for none), its work done so far, and how many
## legs this life has finished.
const AT := "run:at"
const LEG := "run:leg"
const WORK := "run:work"
const DEPTH := "run:depth"
## The most legs a saved record may claim.
const MOST := 99
const TICK := 0.25
## The switch round a beacon's mast: a little proud of its foot, so looking
## at the mast finds it. Only the eyes meet it, never a body.
const SWITCH := Vector3(1.9, 3.0, 1.9)
## How far from its beacon a parcel is set down.
const PARCEL_OUT := 3.0
## What its prompt lies on: the mast and its control box, not the whole foot.
const FACE := AABB(Vector3(-0.45, 0.6, -0.45), Vector3(0.9, 1.4, 0.9))

## Untyped: the raid preloads this file.
var raid: Node
## Player state -> {"base" (their work count when they pushed on), "told",
## "parcels"}.
var _runs := {}
var _in := 0.0


## A switch on every beacon with one after it, on every machine, so a client
## sees its prompt; only the authority acts on a use.
func build(p_raid: Node) -> void:
	raid = p_raid
	_runs.clear()
	if raid.world.run_legs.is_empty():
		return
	for marker: Node3D in raid.beacons:
		if not _leads_on(marker):
			continue
		var switch := Switch.new()
		switch.name = "RunSwitch"
		switch.run = self
		switch.beacon = marker
		marker.add_child(switch)


static func order(marker: Node) -> int:
	return int(marker.get_meta("run", 0))


func _leads_on(marker: Node3D) -> bool:
	return order(marker) > 0 and raid.beacons.any(func(other: Node3D) -> bool: return order(other) > order(marker))


static func _of(actor: Actor, key: String) -> int:
	return int(actor.tally.get(key, 0)) if actor != null else 0


## The leg `actor` is on (1 for the first), or 0.
static func leg_of(actor: Actor) -> int:
	return _of(actor, LEG)


func _leg(number: int) -> Dictionary:
	var legs: Array = raid.world.run_legs
	return legs[clampi(number, 1, legs.size()) - 1]


## How many times faster the cold takes `actor`'s heat.
func cold_of(actor: Actor) -> float:
	return float(_leg(leg_of(actor)).cold) if leg_of(actor) > 0 and not raid.world.run_legs.is_empty() else 1.0


## What `beacon` offers `actor`: "push", "stop" (call the leg off where it
## started), or "" for nothing.
func offer(beacon: Node3D, actor: Actor) -> String:
	if actor == null or actor.is_dead:
		return ""
	var here := order(beacon)
	if leg_of(actor) > 0:
		return "stop" if here == _of(actor, AT) else ""
	if here < _of(actor, AT) or _of(actor, DEPTH) >= raid.world.run_legs.size() or not _leads_on(beacon):
		return ""
	return "push"


## What the beacon says to the player looking at it.
func prompt(beacon: Node3D, actor: Actor) -> String:
	match offer(beacon, actor):
		"push":
			return "[F] Push on · leg %d, harder and richer" % (_of(actor, DEPTH) + 1)
		"stop":
			return "[F] Call the run off · %s" % progress(actor)
	if leg_of(actor) > 0:
		return "Your run · %s" % progress(actor) if order(beacon) > _of(actor, AT) else "Your run goes on up from here"
	return str(beacon.get_meta("name", "Beacon"))


## "2/3 done", or where to go once the work is.
func progress(actor: Actor) -> String:
	var need := int(_leg(leg_of(actor)).work)
	var done := mini(_of(actor, WORK), need)
	return "reach the next beacon" if done >= need else "%d/%d kills or caches" % [done, need]


## The watch's words for it, or "".
func line(actor: Actor) -> String:
	if raid == null or raid.world.run_legs.is_empty() or leg_of(actor) == 0:
		return ""
	return "leg %d, %s" % [leg_of(actor), progress(actor)]


## Authority: `actor` used the switch at `beacon`.
func use(beacon: Node3D, actor: Actor) -> void:
	var state: Object = raid.state_for(actor)
	if raid.mode == raid.Mode.CLIENT or state == null or state.finished or raid.beacon_at(actor.global_position) != beacon:
		return
	match offer(beacon, actor):
		"push":
			var run := _run_of(state)
			run.base = _work_of(state)
			run.told = null
			var number := _of(actor, DEPTH) + 1
			_show(state, {AT: order(beacon), LEG: number, WORK: 0})
			_weigh(actor)
			actor.notice.emit("Colder, and enemies hit harder, until %d kills or caches and the next beacon up. Better parts wait there" % int(_leg(number).work))
		"stop":
			_show(state, {LEG: 0, WORK: 0})
			_weigh(actor)
			actor.notice.emit("Run called off")


func tick(delta: float) -> void:
	if raid.world.run_legs.is_empty():
		return
	_in -= delta
	if _in > 0.0:
		return
	_in = TICK
	for state: Object in _runs.keys():
		if state.finished:
			_forget(state)
			continue
		var actor: Variant = state.actor
		if not is_instance_valid(actor) or actor.is_dead or leg_of(actor) == 0:
			continue
		_follow(state, actor)


func _follow(state: Object, actor: Actor) -> void:
	var run: Dictionary = _runs[state]
	var need := int(_leg(leg_of(actor)).work)
	var done := mini(_work_of(state) - int(run.base), need)
	if done != _of(actor, WORK):
		_show(state, {WORK: done})
		actor.notice.emit("Run: %s" % progress(actor))
	var beacon: Node3D = raid.beacon_at(actor.global_position)
	if beacon == null or order(beacon) <= _of(actor, AT):
		run.told = null
		return
	if done < need:
		if run.told != beacon:
			run.told = beacon
			actor.notice.emit("The beacon wants more first: %s" % progress(actor))
		return
	var number := leg_of(actor)
	_show(state, {AT: order(beacon), LEG: 0, WORK: 0, DEPTH: number})
	_weigh(actor)
	raid.count_run_leg(state)
	_pay(state, actor, beacon, number)
	actor.notice.emit("Leg %d done: your parcel is by the beacon. Go home here, or push on" % number
			if offer(beacon, actor) == "push" else "Leg %d done: your parcel is by the beacon" % number)


## The leg's parts, in a box by the beacon only they may open.
func _pay(state: Object, actor: Actor, beacon: Node3D, number: int) -> void:
	var out := actor.global_position - beacon.global_position
	out.y = 0.0
	out = out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	# On the player's side of the mast, from above the snow.
	var at: Vector3 = raid.drop_spot_at(beacon.global_position + out * PARCEL_OUT + Vector3.UP * 1.5)
	var parcel: LootContainer = raid.spawn_container((_leg(number).pay as Array).duplicate(), false,
			"%s's parcel" % actor.display_name, at)
	parcel.reserved = state.owner
	parcel.reserved_name = actor.display_name
	(_runs[state].parcels as Array).append(parcel)


## How hard enemies hit someone on a leg (`Actor.enemy_harm`).
func _weigh(actor: Actor) -> void:
	actor.enemy_harm = float(_leg(leg_of(actor)).harm) if leg_of(actor) > 0 else 1.0


func _run_of(state: Object) -> Dictionary:
	if not _runs.has(state):
		_runs[state] = {"base": 0, "told": null, "parcels": []}
	return _runs[state]


## A life is over: what it left unopened goes with it.
func _forget(state: Object) -> void:
	for parcel: Variant in _runs[state].parcels:
		if is_instance_valid(parcel):
			parcel.queue_free()
	_runs.erase(state)


## Kills and caches this life, as its counters have them.
static func _work_of(state: Object) -> int:
	var out := int(state.tally.get("kills", 0))
	for stat: String in state.tally:
		if stat.begins_with("cache:"):
			out += int(state.tally[stat])
	return out


func _show(state: Object, counts: Dictionary) -> void:
	state.tally.merge(counts, true)
	state.actor.tally = state.tally.duplicate()
	raid.tally_changed.emit(state.actor)


# --- The account ------------------------------------------------------------

## A record made safe: a whole number of legs.
static func clean(saved: Variant) -> int:
	return clampi(int(saved), 0, MOST) if typeof(saved) in [TYPE_INT, TYPE_FLOAT] else 0


## Settles a finished life, on the server and in the solo profile alike: only
## a run brought home counts. Returns {"deepest" (the record now), "items"
## (the world's paint for a whole run, once: nothing if `owned` has it)}.
static func settle(deepest: int, result: Dictionary, owned: Array = []) -> Dictionary:
	var out := {"deepest": deepest, "items": []}
	var tally: Variant = result.get("tally", {})
	if str(result.get("outcome", "")) != "left" or typeof(tally) != TYPE_DICTIONARY:
		return out
	out.deepest = maxi(deepest, clean(tally.get(DEPTH, 0)))
	var paint := str(result.get("run_paint", ""))
	if paint != "" and ItemDB.has_item(paint) and paint not in owned:
		out.items.append(paint)
	return out


## The records board's words for it, or "" before the first.
static func record_text(deepest: int) -> String:
	return "   Deepest beacon run %d %s" % [deepest, "leg" if deepest == 1 else "legs"] if deepest > 0 else ""


class Switch:
	extends Interactable
	## Round a beacon's mast: go on from here.

	var run: RefCounted
	var beacon: Node3D

	func _ready() -> void:
		var box := BoxShape3D.new()
		box.size = SWITCH
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position.y = SWITCH.y * 0.5
		add_child(shape)

	func prompt_box() -> AABB:
		return FACE

	func get_prompt() -> String:
		return run.prompt(beacon, run.raid.player)

	func interact(actor: Actor) -> void:
		run.use(beacon, actor)
