extends RefCounted
## Server side of the phone: who is online, contacts, messages, invites and
## news. The dedicated server holds one `SocialService` beside its
## `StashService`; `NetSession` turns client requests into calls here and
## sends each affected player a fresh `snapshot` afterwards.
##
## Load with `const SocialService := preload("res://core/social/social_service.gd")`
## (no `class_name`, so it works before Godot rescans the project).
##
## Everything is keyed by account id (see `StashService.id_for_name`). A client
## never says who it is in a request: `NetSession` passes the account id the
## peer signed in with.
##
## Messages and contacts are saved per account, so a message to a saved
## contact who is offline is waiting for them at their next sign-in. Invites
## live only in memory and expire: they are about playing together now.
##
## Every call that can fail returns a Dictionary with "ok" (bool) and, when
## false, "error" (a short reason a client can show).

const SAVE_VERSION := 1
const SafeFile := preload("res://core/account/safe_file.gd")
const MAX_MESSAGE := 240
## Messages kept per account, oldest dropped first.
const MAX_LOG := 120
const MAX_CONTACTS := 100
## Seconds an invite stays open.
const INVITE_SECONDS := 120.0
## At most this many messages per account in any RATE_WINDOW seconds.
const RATE_LIMIT := 6
const RATE_WINDOW := 10.0
## What an invite can be for: the raid on this server, the inviter's base,
## or the inviter's squad.
const INVITE_KINDS := ["world", "base", "squad"]
## Players in a squad at most (DESIGN.md "Squads": you and up to three).
const MAX_SQUAD := 4
## The squad's chat: a message sent "to" this goes to everyone in your squad.
const SQUAD_CHAT := "squad"
## Where a player can be. Other places (a social hub, a base) can add theirs.
const PLACE_NAMES := {"lobby": "In the lobby", "raid": "In a raid", "base": "At home base", "hub": "In the social hub"}

## Game news everyone sees, newest first. A server adds its own on top
## (`server_news`). Keep each one short: it is read on a phone.
const GAME_NEWS: Array[Dictionary] = [
	{"date": "2026-11-11", "title": "Phones are here",
		"body": "Press P to open your phone anywhere. Message players on your server, invite them to your raid or your base, change settings, and read the news."},
	{"date": "2026-11-11", "title": "Fair shots online",
		"body": "Online hits are now judged against what you saw on your screen, so aim straight at your target even on a slow connection."},
	{"date": "2026-11-10", "title": "The server keeps your stash",
		"body": "Online, every server keeps its own stash and loadout for you. Your solo stash stays safe at home."},
	{"date": "2026-11-09", "title": "Motorbikes",
		"body": "Put a bike in your vehicle slot and it rides on your watch as a toy. Raise the watch (X), pick it, and throw it down to unpack it. Sign out with it on your watch, or riding it, to keep it."},
]

## The News app's roadmap: what is coming, a stage at a time, nearest
## first (Caleb: News "kinda serves as like a roadmap"). Drawn from
## docs/DESIGN.md and docs/design-gaps.md; nothing here carries a date,
## and it changes as the playtests go. Each stage is {"stage", "note",
## "items": [{"title", "body"}]}.
const GAME_ROADMAP: Array[Dictionary] = [
	{"stage": "NOW: EARLY ACCESS", "note": "The first release, being playtested.",
		"items": [
			{"title": "Your base, the Concourse, Ashfront and Frostline",
				"body": "Build out your base, meet players in the Concourse, fight the endless war in Ashfront (24 players) or take on the cold of Frostline (8)."},
			{"title": "Official servers",
				"body": "Servers run by us, starting with one region in the US."},
		]},
	{"stage": "NEXT", "note": "Planned for after the friends playtest.",
		"items": [
			{"title": "Supply meteor",
				"body": "A new world event: a meteor lands hot, and whoever holds its core for 20 seconds takes a heavy weapon, maybe an artifact or a vehicle blueprint."},
			{"title": "Mounted firepower",
				"body": "Guns that ride on your vehicles: a turret on the rover, cannons on the mech and missiles on the jet."},
		]},
	{"stage": "LATER", "note": "On the plan, in no set order.",
		"items": [
			{"title": "More worlds",
				"body": "The Dune Sea, the Spore Marsh, the Basalt Rift and Meridian's races are built and held back for after launch, along with the arena."},
			{"title": "A PvE world",
				"body": "Quests, dungeons and bosses, with no other players to fear."},
			{"title": "Races and toys in the Concourse",
				"body": "Ring races and time trials with leaderboards for every rig and bike, and a little arena for toy RC vehicles."},
			{"title": "More gear",
				"body": "The rest of the artifacts, the Gravity Well gadget, goggles for the helmet slot and more seats on your vehicles."},
		]},
]

