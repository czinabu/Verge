extends RefCounted
## `--gunplay-only`, a mode `visual_check.gd` finds by itself: films the
## gun's feel on the Test Range, for drafts and before-and-after clips of
## recoil, hits, reloads, swaps and aiming.
##
##   visual_check.tscn -- <dir> --gunplay-only [--tag now] [--scenes a,b]
##       [--views first,side,target] [--gun rifle_carbine]
##
## Run it with `--fixed-fps 30` so each saved frame is a thirtieth of a
## second. Saves numbered frames under `<dir>/gunplay/<tag>/<scene>_<view>/`
## to string into a clip (`ffmpeg -framerate 30 -i %04d.png`).
## Scenes: "burst" (a held spray at the 10 m dummy, aimed, then from the
## hip), "reload" (a part-spent magazine, then an empty one), "swap" (to the
## sidearm and back), "ads" (up to the eye and down), "hits" (single shots
## into the 10 m dummy). Views: "first" (the player's eyes), "third" (the
## player's own third-person camera), "side" (beside the shooter) and
## "target" (beside the dummy, looking back along the shot).

const RangeShots := preload("res://tests/visual/range.gd")
const SCENES := ["burst", "reload", "swap", "ads", "hits"]
const VIEWS := ["first", "side"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var gun_id := RangeShots._arg(args, "--gun", "rifle_carbine")
	var scenes: Array = SCENES.duplicate()
	if RangeShots._arg(args, "--scenes", "") != "":
		scenes = Array(RangeShots._arg(args, "--scenes", "").split(",", false))
	var views: Array = VIEWS.duplicate()
	if RangeShots._arg(args, "--views", "") != "":
		views = Array(RangeShots._arg(args, "--views", "").split(",", false))
	for scene: String in scenes:
		for view: String in views:
			if view == "target" and scene != "hits" and scene != "burst":
				continue
			var kit := [gun_id, "blade_scrap", "pistol_service", "plate_light"]
			var staged := await RangeShots.stage(v, kit)
			await _film(v, staged, scene, view, out_dir.path_join("gunplay").path_join(tag).path_join("%s_%s" % [scene, view]))
			(staged.raid as Node).queue_free()
			await v._settle(3)


## The steps of each scene: [seconds, {cmd field: value}], held for its time.
static func _steps(scene: String, p: Actor) -> Array:
	match scene:
		"burst":
			return [[0.5, {"secondary": true}], [1.0, {"secondary": true, "primary": true}],
					[0.6, {"secondary": true}], [0.4, {}], [0.8, {"primary": true}], [0.8, {}]]
		"reload":
			return [[0.3, {"_spend": 12}], [0.2, {"reload_pressed": true}], [3.0, {}],
					[0.3, {"_spend": 99}], [0.2, {"reload_pressed": true}], [3.4, {}]]
		"swap":
			return [[0.4, {}], [0.05, {"switch_weapon": p.weapon_for_key(2)}], [1.4, {}],
					[0.05, {"switch_weapon": p.weapon_for_key(1)}], [1.6, {}]]
		"ads":
			return [[0.5, {}], [1.2, {"secondary": true}], [1.0, {}], [1.0, {"secondary": true}], [0.6, {}]]
		"hits":
			# Flesh, then plates, then the head.
			var shot := {"primary_pressed": true, "primary": true}
			return [[0.4, {}], [0.04, shot], [0.6, {"_armor": 50.0}], [0.04, shot], [0.6, {"_armor": 0.0, "_pitch": 0.006}],
					[0.04, shot], [0.9, {}]]
	return []


static func _film(v: Node, staged: Dictionary, scene: String, view: String, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	var raid: Raid = staged.raid
	var hud: CanvasLayer = staged.hud
	hud.visible = view == "first" or view == "third"
	controller.view_mode = PlayerController.ViewMode.THIRD if view == "third" else PlayerController.ViewMode.FIRST
	# Aimed at the 10 m dummy's chest.
	controller.pitch = -0.02
	controller.yaw = 0.0
	var cam := Camera3D.new()
	cam.fov = 40.0
	raid.add_child(cam)
	if view == "first" or view == "third":
		controller.camera.make_current()
	else:
		cam.make_current()
	p.set_physics_process(true)
	var frame := 0
	for step: Array in _steps(scene, p):
		var t := 0.0
		var fields: Dictionary = step[1]
		if fields.has("_pitch"):
			controller.pitch = float(fields["_pitch"])
		if fields.has("_armor"):
			var dummy := _dummy(raid, p.global_position + Vector3(0, 0, -10))
			if dummy != null:
				dummy.health.max_armor = maxf(dummy.health.max_armor, float(fields["_armor"]))
				dummy.health.armor = float(fields["_armor"])
		if fields.has("_spend"):
			var gun := p.get_active_weapon() as Gun
			if gun != null:
				gun.ammo_in_mag = maxi(gun.ammo_in_mag - int(fields["_spend"]), 0)
		while t < float(step[0]):
			var cmd := p.cmd
			cmd.clear_one_shots()
			cmd.primary = false
			cmd.secondary = false
			cmd.switch_weapon = -1
			for key: String in fields:
				if not key.begins_with("_"):
					cmd.set(key, fields[key])
			cmd.yaw = controller.yaw
			cmd.pitch = controller.pitch
			cmd.move = Vector2.ZERO
			var chest := p.global_position + Vector3(0, 1.35, 0)
			if view == "side":
				cam.global_position = chest + p.global_basis * Vector3(1.9, 0.15, -0.6)
				cam.look_at(chest + p.global_basis * Vector3(0, -0.05, -0.45))
			elif view == "front":
				cam.global_position = chest + p.global_basis * Vector3(-1.0, 0.25, -1.9)
				cam.look_at(chest + p.global_basis * Vector3(0, -0.1, -0.3))
			elif view == "target":
				var target := p.global_position + Vector3(0, 1.3, -10.0)
				cam.global_position = target + Vector3(1.5, 0.25, 1.3)
				cam.look_at(target + Vector3(0, 0.1, 0.3))
			await v.get_tree().process_frame
			t += v.get_process_delta_time()
			await RenderingServer.frame_post_draw
			var img := v.get_viewport().get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2)
			img.save_png(dir.path_join("%04d.png" % frame))
			frame += 1
	p.set_physics_process(false)
	print("saved gunplay %s (%d frames)" % [dir, frame])


## The bot standing nearest `at`.
static func _dummy(raid: Raid, at: Vector3) -> Actor:
	var best: Actor = null
	for bot: Variant in raid.bots:
		if is_instance_valid(bot) and (best == null or (bot as Actor).global_position.distance_to(at) < best.global_position.distance_to(at)):
			best = bot
	return best
