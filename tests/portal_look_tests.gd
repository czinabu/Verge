extends RefCounted
## A watch portal's look ("Open Window", `PortalOpening`): each destination
## has its own colour and a picture of itself inside, red means only "not
## your squad", the opening runs up and then parts, and where nothing is
## drawn the plain ring stands. The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Watch portal look")
	var places := Portal.from_base()
	places.append(Portal.HOME)
	var seen: Array[Color] = []
	for id in places:
		var color := Portal.color_of(id)
		var world := Portal.world_of(id)
		var view := Portal.HOME_VIEW if id == Portal.HOME else world.portal_view
		# A new world may have none yet: its portal then shows only its light.
		t.check(view == "" or ResourceLoader.exists(view), "a portal to %s has the picture it names (%s)" % [id, view])
		t.check(color.s < 0.05 or color.h > 0.03 and color.h < 0.97 or color.s < 0.7, "and is never the red of a barred one")
		var apart := true
		for other in seen:
			if Vector3(color.r - other.r, color.g - other.g, color.b - other.b).length() < 0.12:
				apart = false
		t.check(apart, "and a colour no other place has (%s)" % color.to_html(false))
		seen.append(color)

	var plain := Portal.new()
	plain.destination = Portal.HOME
	t.add_child(plain)
	t.check(plain._opening == null and plain._ring.visible, "with no art (a server) it is only the plain ring")
	plain.queue_free()

	var was: bool = Look.enabled
	Look.enabled = true
	var ring := Portal.new()
	ring.destination = Portal.HOME
	t.add_child(ring)
	var look: Node3D = ring._opening
	t.check(look != null and not ring._ring.visible and not ring._veil.visible, "drawn, the opening stands in for the ring and its disc")
	var half := func() -> Vector2: return look._mat.get_shader_parameter("half_size")
	ring.tick(ring.unfold_time * 0.4)
	var slit: Vector2 = half.call()
	ring.tick(ring.unfold_time * 0.6)
	var open: Vector2 = half.call()
	t.check(slit.x < open.x * 0.2 and slit.y > open.y * 0.8, "it runs up as a slit first (%s) and then parts (%s)" % [slit, open])
	t.check((open * 2.0).is_equal_approx(ring.opening) and open.x * 2.0 <= ring.inside.x * 2.0,
			"to the size you go through, no wider than what counts as walking in")
	# Another thread reads it off the disk, so it is waited for by the clock:
	# at --fixed-fps 300 frames can go by before a cold disk answers.
	var waited := 0
	var give_up := Time.get_ticks_msec() + 20000
	while look._view_shown < 1.0 and Time.get_ticks_msec() < give_up:
		OS.delay_msec(1)
		await t.frames(1)
		waited += 1
	t.check(look._view_shown >= 1.0 and look._mat.get_shader_parameter("view") != null, "and its picture comes in off the main thread (%d frames)" % waited)
	t.check(not look.is_processing(), "after which it costs no script time of its own")
	ring.tick(ring.time_left())
	t.check(not look.visible, "folded away, nothing of it is left")
	ring.queue_free()

	var barred := Portal.new()
	barred.destination = Portal.HOME
	barred.usable = false
	t.add_child(barred)
	var mat: ShaderMaterial = barred._opening._mat
	t.check(mat.get_shader_parameter("tint") == Portal.BARRED_COLOR and float(mat.get_shader_parameter("gain")) < 0.5,
			"another squad's portal is red, its place dimmed")
	barred.queue_free()
	Look.enabled = was
	await t.frames(2)
