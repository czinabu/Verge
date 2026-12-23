extends RefCounted
## Checks for "seeing who is winning" (the melee duel review, rank 6): a
## fighter short of stamina looks it. The guard sinks and the blade droops
## with each blow on it, the edge gutters and the chest heaves; a blow of
## their own looks as it always does, a tired guard stops all a fresh one
## does, and online everyone sees the server's stamina
## (`-- --groups melee_worn` runs just these).

const ARMS := ["blade_scrap", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker", "spear_lancer",
		"blade_hook", "fists"]


static func run(t: Node) -> void:
	print("Melee worn: the body shows who is tired")
	_wire(t)
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["blade_scrap"])
	await t.frames(20)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -1.6), 3, false, "blades", 1)
	await t.frames(5)
	for who: Actor in [p, foe]:
		var brain := who.get_node_or_null("Brain")
		if brain != null:
			brain.queue_free()
		who.protected_left = 0.0
	await t.frames(2)
	# Out of the way of the swings.
	foe.global_position = home + Vector3(0, 0, 20)
	for id: String in ARMS:
		await _sinks(t, p, home, id)
	await _each_blow(t, p, foe, home)
	await _online(t, p, foe)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _arm(t: Node, who: Actor, id: String) -> MeleeWeapon:
	if id == "fists":
		who.active_weapon_index = Actor.FISTS
	else:
		Loadout.refit(who, [id])
		who.active_weapon_index = 0
	who.stamina = who.max_stamina
	await t.frames(50)
	return who.get_active_weapon() as MeleeWeapon


## Where the weapon hand is over the feet and how high the blade points,
## held for `ticks` at `share` of the stamina.
static func _held(t: Node, who: Actor, share: float, ticks := 45) -> Vector2:
	var hand := 0.0
	var arm: Node = who.get_node("Skin").get("arm")
	var bones: Skeleton3D = arm.get("skeleton")
	# The bare hands are read off the lead fist, up by the chin: the rear
	# one is already held as close in as an arm folds.
	var wrist: int = arm.get("_off_wrist" if who.active_weapon_index == Actor.FISTS else "_wrist")
	# Read as the body is drawn: outside its update the bone is the clip's.
	var at := [0.0]
	var read := func() -> void:
		at[0] = (bones.global_transform * bones.get_bone_global_pose(wrist).origin).y
	bones.skeleton_updated.connect(read)
	for i in ticks:
		who.thin(1)
		who.stamina = who.max_stamina * share
		await t.frames(1)
		if i >= ticks - 10:
			hand += (float(at[0]) - who.global_position.y) / 10.0
	bones.skeleton_updated.disconnect(read)
	var blade := who.get_active_weapon() as MeleeWeapon
	var model: Node3D = blade.visual.get_node_or_null("Model") if blade.visual != null else null
	var in_hand := who.hand.global_transform.affine_inverse() * model.global_transform if model != null else Transform3D.IDENTITY
	return Vector2(hand, (_shown(who).basis * in_hand.basis.y).normalized().y if model != null else 0.0)


## The weapon hand as the body last showed it (a tick parks the node itself).
static func _shown(who: Actor) -> Transform3D:
	return who.hand.get_meta("shown_local", Transform3D.IDENTITY)


static func _sinks(t: Node, p: Actor, home: Vector3, id: String) -> void:
	p.global_position = home
	var blade := await _arm(t, p, id)
	var title: String = ItemDB.item_name(id)
	p.cmd.secondary = true
	var fresh := await _held(t, p, 1.0)
	var half := await _held(t, p, 0.5)
	var spent := await _held(t, p, 0.1)
	t.check(blade.is_blocking(), "%s: a tired guard is still up" % title)
	t.check(half.x < fresh.x - 0.01 and spent.x < half.x - 0.02,
			"%s: the guard sinks as stamina runs out (%.2f, %.2f, %.2f m)" % [title, fresh.x, half.x, spent.x])
	if id != "fists":
		t.check(spent.y < fresh.y - 0.05, "%s: and its blade droops (%.2f to %.2f)" % [title, fresh.y, spent.y])
	p.cmd.secondary = false
	fresh = await _held(t, p, 1.0)
	spent = await _held(t, p, 0.1)
	t.check(spent.x < fresh.x - 0.03, "%s: so does the stance between blows (%.2f to %.2f m)" % [title, fresh.x, spent.x])
	# A blow of their own shows nothing of it: the windup must read the same.
	p.stamina = p.max_stamina * 0.5
	p.cmd.tertiary_pressed = true
	await t.frames(1)
	p.cmd.tertiary_pressed = false
	var pose := ActionPose.of(p)
	var left := 1.0
	for i in 60:
		await t.frames(1)
		if blade.swing_arc() >= 0.0:
			left = pose.sag
			break
	t.check(left < 0.03, "%s: a tired fighter's heavy looks like any other (%.3f)" % [title, left])
	await t.frames(80)