## Where per-account social files live.
var save_dir := "user://accounts/social"
## Tests turn this off so they never touch real saves.
var persist := true
## News this server adds on top of `GAME_NEWS`, newest first.
var server_news: Array[Dictionary] = []

var _records := {}   # account id -> Record
var _online := {}    # account id -> {"name", "where"}
var _invites := {}   # invite id -> invite Dictionary
var _sent_times := {} # account id -> [unix seconds of recent messages]
var _next_id := 1
## Squads live in memory, like invites: they are about playing together now.
var _squads := {}     # squad id -> Array[String] of account ids, leader first
var _squad_of := {}   # account id -> squad id
var _next_squad := 1


## One account's saved social data.
class Record:
	var id := ""
	var shown_name := ""
	## Account ids, in the order they were added.
	var contacts: Array[String] = []
	## Account id -> last name seen, so offline contacts keep a name.
	var names := {}
	var blocked: Array[String] = []
	## Muted account ids: their lines stop reaching you, and they are not told.
	var muted: Array[String] = []
	## Messages sent and received, oldest first.
	var log: Array[Dictionary] = []
	var next_message := 1
	## Lives started in a world (`SocialService.start_life`), so the Recent
	## tab keeps only the last `RECENT_LIVES` of them.
	var lives := 0
	## People met (`SocialService.met`), newest first: {id, name, how:
	## [MET_HOWS keys], life, time}.
	var recent: Array[Dictionary] = []

	func to_dict() -> Dictionary:
		return {"version": SAVE_VERSION, "id": id, "name": shown_name, "contacts": contacts,
				"names": names, "blocked": blocked, "muted": muted, "log": log, "next_message": next_message,
				"lives": lives, "recent": recent}

	func load_dict(data: Dictionary) -> void:
		id = str(data.get("id", ""))
		shown_name = str(data.get("name", ""))
		contacts.clear()
		for other: Variant in data.get("contacts", []):
			if typeof(other) == TYPE_STRING:
				contacts.append(other)
		var saved_names: Variant = data.get("names", {})
		names = saved_names if typeof(saved_names) == TYPE_DICTIONARY else {}
		blocked.clear()
		for other: Variant in data.get("blocked", []):
			if typeof(other) == TYPE_STRING:
				blocked.append(other)
		muted.clear()
		for other: Variant in data.get("muted", []):
			if typeof(other) == TYPE_STRING:
				muted.append(other)
		log.clear()
		for entry: Variant in data.get("log", []):
			if typeof(entry) == TYPE_DICTIONARY:
				log.append(entry)
		next_message = int(data.get("next_message", log.size() + 1))
		lives = int(data.get("lives", 0))
		recent.clear()
		for entry: Variant in data.get("recent", []):
			if typeof(entry) == TYPE_DICTIONARY and typeof(entry.get("id")) == TYPE_STRING \
					and typeof(entry.get("how")) == TYPE_ARRAY:
				recent.append(entry)


# --- Presence ----------------------------------------------------------------

## A player signed in. `where` is a key of PLACE_NAMES. `seat` names the
## connection: a player on the way from one world to the next is signed in
## to both for a moment (the game connects ahead, DESIGN.md section 14), and
## is online until the last seat is given up.
func player_online(account_id: String, shown_name: String, where := "lobby", seat := "") -> void:
	var entry: Dictionary = _online.get(account_id, {"seats": {}})
	entry["name"] = shown_name
	entry.seats.erase(seat)
	entry.seats[seat] = where
	entry["where"] = _where_of(entry.seats)
	_online[account_id] = entry
	var record := _record(account_id)
	if record.shown_name != shown_name:
		record.shown_name = shown_name
		_save(record)


## A player's connection (`seat`) left. With their last one they are
## offline, and their invites go with them. Returns whether they are.
func player_offline(account_id: String, seat := "") -> bool:
	if not _online.has(account_id):
		return false
	var entry: Dictionary = _online[account_id]
	entry.seats.erase(seat)
	if not entry.seats.is_empty():
		entry["where"] = _where_of(entry.seats)
		return false
	_online.erase(account_id)
	leave_squad(account_id)
	for invite_id: int in _invites.keys():
		var invite: Dictionary = _invites[invite_id]
		if invite.from == account_id or invite.to == account_id:
			_invites.erase(invite_id)
	return true


func set_where(account_id: String, where: String, seat := "") -> void:
	if _online.has(account_id):
		var entry: Dictionary = _online[account_id]
		entry.seats[seat] = where
		entry["where"] = _where_of(entry.seats)


## Every seat whose name starts with `prefix` is given up (a game server
## went away with everyone on it). Returns whether anyone's presence changed.
func drop_seats(prefix: String) -> bool:
	var changed := false
	for account_id: String in _online.keys():
		for seat: String in _online[account_id].seats.keys():
			if seat.begins_with(prefix):
				player_offline(account_id, seat)
				changed = true
	return changed


