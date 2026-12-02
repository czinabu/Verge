extends RefCounted
## The bare hands online (DESIGN.md "Unarmed"): raising the fists is a
## weapon switch in the command (`ActorCommand.FISTS`), so the server and
## the other player's view see them come up and go down again.

const PORT := 26731


static func run(t: Node) -> void:
	print("Online: fists")
	var pid: int = t._start_server(PORT, ["--bots", "0", "--squad-spawn"])
	var dana: NetSession = await t._join("Dana", PORT)
	var eli: NetSession = await t._join("Eli", PORT) if dana != null else null
	t.check(dana != null and eli != null, "two players join")
	if dana == null or eli == null:
		await t._leave(eli)
		await t._leave(dana)
		OS.kill(pid)
		return
	var seen: bool = await t._wait_until(func() -> bool:
		return eli.actor_for(dana.my_actor_id) != null, 300)
	t.check(seen, "each sees the other")
	var a := dana.raid.player
	a.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(3)
	a.cmd.switch_weapon = -1
	t.check(a.fists_up(), "Dana's own fists come up at once")
	var shown: bool = await t._wait_until(func() -> bool:
		var there := eli.actor_for(dana.my_actor_id)
		return there != null and there.fists_up(), 120)
	t.check(shown, "and Eli sees them up")
	# Z again, held for a few ticks as a key press would be; each screen is
	# waited on for its own state, never a fixed count of frames.
	a.cmd.switch_weapon = ActorCommand.HOLSTER
	await t.frames(3)
	a.cmd.switch_weapon = -1
	var own_down: bool = await t._wait_until(func() -> bool: return not a.fists_up(), 120)
	t.check(own_down, "Z puts them down on Dana's own screen")
	var down: bool = await t._wait_until(func() -> bool:
		var there := eli.actor_for(dana.my_actor_id)
		return there != null and there.active_weapon_index == -1, 240)
	var there_now := eli.actor_for(dana.my_actor_id)
	t.check(down, "and on Eli's (there: %s)" % [str(there_now.active_weapon_index) if there_now != null else "gone"])
	await t._leave(eli)
	await t._leave(dana)
	OS.kill(pid)
