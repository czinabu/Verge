extends RefCounted
## The phone's pop-up hologram (`Phone.NoticeHolo`, Caleb's "come in more
## immersively, lose the border on the left"): no card or edge bar, it
## arrives as a line that draws out, a plane that unfolds and words that
## decode in, folds away as it goes, and stands clear of the crosshair in
## third person. The test runner finds this file by itself and calls `run(t)`.

const PhoneScript := preload("res://core/phone/phone.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const LINE := "Legion Exo Trooper killed Talon"
## A stand-in body: just the eyes and aim the hologram asks for.
const BODY := """
extends Node3D
func get_eye_position() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)
func get_aim_dir() -> Vector3:
	return Vector3(0, 0, -1)
"""


static func run(t: Node) -> void:
	GameSettings.persist = false
	var phone: CanvasLayer = PhoneScript.new()
	t.add_child(phone)
	await t.frames(1)
	_no_edge_bar(t, phone)
	await _arrives_and_leaves(t, phone)
	phone.queue_free()
	await t.frames(1)


static func _no_edge_bar(t: Node, phone: CanvasLayer) -> void:
	var box := phone._notice_panel.get_theme_stylebox("panel") as StyleBoxFlat
	t.check(box != null and box.border_width_left == box.border_width_right,
			"the phone's banner has no accent bar down its left side")
	var holo: Node3D = phone.notice_holo
	var quads := 0
	for child in holo.get_children():
		if child is MeshInstance3D:
			quads += 1
	t.check(holo.get_node_or_null("Haze") != null and holo.get_node_or_null("Rule") != null and quads == 2,
			"the hologram is a soft haze and a line of light, no card and no edge bar")


static func _arrives_and_leaves(t: Node, phone: CanvasLayer) -> void:
	var holo: Node3D = phone.notice_holo
	var script := GDScript.new()
	script.source_code = BODY
	script.reload()
	var body := Node3D.new()
	body.set_script(script)
	t.add_child(body)
	var cam := Camera3D.new()
	t.add_child(cam)
	holo.visible = true
	# Third person: the camera a few metres behind and over the head.
	cam.global_position = Vector3(0.6, 2.4, 3.0)
	cam.look_at(Vector3(0.6, 1.9, -10.0))
	holo.show_text(LINE, 1.0, body, cam)
	t.check(holo.reach < 0.05 and holo.open < 0.05 and not holo._label.visible,
			"a new pop-up starts as a point of light, no words yet")
	holo._age = holo.draw_time
	holo.show_text(LINE, 1.0, body, cam)
	t.check(holo.reach > 0.95 and holo.open < 0.9, "the line draws out before the words' plane is up")
	holo._age = holo.draw_time * 0.6 + holo.open_time * 0.5 + 8.0 / holo.type_rate
	holo.show_text(LINE, 1.0, body, cam)
	var partial: String = holo.shown_words()
	t.check(partial.begins_with("Legion E") and partial != LINE and partial.length() < LINE.length(),
			"the words decode in left to right (%s)" % partial)
	holo._age = 5.0
	holo.show_text(LINE, 1.0, body, cam)
	t.check(holo.open > 0.99 and holo.reach > 0.99 and holo.shown_words() == LINE and not holo.arriving(),
			"once arrived the words stand whole")
	var at := cam.unproject_position(holo.global_position)
	var middle := cam.get_viewport().get_visible_rect().size * 0.5
	t.check(at.y < middle.y - middle.y * 0.3,
			"third person it stands well above the crosshair, not on it (%s vs %s)" % [at, middle])
	holo.show_text(LINE, 0.5, body, cam)
	t.check(holo.open < 0.5 and holo.reach > 0.99, "leaving, the words fold down onto the line first")
	holo.show_text(LINE, 0.1, body, cam)
	t.check(holo.open <= 0.0 and holo.reach < 0.5, "then the line draws in")
	holo.visible = false
	body.queue_free()
	cam.queue_free()