## Where someone with these seats is: wherever they are playing, rather than
## a lobby they are only signed in to; the newest of those.
static func _where_of(seats: Dictionary) -> String:
	var where := "lobby"
	for seat: Variant in seats:
		if str(seats[seat]) != "lobby" or seats.size() == 1:
			where = str(seats[seat])
	return where


## The world someone is in, by their seat (`seat` is the world id, named by
## the server that holds it on an account service: "server/world"), or "".
func world_of(account_id: String) -> String:
	var seats: Dictionary = _online.get(account_id, {}).get("seats", {})
	var seat := ""
	for each: Variant in seats:
		if str(seats[each]) != "lobby" or seats.size() == 1:
			seat = str(each)
	return seat.get_slice("/", seat.get_slice_count("/") - 1)


## Whether two players have each saved the other: friends. Only friends and
## squadmates see which world the other is in, and may join them there.
func are_friends(account_id: String, other: String) -> bool:
	return other in _record(account_id).contacts and account_id in _record(other).contacts


func is_online(account_id: String) -> bool:
	return _online.has(account_id)


func where(account_id: String) -> String:
	return _online.get(account_id, {}).get("where", "")


## Account ids of everyone online.
func online_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(_online.keys())
	return out


func name_of(account_id: String) -> String:
	if _online.has(account_id):
		return _online[account_id].name
	var record := _record(account_id)
	return record.shown_name if record.shown_name != "" else account_id


# --- Contacts ----------------------------------------------------------------

## Saves someone you have met on this server as a contact.
func add_contact(account_id: String, other: String) -> Dictionary:
	if other == account_id:
		return _fail("That is you.")
	var record := _record(account_id)
	if other in record.contacts:
		return {"ok": true}
	if not _online.has(other) and not record.names.has(other):
		return _fail("Nobody by that name is on this server.")
	if record.contacts.size() >= MAX_CONTACTS:
		return _fail("Your contact list is full.")
	record.contacts.append(other)
	record.names[other] = name_of(other)
	_save(record)
	return {"ok": true}


func remove_contact(account_id: String, other: String) -> Dictionary:
	var record := _record(account_id)
	record.contacts.erase(other)
	_save(record)
	return {"ok": true}


## Blocks someone: their messages and invites stop reaching you.
func block(account_id: String, other: String) -> Dictionary:
	if other == account_id:
		return _fail("That is you.")
	var record := _record(account_id)
	if other not in record.blocked:
		record.blocked.append(other)
		record.names[other] = name_of(other)
	for invite_id: int in _invites.keys():
		if _invites[invite_id].from == other and _invites[invite_id].to == account_id:
			_invites.erase(invite_id)
	_save(record)
	return {"ok": true}


func unblock(account_id: String, other: String) -> Dictionary:
	var record := _record(account_id)
	record.blocked.erase(other)
	_save(record)
	return {"ok": true}


func has_blocked(account_id: String, other: String) -> bool:
	return other in _record(account_id).blocked


## Mutes someone: their messages and squad lines stop showing on your phone
## (the ones already there too) and raise no notice. Unlike a block they are
## not told, and they can still invite you.
func mute(account_id: String, other: String) -> Dictionary:
	if other == account_id:
		return _fail("That is you.")
	var record := _record(account_id)
	if other not in record.muted:
		record.muted.append(other)
		record.names[other] = name_of(other)
	_save(record)
	return {"ok": true}


## Unmutes someone. Lines they sent while muted stay hidden.
func unmute(account_id: String, other: String) -> Dictionary:
	var record := _record(account_id)
	record.muted.erase(other)
	_save(record)
	return {"ok": true}


func has_muted(account_id: String, other: String) -> bool:
	return other in _record(account_id).muted


# --- People met --------------------------------------------------------------
# The phone's Recent tab (docs/solo-and-community.md 2.4): everyone you
# fought beside, were helped by, squadded with or were killed by in your last
# few lives, so a stranger worth keeping is one tap from a friend. The world's
# server sees the meeting (`Raid.players_met`) and passes it on as "met".

## How two players met, and how the phone says it.
const MET_HOWS := {"fought": "Fought beside you", "helped": "Helped you",
		"squad": "In your squad", "killed_by": "Killed you"}
## The Recent tab keeps people met in this many of your last lives (a squad
## made between lives counts in the one before the next).
const RECENT_LIVES := 5
## And at most this many people, newest first.
const RECENT_KEPT := 30


## A life of `account_id`'s started in a world: who they meet from now on
## counts in it, and people met more than `RECENT_LIVES` lives ago go.
func start_life(account_id: String) -> void:
	var record := _record(account_id)
	record.lives += 1
	var kept: Array[Dictionary] = []
	for entry: Dictionary in record.recent:
		if record.lives - int(entry.get("life", 0)) < RECENT_LIVES:
			kept.append(entry)
	record.recent = kept
	_save(record)


