extends RefCounted
## `--ash-walk-only`: the Ashfront art slice's matched views, from the
## Cinder Gate's yard out through its gate to the mouth of the Works, with
## the Forge as the far landmark. Every view is fixed in world space so a
## later capture of new art shoots the same frames.
## Drawn on the "High" graphics pick, the one players get (a cloud machine's
## software renderer would start on "Lowest": no fog, bloom or bounce light).
## `--views a,b` picks some, `--settle 10` waits fewer frames a view.

const AshMap := preload("res://worlds/ashfront/map.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
## The moment the sun's shafts are held at (s, their own clock).
const SHAFT_TIME := 30.0


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	raid.player.visible = false
	# The quiet mood, held: the war's sky and fog change with the fighting.
	raid.war.intensity = 0.0
	raid.war.set("scale", 0.0)
	raid.map.get_node("WarMood").follow = 100.0
	# Held still, so two captures differ only by what was changed: the sun's
	# shafts at one moment, the Forge's searchlights at one angle.
	var shafts: Node = raid.map.find_child("SunShafts", true, false)
	if shafts != null:
		shafts.set_process(false)
		shafts.call("_place", SHAFT_TIME)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 1500.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(p: Vector2) -> float: return float(raid.map.call("ground_height", p.x, p.y))
	var at3 := func(p: Vector2, up: float) -> Vector3: return Vector3(p.x, ground.call(p) + up, p.y)
	# The Cinder Gate is drop point 2; `out` points at the rim behind it.
	var out := Vector2.from_angle(TAU * 2.5 / AshMap.PLAYER_SPAWNS)
	var gate := out * AshMap.SPAWN_RING
	var side := out.orthogonal()
	var mouth := Vector2(0.0, AshMap.WORKS_FROM)
	var forge := AshMap.FORGE_AT
	# Name, eye, eye height, aim, aim height.
	var views := [
		["01_yard_out", gate + out * 3.0 - side * 3.5, 1.7, gate - out * 13.6, 4.5],
		["02_gate_front", gate - out * 28.0 + side * 5.0, 1.7, gate - out * 13.6, 4.0],
		["03_field", gate - out * 34.0, 1.7, (mouth + forge) * 0.5, 12.0],
		["04_works_mouth", mouth + Vector2(2.0, 16.0), 1.7, forge, 14.0],
		["05_works_street", mouth + Vector2(3.0, -6.0), 1.7, forge, 10.0],
		["07_roofs", Vector2(30, 225), 24.0, Vector2(12, 170), 8.0],
		["08_tank", gate - out * 40.0, 1.7, gate - out * 60.0 - side * 14.0, 1.0],
		["06_high", gate + out * 10.0, 30.0, mouth + Vector2(0, -30), 0.0],
	]
	var settle := 40
	var at_settle := args.find("--settle")
	if at_settle >= 0 and at_settle + 1 < args.size():
		settle = int(args[at_settle + 1])
	var only := PackedStringArray()
	var at_views := args.find("--views")
	if at_views >= 0 and at_views + 1 < args.size():
		only = args[at_views + 1].split(",")
	for view: Array in views:
		if not only.is_empty() and not only.has(view[0]):
			continue
		camera.look_at_from_position(at3.call(view[1], view[2]), at3.call(view[3], view[4]))
		await v._settle(settle)
		for k in raid.map._searchlights.size():
			raid.map._searchlights[k].rotation.y = PI * k + 0.6
		await v._shot(out_dir.path_join("ash_%s.png" % view[0]))
		print("ash_%s: %d draws, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	raid.queue_free()
