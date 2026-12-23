extends RefCounted
## A gun's own moving parts and its reload's sounds (`GunAction`,
## `ReloadCues`, `Gun.reload_step`): slides and bolts go back and home
## within the gun's own firing gap and stay back on an empty magazine, a
## slide takes its sights along, the pump carries the off hand's hold, the
## revolver's hammer and cylinder work, everything ends exactly where the
## model had it, each part of a reload is heard once, in the hand's order,
## and none of it changes a gun's rate or how long its reload takes.

const Action := preload("res://core/visual/gun_action.gd")
const Cues := preload("res://core/combat/reload_cues.gd")
const Motion := preload("res://core/visual/reload_motion.gd")
const TICK := 1.0 / 60.0

## Each gun, the kind of action it has and the part to watch.
const GUNS := {"pistol_service": ["slide", "Slide"], "pistol_machine": ["slide", "Slide"],
		"rifle_carbine": ["bolt", "ChargeHandle"], "dmr_longshot": ["bolt", "ChargeHandle"],
		"smg_stinger": ["bolt", "Bolt"], "rifle_scrap": ["bolt", "Bolt"],
		"shotgun_breacher": ["pump", "Pump"], "pistol_hand_cannon": ["revolver", "Hammer"]}


static func run(t: Node) -> void:
	print("Gun action: slides, bolts, pump, cylinder, reload sounds")
	var was := Look.enabled
	Look.enabled = true
	for id: String in GUNS:
		_check_shot(t, id)
	_check_slide_rides(t)
	_check_revolver(t)
	Look.enabled = was
	_check_steps(t)
	_check_trips(t)
	await _check_reloads(t)
	await _check_body(t)


## A gun with its real model on, out of any hand.
static func _dressed(t: Node, id: String) -> Gun:
	var gun := Gun.new()
	gun.item_id = id
	var stats: Dictionary = ItemDB.get_item(id)["stats"]
	for key: String in ["fire_interval", "mag_size", "ammo_in_mag", "fx", "reload_time"]:
		if stats.has(key):
			gun.set(key, stats[key])
	gun.reserve_ammo = 60
	t.add_child(gun)
	gun.visual = Node3D.new()
	t.add_child(gun.visual)
	gun.visual.add_child(Look.weapon_model(gun))
	return gun


static func _part(gun: Gun, name: String) -> Node3D:
	return gun.visual.find_child(name, true, false) as Node3D


static func _free(gun: Gun) -> void:
	gun.visual.queue_free()
	gun.queue_free()


static func _check_shot(t: Node, id: String) -> void:
	var gun := _dressed(t, id)
	var action := Action.new()
	var part := _part(gun, GUNS[id][1])
	var home := part.global_transform
	action.step(gun, -1.0, TICK)
	t.check(action.kind == GUNS[id][0], "%s works as a %s (%s)" % [id, GUNS[id][0], action.kind])
	var trigger := _part(gun, "TriggerBlade")
	var rest := trigger.global_transform
	var most := 0.0
	var pulled := 0.0
	var last := 0.0
	var since := 0.0
	# The ticks before the gun can fire again.
	var gap := ceilf(gun.fire_interval / TICK) * TICK - TICK * 0.5
	while since < gap or since < 0.12:
		gun._since_fire = since
		action.step(gun, -1.0, TICK)
		if since < gap:
			last = action.back
			most = maxf(most, action.back)
		pulled = maxf(pulled, trigger.global_basis.x.angle_to(rest.basis.x))
		since += TICK
	t.check(pulled > 0.2, "%s's trigger is pulled (%.2f rad)" % [id, pulled])
	if action.kind != "revolver":
		t.check(most > action.reach() * 0.8 and last < action.reach() * 0.25,
				"%s: back %.0f mm and home again before the next round (%.0f mm left)" % [id, most * 1000.0, last * 1000.0])
	gun._since_fire = 5.0
	for i in 60:
		action.step(gun, -1.0, TICK)
	if action.kind != "revolver":
		t.check(part.global_transform.is_equal_approx(home) and trigger.global_transform.is_equal_approx(rest),
				"%s settles exactly where its model has it" % id)
	# Out of rounds: a slide or a bolt stays back until a reload lets it home.
	gun.ammo_in_mag = 0
	action.step(gun, -1.0, TICK)
	var open: bool = action.back > action.reach() * 0.8
	t.check(open == (action.kind in ["slide", "bolt"]), "%s %s open when empty" % [id, "stands" if action.kind in ["slide", "bolt"] else "does not stand"])
	action.step(gun, 0.95, TICK)
	t.check(action.back < 0.001, "%s is home after the reload has worked it" % id)
	# Out of the hand, everything goes back.
	action.step(null, -1.0, TICK)
	t.check(part.global_transform.is_equal_approx(home), "%s put away is as the model has it" % id)
	_free(gun)


