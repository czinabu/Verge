extends RefCounted
## A bout in the sparring ring as this game plays it out (docs/systems/
## home-base.md "The ring"): the pauses and the countdown, the two bodies in
## it, and when one of them is beaten. The score is the card's
## (`spar_bout.gd`), kept by the server for two people and by the room for a
## bout with the sparring partner; this only follows it.
##
## Two people in a shared base each play their own body in their own game,
## and the other as a guest whose presses arrive over the wire (`Echo`). So
## the guest's blade swings here with the timing and the warnings of anyone's,
## and each game settles the blows that land on its own player, whose guard
## it saw go up (`can_damage`): a parry is what you saw on your screen. What
## came of a blow is told to the one who struck it (`struck`, `take_hit`).
## This is only right because a bout is worth nothing: no loot, no mastery,
## no record. Never settle anything that pays this way.
##
## Load with `const SparFight := preload("res://core/base/spar_fight.gd")`.

const Sparring := preload("res://core/base/sparring.gd")

## What `report` packs and `Echo` reads (`NetManifest`): raise it when the
## fields change.
const WIRE_SPAR := 1
## Fields of a fighter's state: position and velocity (base-local), health,
## armor, stamina, stagger left, the weapon in hand (an item id, "" for
## none) and the number of the input it goes with.
const STATE_SIZE := 8
const FISTS := "fists"
## The most a blow or a body may be said to be, on the wire.
const MOST := 1000.0

## Told to the room: this player was beaten in round n.
signal beaten(id: String, of_round: int)
## A blow of the other fighter met this player: [amount, kind, parried,
## blocked, stagger it cost them], for their game to answer.
signal struck(hit: Array)

# Tuning.
## The pause after a round before the next countdown (s), and the countdown.
var rest := 2.5
var count := 3.0
## How long the beaten one lies there (s).
var down_time := 1.8
## Ticks between reports, and how many inputs each repeats, so one lost
## packet loses no press.
var report_every := 2
var report_inputs := 6

var base: HomeBase
## The card (`SparBout.view`), as last heard.
var card := {}
## True while blows count: between the countdown and someone going down.
var live := false
## Seconds until the round begins, 0 once it has.
var wait := 0.0

var _round := 0
## Both have been made ready for this round.
var _set := false
var _seq := 0
var _inputs: Array = []
var _echoes := {}
var _bound: Actor
var _bound_foe: Actor


## The other fighter's presses, played on their body here in the order they
## were made, a moment behind so a late packet is not felt.
class Echo:
	extends RefCounted

	## How many inputs are kept in hand, and past how many it catches up.
	var keep := 3
	var most := 10

	## Every this many ticks, half of what was spare all through is skipped, so
	## a hitch does not leave them behind for the rest of the bout.
	var settle := 30

	var queue: Array = []
	var played := -1
	## States waiting for the input they go with, oldest first.
	var states: Array = []
	var _running := false
	var _spare := 99
	var _ticks := 0

	func take(inputs: Array, p_state: Array) -> void:
		for input: Array in inputs:
			var number := int(input[0])
			if number > played and (queue.is_empty() or number > int(queue[-1][0])):
				queue.append([number, input[1]])
		if int(p_state[7]) >= played and (states.is_empty() or int(p_state[7]) > int(states[-1][7])):
			states.append(p_state)

	## The newest state as of the input just played, or [].
	func state() -> Array:
		var out := []
		while not states.is_empty() and int(states[0][7]) <= played:
			out = states.pop_front()
		return out

	## Fills `cmd` with this tick's input. The keys held carry on when
	## nothing has come, and a press is never played twice.
	func step(cmd: ActorCommand) -> void:
		cmd.clear_one_shots()
		if not _running and queue.size() < keep:
			return
		_running = true
		if queue.is_empty():
			_running = false
			return
		var presses := 0
		var next: Array = queue.pop_front()
		_spare = mini(_spare, queue.size())
		_ticks += 1
		var most_now := most
		if _ticks >= settle:
			most_now = mini(most, queue.size() - ceili(maxi(_spare - 1, 0) / 2.0))
			_ticks = 0
			_spare = 99
		while queue.size() > most_now:
			# Too far behind: skip on, keeping what was pressed.
			presses |= int(next[1][ActorCommand.FLAGS_INDEX]) & ActorCommand.ONE_SHOT_MASK
			next = queue.pop_front()
		played = int(next[0])
		var data: Array = (next[1] as Array).duplicate()
		data[ActorCommand.FLAGS_INDEX] = int(data[ActorCommand.FLAGS_INDEX]) | presses
		cmd.apply_array(data)
		quiet(cmd)

	## Only the fight is played: what a guest reaches for or uses is their
	## own game's, and which weapon is out comes with their state.
	static func quiet(cmd: ActorCommand) -> void:
		cmd.interact_pressed = false
		cmd.heal_pressed = false
		cmd.ability_pressed = false
		cmd.artifact_pressed = false
		cmd.visor_pressed = false
		cmd.reload_pressed = false
		cmd.switch_weapon = -1


