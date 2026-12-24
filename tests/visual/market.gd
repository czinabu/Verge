extends RefCounted
## `--market-only`: Market Row's Armory from the spots people stand, fixed in
## the shop's own space so a change can be shot from the same places: up the
## street, square to its front, at a window, in the door, at the counter,
## along both walls and back out to the street. Prints each view's draws.
## `--shop outfitter` looks at another front, `--views a,b` shoots only those,
## `--settle 8` waits fewer frames a view, `--people` puts the keepers in.

const GameSettings := preload("res://core/settings/game_settings.gd")
const Locals := preload("res://core/social/plaza_locals.gd")

## Name, eye, aim: +Z is the street, x along the front, from the door's foot.
const VIEWS := [
	["street", Vector3(9.4, 1.7, 7.0), Vector3(-1.5, 2.7, 0.0)],
	["front", Vector3(0, 1.7, 10.5), Vector3(0, 3.1, 0)],
	["window", Vector3(3.2, 1.65, 3.2), Vector3(5.2, 1.5, -1.5)],
	["door", Vector3(0, 1.7, 0.4), Vector3(0, 1.9, -10)],
	["counter", Vector3(-0.6, 1.7, -3.6), Vector3(0.2, 1.75, -10)],
	["left", Vector3(2.2, 1.7, -2.0), Vector3(-7.0, 1.6, -6.0)],
	["right", Vector3(-2.2, 1.7, -2.0), Vector3(7.0, 1.6, -6.0)],
	["out", Vector3(4.6, 1.7, -9.0), Vector3(-2.5, 1.7, 0)],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	if is_instance_valid(raid.player):
		raid.player.visible = false
	var locals: Node
	if "--people" in args:
		locals = Locals.new()
		locals.setup(raid)
		v.add_child(locals)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = maxf(1500.0, float(raid.map.get_meta("view_far", 1500.0)))
	raid.add_child(camera)
	camera.make_current()
	var shop := _option(args, "--shop", "armory")
	var place := Transform3D.IDENTITY
	for front: Dictionary in raid.map.get("_fronts"):
		if front.id == shop:
			place = Transform3D(Basis(Vector3.UP, front.yaw), front.at)
	var settle := int(_option(args, "--settle", "16"))
	var only := _option(args, "--views", "")
	for view: Array in VIEWS:
		if only != "" and str(view[0]) not in only.split(","):
			continue
		camera.look_at_from_position(place * (view[1] as Vector3), place * (view[2] as Vector3))
		await v._settle(settle)
		await v._shot(out_dir.path_join("market_%s_%s.png" % [shop, view[0]]))
		print("  %s: %d draw calls, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	if locals != null:
		locals.queue_free()
	raid.queue_free()
	await v._settle(2)


static func _option(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
