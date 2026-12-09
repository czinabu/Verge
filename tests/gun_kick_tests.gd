extends RefCounted
## Checks for the kick with a gun in hand and the slide's combos (DESIGN.md
## "Quick melee with a gun in hand"; melee.md, the kick): V with a gun kicks
## with the body's own fists and cancels a reload, the gun is held through
## the windup and free once it lands, a kick started in a slide is a quicker
## slide kick that drives the foe on, and hipfire out of a slide spreads
## less. On the Test Range. `-- --only gun_kick` runs just these.


static func run(t: Node) -> void:
	print("Gun kick and slide combos")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	await t.frames(20)
	var p := raid.player
	p.weapons_locked = false
	p.guns_locked = false
	p.fire_safe = false
	p.protected_left = 0.0
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			gun = p.weapons[i]
			p.active_weapon_index = i
			break
	t.check(gun != null and p.fists != null, "the player holds a gun and has fists to kick with")
	if gun == null or p.fists == null:
		raid.queue_free()
		return
	var marker: Node3D = raid._map_nodes("spawn_bot")[0]
	var foe := raid._add_bot(marker)
	foe.get_node("Brain").set_physics_process(false)
	foe.thin(1)
	for w in foe.weapons:
		w.queue_free()
	foe.weapons.clear()
	foe.active_weapon_index = -1
	await _stand(t, p, foe, 1.8)
	var feet := p.fists

	# V with a gun in hand kicks, and cuts the reload off with its rounds unloaded.
	gun.ammo_in_mag = 3
	gun.reserve_ammo = 90
	gun.start_reload()
	await t.frames(6)
	t.check(gun.is_reloading(), "the reload is under way")
	var health_before := foe.health.health + foe.health.armor
	p.stamina = p.max_stamina
	p.cmd.kick_pressed = true
	await t.frames(1)
	p.cmd.kick_pressed = false
	t.check(not gun.is_reloading() and gun.ammo_in_mag == 3, "the kick cancels the reload, no rounds loaded")
	t.check(p.kicking_weapon() == feet and feet.is_winding_up() and not feet.slide_kicking,
			"the body's own fists kick for the gun")
	t.check(p.stamina < p.max_stamina, "the kick costs stamina")
	# The gun is held through the windup: the trigger does nothing.
	p.cmd.primary = true
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	await t.frames(2)
	p.cmd.primary = false
	t.check(gun.ammo_in_mag == 3, "no shot goes off while the leg winds up")
	await t.frames(int(feet.kick_windup * 60.0) + 4)
	t.check(foe.health.health + foe.health.armor < health_before, "the kick lands on the foe in front")
	t.check(not feet.is_winding_up() and p.kicking_weapon() == feet, "landed, the leg is still coming back")
	# Once it lands the gun fires again, through the leg's recovery.
	p.cmd.primary = true
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	await t.frames(2)
	p.cmd.primary = false
	t.check(gun.ammo_in_mag < 3, "the gun fires as soon as the kick has landed")
	await t.frames(60)
	t.check(p.kicking_weapon() == null, "the kick is over")

	# Hipfire out of a slide spreads less than at the same pace on foot.
	gun._bloom = 0.0
	p.velocity = Vector3(0, 0, -p.sprint_speed)
	var running := gun.current_spread_deg()
	p.slide_left = 0.5
	var sliding := gun.current_spread_deg()
	p.slide_left = 0.0
	p.velocity = Vector3.ZERO
	var want := running - gun.move_spread_deg * (1.0 - gun.slide_spread_mult) * gun._steadiness()
	t.check(sliding < running and absf(sliding - want) < 0.05,
			"a slide shot spreads less (%.2f against %.2f on foot)" % [sliding, running])

	# A kick started in a slide is a slide kick: quicker, and it drives the foe on.
	await _stand(t, p, foe, 3.2)
	p.stamina = p.max_stamina
	p.slide_left = p.slide_time
	p._slide_dir = Vector3.FORWARD
	p._slide_from = p.slide_speed
	await t.frames(1)
	t.check(p.is_sliding(), "the player is sliding")
	p.cmd.kick_pressed = true
	await t.frames(1)
	p.cmd.kick_pressed = false
	t.check(feet.slide_kicking and feet.is_winding_up() and feet.kick_time() < feet.kick_windup + feet.kick_recover,
			"a kick in a slide is a slide kick, with a shorter windup")
	var foe_from := foe.global_position
	health_before = foe.health.health + foe.health.armor
	await t.frames(int(feet.slide_kick_windup * 60.0) + 3)
	t.check(foe.health.health + foe.health.armor < health_before, "the slide kick lands")
	t.check(foe.stagger_left > 0.0, "it knocks the foe off balance, guard or none")
	await t.frames(10)
	var pushed := (foe.global_position - foe_from)
	t.check(pushed.z < -0.3, "it drives the foe on along the slide (%.2f m)" % -pushed.z)
	await t.frames(60)

	# A blade's kick in a slide is the same slide kick.
	var blade := MeleeWeapon.new()
	p.equip_weapon(blade)
	p.active_weapon_index = p.weapons.size() - 1
	await _stand(t, p, foe, 3.2)
	p.stamina = p.max_stamina
	p.slide_left = p.slide_time
	p._slide_dir = Vector3.FORWARD
	p._slide_from = p.slide_speed
	await t.frames(1)
	p.cmd.kick_pressed = true
	await t.frames(1)
	p.cmd.kick_pressed = false
	t.check(blade.slide_kicking and p.kicking_weapon() == blade, "a blade in hand slide kicks itself")
	raid.queue_free()
	await t.frames(2)


## Stands the player still on open ground, the foe `gap` m in front.
static func _stand(t: Node, p: Actor, foe: Actor, gap: float) -> void:
	p.global_position = Vector3(0, 0.1, 20.0)
	p.velocity = Vector3.ZERO
	p.slide_left = 0.0
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	p.cmd.move = Vector2.ZERO
	foe.global_position = p.global_position + Vector3(0, 0, -gap)
	foe.velocity = Vector3.ZERO
	foe.stagger_left = 0.0
	foe.health.health = foe.health.max_health
	await t.frames(20)
