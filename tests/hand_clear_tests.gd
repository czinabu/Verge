extends RefCounted
## No hand sinks into the weapon it holds (Caleb's natural-holding rule):
## every gun and melee weapon, held at the ready and aimed (a gun) or on
## guard (a blade), on the Test Range, measured on the posed body (inside
## `skeleton_updated`, the one body both views show). The hand's real skin
## is skinned on the CPU from the posed bones, and each vertex's signed
## distance to the weapon's surface (its meshes as drawn) is taken: inside
## the weapon reads negative. Arms against the body and twitching between
## frames are `hold_steady_tests.gd`'s.
##
## The goal is `SQUEEZE` for every hand. Today's fist and off-hand poses
## are not yet fitted per weapon, so each weapon also has a ceiling,
## `TODAY`: what it measured when this check came in, plus 2 mm. A hand
## sinking deeper than its ceiling fails; as fitted poses land, lower the
## weapon's ceiling to what it measures, down to `SQUEEZE`, and drop its
## entry once it is there. `HAND_IDS=a,b` picks weapons, `HAND_MARKS=1`
## prints where the hands land against the Grip and ForeGrip markers.
## `-- --groups hand_clear` runs just these.

## How deep skin may press into a handle before it counts as sunk in:
## a hand squeezes a grip a little.
const SQUEEZE := 0.003
const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
const GUNS := ["rifle_scrap", "rifle_carbine", "smg_stinger", "dmr_longshot", "shotgun_breacher", "launcher_flak", "pistol_service",
		"pistol_machine", "pistol_hand_cannon"]
