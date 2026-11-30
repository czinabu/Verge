extends RefCounted
## `-- <output_dir> --arrival-well-only`, a mode `visual_check.gd` finds by
## itself. Where people arrive in the Concourse: the lit well round the
## spire's foot, wide and close, and a newcomer dropping in down a beam of
## light (`Look.arrival_beam`) as it falls, as it lands and as it fades.

const PlazaView := preload("res://core/social/plaza_view.gd")


static func shoot(vc: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	vc.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	var view: CanvasLayer = PlazaView.new()
	view.setup(raid, {}, {})
	vc.add_child(view)
	var camera := Camera3D.new()
	camera.far = 1500.0
	camera.fov = 70.0
	vc.add_child(camera)
	camera.make_current()
	await vc._settle(40)
	var well: Array = raid.map.get_meta("arrival")
	var centre: Vector3 = well[0]
	camera.look_at_from_position(centre + Vector3(0, 9.0, 30.0), centre + Vector3(0, 3.0, 0))
	await vc._settle(10)
	await vc._shot(out_dir.path_join("arrival_well_wide.png"))
	var spot := raid.player.global_position
	spot.y = centre.y
	var away := (spot - centre).normalized()
	var side := away.cross(Vector3.UP)
	camera.look_at_from_position(spot + away * 4.0 + side * 6.0 + Vector3(0, 1.8, 0), spot + Vector3(0, 4.0, 0))
	await vc._settle(4)
	# Slowed down tenfold, so a software-drawn frame cannot skip past it.
	for moment: Array in [["falling", 0.36], ["landing", 0.5], ["fading", 1.1]]:
		Look.arrival_beam(raid, spot, view.arrival_color, 70.0, 16.0)
		await vc.get_tree().create_timer(float(moment[1]) * 10.0).timeout
		await vc._shot(out_dir.path_join("arrival_beam_%s.png" % moment[0]))
		await vc.get_tree().create_timer(8.0).timeout
	raid.queue_free()
	view.queue_free()
	await vc._settle(2)
