extends RefCounted
## Ashfront's "buried front" look (`worlds/ashfront/buried.gd`): what could
## go wrong with it without a picture showing it. Check the look itself with
## `visual_check.tscn -- <dir> --ash-walk-only`.

const BURIED := preload("res://worlds/ashfront/buried.gd")
const MAP := preload("res://worlds/ashfront/map.gd")


static func run(t: Node) -> void:
	_test_ash(t)
	_test_gate(t)
	_test_drifts(t)
	_test_trail(t)


## Ash is a dirty, warm mid-grey: pale or blue, it reads as Frostline's snow.
static func _test_ash(t: Node) -> void:
	var look: Dictionary = PlanetTypes.get_type("ashland").ground
	for key: String in ["patch_a", "patch_b"]:
		var ash: Color = look[key]
		t.check(ash.v > 0.25 and ash.v < 0.45 and ash.r > ash.g and ash.g > ash.b,
				"the ground's ash is a warm mid-grey, never snow (%s %s)" % [key, ash])
	var earth: Color = look["base_a"]
	t.check(earth.v < (look["patch_b"] as Color).v, "and the churned earth under it is darker")
	t.check(is_zero_approx(float(look["patch_molten"])), "the ash does not light itself as molten rock does")
	for ash: Color in [MAP.ASH, MAP.ROOF_ASH]:
		t.check(ash.v < 0.6 and ash.r > ash.g and ash.g > ash.b, "ash on roofs and wrecks keeps the same warmth (%s)" % ash)


## Nothing hangs in the gateway at head height.
static func _test_gate(t: Node) -> void:
	var low := MAP.BEAM_UP - BURIED.hook_reach()
	t.check(low > 2.2, "the gate's chains and hooks hang over head height (%.2f m)" % low)
	var kit := KitMesh.new()
	BURIED.gate_post(kit, Vector3.ZERO, Basis(), 6.5)
	BURIED.gate_beam(kit, Vector3(0, 6, 0), Basis())
	BURIED.blast_wall(kit, Vector3.ZERO, Basis(), 6.0, RandomNumberGenerator.new())
	var node := kit.node("Gate", BURIED.looks(MAP.ASH, StandardMaterial3D.new()))
	t.check(node != null and node.mesh.get_surface_count() <= 7,
			"a gate and its walls are one mesh, a draw a material")
	if node != null:
		node.free()


## Loose ash is walked through, so it stays lower than a step, and its outer
## edge goes under the ground rather than floating.
static func _test_drifts(t: Node) -> void:
	var ground := func(x: float, _z: float) -> float: return x * 0.1
	var feet := BURIED.box_feet(Vector2(4, 9), Vector2(8, 3), 0.7, 0.9, 2.0)
	t.check(feet.size() == 4, "a box has four feet for ash to lie against")
	for foot: Array in feet:
		var mid: Vector2 = ((foot[0] as Vector2) + (foot[1] as Vector2)) * 0.5
		t.check((mid - Vector2(4, 9)).dot(foot[2]) > 0.0, "and each drift runs out from it, not into it")
	var arrays := BURIED.drift_arrays(feet, ground, 5)
	var high := -INF
	var low := INF
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var over: float = v.y - ground.call(v.x, v.z)
		high = maxf(high, over)
		low = minf(low, over)
	t.check(high <= BURIED.DRIFT_HIGH + 0.001 and high > 0.1 and low < 0.0,
			"a drift is never higher than a step however high it is asked for (%.2f m)" % high)
	t.check(BURIED.drift_arrays([], ground, 5).is_empty(), "and no feet make no drifts")


## A trail is one strip among the ground's marks, drawn in the same draw.
static func _test_trail(t: Node) -> void:
	var ground := func(_x: float, _z: float) -> float: return 0.0
	var arrays := GroundDress.mark_arrays([{"path": PackedVector2Array([Vector2.ZERO, Vector2(0, 20), Vector2(6, 40)]),
			"color": Color.GRAY, "strength": 1.0, "lift": 0.1}], ground)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	t.check(verts.size() > 0 and (arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).size() == verts.size()
			and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == verts.size(),
			"a trail carries its kind on every point")
	var widest := 0.0
	for v in verts:
		widest = maxf(widest, absf(v.x))
	t.check(widest < 6.0 + GroundDress.TRAIL_HALF + 0.5, "and stays along its path")
