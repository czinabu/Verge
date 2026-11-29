extends RefCounted
## A parked vehicle nobody rides stops posing its body once it has stood
## still a while (`Vehicle._at_rest`, view only), and any move wakes it.
## `-- --groups vehicle_rest` runs just these.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")


static func run(t: Node) -> void:
	print("Vehicles: a parked one rests its pose")
	var arena := Node3D.new()
	t.add_child(arena)
	arena.position = Vector3(0, 0, -2900)
	var ground := StaticBody3D.new()
	ground.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 60)
	ground.add_child(shape)
	arena.add_child(ground)
	ground.position = Vector3(0, -0.5, 0)

	var v = VehicleScript.new()
	v.setup("bike_scrapper")
	v.pose_headless = true
	v.rest_after_frames = 20
	arena.add_child(v)
	v.position = Vector3(0, 0.6, 0)
	await t.frames(5)
	t.check(not v._at_rest(), "a bike just set down is still posed")
	await t.frames(v.rest_after_frames + 60)
	t.check(v._still_frames > v.rest_after_frames, "an empty bike standing still comes to rest")
	var model: Node3D = v.get_node("Model")
	var before: Transform3D = model.transform
	await t.frames(10)
	t.check(model.transform.is_equal_approx(before), "at rest, its body holds its pose")

	v.heading = PI / 2.0
	v.rotation.y = v.heading
	await t.frames(2)
	t.check(v._still_frames < v.rest_after_frames, "turned, it wakes and is posed again")

	var hover = VehicleScript.new()
	hover.setup("bike_scrapper")
	hover.hovers = true
	hover.rest_after_frames = 20
	arena.add_child(hover)
	hover.position = Vector3(6, 0.6, 0)
	await t.frames(v.rest_after_frames + 40)
	t.check(not hover._at_rest(), "a hover never rests: it bobs on its cushion")
	arena.queue_free()
