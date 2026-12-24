extends RefCounted
## One set with the sparring partner (docs/systems/home-base.md): someone who
## throws the one move you want to learn, again and again, and says how each
## answer went: "PARRY", "EARLY by 0.12 s", "LATE", "FOOLED".
##
## The base's sparring room (`spar_room.gd`) runs it. It drives the partner
## purely through its `ActorCommand`, with the presses a person makes, so
## every blow has the timing and the warnings a real one has, and it judges
## by what the blades themselves decided (`Actor.hit_confirmed`), never by a
## rule of its own. What it says is plain data (`view`); the room shows it.
##
## Load with `const Sparring := preload("res://core/base/sparring.gd")`.

const PARTNER := "Sparring partner"
## What can be practiced. "feint" throws heavies of which about half are let
## go; "mixed" is any of the others, untold.
const MOVES: Array[String] = ["light", "heavy", "kick", "feint", "mixed"]
const MOVE_NAMES := {"light": "Light", "heavy": "Heavy", "kick": "Kick", "feint": "Feint", "mixed": "Mixed"}
## One of each melee type for the partner to hold: each has its own timing.
const WEAPONS: Array[String] = ["blade_scrap", "knife_gutter", "axe_splitter", "hammer_breaker",
		"spear_lancer", "blade_arc"]
## The answers that count for each move. "clear" (it met nobody) and
## "stopped" (you hit first) are right against a kick; against the others
## they are no try at all, and it throws again.
const RIGHT := {
	"light": ["parry", "dodged"],
	"heavy": ["parry", "dodged"],
	"kick": ["dodged", "clear", "stopped"],
	"feint": ["held"],
}
const WORDS := {"parry": "PARRY", "early": "EARLY", "late": "LATE", "hit": "HIT", "dodged": "DODGED",
		"clear": "OUT OF REACH", "stopped": "STOPPED", "fooled": "FOOLED", "held": "GOOD EYE",
		"guarded": "KICKED OPEN", "away": "FACE ME"}
const NOTES := {"hit": "no guard up", "stopped": "you struck first", "clear": "it met nobody", "fooled": "it was a feint", "held": "you let the feint go",
		"guarded": "no guard stops a kick", "away": "a guard only covers the front"}

enum Step { READY, THROWN, STRUCK, FEINTED }

# Tuning.
## How many tries make a set.
var tries_most := 15
## Between tries, once both are ready: never the same twice, so it is the
## blow that is read and not a rhythm (s).
var gap := Vector2(0.8, 2.0)
## How long after a blow a guard still counts as late rather than absent (s).
var late_for := 0.5
## How long a feint may still draw a guard after it is let go (s).
var bite_for := 0.3
## How far into its windup a feint is let go.
var feint_at := 0.35
## The weapon put away this long ends the set (s).
var away_most := 1.2
## The partner keeps within this of its mark, clear of the walls (m).
var leash := 2.0
## A try given up when nothing came of it (s).
var try_most := 3.0

var move := "light"
var fighter: Actor
var partner: Actor
## Where the partner stands.
var mark := Vector3.ZERO
var tries := 0
var right := 0
## The last answer, a key of `WORDS`, "" before the first.
var last := ""
var last_note := ""
var last_right := false
## Counts every answer, counted as a try or not, so a view sees a new one.
var answers := 0
## What the partner waits for, "" when it waits for nothing.
var hint := ""
var finished := false

var _rng: RandomNumberGenerator
var _blade: MeleeWeapon
var _told := []
var _step := Step.READY
var _clock := 0.0
var _wait := 0.0
## The blow under way: "light", "heavy", "kick" or "feint".
var _blow := ""
var _since := 0.0
var _struck_at := 0.0
var _began := false
var _aim_was := false
var _aimed_at := -1.0
## The fighter guarded or dodged since the blow under way began.
var _bit := false
## The blow under way struck the fighter clean.
var _met := false
var _drawn := false
var _away := 0.0


func _init(p_move: String, p_fighter: Actor, p_partner: Actor, p_mark: Vector3, rng: RandomNumberGenerator) -> void:
	move = clean_move(p_move)
	fighter = p_fighter
	partner = p_partner
	mark = p_mark
	_rng = rng
	_rest()
	partner.hit_confirmed.connect(_on_hit)
	_blade = partner.weapons[partner.blade_index()] as MeleeWeapon
	_blade.swung.connect(_on_swung)


