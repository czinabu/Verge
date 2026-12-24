extends CanvasLayer
## What you see over your home base: a crosshair, the prompt for whatever you
## are looking at, the odd notice, and the holographic watch on your wrist
## (`wrist`, raised with X as in a raid; its card says what each icon holds
## for the next deploy, `Hud.base_watch_slots`), and a worn helmet's glass
## (`visor`, the same `VisorHud` as out in a world, set up with
## `setup_base`). Everything else is in the room: a plate over each
## doorway names its room, and the gear you look at gets a tag in the world
## saying what it is (`tag`), beside it and never over it.
##
## Load with `preload("res://core/ui/base_hud.gd")`.

const GameSettings := preload("res://core/settings/game_settings.gd")
const BaseLayout := preload("res://core/base/base_layout.gd")
const CrosshairScript := preload("res://core/ui/crosshair.gd")
var base: HomeBase
## Whose keys move the player; found under the base when not given.
var controller: PlayerController
## The watch, as in a raid (`Hud.Wrist`).
var wrist: Hud.Wrist
## The worn helmet's glass, as in a raid: a helmet shows its display
## wherever it is worn.
var visor: VisorHud
## The contracts held, for the watch's contract icon (set by `main.gd`).
var contracts: Array[Dictionary] = []
## The new player's tour objective, a small line on the watch card (set by
## `main.gd`, "" for none).
var objective := ""
## What to press for a tour step with nothing to walk to (`Onboarding.hint`),
## on the line under the crosshair while nothing else is offered there.
var tour_hint := ""

## What the gear you look at is, its rarity, worth and description, on a
## card beside it (`_place_tag`).
var tag: Label3D
## How far off the card is drawn at its built size: nearer or further it is
## scaled, so its words are always as large on the screen.
var tag_distance := 2.4
## The gap between an item and its card, as a share of the distance to it.
var tag_gap := 0.05
## Which side of the item the card is on: 1 its right, -1 its left, 0 over it.
var _tag_side := 1
var _tag_of: HomeBase.Display

## The line under the crosshair (a reload, the tour's hints), and what the
## thing you look at offers, standing on it.
var _prompt: Label
var world_prompt: WorldPrompt
## Going through a portal (`Main._plunge`): no prompt over the way in.
var passing := false
var _notice: Label
var _notice_left := 0.0
## The aiming mark in the middle of the screen (`core/ui/crosshair.gd`), as
## in a raid, so the range reads the same.
var crosshair: Control
## The held breath behind a swaying scope, as in the raid (`Hud.BreathGauge`).
var breath_gauge: Hud.BreathGauge


func setup(p_base: HomeBase, p_controller: PlayerController = null) -> void:
	base = p_base
	controller = p_controller


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	visor = VisorHud.new()
	visor.name = "Visor"
	visor.setup_base(base, controller)
	visor.hud = self
	root.add_child(visor)
	crosshair = CrosshairScript.new()
	crosshair.name = "Crosshair"
	root.add_child(crosshair)
	_place(crosshair, 0.5, 0.5, Vector2(-60, -60), Vector2(120, 120))
	breath_gauge = Hud.BreathGauge.new()
	breath_gauge.name = "BreathGauge"
	breath_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(breath_gauge)
	_place(breath_gauge, 0.5, 0.5, Vector2(-40, 22), Vector2(80, 14))
	_prompt = _label(root, "", 20, Color.WHITE)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_prompt, 0.5, 0.5, Vector2(-350, 40), Vector2(700, 30))
	tag = Label3D.new()
	tag.name = "GearTag"
	tag.modulate = Color(0.88, 0.86, 0.82)
	tag.font_size = 40
	tag.pixel_size = 0.0022
	tag.outline_size = 10
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.width = 540.0
	tag.no_depth_test = true
	# It stands beside the item, not over a projector of its own.
	tag.set_meta("holo_beam", false)
	# Whatever stands next to the item is behind it: dark enough to read over.
	tag.set_meta("holo_glass", 0.84)
	tag.set_meta("holo_margin", 2.2)
	tag.visible = false
	tag.top_level = true
	if base:
		base.add_child.call_deferred(tag)
	_notice = _label(root, "", 18, Color(1.0, 0.8, 0.4))
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_notice, 0.5, 1.0, Vector2(-420, -150), Vector2(840, 110))
	world_prompt = WorldPrompt.new()
	add_child(world_prompt)
	wrist = Hud.Wrist.new()
	wrist.name = "Wrist"
	add_child(wrist)


## Shows a short message, such as why a server refused a change.
func show_notice(text: String, seconds := 4.0) -> void:
	if _notice:
		_notice.text = text
		_notice_left = seconds


