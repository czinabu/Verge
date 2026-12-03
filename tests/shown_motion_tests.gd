extends RefCounted
## Bodies shown between ticks (`ShownMotion`): a moving body is shown
## between its ticks and put back before the next, a body standing still is
## left alone (no needless re-placing of its whole skin), and one drawn as
## a far copy is shown where it stands. `-- --groups shown_motion`.


static func run(t: Node) -> void:
	print("Shown motion: only bodies that move are re-placed")
	var body := Node3D.new()
	t.add_child(body)
	var shown := ShownMotion.new()
	body.add_child(shown)
	var counter := Counter.new()
	body.add_child(counter)
	await t.frames(2)
	var tick := Engine.get_physics_frames()
	shown.show_at(tick, 0.0)
	shown.show_at(tick + 1, 0.5)
	counter.count = 0
	shown.show_at(tick + 1, 0.5)
	shown.restore()
	shown.show_at(tick + 2, 0.25)
	t.check(counter.count == 0 and not shown._swapped, "a body standing still is never re-placed (%d)" % counter.count)
	body.global_position = Vector3(1.0, 0.0, 0.0)
	shown.show_at(tick + 3, 0.5)
	t.check(shown._swapped and body.global_position.is_equal_approx(Vector3(0.5, 0.0, 0.0)),
			"a moving one is shown between its ticks (%s)" % body.global_position)
	shown.restore()
	t.check(body.global_position.is_equal_approx(Vector3(1.0, 0.0, 0.0)), "and put back where the simulation left it")
	var actor := Actor.new()
	t.add_child(actor)
	var motion := ShownMotion.new()
	actor.add_child(motion)
	var skin := FarSkin.new()
	skin.name = "Skin"
	actor.add_child(skin)
	await t.frames(2)
	tick = Engine.get_physics_frames()
	motion.show_at(tick, 0.0)
	actor.global_position = Vector3(0.0, 0.0, 2.0)
	motion.show_at(tick + 1, 0.5)
	t.check(not motion._swapped and actor.global_position.is_equal_approx(Vector3(0.0, 0.0, 2.0)),
			"a body drawn as a far copy is shown where it stands")
	actor.queue_free()
	body.queue_free()
	await t.frames(2)


## Counts the times its parent's place is set.
class Counter extends Node3D:
	var count := 0

	func _ready() -> void:
		set_notify_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			count += 1


## Stands in for a skin drawn as a far copy (`ActorSkin.far`).
class FarSkin extends Node3D:
	var far := true
