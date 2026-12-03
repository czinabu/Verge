extends RefCounted
## Checks the briefing room (DESIGN.md "Home base", the Ready Room), which
## took the workshop's place once the gunsmith bench moved to the range: a
## plan saved with the workshop reads as the briefing room, every style
## builds the war table and the world board inside the room, the table shows
## who stands on a ready pad and where the open portal leads, the board a column
## for every world with the server's news (none offline), and the fabricator
## stands in the stores. At the war table the wheel turns through the places
## a portal goes and a click opens the squad portal by the table. Called from the test runner (`-- --only briefing_room`).

const BasePlan := preload("res://core/base/base_plan.gd")
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")


static func run(t: Node) -> void:
	print("Briefing room")
	_old_plans(t)
	await _styles(t)
	await _table_and_board(t)
	await _war_table_pick(t)


## A plan saved before the change: the workshop, its styles and its finish
## all carry over to the briefing room.
static func _old_plans(t: Node) -> void:
	var old := {"W1": "garage", "W2": "armory", "N1": "workshop", "N2": "stores", "E1": "gear", "E2": "ops", "F1": "lounge",
		"shape": "hall", "styles": {"workshop": "island"}, "finishes": {"workshop": "brass"}}
	var plan := BasePlan.clean(old)
	t.check(plan["N1"] == "briefing" and plan["W1"] == "garage", "a saved workshop stands as the briefing room where it stood")
	t.check(plan["styles"]["briefing"] == "theatre" and plan["finishes"]["briefing"] == "brass",
			"its style and finish carry over (the island became the theatre)")
	old["styles"] = {"workshop": "bench"}
	t.check(BasePlan.clean(old)["styles"]["briefing"] == "table", "the back bench became the war table")
	t.check("workshop" not in BasePlan.ROOMS and not BasePlan.clean(null).values().has("workshop"),
			"no room is called the workshop any more")
	var owned := ["style_workshop_pit"]
	t.check(BasePlan.change(plan, owned, "style:briefing", "pit")["ok"]
			and not BasePlan.change(plan, [], "style:briefing", "pit")["ok"],
			"the sunken table needs the unlock the pit workshop had")


## Every style: the war table and the board stand in the room, the board on
## a wall, and the table leaves the way in clear.
static func _styles(t: Node) -> void:
	var base := HomeBase.new()
	base.show_gear([], {}, BaseUpgrades.full())
	t.add_child(base)
	await t.frames(3)
	for style: String in BasePlan.styles("briefing"):
		var plan := BasePlan.clean(null)
		plan["styles"]["briefing"] = style
		base.show_gear([], {}, BaseUpgrades.full(), plan)
		await t.frames(2)
		var tables := base.find_children("WarTable", "", true, false)
		var boards := base.find_children("WorldBoard", "", true, false)
		t.check(tables.size() == 1 and boards.size() == 1, "%s: one war table and one world board" % style)
		if tables.is_empty() or boards.is_empty():
			continue
		var table := base.to_local((tables[0] as Node3D).global_position)
		var board := base.to_local((boards[0] as Node3D).global_position)
		t.check(base.in_briefing(table + Vector3(0, 0.5, 0)), "%s: the war table stands in the briefing room" % style)
		t.check(base.room_at(board + (boards[0] as Node3D).global_basis.z * 0.3) == "briefing",
				"%s: the board faces into the room" % style)
		var in_room := base.room_transform("briefing").affine_inverse() * table
		t.check(in_room.z < -2.5, "%s: the table stands clear of the way in" % style)
		t.check(base.board_cells.size() == HomeBase.board_worlds().size(), "%s: a column for every world" % style)
	base.queue_free()
	await t.frames(2)