func _init(p_base: HomeBase, first := {}) -> void:
	base = p_base
	card = first


func is_on() -> bool:
	return int(card.get("round", 0)) > 0


## Whether this game's own player is one of the two.
func mine() -> bool:
	return is_on() and base.my_id in card["fighters"]


## Who this player faces, or null.
func foe() -> Actor:
	if not mine():
		return null
	return base.spar.body_of(str(card["fighters"][1 - (card["fighters"] as Array).find(base.my_id)]))


## A new card: a round begun or a bout over.
func take_card(fresh: Dictionary) -> void:
	var was_on := is_on()
	var had: Array = card.get("fighters", ["", ""])
	card = fresh
	if not is_on():
		if was_on:
			_finish(had)
		return
	if int(card["round"]) != _round or not was_on:
		_round = int(card["round"])
		live = false
		_set = false
		wait = count + (rest if _round > 1 else 0.0)


func _finish(had: Array) -> void:
	live = false
	wait = 0.0
	_round = 0
	_inputs.clear()
	_echoes.clear()
	_unbind()
	for id: String in had:
		var body: Actor = base.spar.body_of(id)
		if body == null:
			continue
		body.health.min_health = 0.0
		_mend(body)
		if body != base.player and base.guests.values().has(body):
			base._lock_guest(body)


static func _mend(body: Actor) -> void:
	if body.is_dead:
		return
	body.health.health = body.health.max_health
	body.health.armor = body.health.max_armor
	body.stamina = body.max_stamina


## Whether this blow counts here: only between the two in the bout, and
## between two people only on this game's own player (see the top).
func can_damage(source: Actor, target: Actor) -> bool:
	if not live or not mine():
		return false
	var other := foe()
	if other == null or not ((source == other and target == base.player) or (source == base.player and target == other)):
		return false
	return target == base.player or not base.guests.values().has(other)


## One tick, before the bodies' own.
func tick(delta: float) -> void:
	if not is_on():
		return
	var bodies: Array[Actor] = []
	for id: String in card["fighters"]:
		var body: Actor = base.spar.body_of(id)
		if body == null:
			continue
		bodies.append(body)
		body.thin(1)
		# Held at 1 health, so nobody dies of a bout.
		body.health.min_health = 1.0
		if body != base.player:
			body.weapons_locked = false
			body.fire_safe = false
			body.guns_locked = true
		if base.guests.values().has(body):
			_play(id, body)
	_bind()
	if wait > 0.0:
		wait = maxf(wait - delta, 0.0)
		if not _set and wait <= count:
			# The countdown: both whole again, blades out.
			_set = true
			for body in bodies:
				_mend(body)
			_draw(base.player)
			_draw(foe())
		live = wait <= 0.0
	if live and mine():
		for id: String in card["fighters"]:
			var body: Actor = base.spar.body_of(id)
			# Each game says only when its own player is beaten.
			if body == null or base.guests.values().has(body) or body.health.health > 1.01:
				continue
			live = false
			body.knock_down(down_time)
			beaten.emit(id, _round)
			break


## A blade out for the bout, or bare fists for someone who owns none. A
## guest's hand is their own game's to fill.
func _draw(body: Actor) -> void:
	if body == null or not mine() or base.guests.values().has(body) or Sparring.blade_of(body) != null:
		return
	var blade := body.blade_index()
	body._draw_weapon(blade if blade >= 0 else Actor.FISTS)


# --- Over the wire --------------------------------------------------------------

## What this player did since the last report, for the other fighter and
## whoever watches: [packed inputs, state], or [] when there is none to send
## this tick. Called every tick, once the controls have been read.
func report() -> Array:
	var other := foe()
	if other == null or not base.guests.values().has(other):
		return []
	var me := base.player
	_seq += 1
	_inputs.append([_seq, me.cmd.to_array(), 0])
	while _inputs.size() > report_inputs:
		_inputs.pop_front()
	if _seq % report_every != 0:
		return []
	var held := me.get_active_weapon()
	return [NetSession.pack_inputs(_inputs), [base.to_local(me.global_position), me.velocity, me.health.health,
			me.health.armor, me.stamina, me.stagger_left,
			"" if held == null else (FISTS if held == me.fists else held.item_id), _seq]]


