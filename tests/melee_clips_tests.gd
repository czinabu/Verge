extends RefCounted
## The hand-keyed sword clips (`MeleeClips`, made in Blender by
## `tools/blender/build_clips.py`): each body build has the set, a swing's
## frame follows the weapon's own phases, and on a person holding a blade
## the clip has the trunk and arms through a cut and a guard, the weapon in
## the clip's hand, and lets go after.

const MeleeClips := preload("res://core/visual/melee_clips.gd")
const CLIPS := ["Verge_Sword_Light_R", "Verge_Sword_Light_L", "Verge_Sword_Overhead", "Verge_Sword_Heavy",
		"Verge_Sword_Guard_R", "Verge_Sword_Guard_L", "Verge_Sword_Guard_Up", "Verge_Sword_Parry"]


static func run(t: Node) -> void:
	print("Hand-keyed sword clips")
	for build: String in ["m", "f", "rm", "rf"]:
		var found: Dictionary = Look.melee_clips("sword", build)
		var all := not found.is_empty()
		for clip_name: String in CLIPS:
			all = all and found["anims"].has(clip_name) and found["marks"].has(clip_name)
		t.check(all, "body build '%s' has every sword clip and its marks" % build)
	var m := {"lead": 8, "hit": 12, "follow_end": 17}
	t.check(is_equal_approx(MeleeClips.swing_frame(m, 0.0), 8.0) and is_equal_approx(MeleeClips.swing_frame(m, 0.5), 12.0)
			and is_equal_approx(MeleeClips.swing_frame(m, 1.0), 17.0),
			"a swing's arc lands the clip's lead, hit and follow-through marks")
	var rising := true
	var last := -1.0
	for i in 21:
		var f := MeleeClips.swing_frame(m, i / 20.0)
		rising = rising and f >= last
		last = f
	t.check(rising, "the clip only runs forward through a swing")

	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap", "rifle_carbine"])
	await t.frames(10)
	var p := raid.player
	p.weapons_locked = false
	var blade: MeleeWeapon = null
	for i in p.weapons.size():
		if p.weapons[i] is MeleeWeapon:
			blade = p.weapons[i]
			p._draw_weapon(i)
	await t.frames(30)
	var skin := p.get_node_or_null("Skin")
	var clips: Node = skin.get("clips") if skin != null else null
	t.check(clips != null, "a person's body builds the sword clips")
	if clips == null or blade == null:
		Look.enabled = false
		raid.queue_free()
		return
	t.check(clips.covers(blade), "the clips show a one-handed blade's slashes")
	blade.light_stamina = 0.0
	blade.combo_step = 0
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	var seen := {}
	var held := 0.0
	var at_hit := false
	for i in 40:
		await t.frames(1)
		if clips.clip != "":
			seen[clips.clip] = true
		held = maxf(held, clips.weight)
		if blade.swing_arc() >= 0.45 and blade.swing_arc() <= 0.6 and clips.weight > 0.99:
			at_hit = at_hit or absf(clips.frame - 12.0) < 1.5
	t.check(seen.has("Verge_Sword_Light_R") and held > 0.99, "a light from the right plays its clip in full")
	t.check(at_hit, "the clip's hit frame shows as the blow lands")
	await t.frames(40)
	t.check(clips.weight <= 0.0 and skin.arm.clip_weight <= 0.0, "the clip lets the body go once the blade is ready again")
	p.cmd.secondary = true
	await t.frames(30)
	t.check(String(clips.clip).begins_with("Verge_Sword_Guard") and clips.weight > 0.99, "a held guard shows its clip")
	p.cmd.secondary = false
	await t.frames(40)
	# A gun in hand: the clips stay out of it.
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			p._draw_weapon(i)
	await t.frames(30)
	t.check(clips.weight <= 0.0, "a gun in hand leaves the clips out")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