## The two lines shown for what the player is looking at.
func describe(target: Interactable) -> Array[String]:
	if target == null:
		return ["", ""]
	var display := target as HomeBase.Display
	if display == null:
		return [target.get_prompt(), ""]
	var id := display.item_id
	return [display.get_prompt(), "%s  ·  %s  ·  Worth\u00a0%d\n%s" % [
			BaseLayout.type_name(id), ItemDB.rarity_name(id), ItemDB.item_value(id), ItemDB.item_description(id)]]


func _process(delta: float) -> void:
	if base == null or not is_instance_valid(base) or base.player == null:
		return
	# On a vehicle, F gets you off, so nothing else is offered (as in `Hud`).
	var target := base.player.find_interactable() if base.player.vehicle == null else null
	var lines := describe(target)
	if passing:
		lines = ["", ""]
	Hud.fit_words(_prompt, 20, 350.0, 4)
	Hud.fit_words(_notice, 18, 420.0, 4)
	world_prompt.offer(target, lines[0])
	_prompt.text = "" if passing else Hud.reload_prompt(base.player)
	if _prompt.text == "" and target == null and not passing and not (controller != null and controller.wrist_raised):
		_prompt.text = tour_hint
	_show_tag(target as HomeBase.Display, lines[1])
	_update_wrist(delta)
	if crosshair:
		crosshair.set("actor", base.player)
		crosshair.set("controller", controller)
	if breath_gauge:
		breath_gauge.controller = controller
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			_notice.text = ""


## Raises and fills the watch, as the raid's HUD does.
func _update_wrist(delta: float) -> void:
	# The watch rides on the player, so suiting up (a new actor in place of
	# the old, freed with everything on it) takes it away: put on a new one.
	if wrist == null or not is_instance_valid(wrist) or wrist.is_queued_for_deletion():
		wrist = Hud.Wrist.new()
		wrist.name = "Wrist"
		add_child(wrist)
	if controller == null or not is_instance_valid(controller) or controller.actor != base.player:
		# The one whose keys drive the player now (`main.gd` hands its own on
		# to a suited-up player; elsewhere, look under the base).
		controller = null
		for child in base.get_children():
			if child is PlayerController and not child.is_queued_for_deletion() and child.actor == base.player:
				controller = child
	if visor != null:
		visor.controller = controller
	var p := base.player
	wrist.raised = controller != null and controller.wrist_raised
	wrist.mount(p, controller, visible, delta)
	if visor != null:
		visor.leave_clear(wrist.covered(controller.camera if controller != null else null))
	var slots := Hud.base_watch_slots("Home base" if base.owner_name == "" else "%s's base" % base.owner_name, base.loadout,
			contracts, controller.portal_pick if controller != null else 0, objective, controller.mission_pick if controller != null else 0,
			controller != null and controller.watch_open == "contract")
	if controller != null:
		controller.missions = Hud.mission_entries(contracts, objective)
	var focus := Hud.default_focus(slots)
	if controller != null:
		if controller.watch_focus_moved:
			focus = clampi(controller.watch_focus, 0, slots.size() - 1)
		else:
			controller.watch_focus = focus
	# The Summon tab is live at home: every weapon and vehicle you own.
	var toys := base.watch_vehicles()
	var weapons: Array[Dictionary] = controller.watch_weapons() if controller != null else ([] as Array[Dictionary])
	var weapon_pick := clampi(controller.weapon_pick if controller != null else 0, 0, maxi(weapons.size() - 1, 0))
	var toy_pick := clampi(controller.watch_index if controller != null else 0, 0, maxi(toys.size() - 1, 0))
	slots[Hud.Wrist.SLOTS.find("weapon")] = Hud.base_weapon_slot(p, weapons, weapon_pick)
	slots[Hud.Wrist.SLOTS.find("vehicle")] = Hud.base_vehicle_slot(toys, toy_pick, controller != null and controller.pack_target() != null)
	Hud.mark_open(slots, controller.watch_open if controller != null else "")
	wrist.objective = objective if GameSettings.is_tracked(GameSettings.TOUR_KEY) else ""
	wrist.tabs = wrist.raised and controller != null and controller.watch_tabs
	wrist.show_card(slots, focus, "", p.health.health / maxf(p.health.max_health, 1.0), [] as Array[float])
	var picking_toys := controller != null and controller.is_picking_toys()
	var picking_weapons := controller != null and controller.is_picking_weapons()
	wrist.show_toys(toys if picking_toys else ([] as Array[String]), toy_pick, true, delta)
	var weapon_ids: Array[String] = []
	if picking_weapons:
		for entry in weapons:
			weapon_ids.append(entry.id)
	wrist.show_weapons(weapon_ids, weapon_pick, true, delta)


