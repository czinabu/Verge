extends RefCounted
## What the bodies of a build share, learned by a worker before the first of
## them is dressed (`Look.learn_build`): the same clips, melee book and boots
## as that body works out for itself, taken over whole, and safe to need while
## the worker is still at it. `-- --groups build_ahead` runs just these.

const Human := preload("res://core/visual/human.gd")
const BUILD := "rf"


static func run(t: Node) -> void:
	print("A build learned ahead")
	var was := Look.enabled
	Look.enabled = true
	# As the first body works it out, asked by nobody ahead.
	_forget()
	var alone := _dressed(t)
	var by_itself := _known()
	t.check(by_itself["books"].size() == 1 and by_itself["boots"] != null, "a body nobody learned ahead for works its build out itself")
	alone.queue_free()
	_forget()
	var asked: bool = Look.learn_build(BUILD)
	var give_up := Time.get_ticks_msec() + 60000
	while not Look.learn_build(BUILD) and Time.get_ticks_msec() < give_up:
		await t.frames(1)
	t.check(not asked and Look._learning.is_empty(), "a worker learns it while the frames go on")
	var ahead := _known()
	_same(t, ahead, by_itself, "learned ahead")
	# The first body finds everything there.
	var second := _dressed(t)
	var after := _known()
	t.check(after["books"].keys() == ahead["books"].keys() and after["boots"] == ahead["boots"] and _wears(second, ahead["boots"]),
			"and the first body dressed has nothing left to work out")
	second.queue_free()
	# Dressed at once, whoever is still learning: with its files on their way,
	# and with a worker at it.
	for at_work: bool in [false, true]:
		_forget()
		Look.learn_build(BUILD)
		give_up = Time.get_ticks_msec() + 60000
		while at_work and (Look._learning[BUILD] as Look.Learning).work == null and Time.get_ticks_msec() < give_up:
			await t.frames(1)
			Look.learn_build(BUILD)
			if not Look._learning.has(BUILD):
				break
		var next := _dressed(t)
		var how := "taken over from a worker" if at_work else "taken over while its files load"
		t.check(Look._learning.is_empty(), "a body dressed at once waits for nobody: %s" % how)
		_same(t, _known(), by_itself, how)
		next.queue_free()
	Look.enabled = was
	await t.frames(1)


static func _dressed(t: Node) -> Actor:
	var actor := Actor.new()
	actor.name = "Someone"
	# One of a crowd, whose clothes and boots are drawn on the body.
	actor.set_meta("appearance", Human.sanitize({"build": BUILD, "drawn": true}))
	t.add_child(actor)
	Look.dress_actor_now(actor)
	return actor


## Lets go of all that is known of the build.
static func _forget() -> void:
	Look._builds_known.erase(BUILD)
	for key: String in Look._melee_clips.keys():
		if key.ends_with("@" + BUILD):
			Look._melee_clips.erase(key)
	for key: String in Look.melee_books.keys():
		if key.begins_with(BUILD + "@"):
			Look.melee_books.erase(key)
	Look._body_clips.erase(BUILD)
	Human.BootShape._made.erase(BUILD)


static func _known() -> Dictionary:
	var books := {}
	for key: String in Look.melee_books:
		if key.begins_with(BUILD + "@"):
			books[key] = Look.melee_books[key]
	return {"books": books, "clips": Look._body_clips.get(BUILD, {}), "boots": Human.BootShape._made.get(BUILD)}


static func _same(t: Node, a: Dictionary, b: Dictionary, how: String) -> void:
	var alike: bool = a["books"].keys() == b["books"].keys()
	for key: String in b["books"]:
		var book: Dictionary = a["books"].get(key, {})
		for part: String in ["marks", "reach", "slides", "fps", "tracks", "hips_track"]:
			alike = alike and book.get(part) == b["books"][key][part]
		alike = alike and (book["anims"] as Dictionary).keys() == (b["books"][key]["anims"] as Dictionary).keys()
	t.check(alike, "%s: melee reads the same clips the same way" % how)
	var clips: Dictionary = a["clips"]
	t.check(clips.keys() == b["clips"].keys() and clips.values().all(func(anim: Animation) -> bool: return anim.get_track_count() > 0),
			"%s: the body moves by the same %d clips" % [how, clips.size()])
	t.check(a["boots"] != null and MeshArrays.of(a["boots"], 0) == MeshArrays.of(b["boots"], 0), "%s: the boots are the same, corner for corner" % how)


static func _wears(actor: Actor, boots: Mesh) -> bool:
	return actor.find_children("*", "MeshInstance3D", true, false).any(func(node: Node) -> bool: return (node as MeshInstance3D).mesh == boots)