## The pistol's sights and lit lines ride its slide; its barrel does not.
static func _check_slide_rides(t: Node) -> void:
	var gun := _dressed(t, "pistol_service")
	var action := Action.new()
	action.step(gun, -1.0, TICK)
	var riders := ["Slide", "IronFront", "IronFrontDot", "IronRear", "LineL", "LineR"]
	var was := {}
	for name: String in riders + ["Barrel", "Frame"]:
		was[name] = _part(gun, name).global_position
	gun._since_fire = action.cycle * 0.4
	action.step(gun, -1.0, TICK)
	var together := true
	for name: String in riders:
		together = together and (_part(gun, name).global_position - was[name]).is_equal_approx(Vector3(0, 0, action.back))
	t.check(together and action.back > 0.02, "the slide's sights and lines go straight back with it (%.0f mm)" % (action.back * 1000.0))
	t.check(_part(gun, "Barrel").global_position == was["Barrel"] and _part(gun, "Frame").global_position == was["Frame"],
			"its barrel and frame stay put")
	_free(gun)


static func _check_revolver(t: Node) -> void:
	var gun := _dressed(t, "pistol_hand_cannon")
	var action := Action.new()
	action.step(gun, -1.0, TICK)
	var cylinder := _part(gun, "Cylinder")
	var home := cylinder.global_transform
	t.check(is_equal_approx(action._cocked, 1.0), "a loaded revolver stands cocked")
	gun._since_fire = 0.05
	action.step(gun, -1.0, TICK)
	t.check(action._cocked < 0.01, "the shot drops its hammer")
	var turned := 0.0
	var since := 0.05
	while since < gun.fire_interval:
		gun._since_fire = since
		action.step(gun, -1.0, TICK)
		turned = maxf(turned, cylinder.global_basis.y.angle_to(home.basis.y))
		since += TICK
	t.check(turned > deg_to_rad(40.0) and cylinder.global_transform.is_equal_approx(home) and action._cocked > 0.99,
			"the cylinder turns to the next round and the hammer is cocked before it can fire again (%.0f degrees)" % rad_to_deg(turned))
	action.step(gun, 0.4, TICK)
	t.check(cylinder.global_position.distance_to(home.origin) > 0.03, "reloading, its cylinder stands open")
	_free(gun)


## Every kind's sounds run in the hand's order and have a voice.
static func _check_steps(t: Node) -> void:
	for kind: String in Sfx.RELOAD_VOICES:
		for empty: bool in [false, true]:
			var last := 0.0
			var good := true
			for step: Array in Cues.steps(kind, empty, 6):
				good = good and float(step[0]) > last and float(step[0]) < 0.95 and step[1] in Sfx.RELOAD_VOICES[kind]
				last = step[0]
				var file := "%sreload_%s_%s_1.ogg" % [Sfx.WEAPON_DIR, kind, step[1]]
				good = good and ResourceLoader.exists(file)
			t.check(good, "%s, %s: its reload's sounds run in order and each has its own" % [kind, Cues.mood(empty)])
	for fx: String in ShotFx.FAMILIES:
		t.check(Sfx.RELOAD_VOICES.has(Cues.kind_of(fx)), "a %s gun has a reload of its own to be heard" % fx)


## The shotgun: as many shells as it lacks, two a trip at most.
static func _check_trips(t: Node) -> void:
	for rounds in range(1, 8):
		for empty: bool in [false, true]:
			var shells := Cues.steps("shotgun", empty, rounds).filter(func(s: Array) -> bool: return s[1] == "shell").size()
			var keys := Cues.keys("shotgun", empty, rounds)
			var forward := true
			for i in range(1, keys.size()):
				forward = forward and float(keys[i][0]) >= float(keys[i - 1][0])
			t.check(shells == mini(rounds, Cues.HANDFUL * Cues.MOST_TRIPS) and forward and keys[-1] == [1.0, "fore"],
					"%d missing: %d shells heard going in, the hand's way runs forward" % [rounds, shells])