## The table's hologram and the board's text.
static func _table_and_board(t: Node) -> void:
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "frame_trooper"], {"primary": "rifle_carbine", "frame": "frame_trooper"})
	t.add_child(base)
	await t.frames(6)
	t.check("0 OF 1 READY" in base.briefing_header.text, "the table counts who stands on a ready pad")
	t.check(base.open_portal(Portal.PLAZA) != "" and base.portal == null,
			"no squad portal opens while anyone in the base is off a pad")
	base.player.global_position = base.to_global(base.ready_pad_spots()[0] + Vector3(0, 0.1, 0))
	base.player.velocity = Vector3.ZERO
	await t.frames(3)
	base._refresh_briefing()
	t.check("SQUAD READY" in base.briefing_header.text, "once everyone is on one the table says the squad is ready")
	var guest := base.add_guest("bo", "Bo", HomeBase.worn_kit({"primary": "rifle_carbine"}))
	await t.frames(2)
	base.guest_moved("bo", base.to_local(base.player.global_position) + Vector3(0, 0, 3.0), Vector3.ZERO, ActorCommand.new().to_array())
	await t.frames(2)
	t.check("1 of 2 ready" in base.open_portal(Portal.PLAZA) and base.portal == null,
			"a squadmate off their pad holds the portal")
	base.guest_moved("bo", base.ready_pad_spots()[2] + Vector3(0, 0.1, 0), Vector3.ZERO, ActorCommand.new().to_array())
	await t.frames(3)
	var world := HomeBase.board_worlds()[0]
	var cell: Label3D = base.board_cells[world]
	t.check(Worlds.get_world(world).display_name.to_upper() in cell.text and "No word offline" in cell.text,
			"offline the board names each world and says there is no news")
	base.world_status = {world: {"players": 5, "war": 0.9, "level": "All-out war", "bounty": 800, "event": "Supply drop", "storm": ""}}
	base._refresh_briefing()
	t.check("ALL-OUT WAR" in cell.text and "5 there now" in cell.text and "800" in cell.text and "Supply drop" in cell.text,
			"online the board shows the world's war, players, top bounty and event")
	t.check(cell.modulate.r > cell.modulate.b, "a world at war reads hot on the board")
	var other: Label3D = base.board_cells.get(HomeBase.board_worlds()[-1])
	t.check(HomeBase.board_worlds().size() < 2 or "No news yet" in other.text, "a world the server said nothing of has no news yet")
	t.check(base.open_portal(Portal.PLAZA) == "" and base.portal != null
			and base.portal.transform.origin.distance_to(base.war_portal_spot().origin) < 0.01,
			"with both on a pad it opens, inside the briefing room's way in")
	base.remove_guest("bo")
	base._refresh_briefing()
	t.check("PORTAL OPEN" in base.briefing_header.text and Portal.title_of(Portal.PLAZA).to_upper() in base.briefing_header.text,
			"the table says where the open portal leads")
	var craft := base.station(HomeBase.CRAFT_ID)
	t.check(craft != null and base.room_at(craft.position) == "stores", "the fabricator stands in the stores")
	base.queue_free()
	await t.frames(2)


## Using the war table: the view comes in over it, the wheel turns through
## the places a portal goes on its hologram, a click opens the squad portal
## by the table and steps back.
static func _war_table_pick(t: Node) -> void:
	Profile.reset()
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(20)
	var base: HomeBase = main.base
	var tables := base.find_children("WarTable", "", true, false)
	var table: HomeBase.WarTable = tables[0] if not tables.is_empty() else null
	t.check(table != null and table.get_prompt().begins_with("[F] War table"), "the war table can be used")
	if table == null:
		main.queue_free()
		await t.frames(2)
		return
	base.player.global_position = base.to_global(base.ready_pad_spots()[1] + Vector3(0, 0.1, 0))
	base.player.velocity = Vector3.ZERO
	await t.frames(3)
	table.interact(base.player)
	await t.frames(2)
	t.check(base.war_open and main.bench_view != null and main.bench_view.target == "war",
			"using it brings the view in over the table")
	var places := Portal.from_base()
	t.check("WHERE TO?" in base.briefing_header.text and Portal.title_of(places[0]).to_upper() in base.briefing_header.text,
			"its hologram shows the first place a portal goes")
	base.war_scroll(-1)
	t.check(base.war_choice == places.size() - 1 and Portal.title_of(places[-1]).to_upper() in base.briefing_header.text,
			"the wheel turns round the list")
	base.war_choice = places.find(Portal.PLAZA)
	base.war_select()
	await t.frames(3)
	t.check(base.portal != null and base.portal.destination == Portal.PLAZA
			and base.portal.transform.origin.distance_to(base.war_portal_spot().origin) < 0.01
			and base.in_briefing(base.portal.transform.origin + Vector3(0, 0.5, 0)),
			"a click opens the squad portal there, in the briefing room by the table")
	t.check(main.bench_view == null and not base.war_open, "and the view steps back")
	t.check("PORTAL OPEN" in base.briefing_header.text, "the table then says where the open portal leads")
	base.read_only = true
	t.check("not yours" in table.get_prompt(), "a visitor cannot use someone else's war table")
	main.queue_free()
	await t.frames(2)
	Profile.reset()
