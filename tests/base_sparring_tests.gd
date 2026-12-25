extends RefCounted
## Checks for the base's sparring room (`core/base/spar_room.gd`): it is a
## closed room of its own off the range's lobby in every hub shape, only the
## two in a set can be hurt there and neither dies, and the partner throws
## the move picked and calls a parry, a guard too early or too late, a dodge
## and a feint for what they were (`-- --groups base_sparring`).

const SparRoom := preload("res://core/base/spar_room.gd")
const Sparring := SparRoom.Sparring
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const KIT := {"primary": "rifle_carbine", "melee": "blade_scrap"}


static func run(t: Node) -> void:
	print("Home base: the sparring room")
	_words(t)
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "blade_scrap"], KIT, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(5)
	await _shapes(t, base)
	await _way_in(t, base)
	var room := base.spar
	var me := base.player
	await _plates(t, base)
	await _light(t, room, me)
	await _light_weapons(t, room, me)
	await _heavy(t, room, me)
	await _kick(t, room, me)
	await _feint(t, room, me)
	await _driven_back(t, room, me)
	await _whole_set(t, room, me)
	await _nobody_else(t, base)
	await _leaving(t, base)
	base.queue_free()
	await t.frames(2)
	await _fists(t)
	await _visiting(t)


static func _words(t: Node) -> void:
	var spar := {"word": "EARLY", "note": "0.12 s too soon", "hint": ""}
	t.check(SparRoom.words(spar, true) == "EARLY\n0.12 s too soon" and SparRoom.words(spar, false) == "",
			"the partner's words: the answer, then nothing")
	spar.hint = "Lower your guard"
	t.check(SparRoom.words(spar, false) == "Lower your guard", "or what it waits for")
	t.check(Sparring.WEAPONS.all(func(id: String) -> bool: return ItemDB.has_tag(id, "melee"))
			and Sparring.MOVES.all(func(m: String) -> bool: return SparRoom.TIPS.has(m)),
			"every partner weapon is a melee one and every move is explained")


## In every shape: closed all round, clear of the other rooms, and in reach.
static func _shapes(t: Node, base: HomeBase) -> void:
	for shape: String in BasePlan.SHAPES:
		var plan := BasePlan.clean(null)
		plan["shape"] = shape
		base.show_gear(["rifle_carbine", "blade_scrap"], KIT, BaseUpgrades.full(), plan)
		await t.frames(3)
		var half := base.spar_size * 0.5
		var mid := base.spar_middle()
		var door_z := -base.range_from() - base.spar_door.x
		var open := []
		var shared := []
		for i in range(-9, 10):
			for y: float in [0.3, 1.6, base.spar_size.y - 0.2]:
				var x := half.x * i / 10.0
				var z := half.z * i / 10.5
				for ray: Array in [[Vector3(x, y, 0), Vector3(x, y, half.z + 0.6)], [Vector3(x, y, 0), Vector3(x, y, -half.z - 0.6)],
						[Vector3(0, y, z), Vector3(half.x + 0.6, y, z)], [Vector3(0, y, z), Vector3(-half.x - 0.6, y, z)],
						[Vector3(x, y, z), Vector3(x, base.spar_size.y + 0.6, z)], [Vector3(x, y, z), Vector3(x, -0.6, z)]]:
					var through: bool = (ray[1] as Vector3).x < -half.x and y < base.spar_door.z \
							and absf(mid.z + z - door_z) < base.spar_door.y * 0.5
					if _hits(base, mid + ray[0], mid + ray[1]) == through:
						open.append(ray[1])
			for k in range(-9, 10):
				var at := mid + Vector3(half.x * i / 9.5, 1.0, half.z * k / 9.5)
				if base.in_hub(at) or base.room_at(at) != "" or base.in_range(at) or base.in_course(at) or not base.inside(at):
					shared.append(at)
		t.check(open.is_empty(), "%s: the sparring room is closed but for its doorway (%s)" % [shape, open.slice(0, 3)])
		t.check(shared.is_empty(), "%s: and shares its floor with no other room (%s)" % [shape, shared.slice(0, 3)])
	base.show_gear(["rifle_carbine", "blade_scrap"], KIT, BaseUpgrades.full(), BasePlan.clean(null))
	await t.frames(3)


