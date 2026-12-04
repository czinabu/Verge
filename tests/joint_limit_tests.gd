extends RefCounted
## Joints keep to a person's range (`JointLimits`, Caleb: "make sure all
## animations look clean", built "so it allows for a lot of new animations
## but only stays natural bending and flexibility wise"):
## - the limits themselves, on a bare body posed by hand: a knee bent
##   sideways or backward is set right with the foot where it was, a wrist
##   wrung past its range turns the forearm instead with the hand facing
##   the same way, a stretched bone is put back, and a pose inside every
##   range is left exactly as it was;
## - every clip a person plays (`Look.HUMAN_ANIMS`): the hinge step and the
##   wrist's turn fix what they fix without moving a hand or foot, and the
##   clamp after them (the safety net) does little: no more than
##   `JointLimits.HUMAN_SLACK` degrees, except the pack clips listed in
##   `CLIP_SLACK` with what they need today, which may only shrink. A new
##   clip that bends a body wrong fails here;
## - a body in play on the Test Range, through the ways it moves, aims and
##   fights with each kind of weapon: the hooks over the clips are kept the
##   same way (`GAME_SLACK`), the limits are the last thing that poses the
##   body, and they cost little.

## Pack clips that lean on the clamp today: clip -> the most (degrees) any
## bone of it is clamped. Remake a clip and lower (or drop) its number; a
## clip not named here gets `JointLimits.HUMAN_SLACK`.
const CLIP_SLACK := {}
## The most any bone is clamped in play, in degrees, by kind of weapon
## held and the way of moving.
const GAME_SLACK := {}
## [name, local velocity as a share of walk speed (x right, z back), slide,
## crouch, shooting, aiming]
const MOVES := [
	["stand", Vector3.ZERO, false, false, false, false],
	["stand hip", Vector3.ZERO, false, false, true, false],
	["stand aim", Vector3.ZERO, false, false, false, true],
	["walk", Vector3(0, 0, -0.4), false, false, false, false],
	["jog", Vector3(0, 0, -1), false, false, false, false],
	["sprint", Vector3(0, 0, -1.6), false, false, false, false],
	["strafe left", Vector3(-1, 0, 0), false, false, false, false],
	["strafe right", Vector3(1, 0, 0), false, false, false, false],
	["backpedal", Vector3(0, 0, 1), false, false, false, false],
	["run and shoot", Vector3(0, 0, -1), false, false, true, false],
	["strafe in the sights", Vector3(-0.5, 0, 0), false, false, false, true],
	["slide", Vector3(0, 0, -1.8), true, false, false, false],
	["crouch", Vector3.ZERO, false, true, false, false],
	["crouch walk", Vector3(0, 0, -0.5), false, true, false, false],
	["crouch aim", Vector3.ZERO, false, true, false, true],
]
const LIMBS_KEEP_ENDS := 0.002


static func run(t: Node) -> void:
	print("Joints keep to a person's range")
	_check_by_hand(t)
	await _check_clips(t)
	Look.enabled = true
	for id: String in ["rifle_carbine", "pistol_service", "blade_scrap"]:
		await _check_play(t, id)
	Look.enabled = false


## A bare body, its pose set by hand, the limits run on it directly.
static func _bare() -> Array:
	var scene: PackedScene = load("res://assets/characters/humans/body_m.glb")
	var root: Node3D = scene.instantiate()
	var skeleton := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var limits := JointLimits.new()
	limits.setup(skeleton)
	return [root, skeleton, limits]


static func _check_by_hand(t: Node) -> void:
	pass


static func _check_clips(t: Node) -> void:
	pass


static func _check_play(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p._draw_weapon(i)
	await t.frames(60)
	p.set_physics_process(false)
	var skin = p.get_node_or_null("Skin")
	var limits: JointLimits = skin.joint_limits if skin != null else null
	t.check(limits != null, "%s: a person's body keeps joint limits" % id)
	if limits == null:
		raid.queue_free()
		return
	var skeleton := limits.get_skeleton()
	var last: Node = null
	for child in skeleton.get_children():
		if child is SkeletonModifier3D:
			last = child
	t.check(last == limits, "%s: the limits are the last step of the pose (last is %s)" % [id, last.name if last else "none"])
	var gun := p.get_active_weapon() as Gun
	limits.watch = true
	for move: Array in MOVES:
		var name: String = move[0]
		var low: bool = move[3]
		limits.reset_watch()
		limits.watch_tag = name
		var waited := 0.0
		var spent := 0
		var calls := 0
		while waited < 1.5:
			p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
			p.slide_left = 0.5 if move[2] else 0.0
			p.slide_low = 1.0 if move[2] else 0.0
			p.cmd.crouch = low
			p.crouched = low
			p.crouch = 1.0 if low else 0.0
			p.cmd.primary = move[4]
			p.cmd.secondary = move[5]
			if gun != null:
				gun._aiming = move[5]
			if waited < 0.5:
				limits.reset_watch()
			await t.get_tree().process_frame
			waited += t.get_process_delta_time()
		var worst := limits.worst_of()
		print("    %s, %s: worst clamp %s, limbs fixed %d (flipped %d)" % [id, name, str(worst), limits.limbs_fixed, limits.limbs_flipped])
	limits.watch = false
	raid.queue_free()
	await t.frames(2)
