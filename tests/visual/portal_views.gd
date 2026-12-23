extends RefCounted
## `--portal-views-only [--places home,plaza,<world id>,...]`: takes the
## pictures a watch portal shows of the places it leads to (`Portal`,
## `portal_opening.gdshader`). Each place is seen from where a portal lands
## you (its gate outpost), at eye height, with nobody about, all the way
## round: `<place>_round.png` (4096 x 2048, equirectangular, north in the
## middle). `tools/portal_views/crop.py` cuts the half the portal looks into
## and writes it to `assets/portal_views/`. Take a place again when its
## arrival changes a lot.

const GameSettings := preload("res://core/settings/game_settings.gd")
const RangeShots := preload("res://tests/visual/range.gd")
const EYE := 1.6
const WIDE := 4096


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	v.get_window().size = Vector2i(1024, 1024)
	for place: String in RangeShots._arg(args, "--places", "home,plaza,ashfront,frostline").split(","):
		var stage: Node
		var foot: Vector3
		if place == Portal.HOME:
			Profile.tour_on_reset = false
			Profile.reset()
			Profile.home_server = ""
			var base := HomeBase.new()
			v.add_child(base)
			await _unseen(v, 60)
			stage = base
			foot = base.player.global_position
			_hide(base.player)
		else:
			var raid: Raid = Arena.new() if place == Arena.ArenaVenue.ID else Raid.new()
			v.add_child(raid)
			raid.start(Portal.world_of(place), 42, [] as Array[String])
			raid.war.intensity = 0.0
			raid.war.set("scale", 0.0)
			for bot in raid.bots:
				bot.get_node("Brain").set_physics_process(false)
				bot.global_position += Vector3(0, -200, 0)
			if not raid.outposts.is_empty():
				raid.player.global_position = raid._stand(raid.outposts[0].global_position)
			await _unseen(v, 60)
			stage = raid
			foot = raid.player.global_position
			_hide(raid.player)
		var camera := Camera3D.new()
		camera.fov = 90.0
		camera.far = 6000.0
		stage.add_child(camera)
		camera.global_position = foot + Vector3.UP * EYE
		camera.make_current()
		var faces: Array[Image] = []
		var turns: Array[Basis] = []
		for turn: Vector2 in [Vector2(0, 0), Vector2(-90, 0), Vector2(180, 0), Vector2(90, 0), Vector2(0, 90), Vector2(0, -90)]:
			var basis := Basis(Vector3.UP, deg_to_rad(turn.x)) * Basis(Vector3.RIGHT, deg_to_rad(turn.y))
			camera.global_basis = basis
			# Long enough for the light to settle on what is now in view.
			await v._settle(4)
			await RenderingServer.frame_post_draw
			var face: Image = v.get_viewport().get_texture().get_image()
			face.convert(Image.FORMAT_RGB8)
			faces.append(face)
			turns.append(basis.inverse())
		_round(faces, turns).save_png(out_dir.path_join("%s_round.png" % place))
		print("portal view of ", place, " from ", foot)
		stage.queue_free()
		await v._settle(5)


## Lets the place run `count` frames without drawing them.
static func _unseen(v: Node, count: int) -> void:
	RenderingServer.render_loop_enabled = false
	await v._settle(count)
	RenderingServer.render_loop_enabled = true


static func _hide(p: Actor) -> void:
	p.visible = false
	p.set_physics_process(false)


## The six square pictures laid out all the way round.
static func _round(faces: Array[Image], turns: Array[Basis]) -> Image:
	var tall := WIDE / 2
	var out := Image.create(WIDE, tall, false, Image.FORMAT_RGB8)
	var side := faces[0].get_width()
	for y in tall:
		var up := PI * (0.5 - (y + 0.5) / tall)
		for x in WIDE:
			var round_by := TAU * ((x + 0.5) / WIDE - 0.5)
			var d := Vector3(sin(round_by) * cos(up), sin(up), -cos(round_by) * cos(up))
			var face := 0
			if absf(d.y) > absf(d.x) and absf(d.y) > absf(d.z):
				face = 4 if d.y > 0.0 else 5
			elif absf(d.x) > absf(d.z):
				face = 1 if d.x > 0.0 else 3
			elif d.z > 0.0:
				face = 2
			var l := turns[face] * d
			var px := clampi(int((l.x / -l.z * 0.5 + 0.5) * side), 0, side - 1)
			var py := clampi(int((0.5 - l.y / -l.z * 0.5) * side), 0, side - 1)
			out.set_pixel(x, y, faces[face].get_pixel(px, py))
	return out