## A report as another machine sent it, checked: [inputs, state], or [].
static func clean_report(packet: PackedByteArray, state: Array) -> Array:
	if packet.is_empty() or packet.size() > NetSession.INPUT_BYTES * 16 or state.size() != STATE_SIZE:
		return []
	var inputs := NetSession.unpack_inputs(packet)
	if inputs.is_empty() or typeof(state[0]) != TYPE_VECTOR3 or typeof(state[1]) != TYPE_VECTOR3 \
			or typeof(state[6]) != TYPE_STRING or typeof(state[7]) != TYPE_INT:
		return []
	var at: Vector3 = state[0]
	var speed: Vector3 = state[1]
	if not at.is_finite() or not speed.is_finite():
		return []
	var out := [Vector3(clampf(at.x, -HomeBase.GUEST_REACH, HomeBase.GUEST_REACH), clampf(at.y, -10.0, 40.0),
			clampf(at.z, -HomeBase.GUEST_REACH, HomeBase.GUEST_REACH)), speed.limit_length(HomeBase.GUEST_TOP_SPEED)]
	for i in range(2, 6):
		out.append(clampf(ActorCommand._number(state[i]), 0.0, MOST))
	out.append(str(state[6]).left(48))
	out.append(int(state[7]))
	return [inputs, out]


## The other fighter's report, or that of someone this player watches.
func take_report(id: String, packet: PackedByteArray, state: Array) -> void:
	if not is_on() or id == base.my_id or id not in card["fighters"]:
		return
	var clean := clean_report(packet, state)
	if not clean.is_empty():
		(_echoes.get_or_add(id, Echo.new()) as Echo).take(clean[0], clean[1])


func _play(id: String, body: Actor) -> void:
	var echo: Echo = _echoes.get(id)
	if echo == null:
		return
	echo.step(body.cmd)
	var state := echo.state()
	if state.is_empty():
		return
	base._guest_goal[id] = [state[0], state[1], Time.get_ticks_msec()]
	if float(state[2]) <= 1.01 and body.health.health > 1.01:
		body.knock_down(down_time)
	body.health.health = clampf(state[2], 1.0, body.health.max_health)
	body.health.armor = clampf(state[3], 0.0, body.health.max_armor)
	body.stamina = clampf(state[4], 0.0, body.max_stamina)
	# A stagger seen here first (you parried them) is on its way to them.
	if float(state[5]) > body.stagger_left + 0.15:
		body.stagger_left = state[5]
	_hold(body, state[6])


## Puts the weapon their game says they hold in a guest's hand.
static func _hold(body: Actor, item_id: String) -> void:
	var index := -1
	if item_id != "":
		index = Actor.FISTS
		for i in body.weapons.size():
			if body.weapons[i] is MeleeWeapon and body.weapons[i].item_id == item_id:
				index = i
	if body.active_weapon_index != index:
		body._draw_weapon(index)


## Listens for the other person's blows on this player.
func _bind() -> void:
	var other := foe()
	if other != null and not base.guests.values().has(other):
		other = null
	if _bound_foe == other and _bound == base.player:
		return
	_unbind()
	if other != null:
		_bound = base.player
		_bound_foe = other
		other.hit_confirmed.connect(_on_foe_hit)


func _unbind() -> void:
	if _bound_foe != null and is_instance_valid(_bound_foe):
		_bound_foe.hit_confirmed.disconnect(_on_foe_hit)
	_bound_foe = null
	_bound = null


func _on_foe_hit(target: Actor, info: DamageInfo, _lethal: bool) -> void:
	if target != base.player:
		return
	struck.emit([info.amount, info.kind, info.parried, info.blocked, _bound_foe.stagger_left if info.parried else 0.0])


static func clean_hit(hit: Array) -> Array:
	if hit.size() != 5 or typeof(hit[1]) != TYPE_STRING:
		return []
	return [clampf(ActorCommand._number(hit[0]), 0.0, MOST), str(hit[1]).left(16), hit[2] == true, hit[3] == true,
			clampf(ActorCommand._number(hit[4]), 0.0, 1.5)]


## What came of a blow of this player's, as the other's game settled it: a
## parry staggers them, and the hit is marked as anywhere.
func take_hit(hit: Array) -> void:
	var other := foe()
	hit = clean_hit(hit)
	if hit.is_empty() or other == null or not base.guests.values().has(other):
		return
	var me := base.player
	var info := DamageInfo.make(hit[0], me, hit[1], other.global_position)
	info.parried = hit[2]
	info.blocked = hit[3]
	if info.parried and float(hit[4]) > 0.0:
		me.stagger(hit[4])
		# A parry wears the parried one's guard here too.
		var blade := other.get_active_weapon() as MeleeWeapon
		if blade != null:
			me.wear_guard(blade.parry_wear)
	me.hit_confirmed.emit(other, info, false)
