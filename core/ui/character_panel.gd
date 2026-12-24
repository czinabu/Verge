extends VBoxContainer
## How your character looks: the choices the phone's Mirror app scrolls
## through (the base's Wardrobe is a mirror that opens it), each a row of
## options, and a line summing the look up. There is no flat customizer: you
## see the look on your own body, in the mirror or the dressing room. The
## choice is cosmetic only. It is kept in the local profile, and online it is
## sent to the server so others see it.

const Human := preload("res://core/visual/human.gd")
const Economy := preload("res://core/economy/economy.gd")

## The look changed. The hub's owner saves it and passes it on.
signal changed(appearance: Dictionary)

## What the mirror should show changed, but not the look that is kept:
## something was tried on or taken off. Nobody else is told.
signal tried
## A look was saved or removed. The hub's owner keeps the list.
signal saves_changed(looks: Array)

## The look the mirror shows: the one worn, plus whatever is being tried on
## (`worn` leaves that out). Always a valid appearance.
var appearance := {}
## Outfit ids (`Human.outfit_id`) this player owns on top of the starter
## clothes. Only starter and owned outfits are offered.
var owned: Array = []
## The saved looks (`Human.saved_looks`).
var saved: Array = []
## Rows "Surprise me" leaves as they are.
var locked: Array[String] = []
## Also offers the clothing the shops sell that this player does not own, to
## try on: seen in the mirror, never saved or sent.
var try_ons := false

## Slot -> the part worn under the one being tried on there.
var _under := {}
var _summary: Label

## Every choice, in the order the Mirror app lists them: the body, then the
## head (hairstyle, facial hair, hair colour, eyes, skin, face shape), then
## the suit: the style of its top, legs and boots (`Human.SUIT_STYLES`), its
## colours, its trim and its pattern.
const PICKS: Array[String] = ["build", "style", "facial", "hair", "eyes", "skin", "face", "body", "legs", "feet",
		"top", "bottom", "trim", "pattern"]
const TITLES := {"build": "Body", "face": "Face", "style": "Hairstyle", "facial": "Facial hair", "body": "Top style",
		"legs": "Legs style", "feet": "Boots"}


func _ready() -> void:
	appearance = Human.player_look(appearance, owned)
	add_theme_constant_override("separation", 4)
	add_child(_label("CHARACTER", 20, Color(1.0, 0.55, 0.25)))
	_summary = _label("", 15, Color(0.85, 0.85, 0.85))
	add_child(_summary)
	_refresh_summary()


## Shows a look without announcing a change, e.g. the one loaded from disk.
## What is being tried on stays on over it.
func set_appearance(p_appearance: Variant) -> void:
	var was := appearance
	appearance = Human.player_look(p_appearance, owned)
	if trying():
		_try_over(was)
	_refresh_summary()


## What each picker offers, in order: [[value, label], ...]. "build" and the
## part slots hold names; colour keys hold indexes.
func options_for(key: String) -> Array:
	var out := []
	if key == "build":
		for build in Human.BUILDS:
			out.append([build, Human.BUILD_NAMES[build]])
	elif key in ["style", "facial", "face"]:
		var table: Dictionary = {"style": Human.STYLES, "facial": Human.FACIAL, "face": Human.FACES}[key]
		for id: String in table:
			out.append([id, table[id][0]])
	elif key in Human.SLOTS:
		var outfits: Dictionary = Human.OUTFITS[appearance["build"]]
		var yours := Human.wearable(appearance["build"], owned)
		var more := _on_sale(appearance["build"]) if try_ons else {}
		for outfit: String in outfits:
			if outfit in yours or more.has(outfit):
				out.append([outfit, outfits[outfit]])
	else:
		var names: Array = Human.COLOR_KEYS[key][1]
		for i in names.size():
			out.append([i, names[i]])
	return out


## Every choice, in the order the customizer and the phone's mirror list them.
func pick_keys() -> Array[String]:
	return PICKS.duplicate()


## The name a choice is listed under.
func pick_title(key: String) -> String:
	if TITLES.has(key):
		return TITLES[key]
	return Human.COLOR_KEYS[key][0]


## Where the option worn now sits among those offered: [index, count].
func pick_position(key: String) -> Array:
	var options := options_for(key)
	for i in options.size():
		if options[i][0] == appearance[key]:
			return [i, options.size()]
	return [0, options.size()]


## The label of the option worn now.
func pick_label(key: String) -> String:
	var options := options_for(key)
	return String(options[pick_position(key)[0]][1]) if not options.is_empty() else ""


## Moves one choice `steps` along what is offered, wrapping round, as the
## mirror's arrows and scroll wheel do.
func step(key: String, steps: int) -> void:
	var options := options_for(key)
	if options.is_empty() or steps == 0:
		return
	var at: int = pick_position(key)[0]
	choose(key, options[posmod(at + steps, options.size())][0])


## Where the part worn in a slot comes from: starter clothes, or the stash
## item that unlocked it. "" for choices that are not clothing.
func pick_source(key: String) -> String:
	if key not in Human.SLOTS:
		return ""
	if _under.has(key):
		var id: String = _on_sale(appearance["build"]).get(appearance[key], "")
		return "Trying on: %s, %d scrip at the Tailor" % [ItemDB.item_name(id), Economy.price_in("tailor", id)]
	var build: String = appearance["build"]
	var outfit: String = appearance[key]
	if outfit in Human.STARTER[build]:
		return "Starter clothes"
	var wanted := Human.outfit_id(build, outfit)
	for id: Variant in ItemDB.all_ids():
		if ItemDB.has_tag(id, "cosmetic") and wanted in ItemDB.item_stats(id).get("outfits", []):
			return "From your stash: %s" % ItemDB.item_name(id)
	return "Owned"


