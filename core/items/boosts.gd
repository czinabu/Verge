class_name Boosts
extends RefCounted
## Carried boosts (`docs/systems/boosts.md`): what a body has taken from its
## pack that lasts a while. Two kinds, each picked by an item's tag and tuned
## by its stats, so a new warmer or drink is data in `ItemDB`:
##
## - Warmth, for a world that chills (`WorldDef.cold`). A "warmer" (a hand
##   warmer) keeps out `insulation` of the cold for `boost_time`; up to
##   `MAX_WARMERS` burn at once, together no more than `WARMERS_CAP`, and one
##   more refreshes the one nearest out. A "warm_drink" gives back `body_heat`
##   at once, keeps out `insulation` for `boost_time` and stops the cold
##   draining for its first `cold_guard` seconds; another one refreshes it,
##   never stacks. Whatever the frame and the boosts add up to, no more than
##   `INSULATION_CAP` of the cold is kept out (`Raid.insulation_of`), so a
##   storm on the glacier still bites.
## - A "stim" (a stamina drink): `stamina` back at once, regen `regen` faster
##   and every stamina cost `stamina_cost` cheaper for `boost_time`. Another
##   before it runs out restarts it and stacks a dose: when it does run out,
##   regen is `crash_regen` slower for `crash_time` a stacked dose (the
##   crash). A dose taken in a crash counts as stacked too.
##
## Only the authority starts a boost (`take`, from `Actor` when a use ends);
## every machine counts the timers down (`tick`, from the actor's own
## timers). The owner's game is sent them whenever they change
## (`NetSession._boosts`, `pack`), and everyone else only what shows on the
## body (`state_bits`, `ActorCommand.STATE_WARMED` and the rest).

const MAX_WARMERS := 2
const WARMERS_CAP := 0.25
const INSULATION_CAP := 0.85
## The tags that make an item a boost to use from the watch's pack list.
const TAGS := ["warmer", "warm_drink", "stim"]

## Seconds left on each warmer burning (at most `MAX_WARMERS`), and the
## share of the cold each keeps out.
var warmers: Array[float] = []
var warmer_insulation: Array[float] = []
## The warming drink: seconds left, the share it keeps out, and seconds
## left of its guard (the cold drains nothing).
var drink_left := 0.0
var drink_insulation := 0.0
var guard_left := 0.0
## The stim: seconds left, its regen and cost shares, the doses stacked on
## it, and what each stacked dose will cost in the crash.
var stim_left := 0.0
var stim_regen := 0.0
var stim_cost := 0.0
var stim_doses := 0
var crash_per_dose := 0.0
var crash_share := 0.0
## The crash: seconds left, and how much slower regen is meanwhile.
var crash_left := 0.0
var crash_regen := 0.0
## Each warmer's and the drink's full span, and the stim's, for the watch's
## draining arc (`warm_share`, `stim_share`).
var warm_span := 1.0
var stim_span := 1.0
## Raised on every change the authority makes, so `NetSession` sends the
## owner the timers only then.
var serial := 0


## True if `id` is a boost the watch's pack list uses (`Raid.use_item`).
static func usable(id: String) -> bool:
	for tag: String in TAGS:
		if ItemDB.has_tag(id, tag):
			return true
	return false


## True if `id` warms (a warmer or a warming drink, or a heal with warmth).
static func warms(id: String) -> bool:
	return ItemDB.has_tag(id, "warmer") or ItemDB.has_tag(id, "warm_drink")


## Seconds it takes to use `id`, or `fallback` if it does not say.
static func use_time(id: String, fallback: float) -> float:
	return float(ItemDB.item_stats(id).get("use_time", fallback))


## One short line for each thing `id` does, for its card (`ItemCard`).
static func describe(id: String) -> Array[String]:
	var out: Array[String] = []
	var stats := ItemDB.item_stats(id)
	var time := float(stats.get("boost_time", 0.0))
	if ItemDB.has_tag(id, "warmer") or ItemDB.has_tag(id, "warm_drink"):
		if float(stats.get("body_heat", 0.0)) > 0.0:
			out.append("Warms you by %d" % int(stats.get("body_heat", 0.0)))
		if float(stats.get("insulation", 0.0)) > 0.0 and time > 0.0:
			out.append("Keeps out %d%% of the cold for %s" % [roundi(float(stats.insulation) * 100.0), _span(time)])
		if float(stats.get("cold_guard", 0.0)) > 0.0:
			out.append("No cold drain for %d s" % int(stats.cold_guard))
	if ItemDB.has_tag(id, "stim"):
		if float(stats.get("stamina", 0.0)) > 0.0:
			out.append("Stamina +%d" % int(stats.stamina))
		if time > 0.0:
			out.append("Regen +%d%%, stamina costs -%d%% for %s" % [roundi(float(stats.get("regen", 0.0)) * 100.0),
					roundi(float(stats.get("stamina_cost", 0.0)) * 100.0), _span(time)])
		out.append("Another before it ends: a crash after")
	return out


