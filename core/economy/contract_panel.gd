extends ConsolePage
## The contract board's page, a console page (`ConsolePage`) on the base's
## records board and the Concourse's board: the jobs you hold and today's
## offers in a list, the picked job on the card (what it asks, what it
## pays, when it ends), and the big button under it that takes or drops it.
## The daily reroll is a small button over the list. Only a view: it shows
## the `contracts` of `account` (the server's snapshot, see `Contracts`)
## and asks with `asked`.
##
## Load with `preload("res://core/economy/contract_panel.gd")`.

const Contracts := preload("res://core/economy/contracts.gd")
const TITLE_COLOR := Color(1.0, 0.75, 0.3)

## "take" or "drop" a job, or "reroll" the offers.
signal asked(action: String, job_id: String)

## The account snapshot from the server; only its "contracts" are read.
var account := {}
## A line over the board from its host (the records board's note on where
## these jobs are kept).
var note := ""

var _reroll: Button


func _ready() -> void:
	card.empty_text = "Pick a job to see what it asks and pays."
	list.empty_text = "The board is offline."
	_reroll = add_side_button("Reroll", "Reroll the dailies", func() -> void:
		show_message("")
		asked.emit("reroll", ""))
	_reroll.tooltip_text = "Once a day: a fresh set of daily jobs."
	refresh()


## The board's lines, as text: what `refresh` builds from, and what tests
## read. Each is {"text", "action" ("take", "drop" or ""), "id", "enabled"}.
static func rows(state: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(state) != TYPE_DICTIONARY:
		out.append({"text": "The board is offline.", "action": "", "id": "", "enabled": false})
		return out
	var held := Contracts.held(state)
	out.append({"text": "HELD  %d/%d" % [held.size(), Contracts.MAX_ACTIVE], "action": "", "id": "", "enabled": false})
	if held.is_empty():
		out.append({"text": "Nothing yet. Take a job below.", "action": "", "id": "", "enabled": false})
	for entry in held:
		out.append({"text": "%s   %d/%d" % [entry.title, entry.have, entry.goal], "action": "drop", "id": entry.id,
				"enabled": true})
	for kind: String in ["daily", "weekly"]:
		out.append({"text": kind.to_upper(), "action": "", "id": "", "enabled": false})
		for id: Variant in state.get("offers", []):
			if typeof(id) != TYPE_STRING or Contracts.job(id).get("kind", "") != kind:
				continue
			var holding := held.any(func(entry: Dictionary) -> bool: return entry.id == id)
			var done: bool = id in state.get("done", [])
			var text := "%s   (%s)" % [Contracts.title_of(id), Contracts.reward_text(id)]
			if done:
				text += "   done"
			out.append({"text": text, "action": "take", "id": id,
					"enabled": not holding and not done and held.size() < Contracts.MAX_ACTIVE})
	return out


func _fill() -> void:
	var state: Variant = account.get("contracts")
	blurb.text = ("%s\n" % note if note != "" else "") + ("Hold up to %d. Progress counts when you sign out alive."
			% Contracts.MAX_ACTIVE)
	_reroll.visible = typeof(state) == TYPE_DICTIONARY
	_reroll.disabled = typeof(state) != TYPE_DICTIONARY or bool(state.get("rerolled", false))
	if typeof(state) != TYPE_DICTIONARY:
		return
	var held := Contracts.held(state)
	list.add_heading("Held  %d/%d" % [held.size(), Contracts.MAX_ACTIVE])
	if held.is_empty():
		list.add_row("none", "Nothing held yet", "Take a job below", "", Color(0.55, 0.6, 0.64), true)
	for entry in held:
		list.add_row("drop:%s" % entry.id, str(entry.title), "%d/%d done" % [entry.have, entry.goal],
				"%d" % int(Contracts.job(entry.id).get("scrip", 0)), TITLE_COLOR)
	var heading := ""
	for row in rows(state):
		if row.action != "take":
			continue
		var kind := str(Contracts.job(row.id).get("kind", "daily"))
		if kind != heading:
			heading = kind
			list.add_heading(kind)
		var done: bool = row.id in state.get("done", [])
		list.add_row("take:%s" % row.id, Contracts.title_of(row.id), "Done" if done else kind.capitalize(),
				"%d" % int(Contracts.job(row.id).get("scrip", 0)), TerminalStyle.CYAN if row.enabled else Color(0.6, 0.66, 0.7),
				not row.enabled)


func _picked(key: String) -> void:
	var state: Variant = account.get("contracts")
	if key == "" or key == "none" or typeof(state) != TYPE_DICTIONARY:
		card.show_item("")
		_set_action("")
		return
	var action_name := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	var info := Contracts.job(id)
	var held := Contracts.held(state)
	var lines: Array = [["Pays %s" % Contracts.reward_text(id), ItemCard.GOOD]]
	var kind := str(info.get("kind", "daily"))
	lines.append(["Ends at midnight (UTC)." if kind == "daily" else "Ends on Monday.", ItemCard.MUTED])
	if action_name == "drop":
		var entry: Dictionary = held.filter(func(e: Dictionary) -> bool: return e.id == id)[0] if held.any(
				func(e: Dictionary) -> bool: return e.id == id) else {}
		lines.insert(0, ["Progress: %d of %d" % [int(entry.get("have", 0)), int(info.get("goal", 0))], TITLE_COLOR])
		card.show_brief(Contracts.title_of(id), "Held %s job" % kind, "Progress counts when you sign out alive.",
				lines, TITLE_COLOR)
		_set_action("Drop", "", "Its progress is lost")
		return
	card.show_brief(Contracts.title_of(id), "%s job on offer" % kind.capitalize(),
			"Goal: %d. Progress counts when you sign out alive." % int(info.get("goal", 0)), lines, TerminalStyle.CYAN)
	var why := ""
	if id in state.get("done", []):
		why = "Done already"
	elif held.any(func(e: Dictionary) -> bool: return e.id == id):
		why = "You hold it"
	elif held.size() >= Contracts.MAX_ACTIVE:
		why = "You hold %d of %d jobs: drop one first" % [held.size(), Contracts.MAX_ACTIVE]
	_set_action("Take", "+%d" % int(info.get("scrip", 0)), why if why != "" else "%d of %d held after this"
			% [held.size() + 1, Contracts.MAX_ACTIVE], why == "")


func _act(key: String) -> void:
	if key == "" or key == "none":
		return
	show_message("")
	asked.emit(key.get_slice(":", 0), key.get_slice(":", 1))
