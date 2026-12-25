extends RefCounted
## The score card of the sparring ring (docs/systems/home-base.md "The
## ring"): who holds each corner, what they fight to and how it stands. Plain
## rules with no bodies in them, so the same card is kept by the server for
## two people in a shared base (`NetSession._request_spar`) and by your own
## game for a bout with the sparring partner (`spar_room.gd`).
##
## A bout starts by itself once both corners are held, and goes to whoever
## first takes `goal` rounds. It pays nothing and goes on no record.
##
## Load with `const SparBout := preload("res://core/base/spar_bout.gd")`.

## How many rounds win a bout.
const GOALS: Array[int] = [1, 3, 5]

## Who holds each corner, "" for nobody, and the names to show for them.
var fighters: Array[String] = ["", ""]
var names: Array[String] = ["", ""]
var goal := 3
## The round being fought, from 1; 0 while no bout is on.
var round_now := 0
var score: Array[int] = [0, 0]
## The bout before this one: {"names", "score", "winner" (0 or 1), "left"
## (its loser walked out)}, or empty.
var last := {}


func is_on() -> bool:
	return round_now > 0


## The corner `id` holds, or -1.
func corner_of(id: String) -> int:
	return fighters.find(id) if id != "" else -1


## `id` takes a free corner. Both held starts the bout. True if it changed.
func take(id: String, shown_name: String, corner: int) -> bool:
	if id == "" or corner < 0 or corner > 1 or fighters[corner] != "" or is_on():
		return false
	var had := corner_of(id)
	if had >= 0:
		fighters[had] = ""
		names[had] = ""
	fighters[corner] = id
	names[corner] = shown_name
	if fighters[0] != "" and fighters[1] != "":
		round_now = 1
		score = [0, 0]
	return true


## `id` gives up their corner; in a bout that hands it to the other.
func leave(id: String) -> bool:
	var corner := corner_of(id)
	if corner < 0:
		return false
	if is_on():
		_end(1 - corner, true)
	else:
		fighters[corner] = ""
		names[corner] = ""
	return true


func set_goal(rounds: int) -> bool:
	if is_on() or rounds not in GOALS or rounds == goal:
		return false
	goal = rounds
	return true


## `id` was beaten in round `of_round`: only that round counts, so two who
## fall together never score it twice.
func beaten(id: String, of_round: int) -> bool:
	var corner := corner_of(id)
	if corner < 0 or not is_on() or of_round != round_now:
		return false
	score[1 - corner] += 1
	if score[1 - corner] >= goal:
		_end(1 - corner, false)
	else:
		round_now += 1
	return true


func _end(winner: int, left: bool) -> void:
	last = {"names": names.duplicate(), "score": score.duplicate(), "winner": winner, "left": left}
	round_now = 0
	score = [0, 0]
	fighters = ["", ""]
	names = ["", ""]


## The card as plain data, for the board and the wire.
func view() -> Dictionary:
	return {"fighters": fighters.duplicate(), "names": names.duplicate(), "goal": goal, "round": round_now,
			"score": score.duplicate(), "last": last.duplicate(true)}


## A card as it came off the wire, made safe to show: a malformed one is an
## empty ring.
static func clean(data: Variant) -> Dictionary:
	var out: Dictionary = new().view()
	if typeof(data) != TYPE_DICTIONARY:
		return out
	var given := data as Dictionary
	for key: String in ["fighters", "names"]:
		if typeof(given.get(key)) == TYPE_ARRAY and (given[key] as Array).size() == 2:
			out[key] = [str(given[key][0]).left(64), str(given[key][1]).left(64)]
	out["score"] = _pair(given.get("score"))
	out["goal"] = int(given["goal"]) if typeof(given.get("goal")) == TYPE_INT and int(given["goal"]) in GOALS else 3
	out["round"] = maxi(int(given["round"]), 0) if typeof(given.get("round")) == TYPE_INT else 0
	if "" in out["fighters"]:
		out["round"] = 0
	var was: Variant = given.get("last")
	if typeof(was) == TYPE_DICTIONARY and typeof(was.get("names")) == TYPE_ARRAY and (was["names"] as Array).size() == 2:
		out["last"] = {"names": [str(was["names"][0]).left(64), str(was["names"][1]).left(64)],
				"score": _pair(was.get("score")), "winner": 1 if was.get("winner") == 1 else 0, "left": was.get("left") == true}
	return out


static func _pair(value: Variant) -> Array:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 2:
		return [0, 0]
	return [int(value[0]) if typeof(value[0]) == TYPE_INT else 0, int(value[1]) if typeof(value[1]) == TYPE_INT else 0]
