extends RefCounted
## The interfaces stay readable (docs/systems/ui-phone-watch.md "Readable
## words"): the visor's words never go under their floor and grow with the
## screen, the watch's lists keep their columns apart, a shop row you cannot
## have yet still reads, the gates' names stand clear of their trim, and
## every prompt names the key the player has bound.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	print("Readable interfaces")
	_visor(t)
	_watch(t)
	_rows(t)
	_keys(t)
	await _gates(t)


## How far apart two colours are to the eye (WCAG's contrast ratio).
static func contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance() + 0.05
	var lb := b.srgb_to_linear().get_luminance() + 0.05
	return maxf(la, lb) / minf(la, lb)


static func _visor(t: Node) -> void:
	var glass := VisorHud.new()
	t.check(glass.text_floor >= 18, "the smallest words on the glass are 18 pixels at 1080p")
	t.check(is_equal_approx(glass.glass_scale(1080.0), 1.0) and is_equal_approx(glass.glass_scale(1440.0), 4.0 / 3.0)
			and is_equal_approx(glass.glass_scale(2160.0), 2.0) and is_equal_approx(glass.glass_scale(720.0), 1.0),
			"the glass grows with a taller screen and never shrinks in a small window")
	# In the tree it lays itself out in its own pixels and still covers the view.
	t.add_child(glass)
	var view: Vector2 = t.get_viewport().get_visible_rect().size
	glass.fit_height = view.y * 0.5
	glass._fit_glass()
	t.check(glass.scale.is_equal_approx(Vector2(2, 2)) and (glass.size * glass.scale).is_equal_approx(view),
			"on a screen twice as tall it is drawn twice as big and still covers the view (%s of %s)"
			% [glass.size * glass.scale, view])
	glass.free()
	var pale := Hud.word_ink(Color(0.35, 0.9, 1.0, 0.8), 0.6)
	t.check(contrast(pale, Color.BLACK) > contrast(Color(0.35, 0.9, 1.0), Color.BLACK) and pale.a > 0.8,
			"words are lettered paler and more solid than the lines around them")


static func _watch(t: Node) -> void:
	var font := ThemeDB.fallback_font
	var whole := "Ashfront Carbine"
	var room := font.get_string_size(whole, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	t.check(Hud.cut_to(font, whole, room + 1.0, 19) == whole, "a name that fits is left alone")
	var cut := Hud.cut_to(font, whole, room * 0.6, 19)
	t.check(cut.ends_with("...") and whole.begins_with(cut.trim_suffix("..."))
			and font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x <= room * 0.6,
			"a name too long for its column is cut with dots, never run into the next (%s)" % cut)
	var gun := Hud.pack_line("rifle_carbine").split("\t")
	var scrap := Hud.pack_line("scrap_metal").split("\t")
	t.check(gun.size() == 3 and gun[0] == ItemDB.item_name("rifle_carbine") and gun[1] == "Primary"
			and gun[2] == str(ItemDB.total_value(["rifle_carbine"])) and scrap.size() == 3 and scrap[1] == "",
			"a pack line is three columns: the item, where it goes and its worth (%s)" % [gun])


static func _rows(t: Node) -> void:
	var screen := Color(0.04, 0.045, 0.05)
	var worst := INF
	for tint: Color in ItemDB.RARITY_COLORS + [ConsoleList.Row.VALUE]:
		worst = minf(worst, contrast(ConsoleList.Row.dimmed(tint), screen))
	t.check(worst >= 4.5 and contrast(ConsoleList.Row.DETAIL_DIM, screen) >= 4.5,
			"a row you cannot have yet reads at 4.5 to 1 or better in every rarity (%.1f)" % worst)


static func _keys(t: Node) -> void:
	var persisted := GameSettings.persist
	GameSettings.persist = false
	t.check(Hud.with_keys("[F] Sit down") == "[F] Sit down", "as set up, a prompt says F")
	var other := InputEventKey.new()
	other.physical_keycode = KEY_F9
	GameSettings.rebind("interact", other)
	t.check(Hud.with_keys("[F] Sit down") == "[F9] Sit down" and RaceView.key() == "[F9]"
			and Hud.key_cap("interact") == "key:F9", "rebound, prompts name the new key (%s)" % Hud.with_keys("[F] Sit down"))
	GameSettings.reset_binding("interact")
	t.check(Hud.with_keys("[F] Sit down") == "[F] Sit down" and Hud.with_keys("Sealed") == "Sealed",
			"put back, they say F again, and words with no key are left alone")
	GameSettings.persist = persisted


static func _gates(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	await t.frames(2)
	var clear := true
	var seen := 0
	for world in Worlds.raid_worlds():
		for label: Label3D in raid.map.find_children("*", "Label3D", true, false):
			if label.text == world.display_name.to_upper() and label.position.y > 12.0:
				seen += 1
				# The lintel's own bar of trim stands 1.21 m out, the plate
				# over it to 1.25 m.
				clear = clear and label.position.z - raid.map.gate_bays()[0].at.z > 1.25
	t.check(seen >= 2 and clear, "every open gate's name stands in front of the plate over its trim (%d)" % seen)
	await t._end_raid(raid)
