extends RefCounted
## Every room of the home base in every style, whole and small, and every
## hub shape (docs/systems/home-base.md "Room to use it"): what is on show
## and every station can be aimed at and used from the open floor, nothing
## takes another's aim or stands in the furniture, and the floor is one
## space you can walk. `--map` after the runner's own arguments prints each
## room's floor and its numbers.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const BaseLayout := preload("res://core/base/base_layout.gd")

## The floor is looked at every this many metres.
const STEP := 0.2
## A thing is easy to use if it can be aimed at, its middle and all but one
## of the places near its edges, from this many of those places in front of it, within this reach
## (`Actor.interact_range` is 3.5) and with the head tipped no more than this.
const PLACES := 10
const REACH := 3.2
const TIP := 40.0
## No more floor than this may be cut off (square metres): the ring gear
## hall's back corners, behind its stands, are the most.
const CUT_OFF := 4.0


static func run(t: Node) -> void:
	print("Base layouts")
	var show_map := "--map" in OS.get_cmdline_user_args()
	var scope := LaunchScope.on
	# Every room and every spot, the ones the launch holds back too.
	LaunchScope.on = false
	var stash: Array[String] = []
	for id: String in ItemDB.all_ids():
		stash.append(id)
	var base := HomeBase.new()
	t.add_child(base)
	var small := BaseUpgrades.full()
	for room: String in BasePlan.ROOMS:
		small.erase(str(BasePlan.ROOMS[room]["opens"]))
	# Only offered once the armory is whole.
	small.erase("heavy_wall")
	var starter: Array[String] = []
	for form: Array in [["whole", BaseUpgrades.full()], ["small", small], ["starter", starter]]:
		for n in 3:
			var plan := BasePlan.clean(null)
			for room: String in BasePlan.STYLES:
				plan["styles"][room] = BasePlan.STYLES[room].keys()[n]
			base.show_gear(stash, {}, form[1], plan)
			await t.get_tree().physics_frame
			await t.get_tree().physics_frame
			base.player.global_position = base.to_global(base.spawn_point)
			for room: String in BasePlan.STYLES:
				if form[0] != "whole" and (str(BasePlan.ROOMS[room]["opens"]) == ""):
					continue
				var found := audit(base, room)
				var title := "%s %s %s" % [room, plan["styles"][room], form[0]]
				if show_map:
					print("\n== %s: %d%% of the floor open, %d%% of that wide" % [title, found["open"], found["wide"]])
					print("\n".join(PackedStringArray(found["map"])))
					for line: String in found["notes"]:
						print("   ", line)
				t.check(found["faults"].is_empty(), "%s: everything in it is easy to use (%s)" % [title, "; ".join(PackedStringArray(found["faults"]))])
	for shape: String in BasePlan.SHAPES:
		var plan := BasePlan.clean(null)
		plan["shape"] = shape
		base.show_gear(stash, {}, BaseUpgrades.full(), plan)
		await t.get_tree().physics_frame
		await t.get_tree().physics_frame
		var faults := _hub_faults(base)
		t.check(faults.is_empty(), "the %s: every way through it is clear (%s)" % [shape, "; ".join(faults)])
	base.queue_free()
	await t.frames(2)
	LaunchScope.on = scope


## What is in the way in the hub as it stands: a body two abreast walks from
## where you come in to the front of every ground-floor doorway, the
## corridor, the locker, the plan table and all over the deploy area.
static func _hub_faults(base: HomeBase) -> PackedStringArray:
	var space := base.get_world_3d().direct_space_state
	var shape := CylinderShape3D.new()
	shape.radius = 0.6
	shape.height = 1.4
	var step := 0.4
	var half := base.room_size * 0.5
	var clear := {}
	for col in range(-int(half.x / step), int(half.x / step) + 1):
		for row in range(-int(half.z / step) - 3, int(half.z / step) + 1):
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.collision_mask = Actor.LAYER_WORLD
			query.transform = Transform3D(Basis.IDENTITY, base.to_global(Vector3(col * step, 1.0, row * step)))
			if space.intersect_shape(query, 1).is_empty():
				clear[Vector2i(col, row)] = true
	var start := Vector2i(roundi(base.spawn_point.x / step), roundi(base.spawn_point.z / step))
	var walked := {start: true}
	var next: Array[Vector2i] = [start]
	while not next.is_empty():
		var key: Vector2i = next.pop_back()
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if clear.has(key + way) and not walked.has(key + way):
				walked[key + way] = true
				next.append(key + way)
	var goals := {"the corridor": Vector3(0, 0, -half.z + 0.8), "the locker": base.station_transform("locker") * Vector3(0, 0, 1.4),
			"the plan table": base.plan_transform() * Vector3(0, 0, HomeBase.PLAN_SCREEN_AT.origin.z + 1.4)}
	for socket: String in BasePlan.SOCKETS:
		var at := base.socket_transform(socket)
		if at.origin.y < 1.0 and not (socket == "F1" and HomeBase.corridor_socket(base.hub_shape())):
			goals["the doorway %s" % socket] = at * Vector3(0, 0, 1.6)
	var span := base.deploy_span()
	var z := half.z - 1.2
	while z > half.z - HomeBase.DEPLOY_DEPTH:
		var x := span.x + 0.6
		while x < span.y - 0.6:
			goals["the deploy area at %.1f, %.1f" % [x, z]] = Vector3(x, 0, z)
			x += 0.8
		z -= 0.8
	var out: PackedStringArray = []
	for what: String in goals:
		var at: Vector3 = goals[what]
		var near := false
		for way: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			near = near or walked.has(Vector2i(roundi(at.x / step), roundi(at.z / step)) + way)
		if not near:
			out.append("something is in the way of %s" % what)
	return out


