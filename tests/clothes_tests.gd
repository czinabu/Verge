extends RefCounted
## Checks for the modelled clothes (`Clothes`): every part a modelled outfit
## names is there, is one surface on the body's own skeleton within its
## triangle budget, is worn in place of the part it covers, closes up under
## an armor frame and a flight rig, and is left out of crowds.

const Human := preload("res://core/visual/human.gd")
const Clothes := preload("res://core/visual/clothes.gd")
## The most triangles a part may have up close.
const MOST := {"body": 12500, "legs": 6000, "feet": 7500}


static func run(t: Node) -> void:
	print("Modelled clothes")
	for outfit: String in Clothes.MODELLED:
		t.check(Human.SUIT_STYLES.has(outfit) and Human.SUITS.has(outfit), "%s has a drawn style and colours for crowds" % outfit)
		for build: String in Clothes.MODELLED[outfit]:
			_check_meshes(t, outfit, build)
			_check_worn(t, outfit, build)

	t.check(not Clothes.has("Farmer", "f") and not Clothes.has("King", "f"), "an outfit is modelled only for the builds it was made on")
	for build: String in Human.BUILDS:
		t.check(Human.OUTFITS[build].keys().all(func(o: String) -> bool: return Clothes.has(o, build)), "every outfit build %s can wear is modelled" % build)
	for build: String in Human.BUILDS:
		t.check(Human.STARTER[build].any(func(o: String) -> bool: return Clothes.has(o, build)), "build %s has modelled starter clothes" % build)

	var boots := func(outfit: String) -> Vector3:
		return Human.suit_for(Human.sanitize(_look("m", outfit)), "feet")["leather"]
	t.check(boots.call("Swat") == Human.LEATHER["Swat"] and boots.call("Field") == Human.BROWN_LEATHER,
			"an outfit's boots and belt are its own leather, brown unless it names one")

	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var plain := true
	var dressed := true
	for i in 12:
		# Outfits that are modelled for the build: the mark is what keeps
		# them drawn, also through the checks a look goes through.
		var look := Human.sanitize(Human.random(rng, {"m": ["Farmer", "Casual_2"], "f": ["Worker", "Casual"]}))
		var rig := Human.build(Look, look)
		plain = plain and rig != null and not rig.find_children("Part*", "MeshInstance3D", true, false).any(Clothes.worn)
		if rig != null:
			rig.free()
		var mine := Human.player_look(look)
		dressed = dressed and not mine.has("drawn") and Clothes.dresses(mine, "body")
	t.check(plain, "a crowd's and a bot's clothes stay drawn")
	t.check(dressed, "the same look on a player is modelled")

	await _check_fits(t)


static func _look(build: String, outfit: String) -> Dictionary:
	return {"build": build, "head": outfit, "body": outfit, "legs": outfit, "feet": outfit}


static func _check_meshes(t: Node, outfit: String, build: String) -> void:
	var sound := true
	var within := true
	var skinned := true
	var rig: Node = (load(Human.rig_path(build)) as PackedScene).instantiate()
	for slot: String in Clothes.PARTS:
		var part := rig.find_child(Clothes.PARTS[slot], true, false) as MeshInstance3D
		for fit_name: String in [""] + Clothes.FITS[slot]:
			var mesh := load(Clothes.mesh_path(outfit, build, Clothes.PARTS[slot], fit_name)) as ArrayMesh
			if mesh == null or mesh.get_surface_count() != 1:
				sound = false
				continue
			var arrays := mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			within = within and index.size() / 3 <= MOST[slot]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := weights.size() / maxi(1, points.size())
			for v in points.size():
				var sum := 0.0
				for k in per:
					sum += weights[v * per + k]
					skinned = skinned and bones[v * per + k] < part.skin.get_bind_count()
				skinned = skinned and absf(sum - 1.0) < 0.02
	rig.free()
	t.check(sound, "%s on build %s: every part and fit is there, one surface each" % [outfit, build])
	t.check(within, "%s on build %s: every part is within its triangle budget" % [outfit, build])
	t.check(skinned, "%s on build %s: every point follows the body's own bones" % [outfit, build])


static func _check_worn(t: Node, outfit: String, build: String) -> void:
	var rig := Human.build(Look, Human.sanitize(_look(build, outfit)))
	var worn := rig != null
	for slot: String in Clothes.PARTS:
		var part := rig.find_child(Clothes.PARTS[slot], true, false) as MeshInstance3D if rig != null else null
		worn = worn and part != null and Clothes.worn(part) \
				and part.mesh == load(Clothes.mesh_path(outfit, build, Clothes.PARTS[slot]))
	t.check(worn, "%s on build %s takes the place of the body under it" % [outfit, build])
	if rig != null:
		rig.free()
	# One piece at a time, with another outfit's.
	var other := "Punk" if outfit != "Punk" else "Suit"
	var mixed := Human.build(Look, Human.sanitize({"build": build, "body": other, "legs": outfit, "feet": other}))
	var only := mixed != null
	for slot: String in Clothes.PARTS:
		var part := mixed.find_child(Clothes.PARTS[slot], true, false) as MeshInstance3D if mixed != null else null
		only = only and part != null and Clothes.worn(part) \
				and part.mesh == load(Clothes.mesh_path(outfit if slot == "legs" else other, build, Clothes.PARTS[slot]))
	t.check(only, "%s on build %s: the trousers can be worn with another outfit's top and boots" % [outfit, build])
	if mixed != null:
		mixed.free()


## On a player: which fit is worn under a frame, a rig and nothing.
static func _check_fits(t: Node) -> void:
	var was_enabled: bool = Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 31, [Loadout.BARE])
	var player := raid.player
	Look.set_appearance(player, Human.sanitize(_look("m", "Field")))
	Loadout.wear_frame(player, "")
	Loadout.wear_rig(player, "")
	await t.frames(8)
	var skin := player.get_node("Skin")
	t.check(_fit_of(skin, "body") == "" and _fit_of(skin, "legs") == "", "with nothing over it the cloth hangs loose")
	Loadout.wear_rig(player, "jetpack_mk1")
	await t.frames(8)
	t.check(_fit_of(skin, "body") == "strapped" and _fit_of(skin, "legs") == "", "under a flight rig the jacket lies flat across the back")
	Loadout.wear_frame(player, "frame_trooper")
	await t.frames(8)
	t.check(_fit_of(skin, "body") == "framed" and _fit_of(skin, "legs") == "framed" and _fit_of(skin, "feet") == "framed",
			"under an armor frame every piece lies close")
	Loadout.wear_frame(player, "")
	Loadout.wear_rig(player, "")
	await t.frames(8)
	t.check(_fit_of(skin, "body") == "" and _fit_of(skin, "feet") == "", "taken off, the cloth hangs loose again")
	raid.queue_free()
	Look.enabled = was_enabled
	await t.frames(2)


static func _fit_of(skin: Node, slot: String) -> String:
	var part := (skin._skeleton as Node).find_child(Clothes.PARTS[slot], true, false) as MeshInstance3D
	if part == null or not Clothes.worn(part):
		return "drawn"
	for fit_name: String in [""] + Clothes.FITS[slot]:
		if part.mesh == load(Clothes.mesh_path("Field", "m", Clothes.PARTS[slot], fit_name)):
			return fit_name
	return "?"
