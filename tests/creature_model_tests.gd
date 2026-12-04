extends RefCounted
## The wildlife sculpted in Blender (`CreatureModel`,
## `tools/blender/creatures`): every skin that names a model has it, worn on
## the robot skeleton its body already plays, every bind on a bone of it;
## every attack clip a skin names is there with its marks in order; and a
## beast's attack follows its melee's own timing, windup, blow and recovery,
## so what a player reads is what is about to land.

const CreatureModel := preload("res://core/visual/creature_model.gd")
const SKELETON_SCENE := "res://assets/characters/Leela.glb"


static func run(t: Node) -> void:
	print("Sculpted wildlife")
	var skins: Dictionary = Look.SKINS
	var models := 0
	for look: String in skins:
		var def: Dictionary = skins[look]
		if def.has("model"):
			models += 1
			t.check(CreatureModel.has_model(str(def["model"])), "'%s' has its sculpted model" % look)
		if def.has("attack_clip"):
			var clip: Dictionary = CreatureModel.attack(str(def["attack_clip"]))
			t.check(not clip.is_empty(), "'%s' has its attack clip %s" % [look, def["attack_clip"]])
			if not clip.is_empty():
				var m: Dictionary = clip["marks"]
				t.check(0 < int(m["lead"]) and int(m["lead"]) < int(m["hit"]) and int(m["hit"]) < int(m["follow_end"])
						and int(m["follow_end"]) < int(m["ready"]),
						"%s's marks run windup, blow, follow-through, ready" % def["attack_clip"])
				t.check((clip["anim"] as Animation).length * float(clip["fps"]) >= float(m["ready"]) - 1.0,
						"%s's clip lasts until it is back at ready" % def["attack_clip"])
	t.check(models >= 10, "the marsh's beasts and the feral all name a sculpted model (%d)" % models)

	# Worn on the skeleton: one skinned mesh, every bind on one of its bones.
	var scene := load(SKELETON_SCENE) as PackedScene
	var root := scene.instantiate()
	var skeleton: Skeleton3D = null
	for node in root.find_children("*", "Skeleton3D", true, false):
		skeleton = node
		break
	t.check(skeleton != null, "the walking skeleton loads")
	if skeleton != null:
		var made := CreatureModel.wear(skeleton, "marsh_stalker", {}, Color(0.5, 1, 0.6))
		var body := skeleton.get_node_or_null("CreatureModel") as MeshInstance3D
		t.check(body != null and body.skin != null, "the stalker's model hangs skinned on the skeleton")
		t.check(not made.is_empty(), "its hide is dressed in the baked material (for the hit flash)")
		if body != null and body.skin != null:
			var all_bones := true
			for i in body.skin.get_bind_count():
				all_bones = all_bones and skeleton.find_bone(body.skin.get_bind_name(i)) >= 0
			t.check(all_bones, "every bind of the stalker's skin is a bone of the skeleton")
		if body != null:
			# Let go of the dressed surfaces before the body goes: freeing a
			# shader material's instance outside the tree logs an error on a
			# headless run.
			for i in body.get_surface_override_material_count():
				body.set_surface_override_material(i, null)
	root.free()

	# The clip follows the melee's phases.
	var marks := {"lead": 12, "hit": 16, "follow_end": 22, "ready": 34}
	t.check(CreatureModel.attack_time(null, marks, 30.0) < 0.0, "no melee, no attack pose")
	var melee := MeleeWeapon.new()
	t.check(CreatureModel.attack_time(melee, marks, 30.0) < 0.0, "a melee at rest holds no attack pose")
	melee.free()
