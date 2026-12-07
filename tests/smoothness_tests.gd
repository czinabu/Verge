extends RefCounted
## Smoothness & continuity checks for Track 2 (`melee-and-fps-smoothness`):
##   1. Swap -> ADS gating (`ActionPose.drawing`).
##   2. Reload-from-carry continuity (`WeaponArm` carry/reload blend).
##   3. Off-hand finger curl during reloads (`ReloadMotion.grip_curl`).
##   4. Dressed `Gun._fire()` leaves legacy 60 Hz model kick at 0.
##   5. 1P ADS keeps half-amplitude `_punch` rather than wiping it at `up == 1.0`.
##   6. Non-clip melee moving attacks do not freeze legs in `"attack"` and
##      feints/staggers cancel `_attack_left`.
##   7. Short melee holds (`charge < charge_heavy_from`) preview the light windup;
##      fists `ready` releases while crouched or airborne.

const ActorScript := preload("res://core/actor/actor.gd")
const GunScript := preload("res://core/combat/gun.gd")
const MeleeClips := preload("res://core/visual/melee_clips.gd")
const PlayerController := preload("res://core/player/player_controller.gd")
const ReloadMotion := preload("res://core/visual/reload_motion.gd")


static func run(t: Node) -> void:
	print("FPS & melee smoothness")
	await _check_gun_smoothness(t)
	await _check_melee_smoothness(t)


static func _check_gun_smoothness(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", "pistol_service"])
	await t.frames(10)
	var p: Actor = raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	var gun := p.weapons[0] as Gun
	t.check(gun != null, "range equips a primary gun")
	if gun == null:
		Look.enabled = false
		raid.queue_free()
		await t.frames(2)
		return

	# Dressed Gun._fire leaves legacy physics-tick visual offset at zero.
	p._draw_weapon(0)
	await t.frames(35)
	if gun.visual != null:
		gun.visual.visible = true
	var was_ammo := gun.ammo_in_mag
	gun.ammo_in_mag = maxi(gun.ammo_in_mag, 5)
	gun._fire()
	t.check(gun.visual == null or (is_zero_approx(gun.visual.position.z) and is_zero_approx(gun.visual.rotation.x)),
			"dressed Gun._fire skips legacy 60 Hz visual offset")
	gun.ammo_in_mag = was_ammo

	# Swap -> ADS gating: ActionPose.drawing blocks premature ADS ramp while drawing.
	var pose := ActionPose.of(p)
	pose.drawing = true
	p.cmd.secondary = true
	gun._aiming = true
	t.check(not pose.ads_wanted(gun), "ads_wanted stays false while drawing from holster")
	pose.drawing = false
	t.check(pose.ads_wanted(gun), "ads_wanted turns true once draw finishes")
	p.cmd.secondary = false
	gun._aiming = false

	# 1P ADS preserves half-amplitude shot _punch.
	var pc := PlayerController.new()
	pc.setup(p)
	t.add_child(pc)
	pc.view_mode = PlayerController.ViewMode.FIRST
	pc._cam_dist = 0.0
	pc._open_reach = 0.0
	await t.frames(5)
	p.cmd.secondary = true
	gun._aiming = true
	for _i in 30:
		await t.frames(1)
	pc._punch = Vector2(0.02, -0.02)
	await t.frames(1)
	t.check(absf(pc.camera.global_basis.get_euler().z) > 0.002 or pc._ads_punch.length() > 0.001,
			"1P ADS retains shot punch rather than overwriting it")
	p.cmd.secondary = false
	gun._aiming = false
	pc.queue_free()
	await t.frames(2)

	# Reload-from-carry continuity & off-hand finger curl.
	var skin := p.get_node_or_null("Skin")
	var arm = skin.arm if skin != null else null
	t.check(arm != null and arm.reload_motion != null, "actor has WeaponArm and ReloadMotion")
	if arm != null and arm.reload_motion != null:
		var rm: ReloadMotion = arm.reload_motion
		p.velocity = p.global_basis * Vector3(0, 0, -p.sprint_speed)
		await t.frames(15)
		gun.ammo_in_mag = 1
		gun.start_reload()
		var curls: Array[float] = []
		var jumps: float = 0.0
		var prev := Vector3.INF
		for _i in 25:
			await t.frames(1)
			var cur := (arm._target as Node3D).global_position
			if prev != Vector3.INF:
				jumps = maxf(jumps, prev.distance_to(cur))
			prev = cur
			curls.append(rm.grip_curl())
		var max_curl := 0.0
		for c: float in curls:
			max_curl = maxf(max_curl, c)
		t.check(max_curl >= 0.8, "reload_motion.grip_curl closes off-hand fingers cleanly (%.2f)" % max_curl)
		t.check(jumps < 0.25, "reload-from-carry transitions smoothly without large single-frame target snap (%.3f m)" % jumps)
	p.velocity = Vector3.ZERO
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _check_melee_smoothness(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["axe_splitter", "blade_scrap"])
	await t.frames(10)
	var p: Actor = raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	var axe := p.weapons[0] as MeleeWeapon
	var blade := p.weapons[1] as MeleeWeapon
	p._draw_weapon(0)
	await t.frames(35)
	var skin := p.get_node_or_null("Skin")
	var clips: Node = skin.get("clips") if skin != null else null

	# Non-clip melee moving attack never freezes legs in legacy "attack".
	p.set_physics_process(false)
	p.velocity = p.global_basis * Vector3(0, 0, -p.walk_speed)
	axe.light_stamina = 0.0
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	await t.frames(6)
	t.check(skin._attack_left <= 0.0, "non-clip melee moving attack keeps locomotion active instead of legacy attack lock")

	# Non-clip melee standing stagger cancels _attack_left immediately.
	p.set_physics_process(true)
	p.velocity = Vector3.ZERO
	await t.frames(25)
	axe.light_stamina = 0.0
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	await t.frames(3)
	p.stagger(0.4, true)
	await t.frames(2)
	t.check(skin._attack_left <= 0.0, "stagger cancels legacy attack clip timer cleanly")
	p.stagger_left = 0.0

	# Short tap-hold previews light clip rather than heavy whiplash.
	p._draw_weapon(1)
	await t.frames(35)
	blade.light_stamina = 0.0
	blade.heavy_stamina = 0.0
	blade._charge = 0.05
	blade.attack_dir = MeleeWeapon.Dir.RIGHT
	var short_want: Array = clips.wanted(blade, 1.0 / 60.0)
	t.check(short_want.size() == 2 and String(short_want[0]) == "Verge_Sword_Light_R",
			"brief LMB hold previews light windup rather than heavy clip (%s)" % str(short_want))
	blade._charge = -1.0

	# Fists ready releases when crouched or airborne.
	p.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(3)
	p.cmd.switch_weapon = -1
	await t.frames(30)
	var fists := p.fists
	p.crouched = true
	var crouch_want: Array = clips.wanted(fists, 1.0 / 60.0)
	t.check(crouch_want.is_empty(), "fists ready stance releases while crouched (%s)" % str(crouch_want))
	p.crouched = false
	p.airborne_time = 0.25
	var air_want: Array = clips.wanted(fists, 1.0 / 60.0)
	t.check(air_want.is_empty(), "fists ready stance releases while airborne (%s)" % str(air_want))
	p.airborne_time = 0.0

	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
