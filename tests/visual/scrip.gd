extends RefCounted
## `--scrip-only`, a mode `visual_check.gd` finds by itself: a scrip pile
## (`ScripCoins`) bursting out, hovering, drawn to the player walking up
## and streaming into them while the watch counts it up (`Hud.ScripHolo`),
## on the Test Range, frame by frame for a clip.
##
##   godot --fixed-fps 30 --path . res://tests/visual_check.tscn -- <dir> --scrip-only [--views third,first] [--scrip 600] [--bounty]
##
## Saves `<dir>/scrip/<view>/0000.png` on, one a frame (run it with
## `--fixed-fps 30` and the frames are a 30 fps clip).

const RangeShots := preload("res://tests/visual/range.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var views := ["third", "first"]
	var scrip := 600
	var bounty := false
	for i in args.size():
		if args[i] == "--views" and i + 1 < args.size():
			views = Array(args[i + 1].split(","))
		elif args[i] == "--scrip" and i + 1 < args.size():
			scrip = int(args[i + 1])
		elif args[i] == "--bounty":
			bounty = true
	for view: String in views:
		var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine"])
		var raid: Raid = staged.raid
		var p: Actor = staged.player
		var controller: PlayerController = staged.controller
		# The range pays nothing (nothing found there comes home); here it
		# does, so the watch has something to count.
		var risk := raid.world.gear_at_risk
		raid.world.gear_at_risk = true
		controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
		controller.camera.make_current()
		controller.pitch = -0.32 if view == "first" else -0.12
		p.cmd.pitch = controller.pitch
		raid.clock = maxf(raid.clock, 10.0)
		await v._settle(20)
		var start := p.global_position
		var spot := start + Vector3(0.5, 0.0, -3.2)
		var pile := raid.spawn_container([], true, "Rook's scrip", spot, scrip, scrip / 3 if bounty else 0)
		pile.scrip_taken.connect(raid._on_scrip_taken)
		var dir := out_dir.path_join("scrip").path_join(view)
		DirAccess.make_dir_recursive_absolute(dir)
		var frame := 0
		# The burst and the hover.
		for i in 75:
			await _frame(v, dir, frame)
			frame += 1
		# Walking up: the swarm leans in, then the grab and the stream.
		for i in 40:
			var k := clampf(i / 32.0, 0.0, 1.0)
			p.global_position = start.lerp(spot, k * k * (3.0 - 2.0 * k))
			await _frame(v, dir, frame)
			frame += 1
		for i in 75:
			await _frame(v, dir, frame)
			frame += 1
		raid.world.gear_at_risk = risk
		print("scrip: %d frames in %s" % [frame, dir])
		raid.queue_free()
		await v._settle(3)


static func _frame(v: Node, dir: String, index: int) -> void:
	await v._shot(dir.path_join("%04d.png" % index))