## Stops listening to the partner, whose next set has a judge of its own.
func close() -> void:
	finished = true
	if is_instance_valid(partner):
		partner.hit_confirmed.disconnect(_on_hit)
	if is_instance_valid(_blade):
		_blade.swung.disconnect(_on_swung)


static func clean_move(value: Variant) -> String:
	return str(value) if str(value) in MOVES else MOVES[0]


static func clean_weapon(value: Variant) -> String:
	return str(value) if str(value) in WEAPONS else WEAPONS[0]


static func blade_of(actor: Actor) -> MeleeWeapon:
	return actor.get_active_weapon() as MeleeWeapon


## Plain data for the room's board.
func view() -> Dictionary:
	return {"move": move, "tries": tries, "of": tries_most, "right": right, "answers": answers,
			"word": WORDS.get(last, ""), "note": last_note, "good": last_right, "hint": hint}


func summary() -> String:
	return "Sparring done: %d of %d right" % [right, tries]


## One tick of the set, before the partner's own. True when what `view`
## says changed.
func tick(delta: float) -> bool:
	_clock += delta
	_watch_fighter(delta)
	_drive(delta)
	if tries >= tries_most:
		finished = true
	# Against the last tick's: a parry is answered between two of them.
	var now := [answers, hint, finished]
	var changed := now != _told
	_told = now
	return changed


## The fighter's own presses: when the guard was asked for, and whether the
## weapon has been put away to stop.
func _watch_fighter(delta: float) -> void:
	var aiming := fighter.cmd.secondary
	if aiming and not _aim_was:
		_aimed_at = _clock
	_aim_was = aiming
	if aiming or fighter.evade_left > 0.0:
		_bit = true
	if blade_of(fighter) != null:
		_drawn = true
		_away = 0.0
	elif _drawn:
		_away += delta
		if _away >= away_most:
			finished = true


# --- The partner ----------------------------------------------------------------

func _drive(delta: float) -> void:
	var cmd := partner.cmd
	cmd.move = Vector2.ZERO
	cmd.primary_pressed = false
	cmd.secondary = false
	cmd.kick_pressed = false
	cmd.switch_weapon = -1
	# Watched by whoever fights it: never thinned to a slower tick.
	partner.thin(1)
	var to := fighter.global_position - partner.global_position
	to.y = 0.0
	if to.length() > 0.05:
		cmd.yaw = atan2(-to.x, -to.z)
		cmd.aim_dir = to.normalized()
	_since += delta
	var blade := blade_of(partner)
	if blade == null:
		cmd.switch_weapon = partner.blade_index()
		return
	match _step:
		Step.READY:
			cmd.primary = false
			_stand(to)
			hint = _waiting_for(to.length())
			if hint != "" or not _both_calm(blade):
				_wait = maxf(_wait, gap.x)
				return
			if to.length() > _reach(blade):
				return
			_wait -= delta
			if _wait <= 0.0:
				_throw()
		Step.THROWN:
			if blade.is_winding_up():
				_began = true
			# A tap is a light; a heavy is held until it turns into one.
			cmd.primary = _blow in ["heavy", "feint"] and not _began
			if partner.stagger_left > 0.0:
				_answer("stopped")
			elif _blow == "feint" and _began and blade._windup_left <= blade._windup_total * (1.0 - feint_at):
				cmd.secondary = true
			elif _since > try_most:
				_rest()
		Step.STRUCK:
			if _met and _aimed_at >= _struck_at:
				_late()
			elif _met and _since > late_for:
				_answer("hit")
			elif not _met and _since > late_for * 0.5 + fighter.view_behind:
				# It met nobody, or the two blades met.
				_answer("stopped" if partner.stagger_left > 0.0 else "clear")
		Step.FEINTED:
			if _bit:
				_answer("fooled")
			elif _since > bite_for + fighter.view_behind:
				_answer("held")


## What the fighter must do before the next blow comes, "" for nothing.
func _waiting_for(distance: float) -> String:
	if blade_of(fighter) == null:
		return "Draw your blade"
	if fighter.cmd.secondary:
		return "Lower your guard"
	if fighter.global_position.distance_to(mark) > leash + 3.0 and distance > 3.0:
		return "Step in"
	return ""


