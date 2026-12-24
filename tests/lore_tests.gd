extends RefCounted
## The `lore` checks (docs/systems/lore.md): every note a world offers stands
## in its map where a player can walk up and read it, and reading one keeps
## it in the profile and brings the phone up with its words.


static func run(t: Node) -> void:
	print("Lore: things to find and read")
	var kept := Profile.lore_found.duplicate()
	Profile.lore_found.clear()
	_rules(t)
	for id: String in ["ashfront", "frostline"]:
		await _placed(t, id)
	await _reading(t)
	Profile.lore_found.assign(kept)


static func _rules(t: Node) -> void:
	t.check(Lore.offered({"kind": "plate"}) and not Lore.offered({"kind": "plate", "flag": "not settled"})
			and not Lore.offered({}) and not Lore.offered({"kind": "scroll"}),
			"a note is offered with a known kind, and never while its words are not settled")
	var ids := {}
	for world in Lore.worlds():
		for note in Lore.of(world):
			t.check(not ids.has(note.id), "note %s is in one world only" % note.id)
			ids[note.id] = true
	t.check(ids.size() == 10 and Lore.find("frost_warden_plate").place == Worlds.get_world("frostline").display_name
			and Lore.find("nothing").is_empty(), "the ten notes are found by id, with the place they are from (%d)" % ids.size())
	t.check(Profile.find_lore("frost_warden_plate") and not Profile.find_lore("frost_warden_plate"),
			"a note counts as found once")
	t.check(Profile.to_dict().lore_found == ["frost_warden_plate"], "found notes are saved")
	Profile.lore_found.clear()


static func _placed(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world(id), 42)
	await t.frames(4)
	var standing := {}
	var space := raid.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.4
	for object: LoreObject in raid.find_children("*", "LoreObject", true, false):
		standing[object.id] = true
		var at := object.global_position
		var label := "%s at (%.0f, %.0f)" % [object.id, at.x, at.z]
		var front := at + object.global_basis.z * 1.3
		front.y = float(raid.map.call("ground_height", front.x, front.z))
		var eyes := front + Vector3(0, 1.6, 0)
		var ray := PhysicsRayQueryParameters3D.create(eyes, at + Vector3(0, 1.0, 0), Actor.LAYER_WORLD | Actor.LAYER_INTERACT)
		var hit := space.intersect_ray(ray)
		t.check(hit.get("collider") == object, "%s can be looked at from in front (hit %s)" % [label, hit.get("collider")])
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = body
		room.collision_mask = Actor.LAYER_WORLD
		for spot: Array in [["in front of", front], ["round", at]]:
			room.transform = Transform3D(Basis.IDENTITY, spot[1] + Vector3(0, 1.25, 0))
			var solids := space.intersect_shape(room).filter(
					func(s: Dictionary) -> bool: return (s.collider as Node).get_parent() != object)
			t.check(solids.is_empty(), "nothing solid stands %s %s (%s)" % [spot[0], label, solids.map(
					func(s: Dictionary) -> String: return str(s.collider))])
	var offered := {}
	for note in Lore.of(raid.world):
		offered[note.id] = true
	t.check(standing.size() == offered.size() and standing.has_all(offered.keys()),
			"%s stands every note it offers and no other (%s)" % [id, standing.keys()])
	raid.queue_free()
	await t.frames(2)


static func _reading(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	var me := raid.player
	var controller := PlayerController.new()
	controller.setup(me)
	raid.add_child(controller)
	var object := LoreObject.make("ash_legion_dog_tag", me.global_position + Vector3(0, 0, -1.4), 0.0)
	raid.map.add_child(object)
	var read: Array[String] = []
	controller.lore_read.connect(func(found: LoreObject) -> void: read.append(found.id))
	controller.yaw = 0.0
	controller.pitch = -0.3
	await t.frames(6)
	t.check(me.find_interactable() == object and object.get_prompt() == "[F] Read the soot-stained dog tags",
			"walking up to it offers to read it (%s)" % object.get_prompt())
	Input.action_press("interact")
	await t.frames(3)
	Input.action_release("interact")
	t.check(read == (["ash_legion_dog_tag"] as Array[String]), "the interact key reads it, once a press (%s)" % [read])
	raid.queue_free()
	await t.frames(2)

	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(5)
	var phone: CanvasLayer = main.phone
	main._on_lore_read("no_such_note")
	t.check(not phone.is_open and Profile.lore_found.is_empty(), "a note this build does not know is not read")
	main._on_lore_read("ash_legion_dog_tag")
	await t.frames(2)
	t.check(Profile.lore_found == (["ash_legion_dog_tag"] as Array[String]), "reading keeps the note")
	t.check(phone.is_open and phone.app == "notes" and _words(phone).contains("Corporal Vane"),
			"the phone comes up with its words")
	phone.go_back()
	await t.frames(2)
	var list := _words(phone)
	t.check(phone.app == "notes" and phone.note_open == "" and list.contains("Trench Line Nine")
			and list.contains("1 of 5") and list.contains("0 of 5"), "back shows what is found in each world")
	t.check(not list.contains("Warden's Oath"), "a note not found yet is never named")
	phone._open_note("frost_warden_plate")
	await t.frames(2)
	t.check(not _words(phone).contains("Maintain the four"), "nor can it be opened")
	phone.close()
	main.queue_free()
	await t.frames(2)


static func _words(phone: CanvasLayer) -> String:
	var out := PackedStringArray()
	for node in phone._body.find_children("*", "Control", true, false):
		if node is Label or node is Button:
			out.append(str(node.get("text")))
	return "\n".join(out)