## `account_id` met `other` (`how`, a key of MET_HOWS). Returns whether
## their Recent tab changed (the same meeting twice in a life is no news).
func met(account_id: String, other: String, how: String, now := -1.0) -> bool:
	if other == account_id or other == "" or not MET_HOWS.has(how):
		return false
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var record := _record(account_id)
	var entry := {}
	for i in record.recent.size():
		if record.recent[i].id == other:
			entry = record.recent[i]
			record.recent.remove_at(i)
			break
	var changed := entry.is_empty() or int(entry.get("life", 0)) != record.lives \
			or how not in (entry.get("how", []) as Array)
	if entry.is_empty() or int(entry.get("life", 0)) != record.lives:
		entry = {"id": other, "how": [], "life": record.lives}
	if how not in (entry.how as Array):
		(entry.how as Array).append(how)
	entry["name"] = name_of(other)
	entry["time"] = int(now)
	record.recent.push_front(entry)
	if record.recent.size() > RECENT_KEPT:
		record.recent.resize(RECENT_KEPT)
	record.names[other] = entry.name
	if changed:
		_save(record)
	return changed


## The Recent tab as the phone shows it, newest first: everyone met in the
## last `RECENT_LIVES` lives but anyone blocked, each with "id", "name",
## "how" (MET_HOWS keys), "time", "online", "saved", "friend" and "squad".
func _recent_entries(record: Record) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in record.recent:
		var other := str(entry.id)
		if other in record.blocked or record.lives - int(entry.get("life", 0)) >= RECENT_LIVES:
			continue
		out.append({"id": other, "name": name_of(other) if _online.has(other) else str(entry.get("name", other)),
				"how": (entry.how as Array).duplicate(), "time": int(entry.get("time", 0)),
				"online": _online.has(other), "saved": other in record.contacts,
				"friend": are_friends(record.id, other),
				"squad": squad_of(other) != "" and squad_of(other) == squad_of(record.id),
				"muted": other in record.muted})
	return out


# --- Reports -----------------------------------------------------------------
# A report is kept by the server that holds the accounts (the account service
# online, or a server that keeps its own records), one JSON file a report in
# `reports_path()`, for whoever runs the servers to read. It carries the
# reported player's last few lines to the reporter, from the reporter's own
# log, so it shows only what the reporter really got.

## What a player can be reported for, and how the phone names it.
const REPORT_REASONS := {"cheating": "Cheating", "abuse": "Abusive chat", "harassment": "Harassment",
		"name": "Offensive name", "other": "Something else"}
## The reported player's lines kept with a report, newest last.
const REPORT_LINES := 5
## Seconds before you can report the same player again.
const REPORT_AGAIN := 600.0
## Reports one account may make in REPORT_WINDOW seconds.
const REPORT_LIMIT := 5
const REPORT_WINDOW := 3600.0
## Reports kept in memory (the newest), for tools and tests.
const REPORTS_KEPT := 200

## Where reports are written ("" puts them beside the social folder, in
## "reports").
var reports_dir := ""
## The newest reports, oldest first.
var reports: Array[Dictionary] = []
var _report_times := {} # account id -> [[unix seconds, reported id]]
var _next_report := 1


func reports_path() -> String:
	return reports_dir if reports_dir != "" else save_dir.get_base_dir().path_join("reports")


## Reports `other` for `reason` (a key of REPORT_REASONS). Returns {"ok",
## "report"}.
func report(account_id: String, other: String, reason: String, now := -1.0) -> Dictionary:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	if other == account_id:
		return _fail("That is you.")
	if not REPORT_REASONS.has(reason):
		return _fail("Pick what they did.")
	var record := _record(account_id)
	if not _online.has(other) and not record.names.has(other):
		return _fail("Nobody by that name is on this server.")
	var recent: Array = _report_times.get_or_add(account_id, [])
	while not recent.is_empty() and now - float(recent[0][0]) > REPORT_WINDOW:
		recent.pop_front()
	for made: Array in recent:
		if made[1] == other and now - float(made[0]) < REPORT_AGAIN:
			return _fail("You reported %s a moment ago. It is being looked at." % name_of(other))
	if recent.size() >= REPORT_LIMIT:
		return _fail("You have sent a lot of reports. Try again later.")
	recent.append([now, other])
	var lines: Array[Dictionary] = []
	for i in range(record.log.size() - 1, -1, -1):
		var said: Dictionary = record.log[i]
		if said.get("from", "") == other:
			lines.push_front({"text": str(said.get("text", "")), "time": float(said.get("time", 0.0)),
					"squad": said.get("squad", false)})
			if lines.size() >= REPORT_LINES:
				break
	var made := {"id": "%d-%d" % [int(now), _next_report], "time": now, "reason": reason,
			"reporter": account_id, "reporter_name": name_of(account_id),
			"reported": other, "reported_name": name_of(other),
			"world": world_of(other), "where": where(other), "lines": lines}
	_next_report += 1
	reports.append(made)
	while reports.size() > REPORTS_KEPT:
		reports.pop_front()
	if persist:
		SafeFile.write(reports_path().path_join("%s.json" % made.id), JSON.stringify(made, "\t"))
	return {"ok": true, "report": made}


