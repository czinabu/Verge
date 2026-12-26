extends RefCounted
## Getting off a vehicle that is still rolling (`Vehicle._part_from`). To the
## physics whoever got off sits in the seat until the tick is over, and a
## vehicle already solid to them was pushed down out of them, through open
## ground, which is solid from above only: on Ashfront two bikes in five
## were lost that way.
## `-- --groups vehicle_step_off` runs just these.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
## How far apart they ride, in metres, and how many of each kind.
const LANE := 14.0
const RIDES := 24


## The ground's height: long low swells, as open ground has.
static func _height(x: float, z: float) -> float:
	return sin(x * 0.11) * 0.7 + cos(z * 0.13 + x * 0.05) * 0.8


## Open ground as a map lays it: a height field, a metre a cell.
static func _ground(arena: Node3D, size: int) -> void:
	var field := HeightMapShape3D.new()
	field.map_width = size
	field.map_depth = size
	var heights := PackedFloat32Array()
	for j in size:
		for i in size:
			heights.append(_height(i - (size - 1) * 0.5, j - (size - 1) * 0.5))
	field.map_data = heights
	var col := CollisionShape3D.new()
	col.shape = field
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	body.add_child(col)
	arena.add_child(body)


static func run(t: Node) -> void:
	print("Vehicles: getting off while it still rolls")
	var arena := Node3D.new()
	t.add_child(arena)
	arena.position = Vector3(-5200, 0, 4200)
	_ground(arena, 129)
	for id: String in ["bike_scrapper", "bike_raider", "rover_warden"]:
		var rides: Array[Array] = []
		for i in RIDES:
			var at := Vector3((i % 6 - 2.5) * LANE, 0.0, (i / 6 - 1.5) * LANE)
			var bike = VehicleScript.new()
			bike.setup(id)
			arena.add_child(bike)
			bike.position = at + Vector3(0, _height(at.x, at.z) + 0.6, 0)
			bike.heading = i * 0.7
			bike.rotation.y = bike.heading
			var rider := Actor.new()
			arena.add_child(rider)
			rider.position = bike.position + Vector3(0, 6, 0)
			rides.append([bike, rider])
		await t.frames(2)
		for ride in rides:
			ride[0].mount(ride[1])
			ride[1].cmd.move = Vector2(0, 1)
		await t.frames(50)
		var rolling := rides.filter(func(ride: Array) -> bool: return ride[0].speed > 2.0 and ride[0].is_on_floor())
		for i in rides.size():
			# Half get off at the key, inside the vehicle's own tick, and the
			# others from outside it, the way a world lets everyone off.
			rides[i][1].cmd.move = Vector2.ZERO
			if i % 2 == 0:
				rides[i][1].cmd.interact_pressed = true
			else:
				rides[i][0].dismount()
		await t.frames(3)
		var off := rides.filter(func(ride: Array) -> bool:
			return ride[0].rider == null and ride[0].get_collision_exceptions().is_empty() \
					and ride[1].get_collision_exceptions().is_empty())
		await t.frames(40)
		var under := rides.filter(func(ride: Array) -> bool:
			var p: Vector3 = ride[0].position
			return p.y < _height(p.x, p.z) - 0.5)
		t.check(rolling.size() > RIDES / 2 and under.is_empty(),
				"a %s left rolling stays on the ground (%d of %d were rolling, %d fell through)"
				% [ItemDB.item_name(id), rolling.size(), RIDES, under.size()])
		t.check(off.size() == RIDES, "and it is solid again to whoever got off (%d of %d)" % [off.size(), RIDES])
		for ride in rides:
			ride[0].queue_free()
			ride[1].queue_free()
		await t.frames(2)
	arena.queue_free()
	await t.frames(2)