## Blow by blow on a held guard the shown wear only climbs, until it breaks.
static func _each_blow(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	print("Melee worn: a guard shows each blow it takes")
	var mine := await _arm(t, p, "blade_scrap")
	await _arm(t, foe, "blade_scrap")
	p.global_position = home
	foe.global_position = home + Vector3(0, 0, -1.6)
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	foe.cmd.yaw = PI
	foe.cmd.aim_dir = Vector3.BACK
	foe.cmd.secondary = true
	await t.frames(40)
	var pose := ActionPose.of(foe)
	var seen: Array[float] = []
	var life := foe.health.health
	var said: Array[String] = []
	foe.notice.connect(func(line: String) -> void: said.append(line))
	for blow in 12:
		p.stamina = p.max_stamina
		mine._strike(mine.light_damage, "light")
		if "Guard broken" in said:
			break
		t.check(is_equal_approx(foe.health.health, life), "blow %d: the tired guard stops all of it (%.1f of %.1f)"
				% [blow + 1, foe.health.health, life])
		await t.frames(14)
		seen.append(pose.worn)
	foe.cmd.secondary = false
	var climbs := seen.size() >= 3
	for i in range(1, seen.size()):
		climbs = climbs and (seen[i] > seen[i - 1] or seen[i] >= 1.0)
	t.check(climbs and seen[-1] > 0.7, "each blow shows, and the last before it breaks shows most (%s)" % [seen])
	t.check("Guard broken" in said, "and then it breaks (%s)" % [said])
	await t.frames(60)


## Nobody's game knows another's stamina but the server's: the state brings
## it, for the look alone, and sets your own right.
static func _online(t: Node, p: Actor, foe: Actor) -> void:
	print("Melee worn: online")
	var net := NetSession.new()
	net.raid = p.get_parent() as Raid
	net._actors[7] = foe
	foe.stamina = 20.0
	var entry := net._state_entry(7, 0)
	foe.stamina = 90.0
	net._apply_state(foe, entry, false)
	t.check(absf(foe.stamina_share() - 0.2) < 0.02, "a client sees the server's stamina on someone else")
	t.check(foe.stamina > 80.0, "and their swings are still played from its own guess")
	foe.stamina_seen = -1.0
	# Your own: 60 after input 5 here, 20 there. What was spent since stays.
	entry[8] = 5
	net._stamina_history[5] = 60.0
	net._stamina_history[6] = 50.0
	foe.stamina = 50.0
	net._apply_state(foe, entry, true)
	t.check(absf(foe.stamina - 10.0) < 1.5, "your own takes what your guard cost on the server (%.1f)" % foe.stamina)
	var after := foe.stamina
	net._apply_state(foe, entry, true)
	t.check(is_equal_approx(foe.stamina, after), "once, however often the state says it")
	t.check(foe.stamina_seen < 0.0, "and your own is never drawn from a state")
	net.free()


static func _wire(t: Node) -> void:
	var cmd := ActorCommand.new()
	t.check(cmd.flags() & ActorCommand.STATE_SPENT_MASK == 0, "no input carries the stamina bits")
	var all := 0
	for bit: int in [ActorCommand.HELD_MASK, ActorCommand.ONE_SHOT_MASK, ActorCommand.STATE_CRASHED]:
		all |= bit
	t.check(all & ActorCommand.STATE_SPENT_MASK == 0, "and they are nobody else's")
	var bits := 37 << ActorCommand.STATE_SPENT_SHIFT
	t.check(int(ActorCommand._number(bits | 1)) == bits | 1, "they fit in a number")
