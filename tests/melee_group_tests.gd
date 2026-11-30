extends RefCounted
## Blades waiting their turn on a person keep a ring just outside their
## measure, fanned across the person's front (`BotBrain._hold_ring`).
## Called from the test runner (`-- --groups melee_group` runs just these).


static func run(t: Node) -> void:
	print("Melee groups: waiting blades fan out in front, past their measure")
	var raid: Raid = await t._new_raid(62, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	var brain := foe.get_node("Brain") as BotBrain
	var blade := foe.get_active_weapon() as MeleeWeapon
	t.check(blade != null, "the foe holds a blade")
	if blade == null:
		await t._end_raid(raid)
		return
	brain.target = p
	BotBrain._ring.clear()
	# Too close: it backs out to its ring.
	var keep := brain.measure(blade) + brain.wait_gap
	brain._bob = 0.0
	brain._circle_left = 99.0
	p.global_rotation.y = 0.0
	foe.global_position = p.global_position + Vector3(0, 0, -1.0)
	var cmd := ActorCommand.new()
	brain._hold_ring(cmd, blade, 1.0, 0.016)
	t.check(cmd.move.y < -0.5 and not cmd.sprint, "a waiting blade backs out past its measure (%.2f m)" % keep)
	cmd = ActorCommand.new()
	brain._hold_ring(cmd, blade, keep, 0.016)
	t.check(absf(cmd.move.y) < 0.1, "and holds there")
	# A second waiter: the two take places either side of the front.
	var places: Array = BotBrain._ring[p.get_instance_id()].keys()
	t.check(places.size() == 1, "one waiter holds one place")
	BotBrain._ring[p.get_instance_id()][brain.get_instance_id() + 1] = Engine.get_physics_frames()
	var ids: Array = BotBrain._ring[p.get_instance_id()].keys()
	ids.sort()
	var mine := ids.find(brain.get_instance_id())
	cmd = ActorCommand.new()
	brain._hold_ring(cmd, blade, keep, 0.016)
	# Standing dead in front, it moves off to its own side of the front.
	t.check(absf(cmd.move.x) > 0.3, "with a second waiter it steps off to its own place (%d of 2)" % (mine + 1))
	brain.target = null
	BotBrain._ring.clear()
	await t._end_raid(raid)
