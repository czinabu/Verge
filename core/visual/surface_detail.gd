class_name SurfaceDetail
extends RefCounted
## What floors and walls pick up from being used, and what a room's metal
## has to reflect. View only: nothing here collides or is built headless.
##
## `stain` lays one stain (`STAINS`) on a floor or a wall as a Decal, which
## bends over whatever is under it and costs no draw call. `reflect_room`
## gives a room its own reflections, captured once from its shell, so metal
## indoors no longer reflects the sky through the roof or plain black.
##
## Both work only on what `mark` has put on `PLACE_LAYER`: the place itself,
## never a body, a vehicle or anything carried. So nobody walks through a
## floor's oil with it painted on their boots, and nobody who was standing
## in a room when it was captured haunts its metal.

const GameSettings := preload("res://core/settings/game_settings.gd")

## The render layer a place's own surfaces are also on (`mark`).
## `Mirror` uses 16 to 18.
const PLACE_LAYER := 19
const PLACE_BIT := 1 << (PLACE_LAYER - 1)

const DIR := "res://assets/textures/stains/"
## Each stain's picture (`tools/stains`), its gloss picture if it has one,
## and how deep into an uneven surface it reaches (metres).
const STAINS := {
	"scorch": {"tex": "scorch", "deep": 1.2},
	"oil": {"tex": "oil", "orm": "oil_orm", "deep": 0.6},
	"skid": {"tex": "skid", "deep": 0.6},
	"rust": {"tex": "rust", "deep": 1.2},
	"soot": {"tex": "soot", "deep": 1.2},
}
## Stains fade out from this many times their longer side, over half as far
## again: a small one is gone long before it would be a speck.
const STAIN_FADE := 14.0

## The groups the graphics settings switch (`fit`).
const STAIN_GROUP := "surface_stains"
const ROOM_GROUP := "room_reflections"


## Puts every surface under `root` on `PLACE_LAYER` too, and every lamp: a
## room's capture sees only the lights on its layer. The sun is left out,
## since a capture draws no shadows and it would shine through the roof.
## Call it once a
## place is dressed: merging pieces only takes those on plain layers.
static func mark(root: Node) -> void:
	if not Look.enabled or root == null:
		return
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var node: Node = todo.pop_back()
		if node is Actor or node is Viewport:
			continue
		if node is GeometryInstance3D or node is OmniLight3D or node is SpotLight3D:
			(node as VisualInstance3D).layers |= PLACE_BIT
		todo.append_array(node.get_children())


## A `kind` of stain (`STAINS`) on `parent` at `at`, its middle on a surface
## facing `normal`, `size` metres across and along. On a wall its top is up;
## on a floor it is turned by `turn` radians. `strength` is how much of it
## shows. Null when headless.
static func stain(parent: Node3D, kind: String, at: Vector3, normal: Vector3, size: Vector2, turn := 0.0,
		strength := 1.0) -> Decal:
	if not Look.enabled:
		return null
	var def: Dictionary = STAINS[kind]
	var decal := Decal.new()
	decal.name = "Stain_" + kind
	decal.texture_albedo = load(DIR + str(def["tex"]) + ".png")
	if def.has("orm"):
		decal.texture_orm = load(DIR + str(def["orm"]) + ".png")
	decal.size = Vector3(size.x, float(def["deep"]), size.y)
	decal.modulate = Color(1, 1, 1, strength)
	decal.cull_mask = PLACE_BIT
	# Only faces turned the stain's way, so none smears down a ledge's side.
	decal.normal_fade = 0.4
	decal.upper_fade = 0.4
	decal.lower_fade = 0.4
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = STAIN_FADE * maxf(size.x, size.y)
	decal.distance_fade_length = decal.distance_fade_begin * 0.5
	decal.transform = Transform3D(facing(normal, turn), at)
	decal.visible = GameSettings.surface_detail
	decal.add_to_group(STAIN_GROUP)
	parent.add_child(decal)
	return decal


## The turn of a stain on a surface facing `normal`: its picture's face out
## along the normal, its foot down the wall (or, on a floor, along +Z).
static func facing(normal: Vector3, turn := 0.0) -> Basis:
	var up := normal.normalized()
	var down := Vector3.DOWN if absf(up.y) < 0.7 else Vector3.BACK
	var foot := (down - up * down.dot(up)).normalized()
	return Basis(up.cross(foot), up, foot).rotated(up, turn)


## Reflections for a room: a box `size` big whose middle is `at` in
## `parent`'s space, holding what its walls, floor and lamps look like from
## `from` (its middle by default). Captured once, a face a frame, when the
## room is first seen. Only what is on `PLACE_LAYER` is captured. The room's
## ambient light stays as it is. Null when headless.
static func reflect_room(parent: Node3D, at: Transform3D, size: Vector3, strength := 1.0,
		from := Vector3.ZERO) -> ReflectionProbe:
	if not Look.enabled:
		return null
	var probe := ReflectionProbe.new()
	probe.name = "RoomReflections"
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.size = size
	probe.origin_offset = from
	probe.box_projection = true
	# Not `interior`: that drops the ambient light from the capture, and a room
	# is mostly lit by it.
	probe.enable_shadows = false
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.cull_mask = PLACE_BIT
	probe.intensity = strength
	probe.max_distance = size.length()
	probe.transform = at
	probe.visible = GameSettings.bounce_light
	probe.add_to_group(ROOM_GROUP)
	parent.add_child(probe)
	return probe


## Fits what stands to the graphics settings: stains and the open ground's
## finer reading of its scans go with the fine surface detail, rooms' reflections with the bounce light
## (`GameSettings.apply_graphics`).
static func fit(tree: SceneTree) -> void:
	Planet.fit_detail(GameSettings.surface_detail)
	for node: Node in tree.get_nodes_in_group(STAIN_GROUP):
		(node as Node3D).visible = GameSettings.surface_detail
	for node: Node in tree.get_nodes_in_group(ROOM_GROUP):
		(node as Node3D).visible = GameSettings.bounce_light
