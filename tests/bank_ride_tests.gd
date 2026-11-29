extends RefCounted
## Banking while riding (Caleb's crash: "game crashes when depositing box in
## dev build on dune sea"). Driving a hauler into a depot banks its cargo with
## the pack, and a chambered heavy goes home too (`Raid._on_actor_banked`,
## `Loadout.set_power(actor, "")`), so the gun in the rider's hand is freed
## while the body is riding. The skin's riding pose read the freed gun
## ("Trying to cast a freed object" in `ActorSkin._update_ride`), which stops
## the game in the editor. A dressed body exists only with a display, so the
## skin's half runs there (`visual_check` or the runner under xvfb); headless,
## the shared state is still checked. `-- --groups bank_ride` runs just these.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const ErrorSpam := preload("res://tests/error_spam_tests.gd")


static func run(t: Node) -> void:
	print("Banking: a heavy goes home from the saddle")
	var arena: Node3D = t._vehicle_arena()
	var rover = VehicleScript.new()
	rover.setup("rover_warden")
	arena.add_child(rover)
	rover.position = Vector3(0, 0.3, 0)
	var rider := Actor.new()
	rider.is_player = true
	arena.add_child(rider)
	rider.position = Vector3(3, 0.1, 0)
	await t.frames(20)
	Loadout.set_power(rider, "power_storm_cannon")
	t.check(rider.get_active_weapon() is Gun and (rider.get_active_weapon() as Gun).item_id == "power_storm_cannon",
			"the heavy is in hand")
	t.check(rover.mount(rider), "the rider gets in")
	await t.frames(30)
	var skin: Node = rider.get_node_or_null("Skin")
	var errors := ErrorSpam.watch()
	for start: int in 4:
		# Banked on different frames of a far body's posing, and mid-draw.
		Loadout.set_power(rider, "power_storm_cannon")
		await t.frames(start + 1)
		Loadout.set_power(rider, "")
		await t.frames(3)
		t.check(Loadout.power_index(rider) < 0 and rider.vehicle == rover,
				"banked from the saddle (%d), the heavy is gone and the rider still drives" % start)
	OS.remove_logger(errors)
	t.check(errors.count == 0, "banking the heavy from the saddle logs no errors (%s)%s"
			% [errors.said(), "" if skin != null else ", headless: no dressed body to pose"])
	rover.dismount()
	arena.queue_free()
	await t.frames(2)
