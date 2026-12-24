extends RefCounted
## The comfort settings (Settings, View, COMFORT; docs/systems/
## ui-phone-watch.md "Comfort settings"): text size, high contrast, hologram
## opacity, colour-blind colours and the portal flash. As they come, nothing
## looks any different.

const GameSettings := preload("res://core/settings/game_settings.gd")
const CrosshairScript := preload("res://core/ui/crosshair.gd")
const PortalVeil := preload("res://core/visual/portal_veil.gd")
const GateLook := preload("res://core/visual/gate_look.gd")
const KEYS := ["text_size", "high_contrast", "holo_opacity", "color_vision", "portal_flash"]
## What a colour looks like with one kind of cone missing (Machado, Oliveira
## and Fernandes 2009, full severity), linear RGB, a row each.
const SIGHT := {
	"no red": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
	"no green": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.01182, 0.04294, 0.968881)],
	"no blue": [Vector3(1.255528, -0.076749, -0.178779), Vector3(-0.078411, 0.930809, 0.147602), Vector3(0.004733, 0.691367, 0.3039)],
}
const CYAN := Color(0.35, 0.9, 1.0)


static func run(t: Node) -> void:
	print("Comfort settings")
	var persisted := GameSettings.persist
	GameSettings.persist = false
	var before := {}
	for key: String in KEYS:
		before[key] = GameSettings.value_of(key)
		GameSettings.set_value(key, GameSettings.row_of(key)["default"])
	_as_made(t)
	_text(t)
	_card(t)
	_contrast(t)
	_colors(t)
	_portals(t)
	for key: String in KEYS:
		GameSettings.set_value(key, before[key])
	GameSettings.persist = persisted


static func _as_made(t: Node) -> void:
	var rows := GameSettings.rows_in("view").filter(func(row: Dictionary) -> bool: return row.get("section", "") == "COMFORT")
	t.check(rows.map(func(row: Dictionary) -> String: return row["key"]) == KEYS, "the View tab has the five comfort settings")
	var same := true
	for color: Color in [VisorHud.TAG_INK, VisorHud.HOT_INK, VisorHud.SQUAD_INK, CYAN]:
		same = same and GameSettings.seen(color) == color
	t.check(same and GameSettings.text_share() == 1.0 and is_equal_approx(GameSettings.glass(0.8), 0.8)
			and GameSettings.portal_flash == 1.0, "as they come, colours, words, holograms and portals are as made")


static func _text(t: Node) -> void:
	var glass := VisorHud.new()
	t.add_child(glass)
	var view: Vector2 = t.get_viewport().get_visible_rect().size
	var was := glass.scale.x
	GameSettings.set_value("text_size", 3)
	glass._process(0.0)
	t.check(is_equal_approx(glass.scale.x, was * 1.45) and (glass.size * glass.scale).is_equal_approx(view),
			"a bigger text size grows the visor's glass at once, still filling the view (%.2f)" % glass.scale.x)
	glass.free()
	var label := Label.new()
	t.add_child(label)
	Hud.fit_words(label, 18, 300.0)
	t.check(label.get_theme_font_size("font_size") == 26 and is_equal_approx(label.offset_left, -label.offset_right),
			"the prompt grows too, still in the middle")
	GameSettings.set_value("text_size", 0)
	Hud.fit_words(label, 18, 300.0)
	t.check(label.get_theme_font_size("font_size") == 18, "and goes back")
	label.free()


## The watch's card from the eyes, at every text size, closed and with the
## map grown on it: whole in the view and no nearer the crosshair.
static func _card(t: Node) -> void:
	var wrist := Hud.Wrist.new()
	var cam := Camera3D.new()
	t.add_child(cam)
	cam.fov = 80.0
	var tall := 2.0 * 0.4 * tan(deg_to_rad(cam.fov) * 0.5)
	var right := INF
	var fits := true
	var last := 0.0
	for pick in GameSettings.TEXT_SIZES.size():
		GameSettings.set_value("text_size", pick)
		for grown: float in [1.0, wrist.map_grow]:
			wrist._grow = grown
			var place := wrist.fp_place(cam, 0.4)
			var at := cam.global_transform.affine_inverse() * (place[0] as Vector3)
			var half := wrist.face_size * float(place[1]) * 0.5
			fits = fits and at.y + half.y < tall * 0.5 and at.x - half.x > -tall * 0.5 * 16.0 / 9.0
			if grown == 1.0:
				fits = fits and half.y > last
				last = half.y
				if pick == 0:
					right = at.x + half.x
				fits = fits and at.x + half.x <= right + 0.001
	t.check(fits, "the watch's card grows with the text, whole in the view and no nearer the crosshair")
	GameSettings.set_value("text_size", 0)
	cam.free()
	wrist.free()


