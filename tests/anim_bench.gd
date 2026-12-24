extends Node
## The animation bench: how smoothly a player's body gets from one pose to
## the next, in numbers. Plays the moves a fight strings together, from real
## commands on the Test Range, with each kind of weapon, and prints for each:
##   leap  the hardest any limb, spine or head bone's turn changed from one
##         frame to the next (radians a frame), with the bone and the frame
##         after the press: a pose that snaps leaps, a quick one does not;
##   skate how far the feet slid over the ground while they were down (cm);
##   still the first frame the body visibly answered the press (over 1 degree
##         a frame), the responsiveness side of the same coin.
##
##   godot --headless --fixed-fps 60 --path . res://tests/anim_bench.tscn --
##       [--kits bare,rifle,pistol,blade,fists,hammer] [--only turn,light] [--json file]
##       [--foes all | stalker,vanguard,...]
##
## `--phases 8` plays each move that many times, the change coming at another
## point of the stride each time, and prints what they come to on average (the
## worst leap in brackets): one take says as much about where the stride
## happened to be as about the move.
##
## `--foes` plays the blows of the enemies that fight up close instead, each
## built the way its world builds it (`MeleeFoes`), and leaves the kits out.

const KITS := {
	"bare": [], "fists": [], "rifle": ["rifle_carbine"], "pistol": ["pistol_service"],
	"blade": ["blade_scrap"], "hammer": ["hammer_breaker"],
}
const BONES := ["Abdomen", "Chest", "Head", "UpperLeg.L", "LowerLeg.L", "UpperLeg.R", "LowerLeg.R", "Foot.L", "Foot.R",
	"UpperArm.L", "LowerArm.L", "Wrist.L", "UpperArm.R", "LowerArm.R", "Wrist.R"]
