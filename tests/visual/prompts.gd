extends RefCounted
## `--prompts-only`, a mode `visual_check.gd` finds by itself: the prompt on
## the thing you look at (docs/systems/world-text.md "Prompts").
##
##   visual_check.tscn -- <dir> --prompts-only [--place range,base,plaza]
##       [--kinds talk,shop,...] (the Concourse markers to shoot)

const RangeShots := preload("res://tests/visual/range.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const BaseHudScript := preload("res://core/ui/base_hud.gd")
const STYLES := ["tag"]


static var _pick: Array = STYLES


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	_pick = Array(RangeShots._arg(args, "--styles", ",".join(STYLES)).split(","))
	GameSettings.persist = false
	Profile.persist = false
	GameSettings.set_value("render_scale", 0)
	var dir := out_dir.path_join("prompts")
	DirAccess.make_dir_recursive_absolute(dir)
	var places := RangeShots._arg(args, "--place", "range,base").split(",")
	if "range" in places:
		await _range(v, dir)
	if "base" in places:
		await _base(v, dir)
	if "plaza" in places:
		await _plaza(v, dir, RangeShots._arg(args, "--kinds", ""))


static func _wait(v: Node, count: int) -> void:
	RenderingServer.render_loop_enabled = false
	await v._settle(maxi(count - 3, 0))
	RenderingServer.render_loop_enabled = true
	await v._settle(mini(count, 3))


static func _range(v: Node, dir: String) -> void:
	var staged := await RangeShots.stage(v)
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	var note := LoreObject.make("ash_storm_watch_note", p.position + Vector3(9, 0, 0), 0.0)
	raid.map.add_child(note)
	var cache: Node3D = null
	for c: LootContainer in raid.get_tree().get_nodes_in_group("loot_containers"):
		if not c.items.is_empty() and (cache == null or c.global_position.x > cache.global_position.x):
			cache = c
	var vehicle: Node3D = null
	for node in raid.get_tree().get_nodes_in_group("vehicles"):
		if vehicle == null or str(node.get("display_name")).contains("bike"):
			vehicle = node
	for shot: Array in [["crate", cache, Vector3(0.5, 0, 2.1), 0.45], ["vehicle", vehicle, Vector3(2.4, 0, 0.6), 0.7],
			["note", note, Vector3(0.3, 0, 1.6), 1.0]]:
		var target: Node3D = shot[1]
		p.global_position = target.global_position + target.global_basis.orthonormalized() * (shot[2] as Vector3)
		p.global_position.y = 0.05
		await _aim(v, p, controller, target.global_position + Vector3(0, shot[3], 0))
		for view: String in ["first", "third"]:
			controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
			controller.camera.make_current()
			await _styles(v, staged.hud, dir.path_join("%s_%s" % [shot[0], view]))
	raid.queue_free()
	await _wait(v, 3)


static func _aim(v: Node, p: Actor, controller: PlayerController, at: Vector3) -> void:
	await _wait(v, 4)
	var to := at - p.get_eye_position()
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	if controller != null:
		controller.yaw = yaw
		controller.pitch = pitch
	p.cmd.yaw = yaw
	p.cmd.pitch = pitch
	p.rotation.y = yaw
	await _wait(v, 15)


static func _styles(v: Node, hud: Node, path: String) -> void:
	for style: String in _pick:
		WorldPrompt.style = style
		hud.world_prompt.clear()
		await _wait(v, 6)
		print(path.get_file(), ": ", hud.world_prompt.text)
		await v._shot("%s_%s.png" % [path, style])


static func _base(v: Node, dir: String) -> void:
	var base := HomeBase.new()
	v.add_child(base)
	var stash: Array[String] = ["dmr_longshot", "rifle_carbine", "pistol_service", "jetpack_mk1", "plate_light"]
	base.show_gear(stash, {"primary": "rifle_carbine"}, preload("res://core/base/base_upgrades.gd").full())
	var controller := PlayerController.new()
	controller.setup(base.player)
	base.add_child(controller)
	var hud := BaseHudScript.new()
	hud.setup(base, controller)
	base.add_child(hud)
	await _wait(v, 30)
	controller.set_physics_process(false)
	base.player.set_physics_process(false)
	var picks := {}
	for node in base.find_children("*", "StaticBody3D", true, false):
		if node is HomeBase.Station and node.id == "trader":
			picks["station"] = node
		elif node is HomeBase.Display and node.item_id == "dmr_longshot":
			picks["gun"] = node
	for id: String in picks:
		var target: Interactable = picks[id]
		var middle := target.to_global(target.prompt_box().get_center())
		var out := target.global_basis.z.normalized()
		var at := middle + out * 1.9
		base.player.global_position = Vector3(at.x, target.global_position.y if id == "station" else base.player.global_position.y, at.z)
		await _aim(v, base.player, controller, middle)
		controller.view_mode = PlayerController.ViewMode.FIRST
		controller.camera.make_current()
		await _styles(v, hud, dir.path_join(id))
	base.queue_free()
	await _wait(v, 3)


## The Concourse's prompts, on the markers you stand at: one of each kind.
static func _plaza(v: Node, dir: String, only: String) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	var routes := {}
	for world in Worlds.raid_worlds():
		routes[world.id] = 7000
	var view: CanvasLayer = load("res://core/social/plaza_view.gd").new()
	view.setup(raid, routes, {})
	v.add_child(view)
	var camera := Camera3D.new()
	camera.fov = 75.0
	raid.add_child(camera)
	camera.make_current()
	raid.player.visible = false
	raid.player.set_physics_process(false)
	await _wait(v, 30)
	var seen := {}
	for node in raid.get_tree().get_nodes_in_group("portal"):
		var marker := node as Node3D
		var kind := str(marker.get_meta("destination", "")).get_slice(":", 0)
		if (only != "" and kind not in only.split(",")) or seen.has(kind) or not raid.map.is_ancestor_of(marker) or marker.has_meta("walk_box"):
			continue
		seen[kind] = true
		var at := marker.global_position
		var radius: float = marker.get_meta("radius", 3.0)
		var place := at + marker.global_basis * (marker.get_meta("prompt_at", Vector3(0, 1.3, -1.0)) as Vector3)
		if not marker.has_meta("prompt_at") and marker.has_node("Screen"):
			place = (marker.get_node("Screen") as Node3D).global_position
		# From the marker's far side, looking at what it is for.
		var back := (at - place).slide(Vector3.UP).normalized() * radius * 0.3
		raid.player.global_position = at + back + Vector3(0, 0.05, 0)
		camera.look_at_from_position(at + back + Vector3(0, 1.7, 0), place)
		await _styles(v, view, dir.path_join("plaza_" + kind))
	view.queue_free()
	raid.queue_free()
	await _wait(v, 3)