# --- Messages ----------------------------------------------------------------

## Sends a text message. The receiver must be online or one of your saved
## contacts. Returns {"ok", "message"}.
func send_message(from: String, to: String, text: String, now := -1.0) -> Dictionary:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	text = clean_text(text)
	if text == "":
		return _fail("Type a message first.")
	if to == SQUAD_CHAT:
		return _squad_message(from, text, now)
	if to == from:
		return _fail("That is you.")
	var sender := _record(from)
	if not _online.has(to) and to not in sender.contacts:
		return _fail("They are not on this server. Save them as a contact to message them later.")
	if has_blocked(to, from):
		# Said plainly, so nobody keeps writing into the void.
		return _fail("%s is not taking your messages." % name_of(to))
	if not _rate_ok(from, now):
		return _fail("Slow down a little.")
	var receiver := _record(to)
	var message := {"from": from, "from_name": name_of(from), "to": to, "to_name": name_of(to),
			"text": text, "time": now}
	sender.names[to] = message.to_name
	receiver.names[from] = message.from_name
	var muted := has_muted(to, from)
	for record: Record in [sender, receiver]:
		var copy := message.duplicate()
		if muted and record == receiver:
			# Kept (a report shows it), never shown.
			copy["hidden"] = true
		copy["id"] = record.next_message
		record.next_message += 1
		record.log.append(copy)
		while record.log.size() > MAX_LOG:
			record.log.pop_front()
		_save(record)
	return {"ok": true, "message": message, "muted": muted}


## A message to everyone in the sender's squad, kept in each one's log with
## "to" `SQUAD_CHAT`, so the phone shows the squad as one conversation.
func _squad_message(from: String, text: String, now: float) -> Dictionary:
	var members := squad_members(from)
	if members.size() < 2:
		return _fail("You are not in a squad.")
	if not _rate_ok(from, now):
		return _fail("Slow down a little.")
	var message := {"from": from, "from_name": name_of(from), "to": SQUAD_CHAT, "to_name": "Squad",
			"text": text, "time": now, "squad": true}
	var heard: Array[String] = []
	for member: String in members:
		var record := _record(member)
		var copy := message.duplicate()
		if has_muted(member, from):
			copy["hidden"] = true
		else:
			heard.append(member)
		copy["id"] = record.next_message
		record.next_message += 1
		record.log.append(copy)
		while record.log.size() > MAX_LOG:
			record.log.pop_front()
		_save(record)
	return {"ok": true, "message": message, "members": heard}


func _rate_ok(from: String, now: float) -> bool:
	var recent: Array = _sent_times.get_or_add(from, [])
	while not recent.is_empty() and now - float(recent[0]) > RATE_WINDOW:
		recent.pop_front()
	if recent.size() >= RATE_LIMIT:
		return false
	recent.append(now)
	return true


## Text that is safe to show: no control characters, trimmed, not too long.
static func clean_text(text: String) -> String:
	var out := ""
	for c in text:
		if c.unicode_at(0) >= 32:
			out += c
		elif c == "\t" or c == "\n":
			out += " "
	return out.strip_edges().left(MAX_MESSAGE)


# --- Invites -----------------------------------------------------------------

## Invites someone online to join you. `kind` is "world" (the raid on this
## server, `world_id`) or "base" (your home base). Returns {"ok", "invite"}.
func invite(from: String, to: String, kind: String, world_id := "", now := -1.0) -> Dictionary:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	if kind not in INVITE_KINDS or (kind == "base" and LaunchScope.holds("base_visits")):
		return _fail("That is not something you can invite people to.")
	if to == from:
		return _fail("That is you.")
	if not _online.has(to):
		return _fail("%s is not online." % name_of(to))
	if has_blocked(to, from):
		return _fail("%s is not taking your invites." % name_of(to))
	if kind == "squad":
		if squad_of(to) != "" and squad_of(to) == squad_of(from):
			return _fail("%s is already in your squad." % name_of(to))
		if squad_members(from).size() >= MAX_SQUAD:
			return _fail("Your squad is full.")
	# A fresh invite replaces an older one of the same kind.
	for invite_id: int in _invites.keys():
		var old: Dictionary = _invites[invite_id]
		if old.from == from and old.to == to and old.kind == kind:
			_invites.erase(invite_id)
	var made := {"id": _next_id, "from": from, "from_name": name_of(from), "to": to, "kind": kind,
			"world_id": world_id if kind == "world" else "", "expires": now + INVITE_SECONDS}
	_next_id += 1
	_invites[made.id] = made
	return {"ok": true, "invite": made}