## Looks over one room as it stands: "faults" (what is hard to use, said in
## words), "notes" (each thing's numbers), "map" (its floor), "open" (how
## much of its floor can be walked, in percent) and "wide" (how much of that
## has room for two abreast).
static func audit(base: HomeBase, room: String) -> Dictionary:
	var space := base.get_world_3d().direct_space_state
	var xf := base.global_transform * base.room_transform(room)
	var depth := base.room_depth(room)
	var half := base.socket_size.x * 0.5
	var things: Array = []
	for body: Interactable in _things(base):
		var at := xf.affine_inverse() * body.global_position
		if absf(at.x) < half and at.z < 0.2 and at.z > -depth - 0.1 and absf(at.y) < base.socket_size.y:
			things.append(body)
	# The floor: solid, under something on show, or open.
	var body_shape := CapsuleShape3D.new()
	body_shape.radius = 0.4
	body_shape.height = 1.75
	var wide_shape := CapsuleShape3D.new()
	wide_shape.radius = 0.65
	wide_shape.height = 1.75
	var stood_on: Array = []
	for body: Interactable in things:
		if body is HomeBase.Display:
			# Its bounds in the room's own space.
			var box: Vector3 = body.get_meta("hit_box")
			var bounds := (xf.affine_inverse() * body.global_transform) * AABB((body.get_meta("hit_at") as Vector3) - box * 0.5, box)
			if bounds.position.y < 1.0:
				stood_on.append(bounds.grow(0.25))
	var cols := int(half * 2.0 / STEP)
	var rows := int(depth / STEP)
	var cell := {}
	var wide := {}
	for row in rows:
		for col in cols:
			var key := Vector2i(col, row)
			var local := Vector3(-half + (col + 0.5) * STEP, 0.95, -(row + 0.5) * STEP)
			var at := xf * local
			var query := PhysicsShapeQueryParameters3D.new()
			query.collision_mask = Actor.LAYER_WORLD
			query.shape = body_shape
			query.transform = Transform3D(Basis.IDENTITY, at)
			cell[key] = "." if space.intersect_shape(query, 1).is_empty() else "#"
			if cell[key] == ".":
				for box: AABB in stood_on:
					if box.has_point(Vector3(local.x, box.get_center().y, local.z)):
						cell[key] = "o"
						break
			if cell[key] == ".":
				query.shape = wide_shape
				wide[key] = space.intersect_shape(query, 1).is_empty()
	# What of it can be walked to from the way in.
	var walked := {}
	var next: Array[Vector2i] = []
	for col in cols:
		if absf(-half + (col + 0.5) * STEP) < 1.0 and cell[Vector2i(col, 1)] == ".":
			next.append(Vector2i(col, 1))
			walked[Vector2i(col, 1)] = true
	while not next.is_empty():
		var key: Vector2i = next.pop_back()
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if cell.get(key + way, "#") == "." and not walked.has(key + way):
				walked[key + way] = true
				next.append(key + way)
	var out := {"faults": [], "notes": [], "map": []}
	var faults: Array = out["faults"]
	# Each thing, from every place on that floor in front of it.
	for body: Interactable in things:
		var name := "%s" % body.name
		if body is HomeBase.Display:
			name += " " + (body as HomeBase.Display).item_id
		var points := _aim_points(body)
		var easy := 0
		var blocks := {}
		var tip := 90.0
		for key: Vector2i in walked:
			if key.x % 2 == 1 or key.y % 2 == 1:
				continue
			var eye := xf * Vector3(-half + (key.x + 0.5) * STEP, 1.6, -(key.y + 0.5) * STEP)
			var middle: Vector3 = points[0]
			var out_to := eye - middle
			if out_to.length() > REACH + 0.3:
				continue
			var flat := Vector3(out_to.x, 0, out_to.z)
			var facing := body.global_basis.z
			# A vehicle is used from any side.
			if name.begins_with("bay_"):
				facing = Vector3.UP
			if absf(facing.y) < 0.7 and flat.normalized().dot(facing) < 0.5:
				continue
			# The middle and all but one of the places near its edges (a
			# stand's own swatch hangs before one).
			var missed := 0
			for n in points.size():
				var point: Vector3 = points[n]
				if eye.distance_to(point) > REACH:
					missed += 2
					break
				var ray := PhysicsRayQueryParameters3D.create(eye, eye + (point - eye).normalized() * 3.5, Actor.LAYER_WORLD | Actor.LAYER_INTERACT)
				var hit := space.intersect_ray(ray)
				if hit.is_empty() or hit.collider != body:
					var what: String = "nothing" if hit.is_empty() else str(hit.collider.name)
					blocks[what] = int(blocks.get(what, 0)) + 1
					missed += 2 if n == 0 else 1
					if missed > 1:
						break
			if missed <= 1:
				easy += 1
				tip = minf(tip, absf(rad_to_deg(atan2(out_to.y, flat.length()))))
		out["notes"].append("%s: %d places, head tipped %d" % [name, easy, tip])
		if easy < PLACES:
			faults.append("%s can be aimed at from only %d places, for %s" % [name, easy, blocks])
		elif tip > TIP:
			faults.append("%s is %d degrees up or down" % [name, tip])
	for body: Interactable in things:
		for other: String in _others_in(space, body):
			faults.append("%s and %s overlap" % [body.name, other])
		if body is HomeBase.Display:
			for solid: String in _furniture_in(space, body):
				faults.append("%s is sunk in %s" % [body.name, solid])
	var open := 0
	var cut := 0
	var roomy := 0
	for key: Vector2i in cell:
		if walked.has(key):
			open += 1
			roomy += int(wide[key])
		elif cell[key] == ".":
			cut += 1
	out["open"] = 100 * open / maxi(cell.size(), 1)
	out["wide"] = 100 * roomy / maxi(open, 1)
	if cut * STEP * STEP > CUT_OFF:
		faults.append("%.1f square metres of floor cannot be walked to" % (cut * STEP * STEP))
	for row in range(rows - 1, -1, -1):
		var line := "   "
		for col in cols:
			var key := Vector2i(col, row)
			line += cell[key] if cell[key] != "." else ((":" if not wide[key] else ".") if walked.has(key) else "x")
		out["map"].append(line)
	return out