static func _hits(base: HomeBase, a: Vector3, b: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(base.to_global(a), base.to_global(b), Actor.LAYER_WORLD)
	query.hit_back_faces = true
	return not base.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


static func _way_in(t: Node, base: HomeBase) -> void:
	var me := base.player
	me.global_position = base.to_global(Vector3(base.range_size.x * 0.5 - 1.2, 0.1, -base.range_from() - base.spar_door.x))
	me.active_weapon_index = 0
	me.cmd.yaw = -PI / 2.0
	await t.frames(3)
	t.check(base.spar.partner == null and not me.guns_locked, "nobody is in the room until you are")
	me.cmd.move = Vector2(0, 1)
	await t.frames(45)
	me.cmd.move = Vector2.ZERO
	await t.frames(30)
	t.check(base.in_spar_room(base.to_local(me.global_position)) and base.spar.partner == null,
			"you walk in from the range's lobby, and the ring is empty until you call the partner")
	var call_plate: SparRoom.Plate = base.spar.plates.filter(func(p: SparRoom.Plate) -> bool: return p.kind == "partner")[0]
	call_plate.interact(me)
	await t.frames(3)
	t.check(base.spar.partner != null and call_plate.word.text == "SEND AWAY", "it comes when it is called")
	call_plate.interact(me)
	await t.frames(2)
	t.check(base.spar.partner == null, "and goes when it is sent away")
	call_plate.interact(me)
	await t.frames(3)
	t.check(not me.get_active_weapon() is Gun and me.guns_locked and not me.fire_safe, "no gun stays in hand there, and a blade swings")
	var was := me.health.health
	Combat.deal(me, DamageInfo.make(20.0, base.spar.partner, "melee", me.global_position))
	t.check(me.health.health == was, "nobody is hurt before a set starts")


static func _plates(t: Node, base: HomeBase) -> void:
	var room := base.spar
	var me := base.player
	var seen := []
	for plate: SparRoom.Plate in room.plates:
		me.global_position = plate.global_position + plate.global_basis.z * 1.4 - Vector3(0, plate.global_position.y - base.global_position.y - 0.05, 0)
		await t.frames(2)
		var look := (plate.global_position - me.get_eye_position()).normalized()
		me.cmd.yaw = atan2(-look.x, -look.z)
		me.cmd.aim_dir = look
		await t.frames(1)
		if me.find_interactable() == plate:
			seen.append(plate)
	t.check(seen.size() == room.plates.size() and seen.size() == Sparring.MOVES.size() + Sparring.WEAPONS.size() + 9,
			"every plate can be aimed at (%d of %d)" % [seen.size(), room.plates.size()])
	var named := func(what: String) -> SparRoom.Plate:
		return room.plates.filter(func(p: SparRoom.Plate) -> bool: return p.name == "SparPlate_" + what)[0]
	named.call("kick").interact(me)
	named.call("hammer_breaker").interact(me)
	await t.frames(3)
	t.check(room.move == "kick" and room.weapon == "hammer_breaker" and named.call("kick").lit.visible
			and not named.call("light").lit.visible and room.partner.weapons[room.partner.blade_index()].item_id == "hammer_breaker",
			"the plates pick the move and what the partner holds, and stay lit")
	named.call("start").interact(me)
	t.check(room.sparring != null and named.call("start").get_prompt() == "[F] Stop practice" and room.board.text.contains("KICK"),
			"the last one starts the set, and the board says what it is")
	named.call("start").interact(me)
	t.check(room.sparring == null, "and stops it")
	room.pick("nonsense", "rifle_carbine")
	t.check(room.move == "light" and room.weapon == "blade_scrap", "a nonsense move or weapon becomes the plain ones")


## A set of `move`, begun, face to face, with no waiting about.
static func _start(t: Node, room: SparRoom, who: Actor, move: String, weapon := "blade_scrap") -> Sparring:
	who.global_position = room.base.to_global(room.base.spar_middle() + Vector3(-2.2, 0.05, 0))
	who.velocity = Vector3.ZERO
	await t.frames(2)
	room.pick(move, weapon)
	room.start()
	room.sparring.gap = Vector2(0.3, 0.3)
	await t.frames(2)
	return room.sparring


static func _put_away(t: Node, room: SparRoom, who: Actor) -> void:
	if room.sparring == null:
		return
	who.active_weapon_index = -1
	await t._wait_until(func() -> bool: return room.sparring == null, 240)


## Plays one try: the guard goes up `wait` seconds after the partner's press,
## or `after` seconds past its strike (below 0, never). The answer called.
static func _try(t: Node, spar: Sparring, wait: float, after := -1.0, dodge := -1.0) -> String:
	var me := spar.fighter
	var was := spar.answers
	var struck := [-1.0]
	var on_swung := func(kind: String) -> void:
		if kind in ["light", "heavy", "kick"]:
			struck[0] = 0.0
	spar._blade.swung.connect(on_swung)
	var since := -1.0
	for i in 900:
		me.thin(1)
		var to := spar.partner.global_position - me.global_position
		me.cmd.yaw = atan2(-to.x, -to.z)
		me.cmd.aim_dir = Vector3(to.x, 0, to.z).normalized()
		if spar._step != Sparring.Step.READY and since < 0.0:
			since = 0.0
		me.cmd.secondary = (wait >= 0.0 and since >= wait) or (after >= 0.0 and struck[0] >= after)
		me.cmd.dash = dodge >= 0.0 and since >= dodge and since < dodge + 0.05
		me.cmd.move = Vector2(1, 0) if me.cmd.dash else Vector2.ZERO
		await t.frames(1)
		if spar.answers != was:
			break
		if since >= 0.0:
			since += 1.0 / 60.0
		if struck[0] >= 0.0:
			struck[0] += 1.0 / 60.0
	spar._blade.swung.disconnect(on_swung)
	me.cmd.secondary = false
	me.cmd.dash = false
	return spar.last


static func _light(t: Node, room: SparRoom, me: Actor) -> void:
	var spar := await _start(t, room, me, "light")
	var got := await _try(t, spar, 0.2)
	t.check(got == "parry" and spar.last_right and spar.right == 1, "a guard on seeing the light is a parry (%s)" % got)
	await t.frames(2)
	t.check(room.caller.visible and room.caller.text.begins_with("PARRY") and room.board.text.contains("TRY 1 OF 15    RIGHT 1"),
			"the partner says so, and the board counts it (%s)" % room.caller.text)
	got = await _try(t, spar, 0.0)
	t.check(got == "early" and not spar.last_right and spar.last_note.ends_with("too soon"),
			"one with its start is early, and by how much (%s, %s)" % [got, spar.last_note])
	got = await _try(t, spar, -1.0, 0.1)
	var by := spar.last_note.to_float()
	t.check(got == "late" and by > 0.05 and by < 0.2, "one after it lands is late, and by how much (%s, %s)" % [got, spar.last_note])
	got = await _try(t, spar, -1.0)
	t.check(got == "hit" and spar.tries == 4 and spar.right == 1, "no guard is a plain hit (%s, %d of %d)" % [got, spar.right, spar.tries])
	t.check(room.board.text.contains("TRY 4 OF 15") and me.health.health < me.health.max_health, "the board keeps count, and the hit is a real one")
	got = await _try(t, spar, -1.0, -1.0, 0.2)
	t.check(got == "dodged" and spar.last_right, "a roll through it counts (%s)" % got)
	me.cmd.secondary = true
	var before := spar.answers
	await t.frames(120)
	t.check(spar.hint == "Lower your guard" and spar.answers == before, "it never throws at a guard already up")
	me.cmd.secondary = false
	await _put_away(t, room, me)
	t.check(room.sparring == null and room.last.begins_with("Sparring done"), "putting the weapon away ends it, with the score (%s)" % room.last)
	await t.frames(60)
	t.check(me.health.health == me.health.max_health and me.health.min_health == 0.0 and room.partner.active_weapon_index == -1,
			"you are whole again and the partner puts its weapon away")


## Every weapon the partner may hold reaches you, and can be parried.
static func _light_weapons(t: Node, room: SparRoom, me: Actor) -> void:
	for id: String in Sparring.WEAPONS:
		var spar := await _start(t, room, me, "light", id)
		var clean := await _try(t, spar, -1.0)
		var blade := Sparring.blade_of(spar.partner)
		var lands := blade.light_windup + blade.light_tell
		var parried := await _try(t, spar, maxf(lands - 0.08, 0.0))
		t.check(blade.item_id == id and clean == "hit" and parried == "parry", "%s: %s, then %s" % [id, clean, parried])
		await _put_away(t, room, me)


static func _heavy(t: Node, room: SparRoom, me: Actor) -> void:
	var spar := await _start(t, room, me, "heavy", "hammer_breaker")
	var blade := Sparring.blade_of(spar.partner)
	var lands := blade.hold_time + blade.heavy_windup
	var got := await _try(t, spar, lands - 0.1)
	t.check(got == "parry", "a hammer's heavy, waited for, is a parry (%s)" % got)
	got = await _try(t, spar, 0.0)
	t.check(got == "early", "and guarded from its start is early (%s, %s)" % [got, spar.last_note])
	got = await _try(t, spar, -1.0)
	t.check(got == "hit" and me.health.health >= 1.0 and not me.is_dead, "its full weight never ends the set (%s)" % got)
	got = await _try(t, spar, lands - 0.1)
	t.check(got == "parry" and me.health.health == me.health.max_health, "each try starts from full health (%s)" % got)
	await _put_away(t, room, me)


static func _kick(t: Node, room: SparRoom, me: Actor) -> void:
	var spar := await _start(t, room, me, "kick")
	var got := await _try(t, spar, 0.1)
	t.check(got == "guarded" and not spar.last_right, "a guard against a kick is the wrong answer (%s)" % got)
	got = await _try(t, spar, -1.0, -1.0, 0.25)
	t.check(got in ["dodged", "clear"] and spar.last_right, "a roll is a right one (%s)" % got)
	await _put_away(t, room, me)


static func _feint(t: Node, room: SparRoom, me: Actor) -> void:
	var spar := await _start(t, room, me, "feint")
	spar.tries_most = 100
	var called := {}
	for i in 24:
		var got := await _try(t, spar, 0.3 if i % 2 == 0 else -1.0)
		called[got] = int(called.get(got, 0)) + 1
		if called.has("fooled") and called.has("held") and called.has("hit"):
			break
	t.check(called.has("fooled") and called.has("held") and called.has("hit"),
			"some heavies are let go and some are not: guard at one and you are fooled, wait and you are not (%s)" % [called])
	await _put_away(t, room, me)


## Blow after blow drives you back to the wall: the partner follows
## wherever that is in the room, and never just stands there.
static func _driven_back(t: Node, room: SparRoom, me: Actor) -> void:
	var spar := await _start(t, room, me, "heavy")
	var thrown := 0
	for i in 8:
		var before := spar.answers
		await _try(t, spar, -1.0)
		thrown += int(spar.answers > before)
	var back := me.global_position.distance_to(spar.mark)
	t.check(thrown == 8 and back > 3.0, "driven back, it keeps coming (%d of 8, %.1f m from its mark)" % [thrown, back])
	me.global_position = room.base.to_global(room.base.spar_middle() + Vector3(8.4, 0.05, -11.2))
	await t.frames(60)
	var got := await _try(t, spar, -1.0)
	t.check(got == "hit" and spar.answers == 9, "and into a far corner (%s, %d answers)" % [got, spar.answers])
	await _put_away(t, room, me)


static func _whole_set(t: Node, room: SparRoom, me: Actor) -> void:
	var spar := await _start(t, room, me, "mixed")
	spar.tries_most = 3
	for i in 3:
		await _try(t, spar, -1.0)
	await t._wait_until(func() -> bool: return room.sparring == null, 240)
	t.check(room.sparring == null and spar.tries == 3 and room.last.contains("of 3 right"), "a set ends by itself (%s)" % room.last)


## Your blade never hurts a guest standing in the way, nor theirs you.
static func _nobody_else(t: Node, base: HomeBase) -> void:
	var guest := base.add_guest("g1", "Bo", ["blade_scrap"] as Array[String])
	await _start(t, base.spar, base.player, "light")
	var full := guest.health.health
	t.check(not Combat.deal(guest, DamageInfo.make(30.0, base.player, "melee", guest.global_position)) and guest.health.health == full
			and not Combat.deal(base.player, DamageInfo.make(30.0, guest, "melee", base.player.global_position)),
			"only the two in the set can be hurt, never a guest")
	Combat.deal(base.spar.partner, DamageInfo.make(9999.0, base.player, "melee", base.spar.partner.global_position))
	t.check(not base.spar.partner.is_dead and base.spar.partner.health.health >= 1.0, "and nobody dies of it")
	base.remove_guest("g1")


static func _leaving(t: Node, base: HomeBase) -> void:
	var me := base.player
	me.global_position = base.to_global(Vector3(0, 0.1, -base.range_from() - 4.0))
	await t.frames(3)
	t.check(base.spar.sparring == null and not me.guns_locked and base.spar.partner != null, "walking out ends the set")
	me.global_position = base.to_global(base.spawn_point)
	await t.frames(3)
	t.check(base.spar.partner == null and me.fire_safe and not base.spar.visible, "and the partner is gone once you leave the range")


static func _fists(t: Node) -> void:
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(5)
	base.player.global_position = base.to_global(base.spar_middle() + Vector3(-2.2, 0.1, 0))
	await t.frames(3)
	var spar := await _start(t, base.spar, base.player, "light")
	await t.frames(20)
	var got := await _try(t, spar, 0.2)
	t.check(got == "parry", "someone with no blade spars with bare fists (%s)" % got)
	base.queue_free()
	await t.frames(2)


static func _visiting(t: Node) -> void:
	var base := HomeBase.new()
	base.read_only = true
	base.owner_name = "Bo"
	base.wear = KIT
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(5)
	base.player.global_position = base.to_global(base.spar_middle() + Vector3(0, 0.1, 0))
	await t.frames(3)
	base.spar.start()
	t.check(base.spar.partner == null and base.spar.sparring == null and not "[F]" in base.spar.plates[0].get_prompt(),
			"in a base you visit there is no partner to use")
	base.queue_free()
	await t.frames(2)
