extends RefCounted
## `--helmet-sheet-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --helmet-sheet-only` shoots each helmet close up, worn with
## the armor frame it suits, on the Test Range: one 16:9 picture a helmet
## (front, three-quarter, side, back), and one more with the head looking
## level, up, down and up again from the side, to see it clear the collar.
## The pictures line up between builds, so a before lies over an after.

const CELL := Vector2i(600, 1350)
## Each helmet and the frame it is shot with.
const PAIRS := {
	"visor_scav": "plate_light", "helm_spotter": "frame_runner", "helm_seeker": "frame_trooper",
	"helm_warden": "frame_bulwark", "helm_ember": "frame_thermal",
	"helm_ronin": "frame_ronin", "helm_apex": "frame_apex",
}


## `HELMETS=<id,...>` picks the helmets, `HELMET_FRAME=<id>` wears them all
## with that frame, `HELMET_BUILD=<build>` puts them on a bot of that build. Run it with a window of 2400 by 1350 or more.
static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [Loadout.BARE])
	v._armed(raid)
	var player := raid.player
	var want := OS.get_environment("HELMET_BUILD")
	if want != "":
		await v.get_tree().process_frame
		for bot in raid.bots:
			var body: Node = bot.get_node_or_null("Skin")
			if body != null and str(body._appearance.get("build", "")) == want and body._def.get("frame", "") == "" \
					and body._def.has("people"):
				raid.bots.erase(bot)
				bot.get_node("Brain").set_physics_process(false)
				bot.global_transform = player.global_transform
				player.global_position += Vector3(0, -200, 0)
				player = bot
				break
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	Loadout.arrive_unarmed(player)
	player.global_position += Vector3(0, 40, 0)
	player.cmd.yaw = player.rotation.y
	await v._settle(10)
	var skin: Node = player.get_node("Skin")
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 30.0
	var lamp := OmniLight3D.new()
	lamp.omni_range = 9.0
	lamp.light_energy = 1.4
	cam.add_child(lamp)
	lamp.position = Vector3(0.8, 0.6, 0)
	var picks: Array = PAIRS.keys()
	if OS.get_environment("HELMETS") != "":
		picks = Array(OS.get_environment("HELMETS").split(","))
	var f := -player.global_basis.z
	var r := player.global_basis.x
	for id: String in picks:
		var frame_id := OS.get_environment("HELMET_FRAME")
		if frame_id == "":
			frame_id = PAIRS.get(id.trim_suffix("_mk2"), "")
		Loadout.wear_frame(player, frame_id)
		Loadout.wear_helmet(player, id)
		await _look(v, player, skin, 0.0)
		var head := player.global_position + Vector3(0, 1.62, 0)
		var sheet := Image.create(CELL.x * 4, CELL.y, false, Image.FORMAT_RGBA8)
		var views := [f, (f + r).normalized(), r, -f]
		for i in 4:
			await _cell(v, cam, head, views[i], sheet, i)
		sheet.save_png(out_dir.path_join(id + ".png"))
		var pitches := [0.0, 0.9, -0.9, 0.9]
		var sides := [r, r, r, -f]
		for i in 4:
			await _look(v, player, skin, pitches[i])
			await _cell(v, cam, head, sides[i], sheet, i)
		sheet.save_png(out_dir.path_join(id + "_looking.png"))
		print("saved ", id)
	raid.queue_free()


static func _look(v: Node, player: Actor, skin: Node, pitch: float) -> void:
	player.cmd.pitch = pitch
	player.cmd.aim_dir = (-player.global_basis.z).rotated(player.global_basis.x, pitch)
	# Nothing is drawn while the head settles, which is most of the time taken
	# without a graphics card.
	RenderingServer.render_loop_enabled = false
	for k in 40:
		skin._process(1.0 / 60.0)
		await v.get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	await v.get_tree().process_frame


static func _cell(v: Node, cam: Camera3D, at: Vector3, from: Vector3, sheet: Image, i: int) -> void:
	cam.global_position = at + from * 1.3 + Vector3(0, 0.08, 0)
	cam.look_at(at)
	await RenderingServer.frame_post_draw
	var frame := v.get_viewport().get_texture().get_image()
	var h := frame.get_height()
	var w := h * CELL.x / CELL.y
	var cut := frame.get_region(Rect2i((frame.get_width() - w) / 2, 0, w, h))
	cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	cut.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i(i * CELL.x, 0))
