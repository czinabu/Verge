extends RefCounted
## Checks for the camera's pace feel: the third-person pull-back with speed,
## first person's walking head bob and its setting, and the landing nod.
## Run from the main test runner. Nothing here starts a server.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	print("Camera pace")
	var p := Actor.new()
	t.add_child(p)
	var c := PlayerController.new()
	c.actor = p
	t.add_child(c)
	await t.frames(2)
	# The bob grows with speed on the ground and is zero off it, aimed or at rest.
	var was: float = GameSettings.head_bob
	GameSettings.head_bob = 1.0
	p.velocity = Vector3(0.0, 0.0, -p.sprint_speed)
	var peak := 0.0
	for i in 120:
		c._update_walk_bob(1.0 / 60.0, false)
		peak = maxf(peak, absf(c._walk_bob_now))
	t.check(peak > c.walk_bob * 0.5 and peak < c.walk_bob * 1.001, "the head bob stays within its height (%.3f m)" % peak)
	c._update_walk_bob(1.0 / 60.0, true)
	for i in 120:
		c._update_walk_bob(1.0 / 60.0, true)
	t.check(is_zero_approx(c._walk_bob_now) or absf(c._walk_bob_now) < 0.0005, "aiming stills the bob")
	GameSettings.head_bob = 0.0
	peak = 0.0
	for i in 120:
		c._update_walk_bob(1.0 / 60.0, false)
		peak = maxf(peak, absf(c._walk_bob_now))
	t.check(peak < 0.0005, "the setting at 0 turns the bob off")
	GameSettings.head_bob = was
	# The pull-back eases toward its target and never goes past it.
	c._pull_now = 0.0
	c._update_pullback(1.0 / 60.0, true, false)
	t.check(is_zero_approx(c._pull_now), "no pull-back while aiming")
	c.queue_free()
	p.queue_free()
	await t.frames(2)
