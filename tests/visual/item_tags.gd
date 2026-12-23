extends RefCounted
## `--item-tags-only`, a mode `visual_check.gd` finds by itself.
## One item of every kind the base shows, in every style of its room, from
## where a player stands to use it: its name tag, and the card beside it as
## it is aimed at (docs/systems/home-base.md "Names and cards").
## `--kind <kind>` for one kind, `--set 0..2` for one style of each room,
## `--small` for the rooms before their upgrades.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const BaseHudScript := preload("res://core/ui/base_hud.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var at := args.find("--kind")
	var only := args[at + 1] if at >= 0 and at + 1 < args.size() else ""
	at = args.find("--set")
	var set_only := int(args[at + 1]) if at >= 0 and at + 1 < args.size() else -1
	var owned := BaseUpgrades.full()
	if "--small" in args:
		for room: String in BasePlan.ROOMS:
			owned.erase(str(BasePlan.ROOMS[room]["opens"]))
	var stash: Array[String] = []
	for id: String in ItemDB.all_ids():
		stash.append(id)
	var base := HomeBase.new()
	v.add_child(base)
	var hud = BaseHudScript.new()
	hud.setup(base)
	base.add_child(hud)
	# Its aim is set by hand below.
	hud.set_process(false)
	var camera := Camera3D.new()
	camera.fov = 75.0
	base.add_child(camera)
	camera.make_current()
	for n in 3:
		if set_only >= 0 and n != set_only:
			continue
		var plan := BasePlan.clean(null)
		for room: String in BasePlan.STYLES:
			plan["styles"][room] = BasePlan.STYLES[room].keys()[n]
		base.show_gear(stash, {"primary": "dmr_longshot", "sidearm": "pistol_machine", "frame": "frame_trooper"}, owned, plan)
		base.player.visible = false
		await v._settle(20)
		var seen := {}
		for display: Variant in base.displays:
			if not is_instance_valid(display):
				continue
			var kind: String = display.kind
			# The second of each kind, one with neighbours (the first bay: the second
			# is up on the lift).
			seen[kind] = int(seen.get(kind, 0)) + 1
			if (only != "" and kind != only) or seen[kind] != (1 if kind == "bay" else 2):
				continue
			var middle: Vector3 = display.to_global(display.get_meta("hit_at", Vector3.ZERO))
			var out: Vector3 = display.global_basis.z
			if absf(out.y) > 0.5:
				out = Vector3.BACK
			var eye := middle + out * ((2.4 if n == 0 else 3.2) if kind == "bay" else 2.0)
			eye.y = base.global_position.y + 1.7
			camera.look_at_from_position(eye, middle)
			hud._show_tag(display, hud.describe(display)[1])
			await v._settle(4)
			await v._shot(out_dir.path_join("tag_%s_%s.png" % [kind, plan["styles"][HomeBase.KIND_ROOMS[kind]]]))
			hud._show_tag(null, "")
	base.queue_free()
	await v._settle(2)
