extends RefCounted
## Checks for the Regular man and woman ("rm", "rf"): the pack's Regular
## bodies as two more builds a player can pick, sharing the Superhero
## builds' outfits and ownership, worn by bots, measured for armor and
## given the suit. Called from the test runner.

const Human := preload("res://core/visual/human.gd")
const BodyFit := preload("res://core/visual/body_fit.gd")
const SuitShape := preload("res://core/visual/suit_shape.gd")
const CharacterPanel := preload("res://core/ui/character_panel.gd")


static func run(t: Node) -> void:
	print("Regular builds")
	t.check("rm" in Human.BUILDS and "rf" in Human.BUILDS and Human.BUILDS[0] == "m",
			"the Regular man and woman are builds, and an unknown build still falls back to the first")
	var named := {}
	for build: String in Human.BUILDS:
		named[Human.BUILD_NAMES.get(build, "")] = true
	t.check(named.size() == Human.BUILDS.size() and not named.has(""), "every build has a name of its own")

	# They wear the Superhero builds' outfits, and own them together.
	for pair: Array in [["rm", "m"], ["rf", "f"]]:
		var build: String = pair[0]
		var family: String = pair[1]
		t.check(Human.FAMILY.get(build) == family and Human.OUTFITS[build] == Human.OUTFITS[family]
				and Human.STARTER[build] == Human.STARTER[family] and Human.HAIR[build] == Human.HAIR[family],
				"build %s wears build %s's outfits and starter clothes" % [build, family])
		t.check(ResourceLoader.exists(Human.rig_path(build)), "build %s has its body" % build)
	t.check(Human.outfit_id("rm", "King") == Human.outfit_id("m", "King")
			and Human.outfit_id("rf", "Punk") == "f_Punk" and Human.outfit_id("m", "Punk") == "m_Punk",
			"an outfit owned on one body of a pair is owned on the other")
	t.check(Human.wearable("rm", ["m_King"]).has("King") and not Human.wearable("rf", ["m_King"]).has("King"),
			"an owned outfit is wearable on its pair only")
	var kept := Human.sanitize({"build": "rf", "head": "Punk", "body": "Worker", "style": "bob"})
	t.check(kept["build"] == "rf" and kept["head"] == "Punk" and kept["body"] == "Worker" and kept["style"] == "bob",
			"a Regular look survives cleaning")
	# Every body is free (Caleb's call): owning nothing never takes one away.
	t.check(Human.BUILDS.all(func(b: String) -> bool: return Human.player_look({"build": b}, [])["build"] == b),
			"every body is free to every player")
	var locked := Human.player_look({"build": "rm", "head": "King"}, [])
	t.check(locked["build"] == "rm" and locked["head"] in Human.STARTER["rm"], "and still needs its outfits owned")
	t.check(Human.player_look({"build": "rm", "head": "King"}, ["m_King"])["head"] == "King",
			"which owning it on the Superhero man covers")

	# A world's crowd (a pool named by the Superhero builds) is drawn on all four bodies.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen := {}
	var in_pool := true
	for i in 200:
		var look := Human.random(rng, {"m": ["Swat", "Punk"], "f": ["Soldier"]})
		seen[look["build"]] = true
		var allowed: Array = ["Swat", "Punk"] if look["build"] in ["m", "rm"] else ["Soldier"]
		in_pool = in_pool and Human.SLOTS.all(func(slot: String) -> bool: return look[slot] in allowed)
	t.check(seen.size() == 4, "bots and crowds are drawn on all four bodies")
	t.check(in_pool, "and only in the outfits their world gives them")
	var only_f := Human.random(rng, {"f": ["Worker"]})
	t.check(only_f["build"] in ["f", "rf"], "a pool for one family keeps to it")

	# The customizer offers them.
	var panel := CharacterPanel.new()
	var offered: Array = panel.options_for("build").map(func(o: Array) -> String: return o[0])
	t.check("rm" in offered and "rf" in offered, "the mirror offers the Regular man and woman")
	panel.free()

	# Each body is cut and dressed as the others are.
	for build: String in ["rm", "rf"]:
		var rig: Node3D = (load(Human.rig_path(build)) as PackedScene).instantiate()
		var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		var parts := skeleton != null
		var hair := skeleton != null
		if skeleton:
			for node: String in Human.SLOT_NODES.values():
				parts = parts and skeleton.find_child(node, false, false) is MeshInstance3D
			for table: Dictionary in [Human.STYLES, Human.FACIAL]:
				for id: String in table:
					for mesh: String in table[id][1]:
						hair = hair and skeleton.find_child(mesh.get_slice(":", 0), false, false) is MeshInstance3D
			for bone: String in ["Hips", "Chest", "Head", "Wrist.L", "Wrist.R", "Foot.L", "Index1.R"]:
				parts = parts and skeleton.find_bone(bone) >= 0
		t.check(parts, "build %s is cut into the four parts on the game's bones" % build)
		t.check(hair, "build %s carries every hairstyle and beard" % build)
		rig.free()
		# Measured for armor, and given the suit.
		t.check(BodyFit.build_of(build) == build, "build %s is measured for armor" % build)
		t.check(SuitShape.PARTS.all(func(part: String) -> bool: return ResourceLoader.exists(SuitShape.baked_path(build, part))),
				"build %s has its suit baked" % build)
	# The Regular bodies stand about as tall as the Superhero ones, and slimmer.
	t.check(absf(BodyFit.bone("rm", "Head").y - BodyFit.bone("m", "Head").y) < 0.15
			and absf(BodyFit.bone("rf", "Head").y - BodyFit.bone("f", "Head").y) < 0.15,
			"a Regular body stands near its pair's height")
	t.check(BodyFit.reach("rm", BodyFit.bone("rm", "Chest").y, PI * 0.5) < BodyFit.reach("m", BodyFit.bone("m", "Chest").y, PI * 0.5),
			"the Regular man's chest is narrower than the Superhero man's")