## Accepts or declines an invite sent to `account_id`. Returns {"ok", "invite"}.
func answer_invite(account_id: String, invite_id: int, accept: bool, now := -1.0) -> Dictionary:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	_expire(now)
	var found: Dictionary = _invites.get(invite_id, {})
	if found.is_empty() or found.to != account_id:
		return _fail("That invite has run out.")
	_invites.erase(invite_id)
	if accept and not _online.has(found.from):
		return _fail("%s has left the server." % found.from_name)
	if accept and found.kind == "squad":
		var joined := join_squad(account_id, str(found.from))
		if not joined.ok:
			return joined
	return {"ok": true, "invite": found, "accepted": accept}


# --- Squads ------------------------------------------------------------------
# A squad is who you play with now (DESIGN.md "Squads"): made by an accepted
# squad invite, kept in memory and left by leaving it or going offline. A
# session asks `squad_of` for the key its `Raid` keeps (`Raid.set_squad`), so
# a squad walks through its portals together, wherever its members are.

## The squad `account_id` is in, or "".
## Whether `account_id` may walk into `owner`'s base without an invite:
## only a squadmate, never someone the owner blocked. Answers like an
## accepted base invite ({"ok", "invite": {"kind", "from", "from_name"}}),
## so the server lets them in the same way, with the world the owner is
## signed in to ("world") and whether they are in a lobby, where their base
## is ("at_home"): with one program per world, the visitor may first have
## to go there.
func visit(account_id: String, owner: String) -> Dictionary:
	if LaunchScope.holds("base_visits"):
		return _fail("Base visits are not open yet.")
	if owner == account_id or owner == "":
		return _fail("That is your own base.")
	var squad := squad_of(account_id)
	if squad == "" or squad_of(owner) != squad:
		return _fail("Only your squad can drop in on a base.")
	if has_blocked(owner, account_id):
		return _fail("%s is not taking visitors." % name_of(owner))
	return {"ok": true, "invite": {"kind": "base", "from": owner, "from_name": name_of(owner)},
			"world": world_of(owner), "at_home": is_online(owner) and where(owner) in ["lobby", "base"]}


func squad_of(account_id: String) -> String:
	return str(_squad_of.get(account_id, ""))


## Everyone in `account_id`'s squad, the leader first (none if not in one).
func squad_members(account_id: String) -> Array[String]:
	var out: Array[String] = []
	var squad := squad_of(account_id)
	if squad != "":
		out.assign(_squads.get(squad, []))
	return out


## Puts `account_id` in `leader`'s squad, making one if they have none, and
## takes them out of any squad they were in.
func join_squad(account_id: String, leader: String) -> Dictionary:
	if account_id == leader:
		return _fail("That is you.")
	var squad := squad_of(leader)
	if squad != "" and squad == squad_of(account_id):
		return {"ok": true, "squad": squad}
	if squad != "" and (_squads[squad] as Array).size() >= MAX_SQUAD:
		return _fail("That squad is full.")
	leave_squad(account_id)
	if squad == "":
		squad = "s%d" % _next_squad
		_next_squad += 1
		_squads[squad] = [leader] as Array[String]
		_squad_of[leader] = squad
	for member: String in _squads[squad]:
		met(account_id, member, "squad")
		met(member, account_id, "squad")
	(_squads[squad] as Array).append(account_id)
	_squad_of[account_id] = squad
	return {"ok": true, "squad": squad}


## Takes `account_id` out of their squad; a squad left with one player ends.
## Returns who was left in it (to tell them).
func leave_squad(account_id: String) -> Array[String]:
	var left: Array[String] = []
	var squad := squad_of(account_id)
	if squad == "":
		return left
	_squad_of.erase(account_id)
	var members: Array = _squads.get(squad, [])
	members.erase(account_id)
	left.assign(members)
	if members.size() <= 1:
		for member: String in members:
			_squad_of.erase(member)
		_squads.erase(squad)
	return left


## Open invites sent to `account_id`.
func invites_for(account_id: String, now := -1.0) -> Array[Dictionary]:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	_expire(now)
	var out: Array[Dictionary] = []
	for invite: Dictionary in _invites.values():
		if invite.to == account_id:
			out.append(invite)
	return out


func _expire(now: float) -> void:
	for invite_id: int in _invites.keys():
		if float(_invites[invite_id].expires) <= now:
			_invites.erase(invite_id)


# --- News --------------------------------------------------------------------

## Server news first, then the game's own.
func news() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(server_news)
	out.append_array(GAME_NEWS)
	return out