## A real reload on the clock: each step once, the time unchanged, and a
## reload cut off is heard no further.
static func _check_reloads(t: Node) -> void:
	for id: String in ["pistol_service", "shotgun_breacher", "pistol_hand_cannon"]:
		var gun := _dressed(t, id)
		var heard: Array[String] = []
		gun.reload_step.connect(func(step: String) -> void: heard.append(step))
		gun.ammo_in_mag = 0
		gun.start_reload()
		var time := 0.0
		while gun.is_reloading() and time < 5.0:
			gun.tick(TICK)
			time += TICK
		var want: Array[String] = []
		for step: Array in Cues.steps(Cues.kind_of(gun.fx), true, gun.mag_size):
			want.append(step[1])
		t.check(heard == want, "%s from empty is heard as %s (%s)" % [id, want, heard])
		t.check(absf(time - gun.reload_time) <= TICK * 1.5 and gun.ammo_in_mag == gun.mag_size,
				"%s still takes its own %.1f s to load" % [id, gun.reload_time])
		heard.clear()
		gun.ammo_in_mag = 1
		gun.start_reload()
		gun.tick(gun.reload_time * 0.2)
		var so_far := heard.size()
		gun._reload_left = 0.0
		for i in 60:
			gun.tick(TICK)
		t.check(heard.size() == so_far, "%s: a reload cut off is heard no further" % id)
		_free(gun)
	await t.frames(1)


## On a body: the pump takes the off hand's hold back with it, and a shell
## is in the fist on its way to the tube.
static func _check_body(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["shotgun_breacher"])
	await t.frames(30)
	var p := raid.player
	p.weapons_locked = false
	p.guns_locked = false
	p.protected_left = 0.0
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun and (p.weapons[i] as Gun).item_id == "shotgun_breacher":
			gun = p.weapons[i]
			p.active_weapon_index = i
	var skin := p.get_node_or_null("Skin")
	var arm: Object = skin.arm if skin != null else null
	t.check(gun != null and arm != null, "a dressed body holds the shotgun")
	if gun == null or arm == null:
		Look.enabled = was
		raid.queue_free()
		return
	await t.frames(60)
	var hold := gun.visual.get_node_or_null("ForeGrip") as Node3D
	if hold == null:
		hold = gun.visual.get_node_or_null("Model/ForeGrip") as Node3D
	if hold == null:
		hold = gun.visual.find_child("ForeGrip", true, false) as Node3D
	var model := gun.visual.get_node("Model") as Node3D
	var rest := model.global_transform.affine_inverse() * hold.global_position
	gun.ammo_in_mag = 3
	gun._fire()
	var moved := 0.0
	var hand := 0.0
	var off := (gun.visual.global_transform.affine_inverse() * (arm._off_target as Node3D).global_position).z
	for i in 40:
		await t.frames(1)
		moved = maxf(moved, (model.global_transform.affine_inverse() * hold.global_position).distance_to(rest))
		hand = maxf(hand, (gun.visual.global_transform.affine_inverse() * (arm._off_target as Node3D).global_position).z - off)
	t.check(moved > 0.04, "the pump carries the off hand's hold back (%.0f mm)" % (moved * 1000.0))
	t.check(hand > 0.03, "and the off hand goes with it (%.0f mm)" % (hand * 1000.0))
	await t.frames(20)
	gun.start_reload()
	var most := 0
	while gun.is_reloading():
		await t.frames(1)
		var shown := 0
		for shell: Variant in arm.reload_motion._carried:
			if is_instance_valid(shell) and (shell as Node3D).visible:
				shown += 1
		most = maxi(most, shown)
	t.check(most == 2, "shells ride in the fist to the tube, two at a time (%d)" % most)
	await t.frames(3)
	t.check(arm.reload_motion._carried.is_empty(), "and none are left after")
	Look.enabled = was
	raid.queue_free()
	await t.frames(2)