static func _span(seconds: float) -> String:
	return "%d min" % roundi(seconds / 60.0) if seconds >= 120.0 else "%d s" % roundi(seconds)


## Starts what `id` does on `actor`. Authority only (`Actor`, when a use
## ends). Returns false if it is not a boost.
func take(id: String, actor: Actor) -> bool:
	var stats := ItemDB.item_stats(id)
	var took := false
	var time := float(stats.get("boost_time", 0.0))
	if ItemDB.has_tag(id, "warmer") and time > 0.0:
		var share := float(stats.get("insulation", 0.0))
		if warmers.size() < MAX_WARMERS:
			warmers.append(time)
			warmer_insulation.append(share)
		else:
			# All burning: the one nearest out is swapped for the fresh one.
			var low := 0
			for k in warmers.size():
				if warmers[k] < warmers[low]:
					low = k
			warmers[low] = time
			warmer_insulation[low] = share
		warm_span = time
		took = true
	if ItemDB.has_tag(id, "warm_drink"):
		actor.body_heat = minf(actor.max_body_heat, actor.body_heat + float(stats.get("body_heat", 0.0)))
		if time > 0.0:
			drink_left = time
			drink_insulation = float(stats.get("insulation", 0.0))
			warm_span = time
		guard_left = maxf(guard_left, float(stats.get("cold_guard", 0.0)))
		took = true
	if ItemDB.has_tag(id, "stim"):
		actor.stamina = minf(actor.max_stamina, actor.stamina + float(stats.get("stamina", 0.0)))
		if stim_left > 0.0 or crash_left > 0.0:
			stim_doses += 1
		if time > 0.0:
			stim_left = time
			stim_span = time
			stim_regen = float(stats.get("regen", 0.0))
			stim_cost = float(stats.get("stamina_cost", 0.0))
			crash_per_dose = float(stats.get("crash_time", 0.0))
			crash_share = float(stats.get("crash_regen", 0.0))
		took = true
	if took:
		serial += 1
	return took


## Counts every timer down by `delta`. Every machine, every tick the actor
## steps. A stim running out with doses stacked starts the crash.
func tick(delta: float) -> void:
	for k in range(warmers.size() - 1, -1, -1):
		warmers[k] -= delta
		if warmers[k] <= 0.0:
			warmers.remove_at(k)
			warmer_insulation.remove_at(k)
	drink_left = maxf(0.0, drink_left - delta)
	guard_left = maxf(0.0, guard_left - delta)
	crash_left = maxf(0.0, crash_left - delta)
	if stim_left > 0.0:
		stim_left -= delta
		if stim_left <= 0.0:
			stim_left = 0.0
			if stim_doses > 0:
				crash_left = crash_per_dose * stim_doses
				crash_regen = crash_share
			stim_doses = 0


## The share of the cold the boosts keep out, before the frame's
## (`Raid.insulation_of` adds them and caps the sum).
func insulation() -> float:
	var from_warmers := 0.0
	for share in warmer_insulation:
		from_warmers += share
	return minf(from_warmers, WARMERS_CAP) + (drink_insulation if drink_left > 0.0 else 0.0)


## True while a warming drink stops the cold draining.
func guarded() -> bool:
	return guard_left > 0.0


## Stamina regen times this (`Actor._simulate_timers`).
func regen_mult() -> float:
	return (1.0 + (stim_regen if stim_left > 0.0 else 0.0)) * (1.0 - (crash_regen if crash_left > 0.0 else 0.0))


## Every stamina cost times this (`Actor.spend_stamina`).
func cost_mult() -> float:
	return 1.0 - (stim_cost if stim_left > 0.0 else 0.0)


func warm() -> bool:
	return not warmers.is_empty() or drink_left > 0.0


