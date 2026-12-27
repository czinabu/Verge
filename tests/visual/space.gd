extends RefCounted
## `--space-only`, a mode `visual_check.gd` finds by itself:
## `-- <output_dir> --space-only` shoots the space sandbox from the dock, and
## the prototype ship in flight from the pilot's own camera in both views,
## level, turning, drifting and boosting rolled over (docs/systems/ships.md).


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("space_range"), 42)
	var controller := PlayerController.new()
	controller.setup(raid.player)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	await _wait(v, 150)
	await v._shot(out_dir.path_join("space_dock.png"))
	var ship: Node3D = raid.vehicles[0]
	ship.mount(raid.player)
	await _wait(v, 40)
	Input.action_press("jump")
	await _wait(v, 30)
	Input.action_release("jump")
	var flight: ShipFlight = ship.get("space_flight")
	Input.action_press("move_forward")
	# [name, stick, how the hull is turned to start from, boost]
	var shots := [["level", Vector2.ZERO, Basis(Vector3.UP, 0.5), false], ["turn", Vector2(0.7, 0.35), Basis(Vector3.UP, 0.5), false],
			["drift", Vector2(0.5, 0.0), Basis(Vector3.UP, 0.5), false],
			["rolled", Vector2.ZERO, Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, 2.6), true]]
	for shot: Array in shots:
		for view: int in [PlayerController.ViewMode.THIRD, PlayerController.ViewMode.FIRST]:
			controller.ride_view = view
			ship.global_position = Vector3(0.0, 40.0, 0.0)
			flight.basis = shot[2]
			flight.velocity = -flight.basis.z * 150.0
			controller.ship_view.stick = shot[1]
			if shot[3]:
				Input.action_press("sprint")
			if shot[0] == "drift":
				Input.action_press("dash")
			await _wait(v, 30)
			Input.action_release("sprint")
			Input.action_release("dash")
			await v._shot(out_dir.path_join("space_%s_%s.png" % [shot[0], "first" if view == PlayerController.ViewMode.FIRST else "third"]))
	Input.action_release("move_forward")
	raid.queue_free()


## Runs `count` frames drawing only the last few, which is most of the time
## saved.
static func _wait(v: Node, count: int) -> void:
	RenderingServer.render_loop_enabled = false
	await v._settle(count - 3)
	RenderingServer.render_loop_enabled = true
	await v._settle(3)
