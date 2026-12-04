extends RefCounted
## The reload worked by hand (`core/visual/reload_motion.gd`): its keys run
## in order from the fore end back to it, the old magazine is let go of
## before the new one is taken and seated, a reload from empty racks the
## handle after seating, and it is view only (outside a reload it reports
## -1 and leaves the off hand alone).

const Motion := preload("res://core/visual/reload_motion.gd")


static func run(t: Node) -> void:
	print("Reload motion: keys, order, view only")
	for pair in [["tactical", Motion.TACTICAL], ["empty", Motion.EMPTY]]:
		var name: String = pair[0]
		var keys: Array = pair[1]
		var ordered := true
		for i in range(1, keys.size()):
			if float(keys[i][0]) < float(keys[i - 1][0]):
				ordered = false
		t.check(ordered, "%s reload keys run forward in time" % name)
		t.check(keys[0][1] == "fore" and keys[keys.size() - 1][1] == "fore"
				and float(keys[keys.size() - 1][0]) == 1.0,
				"%s reload starts and ends with the hand on the fore end" % name)
		t.check(float(Motion.DROP_AT[name]) < float(Motion.TAKE_AT[name])
				and float(Motion.TAKE_AT[name]) < float(Motion.SEAT_AT[name]),
				"%s reload drops the old magazine, then takes and seats the new" % name)
	var racked := -1.0
	for k in Motion.EMPTY:
		if k[1] == "racked" and racked < 0.0:
			racked = float(k[0])
	t.check(racked > float(Motion.SEAT_AT["empty"]), "a reload from empty racks the handle after seating")
	t.check(Motion.progress(null) == -1.0, "no gun is no reload")
	var gun := Gun.new()
	t.check(Motion.progress(gun) == -1.0, "a gun not reloading reports no reload")
	var motion := Motion.new(null)
	motion.step(null, 0.016)
	t.check(motion.weight == 0.0, "outside a reload the off hand is left alone")
	t.check(motion.hand_point(Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO) == null,
			"outside a reload there is no hand point")
	gun.free()