## Both on their feet with nothing under way, so each try starts even.
func _both_calm(blade: MeleeWeapon) -> bool:
	var theirs := blade_of(fighter)
	return not blade.is_busy() and not theirs.is_busy() and not theirs.is_charging() \
			and partner.stagger_left <= 0.0 and fighter.stagger_left <= 0.0 \
			and partner.struck_left <= 0.0 and fighter.struck_left <= 0.0 \
			and partner.is_on_floor() and fighter.is_on_floor()


## How near the partner stands to throw, the same for every move so where it
## stands tells nothing.
func _measure(blade: MeleeWeapon) -> float:
	return clampf(blade.reach * 0.6, 1.4, 1.6)


func _reach(blade: MeleeWeapon) -> float:
	return _measure(blade) + 0.3


## Walks to striking distance of the fighter, never further than `leash`
## from the mark.
func _stand(to: Vector3) -> void:
	var measure := _measure(blade_of(partner))
	var goal := fighter.global_position - to.normalized() * measure - mark
	goal.y = 0.0
	goal = mark + goal.limit_length(leash) - partner.global_position
	goal.y = 0.0
	if goal.length() < 0.15:
		return
	var local := Basis(Vector3.UP, partner.cmd.yaw).inverse() * goal
	partner.cmd.move = Vector2(local.x, -local.z).limit_length(1.0)


func _throw() -> void:
	_blow = move
	if move == "mixed":
		_blow = MOVES[_rng.randi() % 4]
	elif move == "feint" and _rng.randf() < 0.5:
		_blow = "heavy"
	# Each try from full strength: nobody is worn down by practicing.
	for who: Actor in [fighter, partner]:
		who.health.health = who.health.max_health
		who.health.armor = who.health.max_armor
		who.stamina = who.max_stamina
	_step = Step.THROWN
	_since = 0.0
	_began = false
	_bit = false
	_met = false
	if _blow == "kick":
		partner.cmd.kick_pressed = true
	else:
		partner.cmd.primary_pressed = true
		partner.cmd.primary = true


func _rest() -> void:
	_step = Step.READY
	_wait = _rng.randf_range(gap.x, gap.y)


# --- The answer -----------------------------------------------------------------

func _on_swung(kind: String) -> void:
	if _step != Step.THROWN:
		return
	if kind == "feint":
		_step = Step.FEINTED
		_since = 0.0
	elif kind == _blow:
		_step = Step.STRUCK
		_since = 0.0
		_struck_at = _clock


## What came of the blow, as `Combat.deal` settled it.
func _on_hit(target: Actor, info: DamageInfo, _lethal: bool) -> void:
	if _step != Step.STRUCK or target != fighter or _met:
		return
	var blade := blade_of(fighter)
	if info.parried:
		_answer("parry")
	elif fighter.evade_left > 0.0:
		_answer("dodged")
	elif _blow == "kick":
		_answer("guarded" if blade != null and blade.is_blocking() else "hit")
	elif info.blocked or (blade != null and not blade.is_blocking() and _aim_was and _aimed_at < _struck_at \
			and blade._block_time > 0.0 and fighter.stagger_left > 0.0):
		# Held off, or broken by it: the guard was up, only too soon.
		var by := blade._guard_age() - blade.parry_window
		_answer("early", "%.2f s too soon" % by if by >= 0.005 else "guard raised twice in a row")
	elif blade != null and blade.is_blocking():
		_answer("away")
	elif _aimed_at >= _struck_at:
		_late()
	else:
		# Struck clean: a guard that still comes up is late, none is none.
		_met = true


func _late() -> void:
	var by := maxf(_aimed_at - _struck_at - fighter.view_behind, 0.01)
	_answer("late", "%.2f s too late" % by)


func _answer(what: String, note := "") -> void:
	last = what
	last_note = note if note != "" else str(NOTES.get(what, ""))
	last_right = what in RIGHT[_blow]
	answers += 1
	if last_right or what not in ["clear", "stopped"]:
		tries += 1
		right += 1 if last_right else 0
	_rest()
