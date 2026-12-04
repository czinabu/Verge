extends RefCounted
## `--sword-clips-only`, a mode `visual_check.gd` finds by itself: the
## hand-keyed sword clips (`MeleeClips`) in the game on the Test Range,
## each move shot frame by frame from the side, the front and the player's
## own eyes, one sheet a move.
##
##   godot --path . res://tests/visual_check.tscn -- <dir> --sword-clips-only \
##       [moves=light_right,light_left,overhead,heavy,guard] [views=side,front,first] [frames=12] [every=3] [fists]
##
## `fists` shoots the bare hands' set instead (`clips/fists.py`), its moves
## jab, cross, hook, heavy and guard, saved as `fists_<move>.png`. The move
## `combo` (either set) throws the three-blow combo, each press `chain`
## ticks after the last (default 16).
##
## Run it with `--fixed-fps 60` so each column is `every` ticks apart.
##
## Saves `<dir>/sword_clips/<move>.png`, a row a view, a column a frame
## (every `every` frames from the press), and prints the clip and frame
## each column showed.

const MOVES := ["light_right", "light_left", "overhead", "heavy", "guard"]
const FIST_MOVES := ["jab", "cross", "hook", "heavy", "guard"]
## A move's place in the combo (`MeleeWeapon.combo_step`).
const STEPS := {"light_right": 0, "light_left": 1, "overhead": 2, "jab": 0, "cross": 1, "hook": 2}
const VIEWS := ["side", "front", "first"]
const TILE := Vector2i(320, 360)
const RangeShots := preload("res://tests/visual/range.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var moves: Array = MOVES.duplicate()
	var views: Array = VIEWS.duplicate()
	var frames := 12
	var every := 3
	var chain := 16
	# `move=x,y`: the stick held through every move (x right, y ahead),
	# to see a blow thrown on the move; the cameras follow the body.
	var walk := Vector2.ZERO
	# `foe` (or `foe=<metres>`): a range bot stood that far in front,
	# facing back, kept from dying, so the blows have someone to land on
	# (the game steps a light in to a foe just out of reach).
	var foe_at := 0.0
	var bare := "fists" in args
	if bare:
		moves = FIST_MOVES.duplicate()
	for arg in args:
		if arg.begins_with("moves="):
			moves = Array(arg.substr(6).split(","))
		elif arg.begins_with("views="):
			views = Array(arg.substr(6).split(","))
		elif arg.begins_with("frames="):
			frames = int(arg.substr(7))
		elif arg.begins_with("every="):
			every = int(arg.substr(6))
		elif arg.begins_with("chain="):
			chain = int(arg.substr(6))
		elif arg == "foe":
			foe_at = 1.3
		elif arg.begins_with("foe="):
			foe_at = float(arg.substr(4))
		elif arg.begins_with("move="):
			var m := arg.substr(5).split(",")
			walk = Vector2(float(m[0]), float(m[1]))
	var dir := out_dir.path_join("sword_clips")
	DirAccess.make_dir_recursive_absolute(dir)
	var staged := await RangeShots.stage(v, ["blade_scrap"])
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	(staged.hud as CanvasLayer).visible = false
	var blade: MeleeWeapon = null
	for i in p.weapons.size():
		if p.weapons[i] is MeleeWeapon and not bare:
			blade = p.weapons[i]
			p._draw_weapon(i)
	p.weapons_locked = false
	p.set_physics_process(true)
	if bare:
		p.cmd.switch_weapon = ActorCommand.HOLSTER
		await v._settle(30)
		p.cmd.switch_weapon = ActorCommand.FISTS
		await v._settle(3)
		p.cmd.switch_weapon = -1
		blade = p.fists
	await v._settle(40)
	var skin := p.get_node_or_null("Skin")
	if blade == null or skin == null or skin.get("clips") == null:
		print("sword clips: no blade, skin or clips")
		(staged.raid as Node).queue_free()
		return
	var cam := Camera3D.new()
	cam.fov = 40.0
	(staged.raid as Node).add_child(cam)
	var start := p.global_transform
	var foe: Actor = null
	if foe_at > 0.0:
		for bot: Variant in (staged.raid as Raid).bots:
			if is_instance_valid(bot):
				foe = bot
				break
		if foe != null:
			foe.health.min_health = 1.0
	for move: String in moves:
		var sheet := Image.create(TILE.x * frames, TILE.y * views.size(), false, Image.FORMAT_RGBA8)
		var shown := PackedStringArray()
		for row in views.size():
			var view: String = views[row]
			p.global_transform = start
			p.velocity = Vector3.ZERO
			p.cmd.secondary = false
			blade.light_stamina = 0.0
			blade.heavy_stamina = 0.0
			p.stamina = p.max_stamina
			p.cmd.move = walk
			if foe != null:
				foe.global_position = start.origin - start.basis.z * foe_at
				foe.velocity = Vector3.ZERO
				foe.rotation.y = start.basis.get_euler().y + PI
			await v._settle(45)
			_press(p, blade, move)
			# The tick after this signal reads the press.
			await v.get_tree().physics_frame
			var ticks := 0
			for col in frames:
				for k in every:
					await v.get_tree().physics_frame
					# Pressed for one tick, so a light is not taken for two.
					p.cmd.primary_pressed = false
					p.cmd.tertiary_pressed = false
					ticks += 1
					# The combo's next blows, pressed while the last recovers.
					if move == "combo" and ticks % chain == 0 and ticks <= chain * 2:
						p.cmd.primary_pressed = true
				if foe != null:
					# Held where it stands: blows knock it back otherwise.
					foe.global_position = p.global_position - start.basis.z * maxf(foe_at - 0.35, 0.9)
					foe.velocity = Vector3.ZERO
				var chest := p.global_position + Vector3.UP * 1.25
				if view == "first":
					controller.view_mode = PlayerController.ViewMode.FIRST
					controller.camera.make_current()
				else:
					var off := p.global_basis.x if view == "side" else -p.global_basis.z
					if foe != null and view != "side":
						# Over the shoulder of the foe, so it does not hide the body.
						off = (-p.global_basis.z + p.global_basis.x * 0.9).normalized()
					cam.look_at_from_position(chest + off * 3.2 + Vector3.UP * 0.2, chest)
					cam.make_current()
				await v.get_tree().process_frame
				await RenderingServer.frame_post_draw
				var image := v.get_viewport().get_texture().get_image()
				image.convert(Image.FORMAT_RGBA8)
				var size := image.get_size()
				# The middle of the frame, to the tile's shape.
				var w := mini(size.x, int(size.y * float(TILE.x) / TILE.y))
				var crop := image.get_region(Rect2i((size.x - w) / 2, 0, w, size.y))
				crop.resize(TILE.x, TILE.y)
				sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
				if row == 0:
					shown.append("%s@%.1f w%.2f" % [skin.clips.clip, skin.clips.frame, skin.clips.weight])
			p.cmd.secondary = false
			p.cmd.move = Vector2.ZERO
		var tag := "" if walk == Vector2.ZERO else "_move%+.0f%+.0f" % [walk.x, walk.y]
		var path := dir.path_join(("fists_" if bare else "") + move + tag + ".png")
		sheet.save_png(path)
		print("sword clips  %-12s %s" % [move, " | ".join(shown)])
		print("saved ", path)
	(staged.raid as Node).queue_free()


static func _press(p: Actor, blade: MeleeWeapon, move: String) -> void:
	match move:
		"guard":
			p.cmd.secondary = true
		"heavy":
			blade.combo_step = 0
			p.cmd.tertiary_pressed = true
		_:
			blade.combo_step = STEPS.get(move, 0)
			blade._combo_timer = 1.0 if blade.combo_step > 0 else 0.0
			p.cmd.primary_pressed = true
