extends ConsolePage
## The mastery page, a console page (`ConsolePage`): each type of gear in
## your loadout under its own heading with its level, its variants in the
## list (locked ones dim, with the level they need), the picked variant on
## the card, and the big button under it that puts it to use. What the last
## raid earned is the line over the list.

const MasteryDB := preload("res://core/progression/mastery_db.gd")
const MasteryBook := preload("res://core/progression/mastery_book.gd")

## Online: a variant was picked. The server decides, so nothing changes here
## until the hub is given the updated account.
signal pick_requested(track: String, variant_id: String)

## The mastery shown. Null means the local profile's. Online the hub sets it
## to a copy of the server's.
var book: MasteryBook = null
## Online: slot -> item id of the server's loadout. Null means the profile's.
var loadout: Variant = null

var _earned := ""


func _ready() -> void:
	card.empty_text = "Equip gear in the locker to level its type here."
	list.empty_text = "Nothing in your loadout has a mastery track yet."
	refresh()


func _fill() -> void:
	blurb.text = (_earned + "\n" if _earned != "" else "") + "Using a type of gear levels it and unlocks variants that trade one strength for another. Kept when you die."
	var shown := _book()
	for track in loadout_tracks():
		var level: int = shown.level(track)
		var progress := "max level"
		if level < MasteryDB.max_level():
			progress = "%d/%d xp" % [shown.xp_for(track), MasteryDB.next_level_xp(level)]
		list.add_heading("%s  ·  Lv %d  ·  %s" % [MasteryDB.track_name(track), level, progress])
		var picked_id: String = shown.picked(track)
		list.add_row("%s:" % track, "Stock", "No changes", "In use" if picked_id == "" else "",
				Color(0.85, 0.85, 0.85))
		for v: Dictionary in MasteryDB.variants(track):
			var unlocked: bool = shown.is_unlocked(track, v.id)
			list.add_row("%s:%s" % [track, v.id], str(v.name), "Needs Lv %d" % v.level if not unlocked else "Unlocked",
					"In use" if v.id == picked_id else "", TerminalStyle.CYAN if unlocked else Color(0.6, 0.66, 0.7),
					not unlocked)


func _picked(key: String) -> void:
	if key == "":
		card.show_item("")
		_set_action("")
		return
	var track := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	var shown := _book()
	var v := MasteryDB.variant(track, id)
	var level: int = shown.level(track)
	var lines: Array = []
	if id != "" and not shown.is_unlocked(track, id):
		lines.append(["Unlocks at %s level %d (now %d)." % [MasteryDB.track_name(track), int(v.level), level], ItemCard.WARN])
	if shown.picked(track) == id:
		lines.append(["In use on every %s you carry." % MasteryDB.track_name(track).to_lower(), ItemCard.GOOD])
	card.show_brief("Stock" if id == "" else str(v.name), "%s variant" % MasteryDB.track_name(track),
			"No changes." if id == "" else str(v.desc), lines, TerminalStyle.CYAN)
	if shown.picked(track) == id:
		_set_action("Use", "", "In use now", false)
	elif id != "" and not shown.is_unlocked(track, id):
		_set_action("Use", "", "Reach level %d first" % int(v.level), false)
	else:
		_set_action("Use", "", "Replaces %s" % variant_text(track, shown.picked(track)).get_slice(":", 0))


func _act(key: String) -> void:
	var track := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	if book != null:
		pick_requested.emit(track, id)
		return
	Profile.mastery.pick(track, id)
	Profile.save()
	refresh()


## Mastery tracks for each loadout slot's equipped item. A bare slot has none.
func loadout_tracks() -> Array[String]:
	var out: Array[String] = []
	for slot: String in Loadout.SLOTS:
		var id: String = Profile.equipped(slot) if loadout == null else loadout.get(slot, "")
		if id == "":
			continue
		var track := MasteryDB.track_for_item(id)
		if track != "" and track not in out:
			out.append(track)
	return out


## "Mastery earned: Rifle +120 (level 2!)" for a raid result, or "" for none.
func describe_earned(result: Dictionary) -> String:
	var gained: Dictionary = result.get("mastery_xp", {})
	if gained.is_empty():
		return ""
	var parts: Array[String] = []
	for track: String in gained:
		var now: int = _book().level(track)
		var before := MasteryDB.level_for_xp(_book().xp_for(track) - int(gained[track]))
		parts.append("%s +%d%s" % [MasteryDB.track_name(track), gained[track],
				" (level %d!)" % now if now > before else ""])
	return "Mastery earned: %s." % ", ".join(parts)


func show_result(result: Dictionary) -> void:
	_earned = describe_earned(result)
	refresh()


func _book() -> MasteryBook:
	return book if book != null else Profile.mastery


func variant_text(track: String, variant_id: String) -> String:
	var v := MasteryDB.variant(track, variant_id)
	return "%s: %s" % [v.name, v.desc] if not v.is_empty() else "Stock: no changes."

