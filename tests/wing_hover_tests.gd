extends RefCounted
## Checks the wings' flap hover (DESIGN.md "Hero flight", Caleb's call:
## every rig hovers; the wings on hard back-flaps): aim held in the air
## holds them up on the glide's stamina for about 6.5 s, Space climbs in
## it, Space from a fall is still the glide, and under a roof, where they
## cannot glide, the hover still works, so the wings open in the base.
## Run from the main test runner. Nothing here starts a server.

const RigStyle := preload("res://tests/rig_style_tests.gd")


static func run(t: Node) -> void:
	print("Wing hover")
	await _test_open_air(t)
	await _test_under_roof(t)
	await _test_base(t)


static func _test_open_air(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-3700, 0, 14000))
	var p := RigStyle._actor(arena, ["wings_glide"])
	var f := p.flight
	t.check(f.can_hover() and f.flap_hover and not f.is_jetpack() and not f.is_boots(),
			"the wings hover, and are still told apart from the thrust rigs")
	await t.frames(5)
	p.global_position.y = 12.0
	p.velocity = Vector3.ZERO
	p.cmd.secondary = true
	await t.frames(30)
	var held := p.global_position.y
	t.check(f.is_hovering and not f.is_gliding, "aim held in the air flaps a hover, not a glide")
	await t.frames(60)
	t.check(absf(p.global_position.y - held) < 0.5, "the hover holds the height (%.2f m off)" % (p.global_position.y - held))
	t.check(is_equal_approx(p.air_aim(), f.hover_aim) and f.hover_aim < f.flight_aim,
			"hovering, the wings aim better than gliding")
	p.cmd.jump = true
	await t.frames(30)
	t.check(p.velocity.y > 5.0, "Space in the hover climbs (%.1f m/s)" % p.velocity.y)
	p.cmd.jump = false
	# The hover's stamina: about 6.5 s from cold.
	f.heat = 0.0
	f.overheated = false
	var lasted := 0.0
	while lasted < 10.0 and f.is_hovering:
		await p.get_tree().physics_frame
		lasted += 1.0 / Engine.physics_ticks_per_second
	t.check(lasted > 5.5 and lasted < 7.5 and f.overheated, "a Mk1 flap hover lasts about 6.5 s (%.1f s)" % lasted)
	p.cmd.secondary = false
	f.heat = 0.0
	f.overheated = false
	# Space from a fall is the glide, never a climb.
	p.global_position.y = 20.0
	p.velocity = Vector3(0, -2, -10)
	p.cmd.jump = true
	await t.frames(20)
	t.check(f.is_gliding and not f.is_thrusting and p.velocity.y < 0.5,
			"Space from a fall still glides, and never climbs on its own")
	p.cmd.jump = false
	arena.queue_free()


static func _roof(arena: Node3D, height: float) -> void:
	var roof := StaticBody3D.new()
	roof.collision_layer = Actor.LAYER_WORLD
	var shape := BoxShape3D.new()
	shape.size = Vector3(40, 0.5, 40)
	var col := CollisionShape3D.new()
	col.shape = shape
	roof.add_child(col)
	roof.position = Vector3(0, height, 0)
	arena.add_child(roof)


## Under a roof: no glide, but jump, aim and the hover holds.
static func _test_under_roof(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-4100, 0, 14000))
	_roof(arena, 7.0)
	var p := RigStyle._actor(arena, ["wings_glide"])
	await t.frames(10)
	await _hop_and_hover(p)
	t.check(p.flight.indoors and not p.flight.can_glide(), "under a roof the wings cannot glide")
	t.check(p.flight.is_hovering and not p.is_on_floor(), "but they hover there")
	p.cmd.secondary = false
	arena.queue_free()


static func _hop_and_hover(p: Actor) -> void:
	p.cmd.jump_pressed = true
	await p.get_tree().physics_frame
	p.cmd.jump_pressed = false
	for i in 8:
		await p.get_tree().physics_frame
	p.cmd.secondary = true
	for i in 60:
		await p.get_tree().physics_frame


## In the home base's hall (Caleb's ask: the wings open in the base).
static func _test_base(t: Node) -> void:
	var base := HomeBase.new()
	base.show_gear(["wings_glide"], {}, [])
	t.add_child(base)
	await t.frames(5)
	var p := Actor.new()
	base.add_child(p)
	Loadout.equip(p, ["pistol_service", "frame_trooper", "wings_glide"])
	p.position = base.spawn_point
	await t.frames(20)
	var floor_y := p.global_position.y
	await _hop_and_hover(p)
	t.check(p.flight.is_hovering and p.global_position.y > floor_y + 0.5,
			"in the base the wings open and hover (%.1f m up)" % (p.global_position.y - floor_y))
	base.queue_free()
	await t.frames(2)