## [name, kinds of kit it needs ("" any, "gun", "melee"), run-in command, move command, frames watched]
## A command: {move, sprint, crouch, aim, turn (radians a second, for `for` frames), press: [flags], hold: {flag: frames}}
const MOVES := [
	["turn 90 slow", "", {}, {"turn": 1.6, "for": 58}, 90],
	["turn 180 quick", "", {}, {"turn": 7.0, "for": 27}, 80],
	["look about", "", {}, {"turn": 0.8, "for": 30}, 60],
	["start jog", "", {}, {"move": Vector2(0, 1)}, 50],
	["stop jog", "", {"move": Vector2(0, 1)}, {}, 50],
	["stop sprint", "", {"move": Vector2(0, 1), "sprint": true}, {}, 60],
	["jog to back", "", {"move": Vector2(0, 1)}, {"move": Vector2(0, -1)}, 50],
	["jog to strafe", "", {"move": Vector2(0, 1)}, {"move": Vector2(1, 0)}, 50],
	["strafe l to r", "", {"move": Vector2(-1, 0)}, {"move": Vector2(1, 0)}, 50],
	["steady jog", "", {"move": Vector2(0, 1)}, {"move": Vector2(0, 1)}, 50],
	["steady strafe", "", {"move": Vector2(1, 0)}, {"move": Vector2(1, 0)}, 50],
	["steady back", "", {"move": Vector2(0, -1)}, {"move": Vector2(0, -1)}, 50],
	["crouch", "", {}, {"crouch": true}, 50],
	["stand up", "", {"crouch": true}, {}, 50],
	["slide", "", {"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "press": ["slide"]}, 80],
	["jump", "", {}, {"press": ["jump_pressed"], "hold": {"jump": 20}}, 80],
	["run jump", "", {"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "press": ["jump_pressed"], "hold": {"jump": 20}}, 80],
	["roll", "", {"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "press": ["dash"]}, 70],
	["hit standing", "", {}, {"hurt": 20.0}, 50],
	["hit jogging", "", {"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "hurt": 20.0}, 50],
	["stagger", "", {}, {"stagger": 0.5}, 70],
	["heal", "", {}, {"heal": 1.0}, 90],
	["aim", "gun", {}, {"aim": true}, 50],
	["aim release", "gun", {"aim": true}, {}, 80],
	["jog to aim", "gun", {"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "aim": true}, 50],
	["sprint to fire", "gun", {"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "hold": {"primary": 20}, "press": ["primary_pressed"]}, 60],
	["reload", "gun", {}, {"reload": true}, 150],
	["kick", "", {}, {"press": ["kick_pressed"]}, 70],
	["light", "melee", {}, {"press": ["primary_pressed"]}, 60],
	["light jogging", "melee", {"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "press": ["primary_pressed"]}, 60],
	["light sprinting", "melee", {"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "sprint": true, "press": ["primary_pressed"]}, 60],
	["combo", "melee", {}, {"mash": 3}, 110],
	["heavy", "melee", {}, {"press": ["tertiary_pressed"]}, 100],
	["feint", "melee", {}, {"press": ["tertiary_pressed"], "aim_from": 8}, 70],
	["guard", "melee", {}, {"aim": true}, 50],
	["guard release", "melee", {"aim": true}, {}, 60],
	["light to guard", "melee", {}, {"press": ["primary_pressed"], "aim_from": 14}, 60],
	["light to roll", "melee", {}, {"press": ["primary_pressed"], "later": {"dash": 16}}, 90],
	["roll to light", "melee", {}, {"press": ["dash"], "later": {"primary_pressed": 25}}, 100],
	["hit in windup", "melee", {}, {"press": ["tertiary_pressed"], "hurt": 20.0, "hurt_at": 10}, 70],
]

## The enemies that fight up close (`MeleeFoes.ALL`).
const MeleeFoes := preload("res://tests/melee_foes.gd")
## A beast's skeleton (the legs of three bones, no arms but its forelimbs).
const BEAST_BONES := ["Body", "Torso", "Chest", "Neck", "Head", "UpperLeg.L", "MidLeg.L", "LowerLeg.L", "UpperLeg.R",
	"MidLeg.R", "LowerLeg.R", "FootBack.L", "FootBack.R"]
const FOE_MOVES: Array[String] = ["light", "light jogging", "combo", "heavy", "feint", "hit in windup"]

var _p: Actor
var _sk: Skeleton3D
var _ids: Array[int] = []
## The bones watched (`BONES`, or a beast's) and the two feet among them.
var _names: Array = BONES
var _feet_at := [0, 0]
var _last := []
var _speed := []
var _feet_last := []
var _ground := 0.0
var _low := [0.0, 0.0]
var _frame := 0
var _watch := false
var _r := {}
var _trace := {}
## Bones whose turn is printed frame by frame (`--trace UpperArm.R,Wrist.R`).
var _follow: PackedStringArray = []
## Parts of the pose left out, to find what a snap comes from (`--off
## limits,clear`, or a hook's own name).
var _off: PackedStringArray = []
## `--feet` prints each foot frame by frame: how high its ankle is over where
## it stands (cm), how fast it goes over the ground (m/s) and which clip plays.
var _feet_lines := false
var _phases := 1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Look.enabled = true
	_follow = _arg(args, "--trace", "").split(",", false)
	_off = _arg(args, "--off", "").split(",", false)
	_feet_lines = args.has("--feet")
	_phases = maxi(1, int(_arg(args, "--phases", "1")))
	var out := {}
	var foes := _arg(args, "--foes", "")
	if foes != "":
		for foe: String in (PackedStringArray(MeleeFoes.ALL.keys()) if foes == "all" else foes.split(",")):
			out[foe] = await _kit(foe, _arg(args, "--only", ""), true)
	for kit: String in _arg(args, "--kits", ",".join(KITS.keys()) if foes == "" else "").split(",", false):
		out[kit] = await _kit(kit, _arg(args, "--only", ""))
	var path := _arg(args, "--json", "")
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(out, "\t"))
	get_tree().quit()


func _kit(kit: String, only: String, foe := false) -> Dictionary:
	var raid := Raid.new()
	add_child(raid)
	raid.start(Worlds.get_world("range"), 42, KITS.get(kit, []))
	await _frames(5)
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -500, 0)
	_p = raid.player
	if foe:
		# The enemy stands in for the player, driven by the same commands.
		_p.global_position += Vector3(0, -500, 0)
		_p = MeleeFoes.build(kit)
		raid.add_child(_p)
		raid.far_detail_step = 1
	_p.protected_left = 0.0
	_p.weapons_locked = false
	_p.max_stamina = 100000.0
	if not foe:
		_p._draw_weapon(-1 if kit == "bare" else (Actor.FISTS if kit == "fists" else 0))
	# A flat floor of its own, nothing to run into.
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(600, 1, 600)
	floor.add_child(shape)
	raid.add_child(floor)
	floor.global_position = Vector3(0, 300, 0)
	var home := floor.global_position + Vector3(0, 0.52, 0)
	_p.global_position = home
	await _frames(60)
	var skin: Node = _p.get_node("Skin")
	_sk = skin._skeleton
	_ids.clear()
	_names = BEAST_BONES if foe and _sk.find_bone("MidLeg.L") >= 0 else BONES
	for name: String in _names:
		_ids.append(_sk.find_bone(name))
	_feet_at = [_ids[_names.size() - 2], _ids[_names.size() - 1]] if _names == BEAST_BONES else [_ids[7], _ids[8]]
	_last.clear()
	_feet_last.clear()
	_ground = home.y
	_low = [INF, INF]
	for off: String in _off:
		match off:
			"limits":
				skin.joint_limits.free()
				skin.joint_limits = null
			"clear":
				skin.arm.keep_clear = false
			"clips":
				skin.clips._anims = {}
			_:
				(_sk.get_node(off) as SkeletonModifier3D).active = false
	_sk.skeleton_updated.connect(_note)
	var kind := "gun" if _p.get_active_weapon() is Gun else ("melee" if _p.get_active_weapon() is MeleeWeapon else "")
	print("== %s (%s)" % [kit, kind])
	var out := {}
	for row: Array in MOVES:
		if (row[1] != "" and row[1] != kind) or (only != "" and not String(row[0]) in only.split(",")) \
				or (foe and not String(row[0]) in FOE_MOVES):
			continue
		out[row[0]] = await _move(row, home) if _phases == 1 else await _sweep(row, home)
	_sk.skeleton_updated.disconnect(_note)
	raid.queue_free()
	await _frames(3)
	return out


func _sweep(row: Array, home: Vector3) -> Dictionary:
	var sum := {"leap": 0.0, "skate": 0.0, "still": 0.0, "leaps": 0.0, "worst": 0.0}
	var worst := ""
	for i in _phases:
		var one := await _move(row, home, i * 3)
		for key: String in ["leap", "skate", "still", "leaps"]:
			sum[key] += float(one[key]) / _phases
		if one["leap"] > sum["worst"]:
			sum["worst"] = one["leap"]
			worst = "%s f%d take %d" % [one["bone"], one["at"], i]
	print("  %-16s leap %.3f (%.3f %s)  over %.2f: %5.1f  skate %5.1f cm  answers f%.1f" % [row[0], sum["leap"], sum["worst"], worst, LEAP,
			sum["leaps"], sum["skate"] * 100.0, sum["still"]])
	return sum


func _command(c: Dictionary) -> void:
	_p.cmd.move = c.get("move", Vector2.ZERO)
	_p.cmd.sprint = c.get("sprint", false)
	_p.cmd.crouch = c.get("crouch", false)
	_p.cmd.secondary = c.get("aim", false)


func _move(row: Array, home: Vector3, wait := 0) -> Dictionary:
	_p.global_position = home
	_p.velocity = Vector3.ZERO
	_p.health.health = _p.health.max_health
	_p.stamina = _p.max_stamina
	_p.cmd.yaw = 0.0
	_p.cmd.aim_dir = Vector3.ZERO
	_command({})
	await _frames(70)
	_command(row[2])
	if not (row[2] as Dictionary).is_empty():
		await _frames(75 + wait)
	var c: Dictionary = row[3]
	_command(c)
	for flag: String in c.get("press", []):
		_p.cmd.set(flag, true)
	if c.has("reload"):
		var gun := _p.get_active_weapon() as Gun
		gun.ammo_in_mag = 1
		_p.cmd.reload_pressed = true
	if c.has("stagger"):
		_p.stagger(c["stagger"])
	if c.has("heal"):
		_p.heal_time_left = c["heal"]
	_r = {"leap": 0.0, "bone": "", "at": 0, "skate": 0.0, "still": -1, "leaps": 0}
	_trace.clear()
	_watch = true
	_frame = 0
	for i in int(row[4]):
		if c.has("turn") and i < int(c["for"]):
			_p.cmd.yaw += float(c["turn"]) / 60.0
		for flag: String in c.get("hold", {}):
			_p.cmd.set(flag, i < int(c["hold"][flag]))
		for flag: String in c.get("later", {}):
			if i == int(c["later"][flag]):
				_p.cmd.set(flag, true)
		if c.has("aim_from"):
			_p.cmd.secondary = i >= int(c["aim_from"])
		if c.has("mash") and i % 14 == 0 and i < int(c["mash"]) * 14:
			_p.cmd.primary_pressed = true
		if c.has("hurt") and i == int(c.get("hurt_at", 0)):
			_hurt(float(c["hurt"]))
		await get_tree().process_frame
		_p.cmd.clear_one_shots()
		_frame += 1
	_watch = false
	var top := []
	for name: String in _trace:
		top.append([_trace[name][0], name, _trace[name][1]])
	top.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if _phases > 1:
		return _r.duplicate()
	print("  %-16s leap %.3f %-10s f%-3d  over %.2f: %-3d skate %5.1f cm  answers f%d   %s" % [row[0], _r["leap"], _r["bone"], _r["at"], LEAP,
			_r["leaps"], _r["skate"] * 100.0, _r["still"], ", ".join(top.slice(0, 4).map(func(e: Array) -> String: return "%s %.2f@%d" % [e[1], e[0], e[2]]))])
	return _r.duplicate()


func _hurt(amount: float) -> void:
	var info := DamageInfo.new()
	info.amount = amount
	info.position = _p.global_position + Vector3(0, 1.3, -0.3)
	Combat.deal(_p, info)


const LEAP := 0.12


func _note() -> void:
	var now := []
	var speed := []
	var to_actor := _p.global_basis.orthonormalized().inverse() * _sk.global_basis.orthonormalized()
	var line := ""
	for i in _ids.size():
		var q := (to_actor * _sk.get_bone_global_pose(_ids[i]).basis.orthonormalized()).get_rotation_quaternion()
		now.append(q)
		if _last.size() == _ids.size():
			var turn: Quaternion = q * (_last[i] as Quaternion).inverse()
			if turn.w < 0.0:
				turn = -turn
			var v := turn.get_axis() * turn.get_angle() if turn.get_angle() > 0.0001 else Vector3.ZERO
			speed.append(v)
			if _watch and _names[i] in _follow:
				var along: Vector3 = (q * Vector3.UP).normalized()
				line += "%s swing %5.1f roll %6.1f | " % [_names[i], rad_to_deg((v - along * v.dot(along)).length()), rad_to_deg(v.dot(along))]
			if _watch and _speed.size() == _ids.size():
				var leap := (v - (_speed[i] as Vector3)).length()
				if leap > float((_trace.get(_names[i], [0.0]) as Array)[0]):
					_trace[_names[i]] = [leap, _frame]
				if leap > _r["leap"]:
					_r["leap"] = leap
					_r["bone"] = _names[i]
					_r["at"] = _frame
				if leap > LEAP:
					_r["leaps"] += 1
				if _r["still"] < 0 and v.length() > deg_to_rad(1.0):
					_r["still"] = _frame
	if line != "":
		var sk_node: Node = _p.get_node("Skin")
		print("    f%-3d %s %s clip %s %.1f w%.2f" % [_frame, line, sk_node._current, sk_node.clips.clip if sk_node.clips else "", sk_node.clips.frame if sk_node.clips else 0.0, sk_node.clips.weight if sk_node.clips else 0.0])
	_last = now
	_speed = speed
	var feet := []
	var steps := ""
	for i in 2:
		var at := _sk.global_transform * _sk.get_bone_global_pose(_feet_at[i]).origin
		feet.append(at)
		if not _watch and _p.is_on_floor():
			_low[i] = minf(_low[i], at.y - _p.global_position.y)
		if _watch and _feet_last.size() == 2 and _p.airborne_time <= 0.0:
			var was: Vector3 = _feet_last[i]
			var over := Vector2(at.x - was.x, at.z - was.z)
			steps += "%s up %5.1f goes %5.1f %5.1f | " % ["LR"[i], (at.y - _p.global_position.y - _low[i]) * 100.0, over.x * 60.0, over.y * 60.0]
			if at.y - _p.global_position.y < _low[i] + 0.03 and absf(at.y - was.y) < 0.012:
				_r["skate"] += Vector2(at.x - was.x, at.z - was.z).length()
	_feet_last = feet
	if _feet_lines and steps != "":
		var worn: Node = _p.get_node("Skin")
		print("    f%-3d %s body %5.1f %5.1f  %s x%.2f stride %.2f twist %.2f" % [_frame, steps, _p.velocity.x, _p.velocity.z, worn._current,
				worn._player.speed_scale * worn._player.get_playing_speed() / maxf(worn._player.speed_scale, 0.001), worn.locomotion.stride, worn.locomotion.twist],
				" ".join(worn.locomotion._plants.map(func(f: Variant) -> String: return " %s %.0f/%.0f" % ["held" if f.down else "free", f.off.length() * 100.0, rad_to_deg(f.heel)])))


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		if _p != null and is_instance_valid(_p):
			_p.cmd.clear_one_shots()


static func _arg(args: PackedStringArray, name: String, fallback: String) -> String:
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
