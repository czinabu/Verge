extends RefCounted
## The bare hands online (DESIGN.md "Unarmed"): raising the fists is a
## weapon switch in the command (`ActorCommand.FISTS`), so the server and
## the other player's view see them come up and go down again.

const PORT := 24873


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
	a.cmd.switch_weapon = ActorCommand.HOLSTER
	await t.frames(3)
	a.cmd.switch_weapon = -1
	var down: bool = await t._wait_until(func() -> bool:
		var there := eli.actor_for(dana.my_actor_id)
		return there != null and there.active_weapon_index == -1, 120)
	t.check(not a.fists_up() and down, "Z puts them down on both screens")
	await t._leave(eli)
	await t._leave(dana)
	OS.kill(pid)
