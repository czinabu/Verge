extends Node
## Measures where every enemy can be hit (`core/combat/hit_body.gd`): each
## body built the way its world builds it (`tests/hit_roster.gd`, and a
## plain person for anyone not baked), dressed by `Look`, posed standing,
## crouched (lying low, for a beast that lurks) and aiming up and down, and
## its drawn surface fitted with capsules. Written to
## `core/combat/hit_shapes_data.gd`. Run again whenever an enemy's model,
## look or height changes (needs a display or xvfb: a headless run has no
## models to measure); `hit_zone_tests.gd` fails while one is missing:
##
##   godot --path . res://tools/hit_bake/hit_bake.tscn [-- --verbose]
##
## A person (a skinned body) is fitted bone by bone: each vertex goes to the
## bone that moves it most (skinned here, on the processor, as the model is
## posed), and what is worn goes to the bone it hangs on. A built body (a
## beast, a walker, an automaton) is fitted piece by piece: each separate
## shape of its meshes is a capsule, the thin and the small left out, and a
## piece another already covers dropped. Weapons, banners and cloaks are
## never hit zones.

const Roster := preload("res://tests/hit_roster.gd")
const OUT := "res://core/combat/hit_shapes_data.gd"
## `HitBody`'s names for the poses and the person, kept here so a broken
## data file never stops the bake that mends it.
const STAND := "stand"
const CROUCH := "crouch"
const UP := "up"
const DOWN := "down"
const PERSON := "person"
## Points kept a zone to fit (spread evenly over what was measured).
const MAX_POINTS := 700
## Of a skinned body's vertices, one in this many is posed and fitted.
const SKIN_STRIDE := 3
## The pitch the "up" and "down" poses are measured at (radians).
const PITCH := 1.2
## The person a body that was not baked is measured from.
const PERSON_LOOK := "raider"
## Frames a pose is given to settle (a lurker sinks slowly).
const SETTLE := 70
## A pose that moves no zone further than this (an idle's sway does) is
## left out: the standing one serves.
const MOVED := 0.04
## Of the distances out from a capsule's spine, the share it reaches: the
## rest are a fold of cloth, a buckle, the tip of a horn.
const REACH := 0.9
## Of the points along a capsule's spine, the share at each end let out.
const ENDS := 0.02
## A piece of a built body thinner than this on its two shorter sides, or
## shorter than `MIN_LONG` (both by the body's height over 1.8 m), is left
## out: spines, teeth, slats, trim.
const MIN_THIN := 0.07
const MIN_LONG := 0.16
## A piece of a built body this much inside the capsules kept already is
## left out.
const COVERED := 0.85
## At most this many capsules a body.
const MAX_ZONES := 28
## A person's bones, grouped into its zones, and each zone's tag.
const PERSON_GROUPS := {
	"Head": "head", "Neck": "chest", "Chest": "chest", "Torso": "chest", "Shoulder": "chest",
	"Abdomen": "hips", "Hips": "hips", "Root": "hips",
	"UpperArmTwist": "upper_arm", "UpperArm": "upper_arm",
	"LowerArmTwist": "lower_arm", "LowerArm": "lower_arm", "Wrist": "lower_arm", "Index": "lower_arm",
	"Middle": "lower_arm", "Pinky": "lower_arm", "Ring": "lower_arm", "Thumb": "lower_arm",
	"UpperLegTwist": "thigh", "UpperLeg": "thigh", "LowerLeg": "shin", "Foot": "foot", "Toe": "foot", "ToeEnd": "foot",
}
const GROUP_TAGS := {"head": "head", "chest": "body", "hips": "body", "weak": "weak"}
## A beast sculpted in Blender (`CreatureModel`) rides the same robot
## skeleton on its four legs: its bones grouped the same way, the trunk's
## two ends apart. Its "Soft" and "Weak" surfaces (a shellback's rear, egg
## sacs) are its weak spot, wherever they hang.
const CREATURE_GROUPS := {
	"Head": "head", "Neck": "chest", "Chest": "chest", "Torso": "hips", "Body": "hips",
	"Fore": "chest", "Claw": "chest",
	"UpperLeg": "thigh", "MidLeg": "shin", "LowerLeg": "foot", "Foot": "foot",
}
const CREATURE_WEAK := ["Soft", "Weak"]
## At most this many weak pieces a beast (the biggest).
const MAX_WEAK := 8
## Parts a hit never counts on, by the name of the holder they hang from
## (or any node above them).
const NEVER := ["Banner", "Cloak", "Cape", "Stowed", "ArmWeapon", "WeaponArm", "Holster", "Rig", "Beam"]
## A built body's parts by the name of their holder or piece: its head
## (where a headshot lands), its weak spot and its limbs. The rest is body.
const HEAD_WORDS := ["Head", "Helm", "Skull", "Face", "Brow", "Jaw", "Snout", "Maw", "Beak", "Crown", "Ram",
		"Mantlet", "Slit", "Sensor", "Eyes"]
