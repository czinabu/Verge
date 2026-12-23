extends RefCounted
## The parry online, on a bad connection (Caleb asked for this bench): one
## player cuts at another over and over, and the other raises the guard a
## set lead before the hit lands on their own screen. Run with no lag and
## with `simulated_lag` (each way, on both clients), it shows which leads the
## server still counts as a parry. Offline a guard raised up to
## `parry_window` before the hit parries; the server answers that from where
## the defender's guard was when they saw the hit (`MeleeWeapon.parry_slack`).
## Prints the table, and checks that the leads a player meant as a parry
## still parry at about 100 ms of round trip, and that a guard raised as the
## hit shows does not. In the suite it runs the 100 ms pass alone, short;
## `PARRY_BENCH=1` in the environment runs the whole table, both lags.

const PORT := 26711
## Leads (seconds before the hit shows on the defender's screen) tried.
const LEADS := [0.12, 0.06, 0.02]
const TRIES := 4
const BENCH_LEADS := [0.18, 0.12, 0.06, 0.02]
const BENCH_TRIES := 4


static func run(t: Node) -> void:
	print("Online: parrying on a laggy connection")
	var pid: int = t._start_server(PORT, ["--bots", "0", "--squad-spawn"])
	var dana: NetSession = await t._join("Dana", PORT)
	var eli: NetSession = await t._join("Eli", PORT) if dana != null else null
	t.check(dana != null and eli != null, "two players join for the parry bench")
	if dana == null or eli == null:
		await t._leave(eli)
		await t._leave(dana)
		OS.kill(pid)
		return
	await t._wait_until(func() -> bool:
		return eli.actor_for(dana.my_actor_id) != null and dana.actor_for(eli.my_actor_id) != null, 180)
	var a := dana.raid.player
	var d := eli.raid.player
	var ready := await _face_off(t, a, d, dana, eli)
	t.check(ready, "the two stand face to face, blades drawn")
	if not ready:
		await t._leave(eli)
		await t._leave(dana)
		OS.kill(pid)
		return
	var table := {}
	var bench := OS.get_environment("PARRY_BENCH") != ""
	var leads: Array = BENCH_LEADS if bench else LEADS
	var tries: int = BENCH_TRIES if bench else TRIES
	for lag: float in ([0.05, 0.0] if bench else [0.05]):
		dana.simulated_lag = lag
		eli.simulated_lag = lag
		await t.frames(60)
		for lead: float in leads:
			var parried := 0
			var landed := 0
			for i in tries:
				# A cut that lands hurts: once the defender is low, or has
				# died and come back elsewhere, they face off afresh.
				a = dana.raid.player
				d = eli.raid.player
				var seen := dana.actor_for(eli.my_actor_id)
				if seen == null or d.is_dead or seen.global_position.distance_to(a.global_position) > 3.0:
					# Killed by the cuts that got through: back in, then over.
					if d.is_dead:
						await t._wait_until(func() -> bool: return eli._can_redeploy, 600)
						await t.frames(int(eli.raid.world.redeploy_delay * 60.0) + 30)
						eli.deploy()
						await t._wait_until(func() -> bool:
							return eli.raid.player != null and not eli.raid.player.is_dead, 600)
					await t._wait_until(func() -> bool:
						return (eli.raid.player != null and not eli.raid.player.is_dead
								and dana.actor_for(eli.my_actor_id) != null), 600)
					d = eli.raid.player
					if not await _face_off(t, a, d, dana, eli):
						continue
				var outcome: String = await _exchange(t, a, d, dana, eli, lead)
				if outcome == "parry":
					parried += 1
				if outcome != "":
					landed += 1
			table["%.2f@%d" % [lead, int(lag * 2000.0)]] = [parried, landed]
			print("  parry bench: %3d ms round trip, guard %.2f s before the hit: %d of %d parried"
					% [int(lag * 2000.0), lead, parried, landed])
	# Backing out of the duel at 100 ms: slowed on the backing player's own
	# screen as on the server (`MeleeWeapon.footwork_mult`), so nothing is
	# pulled back.
	dana.simulated_lag = 0.05
	eli.simulated_lag = 0.05
	d = eli.raid.player
	if not d.is_dead and await _face_off(t, a, d, dana, eli):
		eli.max_correction = 0.0
		var from := d.global_position
		var slowed: bool = (d.get_active_weapon() as MeleeWeapon).squared_up()
		d.cmd.move = Vector2(0, -1)
		await t.frames(80)
		d.cmd.move = Vector2.ZERO
		await t.frames(40)
		print("  backed %.1f m, worst correction %.2f m" % [from.distance_to(d.global_position), eli.max_correction])
		t.check(slowed and eli.max_correction < 0.4,
				"backing out of a duel on a slow connection needs no real correction (worst %.2f m)" % eli.max_correction)
	dana.simulated_lag = 0.0
	eli.simulated_lag = 0.0
	# Online the leads well inside the window must still parry at 100 ms,
	# or the parry punishes the connection, not the timing; one raised as
	# the hit shows must not (no parrying on reaction to the hit).
	# (0.06 s sits at the edge even with no lag, since what the defender
	# sees of a remote windup trails by a frame or three: printed only.)
	var meant: Array = table.get("0.12@100", [0, 0])
	t.check(meant[0] >= meant[1] - 1 and meant[1] >= 2,
			"at 100 ms a guard 0.12 s before the hit still parries (%d of %d)" % [meant[0], meant[1]])
	var late: Array = table.get("0.02@100", [0, 0])
	t.check(late[1] > 0 and late[0] < late[1],
			"at 100 ms a guard raised as the hit shows is too late (%d of %d parried)" % [late[0], late[1]])
	await t._leave(eli)
	await t._leave(dana)
	OS.kill(pid)