static func _things(base: HomeBase) -> Array:
	var out: Array = []
	for node in base.find_children("*", "StaticBody3D", true, false):
		if node is Interactable and not node is HomeBase.Seat and not node.is_queued_for_deletion():
			out.append(node)
	return out


## The middle of what you aim at on `body`, and a little in from the edges
## of its face. A thing with several parts (a counter and its screen) is
## aimed at by its largest.
static func _aim_points(body: Interactable) -> Array[Vector3]:
	var best: CollisionShape3D = null
	var size := Vector3.ZERO
	for child in body.get_children():
		if not child is CollisionShape3D:
			continue
		var shape: Shape3D = (child as CollisionShape3D).shape
		var box := Vector3.ONE
		if shape is BoxShape3D:
			box = (shape as BoxShape3D).size
		elif shape is CylinderShape3D:
			box = Vector3((shape as CylinderShape3D).radius * 1.2, (shape as CylinderShape3D).height, (shape as CylinderShape3D).radius * 1.2)
		if best == null or box.x * box.y > size.x * size.y:
			best = child
			size = box
	var xf := best.global_transform
	var high := minf(size.y, 2.0)
	var middle := Vector3(0, -size.y * 0.5 + high * 0.5, size.z * 0.45)
	var out: Array[Vector3] = [xf * middle]
	for side: float in [-1.0, 1.0]:
		out.append(xf * (middle + Vector3(side * minf(size.x, 2.0) * 0.3, 0, 0)))
		out.append(xf * (middle + Vector3(0, side * high * 0.3, 0)))
	return out


## Any other thing to aim at whose box reaches into this one's (turned as it
## is), by name.
static func _others_in(space: PhysicsDirectSpaceState3D, body: Interactable) -> Array[String]:
	var out: Array[String] = []
	for child in body.get_children():
		if not child is CollisionShape3D or not (child as CollisionShape3D).shape is BoxShape3D:
			continue
		var box := BoxShape3D.new()
		box.size = ((child as CollisionShape3D).shape as BoxShape3D).size - Vector3.ONE * 0.06
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = box
		query.transform = (child as CollisionShape3D).global_transform
		query.collision_mask = Actor.LAYER_INTERACT
		query.exclude = [body.get_rid()]
		for hit: Dictionary in space.intersect_shape(query, 8):
			if hit.collider is Interactable:
				out.append(str(hit.collider.name))
	return out


## The solid furniture that holds a display's middle: it is sunk in it, not
## standing on it.
static func _furniture_in(space: PhysicsDirectSpaceState3D, display: HomeBase.Display) -> Array[String]:
	var out: Array[String] = []
	var box := BoxShape3D.new()
	box.size = (display.get_meta("hit_box") as Vector3) * 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = display.global_transform * Transform3D(Basis.IDENTITY, display.get_meta("hit_at"))
	query.collision_mask = Actor.LAYER_WORLD
	for hit: Dictionary in space.intersect_shape(query, 4):
		out.append(str(hit.collider.name))
	return out
