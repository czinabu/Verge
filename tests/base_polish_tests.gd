extends RefCounted
## The home base's finish (docs/systems/home-base.md "The finish of a
## room"): nothing on a wall is cut by its ribs, an unfilled place on the
## rack shows as one, what you have on is marked where it stands, and the
## words on the screens fit them.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")


static func run(t: Node) -> void:
	print("Base polish")
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "smg_stinger", "pistol_scrap", "chip_blink", "bike_raider"] as Array[String],
			{"primary": "rifle_carbine", "sidearm": "pistol_scrap", "ability": "chip_blink"}, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(3)
	_check_ribs(t, base)
	_check_empty(t, base)
	_check_marks(t, base)
	_check_words(t, base)
	base.queue_free()
	await t.frames(2)


static func _check_ribs(t: Node, base: HomeBase) -> void:
	for pair: Array in [["garage", "back", 0.0], ["lounge", "back", 2.0], ["gear", "left", HomeBase.CUBBY.z],
			["ops", "left", HomeBase.RECORDS_Z], ["ops", "back", 0.0]]:
		t.check(HomeBase.rib_clear(pair[2], base.wall_clear(pair[0], pair[1])),
				"no rib runs through what stands on the %s's %s wall" % [pair[0], pair[1]])
	t.check(not HomeBase.rib_clear(4.5, base.wall_clear("garage", "back")), "the wall beside the garage's door keeps its ribs")
	t.check(HomeBase.rib_clear(base.mirror_at().x, base.front_clear()) and HomeBase.rib_clear(0.0, base.front_clear()),
			"nor through the wall mirror or the way out")


static func _check_empty(t: Node, base: HomeBase) -> void:
	var places := base.find_child("EmptyPlaces", true, false)
	t.check(places != null and places.get_child_count() > 0, "places with nothing on them show on the rack")
	base.show_gear(base.stash, base.loadout, base.upgrades)
	t.check(base.find_child("EmptyPlaces", true, false) == places, "the same bare places are not built again")
	var fewer := base.stash.duplicate()
	fewer.append("rifle_scrap")
	fewer.append("dmr_longshot")
	base.show_gear(fewer, base.loadout, base.upgrades)
	var after := base.find_child("EmptyPlaces", true, false)
	t.check(after != null and after != places and after.get_meta("key") != "", "a place that fills is no longer bare")


static func _check_marks(t: Node, base: HomeBase) -> void:
	var marked := 0
	var on_it := true
	for display: HomeBase.Display in base.displays:
		var mark := display.get_node_or_null("EquippedMark") as Node3D
		if mark == null:
			continue
		marked += 1
		match display.kind:
			"rack_guns", "rack_sidearms", "rack_melee":
				# On the panel's face, not out in the room before it.
				on_it = on_it and mark.position.z < 0.0
			"chip_case":
				on_it = on_it and absf(mark.position.y + 0.3) < 0.05
	t.check(marked >= 2 and on_it, "what you have on is marked on the edge of its panel or tray (%d marked)" % marked)
	for display: HomeBase.Display in base.displays:
		if display.kind == "bay":
			t.check(display.has_node("BayPlate") and not (display.get_node("Plate") as Label3D).visible,
					"a parked vehicle is named once, on its bay's plate")


static func _check_words(t: Node, base: HomeBase) -> void:
	var fits := true
	for id: String in base.board_cells:
		var cell: Label3D = base.board_cells[id]
		fits = fits and not "·" in cell.text
	t.check(not base.board_cells.is_empty() and fits, "a world's own screen says one thing a line")
	var plate := base.briefing_header.get_parent().get_node_or_null("HeaderPlate")
	var small := (plate.get_child(0) as Node3D).scale.y if plate != null else 0.0
	base.use_war()
	var big := (plate.get_child(0) as Node3D).scale.y if plate != null else 0.0
	base.leave_war()
	t.check(small > 0.2 and big > small, "the war table's words lie on dark glass that grows with them")
	for station: Node3D in base.stations:
		var face := station.find_child("IdleText", true, false)
		if face != null:
			t.check(station.find_child("IdlePrompt", true, false) != null and (face as Label3D).text != "",
					"%s's screen at rest says its name and what it is for" % station.name)
