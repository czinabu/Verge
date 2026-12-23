extends RefCounted
## Checks that the wings' jet lights for a boost (Shift held in a glide),
## flown with the real controls on a dressed body: dark in a plain glide,
## long on the boost tank, low while a soar goes on with the tank dry, and
## out with Shift. Run from the main test runner. Nothing here starts a server.

const RigTests := preload("res://tests/rig_balance_tests.gd")
const Wings := preload("res://tests/wings_technique_tests.gd")


static func run(t: Node) -> void:
	print("Wing boost flame")
	var was := Look.enabled
	Look.enabled = true
	var arena := RigTests._arena(t, Vector3(1300, 0, 31000), Vector3(80, 1, 1200))
	for rig: String in ["wings_glide", "wings_glide_mk3"]:
		await _test_rig(t, arena, rig)
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


static func _test_rig(t: Node, arena: Node3D, rig: String) -> void:
	var p := await Wings._glide(t, arena, 90.0, 20.0, rig)
	await t.frames(60)
	var skin: Node = p.get_node("Skin")
	var flame: Node3D = (skin.call("rig_flames") as Array)[0]
	t.check(p.flight.is_gliding and not flame.visible, "%s: a plain glide flies with the jet dark" % rig)
	p.cmd.sprint = true
	p.cmd.sprint_pressed = true
	await t.frames(1)
	p.cmd.sprint_pressed = false
	await t.frames(45)
	var boost := flame.basis.y.length()
	t.check(p.flight.is_boosting_fuel and flame.visible and boost > 1.2,
			"Shift held lights the jet, long (%.2f of its length)" % boost)
	# Past the end of the tank, and the first drop it regains after that.
	await t.frames(int(p.flight.fuel / 1.0 * 60.0) + 30)
	var least := INF
	var most := 0.0
	var lit := true
	for i in int(p.flight.fuel_empty_delay * 60.0) + 30:
		await t.frames(1)
		lit = lit and flame.visible
		least = minf(least, flame.basis.y.length())
		most = maxf(most, flame.basis.y.length())
	t.check(p.flight.is_soaring and lit and least > 0.4 and most < 0.8,
			"the tank dry, the soar goes on a low steady flame (%.2f to %.2f)" % [least, most])
	p.cmd.sprint = false
	await t.frames(5)
	t.check(p.flight.is_gliding and not flame.visible, "and it goes out with Shift")
	p.queue_free()
	await t.frames(2)