## Reads extra news from a JSON file: an array of {"date", "title", "body"}.
## A server operator drops it in the accounts folder as `news.json`.
func load_server_news(path: String) -> void:
	server_news.clear()
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_ARRAY:
		push_warning("SocialService: %s is not a list of news" % path)
		return
	for entry: Variant in data:
		if typeof(entry) == TYPE_DICTIONARY and entry.has("title"):
			server_news.append({"date": str(entry.get("date", "")).left(20),
					"title": str(entry.title).left(80), "body": str(entry.get("body", "")).left(600)})


# --- Snapshot ----------------------------------------------------------------

## What a client's phone shows. Safe to send over the network.
## contacts: [{id, name, online, where, saved, blocked, muted}], online players first.
## messages: never one from someone this player muted.
## muted: account ids this player muted (`NetSession.has_muted` on a client).
## messages: [{id, from, from_name, to, to_name, text, time}], oldest first.
## invites: open invites to this player.
## recent: people met in the last few lives (`_recent_entries`), the Recent tab.
func snapshot(account_id: String, now := -1.0) -> Dictionary:
	var record := _record(account_id)
	var contacts: Array[Dictionary] = []
	var listed := {}
	for other: String in online_ids():
		if other != account_id and other not in record.blocked:
			listed[other] = true
			contacts.append(_contact_entry(record, other))
	for other: String in record.contacts:
		if not listed.has(other):
			listed[other] = true
			contacts.append(_contact_entry(record, other))
	for other: String in record.blocked + record.muted:
		if not listed.has(other):
			listed[other] = true
			contacts.append(_contact_entry(record, other))
	var messages: Array[Dictionary] = []
	for message: Dictionary in record.log:
		if not message.get("hidden", false) and str(message.get("from", "")) not in record.muted:
			messages.append(message.duplicate(true))
	return {
		"account_id": account_id,
		"contacts": contacts,
		"messages": messages,
		"muted": record.muted.duplicate(),
		"invites": invites_for(account_id, now),
		"news": news(),
		"squad": _squad_entry(account_id),
		"recent": _recent_entries(record),
	}


## The squad as the phone shows it: its members (the leader first), each
## with where they are; {} when not in one.
func _squad_entry(account_id: String) -> Dictionary:
	var members := squad_members(account_id)
	if members.is_empty():
		return {}
	var shown: Array[Dictionary] = []
	for member: String in members:
		shown.append({"id": member, "name": name_of(member), "online": _online.has(member),
				"where": where(member), "world": world_of(member), "leader": member == members[0]})
	return {"id": squad_of(account_id), "members": shown}


func _contact_entry(record: Record, other: String) -> Dictionary:
	var online := _online.has(other)
	var shown: String = _online[other].name if online else str(record.names.get(other, other))
	# Which world, only to friends and squadmates (`are_friends`).
	var close := online and (are_friends(record.id, other) or (squad_of(other) != "" and squad_of(other) == squad_of(record.id)))
	return {"id": other, "name": shown, "online": online, "where": where(other),
			"world": world_of(other) if close else "", "friend": are_friends(record.id, other),
			"squad": squad_of(other) != "" and squad_of(other) == squad_of(record.id),
			"saved": other in record.contacts, "blocked": other in record.blocked,
			"muted": other in record.muted}


# --- Requests ----------------------------------------------------------------

## In `run`'s "tell": everyone online sees something new (who is online).
const EVERYONE := "*"

