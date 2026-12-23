extends RefCounted
## The words by the items in the home base (docs/systems/home-base.md "Names
## and cards"): every name is on a plate fixed to what holds the item, in
## every room style, and the card about what you aim at opens beside it.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const BaseHudScript := preload("res://core/ui/base_hud.gd")


static func run(t: Node) -> void:
	print("Item tags")
	var scope := LaunchScope.on
	LaunchScope.on = false
	var stash: Array[String] = []
	for id: String in ItemDB.all_ids():
		stash.append(id)
	# A widescreen view: a headless run's own is square.
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 720)
	t.add_child(screen)
	var base := HomeBase.new()
	screen.add_child(base)
	var hud = BaseHudScript.new()
	hud.setup(base)
	base.add_child(hud)
	hud.set_process(false)
	var camera := Camera3D.new()
	camera.fov = 75.0
	base.add_child(camera)
	camera.make_current()
	for n in 3:
		var plan := BasePlan.clean(null)
		for room: String in BasePlan.STYLES:
			plan["styles"][room] = BasePlan.STYLES[room].keys()[n]
		base.show_gear(stash, {"sidearm": "pistol_machine"}, BaseUpgrades.full(), plan)
		await t.frames(2)
		var loose: PackedStringArray = []
		var covered: PackedStringArray = []
		var tried := {}
		for display in base.displays:
			var words := display.get_node("Plate") as Label3D
			var plate := display.get_node_or_null("NameTag") as Node3D
			var wrong := _off_its_plate(words, plate)
			if wrong != "":
				loose.append("%s: %s" % [display.name, wrong])
			if tried.has(display.kind):
				continue
			tried[display.kind] = true
			for reach: float in [1.2, 2.0, 3.0]:
				for across: float in [-0.8, 0.0, 0.8]:
					var over := _card_over(base, hud, camera, display, reach, across)
					if over != "":
						covered.append("%s from %.1f m, %.1f across: %s" % [display.name, reach, across, over])
		t.check(base.displays.size() > 40 and loose.is_empty(), "style set %d: every item's name is printed on a plate it fits (%s)" % [n, "; ".join(loose.slice(0, 5))])
		t.check(covered.is_empty(), "style set %d: the card opens beside what you aim at, never over it (%s)" % [n, "; ".join(covered.slice(0, 5))])
	screen.queue_free()
	await t.frames(2)
	LaunchScope.on = scope


## What is wrong with a name's plate, "" for nothing.
static func _off_its_plate(words: Label3D, plate: Node3D) -> String:
	if plate == null:
		return "no plate"
	if words.billboard != BaseMaterial3D.BILLBOARD_DISABLED or words.get_meta("holo", true):
		return "floats"
	var face := (plate.get_child(0) as MeshInstance3D).get_aabb().size
	var size := HoloText.words_size(words)
	if size.x > face.x or size.y > face.y + 0.001:
		return "words %.2f x %.2f on a plate %.2f x %.2f" % [size.x, size.y, face.x, face.y]
	var off := plate.transform.affine_inverse() * words.position
	if absf(off.z) > 0.02 or Vector2(off.x, off.y).length() > 0.02:
		return "%.2f m off its plate" % off.length()
	return ""


## What the card covers of `display` seen from `reach` metres in front of it
## and `across` to the side, "" for nothing. Where the item fills the
## screen from side to side and top to bottom there is no room beside it.
static func _card_over(base: HomeBase, hud: CanvasLayer, camera: Camera3D, display: HomeBase.Display, reach: float, across: float) -> String:
	var middle := display.to_global(display.get_meta("hit_at", Vector3.ZERO))
	var out := display.global_basis.z
	if absf(out.y) > 0.5:
		out = Vector3.BACK
	var eye := middle + out * reach + out.cross(Vector3.UP) * across
	eye.y = base.global_position.y + 1.7
	camera.look_at_from_position(eye, middle)
	hud._show_tag(display, hud.describe(display)[1])
	var tag: Label3D = hud.tag
	var item: Rect2 = BaseHudScript.seen_box(camera, display)
	var at := camera.global_transform.affine_inverse() * tag.global_position
	var size := HoloText.words_size(tag) * tag.scale.x / -at.z
	var card := Rect2(Vector2(at.x, at.y) / -at.z - size * 0.5, size)
	var half := tan(deg_to_rad(camera.fov * 0.5))
	var view := camera.get_viewport().get_visible_rect().size
	var wide := half * view.x / view.y
	if card.position.x < -wide or card.end.x > wide or card.position.y < -half or card.end.y > half:
		return "off the screen"
	var no_room := item.end.x + size.x > wide * 0.9 and item.position.x - size.x < -wide * 0.9 and item.end.y + size.y > half * 0.9
	return "over it" if card.intersects(item) and not no_room else ""
