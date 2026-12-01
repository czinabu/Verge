extends RefCounted
## Frame costs cut after profiling (`tools/profile/profile.gd`): the watch's
## card is not redrawn while it is folded away with the watch down, and a
## race track's hinted lookup (`RaceTrack.locate`, every machine every
## tick) still finds the same sample as a full search. `-- --groups frame_cost`.


static func run(t: Node) -> void:
	print("Frame costs: the folded watch card and the race track lookup")
	await _folded_card(t)
	_track_lookup(t)


static func _folded_card(t: Node) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	t.add_child(viewport)
	var card := Hud.Wrist.Card.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(card)
	var drawn := {"count": 0}
	card.draw.connect(func() -> void: drawn.count += 1)
	card.shown = false
	await t.frames(3)
	drawn.count = 0
	await t.frames(5)
	t.check(drawn.count == 0, "the watch card is not redrawn while folded away (%d draws in 5 frames)" % drawn.count)
	card.shown = true
	await t.frames(5)
	t.check(drawn.count >= 4, "and is redrawn every frame once shown (%d draws in 5 frames)" % drawn.count)
	viewport.queue_free()


static func _track_lookup(t: Node) -> void:
	var control: Array[Vector3] = []
	for i in 24:
		var a := TAU * i / 24.0
		control.append(Vector3(cos(a) * 300.0, sin(a * 3.0) * 6.0, sin(a) * 180.0))
	var track := RaceTrack.build("test", "Test", control, 14.0, [control[6], control[12], control[18]] as Array[Vector3], control[0])
	var n := track.points.size()
	var same := true
	var hint := -1
	# A machine driving round, a little off the line, using its last sample
	# as the hint as the race does.
	for step in n * 2:
		var i := step % n
		var pos := track.points[i] + Vector3(2.5, 0.5, -1.5)
		hint = track.locate(pos, hint)
		var full := track.locate(pos)
		same = same and track.offset(pos, hint) <= track.offset(pos, full) + 0.01
	t.check(n > 50 and same, "a hinted track lookup finds the nearest sample all the way round (%d samples)" % n)