## How much of the longest warmth is left, 0 to 1, for the watch's arc.
func warm_share() -> float:
	var most := drink_left
	for left in warmers:
		most = maxf(most, left)
	return clampf(most / maxf(warm_span, 0.01), 0.0, 1.0)


func stim_share() -> float:
	return clampf(stim_left / maxf(stim_span, 0.01), 0.0, 1.0)


func crashing() -> bool:
	return crash_left > 0.0


## Every timer gone (a new life, `Actor` dying).
func clear() -> void:
	warmers.clear()
	warmer_insulation.clear()
	drink_left = 0.0
	guard_left = 0.0
	stim_left = 0.0
	stim_doses = 0
	crash_left = 0.0
	serial += 1


## What shows on the body, for everyone (`NetSession._state_entry`).
func state_bits() -> int:
	return (ActorCommand.STATE_WARMED if warm() else 0) \
			| (ActorCommand.STATE_STEAMING if guarded() else 0) \
			| (ActorCommand.STATE_STIMMED if stim_left > 0.0 else 0) \
			| (ActorCommand.STATE_CRASHED if crashing() else 0)


## Everything, for the owner's game (`NetSession._boosts`).
func pack() -> Array:
	return [warmers.duplicate(), warmer_insulation.duplicate(), drink_left, drink_insulation, guard_left,
			stim_left, stim_regen, stim_cost, stim_doses, crash_per_dose, crash_share, crash_left, crash_regen,
			warm_span, stim_span]


## Takes `pack` output from the server. The numbers are clamped: they came
## over the wire.
func unpack(data: Array) -> void:
	if data.size() != 15 or typeof(data[0]) != TYPE_ARRAY or typeof(data[1]) != TYPE_ARRAY:
		return
	warmers.clear()
	warmer_insulation.clear()
	for k in mini(mini((data[0] as Array).size(), (data[1] as Array).size()), MAX_WARMERS):
		warmers.append(clampf(_num(data[0][k]), 0.0, 3600.0))
		warmer_insulation.append(clampf(_num(data[1][k]), 0.0, 1.0))
	drink_left = clampf(_num(data[2]), 0.0, 3600.0)
	drink_insulation = clampf(_num(data[3]), 0.0, 1.0)
	guard_left = clampf(_num(data[4]), 0.0, 3600.0)
	stim_left = clampf(_num(data[5]), 0.0, 3600.0)
	stim_regen = clampf(_num(data[6]), 0.0, 4.0)
	stim_cost = clampf(_num(data[7]), 0.0, 1.0)
	stim_doses = clampi(int(_num(data[8])), 0, 99)
	crash_per_dose = clampf(_num(data[9]), 0.0, 600.0)
	crash_share = clampf(_num(data[10]), 0.0, 1.0)
	crash_left = clampf(_num(data[11]), 0.0, 3600.0)
	crash_regen = clampf(_num(data[12]), 0.0, 1.0)
	warm_span = clampf(_num(data[13]), 0.01, 3600.0)
	stim_span = clampf(_num(data[14]), 0.01, 3600.0)


## What shows on someone else's body, from their state (`state_bits`).
## Only the look follows: their numbers stay on the server.
func show_bits(bits: int) -> void:
	shown_warm = bits & ActorCommand.STATE_WARMED != 0
	shown_steam = bits & ActorCommand.STATE_STEAMING != 0
	shown_stim = bits & ActorCommand.STATE_STIMMED != 0
	shown_crash = bits & ActorCommand.STATE_CRASHED != 0
	has_shown = true


## Someone else's look, from their state (`show_bits`); `has_shown` once one
## arrived. The body's effects read `looks_*`, which pick these or the
## timers.
var shown_warm := false
var shown_steam := false
var shown_stim := false
var shown_crash := false
var has_shown := false


func looks_warm() -> bool:
	return shown_warm if has_shown else warm()


func looks_steaming() -> bool:
	return shown_steam if has_shown else guarded()


func looks_stimmed() -> bool:
	return shown_stim if has_shown else stim_left > 0.0


func looks_crashed() -> bool:
	return shown_crash if has_shown else crashing()


static func _num(value: Variant) -> float:
	if typeof(value) in [TYPE_FLOAT, TYPE_INT]:
		var number := float(value)
		return number if is_finite(number) else 0.0
	return 0.0