const WEAK_WORDS := ["SoftRear", "Vent", "Grille", "Louver", "Slat", "EggSac", "Egg", "Core", "Reactor"]
const LIMB_WORDS := ["Limb", "Leg", "Haunch", "Calf", "Foot", "Foreleg", "Foreclaw", "Claw", "Knee", "Hock",
		"Boot", "Pad", "Sole", "Arm", "Hand", "Shoulder", "Elbow", "Spur", "Toe", "Ankle", "Heel"]

var verbose := false
## Each skeleton's bones as its modifiers last left them (`_measure`).
var _finals := {}


func _ready() -> void:
	verbose = "--verbose" in OS.get_cmdline_user_args()
	Profile.persist = false
	var raid := Raid.new()
	add_child(raid)
	raid.start(Worlds.get_world("dunes"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
		bot.global_position += Vector3(0, -400, 0)
	raid.player.set_physics_process(false)
	raid.player.visible = false
	# On the ground, so nothing is caught falling: a raid steps its bodies.
	var near := raid.player.global_position + Vector3(30, 0, 0)
	var origin := Vector3(near.x, raid.map.call("ground_height", near.x, near.z), near.z)
	var shapes := {}
	var capsule_looks: Array[String] = []
	var rows: Array = [["Person", "", "", PERSON_LOOK, "", false]]
	rows.append_array(Roster.ROWS)
	var only := OS.get_cmdline_user_args()
	if only.size() > 0 and not only[-1].begins_with("--"):
		rows = rows.filter(func(row: Array) -> bool: return row[3] == only[-1] or row[0] == only[-1])
	for row: Array in rows:
		var bot: Actor
		if row[1] == "":
			bot = Actor.new()
			bot.set_meta("look", row[3])
		else:
			bot = Roster.build(row)
		if bot == null:
			push_error("hit_bake: no seed builds %s" % row[0])
			continue
		var key := PERSON if row[1] == "" else "%s@%.2f" % [row[3], bot.stand_height]
		if shapes.has(key):
			bot.free()
			continue
		bot.name = "Baked"
		bot.set_physics_process(false)
		raid.add_child(bot)
		bot.global_position = origin
		bot.rotation = Vector3.ZERO
		var entry := await _bake(bot, str(row[0]))
		if entry.is_empty():
			if not row[3] in capsule_looks:
				capsule_looks.append(row[3])
			print("%s: nothing drawn, its capsule is its hit zone" % row[0])
		else:
			shapes[key] = entry
			print("%s (%s): %d zones" % [row[0], key, (entry["tags"] as Array).size()])
		bot.queue_free()
		await get_tree().process_frame
	_write(shapes, capsule_looks)
	get_tree().quit()


## The body's zones in every pose, or {} when nothing of it is drawn.
func _bake(bot: Actor, label: String) -> Dictionary:
	var poses := [[STAND, 0.0, 0.0], [CROUCH, 1.0, 0.0], [UP, 0.0, PITCH],
			[DOWN, 0.0, -PITCH]]
	var fitted := {}
	var keys: Array = []
	var tags := {}
	var scale := bot.stand_height / 1.8
	for pose: Array in poses:
		bot.crouched = pose[1] > 0.0
		bot.cmd.crouch = pose[1] > 0.0
		bot.crouch = pose[1]
		bot.cmd.pitch = pose[2]
		bot.cmd.yaw = 0.0
		await _settle(SETTLE)
		if verbose:
			print("  pose %s: crouch %.2f floor %s y %.2f thin %d" % [pose[0], bot.crouch, bot.is_on_floor(),
					bot.global_position.y, bot.tick_every])
		var groups: Dictionary = await _measure(bot)
		if verbose and groups.has("head"):
			var sk := bot.find_child("Skeleton3D", true, false) as Skeleton3D
			var hb := sk.find_bone("Head")
			var posed: Array = _finals.get(sk, [])
			print("    head centroid %s  head bone %s" % [_fit(groups["head"]["points"], Vector3.ZERO)[0],
					bot.global_transform.affine_inverse() * sk.global_transform * (posed[hb] as Transform3D).origin])
		for k: String in groups:
			groups[k]["points"] = _thin(groups[k]["points"])
		if pose[0] == STAND:
			if groups.is_empty():
				return {}
			keys = _choose(groups, scale, label)
			for k: String in keys:
				tags[k] = groups[k]["tag"]
		var fits: Array = []
		for k: String in keys:
			var stand_axis: Vector3 = fitted[STAND][keys.find(k)][3] if fitted.has(STAND) else Vector3.ZERO
			fits.append(_fit(groups[k]["points"] if groups.has(k) else PackedVector3Array(), stand_axis))
		fitted[pose[0]] = fits
	bot.crouched = false
	bot.cmd.crouch = false
	bot.crouch = 0.0
	bot.cmd.pitch = 0.0
	var entry := {"name": label, "tags": [], STAND: []}
	for k: String in keys:
		entry["tags"].append(tags[k])
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for pose: Array in poses:
		var flat: Array = []
		var moved := false
		for i in keys.size():
			var fit: Array = fitted[pose[0]][i]
			var stand_fit: Array = fitted[STAND][i]
			flat.append_array([fit[0], fit[1], fit[2]])
			if (fit[0] as Vector3).distance_to(stand_fit[0]) > MOVED or (fit[1] as Vector3).distance_to(stand_fit[1]) > MOVED \
					or absf(fit[2] - stand_fit[2]) > MOVED:
				moved = true
			for end: Vector3 in [fit[0], fit[1]]:
				lo = lo.min(end - Vector3.ONE * fit[2])
				hi = hi.max(end + Vector3.ONE * fit[2])
		if pose[0] == STAND or moved:
			entry[pose[0]] = flat
	var centre := (lo + hi) * 0.5
	var radius := 0.0
	for pose: Array in poses:
		for fit: Array in fitted[pose[0]]:
			radius = maxf(radius, maxf(centre.distance_to(fit[0]), centre.distance_to(fit[1])) + fit[2])
	entry["bound"] = [centre, radius + 0.02]
	return entry


## At most `MAX_POINTS` of `points`, spread evenly.
func _thin(points: PackedVector3Array) -> PackedVector3Array:
	if points.size() <= MAX_POINTS:
		return points
	var out := PackedVector3Array()
	var step := float(points.size()) / MAX_POINTS
	for i in MAX_POINTS:
		out.append(points[int(i * step)])
	return out


func _settle(frames: int) -> void:
	var elapsed := 0.0
	var target := float(frames) / 60.0
	var n := 0
	while n < frames or elapsed < target:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		n += 1


## What of the body is drawn, as {group key: {"tag", "points"}} in the
## actor's space (feet at 0, facing -Z).
func _measure(bot: Actor) -> Dictionary:
	var to_actor := bot.global_transform.affine_inverse()
	var groups := {}
	# The skeleton's modifiers (the crouch, the aim, the arm) pose its bones
	# only while it updates, then put them back: read them then.
	var finals := {}
	var grabs := []
	for node in bot.find_children("*", "Skeleton3D", true, false):
		var sk := node as Skeleton3D
		var got: Array[Transform3D] = []
		var grab := func() -> void:
			got.clear()
			for i in sk.get_bone_count():
				got.append(sk.get_bone_global_pose(i))
		sk.skeleton_updated.connect(grab)
		grabs.append([sk, grab])
		finals[sk] = got
	await get_tree().process_frame
	await get_tree().process_frame
	for pair: Array in grabs:
		(pair[0] as Skeleton3D).skeleton_updated.disconnect(pair[1])
	_finals = finals
	var meshes: Array = []
	var person := false
	for node in bot.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if verbose and mi.mesh != null:
			print("    mesh ", bot.get_path_to(mi), " vis=", mi.is_visible_in_tree(), " never=", _never(mi, bot))
		if mi.mesh == null or not mi.is_visible_in_tree() or _never(mi, bot):
			continue
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		meshes.append(mi)
		if mi.skin != null:
			person = true
	for mi: MeshInstance3D in meshes:
		if mi.skin != null:
			_add_skinned(mi, to_actor, groups)
		elif person:
			var attach := _attachment(mi, bot)
			var group := _person_group(attach.bone_name if attach else "Chest", 0.0)
			_add(groups, group, GROUP_TAGS.get(group.trim_suffix("_l").trim_suffix("_r"), "limb"),
					_faces(mi, to_actor * mi.global_transform))
		else:
			var islands := _islands(mi, to_actor * mi.global_transform)
			var tag := _built_tag(mi, bot)
			for i in islands.size():
				_add(groups, "%s#%d" % [bot.get_path_to(mi), i], tag, islands[i])
	return groups


func _add(groups: Dictionary, key: String, tag: String, points: PackedVector3Array) -> void:
	if points.is_empty():
		return
	if not groups.has(key):
		groups[key] = {"tag": tag, "points": PackedVector3Array()}
	# Packed arrays are values: grown and put back.
	var have: PackedVector3Array = groups[key]["points"]
	have.append_array(points)
	groups[key]["points"] = have


func _never(mi: Node, bot: Actor) -> bool:
	var node := mi
	while node != null and node != bot:
		# What the hand holds (`Actor.hand`) is a weapon.
		if node == bot.hand:
			return true
		for word: String in NEVER:
			if str(node.name).begins_with(word) and (word != "Rig" or node is BoneAttachment3D):
				return true
		node = node.get_parent()
	return false


func _attachment(mi: Node, bot: Actor) -> BoneAttachment3D:
	var node := mi.get_parent()
	while node != null and node != bot:
		if node is BoneAttachment3D:
			return node
		node = node.get_parent()
	return null


## A person's zone for `bone` ("thigh_l", "head", ...).
func _person_group(bone: String, _w: float, table: Dictionary = PERSON_GROUPS) -> String:
	var side := ""
	if bone.ends_with(".L"):
		side = "_l"
	elif bone.ends_with(".R"):
		side = "_r"
	var base := bone.trim_suffix(".L").trim_suffix(".R")
	for word: String in table:
		if base.begins_with(word):
			var group: String = table[word]
			return group if GROUP_TAGS.has(group) else group + side
	return "chest"


## A built piece's tag from its own name and its holders' (the nodes
## between it and the skeleton). A weak spot goes by the piece's own name
## only: a bloater's whole body hangs on its sac.
func _built_tag(mi: Node, bot: Actor) -> String:
	var names: Array[String] = []
	var node := mi
	while node != null and not node is Skeleton3D and node != bot:
		names.append(str(node.name))
		node = node.get_parent()
	for word: String in WEAK_WORDS:
		if str(mi.name).begins_with(word):
			return "weak"
	for words: Array in [[HEAD_WORDS, "head"], [LIMB_WORDS, "limb"]]:
		for n in names:
			for word: String in words[0]:
				if word in n:
					return words[1]
	return "body"


## The skinned mesh's vertices where the skeleton has them now, each to its
## person's zone by the bone that moves it most.
func _add_skinned(mi: MeshInstance3D, to_actor: Transform3D, groups: Dictionary) -> void:
	var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if sk == null:
		return
	var binds := {}
	for i in mi.skin.get_bind_count():
		var bn := mi.skin.get_bind_name(i)
		var bone := sk.find_bone(bn) if bn != "" else mi.skin.get_bind_bone(i)
		var posed: Array = _finals.get(sk, [])
		var pose: Transform3D = posed[bone] if bone < posed.size() else sk.get_bone_global_pose(bone)
		binds[i] = [bone, to_actor * sk.global_transform * pose * mi.skin.get_bind_pose(i)]
	var creature := str(mi.name) == "CreatureModel"
	for s in mi.mesh.get_surface_count():
		var source := mi.mesh.surface_get_material(s)
		var weak := creature and source != null and String(source.resource_name) in CREATURE_WEAK
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		if verts.is_empty() or bones.is_empty():
			continue
		var per := bones.size() / verts.size()
		var by_group := {}
		# A beast's weak surface is often many pieces (eggs over a hump
		# or a belly): each piece its own zone, so one capsule
		# fitted round them all does not sink into the body.
		var piece := _vertex_islands(arr) if weak else PackedInt32Array()
		var table := CREATURE_GROUPS if creature else PERSON_GROUPS
		# Every few vertices are plenty to fit a capsule to, and quicker.
		for k in range(0, verts.size(), SKIN_STRIDE):
			var p := Vector3.ZERO
			var best := -1
			var bw := 0.0
			var group_w := {}
			for j in per:
				var w := weights[k * per + j]
				if w <= 0.0:
					continue
				var bind: Array = binds[bones[k * per + j]]
				p += w * ((bind[1] as Transform3D) * verts[k])
				if not weak:
					var g := _person_group(sk.get_bone_name(bind[0]), 1.0, table)
					group_w[g] = float(group_w.get(g, 0.0)) + w
				if w > bw:
					bw = w
					best = bind[0]
			if best < 0:
				continue
			var group := "weak_%02d" % piece[k] if weak else ""
			if not weak:
				var top_w := -1.0
				for g: String in group_w:
					if float(group_w[g]) > top_w:
						top_w = float(group_w[g])
						group = g
			if not by_group.has(group):
				by_group[group] = []
			(by_group[group] as Array).append(p)
		for group: String in by_group:
			var tag: String = "weak" if group.begins_with("weak") \
					else GROUP_TAGS.get(group.trim_suffix("_l").trim_suffix("_r"), "limb")
			_add(groups, group, tag, PackedVector3Array(by_group[group]))


## Each vertex's piece of a surface: vertices joined by its triangles (or
## lying on one another, split at a seam) are one piece. Pieces are
## numbered by their first vertex, so every pose numbers them alike.
func _vertex_islands(arr: Array) -> PackedInt32Array:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for i in verts.size():
		parent[i] = i
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	var join := func(a: int, b: int) -> void:
		var ra: int = find.call(a)
		var rb: int = find.call(b)
		if ra != rb:
			parent[maxi(ra, rb)] = mini(ra, rb)
	var at := {}
	for i in verts.size():
		var q := Vector3i((verts[i] * 2000.0).round())
		if at.has(q):
			join.call(at[q], i)
		else:
			at[q] = i
	for t in range(0, index.size() - 2, 3):
		join.call(index[t], index[t + 1])
		join.call(index[t], index[t + 2])
	var number := {}
	var out := PackedInt32Array()
	out.resize(verts.size())
	for i in verts.size():
		var root: int = find.call(i)
		if not number.has(root):
			number[root] = number.size()
		out[i] = number[root]
	return out


func _faces(mi: MeshInstance3D, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in mi.mesh.get_faces():
		out.append(xf * p)
	return out


## The mesh's separate shapes (pieces merged into one mesh come apart
## again), each as its points in the actor's space.
func _islands(mi: MeshInstance3D, xf: Transform3D) -> Array:
	var faces := mi.mesh.get_faces()
	var ids := {}
	var parent: Array[int] = []
	var corner := PackedInt32Array()
	corner.resize(faces.size())
	for i in faces.size():
		var q := Vector3i((faces[i] * 2000.0).round())
		if not ids.has(q):
			ids[q] = parent.size()
			parent.append(parent.size())
		corner[i] = ids[q]
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	for t in range(0, faces.size(), 3):
		var r0: int = find.call(corner[t])
		for q in [1, 2]:
			var rq: int = find.call(corner[t + q])
			if rq != r0:
				parent[rq] = r0
	var by_root := {}
	for i in faces.size():
		var root: int = find.call(corner[i])
		if not by_root.has(root):
			by_root[root] = []
		(by_root[root] as Array).append(xf * faces[i])
	return by_root.values().map(func(points: Array) -> PackedVector3Array: return PackedVector3Array(points))


## Which groups become zones: all of a person's; of a built body, the
## pieces big enough to matter that nothing kept already covers.
func _choose(groups: Dictionary, scale: float, label: String) -> Array:
	var keys: Array = groups.keys()
	var person := false
	for k: String in keys:
		if not "#" in k:
			person = true
	if person:
		keys = keys.filter(func(k: String) -> bool: return not "#" in k and (groups[k]["points"] as PackedVector3Array).size() >= 8)
		# A beast's weak pieces: the biggest `MAX_WEAK` of them.
		var weak := keys.filter(func(k: String) -> bool: return k.begins_with("weak"))
		weak.sort_custom(func(a: String, b: String) -> bool:
				var na := (groups[a]["points"] as PackedVector3Array).size()
				var nb := (groups[b]["points"] as PackedVector3Array).size()
				return na > nb or (na == nb and a < b))
		keys = keys.filter(func(k: String) -> bool: return not k.begins_with("weak") or weak.find(k) < MAX_WEAK)
		keys.sort()
		return keys
	var sized: Array = []
	for k: String in keys:
		var fit := _fit(groups[k]["points"], Vector3.ZERO)
		var long: float = (fit[0] as Vector3).distance_to(fit[1]) + fit[2] * 2.0
		var thin: float = fit[2] * 2.0
		var tag: String = groups[k]["tag"]
		if tag == "body" or tag == "limb":
			if thin < MIN_THIN * scale or long < MIN_LONG * scale:
				continue
		elif long < MIN_LONG * scale * 0.5:
			continue
		sized.append([k, fit, PI * fit[2] * fit[2] * (long - fit[2] * 0.67)])
	sized.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	var kept: Array = []
	var kept_fits: Array = []
	for item: Array in sized:
		var k: String = item[0]
		var tag: String = groups[k]["tag"]
		var points: PackedVector3Array = groups[k]["points"]
		var inside := 0
		for p in points:
			for fit: Array in kept_fits:
				if Geometry3D.get_closest_point_to_segment(p, fit[0], fit[1]).distance_to(p) <= fit[2]:
					inside += 1
					break
		# A head or weak spot is kept unless one of its own kind covers it.
		var own_kind := kept.filter(func(o: String) -> bool: return groups[o]["tag"] == tag).size() > 0
		if float(inside) / points.size() >= COVERED and (tag in ["body", "limb"] or own_kind):
			continue
		kept.append(k)
		kept_fits.append(item[1])
		if kept.size() >= MAX_ZONES:
			break
	if verbose:
		for k: String in keys:
			print("   %s %s %s" % ["KEEP" if k in kept else "drop", groups[k]["tag"], k])
	if kept.filter(func(o: String) -> bool: return groups[o]["tag"] == "head").is_empty():
		print("%s: no head zone" % label)
	return kept


## A capsule round `points`: [a, b, radius, axis], its spine along the
## points' longest spread (the way `align` points, when given).
func _fit(points: PackedVector3Array, align: Vector3) -> Array:
	if points.is_empty():
		return [Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.UP]
	var centre := Vector3.ZERO
	for p in points:
		centre += p
	centre /= points.size()
	var cov := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for p in points:
		var d := p - centre
		cov.x += d * d.x
		cov.y += d * d.y
		cov.z += d * d.z
	var axis := Vector3(0.577, 0.577, 0.577)
	for i in 32:
		var next := cov * axis
		if next.length_squared() < 1e-12:
			break
		axis = next.normalized()
	if align != Vector3.ZERO and axis.dot(align) < 0.0:
		axis = -axis
	var along := PackedFloat32Array()
	var out := PackedFloat32Array()
	for p in points:
		var d := p - centre
		var t := d.dot(axis)
		along.append(t)
		out.append((d - axis * t).length())
	along.sort()
	out.sort()
	var lo := along[int(ENDS * (along.size() - 1))]
	var hi := along[int((1.0 - ENDS) * (along.size() - 1))]
	var r := out[int(REACH * (out.size() - 1))]
	r = maxf(r, 0.02)
	var a := centre + axis * (lo + r)
	var b := centre + axis * (hi - r)
	if lo + r > hi - r:
		a = centre + axis * (lo + hi) * 0.5
		b = a
	return [a, b, r, axis]


func _write(shapes: Dictionary, capsule_looks: Array[String]) -> void:
	var text := "extends RefCounted\n## Made by `tools/hit_bake` from the enemies' own models: do not edit by hand.\n"
	text += "## Each entry (`HitBody.key_for`: look@height) holds its zones' \"tags\" and,\n"
	text += "## per pose, three values a zone: its ends a, b and radius, in the body's space\n"
	text += "## (feet at 0, facing -Z). A pose that moves nothing is left out.\n\n"
	text += "const PITCH := %s\n" % PITCH
	text += "## Looks with nothing drawn to hit (their capsule is the zone).\n"
	text += "const CAPSULE_LOOKS := %s\n\n" % JSON.stringify(capsule_looks).replace(",", ", ")
	text += "const SHAPES := {\n"
	var keys := shapes.keys()
	keys.sort()
	for key: String in keys:
		var entry: Dictionary = shapes[key]
		text += "\t\"%s\": {\n\t\t\"name\": \"%s\",\n" % [key, entry["name"]]
		text += "\t\t\"tags\": %s,\n" % JSON.stringify(entry["tags"]).replace(",", ", ")
		for pose: String in [STAND, CROUCH, UP, DOWN]:
			if not entry.has(pose):
				continue
			var parts: Array[String] = []
			for v: Variant in entry[pose]:
				parts.append(_v(v) if v is Vector3 else "%.3f" % v)
			text += "\t\t\"%s\": [%s],\n" % [pose, ", ".join(parts)]
		text += "\t\t\"bound\": [%s, %.3f],\n\t},\n" % [_v(entry["bound"][0]), entry["bound"][1]]
	text += "}\n"
	if shapes.is_empty() or not shapes.has(PERSON):
		push_error("hit_bake: nothing measured, %s left as it was" % OUT)
		return
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("wrote ", OUT)


func _v(p: Vector3) -> String:
	return "Vector3(%.3f, %.3f, %.3f)" % [p.x, p.y, p.z]