## Walks the attacker up to the defender and has both draw their blades.
static func _face_off(t: Node, a: Actor, d: Actor, dana: NetSession, eli: NetSession) -> bool:
	for who: Actor in [a, d]:
		for i in who.weapons.size():
			if who.weapons[i] is MeleeWeapon:
				who.cmd.switch_weapon = i
	await t.frames(30)
	a.cmd.switch_weapon = -1
	d.cmd.switch_weapon = -1
	# After a death the defender comes back somewhere else, maybe beyond
	# what the other is sent: both walk together, each by what they see.
	var met := false
	for i in 2400:
		var seen_d := dana.actor_for(eli.my_actor_id)
		var seen_a := eli.actor_for(dana.my_actor_id)
		var gap := 99.0
		if seen_d != null:
			var to := seen_d.global_position - a.global_position
			to.y = 0.0
			gap = to.length()
			a.cmd.yaw = t._yaw_toward(to)
			a.cmd.move = Vector2(0, 1) if gap > 1.7 else Vector2.ZERO
		if seen_a != null:
			var back := seen_a.global_position - d.global_position
			back.y = 0.0
			d.cmd.yaw = t._yaw_toward(back)
			d.cmd.move = Vector2(0, 1) if back.length() > 6.0 else Vector2.ZERO
		if gap <= 1.7 and i > 40:
			met = true
			break
		await t.frames(1)
	a.cmd.move = Vector2.ZERO
	d.cmd.move = Vector2.ZERO
	if not met:
		if OS.get_environment("PARRY_DEBUG") != "":
			var sd := dana.actor_for(eli.my_actor_id)
			var sa := eli.actor_for(dana.my_actor_id)
			print("    no face-off: d dead %s, dana sees eli %s, eli sees dana %s, apart %.1f" % [
					d.is_dead if is_instance_valid(d) else "freed", sd != null, sa != null,
					a.global_position.distance_to(eli.raid.player.global_position) if eli.raid.player != null else -1.0])
		return false
	await t.frames(30)
	return a.get_active_weapon() is MeleeWeapon and d.get_active_weapon() is MeleeWeapon


## One light from the attacker; the defender raises the guard `lead`
## seconds before the hit is due on their own screen. Returns the server's
## word as the attacker hears it: "parry", "block", "hit" or "" (none).
static func _exchange(t: Node, a: Actor, d: Actor, dana: NetSession, eli: NetSession, lead: float) -> String:
	var heard := {"outcome": ""}
	var on_hit := func(_target: Actor, info: DamageInfo, _lethal: bool) -> void:
		if info.kind == "melee" and heard.outcome == "":
			heard.outcome = "parry" if info.parried else ("block" if info.blocked else "hit")
	a.hit_confirmed.connect(on_hit)
	var seen_a := eli.actor_for(dana.my_actor_id)
	var blade := seen_a.get_active_weapon() as MeleeWeapon if seen_a != null else null
	# Face each other again (the step-in and shoves move them about).
	var seen_d := dana.actor_for(eli.my_actor_id)
	if seen_d != null:
		var to := seen_d.global_position - a.global_position
		to.y = 0.0
		a.cmd.yaw = t._yaw_toward(to)
		a.cmd.move = Vector2(0, 1) if to.length() > 1.9 else Vector2.ZERO
	if seen_a != null:
		var back := seen_a.global_position - d.global_position
		back.y = 0.0
		d.cmd.yaw = t._yaw_toward(back)
	await t.frames(12)
	a.cmd.move = Vector2.ZERO
	a.stamina = a.max_stamina
	a.cmd.primary = true
	a.cmd.primary_pressed = true
	await t.frames(1)
	a.cmd.primary_pressed = false
	await t.frames(1)
	a.cmd.primary = false
	# On the defender's screen: wait for the windup to show, then guard
	# `lead` before the hit it shows.
	var guarded := false
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 1500:
		await t.frames(1)
		if blade == null or not is_instance_valid(blade):
			break
		if not guarded and blade.is_winding_up() and blade._windup_left <= lead + 0.008:
			d.cmd.secondary = true
			guarded = true
		if heard.outcome != "":
			break
	await t.frames(20)
	# An exchange nobody heard is printed always, so a CI run that loses one
	# says why (no windup seen, no guard, or too far apart).
	if OS.get_environment("PARRY_DEBUG") != "" or heard.outcome == "":
		print("    lead %.2f guarded %s heard %s gap %.2f" % [lead, guarded, heard.outcome,
				a.global_position.distance_to(seen_d.global_position) if seen_d != null else -1.0])
	d.cmd.secondary = false
	a.hit_confirmed.disconnect(on_hit)
	# Let the guard's cost and the stagger wear off before the next one.
	await t.frames(70)
	return heard.outcome
