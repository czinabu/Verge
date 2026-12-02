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
	raid.queue_free()
	await t.frames(2)


## Switches through the command, as the watch and keys do, and waits out
## the hand's trip to the holsters.
static func _raise(t: Node, p: Actor, index: int) -> void:
	p.cmd.switch_weapon = index
	await t.frames(2)
	p.cmd.switch_weapon = -1
	await t.frames(90)
