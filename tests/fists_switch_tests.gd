extends RefCounted
## Raising the bare fists straight from a drawn weapon (the watch's Fists
## entry, `ActorCommand.FISTS`): the weapon is put away and leaves the hand,
## the same as holstering first. The fists live outside `Actor.weapons`, and
## the skin once dropped them as gone every frame, restarting the switch, so
## the drawn weapon stayed in the hand while the fists were up.


static func run(t: Node) -> void:
	print("Fists raised from a drawn weapon")
	var was_look: bool = Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", "blade_scrap"])
	var p := raid.player
	await t.frames(10)
	var skin: Node = p.get_node_or_null("Skin")
	t.check(skin != null and p.fists != null, "the range's player has a skin and fists")
	if skin == null or p.fists == null:
		Look.enabled = was_look
		raid.queue_free()
		await t.frames(2)
		return
	for index: int in p.slot_order():
		var weapon: Weapon = p.weapons[index]
		var label := "the %s" % ("gun" if weapon is Gun else "blade")
		await _raise(t, p, index)
		t.check(skin._in_hand == weapon and weapon.visual.visible, label + " is drawn and in hand")
		await _raise(t, p, ActorCommand.FISTS)
		t.check(p.fists_up(), "the fists come up straight from " + label)
		t.check(not weapon.visual.visible, label + " leaves the hand when the fists come up")
		t.check(skin._in_hand == p.fists and skin._plan.is_empty(), "the switch to the fists finishes")
		var worn: Node3D = skin._stowed.get(weapon)
		t.check(worn == null or worn.visible, label + " is worn on the body again")
		t.check(p.fists.visual.visible, "the fists show")
		# Back to the weapon from the fists: it comes out of its holster.
		await _raise(t, p, index)
		t.check(skin._in_hand == weapon and weapon.visual.visible and not p.fists.visual.visible,
				label + " comes back out when drawn from the fists")
	Look.enabled = was_look
	_states_keep_switches(t, raid)
	raid.queue_free()
	await t.frames(2)


## Two state updates for someone else's body can land before either is
## applied; the later one must not wipe a switch the earlier one carried,
## nor lose its own. `HOLSTER` and `FISTS` are below -1, the "no switch",
## and were once taken for it, so a viewer could miss the fists coming up.
static func _states_keep_switches(t: Node, raid: Raid) -> void:
	var net := NetSession.new()
	net.raid = raid
	var entry := func(switch: int) -> Array:
		var cmd := ActorCommand.new().to_array()
		cmd[ActorCommand.SWITCH_INDEX] = switch
		return [7, Vector3.ZERO, Vector3.ZERO, cmd]
	for pair: Array in [[-1, ActorCommand.FISTS], [-1, ActorCommand.HOLSTER], [ActorCommand.FISTS, -1],
			[ActorCommand.HOLSTER, -1], [0, ActorCommand.FISTS], [ActorCommand.FISTS, 1]]:
		net._latest.clear()
		net._receive_state(1, [entry.call(pair[0])])
		net._receive_state(2, [entry.call(pair[1])])
		var kept := int(net._latest[7][3][ActorCommand.SWITCH_INDEX])
		var wanted: int = pair[1] if pair[1] != -1 else pair[0]
		t.check(kept == wanted, "a switch to %d then %d, both unapplied, keeps %d (kept %d)"
				% [pair[0], pair[1], wanted, kept])
	# The update with the switch can be lost on the way (they are sent
	# unreliably): every update also says what is drawn, and a viewer's
	# copy follows it.
	var p := raid.player
	net._actors[7] = p
	p.cmd.switch_weapon = -1
	p._draw_weapon(ActorCommand.FISTS)
	var up := net._state_entry(7, 0)
	p._draw_weapon(-1)
	net._apply_state(p, up, false)
	t.check(p.fists_up(), "a viewer that missed the switch raises the fists from the next update")
	var gun := p.weapon_for_key(1)
	p._draw_weapon(gun)
	var drawn := net._state_entry(7, 0)
	p._draw_weapon(ActorCommand.FISTS)
	net._apply_state(p, drawn, false)
	t.check(p.active_weapon_index == gun, "and draws the weapon the server says is in hand")
	p._draw_weapon(-1)
	var holstered := net._state_entry(7, 0)
	p._draw_weapon(gun)
	net._apply_state(p, holstered, false)
	t.check(p.active_weapon_index == -1, "and puts it away when the server says it is")
	net._actors.erase(7)
	net.free()


## Switches through the command, as the watch and keys do, and waits out
## the hand's trip to the holsters.
static func _raise(t: Node, p: Actor, index: int) -> void:
	p.cmd.switch_weapon = index
	await t.frames(2)
	p.cmd.switch_weapon = -1
	await t.frames(90)
