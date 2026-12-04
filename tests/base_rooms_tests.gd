extends RefCounted
## The rooms' rework: what each item is, said on its card (`BaseLayout.type_name`),
## long guns hung by class, the lit corners round what you aim at
## (`HomeBase.focus`), the armory's section signs and loadout table, the
## whole gear hall's cubbies, plinths, rig bays and chip counter, and the
## whole garage's turntable, lift and bay plates and the stores' racks and
## fabricator booth.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const BaseLayout := preload("res://core/base/base_layout.gd")
const BaseHudScript := preload("res://core/ui/base_hud.gd")


static func run(t: Node) -> void:
	t.check(BaseLayout.type_name("dmr_longshot") == "Marksman rifle" and BaseLayout.type_name("helm_warden") == "Helmet"
			and BaseLayout.type_name("chip_blink") == "Ability chip" and BaseLayout.type_name("smg_stinger") == "SMG",
			"every item says what it is in a word or two")
	# Over the rack's room the dearest still win their spots; those then hang
	# by class.
	var guns: Array[String] = ["rifle_scrap", "rifle_carbine", "smg_stinger", "dmr_longshot", "shotgun_breacher"]
	var plan := BaseLayout.plan(guns, {}, [])
	var hung: Array = plan.filter(func(e: Dictionary) -> bool: return e["kind"] == "rack_guns").map(
			func(e: Dictionary) -> String: return e["id"])
	var classes: Array = hung.map(func(id: String) -> int: return BaseLayout.gun_class(id))
	var sorted := classes.duplicate()
	sorted.sort()
	t.check(hung.size() == BaseLayout.spots("rack_guns") and "rifle_scrap" not in hung and classes == sorted,
			"the dearest guns are on show, hung rifle, SMG, shotgun, marksman")
	var stash: Array[String] = ["rifle_carbine", "dmr_longshot", "pistol_machine", "blade_arc", "frame_trooper", "frame_bulwark",
			"helm_warden", "helm_seeker", "jetpack_mk2", "wings_glide", "chip_blink", "medkit", "bike_raider", "scrap_metal"]
	var base := HomeBase.new()
	base.show_gear(stash, {"primary": "dmr_longshot", "sidearm": "pistol_machine", "melee": "blade_arc"}, BaseUpgrades.full(),
			BasePlan.clean(null))
	t.add_child(base)
	await t.frames(10)
	# The section signs.
	for pair: Array in [["armory", "rack_guns"], ["armory", "rack_sidearms"], ["armory", "rack_melee"], ["gear", "helmet_shelf"],
			["gear", "armor_stand"], ["gear", "rig_stand"]]:
		t.check(_room(base, pair[0]).find_child("Header_%s" % pair[1], true, false) != null,
				"the %s has a sign over its %s" % pair)
	# The loadout table lays out what you have on, and follows a change.
	var laid := base.find_child("LoadoutGuns", true, false)
	t.check(laid != null and laid.get_node_or_null("Primary") != null and laid.get_node_or_null("Sidearm") != null
			and laid.get_node_or_null("Primary").get_meta("display_item", "") == "dmr_longshot",
			"the armory's loadout table shows the guns you have on")
	t.check(_room(base, "armory").find_child("LoadoutTable", true, false) is StaticBody3D, "the loadout table is solid")
	base.show_gear(stash, {"primary": "rifle_carbine", "sidearm": "pistol_machine", "melee": "blade_arc"}, BaseUpgrades.full(),
			BasePlan.clean(null))
	await t.frames(3)
	var again := base.find_child("LoadoutGuns", true, false)
	t.check(again != null and again.get_node_or_null("Primary").get_meta("display_item", "") == "rifle_carbine",
			"equipping another gun lays it on the table")
	# The whole gear hall: helmets in the cubbies, nothing on show overlaps.
	var helmet := base.display_for("helm_warden")
	var local := base.room_transform("gear").affine_inverse() * base.to_local(helmet.global_position) if helmet else Vector3.INF
	t.check(absf(local.x - (HomeBase.CUBBY.x + 0.35)) < 0.05 and absf(local.z - HomeBase.CUBBY.z) <= HomeBase.CUBBY_CELL.x + 0.01,
			"helmets sit in the cubbies on the gear hall's left wall")
	var boxes: Array = []
	for display: Variant in base.displays:
		if not is_instance_valid(display) or HomeBase.KIND_ROOMS.get(display.kind, "") not in ["gear", "armory"]:
			continue
		boxes.append([display, _hit_aabb(display)])
	var clash := ""
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if (boxes[i][1] as AABB).grow(-0.01).intersects(boxes[j][1]):
				clash = "%s / %s" % [boxes[i][0].name, boxes[j][0].name]
	t.check(clash == "", "nothing on show in the armory or gear hall takes another's aim (%s)" % clash)
	# Aiming at a display frames it; aiming away puts the frame away.
	var chip := base.display_for("chip_blink")
	base.focus(chip)
	var frame := base.get_node_or_null("FocusFrame") as Node3D
	t.check(frame != null and frame.visible and frame.global_position.distance_to(chip.global_position) < 1.0,
			"what you aim at gets lit corners round it")
	base.focus(null)
	t.check(not frame.visible, "the corners go when you look away")
	var hud = BaseHudScript.new()
	hud.setup(base)
	base.add_child(hud)
	await t.frames(2)
	var lines: Array[String] = hud.describe(base.display_for("dmr_longshot"))
	t.check(lines[1].begins_with("Marksman rifle"), "the card over a gun says what kind it is")
	# The whole garage: the first bay on the turntable, the second up on the
	# lift, a plate naming what is parked in each.
	var garage := _room(base, "garage")
	t.check(garage.find_child("Turntable", true, false) != null and garage.find_child("LiftDeck", true, false) is StaticBody3D
			and garage.find_child("RollDoor", true, false) != null and garage.find_child("ToolChest", true, false) != null,
			"the whole garage has its turntable, lift, roll-up door and tool wall")
	var first := base.room_spot("bay", 0)
	var second := base.room_spot("bay", 1)
	t.check(is_equal_approx(first.origin.y, HomeBase.TURNTABLE_HIGH) and is_equal_approx(second.origin.y, HomeBase.LIFT_BAY_HIGH)
			and base.room_spot("bay", 2).origin.y == 0.0, "the first bay parks on the turntable, the second up on the lift")
	var bike := base.display_for("bike_raider")
	var bay_plate := bike.get_node_or_null("BayPlate") if bike else null
	t.check(bay_plate != null and (bay_plate.get_node("Name") as Label3D).text == ItemDB.item_name("bike_raider").to_upper()
			and absf(bay_plate.global_position.y - garage.global_position.y) < 0.01,
			"a plate on the floor at a bay's foot names the vehicle in it")
	# The whole stores: supplies on the left rack, trophies on the right,
	# each on a middle shelf, and the fabricator in front of its booth.
	var stores := _room(base, "stores")
	t.check(stores.find_child("Rack_L", true, false) is StaticBody3D and stores.find_child("Rack_R", true, false) is StaticBody3D
			and stores.find_child("FabricatorBooth", true, false) is StaticBody3D, "the whole stores have a rack down each side and the fabricator's booth")
	var on_rack := true
	for kind: String in ["supplies", "trophy"]:
		for i in BaseLayout.spots(kind, BaseUpgrades.full()):
			var at := base.room_spot(kind, i).origin
			var shelf := at.y - 0.31
			on_rack = on_rack and absf(absf(at.x) - (base.socket_size.x * 0.5 - HomeBase.RACK_DEEP * 0.5)) < 0.01 \
					and signf(at.x) == (-1.0 if kind == "supplies" else 1.0) \
					and (is_equal_approx(shelf, HomeBase.RACK_LEVELS[1]) or is_equal_approx(shelf, HomeBase.RACK_LEVELS[2]))
	t.check(on_rack, "supplies stand on the left rack's middle shelves, trophies on the right's")
	for kind: String in ["supplies", "trophy"]:
		if BaseLayout.spots(kind, BaseUpgrades.full()) > 0:
			t.check(stores.find_child("Header_%s" % kind, true, false) != null, "the stores have a sign over the %s" % kind)
	var craft := base.room_transform("stores").affine_inverse() * base.craft_transform()
	t.check(absf(craft.origin.x) < 0.01 and craft.origin.z < -base.socket_size.z + HomeBase.FAB_BOOTH.y + 0.8
			and craft.origin.z > -base.socket_size.z + HomeBase.FAB_BOOTH.y, "the fabricator stands in front of its booth on the back wall")
	var stocked: Array = []
	for display: Variant in base.displays:
		if is_instance_valid(display) and HomeBase.KIND_ROOMS.get(display.kind, "") in ["garage", "stores"]:
			stocked.append([display, _hit_aabb(display)])
	var overlap := ""
	for i in stocked.size():
		for j in range(i + 1, stocked.size()):
			if (stocked[i][1] as AABB).grow(-0.01).intersects(stocked[j][1]):
				overlap = "%s / %s" % [stocked[i][0].name, stocked[j][0].name]
	t.check(overlap == "", "nothing on show in the garage or stores takes another's aim (%s)" % overlap)
	# Another garage style keeps its own floor: no plates, no turntable.
	var plan_lift := BasePlan.clean(null)
	plan_lift["styles"]["garage"] = "lift"
	base.show_gear(stash, {"primary": "rifle_carbine"}, BaseUpgrades.full(), plan_lift)
	await t.frames(3)
	var lifted := base.display_for("bike_raider")
	t.check(lifted != null and lifted.get_node_or_null("BayPlate") == null, "another garage style has no bay plates")
	# Another armory style has no loadout table.
	var plan_vault := BasePlan.clean(null)
	plan_vault["styles"]["armory"] = "vault"
	base.show_gear(stash, {"primary": "rifle_carbine"}, BaseUpgrades.full(), plan_vault)
	await t.frames(3)
	var gone := base.find_child("LoadoutGuns", true, false)
	t.check(gone == null or gone.is_queued_for_deletion(), "the vault has no loadout table")
	base.queue_free()
	await t.frames(1)


static func _room(base: HomeBase, room: String) -> Node:
	for socket: String in BasePlan.SOCKETS:
		if base.base_plan[socket] == room:
			return base.get_node("Room_%s" % socket)
	return null


static func _hit_aabb(display: Node3D) -> AABB:
	var size: Vector3 = display.get_meta("hit_box", Vector3.ONE * 0.1)
	var at: Vector3 = display.get_meta("hit_at", Vector3.ZERO)
	var xf := display.global_transform
	var out := AABB(xf * (at - size * 0.5), Vector3.ZERO)
	for corner in 8:
		var c := Vector3(size.x * (0.5 if corner & 1 else -0.5), size.y * (0.5 if corner & 2 else -0.5), size.z * (0.5 if corner & 4 else -0.5))
		out = out.expand(xf * (at + c))
	return out
