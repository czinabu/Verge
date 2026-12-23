extends RefCounted
## Modelled clothes: outfits with a shape of their own (folds, pockets,
## hems, a boot's sole) in place of a style drawn on the suit. Each part is
## one mesh, made offline on the game's own bodies by `tools/clothes`, and
## takes the place of the body part under it (`Human.SLOT_NODES`), so what
## is hidden is never drawn and a part stays one surface, one draw. What
## shows of the body (the hands, the shirt at the neck) is in the mesh.
##
## They follow the same skeleton and weights as the body, and `character
## .gdshader` (`modelled`) colours them by what each vertex is made of, from
## the same colours a drawn suit has, so dyes, trim, patterns and armor
## paints work on them. View only, the same in first and third person.
##
## Some parts have other fits: "framed" lies close to the body, for the
## armor plates that are fitted to it, and "strapped" lies flat over the
## back and shoulders, under a pack or a flight rig (`fit`).
##
## Load with `const Clothes := preload("res://core/visual/clothes.gd")`.

## Modelled outfit -> the builds it is made for. On any other build it is
## the drawn style in `Human.SUIT_STYLES`.
const MODELLED := {
	"Field": ["m", "f", "rm", "rf"], "Casual_Hoodie": ["m", "rm"], "Casual_2": ["m", "rm"], "Casual": ["f", "rf"],
	"Worker": ["f", "rf"], "Farmer": ["m", "rm"],
	"Swat": ["m", "rm"], "Soldier": ["f", "rf"], "Suit": ["m", "f", "rm", "rf"], "Punk": ["m", "f", "rm", "rf"],
	"Adventurer": ["m", "f", "rm", "rf"], "Medieval": ["f", "rf"], "Formal": ["f", "rf"],
	"Beach": ["m", "rm"], "King": ["m", "rm"], "Witch": ["f", "rf"], "Spacesuit": ["m", "rm"], "SciFi": ["f", "rf"],
}
## Slot -> the fits its mesh comes in besides the loose one.
const FITS := {"body": ["framed", "strapped"], "legs": ["framed"], "feet": ["framed"]}
const PARTS := {"body": "PartBody", "legs": "PartLegs", "feet": "PartFeet"}

## Off draws every outfit on the suit (to compare, in dev tools).
static var enabled := true
## Mesh path -> ArrayMesh, loaded once and shared by every body.
static var _loaded := {}


## Whether `outfit` is modelled for `build`.
static func has(outfit: String, build: String) -> bool:
	return enabled and build in MODELLED.get(outfit, [])


## Whether a look wears a modelled piece in `slot`: a crowd's stay drawn.
static func dresses(appearance: Dictionary, slot: String) -> bool:
	return not appearance.get("drawn", false) and has(appearance.get(slot, ""), appearance.get("build", ""))


static func mesh_path(outfit: String, build: String, part: String, fit_name := "") -> String:
	return "res://assets/characters/clothes/%s_%s_%s%s.res" % [outfit.to_lower(), build, part, "_" + fit_name if fit_name != "" else ""]


## Puts the look's modelled parts on a body just built (`Human.build`).
static func apply(skeleton: Skeleton3D, appearance: Dictionary) -> void:
	var build: String = appearance["build"]
	for slot: String in PARTS:
		var node := skeleton.find_child(PARTS[slot], false, false) as MeshInstance3D
		if node == null or not dresses(appearance, slot):
			continue
		var outfit: String = appearance[slot]
		var mesh := _mesh(outfit, build, slot, "", node.mesh.surface_get_material(0))
		if mesh == null:
			continue
		node.mesh = mesh
		node.set_meta("clothes", [outfit, build, slot])


## Whether a body part is wearing a modelled piece.
static func worn(node: Node) -> bool:
	return node.has_meta("clothes")


## Fits what is worn under an armor frame (`framed`) or a pack or flight rig
## (`strapped`). Cheap when nothing changes.
static func fit(skeleton: Skeleton3D, framed: bool, strapped: bool) -> void:
	for slot: String in PARTS:
		var node := skeleton.find_child(PARTS[slot], false, false) as MeshInstance3D
		if node == null or not worn(node):
			continue
		var fits: Array = FITS[slot]
		var wanted := "framed" if framed and "framed" in fits else ("strapped" if strapped and "strapped" in fits else "")
		var piece: Array = node.get_meta("clothes")
		var mesh := _mesh(piece[0], piece[1], slot, wanted, node.mesh.surface_get_material(0))
		if mesh != null and node.mesh != mesh:
			# Its material stays: every fit is one surface.
			node.mesh = mesh


static func _mesh(outfit: String, build: String, slot: String, fit_name: String, material: Material) -> ArrayMesh:
	var path := mesh_path(outfit, build, PARTS[slot], fit_name)
	if not _loaded.has(path):
		var mesh := load(path) as ArrayMesh if ResourceLoader.exists(path) else null
		if mesh != null:
			mesh.surface_set_material(0, material)
		_loaded[path] = mesh
	return _loaded[path]
