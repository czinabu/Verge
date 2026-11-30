extends RefCounted
## Checks that a client building the world is not flooded (`NetSession._building`).
##
## A client dropping in builds the whole world in one long frame after
## `_welcome`. If the server streamed a big battle's state updates through
## that frame, they would pile up past the 64 KB the client's network
## buffer holds and be dropped, each with a "Buffer full, dropping
## packets!" warning (playtest round 6). The server holds a client's state
## updates until it says the world is built (`_world_built`).
##
## Here a client drops in beside a battle (`ARES_FIGHT_DROP`) and stands
## still for nine seconds as it builds the world, as a slow computer would
## on a first run that compiles its shaders, and three more when the world
## comes in. Nine is past ENet's own 5 s timeout, which used to drop it
## (`NetSession.LINK_TIMEOUT_MIN_MS`); the second stall is where the
## battle's state updates used to overflow it on Caleb's PC.
## Starts a server, so it runs in the online tier.

const PORT := 25860


## Counts the warnings that say the network buffer overflowed.
class DropCount extends Logger:
	var dropped := 0
	var other := 0

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if "Buffer full" in code or "Buffer full" in rationale:
			dropped += 1
		else:
			other += 1

	func _log_message(_message: String, _error: bool) -> void:
		pass


static func run(t: Node) -> void:
	print("Online: a client building the world is not flooded")
	t._wipe_dir(t.NET_ACCOUNTS)
	OS.set_environment("ARES_FIGHT_DROP", "1")
	var pid: int = t._start_server(PORT, ["--bots", "150"])
	OS.unset_environment("ARES_FIGHT_DROP")
	var session: NetSession = await t._sign_in("Bram", PORT)
	t.check(session != null, "a client signs in beside a 150-bot battle")
	if session == null:
		OS.kill(pid)
		return
	# Let the armies close in, then drop in beside them.
	await t._wait_until(func() -> bool: return false, 600)
	var count := DropCount.new()
	OS.add_logger(count)
	# The world is built in the frame `_welcome` arrives; this one also
	# stalls for nine seconds, like a slow machine dressing it.
	var stall := func(node: Node) -> void:
		if node is Raid:
			OS.delay_msec(9000)
	session.child_entered_tree.connect(stall)
	# And three more when the world comes in and everyone in it is dressed.
	var stall_again := func(_raid: Raid) -> void:
		OS.delay_msec(3000)
	session.joined.connect(stall_again)
	session.deploy("hot")
	var landed: bool = await t._wait_until(func() -> bool:
		return session.raid != null and session.raid.player != null, 240)
	# Within four seconds of the stall: ENet, kept from counting the stall
	# as its round trip, does not slow the world to a trickle.
	t.check(landed, "the client lands in the world promptly after the stall")
	t.check(landed and not session.raid.player.is_dead, "alive: nothing hurt the body before its owner saw the world")
	var seen := 0
	if landed:
		# State keeps coming once the world is built: the bodies around move.
		await t._wait_until(func() -> bool: return false, 180)
		var me: Actor = session.raid.player
		for actor: Variant in session.raid.bots:
			if is_instance_valid(actor) and (actor as Actor).global_position.distance_to(me.global_position) < 70.0:
				seen += 1
	OS.remove_logger(count)
	session.child_entered_tree.disconnect(stall)
	session.joined.disconnect(stall_again)
	t.check(seen > 0, "it drops in beside the fighting and the bodies near it arrive (%d within 70 m)" % seen)
	t.check(count.dropped == 0, "no packet is dropped while it builds the world (%d dropped)" % count.dropped)
	t.check(session._is_connected(), "and it stays connected")
	await t._leave(session)
	OS.kill(pid)
