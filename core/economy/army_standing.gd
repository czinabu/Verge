extends RefCounted
## Standing with each army (DESIGN.md "Army contracts", option B): points a
## contractor earns with the army they work for, kept on the account for
## good. Ranks come from the points: a higher rank opens the army's harder
## jobs and pays more for every job, and the top rank earns the army's paint.
## Shared by the local `Profile` and the server's `StashService`, like
## `Contracts`: pure functions on plain data, no files, no network.
##
## Load with `const ArmyStanding := preload("res://core/economy/army_standing.gd")`.
##
## How it works:
##   - A finished army job adds its "standing" (1 if it names none) for this
##     life (`Raid._pay_field_job`). Like the job's pay, it counts only if
##     the life ends in a sign-out: a death earns nothing.
##   - A betrayal takes `BETRAYAL` points, however the life ends.
##   - The life's changes travel in the result's "standing" ({army: delta});
##     `settle` applies them. The paint for reaching `CHAMPION` travels in
##     the result's "standing_paints" ({army: item id}, the world's
##     `WorldDef.army_paints`), so the settlement never names a world.

## The ranks, lowest first: the points each starts at and its name.
const RANKS: Array[Dictionary] = [
	{"at": 0, "name": "Hired hand"},
	{"at": 4, "name": "Trusted"},
	{"at": 12, "name": "Veteran"},
	{"at": 25, "name": "Champion"},
]
## The rank that earns the army's paint.
const CHAMPION := 3
## Points lost with the army you turned on.
const BETRAYAL := 6
## Each rank above the first pays this much more for every job.
const PAY_BONUS := 0.1
const MAX_POINTS := 999
## At most this many armies are kept (a guard on what a save can hold).
const MAX_ARMIES := 16


## The rank (an index into `RANKS`) for `points`.
static func rank_of(points: int) -> int:
	var rank := 0
	for i in RANKS.size():
		if points >= int(RANKS[i].at):
			rank = i
	return rank


static func rank_name(rank: int) -> String:
	return str(RANKS[clampi(rank, 0, RANKS.size() - 1)].name)


## Points still to go to the next rank, or 0 at the top.
static func to_next(points: int) -> int:
	var rank := rank_of(points)
	if rank >= RANKS.size() - 1:
		return 0
	return int(RANKS[rank + 1].at) - points


## A job's scrip at a rank.
static func pay(scrip: int, rank: int) -> int:
	return roundi(float(scrip) * (1.0 + PAY_BONUS * clampi(rank, 0, RANKS.size() - 1)))


## A saved standing made safe: {army: points}, army names short strings,
## points in range, at most `MAX_ARMIES`.
static func clean(raw: Variant) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key: Variant in raw:
		if out.size() >= MAX_ARMIES:
			break
		if typeof(key) != TYPE_STRING or str(key) == "" or str(key).length() > 32:
			continue
		var points := clampi(int(raw[key]) if typeof(raw[key]) in [TYPE_INT, TYPE_FLOAT] else 0, 0, MAX_POINTS)
		if points > 0:
			out[key] = points
	return out


## Applies a finished life's changes to `standing` (changed in place).
## Gains count only on a sign-out ("left"); losses always. `owned` lists
## items the account already has, so a paint is never paid twice. Returns
## {"ranked": [[army, rank]] for each army that rose a rank, "items": paint
## item ids earned}.
static func settle(standing: Dictionary, result: Dictionary, owned: Array = []) -> Dictionary:
	var out := {"ranked": [], "items": []}
	var deltas: Variant = result.get("standing", {})
	if typeof(deltas) != TYPE_DICTIONARY:
		return out
	var left := str(result.get("outcome", "")) == "left"
	var paints: Variant = result.get("standing_paints", {})
	for army: Variant in deltas:
		if typeof(army) != TYPE_STRING or str(army) == "" or str(army).length() > 32:
			continue
		var delta := int(deltas[army]) if typeof(deltas[army]) in [TYPE_INT, TYPE_FLOAT] else 0
		if delta == 0 or (delta > 0 and not left):
			continue
		if not standing.has(army) and standing.size() >= MAX_ARMIES:
			continue
		var before := int(standing.get(army, 0))
		var after := clampi(before + delta, 0, MAX_POINTS)
		if after > 0:
			standing[army] = after
		else:
			standing.erase(army)
		var rank := rank_of(after)
		if rank > rank_of(before):
			out.ranked.append([army, rank])
		if rank >= CHAMPION and typeof(paints) == TYPE_DICTIONARY:
			var paint := str(paints.get(army, ""))
			if paint != "" and ItemDB.has_item(paint) and paint not in owned and paint not in out.items:
				out.items.append(paint)
	return out