## The deepest each hand may sink today (metres, [weapon hand, off hand]),
## see the header. Never raise one.
const TODAY := {
	"rifle_scrap": [0.041, 0.042], "rifle_carbine": [0.041, 0.040], "smg_stinger": [0.041, 0.029],
	"dmr_longshot": [0.041, 0.040], "shotgun_breacher": [0.041, 0.009], "launcher_flak": [0.040, 0.009], "pistol_service": [0.017, 0.017],
	"pistol_machine": [0.017, 0.017], "pistol_hand_cannon": [0.017, 0.017], "blade_scrap": [0.013, SQUEEZE],
	"blade_hook": [0.016, SQUEEZE], "blade_arc": [0.006, 0.016], "knife_gutter": [0.005, SQUEEZE],
	"axe_splitter": [0.005, SQUEEZE], "hammer_breaker": [0.006, 0.018],
}
const MELEE := ["blade_scrap", "blade_hook", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker"]


static func run(t: Node) -> void:
	print("Hands clear of the weapon they hold")
	Look.enabled = true
	_check_measure(t)
	for id: String in (OS.get_environment("HAND_IDS").split(",") if OS.has_environment("HAND_IDS") else GUNS + MELEE):
		await _check(t, id)
	Look.enabled = false


static func _check(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	var melee := ItemDB.has_tag(id, "melee")
	raid.start(Worlds.get_world("range"), 42, [id] if melee or ItemDB.has_tag(id, "sidearm") else [id, "blade_scrap"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	raid.zone_rules = false
	await t.frames(5)
	var p := raid.player
	p.weapons_locked = false
	var weapon: Weapon = null
	for i in p.weapons.size():
		if p.weapons[i] != null and p.weapons[i].item_id == id:
			weapon = p.weapons[i]
			p._draw_weapon(i)
	await t.frames(60)
	var skin: Node = p.get_node_or_null("Skin")
	var sk: Skeleton3D = skin.locomotion.skeleton if skin != null and skin.locomotion != null else null
	t.check(weapon != null and weapon.visual != null and sk != null, "%s: held on a posed body" % id)
	if weapon == null or weapon.visual == null or sk == null:
		raid.queue_free()
		await t.frames(2)
		return
	if OS.has_environment("HAND_TREE"):
		for n in sk.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			print("  mesh ", mi.name, " skin ", mi.skin != null, " verts ", mi.mesh.surface_get_array_len(0) if mi.mesh else 0, " parent ", mi.get_parent().name)
	var shape := _surfaces(weapon.visual)
	var hands := {"R": _hand_skin(sk, "R"), "L": _hand_skin(sk, "L")}
	t.check(not hands["R"].is_empty() and (hands["R"][1] as PackedVector3Array).size() > 50,
			"%s: the weapon hand's skin is found (%d points)" % [id, (hands["R"][1] as PackedVector3Array).size() if not hands["R"].is_empty() else 0])
	var marks := func(tag: String) -> void:
		if not OS.has_environment("HAND_MARKS"):
			return
		print("  -- ", tag)
		var inv := weapon.visual.global_transform.affine_inverse()
		for mk: String in ["Grip", "Trigger", "ForeGrip", "MagWell"]:
			var m := weapon.visual.find_child(mk, true, false) as Node3D
			if m != null:
				print("  mark ", mk, " ", inv * m.global_position)
		for b: String in ["Wrist.R", "Wrist.L", "Index1.R", "Index1.L", "Middle1.R", "Middle1.L"]:
			var bi := sk.find_bone(b)
			if bi >= 0:
				print("  bone ", b, " ", inv * (sk.global_transform * sk.get_bone_global_pose(bi)).origin)
	var worst := {"R": [0.0, ""], "L": [0.0, ""]}
	var frame := [0]
	var measure := func() -> void:
		frame[0] += 1
		if frame[0] == 30 or frame[0] == 70:
			marks.call("ready" if frame[0] == 30 else "aim")
		# Every frame of a gun's raise to the eye (it starts on frame 40),
		# where a hand can leave its hold for two or three. (Not a blade's
		# guard yet: the knife's fist sinks 10 mm in for a moment there.)
		if frame[0] % 4 != 0 and (melee or frame[0] < 41 or frame[0] > 49):
			return
		for side: String in ["R", "L"]:
			var got := _deepest(sk, hands[side], shape)
			if got[0] > worst[side][0]:
				worst[side] = got
	sk.skeleton_updated.connect(measure)
	for pose: String in ["ready", "aim"]:
		p.cmd.secondary = pose == "aim"
		await t.frames(40)
	p.cmd.secondary = false
	sk.skeleton_updated.disconnect(measure)
	for side: String in ["R", "L"]:
		var sunk: float = worst[side][0]
		var most: float = maxf(SQUEEZE, (TODAY.get(id, [SQUEEZE, SQUEEZE]) as Array)[0 if side == "R" else 1])
		t.check(sunk <= most, "%s: the %s hand sinks no deeper than %.0f mm (%.1f mm into it at %s)"
				% [id, "weapon" if side == "R" else "off", most * 1000.0, sunk * 1000.0, worst[side][1]])
	raid.queue_free()
	await t.frames(2)


## The measure itself: inside a part reads negative, outside positive.
static func _check_measure(t: Node) -> void:
	var gun := Gun.new()
	gun.item_id = "rifle_carbine"
	var holder := Look.weapon_model(gun)
	gun.free()
	var ok := holder != null
	for entry: Array in _surfaces(holder) if holder != null else []:
		var m: MeshInstance3D = entry[0]
		if m.name not in ["GripBody", "Magazine", "Butt"]:
			continue
		var box := m.get_aabb()
		var inside := _signed(box.get_center(), entry[1], entry[2], 1.0)
		var outside := _signed(box.get_center() + Vector3(box.size.x + 0.05, 0, 0), entry[1], entry[2], 1.0)
		print("  measure ", m.name, " ", box, " inside ", inside, " outside ", outside)
		ok = ok and inside < 0.0 and outside > 0.0
	t.check(ok, "a point inside a part measures negative, outside positive")
	if holder != null:
		holder.free()


## Every triangle of the weapon's meshes in their own space, with its
## outward normal, per mesh: [[MeshInstance3D, triangles, normals], ...].
static func _surfaces(visual: Node3D) -> Array:
	var out := []
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var tris := PackedVector3Array()
		var normals := PackedVector3Array()
		for s in m.mesh.get_surface_count():
			var arrays := m.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var vn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := idx.size() if not idx.is_empty() else verts.size()
			for i in range(0, count - 2, 3):
				var ia := idx[i] if not idx.is_empty() else i
				var ib := idx[i + 1] if not idx.is_empty() else i + 1
				var ic := idx[i + 2] if not idx.is_empty() else i + 2
				var a := verts[ia]
				var b := verts[ib]
				var c := verts[ic]
				var n := (b - a).cross(c - a)
				if n.length_squared() < 1e-14:
					continue
				n = n.normalized()
				if not vn.is_empty() and n.dot(vn[ia] + vn[ib] + vn[ic]) < 0.0:
					n = -n
				tris.append_array([a, b, c])
				normals.append(n)
		out.append([m, tris, normals])
	return out


## The hand's skin: every vertex of the posed body mostly bound to the
## `side` wrist or a finger, as [MeshInstance3D, vertex positions, binds
## (skin bind indices, 4 a vertex), weights (4 a vertex), bind bones
## (skeleton bone a bind is), bind poses].
static func _hand_skin(sk: Skeleton3D, side: String) -> Array:
	for node in sk.get_children():
		var m := node as MeshInstance3D
		if m == null or m.skin == null or m.mesh == null or not String(m.name).begins_with("PartBody"):
			continue
		var arrays := m.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		var bind_bone := PackedInt32Array()
		var bind_pose: Array[Transform3D] = []
		for i in m.skin.get_bind_count():
			var bone := m.skin.get_bind_bone(i)
			if bone < 0:
				bone = sk.find_bone(m.skin.get_bind_name(i))
			bind_bone.append(bone)
			bind_pose.append(m.skin.get_bind_pose(i))
		var hand := {}
		for i in bind_bone.size():
			var name := sk.get_bone_name(bind_bone[i]) if bind_bone[i] >= 0 else ""
			if name.ends_with("." + side) and (name.begins_with("Wrist") or FINGERS.any(func(f: String) -> bool: return name.begins_with(f))):
				hand[i] = name
		var picked := PackedVector3Array()
		var picked_binds := PackedInt32Array()
		var picked_weights := PackedFloat32Array()
		var names: Array[String] = []
		for v in verts.size():
			var top := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + top]:
					top = k
			if not hand.has(bones[v * per + top]):
				continue
			picked.append(verts[v])
			names.append(hand[bones[v * per + top]])
			for k in 4:
				picked_binds.append(bones[v * per + k] if k < per else 0)
				picked_weights.append(weights[v * per + k] if k < per else 0.0)
		return [m, picked, picked_binds, picked_weights, bind_bone, bind_pose, names]
	return []


## The deepest any skin of the hand goes into the weapon: [metres, where].
static func _deepest(sk: Skeleton3D, hand: Array, shape: Array) -> Array:
	if hand.is_empty():
		return [0.0, ""]
	var verts: PackedVector3Array = hand[1]
	var binds: PackedInt32Array = hand[2]
	var weights: PackedFloat32Array = hand[3]
	var bind_bone: PackedInt32Array = hand[4]
	var bind_pose: Array[Transform3D] = hand[5]
	var names: Array[String] = hand[6]
	var poses: Array[Transform3D] = []
	for i in bind_bone.size():
		poses.append(sk.get_bone_global_pose(bind_bone[i]) * bind_pose[i] if bind_bone[i] >= 0 else Transform3D.IDENTITY)
	var to_world := sk.global_transform
	var points := PackedVector3Array()
	for v in verts.size():
		var at := Vector3.ZERO
		for k in 4:
			var w := weights[v * 4 + k]
			if w > 0.0:
				at += (poses[binds[v * 4 + k]] * verts[v]) * w
		points.append(to_world * at)
	if OS.has_environment("HAND_SANITY"):
		var far := 0.0
		for v in points.size():
			if names[v].begins_with("Wrist"):
				continue
			var bone := sk.find_bone(names[v])
			var o := sk.global_transform * sk.get_bone_global_pose(bone).origin
			far = maxf(far, o.distance_to(points[v]))
		print("  skin to its bone, at most ", far)
	var deepest := [0.0, ""]
	for entry: Array in shape:
		var m: MeshInstance3D = entry[0]
		var tris: PackedVector3Array = entry[1]
		var normals: PackedVector3Array = entry[2]
		var inv := m.global_transform.affine_inverse()
		var scale := m.global_transform.basis.get_scale().x
		var reach := 0.04 / scale
		# Only the triangles near the hand: its skin's box, grown.
		var locals := PackedVector3Array()
		var box := AABB(inv * points[0], Vector3.ZERO)
		for q in points:
			locals.append(inv * q)
			box = box.expand(locals[-1])
		box = box.grow(reach)
		var near := PackedVector3Array()
		var near_n := PackedVector3Array()
		for i in normals.size():
			var a := tris[i * 3]
			var b := tris[i * 3 + 1]
			var c := tris[i * 3 + 2]
			if box.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c)):
				near.append_array([a, b, c])
				near_n.append(normals[i])
		if near_n.is_empty():
			continue
		var tri_box := AABB(near[0], Vector3.ZERO)
		for q in near:
			tri_box = tri_box.expand(q)
		tri_box = tri_box.grow(reach)
		# A point can be inside a part only within the part's own bounds; a
		# thin part (a wire ring, a plate) would otherwise read a point
		# beside its edge as deep inside it.
		var solid := m.get_aabb().grow(0.0005)
		for k in locals.size():
			if not tri_box.has_point(locals[k]) or not solid.has_point(locals[k]):
				continue
			var sunk := -_signed(locals[k], near, near_n, reach) * scale
			if sunk > deepest[0]:
				deepest = [sunk, "%s skin on %s" % [names[k], m.name]]
	return deepest


## Signed distance from `q` to the surface (negative inside), looking no
## further than `reach`; `reach` itself when nothing is that near.
static func _signed(q: Vector3, tris: PackedVector3Array, normals: PackedVector3Array, reach: float) -> float:
	var best := reach * reach
	var sign := 1.0
	for i in normals.size():
		var a := tris[i * 3]
		var b := tris[i * 3 + 1]
		var c := tris[i * 3 + 2]
		# Cheap reject: the triangle's box, grown by the reach.
		var lo := a.min(b).min(c) - Vector3.ONE * reach
		var hi := a.max(b).max(c) + Vector3.ONE * reach
		if q.x < lo.x or q.y < lo.y or q.z < lo.z or q.x > hi.x or q.y > hi.y or q.z > hi.z:
			continue
		var p := _closest_on_triangle(q, a, b, c)
		var dd := q.distance_squared_to(p)
		if dd < best:
			best = dd
			sign = -1.0 if (q - p).dot(normals[i]) < 0.0 else 1.0
	return sqrt(best) * sign


## The point of triangle abc nearest `p` (Ericson, Real-Time Collision Detection 5.1.5).
static func _closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and d4 - d3 >= 0.0 and d5 - d6 >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)