static func _contrast(t: Node) -> void:
	var plain := Hud.word_ink(Color(0.35, 0.9, 1.0, 0.6), 0.3)
	var clear := GameSettings.glass(0.7)
	GameSettings.set_value("holo_opacity", 0.4)
	t.check(GameSettings.glass(0.7) < clear * 0.65, "a lower hologram opacity lets the world through")
	GameSettings.set_value("holo_opacity", 1.0)
	t.check(is_equal_approx(GameSettings.glass(0.7), 1.0) and is_equal_approx(GameSettings.glass(0.35), 1.0),
			"at full opacity the glass is solid")
	GameSettings.set_value("holo_opacity", 0.4)
	GameSettings.set_value("high_contrast", true)
	var strong := Hud.word_ink(Color(0.35, 0.9, 1.0, 0.6), 0.3)
	t.check(strong.get_luminance() > plain.get_luminance() and strong.a > plain.a and GameSettings.glass(0.7) > 0.9,
			"high contrast letters words paler and more solid, on dark glass whatever the opacity")
	GameSettings.set_value("high_contrast", false)
	GameSettings.set_value("holo_opacity", GameSettings.HOLO_OPACITY)


static func _colors(t: Node) -> void:
	for sight: String in SIGHT:
		GameSettings.set_value("color_vision", 0)
		var plain := _nearest(sight)
		GameSettings.set_value("color_vision", 2 if sight == "no blue" else 1)
		var picked := _nearest(sight)
		t.check(picked > plain * 1.3 and picked > 20.0,
				"seen with %s cones, danger, warning, squad and the systems' cyan stay apart (%.0f, was %.0f)" % [
				sight, picked, plain])
	GameSettings.set_value("color_vision", 1)
	t.check(CrosshairScript.colors_now() == CrosshairScript.PALETTES[1], "the crosshair takes its colour-blind palette along")
	t.check(is_equal_approx(GameSettings.seen(Color(VisorHud.TAG_INK, 0.4)).a, 0.4) and GameSettings.seen(CYAN) == CYAN
			and GameSettings.seen(Color.WHITE) == Color.WHITE, "a mark keeps how solid it was, and other colours are left alone")
	GameSettings.set_value("color_vision", 0)


## How far apart (CIE Lab) the two most alike of the marks' colours are.
static func _nearest(sight: String) -> float:
	var labs: Array[Vector3] = []
	for color: Color in [CYAN, VisorHud.SQUAD_INK, VisorHud.HOT_INK, VisorHud.TAG_INK]:
		labs.append(_lab(GameSettings.seen(color), SIGHT[sight]))
	var out := INF
	for i in labs.size():
		for j in i:
			out = minf(out, labs[i].distance_to(labs[j]))
	return out


static func _lab(color: Color, sight: Array) -> Vector3:
	var lit := color.srgb_to_linear()
	var rgb := Vector3(lit.r, lit.g, lit.b)
	rgb = Vector3(rgb.dot(sight[0]), rgb.dot(sight[1]), rgb.dot(sight[2])).clamp(Vector3.ZERO, Vector3.ONE)
	var x := _bent(rgb.dot(Vector3(0.4124, 0.3576, 0.1805)) / 0.9505)
	var y := _bent(rgb.dot(Vector3(0.2126, 0.7152, 0.0722)))
	var z := _bent(rgb.dot(Vector3(0.0193, 0.1192, 0.9505)) / 1.089)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))


static func _bent(v: float) -> float:
	return pow(v, 1.0 / 3.0) if v > 0.008856 else 7.787 * v + 16.0 / 116.0


static func _portals(t: Node) -> void:
	GameSettings.set_value("portal_flash", 0.2)
	var lane := PlaceholderTexture2D.new()
	var way: Node3D = PortalVeil.new()
	way.setup(PortalVeil.IN, Vector3.ZERO, lane, Color.WHITE, 0.3)
	var surface: Node3D = PortalVeil.new()
	surface.setup_through(Transform3D.IDENTITY, Vector2(2, 2), true, lane, Color.WHITE, 0.3)
	var between := GateLook.transit(lane)
	var soft := true
	for mat: ShaderMaterial in [way._mat, surface._mat, between]:
		soft = soft and is_equal_approx(float(mat.get_shader_parameter("flash")), 0.2)
	t.check(soft, "the way in, the surface and the view between places are softened alike, so the hand-over is still no cut")
	GameSettings.set_value("portal_flash", 1.0)
	GateLook.aim_transit(between, null)
	t.check(is_equal_approx(float(between.get_shader_parameter("flash")), 1.0), "a change takes with the next trip")
	way.free()
	surface.free()