## Opens the card beside the display you look at, or puts it away.
func _show_tag(display: HomeBase.Display, text: String) -> void:
	if tag == null or not is_instance_valid(tag) or not tag.is_inside_tree():
		return
	if base != null:
		# The lit corners round what you aim at, so you see what F will pick.
		base.focus(display if visible else null)
	if display == null or text == "" or not visible:
		tag.visible = false
		_tag_of = null
		return
	if tag.text != text:
		tag.text = text
		if Look.enabled:
			HoloText.fit_plate(tag)
	if _tag_of != display:
		_tag_of = display
		_tag_side = 1
	_place_tag(display)
	tag.visible = true


## Puts the card beside `display` as the camera sees it: on its right, on
## its left where that would run off the screen, else over it. It stays on
## the side it is on until it no longer fits there.
func _place_tag(display: HomeBase.Display) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		tag.global_position = display.to_global(Vector3(1.0, 0, 0))
		return
	# All of it at a distance of 1 m from the eye, x to the right, y up.
	var item := seen_box(camera, display)
	if not item.has_area():
		return
	var scale := 1.0 / tag_distance
	var card := (HoloText.words_size(tag) + Vector2(0.14, 0.08)) * scale
	var view := get_viewport().get_visible_rect().size
	var half := Vector2(0, tan(deg_to_rad(camera.fov * 0.5)))
	half.x = half.y * view.x / maxf(view.y, 1.0)
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		half = Vector2(half.y, half.y * view.y / maxf(view.x, 1.0))
	half *= 0.96
	var mid := item.get_center()
	var places := {
		1: Vector2(item.end.x + tag_gap + card.x * 0.5, mid.y),
		-1: Vector2(item.position.x - tag_gap - card.x * 0.5, mid.y),
		0: Vector2(mid.x, item.end.y + tag_gap + card.y * 0.5),
	}
	var room := half - card * 0.5
	var fits := func(side: int) -> bool:
		return absf(places[side].x) <= room.x and (side != 0 or absf(places[side].y) <= room.y)
	if not fits.call(_tag_side):
		for side: int in [1, -1, 0]:
			if fits.call(side):
				_tag_side = side
				break
	var at: Vector2 = places[_tag_side]
	at = Vector2(clampf(at.x, -maxf(room.x, 0.0), maxf(room.x, 0.0)), clampf(at.y, -maxf(room.y, 0.0), maxf(room.y, 0.0)))
	var away := maxf(-(camera.global_transform.affine_inverse() * display.global_position).z, 0.4)
	tag.global_position = camera.global_transform * (Vector3(at.x, at.y, -1.0) * away)
	tag.scale = Vector3.ONE * away * scale


## The box round `display`'s hit box as `camera` sees it, at 1 m from the
## eye (x to the right, y up). Empty with any of it behind the eye.
static func seen_box(camera: Camera3D, display: HomeBase.Display) -> Rect2:
	var size: Vector3 = display.get_meta("hit_box", Vector3.ONE)
	var middle: Vector3 = display.get_meta("hit_at", Vector3.ZERO)
	var to_eye := camera.global_transform.affine_inverse() * display.global_transform
	var out := Rect2()
	for i in 8:
		var corner := to_eye * (middle + size * (Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1) - Vector3.ONE * 0.5))
		if corner.z > -0.1:
			corner.z = -0.1
		var seen := Vector2(corner.x, corner.y) / -corner.z
		out = Rect2(seen, Vector2.ZERO) if i == 0 else out.expand(seen)
	return out


func _exit_tree() -> void:
	if tag != null and is_instance_valid(tag):
		tag.queue_free()
	if wrist != null and is_instance_valid(wrist):
		wrist.take_off()
		wrist.queue_free()


func _label(root: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 4)
	root.add_child(label)
	return label


func _place(node: Control, ax: float, ay: float, offset: Vector2, p_size: Vector2) -> void:
	node.anchor_left = ax
	node.anchor_right = ax
	node.anchor_top = ay
	node.anchor_bottom = ay
	node.offset_left = offset.x
	node.offset_top = offset.y
	node.offset_right = offset.x + p_size.x
	node.offset_bottom = offset.y + p_size.y


## Shows or hides the cross in the middle of the screen and the prompt
## under it, which would sit on your face in the phone's mirror (the
## wardrobe's "[F]" stayed over the glass).
func show_aim(on: bool) -> void:
	if crosshair:
		crosshair.visible = on
	if _prompt:
		_prompt.visible = on
	if world_prompt:
		world_prompt.shown = on
