extends RefCounted
## The hand-keyed sword clips (`MeleeClips`, made in Blender by
## `tools/blender/build_clips.py`): each body build has the set, a swing's
## frame follows the weapon's own phases, and on a person holding a blade
## the clip has the trunk and arms through a cut and a guard, the weapon in
## the clip's hand, and lets go after. The bare hands have a set of their
## own (`clips/fists.py`): a combo's jab, cross and hook, the haymaker, a
## string's two endings, the stance and the high guard.

const MeleeClips := preload("res://core/visual/melee_clips.gd")
const CLIPS := ["Verge_Sword_Light_R", "Verge_Sword_Light_L", "Verge_Sword_Overhead", "Verge_Sword_Heavy",
		"Verge_Sword_Opener", "Verge_Sword_Finish", "Verge_Sword_Ready",
		"Verge_Sword_Guard_R", "Verge_Sword_Guard_L", "Verge_Sword_Guard_Up", "Verge_Sword_Parry"]
const FIST_CLIPS := ["Verge_Fists_Jab", "Verge_Fists_Cross", "Verge_Fists_Hook", "Verge_Fists_Haymaker",
		"Verge_Fists_Opener", "Verge_Fists_Body", "Verge_Fists_Ready", "Verge_Fists_Guard", "Verge_Fists_Parry"]


static func run(t: Node) -> void:
	print("Hand-keyed sword clips")
	for build: String in ["m", "f", "rm", "rf"]:
		var found: Dictionary = Look.melee_clips("sword", build)
		var all := not found.is_empty()
		for clip_name: String in CLIPS:
			all = all and found["anims"].has(clip_name) and found["marks"].has(clip_name)
		t.check(all, "body build '%s' has every sword clip and its marks" % build)
		var fists: Dictionary = Look.melee_clips("fists", build)
		var every := not fists.is_empty()
		for clip_name: String in FIST_CLIPS:
			every = every and fists["anims"].has(clip_name) and fists["marks"].has(clip_name)
		t.check(every, "body build '%s' has every fist clip and its marks" % build)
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
	var hit_frame := float(Look.melee_clips("sword", "m")["marks"]["Verge_Sword_Light_R"]["hit"])
	for i in 40:
		await t.frames(1)
		if clips.clip != "":
			seen[clips.clip] = true
		held = maxf(held, clips.weight)
		if blade.swing_arc() >= 0.45 and blade.swing_arc() <= 0.6 and clips.weight > 0.99:
			at_hit = at_hit or absf(clips.frame - hit_frame) < 1.5
	t.check(seen.has("Verge_Sword_Light_R") and held > 0.99, "a light from the right plays its clip in full")
	t.check(at_hit, "the clip's hit frame shows as the blow lands")
	await t.frames(150)
	t.check(clips.weight <= 0.0 and skin.arm.clip_weight <= 0.0, "the clip lets the body go a while after the blade is ready again")
	p.cmd.secondary = true
	await t.frames(30)
	t.check(String(clips.clip).begins_with("Verge_Sword_Guard") and clips.weight > 0.99, "a held guard shows its clip")
	p.cmd.secondary = false
	await t.frames(40)
	# The bare hands: their own set, the jab first.
	p.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(3)
	p.cmd.switch_weapon = -1
	await t.frames(30)
	var fists := p.fists
	t.check(p.get_active_weapon() == fists and clips.set_for(fists) == "fists" and clips.set_for(blade) == "sword",
			"the bare hands are shown by the fists' clips, a blade by the sword's")
	fists.light_stamina = 0.0
	fists.combo_step = 0
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	var punched := {}
	var full := 0.0
	for i in 30:
		await t.frames(1)
		if clips.clip != "":
			punched[clips.clip] = true
		full = maxf(full, clips.weight)
	t.check(punched.has("Verge_Fists_Jab") and full > 0.99 and not punched.has("Verge_Sword_Light_R"),
			"the combo's first punch is the lead hand's jab, in full")
	await t.frames(40)
	t.check(clips.clip == "Verge_Fists_Ready" and clips.weight > 0.99,
			"after it the fists settle back into the boxing stance, never a plain stand")
	p.cmd.sprint = true
	await t.frames(30)
	t.check(clips.weight <= 0.0, "and a sprint lets the body go to its run")
	p.cmd.sprint = false
	p.cmd.secondary = true
	await t.frames(30)
	t.check(clips.clip == "Verge_Fists_Guard" and clips.weight > 0.99, "a held guard with the fists is the high guard")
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
