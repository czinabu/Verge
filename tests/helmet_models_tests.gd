extends RefCounted
## The five tiered and scrap helmets as Caleb picked them: the parts that make
## each look, the window the light bar sits in, the clamp the lamp sits in,
## the throat they close, and what they cost to draw. View only.

const SkinScript := preload("res://core/visual/actor_skin.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const HelmetModel := preload("res://core/visual/helmet_model.gd")
const SIZE := Vector3(0.27, 0.31, 0.31)
const PARTS := {
	"": ["Patch", "Crack", "Filter", "Mask", "Wrap"],
	"zoom": ["Guard", "Lens0", "ChinPiece", "Antenna"],
	"scan": ["Band", "BandLight", "Face"],
	"threat": ["Brow", "Ridge", "SlitLight", "Sensor"],
	"thermal": ["Lens", "LensGlass", "Hose", "BackGlow"],
}


static func run(t: Node) -> void:
	print("Helmet models")
	for mode: String in PARTS:
		_model(t, mode)
	for mode: String in HelmetModel.VITALS:
		_window(t, mode)
	await _worn(t)


static func _model(t: Node, mode: String) -> void:
	var helmet: Node3D = SkinScript.build_helmet(mode, Color.WHITE, SIZE, Color.GRAY)
	var missing := (PARTS[mode] as Array).filter(func(part: String) -> bool: return not GearShapes.has_part(helmet, part))
	t.check(missing.is_empty(), "the \"%s\" helmet has the parts of its look (missing: %s)" % [mode, missing])
	var draws := 0
	var tris := 0
	var points := PackedVector3Array()
	for mi: MeshInstance3D in helmet.find_children("*", "MeshInstance3D", true, false):
		draws += mi.mesh.get_surface_count()
		for v in mi.mesh.get_faces():
			points.append(mi.transform * v)
	tris = points.size() / 3
	helmet.free()
	t.check(draws <= 11 and tris <= 16000, "it is cheap to draw (%d draws, %d triangles)" % [draws, tris])
	# Closed at the throat: cloth or rubber on every side under the jaw.
	var sides := {}
	for p in points:
		if p.y < -0.13 and p.y > -0.17:
			sides[int(floor((atan2(p.x, p.z) + PI) / TAU * 8.0)) % 8] = true
	t.check(sides.size() == 8, "it closes the neck all the way round (%d of 8 sides)" % sides.size())
	# The lamp's barrel is held, not floating beside the shell.
	var near := INF
	var lamp := Vector3(0.138, 0.05, -0.06)
	for p in points:
		near = minf(near, p.distance_to(Vector3(lamp.x, lamp.y, clampf(p.z, lamp.z - 0.052, lamp.z + 0.052))))
	t.check(near < 0.02, "the lamp sits in its clamp (%.0f mm from the barrel's middle)" % (near * 1000.0))


## The light bar's window faces open air, and the model is close behind it.
static func _window(t: Node, mode: String) -> void:
	var helmet: Node3D = SkinScript.build_helmet(mode, Color.WHITE, SIZE, Color.GRAY)
	var at: Vector3 = helmet.get_meta("vitals")
	var ahead := 0
	var gap := INF
	for mi: MeshInstance3D in helmet.find_children("*", "MeshInstance3D", true, false):
		var faces := mi.mesh.get_faces()
		for x: float in [-0.055, 0.0, 0.055]:
			for y: float in [-0.007, 0.007]:
				var from := mi.transform.affine_inverse() * (at + Vector3(x, y, 0.0))
				for i in range(0, faces.size(), 3):
					if Geometry3D.ray_intersects_triangle(from + Vector3(0, 0, 0.0005), Vector3(0, 0, 1), faces[i], faces[i + 1], faces[i + 2]) != null:
						ahead += 1
					if x == 0.0:
						var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3(0, 0, -1), faces[i], faces[i + 1], faces[i + 2])
						if hit != null:
							gap = minf(gap, from.z - (hit as Vector3).z)
	helmet.free()
	t.check(ahead == 0 and gap < 0.02, "the light bar on the \"%s\" helmet is in the open and on the shell (%d in front, %.0f mm off it)" % [mode, ahead, gap * 1000.0])


## Worn, the bar is part of the helmet: it goes with it to the next one.
static func _worn(t: Node) -> void:
	var was_on := Look.enabled
	Look.enabled = true
	var actor := Actor.new()
	t.add_child(actor)
	actor.set_physics_process(false)
	Loadout.equip(actor, ["rifle_scrap", "helm_warden"])
	Loadout.arrive_unarmed(actor)
	Look.dress_actor_now(actor)
	await t.frames(5)
	var skin := actor.get_node("Skin")
	t.check(is_instance_valid(skin._vitals) and skin._vitals.get_parent() == skin._helmet_model and skin._vitals.visible,
			"the light bar hangs on the helmet")
	Loadout.wear_helmet(actor, "helm_ember")
	await t.frames(5)
	t.check(is_instance_valid(skin._vitals) and skin._vitals.get_parent() == skin._helmet_model and skin._vitals.visible,
			"and is there on the next helmet put on")
	Loadout.wear_helmet(actor, "")
	await t.frames(5)
	t.check(not is_instance_valid(skin._vitals) or not skin._vitals.is_visible_in_tree(), "bare-headed there is none")
	actor.queue_free()
	Look.enabled = was_on
	await t.frames(2)