## One request, as a session passes it on, so a server that keeps its own
## records and the account service run the very same thing. `action` and its
## `args`:
##   "online" [shown name, where, seat], "offline" [seat], "where" [where, seat]
##   "message" [to, text]
##   "invite" [to, kind, world id]
##   "answer" [invite id, accept]
##   "contact" ["add" / "remove" / "block" / "unblock" / "mute" / "unmute", other]
##   "report" [other, reason]
##   "squad" ["leave"]
##   "visit" [owner]: drop in on a squadmate's base without an invite
##   "life" []: a life started in a world (`start_life`)
##   "met" [other, how]: the world's server saw them meet (`met`)
## Returns the call's own answer ("ok", "error", and what it made) plus
##   "tell": the account ids whose `snapshot` changed (`EVERYONE` for all), and
##   "notices": account id -> lines to show them now.
func run(action: String, account_id: String, args: Array) -> Dictionary:
	var result := _fail("That did not work.")
	var tell: Array[String] = [account_id]
	var notices := {}
	if account_id == "":
		pass
	elif action == "online" and _are(args, [TYPE_STRING, TYPE_STRING, TYPE_STRING]):
		player_online(account_id, str(args[0]).left(64), str(args[1]).left(16), str(args[2]).left(96))
		result = {"ok": true}
		tell = [EVERYONE]
	elif action == "offline" and _are(args, [TYPE_STRING]):
		result = {"ok": true}
		tell.clear()
		if player_offline(account_id, str(args[0]).left(96)):
			tell = [EVERYONE]
	elif action == "where" and _are(args, [TYPE_STRING, TYPE_STRING]):
		set_where(account_id, str(args[0]).left(16), str(args[1]).left(96))
		result = {"ok": true}
		tell = [EVERYONE]
	elif action == "message" and _are(args, [TYPE_STRING, TYPE_STRING]):
		var to := str(args[0]).left(64)
		result = send_message(account_id, to, str(args[1]).left(MAX_MESSAGE * 2))
		if result.ok and to == SQUAD_CHAT:
			for member: String in result.get("members", []):
				if member != account_id:
					tell.append(member)
					notices[member] = ["[Squad] %s: %s" % [result.message.from_name, result.message.text]]
		elif result.ok and not result.get("muted", false):
			tell.append(to)
			notices[to] = ["%s: %s" % [result.message.from_name, result.message.text]]
	elif action == "invite" and _are(args, [TYPE_STRING, TYPE_STRING, TYPE_STRING]):
		var to := str(args[0]).left(64)
		result = invite(account_id, to, str(args[1]).left(16), str(args[2]).left(32))
		if result.ok:
			tell.append(to)
			notices[account_id] = ["Invite sent to %s." % name_of(to)]
			notices[to] = [invite_text(result.invite)]
	elif action == "answer" and _are(args, [TYPE_INT, TYPE_BOOL]):
		result = answer_invite(account_id, int(args[0]), bool(args[1]))
		if result.ok:
			notices[str(result.invite.from)] = ["%s %s your invite." % [name_of(account_id),
					"accepted" if args[1] else "declined"]]
			if args[1] and result.invite.kind == "squad":
				# Everyone in the squad sees who is in it now.
				tell = [EVERYONE]
	elif action == "contact" and _are(args, [TYPE_STRING, TYPE_STRING]):
		var other := str(args[1]).left(64)
		match str(args[0]):
			"add": result = add_contact(account_id, other)
			"remove": result = remove_contact(account_id, other)
			"block": result = block(account_id, other)
			"unblock": result = unblock(account_id, other)
			"mute": result = mute(account_id, other)
			"unmute": result = unmute(account_id, other)
	elif action == "report" and _are(args, [TYPE_STRING, TYPE_STRING]):
		var other := str(args[0]).left(64)
		result = report(account_id, other, str(args[1]).left(16))
		if result.ok:
			notices[account_id] = ["Report on %s sent. Thank you." % name_of(other)]
	elif action == "visit" and _are(args, [TYPE_STRING]):
		var owner := str(args[0]).left(64)
		result = visit(account_id, owner)
		tell.clear()
		if result.ok:
			notices[owner] = ["%s is coming over to your base." % name_of(account_id)]
	elif action == "life" and args.is_empty():
		start_life(account_id)
		result = {"ok": true}
		tell.clear()
	elif action == "met" and _are(args, [TYPE_STRING, TYPE_STRING]):
		var changed := met(account_id, str(args[0]).left(64), str(args[1]).left(16))
		result = {"ok": true}
		if not changed:
			tell.clear()
	elif action == "squad" and _are(args, [TYPE_STRING]) and str(args[0]) == "leave":
		var was := squad_of(account_id)
		var left := leave_squad(account_id)
		result = {"ok": true} if was != "" else _fail("You are not in a squad.")
		for member: String in left:
			tell.append(member)
			notices[member] = ["%s left the squad." % name_of(account_id)]
	result["tell"] = tell
	result["notices"] = notices
	return result


## What an invite says to whoever gets it.
static func invite_text(made: Dictionary) -> String:
	if made.get("kind", "") == "squad":
		return "%s invites you to their squad." % made.get("from_name", "Someone")
	if made.get("kind", "") == "base":
		return "%s invites you to their home base." % made.get("from_name", "Someone")
	var world := Worlds.get_world(str(made.get("world_id", "")))
	return "%s invites you to %s." % [made.get("from_name", "Someone"), world.display_name if world else "their raid"]


static func _are(args: Array, types: Array) -> bool:
	if args.size() != types.size():
		return false
	for i in types.size():
		if typeof(args[i]) != types[i]:
			return false
	return true


# --- Storage -----------------------------------------------------------------

func _record(account_id: String) -> Record:
	if _records.has(account_id):
		return _records[account_id]
	var record := Record.new()
	record.id = account_id
	var path := _path_for(account_id)
	if persist and SafeFile.exists(path):
		var data: Variant = SafeFile.read_json(path)
		if typeof(data) == TYPE_DICTIONARY and str(data.get("id", "")) == account_id:
			record.load_dict(data)
		else:
			push_warning("SocialService: %s is unreadable" % path)
	_records[account_id] = record
	return record


func _path_for(account_id: String) -> String:
	return save_dir.path_join(account_id + ".json")


func _save(record: Record) -> void:
	if persist:
		SafeFile.write(_path_for(record.id), JSON.stringify(record.to_dict(), "\t"))


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
