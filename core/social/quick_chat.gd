class_name QuickChat
extends RefCounted
## Quick-chat lines (docs/solo-and-community.md 2.2): a few set things to
## say without a microphone, picked on the emote wheel's outer ring
## (`PlayerController.say_line`). A line is held in the command as
## `ActorCommand.say` (its number here, counting from 1) for `SECONDS`, so
## it travels online like an emote and costs nothing more. Everyone near
## sees it in a speech card over the speaker's head (`SpeechPanel`, the
## card the Concourse's locals use) and in the phone's nearby log, unless
## they have muted the speaker. View only: nothing in the simulation reads
## a line.

## Every line, in the order the wheel's outer ring lies (the first at the
## top, then round clockwise, as `Emotes.slice_dir`).
const IDS: Array[String] = ["hello", "thanks", "follow", "help", "over_here", "nice", "sorry", "good_fight"]

## What the wheel calls each.
const NAMES := {"hello": "Hello", "thanks": "Thanks", "follow": "Follow me", "help": "Need help",
	"over_here": "Over here", "nice": "Nice", "sorry": "Sorry", "good_fight": "Good fight"}

## What the card over the head says.
const TEXT := {"hello": "Hello!", "thanks": "Thanks!", "follow": "Follow me!", "help": "Need help!",
	"over_here": "Over here!", "nice": "Nice!", "sorry": "Sorry!", "good_fight": "Good fight!"}

## Seconds a line is held in the command and its card stays up.
const SECONDS := 3.0
## Seconds before you can say another line, so the log is not flooded.
const COOLDOWN := 1.0
## How far away a line is seen and logged (metres).
const HEAR_RANGE := 40.0
## The four bits `ActorCommand.say` has.
const MAX_LINE := 15


## The line's number as `ActorCommand.say` carries it (0 for none).
static func number_of(id: String) -> int:
	return IDS.find(id) + 1


## The line with that number, or "" for none (or one this game lacks).
static func id_of(number: int) -> String:
	return IDS[number - 1] if number >= 1 and number <= IDS.size() else ""


static func name_of(id: String) -> String:
	return NAMES.get(id, id.capitalize())


static func text_of(id: String) -> String:
	return TEXT.get(id, name_of(id))


## Shows the lines players say: a card over the head of each one near the
## camera, and `heard` for the phone's nearby log. `Main` adds one to each
## world it shows. Only players say lines, so it looks at the players
## (`RaidRoster.players_in`), a few times a second: a line is held for
## seconds, so none is missed.
class View:
	extends Node3D

	const RaidRoster := preload("res://core/ui/raid_roster.gd")

	## A line someone near said, for the nearby log (`mine` for your own).
	signal heard(speaker: Actor, who: String, text: String, mine: bool)

	## Seconds between looks at what the players are saying.
	var look_every := 0.1
	## Where the card sits over a speaker's feet (metres), and how big it is
	## against a local's card.
	var head_lift := 2.3
	var card_scale := 0.6
	## The card's edge and name, for a player.
	var ink := Color(0.45, 0.95, 1.0)
	## Whether the viewer has muted the speaker with this account id (`Main`
	## asks the online session; solo nobody is muted).
	var muted := func(_account_id: String) -> bool: return false

	var raid: Raid
	## The local player: their own lines are logged as theirs.
	var viewer: Actor
	var _wait := 0.0
	## Actor instance id -> the line it was last seen saying.
	var _said := {}
	## Actor instance id -> {"actor": Variant, "panel": SpeechPanel, "left": float}.
	var _cards := {}

	func setup(p_raid: Raid, p_viewer: Actor = null) -> void:
		raid = p_raid
		viewer = p_viewer if p_viewer != null else p_raid.player

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait <= 0.0:
			_wait = look_every
			listen()
		_follow(delta)

	## Looks at what every player is saying, and shows each new line.
	func listen() -> void:
		if raid == null or not is_instance_valid(raid):
			return
		var seen := {}
		for actor: Actor in RaidRoster.players_in(raid):
			var id := actor.get_instance_id()
			var line := 0 if actor.is_dead or actor.cmd == null else actor.cmd.say
			seen[id] = true
			if line == int(_said.get(id, 0)):
				continue
			_said[id] = line
			if line > 0:
				_on_said(actor, QuickChat.id_of(line))
		for id: int in _said.keys():
			if not seen.has(id):
				_said.erase(id)

	func _on_said(actor: Actor, line: String) -> void:
		if line == "" or not hears(actor):
			return
		var account := str(actor.get_meta("account", ""))
		if account != "" and muted.call(account):
			return
		var mine := actor == viewer
		var text := QuickChat.text_of(line)
		heard.emit(actor, actor.display_name, text, mine)
		var id := actor.get_instance_id()
		var card: Dictionary = _cards.get(id, {})
		if card.is_empty():
			var panel := SpeechPanel.new()
			panel.scale = Vector3.ONE * card_scale
			add_child(panel)
			card = {"actor": actor, "panel": panel, "left": 0.0}
			_cards[id] = card
		card.left = QuickChat.SECONDS
		(card.panel as SpeechPanel).say(actor.display_name, ink, text)
		_place(card)

	## Whether a line from `actor` reaches this view: said within
	## `HEAR_RANGE` of the viewer (or of the camera, with no viewer).
	func hears(actor: Actor) -> bool:
		if actor == viewer:
			return true
		var from := Vector3.INF
		if viewer != null and is_instance_valid(viewer) and not viewer.is_dead:
			from = viewer.global_position
		else:
			var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
			if camera != null:
				from = camera.global_position
		return from != Vector3.INF and from.distance_to(actor.global_position) <= QuickChat.HEAR_RANGE

	## How many cards are up now.
	func cards_up() -> int:
		return _cards.size()

	func _follow(delta: float) -> void:
		for id: int in _cards.keys():
			var card: Dictionary = _cards[id]
			var actor: Variant = card.actor
			var panel: SpeechPanel = card.panel
			card.left = float(card.left) - delta
			if not is_instance_valid(actor) or (actor as Actor).is_dead or float(card.left) <= -0.5:
				panel.queue_free()
				_cards.erase(id)
				continue
			if float(card.left) <= 0.0:
				panel.close()
			_place(card)

	## Puts a card over its speaker's head. Your own card is hidden while
	## the camera is in your head (first person), where it would sit right
	## over the eyes.
	func _place(card: Dictionary) -> void:
		var actor: Actor = card.actor
		var panel: SpeechPanel = card.panel
		panel.global_position = actor.global_position + Vector3(0.0, head_lift, 0.0)
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		var in_head := actor == viewer and camera != null \
				and camera.global_position.distance_to(actor.get_eye_position()) < 0.6
		panel.hidden_for_viewer = in_head