## Changes one choice, if it is one the pickers offer. Switching build keeps the colours and resets the parts,
## since each build has its own outfits.
func choose(key: String, value: Variant) -> void:
	if not options_for(key).any(func(option: Array) -> bool: return option[0] == value):
		return
	var next := appearance.duplicate()
	next[key] = value
	_apply(next)


func randomize_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pool := {}
	# A kept piece of clothing keeps the body it is cut for.
	var keep_build := locked.any(func(key: String) -> bool: return key == "build" or key in Human.SLOTS)
	for build in Human.BUILDS:
		if not keep_build or build == appearance["build"]:
			pool[build] = Human.wearable(build, owned)
	var next := Human.random(rng, pool)
	next["style"] = Human.STYLES.keys()[rng.randi() % Human.STYLES.size()]
	var facial: Array = Human.FACIAL.keys()
	next["facial"] = facial[1 + rng.randi() % (facial.size() - 1)] if rng.randf() < 0.3 else "none"
	next["pattern"] = 1 + rng.randi() % (Human.PATTERNS.size() - 1) if rng.randf() < 0.4 else 0
	next["top"] = rng.randi() % Human.CLOTH_COLORS.size()
	next["bottom"] = rng.randi() % Human.CLOTH_COLORS.size()
	next["trim"] = rng.randi() % Human.TRIM_COLORS.size() if rng.randf() < 0.5 else 0
	if keep_build:
		next["build"] = appearance["build"]
	for key in locked + Human.OFF_MIRROR:
		if appearance.has(key):
			next[key] = appearance[key]
	next.erase("drawn")
	_apply(next)


## Keeps a row as it is when "Surprise me" picks the rest, or lets it go.
func toggle_lock(key: String) -> void:
	if key in locked:
		locked.erase(key)
	elif key in PICKS:
		locked.append(key)


## True while something not owned is being tried on.
func trying() -> bool:
	return not _under.is_empty()


## The look without what is being tried on: what is saved and sent.
func worn() -> Dictionary:
	return appearance.merged(_under, true)


## Offers what the shops sell too, or takes off whatever is being tried on.
func set_try_ons(on: bool) -> void:
	try_ons = on
	if not on and trying():
		appearance = worn()
		_under = {}
		_refresh_summary()
		tried.emit()


## Keeps the look worn now. False if it is kept already, there is no room, or
## it has something in it that is only being tried on.
func save_look() -> bool:
	if trying() or saved.size() >= Human.SAVED_MAX or saved_at() >= 0:
		return false
	saved.append(Human.mirror_look(appearance))
	saves_changed.emit(saved.duplicate(true))
	return true


## Which saved look is worn now, or -1.
func saved_at() -> int:
	return saved.find(Human.mirror_look(appearance))


## Puts a saved look on. Clothes in it that are not owned here (a look can be
## kept from a server whose stash has them) leave plain ones in their place,
## and this returns how many did.
func wear_saved(at: int) -> int:
	if at < 0 or at >= saved.size():
		return 0
	var look: Dictionary = saved[at]
	var next := look.duplicate()
	for key in Human.OFF_MIRROR:
		if appearance.has(key):
			next[key] = appearance[key]
	set_try_ons(false)
	_apply(next)
	return Human.SLOTS.filter(func(slot: String) -> bool: return appearance[slot] != look[slot]).size()


func remove_saved(at: int) -> void:
	if at >= 0 and at < saved.size():
		saved.remove_at(at)
		saves_changed.emit(saved.duplicate(true))


## Outfit -> the item that unlocks it, for the clothing of `build` the Tailor
## sells and this player does not own.
func _on_sale(build: String) -> Dictionary:
	var out := {}
	var yours := Human.wearable(build, owned)
	for id in Economy.stock("tailor"):
		var unlocks: Array = ItemDB.item_stats(id).get("outfits", [])
		for outfit: String in Human.OUTFITS[build]:
			if outfit not in yours and Human.outfit_id(build, outfit) in unlocks:
				out[outfit] = id
	return out


## Shows `next`, keeping only what may be worn; what is only being tried on
## goes over the part worn before it.
func _apply(next: Dictionary) -> void:
	var was := appearance
	var was_worn := worn()
	var beneath := next.duplicate()
	for slot in Human.SLOTS:
		if _under.has(slot) and next.get(slot) == was[slot]:
			beneath[slot] = _under[slot]
		elif try_ons and next["build"] == was["build"] and next.get(slot) not in Human.wearable(next["build"], owned):
			beneath[slot] = was_worn[slot]
	appearance = Human.player_look(beneath, owned)
	_under = {}
	if try_ons:
		_try_over(next)
	if appearance == was:
		return
	_refresh_summary()
	if worn() != was_worn:
		changed.emit(worn())
	else:
		tried.emit()


## Tries on whatever `look` has that is on sale and not owned, over the look
## in `appearance`.
func _try_over(look: Dictionary) -> void:
	_under = {}
	var sale := _on_sale(appearance["build"])
	for slot in Human.SLOTS:
		if sale.has(look.get(slot)):
			_under[slot] = appearance[slot]
			appearance[slot] = look[slot]


func _refresh_summary() -> void:
	var outfits: Dictionary = Human.OUTFITS[appearance["build"]]
	var hair: String = Human.STYLES[appearance["style"]][0].to_lower()
	if appearance["facial"] != "none":
		hair += " and " + String(Human.FACIAL[appearance["facial"]][0]).to_lower()
	_summary.text = "%s: %s, %s suit." % [Human.BUILD_NAMES[appearance["build"]], hair, outfits[appearance["body"]]]


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
