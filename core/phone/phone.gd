extends CanvasLayer
## The phone every player carries. It is the game's menu: open it with P in
## the hub or in a raid to reach other players, answer invites, read the
## news, try on clothes in front of a mirror, look up the controls and change
## settings.
##
## Going online lives here too: the Servers app hosts a server on this
## computer, joins a friend's by its address, and leaves the one you are on.
##
## It is a real thing in the world, not a panel over the screen: a rugged
## slab of a handheld (`core/phone/handheld.gd`) that your
## character's own right hand closes round and raises (`ActorCommand.phone`),
## so first person, third person, other players and a mirror all see the
## same device in the same hand, and only the camera differs. You click on
## its face. The screen is a `SubViewport` with the device's frame and chin
## keys, a home screen of live readouts and app icons, and the page an app
## draws on. With no hand to hold it (a headless test) the same screen
## shows flat.
##
## It is a view. Online it shows the `NetSession.social_state` the server
## sent and turns taps into requests (`send_message`, `send_invite`,
## `answer_invite`, `change_contact`); it never decides anything itself.
## Offline it still has news and settings.
##
## Load with `const PhoneScript := preload("res://core/phone/phone.gd")`.

## The phone opened or closed. `Main` uses it to free the mouse and to stop
## your character while you look at the screen.
signal opened_changed(open: bool)
## A setting changed (see `GameSettings`). `Main` pushes it into the raid view.
signal settings_changed
## DEV MODE: dev mode or one of its cheats was switched (`core/dev/dev_mode.gd`).
signal dev_mode_changed
signal quit_requested
## The Mirror app was opened (true) or left (false). `Main` stands a mirror
## in front of the player while it is up (`core/visual/mirror.gd`).
signal mirror_changed(up: bool)
## In the dressing room (`dressing`), the mouse dragged this many pixels
## across off the hologram: `Main` turns the camera round the body.
signal dressing_dragged(pixels: float)
## The phone came up into the hand (true) or went down (false) while it
## stays open: the Mirror app lowers it so the mirror shows the whole kit
## (`mirror_lowered`). `Main` passes it on as `PlayerController.phone_out`.
signal held_changed(held: bool)
## A view setting's slider is being dragged (true) or let go (false):
## `Main` has the view show itself as it really is meanwhile
## (`PlayerController.phone_preview`), so the change is seen live.
signal preview_changed(on: bool)
## The new player's tour was asked to stop ("skip") or start over ("replay")
## from Settings. `Main` runs the tour (`Onboarding`).
signal tour_requested(action: String)
## The Servers app asks `Main` to go online: start a server on this computer
## that runs every world and head out to it, join the server at `address`
## ("host" or "host:port"), or leave the server you are on.
signal host_requested
signal join_requested(address: String)
## Servers app: join the server at `address` with this account's recovery
## `code`, moving the account to this computer (`NetSession.recovery`).
signal recover_requested(address: String, code: String)
signal leave_server_requested
## Contacts' Join (a friend's or squadmate's world, `SocialService.world_of`):
## `Main.join_world` takes you there the way a squad portal would.
signal join_world_requested(world_id: String)
## Contacts' "Heading out now" Join: walk to that world's gate console in
## the Concourse (docs/solo-and-community.md 2.3).
signal muster_walk_requested(world_id: String)
## The Servers app asks `Main` to restart into a downloaded update. Online
## that means leaving the server first, which `Main` refuses out in a world.
signal update_restart_requested
## The Report app asks `Main` to send a bug report of what the player
## wrote (`BugReport`); `Main` answers with `set_report_status`.
signal report_requested(text: String)
## DEV MODE: the Console app asks `Main` to run a typed command
## (`DevConsole`); `Main` answers with `add_console_lines`.
signal console_command(line: String)

const SocialService := preload("res://core/social/social_service.gd")
const StashService := preload("res://core/account/stash_service.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const DevMode := preload("res://core/dev/dev_mode.gd")  # DEV MODE
const UiTheme := preload("res://core/visual/ui_theme.gd")
const CharacterPanel := preload("res://core/ui/character_panel.gd")
const LookPictures := preload("res://core/ui/look_pictures.gd")
const Human := preload("res://core/visual/human.gd")
const RaceLeague := preload("res://core/race/race_league.gd")
const Contracts := preload("res://core/economy/contracts.gd")

const MirrorScript := preload("res://core/visual/mirror.gd")
const Handheld := preload("res://core/phone/handheld.gd")

const APPS := ["contacts", "messages", "invites", "news", "servers", "mirror", "notes", "settings", "racing", "report",
		"console"]  # DEV MODE: "console"
const APP_NAMES := {"contacts": "Contacts", "messages": "Messages", "invites": "Invites",
		"news": "News", "racing": "Racing", "servers": "Servers", "notes": "Notes", "mirror": "Mirror",
		"settings": "Settings", "report": "Report a bug", "console": "Dev console"}
## The names under the home screen's icons, in the order they stand there:
## people first, then going online, then the rest.
const NAV_NAMES := {"contacts": "Contacts", "messages": "Messages", "invites": "Invites",
		"news": "News", "racing": "Racing", "servers": "Servers", "notes": "Notes", "mirror": "Mirror",
		"settings": "Settings", "report": "Report", "console": "Console"}
## The screen's colours: the dark glass, the panels on it, and the dimmer
## ink for secondary text. The device's body is gunmetal.
const SCREEN_BG := Color(0.035, 0.04, 0.047)
const PANEL_BG := Color(0.06, 0.065, 0.075, 0.92)
const DIM_INK := Color(0.62, 0.62, 0.6)
const CASE_COLOR := Color(0.12, 0.122, 0.13)
## The approved palette (Caleb's): cyan for the device's systems (edges,
## headings, switches, links), amber only for marks that ask for you (an
## unread count, the notice light, a key waiting to be pressed) and red for a
## warning (an error, a blocked player). Nothing else is coloured.
const SYS := UiTheme.SYSTEM
const MARK := UiTheme.ACCENT
const WARN := Color(1.0, 0.29, 0.227)
## A dark fill with a little of the cyan in it, for a hovered or pressed
## control.
const SYS_HOVER := Color(0.05, 0.11, 0.14)
const SYS_PRESSED := Color(0.06, 0.2, 0.26)
## The Settings app's tabs, in order, and their names. "dev" is only shown
## where dev mode is available (DEV MODE).
## The display settings come first (Caleb's call): fullscreen and the
## picture are what a player looks for.
const SETTINGS_TABS := ["view", "input", "system", "dev"]
const NEWS_TABS := ["updates", "roadmap"]
const NEWS_TAB_NAMES := {"updates": "Updates", "roadmap": "Roadmap"}
## Contacts' tabs: everyone on the server and saved, and the people you met
## in your last few lives (`SocialService.MET_HOWS`).
const CONTACTS_TABS := ["people", "recent"]
const CONTACTS_TAB_NAMES := {"people": "People", "recent": "Recent"}
const SETTINGS_TAB_NAMES := {"input": "Input", "view": "View", "system": "System", "dev": "Dev"}
## The home screen, which is not an app of its own.
const HOME := "home"

## The Controls app: what every key does, in sections. Each row is
## [what it does, the keys]. `{action}` in the keys is replaced by whatever is
## bound to that input action right now (`key_name`), so the list follows the
## input map, rebinding included. Anything else is shown as written (the
## mouse, Esc, keys the code reads directly). Every action in `InputSetup`
## must appear here at least once; a test checks it.
const CONTROLS := [
	["ON FOOT", [
		["Move", "{move_forward} {move_left} {move_back} {move_right}"],
		["Look around", "Mouse"],
		["Sprint", "Hold {sprint}"],
		["Jump", "{jump}"],
		["Dash", "{dash}"],
		["Crouch or stand up (slower, quieter, steadier aim)", "{crouch}"],
		["Slide (while sprinting)", "{crouch}"],
		["First or third person", "{toggle_view}"],
	]],
	["FLYING: EVERY RIG", [
		["Dash the way you steer, on heat (in the air)", "{sprint} + {move_forward} {move_left} {move_back} {move_right}"],
		["Dash forward (in the air)", "Tap {sprint}"],
		["Hover (in the air; every rig)", "Hold {alt_fire}"],
		["The rig's special: the jetpack's hard burn, the boots' lunge, the wings' power dive", "{rig_special}"],
	]],
	["FLYING: JETPACK", [
		["Climb (in the air)", "Hold {jump}"],
		["Hover (in the air)", "Hold {alt_fire}"],
		["Cruise while hovering", "{move_forward} {move_left} {move_back} {move_right}"],
		["Coast down with the jets idle to cool", "Hold {crouch} while hovering"],
		["Boost head first, prone (Mk2)", "{sprint} in the air, hold to keep going"],
	]],
	["FLYING: THRUSTER BOOTS", [
		["Kick up and the way you steer (three reach a roof)", "{jump} in the air"],
		["Climb (in the air)", "Hold {jump}"],
		["Cruise high up, or skate low over the ground", "Hold {sprint} in the air"],
		["Afterburner lunge: a shove for whoever you hit", "{rig_special}"],
	]],
	["FLYING: GLIDE WINGS", [
		["Launch", "{jump} in the air"],
		["Glide (while falling; let go to fold the wings)", "Hold {jump}"],
		["Dive for speed", "Hold {move_forward}"],
		["Pull up and climb on your speed", "Hold {move_back}"],
		["Steer: the wings bank round onto where you look", "Mouse"],
		["Free look (wings and a jetpack boost fly straight on)", "Hold {free_look}"],
		["Bank round harder", "{move_left} / {move_right}"],
		["Boost ahead the way you face", "{sprint}"],
		["Airbrake", "Hold {crouch}"],
		["Boost upward (pulled up)", "Hold {move_back}, then {sprint}"],
		["Hover on flaps (indoors too), climbing on {jump}", "Hold {alt_fire} in the air"],
		["Power dive where you look; {jump} pulls out", "{rig_special} in the air"],
	]],
	["WEAPONS", [
		["Fire", "{fire}"],
		["Aim down sights", "Hold {alt_fire}"],
		["Reload", "{reload}"],
		["Primary / sidearm / melee", "{weapon_1} {weapon_2} {weapon_3}, or the wheel (watch down)"],
		["Heavy weapon, from the watch's chamber", "{weapon_4}"],
		["Put away, or draw again", "{holster}"],
		["Inspect what is in your hand (hold to turn it yourself)", "{inspect}"],
		["Use a medkit", "{heal}"],
		["Use your ability", "{ability}"],
		["Use your helmet's visor (zoom, scan, thermal)", "{visor}, again to step or turn off"],
		["Take your helmet off and clip it to your hip, or put it back on", "{helmet}"],
		["Switch the lamp on your helmet on or off", "{lamp}"],
	]],
	["MELEE", [
		["Light attack (combo)", "Tap {fire}"],
		["Heavy attack (a dive slam in the air)", "Hold {fire}"],
		["Parry", "{alt_fire} just before a hit"],
		["Block cheaply", "{alt_fire} a moment before a hit"],
		["Hold the guard (drains stamina)", "Hold {alt_fire}"],
		["Feint a heavy (cancel it into a guard)", "{alt_fire} early in its windup"],
		["Kick: breaks a held guard, loses to a swing", "{kick}"],
		["The weapon's ability (pound, shadow step, counter, hook, vault, trip), then a cooldown", "{weapon_ability}"],
		["Dodge: a roll on the ground, a dash in the air; swings pass through", "{dash}"],
	]],
	["WATCH", [
		["Raise or lower the watch", "{check_wrist}"],
		["Move across the watch's icons and tabs (watch up)", "Mouse wheel"],
		["Open an icon's list: weapons, toy vehicles, artifacts, portals (watch up)", "{fire}"],
		["Pick from an opened list (watch up)", "Mouse wheel"],
		["Close the list, back to the icons (watch up)", "{alt_fire}"],
		["Draw the picked weapon, summon it out of your pack, or put on a helmet or armor from it (watch up)", "{fire}"],
		["Take the toy in your hand (watch up)", "{fire}"],
		["Throw the toy, or put it back", "{fire}, or {alt_fire}"],
		["Pack the bike you look at (watch up)", "{fire}"],
		["Use your artifact (watch up, on the artifact icon)", "{fire}"],
		["Ping where you look for your squad (watch up, on the ping icon)", "{fire}"],
		["Emote: wave, salute, sit and more (watch up, Status tab, on the emote icon); move to stop", "{fire}"],
		["Emote wheel: hold, point with the mouse, let go to play (tap to keep it up, click to play)", "{emote_wheel}"],
		["Play the emote last picked, or stop it", "{quick_emote}"],
		["Raise the watch straight onto the map, or lower it", "{watch_map}"],
		["Ping where you look for your squad, watch down", "{ping}"],
	]],
	["VEHICLES", [
		["Get on or off", "{interact}"],
		["Throttle / brake or reverse", "{move_forward} / {move_back}"],
		["Steer", "{move_left} / {move_right}"],
		["Boost", "{sprint}"],
		["Handbrake: drift a corner (let go on the throttle for a burst)", "Hold {jump}"],
	]],
	["IN THE WORLD", [
		["Loot, use a console or a doorway", "{interact}"],
		["Scoreboard", "Hold {scoreboard}"],
		["Sign out and go home (10 s, out of a fight)", "{sign_out}"],
		["After dying: drop back in", "{redeploy}"],
		["After dying: pick where to land", "1 to 9"],
		["After dying: go home", "{sign_out}"],
	]],
	["PHONE AND MOUSE", [
		["Open or close the phone", "{phone}"],
		["Open the phone at your squad's chat (Messages with no squad)", "{squad_chat}"],
		["Open the phone at Contacts: friends, your squad, invites", "{friends}"],
		["Open the phone at Settings, or close it; step back from a console", "Esc"],
		["Mirror app: the phone goes down so the mirror shows your whole kit; bring it back up", "Click, right click or Esc"],
		["Mirror app: wheel to a row, click it, wheel through it; right click to go back", "Wheel, clicks"],
		["Mirror app: choose a row, then scroll it", "Arrows or W A S D"],
	]],
]

## Settings › Input's key list: every action once, in groups, with the
## name a player reads (Caleb: "easy to read and adjust"). `CONTROLS` stays
## as the how-to-play guide folded away under it.
const KEY_GROUPS := [
	["MOVEMENT", [
		["move_forward", "Move forward"], ["move_back", "Move back"],
		["move_left", "Move left"], ["move_right", "Move right"],
		["sprint", "Sprint"],
		["jump", "Jump"],
		["crouch", "Crouch or slide"],
		["dash", "Dash or dodge"],
		["free_look", "Free look"],
		["toggle_view", "Switch view"],
	]],
	["COMBAT", [
		["fire", "Fire or attack"],
		["alt_fire", "Aim or guard"],
		["reload", "Reload"],
		["weapon_1", "Primary"], ["weapon_2", "Sidearm"],
		["weapon_3", "Melee weapon"], ["weapon_4", "Heavy weapon"],
		["holster", "Holster"],
		["inspect", "Inspect"],
		["heal", "Medkit"],
		["ability", "Ability"],
	]],
	["MELEE", [
		["kick", "Kick"],
		["weapon_ability", "Weapon ability"],
	]],
	["GEAR", [
		["rig_special", "Flight rig special"],
		["visor", "Visor"],
		["helmet", "Helmet"],
		["lamp", "Helmet lamp"],
	]],
	["WATCH AND PHONE", [
		["check_wrist", "Watch"],
		["watch_map", "Watch map"],
		["ping", "Ping"],
		["emote_wheel", "Emote wheel"],
		["quick_emote", "Last emote"],
		["phone", "Phone"],
		["squad_chat", "Squad chat"],
		["friends", "Contacts"],
	]],
	["WORLD AND VEHICLES", [
		["interact", "Use or loot"],
		["scoreboard", "Scoreboard"],
		["sign_out", "Sign out"],
		["redeploy", "Drop back in"],
	]],
]

## The screen's pixels, the hardware round it included: the frame, the
## corner screws and the chin with its two buttons are drawn on the same
## viewport, so the whole face is one picture and one place to click.
var screen_size := Vector2i(480, 800)
## Text on the screen is drawn this much bigger than the sizes the apps ask
## for, so it still reads with the device held small and low.
var text_scale := 1.8
## Where the glass sits inside the frame (left, top, right, bottom, pixels).
var glass_inset := Vector4(22, 44, 22, 104)
## Seconds a pop-up stays on screen.
var notice_seconds := 4.5
## Seconds the pop-up that an update is waiting stays up.
var update_notice_seconds := 9.0
## Pop-ups come one at a time, in the order they were sent: one that
## arrives while another is up waits its turn (`show_notice`). At most
## this many wait; past it the oldest plain one is dropped.
var notices_kept := 4
## While true (the screen covered between places) the pop-up up now keeps
## its time and nothing new comes up, so nothing is shown to nobody.
var notices_paused := false

## The online session, or null when playing solo.
var net: NetSession
var is_open := false
var app := HOME
## Tests set this: a headless run has no real mouse mode to capture.
var mouse_in_world := false
## The contact whose conversation is open in Messages, or "".
var chat_with := ""
## The contact whose card shows the report reasons ("" for none).
var reporting := ""
## The person whose row is open on everything you can do with them, in
## Contacts ("" for none): a row shut shows one button (`_person`).
var person_open := ""
## The row just opened is to be scrolled into view, once.
var _show_open := false
## The update opened in News, by title: the others show only their headline.
var news_open := ""
## The faces this phone has seen (`Faces`), for the portraits in its lists.
var faces := Faces.new()
## Contact id -> newest message id (in your own log) you have seen.
var read_upto := {}
## News titles seen, so new ones get a badge.
var news_seen := {}
## The customizer's choices (the hub's `CharacterPanel`), which the Mirror
## app scrolls through. Set with `set_wardrobe`.
var wardrobe: CharacterPanel
## True while a mirror stands in the world for the Mirror app.
var mirror_up := false
## True while the Mirror app is a dressing room instead (third person,
## Caleb's pick): the camera stands in front of you, the phone stays up with
## its hologram beside you, and a drag off the hologram turns the view round
## you (`dressing_dragged`) instead of putting the phone away. Set by `Main`.
var dressing := false
var _dragging := false
## The choice the Mirror app's keys move (an index of `wardrobe.pick_keys()`).
var mirror_row := 0
## Messages kept on this phone only, offline too: the new player's handler
## (`Onboarding.HANDLER_ID`). Each like a server message: {id, from,
## from_name, to, to_name, text, time}. `Main` fills it.
var local_messages: Array[Dictionary] = []
## Contact id -> shown name, for the senders of `local_messages`.
var local_names := {}
## Whether the Settings app offers to skip the tour (it is running) or to
## play it again. `Main` sets it.
var tour_running := false

## The power button (status bar, on every page) and Settings' Quit button
## take two taps: the first says what quitting does here, the second
## within `quit_confirm_time` seconds asks to quit (`quit_requested`).
var quit_confirm_time := 4.0
## Says what quitting would do to your gear where you are, set by the game
## (`Main.quit_note`); "" when nothing is at stake.
var quit_note_for: Callable
var _quit_armed_until := 0
## True while that row is open (like a watch icon, Caleb's call): the wheel
## then turns through its options instead of moving between rows. A click
## on a row opens it, a right click closes it.
var mirror_picking := false
## What the last tap on a saved look had to say, and whether the look worn
## is one tap from being removed.
var mirror_note := ""
var mirror_removing := false
## True while the Mirror app has the phone lowered (Caleb's call): opening
## it puts the phone down so the mirror shows the whole kit, the hand
## included, and a click, a right click or Esc brings it back up. The phone
## stays open meanwhile (the character still stands, the mouse stays free);
## only the hand lowers it (`held`, `ActorCommand.phone`), so every view
## and everyone else sees the same.
var mirror_lowered := false
## True while a slider whose setting previews live is dragged (Caleb's ask,
## `GameSettings.SCHEMA`'s "preview"): the view stops zooming in on the phone
## and reading it from close, so the field of view and the camera are seen as
## they will be (`preview_changed`).
var previewing := false
## The slider being dragged with the view previewing, and how much its
## value moves for each pixel the mouse moves across the game's screen,
## measured as the drag starts: the phone moves in the view while it
## previews, so the drag follows the mouse's motion, not where it points.
var _drag_slider: HSlider
var _drag_per_pixel := 0.0

## The screen's 2D viewport: everything on the phone draws here.
var _screen: SubViewport
var _status: Label
var _who: Label
var _bars: SignalBars
var _home: Control
var _page: Control
var _title: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _dock: VBoxContainer
## The row the page scrolls to once laid out (`_keep_in_view`).
var _follow: Control
## How much of the rows round the followed one stays in view, in pixels.
const FOLLOW_MARGIN := 40.0
## How wide a saved look's picture is on the Mirror app's page, in pixels.
const SAVED_WIDE := 61.0
var _icons := {}
## The home screen's live readings ("link", who is about; "news", the one
## thing most worth a look, and where a tap on it goes).
var _readouts := {}
var _top_opens := Callable()
## The Settings app's open tab (`SETTINGS_TABS`) and the row of tabs.
var settings_tab := "view"
## The News app's open tab (`NEWS_TABS`): the updates, or the roadmap.
var news_tab := "updates"
## The Contacts app's open tab (`CONTACTS_TABS`).
var contacts_tab := "people"
## The Notes app: the found note being read (its id in a world's
## `lore.json`), or "" for the list of them.
var note_open := ""
var _tabs: HBoxContainer
var _chassis: Control
## Who holds this phone (your own actor, `set_holder`): their character's
## hand holds the handheld (`ActorSkin.handheld`) and its face shows this
## screen. Null in a test with no world.
var holder: Node3D
## The face of the handheld being held now, where clicks land, or
## null (then the screen shows flat, as with no world at all).
var _device: MeshInstance3D
## The material that puts this screen on the handheld's face.
var _face_mat: StandardMaterial3D
## Third person: the screen thrown up off the handheld as a hologram beside
## the character, square to the camera (`HoloScreen`), where it is read and
## clicked. Null until built.
var projection: HoloScreen
## Without a camera: the screen shown flat.
var _flat: TextureRect
## 0 put away, 1 held up.
var _raise := 0.0
var _notice_panel: PanelContainer
## The pop-up's hologram while the phone is away (`NoticeHolo`).
var notice_holo: NoticeHolo
var _glass: Control
## Unread messages or open invites, kept by `refresh` for the chin's light.
var _news_waiting := false
var _notice_label: Label
var _notice_left := 0.0
## The key of the pop-up up now ("" for a plain one) and those waiting
## ({"text", "seconds", "key"}), oldest first.
var _notice_key := ""
var _notice_queue: Array[Dictionary] = []
var _error: Label
var _compose: LineEdit
var _mirror_was_up := false
## The handheld left out of first person's camera while the Mirror app's
## mirror is up (`_keep_device_from_eyes`).
var _device_hidden: Node3D
var _device_from_eyes := false
## The Servers app: the line `Main` gives on going online (connecting, what
## went wrong; `set_link_status`), and where the link leads ("your own
## server" or the address joined), set by `Main` as it connects.
var link_status := ""
var link_where := ""
## The Servers app: a server turned this game away as out of date, so the
## app offers the latest build (`NetSession.UPDATE_URL`).
var update_needed := false
## Whether to keep the update's news for later: `Main` answers true while
## the player is out in a world where a pop-up could cost them a fight. Unset,
## nothing holds it back.
var update_hold := Callable()
## The state an update was last told in ("" none), and whether its news is
## held back until the player is somewhere quiet (`remind_update`).
var _told_update := ""
var _update_owed := false
## The Servers app: a friend's server showed a different certificate from
## the one this game remembered (`NetSession.identity_changed`, plus the
## "address" to join again). The app warns and lets the player trust it.
## Official servers never get here: they use real certificates.
var server_changed := {}
## The Servers app's address field, and which of its fields had the keys, so
## a redraw keeps your typing.
var _address_edit: LineEdit
var _address_draft := ""
## The Servers app: the recovery code being typed to move an account here,
## and the code the server last made for the account you are signed in to
## (shown until you leave), or why it could not.
var _recovery_edit: LineEdit
var _recovery_draft := ""
var recovery_shown := ""
var recovery_error := ""
## The Report app: what is being written, and how the last report went.
var _report_draft := ""
## DEV MODE: the Console app's draft, what it has printed and the commands
## typed, newest last.
var _console_draft := ""
var console_lines: Array[String] = []
var console_history: Array[String] = []
var _console_back := 0
const CONSOLE_KEPT := 60
## DEV MODE: one tap runs these on the Console app.
const CONSOLE_QUICK := ["help", "where", "bots 5", "clear", "war 1", "war 0", "storm here", "storm stop",
		"event warlord", "event end", "shells", "skip all", "heal"]
var report_status := ""
var report_sending := false
var _link_focus := ""


func _ready() -> void:
	layer = 50
	GameSettings.ensure_loaded()
	_build_screen()
	_build_flat()
	_build_notice()
	for entry: Dictionary in SocialService.GAME_NEWS:
		news_seen[entry.title] = false
	_set_open(false)
	Updater.changed.connect(_on_update_changed)


## The game's updater moved on: the Servers app shows it, and an update
## that is now waiting on the player (downloaded, or needing a fresh install)
## buzzes the phone, or is kept for later while `update_hold` says so.
func _on_update_changed() -> void:
	if update_waiting() and Updater.state != _told_update:
		_told_update = Updater.state
		_update_owed = true
		remind_update()
	refresh(is_open and app == "servers")


## Whether an update waits on the player: downloaded and ready to go in, or
## one this install cannot take on its own.
static func update_waiting() -> bool:
	return Updater.state in ["ready", "reinstall", "stuck"]


## Tells the player an update is waiting, with a buzz and a pop-up, unless
## `update_hold` says not now. `Main` calls it whenever the player gets home
## or into a safe zone, so the news comes again until they act on it.
func remind_update() -> void:
	if not update_waiting():
		_update_owed = false
		return
	if update_hold.is_valid() and update_hold.call():
		_update_owed = true
		return
	_update_owed = false
	Sfx.play("phone_buzz")
	show_notice(update_notice(), update_notice_seconds, "update")


## Whether the update's news is being kept until the player is somewhere quiet.
func update_owed() -> bool:
	return _update_owed


## The pop-up's words for the update that is waiting.
static func update_notice() -> String:
	var newest := int(Updater.latest.get("build", 0))
	if Updater.state == "ready":
		return "Build %d is downloaded. Restart from the phone's Servers app to put it in." % newest
	return "Build %d is out and needs a fresh install. Get it from the phone's Servers app." % newest


## While the phone is out it has the mouse: a click on its screen lands on the
## screen, a click anywhere else puts it away. Keys go to the screen first,
## so typing a message works; one it does not use falls through to
## `_unhandled_input`.
func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if _capture_rebind(event):
		get_viewport().set_input_as_handled()
		return
	if mirror_lowered:
		_input_lowered(event)
		return
	if previewing and _drag_preview(event):
		return
	if event is InputEventMouse:
		var mouse := event as InputEventMouse
		var at := screen_point(mouse.position)
		get_viewport().set_input_as_handled()
		if mirror_open() and _mirror_mouse(mouse as InputEventMouseButton):
			return
		if dressing and mirror_open() and _dress_drag(mouse, at.x >= 0.0):
			return
		if at.x < 0.0:
			var button := mouse as InputEventMouseButton
			if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
				close()
			return
		var button := mouse as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_XBUTTON1:
			go_back()
			return
		var moved := mouse.duplicate() as InputEventMouse
		moved.position = at
		moved.global_position = at
		var motion := moved as InputEventMouseMotion
		if motion != null:
			# The motion in the phone's own pixels too, not the game
			# screen's: a slider, a scroll bar or a list dragged by it moves
			# with the cursor (Caleb: the sliders ran ahead of the mouse).
			var scale := screen_scale(mouse.position)
			motion.relative = motion.relative * scale
			motion.screen_relative = motion.screen_relative * scale
			motion.velocity = motion.velocity * scale
			motion.screen_velocity = motion.screen_velocity * scale
		_screen.push_input(moved, true)
	elif event is InputEventKey:
		_screen.push_input(event.duplicate(), true)
		if _screen.is_input_handled():
			get_viewport().set_input_as_handled()


## The dressing room: a left press off the hologram starts turning the view
## round you, the motion turns it, and letting go ends it. Returns true when
## the event was the drag's.
func _dress_drag(mouse: InputEventMouse, on_card: bool) -> bool:
	var button := mouse as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed and not on_card:
			_dragging = true
			return true
		if not button.pressed and _dragging:
			_dragging = false
			return true
	var motion := mouse as InputEventMouseMotion
	if motion != null and _dragging:
		dressing_dragged.emit(motion.relative.x)
		return true
	return false


## While a view setting's slider previews, the mouse's motion moves it and
## letting go ends the drag. Returns true when the event was the drag's.
func _drag_preview(event: InputEvent) -> bool:
	if _drag_slider == null or not is_instance_valid(_drag_slider):
		_end_preview()
		return false
	var motion := event as InputEventMouseMotion
	if motion != null:
		get_viewport().set_input_as_handled()
		# The phone moves in the view while it previews: each motion is
		# measured where the phone is now, so the knob stays under the
		# cursor; off the phone, at the rate measured as the drag began.
		var scale := screen_scale(motion.position, -1.0)
		if scale > 0.0:
			_drag_slider.value += motion.relative.x * scale * _drag_per_phone_pixel()
		else:
			_drag_slider.value += motion.relative.x * _drag_per_pixel
		return true
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
		# The slider let go of where the press began.
		get_viewport().set_input_as_handled()
		var release := button.duplicate() as InputEventMouseButton
		release.position = _drag_slider.get_global_rect().get_center()
		release.global_position = release.position
		_screen.push_input(release, true)
		_end_preview()
		return true
	return false


## How far the dragged slider's value moves for a pixel of the phone's
## screen: its range over its track.
func _drag_per_phone_pixel() -> float:
	return (_drag_slider.max_value - _drag_slider.min_value) / maxf(_drag_slider.size.x, 1.0)


## How many of the phone's pixels a pixel of the game's screen at `mouse`
## spans, measured across a few pixels round it; `miss` off the phone.
func screen_scale(mouse: Vector2, miss := 1.0) -> float:
	for reach: float in [8.0, -8.0]:
		var a := screen_point(mouse)
		var b := screen_point(mouse + Vector2(reach, 0.0))
		if a.x >= 0.0 and b.x >= 0.0:
			return absf(b.x - a.x) / absf(reach)
	return miss


## A view setting's slider was grabbed: the view previews until it is let go.
func _start_preview(slider: HSlider) -> void:
	_drag_slider = slider
	var mouse := get_viewport().get_mouse_position()
	var a := screen_point(mouse)
	var b := screen_point(mouse + Vector2(20.0, 0.0))
	var phone_pixels := (b.x - a.x) / 20.0 if a.x >= 0.0 and b.x >= 0.0 else 0.5
	_drag_per_pixel = (slider.max_value - slider.min_value) / maxf(slider.size.x, 1.0) * maxf(phone_pixels, 0.05)
	if not previewing:
		previewing = true
		preview_changed.emit(true)


func _end_preview() -> void:
	_drag_slider = null
	if previewing:
		previewing = false
		preview_changed.emit(false)


## While the Mirror app has the phone lowered the mouse only brings it back
## up (a click or a right click); the wheel waits, and Esc brings it up
## too. Other keys go on as usual (the Mirror app's keys still turn a row).
func _input_lowered(event: InputEvent) -> void:
	if event is InputEventMouse:
		get_viewport().set_input_as_handled()
		var button := event as InputEventMouseButton
		if button != null and button.pressed \
				and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			set_mirror_lowered(false)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		set_mirror_lowered(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phone"):
		toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("squad_chat"):
		shortcut("squad")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("friends"):
		shortcut("contacts")
		get_viewport().set_input_as_handled()
	elif is_open and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif not is_open and opens_on_escape(event):
		open("settings")
		get_viewport().set_input_as_handled()
	elif mirror_open() and event is InputEventKey and event.pressed and _mirror_key(event.keycode):
		get_viewport().set_input_as_handled()


## Esc in the world opens the phone at Settings. Only when nothing else has
## the mouse: a station, booth or shop shows the mouse and takes Esc for
## itself, so Esc there steps away as before.
func opens_on_escape(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE \
			and (mouse_in_world or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)


## The Mirror app's wheel and right click, wherever the mouse is, so the
## wheel never both scrolls the page and turns a row (Caleb's feedback): the
## wheel moves between the rows, stopping at the ends, until one is open
## (a click on it), then turns through its options; a right click closes
## it. Returns true when the press was the Mirror app's.
func _mirror_mouse(button: InputEventMouseButton) -> bool:
	if button == null or not button.pressed or wardrobe == null:
		return false
	var keys := wardrobe.pick_keys()
	if keys.is_empty():
		return false
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var steps := -1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if mirror_picking:
				mirror_step(keys[clampi(mirror_row, 0, keys.size() - 1)], steps)
			else:
				mirror_row = clampi(mirror_row + steps, 0, keys.size() - 1)
		MOUSE_BUTTON_RIGHT:
			if not mirror_picking:
				return false
			mirror_picking = false
		_:
			return false
	refresh()
	return true


## The Mirror app's keys: up and down (or W and S) pick a choice, left and
## right (or A and D) scroll through it.
func _mirror_key(key: Key) -> bool:
	var rows := wardrobe.pick_keys().size() if wardrobe != null else 0
	if rows == 0:
		return false
	match key:
		KEY_UP, KEY_W:
			mirror_row = posmod(mirror_row - 1, rows)
			mirror_picking = false
		KEY_DOWN, KEY_S:
			mirror_row = posmod(mirror_row + 1, rows)
			mirror_picking = false
		KEY_LEFT, KEY_A: mirror_step(wardrobe.pick_keys()[mirror_row], -1)
		KEY_RIGHT, KEY_D: mirror_step(wardrobe.pick_keys()[mirror_row], 1)
		_: return false
	refresh()
	return true


func _process(delta: float) -> void:
	_tick_notice(delta)
	_show_notice_holo()
	if _chassis != null:
		(_chassis as Chassis).lit = _notice_left > 0.0 or _news_waiting
	if is_open:
		_update_status()
		_keep_in_view()
	_hold(get_viewport().get_camera_3d())


## The pop-up as a hologram beside you while the phone is away and you
## have a body to stand it by; on the glass's banner otherwise.
func _show_notice_holo() -> void:
	if notice_holo == null:
		return
	var shown := _notice_panel.visible and not is_open and holder != null and is_instance_valid(holder) \
			and holder.is_inside_tree() and holder.has_method("get_eye_position") \
			and DisplayServer.get_name() != "headless"
	notice_holo.visible = shown
	if shown:
		notice_holo.show_text(_notice_label.text, _notice_panel.modulate.a, holder, get_viewport().get_camera_3d())


# ----------------------------------------------------------------- state ----

## Connects the phone to an online session, or `null` for solo play.
func set_session(session: NetSession) -> void:
	if net != null and is_instance_valid(net):
		for pair: Array in [[net.social_changed, _on_social_changed], [net.social_notice, show_notice],
				[net.social_error, _on_social_error], [net.tree_exiting, _on_session_gone],
				[net.recovery_code_received, _on_recovery_code]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])
	net = session
	chat_with = ""
	recovery_shown = ""
	recovery_error = ""
	if net != null:
		net.recovery_code_received.connect(_on_recovery_code)
		net.social_changed.connect(_on_social_changed)
		net.social_notice.connect(show_notice)
		net.social_error.connect(_on_social_error)
		net.tree_exiting.connect(_on_session_gone)
	refresh()


## Connects the Mirror app to the customizer's choices.
func set_wardrobe(panel: CharacterPanel) -> void:
	if wardrobe != null and is_instance_valid(wardrobe) and wardrobe.changed.is_connected(_on_wardrobe_changed):
		wardrobe.changed.disconnect(_on_wardrobe_changed)
		wardrobe.tried.disconnect(_on_wardrobe_changed)
	wardrobe = panel
	if wardrobe != null:
		wardrobe.changed.connect(_on_wardrobe_changed)
		wardrobe.tried.connect(_on_wardrobe_changed)
	refresh()


func _on_wardrobe_changed(_appearance := {}) -> void:
	mirror_note = ""
	mirror_removing = false
	if mirror_open():
		# Deferred: the change may come from a row that the redraw frees.
		refresh.call_deferred()


## True while the phone is out on the Mirror app.
func mirror_open() -> bool:
	return is_open and app == "mirror"


## The Mirror app's rows that change the face: choosing one brings the view
## in close on it (`PlayerController.mirror_focus`), in the mirror and the
## dressing room alike.
const FACE_PICKS := ["style", "facial", "hair", "eyes"]


## True while the Mirror app's chosen row is one of the face's.
func mirror_on_face() -> bool:
	if not mirror_open() or wardrobe == null:
		return false
	var keys := wardrobe.pick_keys()
	return not keys.is_empty() and keys[clampi(mirror_row, 0, keys.size() - 1)] in FACE_PICKS


## `Main` reports whether a mirror could stand in front of the player.
## The phone stays up with its screen thrown beside your reflection, as the
## third-person dressing room shows it (Caleb's comparison of the two: the
## phone going down left half the view empty and nothing to choose from);
## the app's button puts it down to see the whole kit.
func set_mirror_up(up: bool) -> void:
	mirror_up = up
	if not up:
		set_mirror_lowered(false)
	if mirror_open():
		refresh()


## Lowers the phone to look in the mirror (true) or brings it back up.
## Only with the Mirror app open and its mirror standing.
func set_mirror_lowered(down: bool) -> void:
	down = down and mirror_open() and mirror_up
	if down == mirror_lowered:
		return
	var was_held := held()
	mirror_lowered = down
	if was_held != held():
		held_changed.emit(held())


## True while the phone is up in the hand: open, and not lowered for the
## mirror. What the character shows (`PlayerController.phone_out`).
func held() -> bool:
	return is_open and not mirror_lowered


## Scrolls one choice of the look, from what the player owns.
func mirror_step(key: String, steps: int) -> void:
	if wardrobe != null:
		wardrobe.step(key, steps)
		var keys := wardrobe.pick_keys()
		if key in keys:
			mirror_row = keys.find(key)


## Tells `Main` when the Mirror app comes up or goes away, and clears the
## shade so the mirror can be seen.
func _sync_mirror() -> void:
	var up := mirror_open()
	if not up:
		set_mirror_lowered(false)
	if up != _mirror_was_up:
		_mirror_was_up = up
		# The Mirror always opens on its first row, the build, so the view
		# starts on the whole body; a hair or face row left from last time
		# would open close on the head with the outfit out of sight.
		if up:
			mirror_row = 0
			mirror_picking = false
		mirror_note = ""
		mirror_removing = false
		mirror_changed.emit(up)


func _on_session_gone() -> void:
	set_session(null)


## The server made a recovery code (or could not): shown in the Servers app.
func _on_recovery_code(code: String, error: String) -> void:
	recovery_shown = code
	recovery_error = error
	refresh()


## Servers app: asks the server for a new recovery code for this account.
func make_recovery_code() -> void:
	if linked() and not net.account.is_empty():
		recovery_error = ""
		net.request_recovery_code()


## Joins the server at `address` with a recovery code, moving the account
## named in the name field to this computer.
func recover_account(address: String, code: String) -> void:
	if linked():
		return
	var clean := address.strip_edges()
	if clean == "":
		set_link_status("Type the server's address first.")
		return
	if StashService.clean_recovery_code(code).length() != StashService.RECOVERY_LENGTH:
		set_link_status("A recovery code is %d letters and digits, like ABCD-EFGH-JKMN-PQRS." % StashService.RECOVERY_LENGTH)
		return
	_recovery_draft = ""
	if clean != NetSession.ServerTrust.default_host():
		_address_draft = clean
		Profile.last_server = clean
	Profile.save()
	recover_requested.emit(clean, code)


## True while a server link is open or being opened (signed in or not).
func linked() -> bool:
	return net != null and is_instance_valid(net)


func online() -> bool:
	return net != null and is_instance_valid(net) and not net.social_state.is_empty()


func social() -> Dictionary:
	return net.social_state if online() else {}


func my_id() -> String:
	return social().get("account_id", "")


func contacts() -> Array:
	return social().get("contacts", [])


func contact(id: String) -> Dictionary:
	for entry: Dictionary in contacts():
		if entry.id == id:
			return entry
	return {}


func invites() -> Array:
	return social().get("invites", [])


func news() -> Array:
	return social().get("news", SocialService.GAME_NEWS) if online() else SocialService.GAME_NEWS


## The server's messages, then the ones kept on this phone (the handler).
func all_messages() -> Array:
	return social().get("messages", []) + local_messages


## The nearby log's conversation: the quick-chat lines said near you
## (`QuickChat`), read only and never counted unread, so a busy plaza does
## not light the phone up.
const NEARBY_CHAT := "nearby"
## How many lines the nearby log keeps.
const NEARBY_KEEP := 40


## A quick-chat line said near you (`Main` hears it from `QuickChat.View`):
## into the nearby log, with no notice.
func add_nearby_line(who: String, text: String) -> void:
	local_names[NEARBY_CHAT] = "Nearby"
	local_messages.append({"id": local_messages.size() + 1, "from": NEARBY_CHAT, "from_name": who,
			"to": "", "to_name": "", "text": text, "time": Time.get_unix_time_from_system(), "nearby": true})
	var kept := 0
	for i in range(local_messages.size() - 1, -1, -1):
		if local_messages[i].get("nearby", false):
			kept += 1
			if kept > NEARBY_KEEP:
				local_messages.remove_at(i)
	for i in local_messages.size():
		local_messages[i].id = i + 1
	if is_open and app == "messages":
		refresh(true)


## A message from someone who lives on this phone only (the new player's
## handler), shown in Messages offline too, with a notice that names them.
## `notice` is the short line the notice shows ("" shows the message);
## `quiet` adds it with no notice at all (putting back old messages).
func add_local_message(from: String, from_name: String, text: String, notice := "", quiet := false) -> void:
	local_names[from] = from_name
	local_messages.append({"id": local_messages.size() + 1, "from": from, "from_name": from_name,
			"to": "", "to_name": "", "text": text, "time": Time.get_unix_time_from_system()})
	if is_open and app == "messages" and chat_with == from:
		_mark_read(from)
	if not quiet:
		show_notice("%s: %s" % [from_name, notice if notice != "" else _preview(text)])
	refresh(app == "messages")


## Forgets the messages from `from` kept on this phone.
func clear_local_messages(from: String) -> void:
	local_messages = local_messages.filter(func(m: Dictionary) -> bool: return m.from != from)
	for i in local_messages.size():
		local_messages[i].id = i + 1
	read_upto.erase(from)
	refresh(app == "messages")


## Every message to or from `other`, oldest first.
func conversation_with(other: String) -> Array:
	var out: Array = []
	for message: Dictionary in all_messages():
		var to_squad: bool = message.get("squad", false)
		var nearby: bool = message.get("nearby", false)
		if other == SocialService.SQUAD_CHAT:
			if to_squad:
				out.append(message)
		elif other == NEARBY_CHAT:
			if nearby:
				out.append(message)
		elif not to_squad and not nearby and (message.from == other or message.to == other):
			out.append(message)
	return out


## Contact ids you have messages with, newest conversation first.
func conversations() -> Array[String]:
	var out: Array[String] = []
	var messages := all_messages()
	for i in range(messages.size() - 1, -1, -1):
		var message: Dictionary = messages[i]
		var other: String = message.to if message.from == my_id() else message.from
		if message.get("squad", false):
			other = SocialService.SQUAD_CHAT
		elif message.get("nearby", false):
			other = NEARBY_CHAT
		if other not in out:
			out.append(other)
	return out


func unread_from(other: String) -> int:
	if other == NEARBY_CHAT:
		return 0
	var count := 0
	var seen := int(read_upto.get(other, 0))
	for message: Dictionary in conversation_with(other):
		var theirs: bool = message.from != my_id() if other == SocialService.SQUAD_CHAT else message.from == other
		if theirs and int(message.get("id", 0)) > seen:
			count += 1
	return count


func unread_count() -> int:
	var total := 0
	for other in conversations():
		total += unread_from(other)
	return total


func unseen_news() -> int:
	var count := 0
	for entry: Dictionary in news():
		if not news_seen.get(entry.title, false):
			count += 1
	return count


func _mark_read(other: String) -> void:
	var newest := int(read_upto.get(other, 0))
	for message: Dictionary in conversation_with(other):
		newest = maxi(newest, int(message.get("id", 0)))
	read_upto[other] = newest


func _on_social_changed(_snapshot: Dictionary) -> void:
	if is_open and app == "messages" and chat_with != "":
		_mark_read(chat_with)
	_learn_faces()
	refresh(app != "settings" and app != "news")


func _on_social_error(reason: String) -> void:
	show_notice(reason)
	if _error:
		_error.text = reason
		_error.visible = true


# --------------------------------------------------------------- actions ----

func toggle() -> void:
	if is_open:
		close()
	else:
		open()


## A shortcut key: takes the phone out straight at `where` ("contacts", or
## "squad" for the squad's chat, which falls back to Messages with no
## squad), or puts it away if it already shows it.
func shortcut(where: String) -> void:
	var to_squad := where == "squad"
	var has_squad: bool = not (squad().get("members", []) as Array).is_empty()
	var showing := false
	if to_squad and has_squad:
		showing = app == "messages" and chat_with == SocialService.SQUAD_CHAT
	else:
		showing = app == ("messages" if to_squad else where) and chat_with == ""
	if is_open and showing:
		close()
		return
	if to_squad and has_squad:
		open_chat(SocialService.SQUAD_CHAT)
	else:
		open_app("messages" if to_squad else where)
	open()


func open(p_app := "") -> void:
	if p_app != "":
		app = p_app
	_set_open(true)


func close() -> void:
	_set_open(false)


func _set_open(open_now: bool) -> void:
	var changed := open_now != is_open
	if not open_now:
		_end_preview()
		_dragging = false
	is_open = open_now
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if open_now else SubViewport.UPDATE_WHEN_VISIBLE
	if open_now:
		_learn_faces()
		refresh()
	else:
		faces.save()
		# Whatever was hovered or typed in lets go.
		var focused := _screen.gui_get_focus_owner()
		if focused:
			focused.release_focus()
		_link_focus = ""
		_hold(get_viewport().get_camera_3d() if is_inside_tree() else null)
	if changed:
		Sfx.play("phone_open" if open_now else "phone_close", null, -8.0)
		opened_changed.emit(open_now)
	_sync_mirror()


## The home screen, from any app.
func go_home() -> void:
	open_app(HOME)


## One step back: from a conversation to the list of them, from an app to
## the home screen.
func go_back() -> void:
	if app == "messages" and chat_with != "":
		open_app("messages")
	elif app == "notes" and note_open != "":
		open_app("notes")
	elif app != HOME:
		go_home()


func open_app(p_app: String) -> void:
	if p_app not in APPS and p_app != HOME:
		return
	if p_app == "racing" and LaunchScope.holds("races"):
		return
	app = p_app
	chat_with = ""
	note_open = ""
	person_open = ""
	reporting = ""
	mirror_picking = false
	rebinding = ""
	swap_note = ""
	# Each app opens at its top (a chat scrolls itself to its newest).
	_scroll.scroll_vertical = 0
	_link_focus = ""
	if app == "news":
		for entry: Dictionary in news():
			news_seen[entry.title] = true
		news_open = str(news()[0].title) if not news().is_empty() else ""
	refresh()
	_sync_mirror()


func open_chat(other: String) -> void:
	app = "messages"
	chat_with = other
	_mark_read(other)
	refresh()
	_sync_mirror()
	_type_here.call_deferred()


## Puts the keys in a chat's typing box, if it is still the one on show.
func _type_here() -> void:
	if _compose != null and is_instance_valid(_compose) and _compose.is_inside_tree():
		_compose.grab_focus()


func send_message(to: String, text: String) -> void:
	if online() and SocialService.clean_text(text) != "":
		net.send_message(to, text)


func send_invite(to: String, kind: String) -> void:
	if online():
		net.send_invite(to, kind)


func answer_invite(invite_id: int, accept: bool) -> void:
	if online():
		net.answer_invite(invite_id, accept)


## Drop in on a squadmate's base, no invite needed.
func visit_base(owner_id: String) -> void:
	if online():
		net.visit_base(owner_id)


func change_contact(action: String, other: String) -> void:
	if online():
		net.change_contact(action, other)


func start_report(other: String) -> void:
	reporting = other
	if other != "":
		person_open = other
		_show_open = true
	refresh()


## Opens Contacts' row for `other` on everything you can do with them, or
## shuts it again.
func open_person(other: String) -> void:
	person_open = "" if person_open == other else other
	_show_open = person_open != ""
	reporting = ""
	# Deferred: the row that was clicked is freed by the redraw.
	refresh.call_deferred()


## Contacts, with this person's row open.
func show_person(other: String) -> void:
	contacts_tab = "people"
	open_app("contacts")
	open_person(other)


## Remembers how someone looks, for their portrait.
func remember_face(id: String, look: Dictionary) -> void:
	faces.remember(id, look)


## Takes note of everyone in sight in this world: their bodies already carry
## whose they are and the look they chose, so nothing is asked of the server.
func _learn_faces() -> void:
	if net == null or not is_instance_valid(net) or net.raid == null or not is_instance_valid(net.raid):
		return
	for state: Raid.PlayerState in net.raid.players:
		var body: Variant = state.actor
		if is_instance_valid(body) and body.has_meta("account") and body.has_meta("appearance"):
			faces.remember(str(body.get_meta("account")), body.get_meta("appearance"))


## Reports `other` for `reason` (a key of `SocialService.REPORT_REASONS`).
## The server keeps it with the last few lines they sent you.
func report_player(other: String, reason: String) -> void:
	reporting = ""
	if online() and SocialService.REPORT_REASONS.has(reason):
		net.report_player(other, reason)
	refresh()


## The squad you are in ({} for none): its "id" and "members", each with
## "id", "name", "online", "where", "world" and "leader".
func squad() -> Dictionary:
	return social().get("squad", {})


func leave_squad() -> void:
	if online():
		net.leave_squad()


func join_world(world_id: String) -> void:
	if world_id != "":
		join_world_requested.emit(world_id)


## A short pop-up at the top of the screen, shown even while the phone is
## away, for `seconds` (else `notice_seconds`). Pop-ups never cover each other: one
## sent while another is up waits until it has gone, in the order sent
## (`notices_kept`), and the same words already up or waiting are not
## queued twice. A `key` names a pop-up that a newer one with the same key
## replaces, up or waiting, so news that went stale is never shown (the
## new player's tour sends "tour", so only its current step is told).
## `first` puts it ahead of the plain ones waiting.
func show_notice(text: String, seconds := -1.0, key := "", first := false) -> void:
	var entry := {"text": text, "seconds": seconds if seconds > 0.0 else notice_seconds, "key": key}
	if key != "":
		_notice_queue = _notice_queue.filter(func(q: Dictionary) -> bool: return q.key != key)
		if _notice_left > 0.0 and _notice_key == key:
			_show_notice_now(entry)
			return
	if (_notice_left > 0.0 and _notice_label.text == text) \
			or _notice_queue.any(func(q: Dictionary) -> bool: return q.text == text):
		return
	if _notice_left <= 0.0:
		_show_notice_now(entry)
		return
	if first:
		var at := 0
		while at < _notice_queue.size() and _notice_queue[at].key != "":
			at += 1
		_notice_queue.insert(at, entry)
	else:
		_notice_queue.append(entry)
	while _notice_queue.size() > notices_kept:
		var drop := 0
		for i in _notice_queue.size():
			if _notice_queue[i].key == "":
				drop = i
				break
		_notice_queue.remove_at(drop)


## The pop-ups waiting their turn, oldest first (their words).
func notices_waiting() -> Array[String]:
	var out: Array[String] = []
	for q in _notice_queue:
		out.append(str(q.text))
	return out


## The pop-up up now, or "" when none is.
func notice_showing() -> String:
	return _notice_label.text if _notice_left > 0.0 else ""


## Takes the pop-up with `key` down, up or waiting.
func drop_notice(key: String) -> void:
	_notice_queue = _notice_queue.filter(func(q: Dictionary) -> bool: return q.key != key)
	if _notice_left > 0.0 and _notice_key == key:
		_notice_left = 0.0
		_notice_panel.visible = false
		_next_notice()


func _show_notice_now(entry: Dictionary) -> void:
	_notice_label.text = entry.text
	_notice_key = entry.key
	_notice_left = entry.seconds
	_notice_panel.visible = true
	_notice_panel.modulate.a = 1.0
	refresh(false)


func _next_notice() -> void:
	if not _notice_queue.is_empty():
		_show_notice_now(_notice_queue.pop_front())


func _tick_notice(delta: float) -> void:
	if notices_paused:
		return
	if _notice_left > 0.0:
		_notice_left -= delta
		_notice_panel.modulate.a = clampf(_notice_left / 0.6, 0.0, 1.0)
		_notice_panel.visible = _notice_left > 0.0
		if _notice_left <= 0.0:
			_next_notice()
	elif not _notice_queue.is_empty():
		_next_notice()


# ---------------------------------------------------------------- layout ----

## The screen: a 2D viewport with the device's frame and chin, the glass
## inside it (a dark backdrop, the status bar, the home screen and the page
## an app draws on) and the chin's back and home buttons.
func _build_screen() -> void:
	_screen = SubViewport.new()
	_screen.name = "Screen"
	_screen.size = screen_size
	_screen.disable_3d = true
	_screen.transparent_bg = true
	_screen.gui_embed_subwindows = true
	_screen.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_screen)

	var chassis := Chassis.new()
	chassis.name = "Bezel"
	chassis.glass = glass_inset
	chassis.theme = screen_theme(text_scale)
	chassis.mark_font = display_font()
	chassis.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(chassis)
	_chassis = chassis

	# The glass: everything on it is clipped to its rounded corners.
	var glass := Panel.new()
	glass.name = "Glass"
	var lit := StyleBoxFlat.new()
	lit.bg_color = SCREEN_BG
	lit.set_corner_radius_all(14)
	lit.anti_aliasing_size = 1.5
	glass.add_theme_stylebox_override("panel", lit)
	glass.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.offset_left = glass_inset.x
	glass.offset_top = glass_inset.y
	glass.offset_right = -glass_inset.z
	glass.offset_bottom = -glass_inset.w
	chassis.add_child(glass)
	_glass = glass
	var backdrop := Backdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 12)
	glass.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	# Status bar: the time, the link and who you are signed in as.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_status = _label("", 14, UiTheme.INK)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_status)
	_bars = SignalBars.new()
	_bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_bars)
	_who = _label("", 14, DIM_INK)
	_who.autowrap_mode = TextServer.AUTOWRAP_OFF
	bar.add_child(_who)
	# Quitting is always two taps away, from any page.
	var power := PowerButton.new()
	power.name = "Power"
	power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	power.tapped.connect(ask_quit)
	bar.add_child(power)
	column.add_child(bar)
	var rule := ColorRect.new()
	rule.color = Color(SYS, 0.35)
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(rule)

	# The home screen: who is about, the one thing most worth a look, and
	# the apps. The time, the link and your name are in the status bar above,
	# said once.
	_home = VBoxContainer.new()
	_home.name = "Home"
	_home.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_home.add_theme_constant_override("separation", 10)
	column.add_child(_home)
	for spec: Array in [["link", func() -> void: open_app("contacts" if online() else "servers")],
			["news", func() -> void: _top_opens.call()]]:
		var widget := Readout.new()
		widget.heading.add_theme_font_override("font", display_font())
		widget.tapped.connect(spec[1])
		_home.add_child(widget)
		_readouts[spec[0]] = widget

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_home.add_child(grid)
	for app_name: String in APPS:
		var icon := AppIcon.new()
		icon.app = app_name
		icon.title = NAV_NAMES[app_name]
		icon.tapped.connect(open_app.bind(app_name))
		grid.add_child(icon)
		_icons[app_name] = icon

	# An app's page: its name, then what it shows.
	_page = VBoxContainer.new()
	_page.name = "Page"
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 8)
	column.add_child(_page)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var back := Button.new()
	back.text = "<"
	back.flat = true
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(44, 44)
	back.add_theme_font_size_override("font_size", 30)
	back.add_theme_color_override("font_color", SYS)
	back.pressed.connect(go_back)
	head.add_child(back)
	_title = _label("", 20, SYS)
	_title.add_theme_font_override("font", display_font())
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.uppercase = true
	head.add_child(_title)
	_page.add_child(head)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 4)
	_page.add_child(_tabs)
	_error = _label("", 12, WARN)
	_error.visible = false
	_page.add_child(_error)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(_scroll)
	# Under the page, kept in view whatever it scrolls to: a chat's typing box.
	_dock = VBoxContainer.new()
	_dock.name = "Dock"
	_dock.add_theme_constant_override("separation", 4)
	_page.add_child(_dock)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_scroll.add_child(_body)

	# The chin's hardware buttons: back, and home from anywhere.
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 40)
	keys.anchor_left = 0.5
	keys.anchor_right = 0.5
	keys.anchor_top = 1.0
	keys.anchor_bottom = 1.0
	keys.offset_left = -80
	keys.offset_right = 80
	keys.offset_top = -glass_inset.w + 24
	keys.offset_bottom = -glass_inset.w + 72
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	chassis.add_child(keys)
	for kind: String in ["back", "home"]:
		var key := ChinKey.new()
		key.kind = kind
		key.tapped.connect(go_back if kind == "back" else go_home)
		keys.add_child(key)


## The display face for headings and the maker's mark (Oxanium, as on the
## start screen), the plain face when it is not imported yet.
static var _display_font: Font


static func display_font() -> Font:
	if _display_font != null:
		return _display_font
	var face := load(UiTheme.DISPLAY_FONT_PATH) as Font
	if face == null:
		return ThemeDB.fallback_font
	var weighted := FontVariation.new()
	weighted.base_font = face
	weighted.variation_opentype = {2003265652: 600}  # the "wght" axis
	_display_font = weighted
	return weighted


## The screen's look: dark panels with a thin accent edge, chamfered
## switches and sliders in the accent, and text at `scale` times the size
## asked for, so the device reads held small.
static func screen_theme(scale: float) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = roundi(15 * scale)
	theme.set_constant("outline_size", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 0)
	theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	for type: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, _flat_box(PANEL_BG, Color(SYS, 0.35), 2, 8))
		theme.set_stylebox("hover", type, _flat_box(SYS_HOVER, SYS, 2, 8))
		theme.set_stylebox("pressed", type, _flat_box(SYS_PRESSED, SYS, 2, 8))
		theme.set_stylebox("focus", type, StyleBoxEmpty.new())
		theme.set_color("font_color", type, UiTheme.INK)
		theme.set_color("font_hover_color", type, SYS.lightened(0.3))
		theme.set_color("font_focus_color", type, UiTheme.INK)
		theme.set_color("font_pressed_color", type, Color.WHITE)
	for type: String in ["CheckButton"]:
		var row := _flat_box(PANEL_BG, Color(1, 1, 1, 0.06), 1, 10)
		theme.set_stylebox("normal", type, row)
		theme.set_stylebox("pressed", type, row)
		theme.set_stylebox("hover", type, _flat_box(SYS_HOVER, Color(SYS, 0.5), 1, 10))
		theme.set_stylebox("hover_pressed", type, _flat_box(SYS_HOVER, Color(SYS, 0.5), 1, 10))
		theme.set_stylebox("focus", type, StyleBoxEmpty.new())
		theme.set_color("font_color", type, UiTheme.INK)
		theme.set_color("font_hover_color", type, UiTheme.INK)
		theme.set_color("font_pressed_color", type, UiTheme.INK)
		theme.set_color("font_hover_pressed_color", type, UiTheme.INK)
		theme.set_color("font_focus_color", type, UiTheme.INK)
		theme.set_icon("checked", type, switch_icon(true))
		theme.set_icon("unchecked", type, switch_icon(false))
	var track := _flat_box(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", track)
	var filled := _flat_box(Color(SYS, 0.85), Color(0, 0, 0, 0), 0, 0)
	theme.set_stylebox("grabber_area", "HSlider", filled)
	theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	theme.set_icon("grabber", "HSlider", grabber_icon(false))
	theme.set_icon("grabber_highlight", "HSlider", grabber_icon(true))
	var lane := _flat_box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 0)
	lane.content_margin_left = 3
	lane.content_margin_right = 3
	theme.set_stylebox("scroll", "VScrollBar", lane)
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		theme.set_stylebox(state, "VScrollBar", _flat_box(Color(SYS, 0.55 if state == "grabber" else 0.9), Color(0, 0, 0, 0), 0, 0))
	theme.set_stylebox("normal", "LineEdit", _flat_box(Color(0.02, 0.025, 0.03), Color(SYS, 0.35), 2, 8))
	theme.set_stylebox("focus", "LineEdit", _flat_box(Color(0, 0, 0, 0), SYS, 2, 8))
	theme.set_stylebox("panel", "PanelContainer", _flat_box(PANEL_BG, Color(1, 1, 1, 0.07), 1, 10))
	theme.set_stylebox("panel", "PopupMenu", _flat_box(Color(0.04, 0.045, 0.05), Color(SYS, 0.6), 2, 6))
	theme.set_stylebox("hover", "PopupMenu", _flat_box(SYS_PRESSED, Color(0, 0, 0, 0), 0, 4))
	theme.set_color("font_color", "PopupMenu", UiTheme.INK)
	theme.set_font_size("font_size", "PopupMenu", roundi(14 * scale))
	return theme


## A panel with square corners cut by `cut` pixels at the top left and the
## bottom right, the device's chamfered look, and a `width` edge.
static func _flat_box(fill_color: Color, edge: Color, width: int, pad: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill_color
	box.border_color = edge
	box.set_border_width_all(width)
	box.corner_radius_top_left = 8
	box.corner_radius_bottom_right = 8
	box.corner_radius_top_right = 2
	box.corner_radius_bottom_left = 2
	box.corner_detail = 1
	box.anti_aliasing_size = 1.0
	box.set_content_margin_all(pad)
	return box


## The switch on a toggle row: a square-cut slot, its block to the right and
## lit in the accent when on.
static func switch_icon(on: bool) -> ImageTexture:
	var w := 64
	var h := 32
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var edge := SYS if on else Color(0.45, 0.45, 0.45)
	image.fill_rect(Rect2i(0, 0, w, h), edge)
	image.fill_rect(Rect2i(2, 2, w - 4, h - 4), SYS_PRESSED if on else Color(0.05, 0.055, 0.06))
	var block := Rect2i(w - 28, 5, 23, h - 10) if on else Rect2i(5, 5, 23, h - 10)
	image.fill_rect(block, SYS if on else Color(0.4, 0.4, 0.4))
	for i in 3:
		image.fill_rect(Rect2i(block.position.x + 7 + i * 4, block.position.y + 6, 2, block.size.y - 12),
				Color(0, 0, 0, 0.35))
	return ImageTexture.create_from_image(image)


## A slider's handle: an upright bar in the accent with a dark notch.
static func grabber_icon(lit: bool) -> ImageTexture:
	var image := Image.create(16, 30, false, Image.FORMAT_RGBA8)
	image.fill(SYS.lightened(0.25) if lit else SYS)
	image.fill_rect(Rect2i(7, 6, 2, 18), Color(0, 0, 0, 0.45))
	return ImageTexture.create_from_image(image)


## The screen shown flat, for when there is no hand to hold the device (a
## headless test, or before your character is built).
func _build_flat() -> void:
	_face_mat = Handheld.screen_material(_screen.get_texture())
	projection = HoloScreen.new()
	projection.name = "HoloScreen"
	projection.setup(_screen.get_texture(), Vector2(screen_size))
	add_child(projection)
	# A mirror never shows the hologram: it is the view's, thrown for you.
	for part: String in ["Card", "Beam"]:
		(projection.get_node(part) as VisualInstance3D).layers = 1 << (MirrorScript.MIRROR_LAYER - 1)
	_flat = TextureRect.new()
	_flat.name = "Flat"
	_flat.texture = _screen.get_texture()
	_flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flat.anchor_left = 1.0
	_flat.anchor_right = 1.0
	_flat.anchor_top = 0.5
	_flat.anchor_bottom = 0.5
	_flat.offset_left = -screen_size.x - 60.0
	_flat.offset_right = -60.0
	_flat.offset_top = -screen_size.y * 0.5
	_flat.offset_bottom = screen_size.y * 0.5
	_flat.visible = false
	add_child(_flat)


## The phone is held by `actor`'s own hand: the same handheld every view
## shows (first person, third person, other players, a mirror), with this
## screen on its face.
func set_holder(actor: Node3D) -> void:
	if holder != null and is_instance_valid(holder) and holder != actor:
		var old := holder.get_node_or_null("Skin")
		if old != null and old.has_method("set_phone_screen"):
			old.set_phone_screen(null)
	holder = actor
	_device = null


## Finds the handheld in the holder's hand and puts this screen on it. With
## none (no world, or the phone still coming up) the screen shows flat while
## the phone is open, so it can always be used.
func _hold(camera: Camera3D) -> void:
	_device = null
	if holder != null and is_instance_valid(holder) and holder.is_inside_tree():
		var skin := holder.get_node_or_null("Skin")
		if skin != null and skin.has_method("handheld"):
			if skin.phone_screen != _face_mat:
				skin.set_phone_screen(_face_mat)
			# Clicks land on the handheld's own face, where first person
			# reads it; third person reads the hologram thrown off it.
			_device = Handheld.face_of(skin.handheld())
	_flat.visible = held() and _device == null and not has_hand()
	if projection != null:
		var from_behind := camera != null and holder != null and is_instance_valid(holder) \
				and holder.has_method("get_eye_position") \
				and camera.global_position.distance_to(holder.get_eye_position()) >= HoloScreen.THIRD_PERSON_AT
		# In first person the Mirror app's mirror needs the view (it frames
		# your reflection), so the screen is thrown up beside it too.
		var thrown := from_behind or (mirror_up and holder != null and is_instance_valid(holder)
				and holder.has_method("get_eye_position"))
		# The Mirror's stand puts the phone out of the hand (Caleb's call): its
		# screen stands beside you on its own, with no light running to it.
		var standing := mirror_open() and holder is Actor and ActionPose.mirror_stand(holder as Actor)
		projection.side = standing
		projection.step(camera, holder if thrown else null, _device,
				held() and thrown and (standing or (_device != null and _device.is_visible_in_tree())),
				get_process_delta_time())
		# Looking into the mirror from the eyes, the phone in your hand would
		# stand in front of your reflection: this camera leaves it out, as it
		# leaves out your head, while its screen is thrown up beside you. The
		# mirror (and everyone else) still sees you holding it.
		_keep_device_from_eyes(thrown and not from_behind)


## Puts the handheld in your hand on the layer first person's camera leaves
## out (`Mirror.HEAD_LAYER`), or back on its own.
func _keep_device_from_eyes(hide: bool) -> void:
	if hide == _device_from_eyes and (not hide or _device_hidden == _held_root()):
		return
	if _device_hidden != null and is_instance_valid(_device_hidden):
		for node in _device_hidden.find_children("*", "VisualInstance3D", true, false):
			var part := node as VisualInstance3D
			part.layers = int(part.get_meta("eyes_layers", part.layers))
			part.remove_meta("eyes_layers")
	_device_hidden = null
	_device_from_eyes = hide
	var root := _held_root() if hide else null
	if root == null:
		return
	for node in root.find_children("*", "VisualInstance3D", true, false):
		var part := node as VisualInstance3D
		part.set_meta("eyes_layers", part.layers)
		part.layers = 1 << (MirrorScript.HEAD_LAYER - 1)
	_device_hidden = root


func _held_root() -> Node3D:
	if holder == null or not is_instance_valid(holder):
		return null
	var skin := holder.get_node_or_null("Skin")
	return skin.handheld() if skin != null and skin.has_method("handheld") else null


## True when the holder has a hand to hold the device in (a dressed
## character). Then the screen waits for the hand to bring it up rather than
## flashing up flat.
func has_hand() -> bool:
	if holder == null or not is_instance_valid(holder):
		return false
	var skin := holder.get_node_or_null("Skin")
	return skin != null and skin.has_method("handheld") and skin.get("locomotion") != null


## Where a mouse position on the game's screen lands on the phone's screen,
## in its pixels. (-1, -1) when it misses the phone.
func screen_point(mouse: Vector2) -> Vector2:
	var miss := Vector2(-1, -1)
	if _flat.visible:
		var local := mouse - _flat.get_global_rect().position
		var scale := _flat.get_global_rect().size / Vector2(screen_size)
		var at := local / scale
		return at if Rect2(Vector2.ZERO, Vector2(screen_size)).has_point(at) else miss
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return miss
	# The hologram first: in the Mirror's stand it stands with no phone in
	# the hand at all.
	if projection != null and projection.showing():
		var on := projection.card_point(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
		return Vector2(on.x * screen_size.x, on.y * screen_size.y) if on.x >= 0.0 else miss
	if _device == null or not _device.is_visible_in_tree():
		return miss
	var target := _device
	var to_local := target.global_transform.affine_inverse()
	var o := to_local * camera.project_ray_origin(mouse)
	var d := to_local.basis * camera.project_ray_normal(mouse)
	var front := Handheld.DEPTH * 0.5
	if absf(d.z) < 0.00001:
		return miss
	var t := (front - o.z) / d.z
	if t < 0.0:
		return miss
	var p := o + d * t
	var size := Handheld.body_size()
	var u := p.x / size.x + 0.5
	var v := 0.5 - p.y / size.y
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		return miss
	return Vector2(u * screen_size.x, v * screen_size.y)


## A rounded slab `size` across and `depth` thick (see `Handheld`).
static func rounded_slab(size: Vector2, depth: float, radius: float, steps := 8) -> ArrayMesh:
	return Handheld.rounded_slab(size, depth, radius, steps)


## The pop-up is never flat on the view (the immersion rule): it drops in
## as a banner across the top of the phone's own glass, read there while
## the phone is out, and while it is away the same words are thrown up
## as a hologram beside you (`NoticeHolo`), view only, your own.
## The chin's light shows amber while there is news.
func _build_notice() -> void:
	_notice_panel = PanelContainer.new()
	_notice_panel.name = "Notice"
	_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.anchor_right = 1.0
	_notice_panel.offset_left = 10.0
	_notice_panel.offset_right = -10.0
	_notice_panel.offset_top = 40.0
	# Plain glass with a hairline round it, the way the phone's own
	# banners look: no accent bar down one side (Caleb's call).
	var box := _flat_box(Color(0.02, 0.03, 0.036, 0.97), Color(SYS, 0.35), 1, 12)
	_notice_panel.add_theme_stylebox_override("panel", box)
	_notice_label = _label("", 16, UiTheme.INK)
	_notice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_panel.add_child(_notice_label)
	_notice_panel.visible = false
	_glass.add_child(_notice_panel)
	notice_holo = NoticeHolo.new()
	notice_holo.name = "NoticeHolo"
	notice_holo.visible = false
	add_child(notice_holo)


func _status_text() -> String:
	var time := Time.get_time_dict_from_system()
	var clock := "%02d:%02d" % [time.hour, time.minute]
	if online():
		return "%s   Online as %s" % [clock, net.account.get("name", "")]
	return "%s   Offline (solo)" % clock


## The status bar's clock, signal and name, and the home screen's clock.
func _update_status() -> void:
	var time := Time.get_time_dict_from_system()
	var clock := "%02d:%02d" % [time.hour, time.minute]
	_status.text = clock
	_bars.strength = 4 if online() else 0
	_who.text = str(net.account.get("name", "")).left(16) if online() else "Solo"


## The home screen's two readings. Who is about: your friends and squad on
## this server by face (a tap on one opens them in Contacts), or that you
## are playing solo. Under it the one thing most worth a look, the first of
## an invite, the newest unread message and the news; a tap goes there.
func _update_readouts() -> void:
	if _readouts.is_empty():
		return
	var link: Readout = _readouts["link"]
	var top: Readout = _readouts["news"]
	link.clear_people()
	top.clear_people()
	if online():
		var here := contacts().filter(func(c: Dictionary) -> bool: return c.online and not c.blocked)
		var close := here.filter(_is_close)
		link.show_reading("", "%d %s here" % [here.size(), "player" if here.size() == 1 else "players"],
				"" if not close.is_empty() else "No friends on")
		for entry: Dictionary in close.slice(0, HOME_FACES):
			var face := _portrait(entry.id, entry.name, HOME_FACE, true)
			face.mouse_filter = Control.MOUSE_FILTER_STOP
			face.gui_input.connect(func(event: InputEvent) -> void:
				var press := event as InputEventMouseButton
				if press != null and press.pressed and press.button_index == MOUSE_BUTTON_LEFT:
					face.accept_event()
					show_person(entry.id))
			link.people.add_child(face)
	else:
		link.show_reading("", "Playing solo", "Tap to go online")
	var waiting := invites()
	var chats := conversations().filter(func(other: String) -> bool: return unread_from(other) > 0)
	if not waiting.is_empty():
		var invite: Dictionary = waiting[0]
		top.show_reading("INVITE", str(invite.from_name), invite_words(invite))
		top.lead.add_child(_portrait(str(invite.from), str(invite.from_name), HOME_FACE, true))
		_top_opens = open_app.bind("invites")
	elif not chats.is_empty():
		var other: String = chats[0]
		var thread := conversation_with(other)
		top.show_reading("MESSAGE", chat_name(other), str(thread[thread.size() - 1].text))
		top.lead.add_child(_chat_portrait(other, HOME_FACE))
		_top_opens = open_chat.bind(other)
	else:
		_top_opens = open_app.bind("news")
		if news().is_empty():
			top.show_reading("NEWS", "No news", "")
		else:
			var latest: Dictionary = news()[0]
			top.show_reading("NEWS", str(latest.title), "New" if unseen_news() > 0 else str(latest.get("date", "")))


## The most faces on the home screen, and their size.
const HOME_FACES := 6
const HOME_FACE := 52.0


## Whether a contact is a friend or in your squad.
static func _is_close(entry: Dictionary) -> bool:
	return entry.get("friend", false) or entry.get("squad", false)


## Redraws the badges, and the open app unless `redraw` is false (so a
## pop-up does not reset a slider you are dragging).
func refresh(redraw := true) -> void:
	if _body == null:
		return
	for app_name: String in APPS:
		var badge := 0
		match app_name:
			"messages": badge = unread_count()
			"invites": badge = invites().size()
			"news": badge = unseen_news()
			"servers": badge = 1 if update_waiting() else 0
		_icons[app_name].badge = badge
	_news_waiting = unread_count() > 0 or not invites().is_empty()
	_icons["console"].visible = DevMode.active()  # DEV MODE
	_icons["racing"].visible = not LaunchScope.holds("races")
	_update_readouts()
	if not is_open or not redraw:
		return
	_update_status()
	var home := app == HOME
	_home.visible = home
	_page.visible = not home
	_title.text = "" if home else APP_NAMES[app]
	_build_tabs()
	_error.text = ""
	_error.visible = false
	if app != "messages" or chat_with == "":
		_compose = null
	var keep_draft := _compose.text if _compose != null and is_instance_valid(_compose) else ""
	var had_focus := keep_draft != "" or (_compose != null and is_instance_valid(_compose) and _compose.has_focus())
	for page: Control in [_body, _dock]:
		for child in page.get_children():
			page.remove_child(child)
			child.queue_free()
	match app:
		"contacts": _draw_contacts()
		"messages": _draw_messages(keep_draft)
		"invites": _draw_invites()
		"news": _draw_news()
		"racing": _draw_racing()
		"servers": _draw_servers()
		"notes": _draw_notes()
		"mirror": _draw_mirror()
		"settings": _draw_settings()
		"report": _draw_report()
		"console": _draw_console()  # DEV MODE
	fit_to_glass(_body)
	fit_to_glass(_dock)
	if had_focus and _compose != null:
		_compose.grab_focus()
		_compose.caret_column = _compose.text.length()


## Keeps a page inside the glass (Caleb's feedback: pages ran off the
## right edge, as if zoomed in): the page cannot scroll sideways, so one
## wide row widened the whole page and pushed everything past the glass.
## Button text wraps and a drop-down's shows what fits, whatever an app
## draws.
static func fit_to_glass(root: Control) -> void:
	for node: Node in root.find_children("*", "Button", true, false):
		if node is OptionButton:
			(node as OptionButton).clip_text = true
			(node as OptionButton).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			var button := node as Button
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			# A wrapping button asks for no width, so beside a name or another
			# button a row squeezed it to a sliver a letter wide (Join, Accept,
			# Leave squad). In a row (or a row that wraps, which a page of
			# buttons uses) it keeps its words on one line, up to
			# `ROW_BUTTON_MOST`, and only a longer one wraps.
			var parent := button.get_parent()
			if (parent is HBoxContainer or parent is FlowContainer) and button.custom_minimum_size.x <= 0.0:
				button.custom_minimum_size.x = minf(one_line_width(button), ROW_BUTTON_MOST)


## The widest a button in a row asks to be, so the rest of the row keeps room.
const ROW_BUTTON_MOST := 220.0


## How wide `button` is with its text on one line, padding included.
static func one_line_width(button: Button) -> float:
	var font := button.get_theme_font("font")
	var font_size := button.get_theme_font_size("font_size")
	var pad := button.get_theme_stylebox("normal").get_minimum_size().x
	var widest := 0.0
	for line in button.text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return ceilf(widest + pad + 2.0)


## A short reading beside a name in a row (where someone is): one line,
## right aligned, cut short with "..." rather than pushing the row past
## the glass.
static func _fit_beside(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _offline_note() -> void:
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	box.add_child(_label("Go online to reach other players.", 16, UiTheme.INK))
	box.add_child(_button("Open Servers", open_app.bind("servers")))
	_body.add_child(card)


## Contacts: your squad, who is waiting at a gate, then everyone by how
## near they are to you, each a row with a face and one button (`_person`).
func _draw_contacts() -> void:
	if not online():
		_offline_note()
		return
	if contacts_tab == "recent":
		_draw_recent()
		return
	_draw_squad()
	_draw_heading_out()
	var groups := {"FRIENDS": [], "ON THIS SERVER": [], "OFFLINE": [], "BLOCKED": []}
	for entry: Dictionary in contacts():
		if entry.blocked:
			groups["BLOCKED"].append(entry)
		elif entry.get("squad", false):
			continue  # In the squad's own list.
		elif not entry.online:
			groups["OFFLINE"].append(entry)
		else:
			groups["FRIENDS" if entry.get("friend", false) else "ON THIS SERVER"].append(entry)
	for title: String in groups:
		if groups[title].is_empty():
			continue
		_body.add_child(_section(title))
		for entry: Dictionary in groups[title]:
			_body.add_child(_person(entry))
	if contacts().is_empty():
		_body.add_child(_label("Nobody else is here yet.", 15, DIM_INK))
	if (social().get("heading_out", []) as Array).is_empty():
		_body.add_child(_label("To find a squad, use a gate's console in the Concourse.", 13, DIM_INK))


## One person's row: their face, their name, where they are and the one
## button that fits best (Join a friend out in a world, else Message). A tap
## anywhere else on the row opens it on the rest of what you can do.
## `met` is how you met them, on the Recent tab.
func _person(entry: Dictionary, met := "") -> PanelContainer:
	var id: String = entry.id
	var blocked: bool = entry.get("blocked", false)
	var online_now: bool = entry.online and not blocked
	var saved: bool = entry.get("saved", false)
	var row := TapRow.new()
	row.name = "Person_" + id.validate_node_name()
	row.tapped.connect(open_person.bind(id))
	var place := "Blocked" if blocked else (_place_text(entry) if online_now else "Offline")
	if entry.get("muted", false) and not blocked:
		place = "Muted, " + place.left(1).to_lower() + place.substr(1)
	var head := _face_line(row, _portrait(id, entry.name, 64.0, online_now), entry.name, place,
			WARN if blocked else (SYS if online_now else DIM_INK), online_now)
	# What the button does, and what is left for the open row.
	var world := str(entry.get("world", ""))
	var acts: Array = []
	if blocked:
		acts.append(["Unblock", change_contact.bind("unblock", id)])
	else:
		if met != "" and not saved:
			acts.append(["Add friend", change_contact.bind("add", id)])
		if online_now and world != "":
			acts.append(["Join", join_world.bind(world)])
		if online_now or saved:
			acts.append(["Message", open_chat.bind(id)])
		if online_now:
			if not entry.get("squad", false):
				acts.append(["Invite to squad", send_invite.bind(id, "squad")])
			if met == "":
				acts.append(["Invite to raid", send_invite.bind(id, "world")])
				if not LaunchScope.holds("base_visits"):
					acts.append(["Invite to base", send_invite.bind(id, "base")])
			if entry.get("squad", false) and not LaunchScope.holds("base_visits"):
				acts.append(["Visit base", visit_base.bind(id)])
		if saved:
			acts.append(["Remove contact", change_contact.bind("remove", id)])
		elif met == "":
			acts.append(["Save contact", change_contact.bind("add", id)])
		if entry.get("muted", false):
			acts.append(["Unmute", change_contact.bind("unmute", id)])
		else:
			acts.append(["Mute", change_contact.bind("mute", id)])
		acts.append(["Block", change_contact.bind("block", id)])
	if reporting != id:
		acts.append(["Report", start_report.bind(id)])
	head.add_child(_button(acts[0][0], acts[0][1]))
	var fold := Fold.new()
	fold.open = person_open == id
	head.add_child(fold)
	var box: VBoxContainer = row.get_child(0)
	if met != "":
		box.add_child(_label(met, 13, DIM_INK))
	if person_open == id:
		var more := HFlowContainer.new()
		more.name = "More"
		more.add_theme_constant_override("h_separation", 4)
		more.add_theme_constant_override("v_separation", 4)
		for act: Array in acts.slice(1):
			more.add_child(_button(act[0], act[1]))
		box.add_child(more)
		if _show_open:
			_show_open = false
			_follow = row
		if reporting == id:
			_add_report_reasons(box, entry)
	return row


## Fills `row` with a face, a name and a line under it, and returns the
## line of them, for a button or a count at its end.
func _face_line(row: PanelContainer, face: Control, shown: String, under: String, ink: Color, lit := true) -> HBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	line.add_child(face)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	for spec: Array in [[shown, 16, UiTheme.INK if lit else DIM_INK], [under, 12, ink]]:
		var label := _label(spec[0], spec[1], spec[2])
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.visible = spec[0] != ""
		words.add_child(label)
	return line


## Someone's portrait: their face if this phone has seen them, else their
## initials. Edged in the system's cyan while they are here.
func _portrait(id: String, shown: String, side: float, here: bool) -> FacePictures.Portrait:
	var look := faces.of(id)
	if id == my_id() and wardrobe != null and is_instance_valid(wardrobe):
		look = wardrobe.appearance
	var face := FacePictures.Portrait.new(shown, look, side)
	face.font = display_font()
	face.tint = Color(SYS, 0.8) if here else Color(1, 1, 1, 0.2)
	face.faded = not here
	return face


## A conversation's picture: the person's portrait, or the glyph of a chat
## that is not one person.
func _chat_portrait(other: String, side: float) -> Control:
	if other == SocialService.SQUAD_CHAT or other == NEARBY_CHAT:
		var glyph := AppIcon.new()
		glyph.app = "contacts" if other == SocialService.SQUAD_CHAT else "messages"
		glyph.plain = true
		glyph.tile = side
		glyph.custom_minimum_size = Vector2(side, side)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return glyph
	return _portrait(other, chat_name(other), side, bool(contact(other).get("online", local_names.has(other))))


## Who a conversation is with, as it is shown.
func chat_name(other: String) -> String:
	if other == SocialService.SQUAD_CHAT:
		return "Squad"
	if other == NEARBY_CHAT:
		return "Nearby"
	var known := contact(other)
	if not known.is_empty():
		return known.name
	if local_names.has(other):
		return local_names[other]
	var thread := conversation_with(other)
	if thread.is_empty():
		return other
	var last: Dictionary = thread[thread.size() - 1]
	return last.from_name if last.from == other else last.to_name


## The report reasons on a card. What they did; the server adds the last
## few lines they sent you.
func _add_report_reasons(box: VBoxContainer, entry: Dictionary) -> void:
	box.add_child(_label("Report %s for:" % entry.name, 13, WARN))
	var reasons := HFlowContainer.new()
	reasons.add_theme_constant_override("h_separation", 4)
	reasons.add_theme_constant_override("v_separation", 4)
	for reason: String in SocialService.REPORT_REASONS:
		reasons.add_child(_button(SocialService.REPORT_REASONS[reason], report_player.bind(entry.id, reason)))
	reasons.add_child(_button("Cancel", start_report.bind("")))
	box.add_child(reasons)


## Contacts' Recent tab: the people you fought beside, were helped by,
## squadded with or were killed by in your last few lives, newest first,
## each with Add friend on their row and Invite to squad, Block and Report
## under it, so a stranger worth keeping is one tap away
## (docs/solo-and-community.md 2.4).
func _draw_recent() -> void:
	var list := recent_people()
	if list.is_empty():
		_body.add_child(_label("Nobody yet. People you fight beside or against show up here.", 15, DIM_INK))
	for entry: Dictionary in list:
		_body.add_child(_person(entry, met_text(entry)))


## How you met someone on the Recent tab, e.g. "Fought beside you · Killed you".
static func met_text(entry: Dictionary) -> String:
	var parts: Array[String] = []
	for how: Variant in entry.get("how", []):
		if SocialService.MET_HOWS.has(how):
			parts.append(SocialService.MET_HOWS[how])
	return " · ".join(parts)


## Where a contact is, with the world's name for a friend or squadmate.
func _place_text(entry: Dictionary) -> String:
	var place: String = SocialService.PLACE_NAMES.get(entry.get("where", ""), "Online")
	var world := Worlds.get_world(str(entry.get("world", "")))
	if world != null and str(entry.get("where", "")) in ["raid", "hub"]:
		place = "In " + world.display_name
	return place


## Your squad at the top of Contacts: the others in it, each a row, with the
## squad chat and a way out.
func _draw_squad() -> void:
	var mine := squad()
	if mine.is_empty():
		return
	_body.add_child(_section("YOUR SQUAD"))
	for member: Dictionary in mine.get("members", []):
		if member.id == my_id():
			continue
		var known := contact(member.id)
		_body.add_child(_person(known if not known.is_empty() else member.merged({"squad": true})))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 4)
	actions.add_child(_button("Squad chat", open_chat.bind(SocialService.SQUAD_CHAT)))
	actions.add_child(_button("Leave squad", leave_squad))
	_body.add_child(actions)


## Contacts' "Heading out now": who is listed at each gate's console in
## the Concourse (the snapshot's "heading_out"), with a Join that walks you
## to that console (`muster_walk_requested`).
func _draw_heading_out() -> void:
	var heading: Array = social().get("heading_out", [])
	var mine := str(social().get("muster", {}).get("world", ""))
	if heading.is_empty():
		return
	_body.add_child(_section("HEADING OUT NOW"))
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	for entry: Variant in heading:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var world := Worlds.get_world(str(entry.get("world", "")))
		if world == null:
			continue
		var names: PackedStringArray = []
		for person: Variant in entry.get("people", []):
			if typeof(person) == TYPE_DICTIONARY:
				names.append("you" if str(person.get("id", "")) == my_id() else str(person.get("name", "")))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var shown := _label("%s · %s" % [world.display_name, ", ".join(names)], 15, UiTheme.INK)
		shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(shown)
		if world.id != mine:
			row.add_child(_button("Join", walk_to_muster.bind(world.id)))
		box.add_child(row)
	_body.add_child(card)


func walk_to_muster(world_id: String) -> void:
	if world_id != "":
		muster_walk_requested.emit(world_id)


func _draw_messages(draft: String) -> void:
	if not online() and local_messages.is_empty():
		_offline_note()
		return
	if chat_with == "":
		var others := conversations()
		if not squad().is_empty() and SocialService.SQUAD_CHAT not in others:
			_body.add_child(_chat_row(SocialService.SQUAD_CHAT, "Talk to your squad", 0))
		for other in others:
			var thread := conversation_with(other)
			_body.add_child(_chat_row(other, str(thread[thread.size() - 1].text), unread_from(other)))
		if _body.get_child_count() == 0:
			_body.add_child(_label("No messages yet.", 15, DIM_INK))
			_body.add_child(_button("Find someone", open_app.bind("contacts")))
		if not online():
			_body.add_child(_label("Players' messages reach you online.", 13, DIM_INK))
		return
	var info := contact(chat_with)
	var squad_chat := chat_with == SocialService.SQUAD_CHAT
	var who := PanelContainer.new()
	who.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_face_line(who, _chat_portrait(chat_with, 52.0), chat_name(chat_with),
			_place_text(info) if info.get("online", false) else "", SYS)
	_body.add_child(who)
	var last_from := ""
	for message: Dictionary in conversation_with(chat_with):
		var mine: bool = message.from == my_id()
		# The name and time over a run of messages from one person, once.
		# The nearby log's lines are all "from" the log: told apart by name.
		var speaker := str(message.from_name) if message.get("nearby", false) else str(message.from)
		if speaker != last_from:
			var stamp := _label("%s  %s" % ["You" if mine else str(message.from_name),
					_local_time(float(message.get("time", 0)))], 11, DIM_INK)
			stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mine else HORIZONTAL_ALIGNMENT_LEFT
			_body.add_child(stamp)
			last_from = speaker
		_body.add_child(_bubble(str(message.text), mine))
	if local_names.has(chat_with):
		# Someone who lives on this phone only does not read replies.
		_compose = null
		_show_newest()
		return
	var row := HBoxContainer.new()
	_compose = LineEdit.new()
	_compose.max_length = SocialService.MAX_MESSAGE
	_compose.placeholder_text = "Message"
	_compose.text = draft
	_compose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var target := chat_with
	var send := func() -> void:
		var text := _compose.text
		_compose.text = ""
		send_message(target, text)
	_compose.text_submitted.connect(func(_t: String) -> void: send.call())
	row.add_child(_compose)
	row.add_child(_button("Send", send))
	if squad_chat and squad().is_empty():
		_dock.add_child(_label("You are not in a squad now. Invite someone from Contacts.", 12, DIM_INK))
	elif not squad_chat and not info.get("online", false):
		_dock.add_child(_label("They are offline. They will see it when they next sign in here.", 12, DIM_INK))
	_dock.add_child(row)
	_show_newest()


## Scrolls a chat to its newest line once the page is laid out: before that
## the page is as short as it was, and the newest line was left cut off.
func _show_newest() -> void:
	for i in 2:
		await get_tree().process_frame
		if app == "messages" and chat_with != "":
			_scroll.scroll_vertical = 1 << 20


## The widest a chat bubble grows, pixels on the glass.
const BUBBLE_MOST := 300.0


## One message in a chat: yours on the right in a cyan-edged bubble,
## theirs on the left in a plain one, each as wide as its words up to
## `BUBBLE_MOST`.
func _bubble(text: String, mine: bool) -> Control:
	var row := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel := PanelContainer.new()
	var box := _flat_box(SYS_HOVER if mine else PANEL_BG, Color(SYS, 0.6) if mine else Color(1, 1, 1, 0.08), 1, 10)
	panel.add_theme_stylebox_override("panel", box)
	var words := _label(text, 16, UiTheme.INK)
	panel.add_child(words)
	var font_size := roundi(16 * text_scale)
	var wide := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	panel.custom_minimum_size.x = minf(ceilf(wide) + 24.0, BUBBLE_MOST)
	if mine:
		row.add_child(spacer)
		row.add_child(panel)
	else:
		row.add_child(panel)
		row.add_child(spacer)
	return row


## A conversation in the list: a face, who, the last line and how many new.
func _chat_row(other: String, last: String, unread: int) -> PanelContainer:
	var row := TapRow.new()
	row.name = "Chat_" + other.validate_node_name()
	row.tapped.connect(open_chat.bind(other))
	var line := _face_line(row, _chat_portrait(other, 64.0), chat_name(other), last, UiTheme.INK if unread > 0 else DIM_INK)
	if unread > 0:
		var count := _label(str(unread), 13, SCREEN_BG)
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tag := StyleBoxFlat.new()
		tag.bg_color = MARK
		tag.content_margin_left = 9
		tag.content_margin_right = 9
		count.add_theme_stylebox_override("normal", tag)
		line.add_child(count)
	return row


func _draw_invites() -> void:
	if not online():
		_offline_note()
		return
	var list := invites()
	if list.is_empty():
		_body.add_child(_label("No invites right now.", 15, DIM_INK))
	for invite: Dictionary in list:
		var card := PanelContainer.new()
		_face_line(card, _portrait(str(invite.from), str(invite.from_name), 64.0, true), str(invite.from_name),
				invite_words(invite), SYS)
		var box: VBoxContainer = card.get_child(0)
		var row := HFlowContainer.new()
		row.add_child(_button("Accept", answer_invite.bind(int(invite.id), true)))
		row.add_child(_button("Decline", answer_invite.bind(int(invite.id), false)))
		box.add_child(row)
		_body.add_child(card)


## What an invite asks, in a few words: "Join them in Frostline, until 21:04".
static func invite_words(invite: Dictionary) -> String:
	var ask := "Visit their base"
	if invite.kind == "squad":
		ask = "Join their squad"
	elif invite.kind == "world":
		var world := Worlds.get_world(invite.get("world_id", ""))
		ask = "Raid %s" % world.display_name if world else "Join their raid"
	return "%s, until %s" % [ask, _local_time(float(invite.expires))]


## News, in two tabs: the updates (patch notes, newest first, the newest one
## open and the rest a headline to tap) and the
## roadmap (`SocialService.GAME_ROADMAP`: now, next, later).
func _draw_news() -> void:
	if news_tab == "roadmap":
		_draw_roadmap()
		return
	for entry: Dictionary in news():
		var title := str(entry.title)
		var card := TapRow.new()
		card.tapped.connect(func() -> void:
			news_open = "" if news_open == title else title
			refresh.call_deferred())
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(box)
		for spec: Array in [[title, 17, SYS], [str(entry.get("date", "")), 12, DIM_INK],
				[str(entry.get("body", "")) if news_open == title else "", 15, UiTheme.INK]]:
			if spec[0] != "":
				box.add_child(_label(spec[0], spec[1], spec[2]))
		_body.add_child(card)


## The roadmap: each stage named, what it means in a line, and a card for
## each thing in it.
func _draw_roadmap() -> void:
	for stage: Dictionary in SocialService.GAME_ROADMAP:
		var head := _section(str(stage.stage))
		head.add_theme_font_size_override("font_size", roundi(14 * text_scale))
		_body.add_child(head)
		_body.add_child(_label(str(stage.get("note", "")), 13, DIM_INK))
		for item: Dictionary in stage.items:
			var card := _card()
			var box: VBoxContainer = card.get_child(0)
			box.add_child(_label(str(item.title), 17, SYS))
			box.add_child(_label(str(item.body), 14, UiTheme.INK))
			_body.add_child(card)
	_body.add_child(_label("Plans change as we playtest, and nothing here has a date yet.", 13, DIM_INK))


# ----------------------------------------------------------------- notes ----

## Takes the phone out at a note found out in the world (`LoreObject`).
func read_note(id: String) -> void:
	_open_note(id)
	open()


func _open_note(id: String) -> void:
	open_app("notes")
	note_open = id
	refresh.call_deferred()


## The Notes app: what you have read out in the worlds (`Lore`), a world at
## a time, each one there to read again. What is still out there shows only
## as how many, never where.
func _draw_notes() -> void:
	var open_now := Lore.find(note_open) if note_open in Profile.lore_found else {}
	if not open_now.is_empty():
		_draw_note(open_now)
		return
	for world in Lore.worlds():
		var notes := Lore.of(world)
		var found := notes.filter(func(note: Dictionary) -> bool: return note.id in Profile.lore_found)
		var head := _section("%s  %d of %d" % [world.display_name, found.size(), notes.size()])
		_body.add_child(head)
		for note: Dictionary in found:
			var row := _button(str(note.title), _open_note.bind(str(note.id)))
			row.name = "Note_" + str(note.id)
			row.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_body.add_child(row)
		if found.is_empty():
			_body.add_child(_label("Nothing found here yet.", 14, DIM_INK))
	_body.add_child(_label("People leave words behind in the worlds, on a stake with a small blue lamp. Look at one and press %s to read it." % key_name("interact"),
			13, DIM_INK))


func _draw_note(note: Dictionary) -> void:
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	var what := str(note.object)
	box.add_child(_label("%s, %s" % [what.left(1).to_upper() + what.substr(1), str(note.place)], 13, DIM_INK))
	box.add_child(_label(str(note.title), 20, SYS))
	box.add_child(_label(str(note.text), 16, UiTheme.INK))
	_body.add_child(card)


# ---------------------------------------------------------------- racing ----

## Your racing league (`RaceLeague`): the server's account online, the
## local profile solo.
func racing() -> Dictionary:
	if linked() and net.account.has("racing"):
		return RaceLeague.clean(net.account.racing)
	return RaceLeague.clean(Profile.racing)


## The Racing app: your league and rating, your league's rivals and how you
## stand against each, and your last few races.
func _draw_racing() -> void:
	var state := racing()
	var league := int(state.league)
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	box.add_child(_label("%s LEAGUE" % RaceLeague.league_name(league).to_upper(), 22, SYS))
	var next := RaceLeague.next_from(league)
	box.add_child(_label("%d rating%s" % [int(state.rating), " · next league at %d" % next if next >= 0
			else " · the top league"], 17, UiTheme.INK))
	if RaceLeague.at_gate(state):
		box.add_child(_label("Beat %s in a race to move up." % RaceLeague.rival_name(RaceLeague.top_rival(league)),
				15, SYS))
	box.add_child(_label("%d races · %d wins · %d podiums" % [int(state.races), int(state.wins), int(state.podiums)],
			14, DIM_INK))
	var paid := int(state.paid) if int(state.day) == Contracts.today() else 0
	box.add_child(_label("Race pay today: %d of %d scrip" % [paid, RaceLeague.DAILY_CAP], 14, DIM_INK))
	_body.add_child(card)
	_body.add_child(_section("RIVALS"))
	var top := RaceLeague.top_rival(league)
	for id: String in RaceLeague.rivals_in(league):
		var row := _card()
		var row_box: VBoxContainer = row.get_child(0)
		var rec := RaceLeague.record_against(state, id)
		row_box.add_child(_label(RaceLeague.rival_name(id) + ("  · top rival" if id == top else ""), 17,
				SYS if id == top else UiTheme.INK))
		row_box.add_child(_label("You %d · them %d%s" % [int(rec[0]), int(rec[1]),
				" · they rate you now" if RaceLeague.humbled(state, id) else ""], 14, DIM_INK))
		_body.add_child(row)
	_body.add_child(_section("RECENT RACES"))
	var recent: Array = state.recent
	if recent.is_empty():
		_body.add_child(_label("No races yet. In Meridian, take a machine from a pit bay and pick Race on "
				+ "the watch's race icon.", 15, DIM_INK))
	for entry: Dictionary in recent:
		var place := int(entry.place)
		_body.add_child(_label("%s   %s   %+d" % ["P%d/%d" % [place, int(entry.field)] if place > 0 else "DNF",
				str(entry.track).capitalize(), int(entry.points)], 15, UiTheme.INK))


# --------------------------------------------------------------- servers ----

## `Main`'s line on going online. Shown in the Servers app.
func set_link_status(text: String) -> void:
	if text == link_status:
		return
	link_status = text
	if is_open and app == "servers":
		refresh()


## `Main`: a server said this game is out of date (or, false, it was not).
func set_update_needed(on: bool) -> void:
	if on == update_needed:
		return
	update_needed = on
	if is_open and app == "servers":
		refresh()


## A server's identity changed (see `server_changed`); {} clears the warning.
func set_server_changed(info: Dictionary) -> void:
	if info == server_changed:
		return
	server_changed = info
	if is_open and app == "servers":
		refresh()


## Trusts the changed server's new certificate and joins it again.
func trust_changed_server() -> void:
	if server_changed.is_empty() or linked():
		return
	var host := str(server_changed.get("host", ""))
	var now := str(server_changed.get("certificate", ""))
	# Trusting it says it is the same server: the account there is still
	# kept under the secret this game made for the old certificate.
	Profile.server_changed(NetSession.ServerTrust.realm_of(NetSession.ServerTrust.known(host)),
			NetSession.ServerTrust.realm_of(now))
	NetSession.ServerTrust.remember(host, now)
	var address := str(server_changed.get("address", server_changed.get("host", "")))
	set_server_changed({})
	join_requested.emit(address)


## Gets the latest build: the game's own updater where it runs (an installed
## game), else the download page in the player's browser.
func get_update() -> void:
	match Updater.state:
		"off":
			OS.shell_open(NetSession.UPDATE_URL)
		"reinstall", "stuck":
			Updater.open_downloads()
		"ready":
			restart_for_update()
		_:
			Updater.check()


## Restarts the game into the downloaded build, saving first. Online it
## asks `Main`, which leaves the server first (never from out in a world).
func restart_for_update() -> void:
	if Updater.state != "ready":
		return
	if linked():
		update_restart_requested.emit()
		return
	Profile.save()
	Updater.restart_now()


## Starts a server on this computer and heads out to it. The base's door
## leads to your own server from then on.
func host_server() -> void:
	if linked():
		return
	Profile.use_own_server()
	host_requested.emit()


## Joins the server at `address` ("host" or "host:port"). Once it lets you
## in, the base's door leads there.
func join_server(address: String) -> void:
	if linked():
		return
	var clean := address.strip_edges()
	if clean == "":
		set_link_status("Type the server's address first.")
		return
	_address_draft = clean
	Profile.last_server = clean
	Profile.save()
	join_requested.emit(clean)


## Joins the official server, and the base's door leads there again.
func join_official() -> void:
	if linked() or NetSession.ServerTrust.default_host() == "":
		return
	join_requested.emit(NetSession.ServerTrust.default_host())


## Leaves the server you are on (or stops trying to reach it).
func leave_server() -> void:
	if linked():
		leave_server_requested.emit()


## The base's door goes back to starting a server of your own.
func forget_home_server() -> void:
	Profile.use_own_server()
	refresh()


## The Servers app. Offline: your name, hosting here, joining a friend by
## address, and where the base's door leads. Linked: who you are there, which
## server it is, and leaving it.
## The Report app: a line about what went wrong, sent with the game's log,
## the build and where you are (`Main`, `BugReport`).
func _draw_report() -> void:
	_body.add_child(_label("Say what happened and what you expected. The game's log and where you are go with it.", 15, Color(0.75, 0.75, 0.75)))
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	var edit := LineEdit.new()
	edit.name = "ReportEdit"
	edit.max_length = 600
	edit.placeholder_text = "What happened?"
	edit.text = _report_draft
	edit.text_changed.connect(func(text: String) -> void: _report_draft = text)
	edit.text_submitted.connect(func(_text: String) -> void: send_report())
	box.add_child(edit)
	box.add_child(_button("Sending..." if report_sending else "Send report", send_report))
	_body.add_child(card)
	if report_status != "":
		_body.add_child(_label(report_status, 14, SYS))


## Sends what the Report app holds (its Send button and Enter).
func send_report() -> void:
	if report_sending:
		return
	if _report_draft.strip_edges() == "":
		set_report_status("Write what happened first.", false)
		return
	report_sending = true
	report_status = "Sending..."
	if app == "report":
		refresh()
	report_requested.emit(_report_draft.strip_edges())


## DEV MODE: the Console app: what it printed, a line to type a command
## (Enter runs it, up and down step through the ones typed before) and a
## row of the common ones to tap.
func _draw_console() -> void:
	if not DevMode.active():
		_body.add_child(_label("Turn dev mode on (Settings, Dev tab) to use the console.", 15, DIM_INK))
		return
	var edit := LineEdit.new()
	edit.name = "ConsoleEdit"
	edit.max_length = 200
	edit.placeholder_text = "Command (help)"
	edit.text = _console_draft
	edit.text_changed.connect(func(text: String) -> void: _console_draft = text)
	edit.text_submitted.connect(func(text: String) -> void: run_console(text))
	edit.gui_input.connect(_console_keys.bind(edit))
	_body.add_child(edit)
	var quick := GridContainer.new()
	quick.columns = 3
	quick.add_theme_constant_override("h_separation", 6)
	quick.add_theme_constant_override("v_separation", 6)
	for command: String in CONSOLE_QUICK:
		var button := _button(command, run_console.bind(command))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick.add_child(button)
	_body.add_child(quick)
	# What it printed, the newest command and its answer first.
	var log := _card()
	var lines: VBoxContainer = log.get_child(0)
	var blocks: Array = []
	for line: String in console_lines:
		if line.begins_with("> ") or blocks.is_empty():
			blocks.append([])
		blocks[blocks.size() - 1].append(line)
	blocks.reverse()
	if blocks.is_empty():
		blocks = [["Solo worlds only. Type help, or tap a command above."]]
	for block: Array in blocks.slice(0, 6):
		for line: String in block:
			var label := _label(line, 13, UiTheme.INK if line.begins_with("> ") else DIM_INK)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lines.add_child(label)
	_body.add_child(log)
	if _console_draft != "" or console_history.size() > 0:
		edit.grab_focus.call_deferred()


## DEV MODE: up and down step back through the commands typed before.
func _console_keys(event: InputEvent, edit: LineEdit) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or console_history.is_empty():
		return
	if key.keycode == KEY_UP:
		_console_back = mini(_console_back + 1, console_history.size())
	elif key.keycode == KEY_DOWN:
		_console_back = maxi(_console_back - 1, 0)
	else:
		return
	edit.accept_event()
	edit.text = "" if _console_back == 0 else console_history[console_history.size() - _console_back]
	edit.caret_column = edit.text.length()
	_console_draft = edit.text


## DEV MODE: runs a command (Enter or a tap) through `Main`.
func run_console(line: String) -> void:
	line = line.strip_edges()
	if line == "":
		return
	_console_draft = ""
	_console_back = 0
	if console_history.is_empty() or console_history[console_history.size() - 1] != line:
		console_history.append(line)
	add_console_lines(["> " + line])
	console_command.emit(line)


## DEV MODE: what a command printed (`Main`, from `DevConsole.run`).
func add_console_lines(lines: Array) -> void:
	for line: Variant in lines:
		console_lines.append(str(line))
	while console_lines.size() > CONSOLE_KEPT:
		console_lines.pop_front()
	if app == "console":
		# Deferred: the button or line that ran it goes with the redraw.
		refresh.call_deferred()


## How the last report went (`Main`, from `BugReport.finished`). A sent one
## clears the draft.
func set_report_status(text: String, sent: bool) -> void:
	report_sending = false
	report_status = text
	if sent:
		_report_draft = ""
	if app == "report":
		refresh()


func _draw_servers() -> void:
	_address_edit = null
	_recovery_edit = null
	if linked():
		var card := _card()
		var box: VBoxContainer = card.get_child(0)
		if net.account.is_empty():
			box.add_child(_label("Connecting%s..." % (" to " + link_where if link_where != "" else ""), 19, SYS))
			if link_status != "":
				box.add_child(_label(link_status, 14, DIM_INK))
			box.add_child(_button("Stop", leave_server))
			_body.add_child(card)
			return
		box.add_child(_label("Connected as %s" % str(net.account.get("name", "")), 19, SYS))
		if link_where != "":
			box.add_child(_label("On %s" % link_where, 15, UiTheme.INK))
		var world := Worlds.get_world(net.world_id)
		if world != null:
			box.add_child(_label(("You are in %s." % world.display_name) if world.safe_zone
					else "Open a portal from your watch's Mission tab to deploy to %s." % world.display_name,
					14, DIM_INK))
		box.add_child(_label("Your stash here is separate from your solo one.", 13, DIM_INK))
		_body.add_child(card)
		if link_status != "":
			_body.add_child(_label(link_status, 14, SYS))
		_draw_recovery_code()
		if Updater.state != "off":
			_draw_game_updates()
		_body.add_child(_button("Leave the server", leave_server))
		return

	var official := NetSession.ServerTrust.default_host()
	_body.add_child(_label("You are playing solo. Your solo stash stays on this computer and never moves online.",
			13, DIM_INK))
	if link_status != "":
		_body.add_child(_label(link_status, 14, SYS))
	if update_needed:
		var update_card := _card()
		var update_box: VBoxContainer = update_card.get_child(0)
		update_box.add_child(_label("Update needed", 17, SYS))
		update_box.add_child(_label("That server runs a newer version of the game. Get the latest build, "
				+ "start it, and join again.", 13, DIM_INK))
		if Updater.state != "off":
			update_box.add_child(_label(Updater.status_line(), 14, UiTheme.INK))
		update_box.add_child(_button("Get the update", get_update))
		_body.add_child(update_card)
	elif Updater.state != "off":
		_draw_game_updates()
	if not server_changed.is_empty():
		var changed_card := _card()
		var changed_box: VBoxContainer = changed_card.get_child(0)
		changed_box.add_child(_label("This server changed", 17, SYS))
		changed_box.add_child(_label("%s shows a different identity from the last time you joined. "
				% str(server_changed.get("host", "")).left(64)
				+ "Its host may have reset it, or someone may be pretending to be it. "
				+ "Ask its host which code it shows before you trust it.", 13, DIM_INK))
		changed_box.add_child(_label("Was %s   Now %s" % [server_changed.get("was", "?"), server_changed.get("now", "?")],
				14, UiTheme.INK))
		changed_box.add_child(_button("Trust it and join", trust_changed_server))
		changed_box.add_child(_button("Don't trust it", func() -> void: set_server_changed({})))
		_body.add_child(changed_card)
	var name_card := _card()
	var name_box: VBoxContainer = name_card.get_child(0)
	name_box.add_child(_label("Your name", 14, DIM_INK))
	var name_edit := LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.text = Profile.player_name
	name_edit.max_length = 20
	name_edit.text_changed.connect(func(text: String) -> void: Profile.player_name = text)
	name_edit.text_submitted.connect(func(_text: String) -> void: Profile.save())
	name_edit.focus_exited.connect(Profile.save)
	name_edit.focus_entered.connect(func() -> void: _link_focus = "name")
	name_box.add_child(name_edit)
	_body.add_child(name_card)

	if official != "":
		var official_card := _card()
		var official_box: VBoxContainer = official_card.get_child(0)
		official_box.add_child(_label("The official server", 17, UiTheme.INK))
		official_box.add_child(_label("Where everyone meets. Your account there starts fresh.", 13, DIM_INK))
		var join_button := _button("Join the official server", join_official)
		join_button.name = "JoinOfficial"
		official_box.add_child(join_button)
		_body.add_child(official_card)

	var host_card := _card()
	var host_box: VBoxContainer = host_card.get_child(0)
	host_box.add_child(_label("Your own server", 17, UiTheme.INK))
	host_box.add_child(_label("Runs on this computer. Friends join by its address.",
			13, DIM_INK))
	host_box.add_child(_button("Host here and head out", host_server))
	_body.add_child(host_card)

	var join_card := _card()
	var join_box: VBoxContainer = join_card.get_child(0)
	join_box.add_child(_label("A friend's server", 17, UiTheme.INK))
	_address_edit = LineEdit.new()
	_address_edit.name = "AddressEdit"
	_address_edit.text = _address_draft if _address_draft != "" else Profile.last_server
	_address_edit.placeholder_text = "Server address"
	_address_edit.text_changed.connect(func(text: String) -> void: _address_draft = text)
	_address_edit.text_submitted.connect(join_server)
	_address_edit.focus_entered.connect(func() -> void: _link_focus = "address")
	join_box.add_child(_address_edit)
	var edit := _address_edit
	join_box.add_child(_button("Join", func() -> void: join_server(edit.text)))
	_body.add_child(join_card)

	var move_card := _card()
	var move_box: VBoxContainer = move_card.get_child(0)
	move_box.add_child(_label("Move your account here", 17, UiTheme.INK))
	move_box.add_child(_label("Fill in that account's name and server address above, then the recovery code you made "
			+ "there. The other computer stops signing in to it.", 13, DIM_INK))
	_recovery_edit = LineEdit.new()
	_recovery_edit.name = "RecoveryEdit"
	_recovery_edit.text = _recovery_draft
	_recovery_edit.placeholder_text = "Recovery code"
	_recovery_edit.max_length = 32
	_recovery_edit.text_changed.connect(func(text: String) -> void: _recovery_draft = text)
	_recovery_edit.focus_entered.connect(func() -> void: _link_focus = "recovery")
	move_box.add_child(_recovery_edit)
	var code_edit := _recovery_edit
	var address_edit := _address_edit
	if official != "":
		move_box.add_child(_button("Move it here from the official server", func() -> void:
			recover_account(official, code_edit.text)))
	move_box.add_child(_button("Move it here and join" if official == ""
			else "Move it here from the address above", func() -> void:
		recover_account(address_edit.text, code_edit.text)))
	_body.add_child(move_card)

	var door := _card()
	var door_box: VBoxContainer = door.get_child(0)
	var leads := Profile.door_server()
	if leads != "":
		door_box.add_child(_label("Your base's door leads to the official server." if leads == official
				else "Your base's door leads to %s, the server you joined last." % leads, 13, DIM_INK))
		door_box.add_child(_button("Host my own instead", forget_home_server))
	else:
		door_box.add_child(_label("Your base's door starts a server of your own. Join another here and it leads there.",
				13, DIM_INK))
	_body.add_child(door)
	match _link_focus:
		"name": name_edit.grab_focus.call_deferred()
		"address": _address_edit.grab_focus.call_deferred()
		"recovery": _recovery_edit.grab_focus.call_deferred()


## The Servers app's card on the account's recovery code: how to make one,
## and the one just made, shown until you leave the server.
func _draw_recovery_code() -> void:
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	box.add_child(_label("Recovery code", 17, UiTheme.INK))
	if recovery_shown != "":
		var code := _label(recovery_shown, 24, MARK)
		code.name = "RecoveryCode"
		box.add_child(code)
		box.add_child(_label("Write it down now: it is shown only this once. With it and your name, you can move "
				+ "this account to another computer. Anyone who has both can too, so keep it to yourself.", 13, DIM_INK))
		box.add_child(_button("Make a new code (this one stops working)", make_recovery_code))
	else:
		box.add_child(_label("Your account here is tied to this computer. A recovery code moves it to another one "
				+ "if you reinstall or change computers. Making one cancels any code you made before.", 13, DIM_INK))
		box.add_child(_button("Make a recovery code", make_recovery_code))
	if recovery_error != "":
		box.add_child(_label(recovery_error, 13, WARN))
	_body.add_child(card)


## The Servers app's card on the game's own updates (`Updater`): the build
## running, a download under way, and what to press when there is something
## to do.
func _draw_game_updates() -> void:
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	box.add_child(_label("Game updates", 17, UiTheme.INK))
	box.add_child(_label(Updater.status_line(), 13, DIM_INK))
	match Updater.state:
		"ready":
			box.add_child(_button("Restart and update", restart_for_update))
		"reinstall", "stuck":
			box.add_child(_button("Get the new version", Updater.open_downloads))
		"current", "failed", "idle":
			box.add_child(_button("Check now", Updater.check))
	_body.add_child(card)


## Each choice of the look as a row to scroll through: arrows, the mouse
## wheel over the row, or the keys. Only starter clothes and outfits the
## player owns are offered, so this is their wardrobe.
func _draw_mirror() -> void:
	if wardrobe == null:
		_body.add_child(_label("Your wardrobe is not here.", 15, UiTheme.INK))
		return
	var line := "< > or scroll to change."
	if dressing:
		line += " Drag beside the phone to turn."
	_body.add_child(_label(line, 13, Color(0.7, 0.7, 0.7)))
	if mirror_up:
		var lower := _button("Put the phone down to see it all", set_mirror_lowered.bind(true))
		lower.focus_mode = Control.FOCUS_NONE
		_body.add_child(lower)
	_add_saved_looks()
	var keys := wardrobe.pick_keys()
	mirror_row = clampi(mirror_row, 0, keys.size() - 1)
	for i in keys.size():
		if keys[i] == "body":
			var offer := _button("Stop trying on" if wardrobe.try_ons else "Try on the Tailor's clothes", mirror_try_ons)
			offer.name = "TryOns"
			offer.focus_mode = Control.FOCUS_NONE
			_body.add_child(offer)
			if wardrobe.try_ons:
				_body.add_child(_label("Only you see what you try on. It comes off when you leave the mirror.", 12, DIM_INK))
		var row := _mirror_row(keys[i], i == mirror_row)
		_body.add_child(row)
		if i == mirror_row:
			# On the first row the page shows its top, saved looks and all, and
			# on the last its end (below): the wheel only moves between rows,
			# so nothing else would.
			_follow = row if i > 0 else _body.get_child(0)
	_body.add_child(_label("Changes save as you go. Face rows bring the view in close.", 13, Color(0.6, 0.6, 0.6)))
	var shuffle := _button("Surprise me", func() -> void: wardrobe.randomize_look())
	shuffle.focus_mode = Control.FOCUS_NONE
	_body.add_child(shuffle)
	var under := _label("It leaves locked rows alone.", 12, DIM_INK)
	_body.add_child(under)
	if mirror_row == keys.size() - 1:
		_follow = under


## The saved looks, a picture each: a tap puts one on, a tap on the "+" keeps
## the look worn. The one worn is lit and can be removed.
func _add_saved_looks() -> void:
	_body.add_child(_section("SAVED LOOKS"))
	var strip := HBoxContainer.new()
	strip.name = "SavedLooks"
	strip.add_theme_constant_override("separation", 5)
	_body.add_child(strip)
	var worn := wardrobe.saved_at()
	var can_save := worn < 0 and not wardrobe.trying()
	for i in Human.SAVED_MAX:
		var kept := i < wardrobe.saved.size()
		var card := LookPictures.Card.new(wardrobe.saved[i] if kept else {}, SAVED_WIDE)
		card.tint = SYS
		card.worn = kept and i == worn
		card.adds = can_save and i == wardrobe.saved.size()
		if kept:
			card.tapped.connect(mirror_wear_saved.bind(i))
		elif card.adds:
			card.tapped.connect(mirror_save)
		strip.add_child(card)
	if worn >= 0:
		var remove := _button("Tap again to remove it" if mirror_removing else "Remove this look", mirror_remove)
		remove.name = "RemoveLook"
		remove.focus_mode = Control.FOCUS_NONE
		_body.add_child(remove)
	var note := mirror_note
	if note == "" and wardrobe.trying():
		note = "A look with something you are trying on can't be saved."
	elif note == "" and worn < 0:
		note = "Tap + to keep the look you have on." if can_save and wardrobe.saved.size() < Human.SAVED_MAX \
				else "All six are taken. Put one on to remove it."
	if note != "":
		_body.add_child(_label(note, 12, DIM_INK))


## Keeps the look worn now.
func mirror_save() -> void:
	mirror_note = ""
	wardrobe.save_look()
	refresh.call_deferred()


## Puts a saved look on, and says so if some of it is not owned here.
func mirror_wear_saved(at: int) -> void:
	var missing := wardrobe.wear_saved(at)
	mirror_note = "You don't own all of that one here, so plain clothes stand in." if missing > 0 else ""
	mirror_removing = false
	refresh.call_deferred()


## Removes the saved look worn now, on the second tap.
func mirror_remove() -> void:
	if mirror_removing:
		wardrobe.remove_saved(wardrobe.saved_at())
	mirror_removing = not mirror_removing
	refresh.call_deferred()


## Offers the clothes the Tailor sells too, to try on, or takes them off.
func mirror_try_ons() -> void:
	wardrobe.set_try_ons(not wardrobe.try_ons)
	refresh.call_deferred()


## Scrolls the page so the row `_follow` names shows whole, with a little
## of its neighbours. It waits for the page's layout: a redraw rebuilds the
## rows, and until they are sorted their places (and how far the page can
## scroll) are not known, which left the page where it was (Caleb's
## feedback: the highlight moved, the screen stayed at the bottom).
func _keep_in_view() -> void:
	if _follow == null:
		return
	if not is_instance_valid(_follow) or not _body.is_ancestor_of(_follow):
		_follow = null
		return
	var view := _scroll.size.y
	var bar := _scroll.get_v_scroll_bar()
	if _follow.size.y <= 0.0 or view <= 0.0 or bar.max_value < _body.size.y - 1.0:
		return
	var top := _follow.position.y - FOLLOW_MARGIN
	var bottom := _follow.position.y + _follow.size.y + FOLLOW_MARGIN
	var at := float(_scroll.scroll_vertical)
	if top < at:
		at = top
	elif bottom > at + view:
		at = bottom - view
	_scroll.scroll_vertical = int(clampf(at, 0.0, maxf(_body.size.y - view, 0.0)))
	_follow = null


func _mirror_row(key: String, selected: bool) -> PanelContainer:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	var open := selected and mirror_picking
	style.bg_color = Color(0.2, 0.15, 0.08, 0.97) if open else Color(0.12, 0.11, 0.1, 0.95) if selected else Color(0.08, 0.075, 0.07, 0.9)
	style.border_color = SYS if selected else Color(0.2, 0.19, 0.17)
	style.set_border_width_all(4 if open else 2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", style)
	card.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button == null or not button.pressed:
			return
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		# Taken before the redraw below frees this row. A click opens the
		# row for the wheel, and a click on the open row closes it.
		card.accept_event()
		var at := wardrobe.pick_keys().find(key)
		mirror_picking = not (mirror_picking and at == mirror_row)
		mirror_row = at
		refresh.call_deferred())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(row)
	var back := _button("<", mirror_step.bind(key, -1))
	back.focus_mode = Control.FOCUS_NONE
	back.custom_minimum_size = Vector2(40, 40)
	row.add_child(back)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	middle.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(middle)
	var at: Array = wardrobe.pick_position(key)
	var head := _label("%s   %d / %d" % [wardrobe.pick_title(key).to_upper(), at[0] + 1, at[1]], 12,
			SYS if selected else Color(0.6, 0.6, 0.6))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(head)
	var value := _label(wardrobe.pick_label(key), 19, UiTheme.INK)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(value)
	var source := wardrobe.pick_source(key)
	if source != "":
		var from := _label(source, 12, Color(0.65, 0.6, 0.55))
		from.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		middle.add_child(from)
	for label: Label in [head, value]:
		label.mouse_filter = Control.MOUSE_FILTER_PASS
	var next := _button(">", mirror_step.bind(key, 1))
	next.focus_mode = Control.FOCUS_NONE
	next.custom_minimum_size = Vector2(40, 40)
	row.add_child(next)
	var lock := RowLock.new()
	lock.shut = key in wardrobe.locked
	lock.pressed.connect(func() -> void:
		wardrobe.toggle_lock(key)
		refresh.call_deferred())
	row.add_child(lock)
	return card


## A Mirror row's padlock: shut, "Surprise me" leaves the row as it is.
class RowLock extends Button:
	var shut := false

	func _init() -> void:
		name = "Lock"
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(34, 40)

	func _draw() -> void:
		var c := size * 0.5 + Vector2(0, 4)
		var ink := SYS if shut else Color(DIM_INK, 0.9 if is_hovered() else 0.5)
		var case := Rect2(c - Vector2(8, 5), Vector2(16, 12))
		draw_rect(case, ink, shut, -1.0 if shut else 2.0)
		# The shackle, swung off one side while it is open.
		var at := c + Vector2(0.0 if shut else 7.0, -7)
		draw_arc(at, 5.0, PI, TAU, 12, ink, 2.0, true)
		draw_line(at + Vector2(-5, 0), at + Vector2(-5, 3), ink, 2.0)
		if shut:
			draw_line(at + Vector2(5, 0), at + Vector2(5, 3), ink, 2.0)


## Settings › Input's keys (Caleb: "easy to read and adjust"): every
## action once, in `KEY_GROUPS`, its name on the left and its key as a cap
## on the right. Click a cap and press the new key or mouse button (Esc or
## a left click keeps the old one). `GameSettings.rebind` swaps it with any
## action already on that key, so no two share one, and the swap is said at
## the top; a changed key has its own reset beside it, and every key goes
## back at once from the top. The how-to-play list (`CONTROLS`: flying,
## melee, the watch, vehicles) is folded away below, a section at a time.
func _draw_controls() -> void:
	_body.add_child(_section("KEYS"))
	_body.add_child(_label("Click a key, then press the new one. Esc keeps it.", 13, DIM_INK))
	if swap_note != "":
		var note := _label(swap_note, 13, MARK)
		note.name = "SwapNote"
		_body.add_child(note)
	if GameSettings.bindings_changed():
		var all := _button("Reset every key", func() -> void:
			rebinding = ""
			swap_note = ""
			GameSettings.reset_bindings()
			refresh.call_deferred())
		all.name = "ResetAllKeys"
		_body.add_child(all)
	for group: Array in KEY_GROUPS:
		_body.add_child(_section(group[0]))
		var card := _card()
		var box: VBoxContainer = card.get_child(0)
		box.add_theme_constant_override("separation", 2)
		for row: Array in group[1]:
			box.add_child(_key_row(row[0], row[1]))
		_body.add_child(card)
	_body.add_child(_section("HOW IT PLAYS"))
	_body.add_child(_label("Tap a section to see what each key does in it.", 13, DIM_INK))
	for section: Array in CONTROLS:
		var open: bool = guide_open.has(section[0])
		var head := _button(("v  " if open else ">  ") + str(section[0]).capitalize(), func() -> void:
			if guide_open.has(section[0]):
				guide_open.erase(section[0])
			else:
				guide_open[section[0]] = true
			refresh.call_deferred())
		head.name = "Guide_" + str(section[0]).replace(" ", "_").replace(":", "")
		head.alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.focus_mode = Control.FOCUS_NONE
		_body.add_child(head)
		if not open:
			continue
		var card := _card()
		var box: VBoxContainer = card.get_child(0)
		for row: Array in section[1]:
			box.add_child(_label(row[0], 14, UiTheme.INK))
			var keys := _label(controls_text(row[1]), 13, SYS)
			keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			box.add_child(keys)
		_body.add_child(card)


## One line of the key list: the name, the key cap, and a reset when the
## key is not the one it came with.
func _key_row(action: String, shown: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var name := _label(shown, 14, UiTheme.INK)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name)
	var cap := _key_cap(action)
	cap.custom_minimum_size = Vector2(176, 40)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cap)
	var reset := _button("x", func() -> void:
		rebinding = ""
		swap_note = ""
		GameSettings.reset_binding(action)
		refresh.call_deferred())
	reset.name = "Reset_" + action
	reset.focus_mode = Control.FOCUS_NONE
	reset.tooltip_text = "Put back"
	reset.custom_minimum_size = Vector2(34, 40)
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.add_theme_font_size_override("font_size", roundi(12 * text_scale))
	# Kept in place but unseen when unchanged, so every cap lines up.
	reset.modulate.a = 1.0 if GameSettings.binding_changed(action) else 0.0
	reset.disabled = not GameSettings.binding_changed(action)
	row.add_child(reset)
	return row


## A key cap for `action`: its keys now, or "Press a key" while it waits.
func _key_cap(action: String) -> Button:
	var waiting := rebinding == action
	var cap := _button("Press a key" if waiting else key_name(action), _start_rebind.bind(action))
	cap.name = "Key_" + action
	cap.focus_mode = Control.FOCUS_NONE
	cap.clip_text = true
	cap.add_theme_font_size_override("font_size", roundi(13 * text_scale))
	cap.add_theme_color_override("font_color", MARK if waiting else SYS)
	cap.add_theme_color_override("font_hover_color", MARK if waiting else SYS)
	return cap


## A `CONTROLS` key spec split into its words and its actions, in order:
## ["text", "Hold "], ["action", "jump"].
static func controls_parts(spec: String) -> Array:
	var out := []
	var at := 0
	while at < spec.length():
		var open := spec.find("{", at)
		var end := spec.find("}", open) if open >= 0 else -1
		if open < 0 or end < 0:
			out.append(["text", spec.substr(at)])
			break
		if open > at:
			out.append(["text", spec.substr(at, open - at)])
		out.append(["action", spec.substr(open + 1, end - open - 1)])
		at = end + 1
	return out


## The action waiting for its new key ("" when none is).
var rebinding := ""
## What the last rebind swapped, said at the top of the key list until the
## next one ("" when nothing was).
var swap_note := ""
## The how-to-play sections opened under the key list, by name.
var guide_open := {}


func _start_rebind(action: String) -> void:
	rebinding = "" if rebinding == action else action
	refresh.call_deferred()


## Says what a rebind swapped: "Interact is now on K; Helmet moved to F".
func _note_swap(action: String, other: String) -> void:
	swap_note = ""
	if other == "":
		return
	swap_note = "%s is now on %s. %s moved to %s." % [action_title(action), key_name(action),
			action_title(other), key_name(other)]


## An action's name as the key list shows it.
static func action_title(action: String) -> String:
	for group: Array in KEY_GROUPS:
		for row: Array in group[1]:
			if row[0] == action:
				return str(row[1])
	return action.capitalize()


## While a key cap waits: the next key or mouse button pressed is the new
## binding, Esc keeps the old. Returns true when it took the event.
func _capture_rebind(event: InputEvent) -> bool:
	if rebinding == "":
		return false
	var key := event as InputEventKey
	var button := event as InputEventMouseButton
	if key != null:
		if not key.pressed or key.echo:
			return true
		if key.physical_keycode != KEY_ESCAPE and key.keycode != KEY_ESCAPE:
			_note_swap(rebinding, GameSettings.rebind(rebinding, key))
	elif button != null:
		if not button.pressed or button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return false
		if button.button_index == MOUSE_BUTTON_LEFT:
			# The left button is how the phone is used: a click anywhere lets
			# the key cap go and does what it would have done.
			rebinding = ""
			refresh.call_deferred()
			return false
		_note_swap(rebinding, GameSettings.rebind(rebinding, button))
	else:
		return false
	rebinding = ""
	refresh.call_deferred()
	return true


## A `CONTROLS` key spec with each `{action}` replaced by its bound keys.
static func controls_text(spec: String) -> String:
	var out := spec
	var at := out.find("{")
	while at >= 0:
		var end := out.find("}", at)
		if end < 0:
			break
		var shown := key_name(out.substr(at + 1, end - at - 1))
		out = out.left(at) + shown + out.substr(end + 1)
		at = out.find("{", at + shown.length())
	return out


## The keys and buttons bound to an input action, as a player reads them
## ("F", "Left mouse or Mouse back"). "?" when nothing is bound.
static func key_name(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	var names: Array[String] = []
	for event: InputEvent in InputMap.action_get_events(action):
		var shown := _event_name(event)
		if shown != "" and shown not in names:
			names.append(shown)
	return " or ".join(names) if not names.is_empty() else "?"


static func _event_name(event: InputEvent) -> String:
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "Left mouse"
			MOUSE_BUTTON_RIGHT: return "Right mouse"
			MOUSE_BUTTON_MIDDLE: return "Middle mouse"
			MOUSE_BUTTON_XBUTTON1: return "Mouse back"
			MOUSE_BUTTON_XBUTTON2: return "Mouse forward"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel down"
		return "Mouse %d" % (event as InputEventMouseButton).button_index
	if event is InputEventKey:
		var key := event as InputEventKey
		var code := key.physical_keycode
		if code != KEY_NONE:
			# The key in that spot on this keyboard's layout (Z on AZERTY for W).
			if DisplayServer.get_name() != "headless":
				code = DisplayServer.keyboard_get_keycode_from_physical(code)
		else:
			code = key.keycode
		return OS.get_keycode_string(code)
	return ""


## The tabs under the Settings app's name; none for any other app.
func _build_tabs() -> void:
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	_tabs.visible = app == "settings" or app == "news" or (app == "contacts" and online())
	if app == "contacts":
		for tab: String in CONTACTS_TABS:
			var shown := _tab_button(CONTACTS_TAB_NAMES[tab], tab == contacts_tab)
			shown.name = "ContactsTab_" + tab
			shown.pressed.connect(open_contacts_tab.bind(tab))
			_tabs.add_child(shown)
		return
	if app == "news":
		for tab: String in NEWS_TABS:
			var shown := _tab_button(NEWS_TAB_NAMES[tab], tab == news_tab)
			shown.name = "NewsTab_" + tab
			shown.pressed.connect(open_news_tab.bind(tab))
			_tabs.add_child(shown)
		return
	if app != "settings":
		return
	var tabs := settings_tabs()
	if settings_tab not in tabs:
		settings_tab = tabs[0]
	for tab: String in tabs:
		var button := _tab_button(SETTINGS_TAB_NAMES[tab], tab == settings_tab)
		button.pressed.connect(open_settings_tab.bind(tab))
		_tabs.add_child(button)


## One tab under an app's name, lit when it is the open one.
func _tab_button(text: String, lit: bool) -> Button:
	var button := Button.new()
	button.text = text.to_upper()
	button.toggle_mode = true
	button.button_pressed = lit
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", roundi(13 * text_scale))
	if lit:
		button.add_theme_color_override("font_color", SYS)
		button.add_theme_stylebox_override("normal", _flat_box(SYS_PRESSED, SYS, 2, 6))
	return button


## Opens the News app at its updates or its roadmap.
func open_news_tab(tab: String) -> void:
	news_tab = tab
	if app != "news":
		open_app("news")
	else:
		_scroll.scroll_vertical = 0
		refresh.call_deferred()


## Opens Contacts at everyone ("people") or the people you met ("recent").
func open_contacts_tab(tab: String) -> void:
	contacts_tab = tab
	reporting = ""
	if app != "contacts":
		open_app("contacts")
	else:
		_scroll.scroll_vertical = 0
		# Deferred: the tab that was clicked is freed by the redraw.
		refresh.call_deferred()


## People you met in your last few lives, newest first (`SocialService`'s
## snapshot "recent"): each with "id", "name", "how", "time", "online",
## "saved", "friend", "squad" and "muted".
func recent_people() -> Array:
	return social().get("recent", [])


## The Settings tabs on offer here: the dev tab only where dev mode is
## available (DEV MODE).
func settings_tabs() -> Array[String]:
	var out: Array[String] = []
	for tab: String in SETTINGS_TABS:
		if tab != "dev" or DevMode.available():  # DEV MODE
			out.append(tab)
	return out


## Opens the Settings app at one of its tabs.
func open_settings_tab(tab: String) -> void:
	settings_tab = tab
	if app != "settings":
		open_app("settings")
	else:
		# Deferred: the tab that was clicked is freed by the redraw.
		refresh.call_deferred()


## A tap on the power button or Settings' Quit: the first arms it and says
## what quitting does here, a second within `quit_confirm_time` quits.
func ask_quit() -> void:
	if quit_armed():
		_quit_armed_until = 0
		quit_requested.emit()
		return
	_quit_armed_until = Time.get_ticks_msec() + int(quit_confirm_time * 1000.0)
	show_notice("Tap the power button again to quit. " + quit_note(), quit_confirm_time, "quit", true)


## True while a first tap on quit waits for its second.
func quit_armed() -> bool:
	return _quit_armed_until > 0 and Time.get_ticks_msec() < _quit_armed_until


## What quitting would do where you are, in one line.
func quit_note() -> String:
	var note := str(quit_note_for.call()) if quit_note_for.is_valid() else ""
	return note if note != "" else "Nothing you carry is at stake here."


## Settings, grouped in tabs: View first (fullscreen and the picture on
## top, then fields of view, camera and names), Input (mouse, melee, the key
## list), System (sound, quit) and, in a debug run, Dev.
func _draw_settings() -> void:
	_draw_setting_rows(settings_tab)
	match settings_tab:
		"input":
			_draw_controls()
		"system":
			_body.add_child(_section("NEW PLAYER TOUR"))
			if tour_running:
				_body.add_child(_label("Your handler is walking you through the basics in Messages.", 13, DIM_INK))
				_body.add_child(_button("Skip the tour", _ask_tour.bind("skip")))
			else:
				_body.add_child(_button("Play the tour again", _ask_tour.bind("replay")))
			_body.add_child(_section("GAME"))
			var armed := quit_armed()
			_body.add_child(_button("Tap again to quit" if armed else "Quit the game", func() -> void:
				ask_quit()
				refresh.call_deferred()))
			if armed:
				_body.add_child(_label(quit_note(), 13, DIM_INK))
		"dev":
			_draw_dev_mode()  # DEV MODE


## Draws a tab's settings from `GameSettings.SCHEMA`, a heading above each
## new section. A new setting is a row there, never code here.
func _draw_setting_rows(tab: String) -> void:
	_setting_controls.clear()
	var section := ""
	for row: Dictionary in GameSettings.rows_in(tab):
		var key: String = row["key"]
		if row.get("section", "") != section:
			section = row.get("section", "")
			if section != "":
				_body.add_child(_section(section))
		var value: Variant = GameSettings.value_of(key)
		match row["kind"]:
			"slider":
				_slider(row["label"], key, row["range"], row["step"], float(value),
						func(v: float) -> String: return GameSettings.shown(row, v))
			"toggle":
				_toggle(row["label"], key, bool(value))
			"choice":
				_body.add_child(_label(row["label"], 14, UiTheme.INK))
				var pick := OptionButton.new()
				# Sized by the glass, not by its longest choice: text is
				# measured a little wider on Windows, and a long choice
				# ("Best (MSAA 4x + SMAA)") pushed the page past the edge.
				pick.fit_to_longest_item = false
				pick.clip_text = true
				pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				for choice: Array in row["choices"]:
					pick.add_item(choice[0])
				pick.select(int(value))
				pick.item_selected.connect(func(index: int) -> void: change_setting(key, index))
				_body.add_child(pick)
				_setting_controls[key] = pick


## The Settings rows' switches and lists now drawn, by key, so a setting that
## changes others (Graphics quality) shows them at once without a redraw.
var _setting_controls := {}


## Shows every drawn switch and list at its setting's value now.
func _sync_setting_controls() -> void:
	for key: String in _setting_controls:
		var control: Variant = _setting_controls[key]
		if not is_instance_valid(control):
			continue
		if control is OptionButton:
			if (control as OptionButton).selected != int(GameSettings.value_of(key)):
				(control as OptionButton).select(int(GameSettings.value_of(key)))
		elif control is CheckButton:
			(control as CheckButton).set_pressed_no_signal(bool(GameSettings.value_of(key)))


## Skip or replay the tour, then redraw (deferred: the button that was
## clicked goes with the redraw).
func _ask_tour(action: String) -> void:
	tour_requested.emit(action)
	refresh.call_deferred()


## A small heading inside an app's page.
func _section(text: String) -> Label:
	var label := _label(text, 12, SYS)
	label.add_theme_font_override("font", display_font())
	return label


## DEV MODE: the temporary switches for testing. Only in a debug or editor
## run (`DevMode.available`), never in an exported game.
func _draw_dev_mode() -> void:
	if not DevMode.available():
		return
	DevMode.ensure_loaded()
	_body.add_child(_section("TESTING ONLY, NEVER IN A RELEASE"))
	_body.add_child(_label("F9 records 30 s of performance, F10 saves a bug snapshot (screenshot, place, logs). "
			+ "Both go to %s." % ProjectSettings.globalize_path("user://dev"), 13, DIM_INK))
	var main := CheckButton.new()
	main.text = "Dev mode: everything unlocked"
	main.button_pressed = DevMode.enabled
	main.toggled.connect(set_dev_mode)
	_body.add_child(main)
	if not DevMode.enabled:
		_body.add_child(_label("Works solo and on a server you host from here. Plays on separate saves, so your real stash is untouched.",
				13, Color(0.75, 0.75, 0.75)))
		return
	for cheat: String in DevMode.CHEATS:
		var box := CheckButton.new()
		box.text = DevMode.CHEAT_NAMES[cheat]
		box.button_pressed = DevMode.cheats.get(cheat, false)
		box.toggled.connect(set_dev_cheat.bind(cheat))
		_body.add_child(box)


## DEV MODE: turns dev mode on or off.
func set_dev_mode(on: bool) -> void:
	DevMode.set_enabled(on)
	dev_mode_changed.emit()
	show_notice("Dev mode on: every item, max scrip, cheats in solo worlds." if DevMode.enabled
			else "Dev mode off: back on your real save.")
	if app == "settings":
		# Redrawn after the click is done: the switch that was clicked goes.
		refresh.call_deferred(true)


## DEV MODE: turns one cheat on or off.
func set_dev_cheat(on: bool, cheat: String) -> void:
	DevMode.set_cheat(cheat, on)
	dev_mode_changed.emit()


## A setting with a range: its name and value over the slider, on a card.
func _slider(text: String, key: String, range_: Vector2, step: float, value: float, shown: Callable) -> void:
	var card := _card()
	var box: VBoxContainer = card.get_child(0)
	var head := HBoxContainer.new()
	var name_label := _label(text, 14, UiTheme.INK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := _label(shown.call(value), 14, SYS)
	value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(value_label)
	box.add_child(head)
	var slider := HSlider.new()
	slider.min_value = range_.x
	slider.max_value = range_.y
	slider.step = step
	slider.value = value
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = shown.call(v)
		change_setting(key, v))
	slider.custom_minimum_size = Vector2(0, 30)
	if GameSettings.row_of(key).get("preview", false):
		slider.drag_started.connect(_start_preview.bind(slider))
	box.add_child(slider)
	_body.add_child(card)


func _toggle(text: String, key: String, value: bool) -> void:
	var box := CheckButton.new()
	box.text = text
	box.button_pressed = value
	box.toggled.connect(func(on: bool) -> void: change_setting(key, on))
	_body.add_child(box)
	_setting_controls[key] = box


func change_setting(key: String, value: Variant) -> void:
	GameSettings.set_value(key, value)
	_sync_setting_controls()
	settings_changed.emit()
	if key == "high_contrast":
		# The page's own words change with it (deferred: the switch goes too).
		refresh.call_deferred()


# --------------------------------------------------------------- widgets ----

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", roundi(font_size * text_scale))
	# High contrast: the page's dim lines are lettered as brightly as the rest.
	label.add_theme_color_override("font_color", UiTheme.INK if GameSettings.high_contrast and color == DIM_INK else color)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", roundi(14 * text_scale))
	button.pressed.connect(action)
	return button


func _card() -> PanelContainer:
	var card := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	return card


static func _local_time(unix: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_time_string_from_unix_time(int(unix) + bias).left(5)


static func _preview(text: String) -> String:
	return text if text.length() <= 48 else text.left(45) + "..."


# ------------------------------------------------------------ home screen ----

## An app on the home screen: a dark chamfered tile with the app's glyph
## drawn in thin accent lines, the name below and a count of anything new in
## an accent tag. Tap it to open the app.
## Third person (Caleb's call, replacing the zoom in on the hand): the
## phone's screen is thrown up off the handheld as a hologram, the way the
## watch's card rises off the wrist (`Hud.Wrist`). The camera stays where it
## is, so the world around stays in view. The card stands just past the
## character from the camera (`behind`), right of the crosshair, `tall` of
## the view's height and square to the camera so its text reads, on solid
## dark glass (`backing` 1: a base's bright lights showed through the
## words at 0.75, Caleb's shots), with light running up
## to it from the device. View only: your own phone, nobody else sees it.
class HoloScreen extends Node3D:
	## Seen from further than this (m) from the eyes, the view is third person.
	const THIRD_PERSON_AT := 0.7
	const TINT := Color(0.92, 1.0, 1.0, 0.88)
	## How tall the card stands, as a share of the view's height, before the
	## player's text size: the whole page grows, so no line is cut or wrapped.
	var tall := 0.5
	## How far (m) past the head, from the camera, it stands.
	var behind := 0.25
	## Where its left edge sits, as a share of the view's half width right of
	## the crosshair, and how high its middle is, as a share of the half
	## height (Caleb's sketch: beside the character, its lower edge about
	## level with the hand), far enough past the hand held out to the side
	## that the light between them shows.
	var across := 0.1
	var lift := 0.2
	## The light runs from the device to the card's near (left) edge, a
	## projector's cone opening sideways into it (Caleb's sketch): from its
	## lower corner up this share of its height.
	var beam_reach := 0.45
	var backing := 1.0
	## Standing beside you with nothing in your hand (the Mirror's stand):
	## no device to throw it from, so it opens where it stands, with no
	## beam, and stands this much further right (a share of the half width)
	## clear of the body a wardrobe view frames left of the middle.
	var side := false
	var side_across := 0.03
	## The scan lines' depth, faint so they never dim a line of text.
	var line_depth := 0.05
	var open_time := 0.15
	## 0 down, 1 fully up.
	var open := 0.0
	var _card: MeshInstance3D
	var _beam: MeshInstance3D
	var _aspect := 0.6

	func setup(texture: Texture2D, pixels: Vector2) -> void:
		_aspect = pixels.x / maxf(pixels.y, 1.0)
		_card = MeshInstance3D.new()
		_card.name = "Card"
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		_card.mesh = quad
		_card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		var shader := Shader.new()
		# Drawn over the world: a wall or the ground beside you never hides
		# the phone you are reading (it stands right of the body, which it
		# seldom overlaps).
		shader.code = Hud.Wrist.HOLO_SHADER.replace("DEPTH", "depth_test_disabled")
		mat.shader = shader
		mat.set_shader_parameter("card", texture)
		mat.set_shader_parameter("tint", TINT)
		mat.set_shader_parameter("backing", backing)
		mat.set_shader_parameter("line_depth", line_depth)
		mat.render_priority = 10
		_card.material_override = mat
		_card.top_level = true
		_card.visible = false
		add_child(_card)
		_beam = MeshInstance3D.new()
		_beam.name = "Beam"
		_beam.mesh = ImmediateMesh.new()
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var beam_mat := ShaderMaterial.new()
		var beam_shader := Shader.new()
		beam_shader.code = Hud.Wrist.BEAM_SHADER
		beam_mat.shader = beam_shader
		_beam.material_override = beam_mat
		_beam.top_level = true
		_beam.visible = false
		add_child(_beam)

	## True while the card is up to be read and clicked.
	func showing() -> bool:
		return _card != null and _card.visible and open > 0.5

	## Places the card for `cam` beside `holder`, thrown from the handheld's
	## face `device`, opening while `wanted` and closing after.
	func step(cam: Camera3D, holder: Node3D, device: Node3D, wanted: bool, delta: float) -> void:
		if _card == null:
			return
		open = move_toward(open, 1.0 if wanted else 0.0, delta / maxf(open_time, 0.001))
		var thrower := device != null and is_instance_valid(device)
		if open <= 0.0 or cam == null or holder == null or (not thrower and not side) or not is_inside_tree():
			_card.visible = false
			_beam.visible = false
			return
		var view := cam.global_transform
		var eyes: Vector3 = holder.get_eye_position()
		var head := view.affine_inverse() * eyes
		var depth := maxf(-head.z, 0.5) + behind
		var half_tall := depth * tan(deg_to_rad(cam.fov) * 0.5)
		var shown := cam.get_viewport().get_visible_rect().size if cam.get_viewport() else Vector2(16.0, 9.0)
		var half_wide := half_tall * (shown.x / maxf(shown.y, 1.0))
		var high := 2.0 * half_tall * tall * GameSettings.text_share()
		# Grown for bigger words it grows down, clear of the visor's top edge.
		var middle := half_tall * (lift - tall * (GameSettings.text_share() - 1.0))
		var size := Vector2(high * _aspect, high)
		var x := minf(half_wide * (across + (side_across if side else 0.0)) + size.x * 0.5, half_wide * 0.97 - size.x * 0.5)
		var spot := view * Vector3(x, middle, -depth)
		var from := spot if side or not thrower else device.global_position
		var grow := ease(open, -2.0)
		var at := from.lerp(spot, grow)
		# Scaled along its own axes: `scaled` would stretch it along the
		# world's, skewing the card off square whenever the view is turned.
		_card.global_transform = Transform3D(view.basis.orthonormalized().scaled_local(
				Vector3(size.x * maxf(grow, 0.05), size.y * maxf(grow, 0.05), 1.0)), at)
		_card.visible = true
		(_card.material_override as ShaderMaterial).set_shader_parameter("open", open)
		if side or not thrower:
			_beam.visible = false
		else:
			_draw_beam(from, size)

	## Light thrown from the device up to the card's lower edge, as the
	## watch throws it to its card.
	func _draw_beam(from: Vector3, size: Vector2) -> void:
		var mesh := _beam.mesh as ImmediateMesh
		mesh.clear_surfaces()
		_beam.visible = true
		_beam.global_transform = Transform3D.IDENTITY
		(_beam.material_override as ShaderMaterial).set_shader_parameter("open", open)
		var left := _card.global_transform * Vector3(-0.5, -0.5, 0.0)
		var right := _card.global_transform * Vector3(-0.5, -0.5 + beam_reach, 0.0)
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		mesh.surface_set_uv(Vector2(0.5, 0.0))
		mesh.surface_add_vertex(from)
		mesh.surface_set_uv(Vector2(0.0, 1.0))
		mesh.surface_add_vertex(left)
		mesh.surface_set_uv(Vector2(1.0, 1.0))
		mesh.surface_add_vertex(right)
		mesh.surface_end()

	## Where a ray hits the card, as (0..1, 0..1) across and down its face,
	## or (-1, -1) for a miss.
	func card_point(origin: Vector3, direction: Vector3) -> Vector2:
		var miss := Vector2(-1, -1)
		if not showing():
			return miss
		var to_local := _card.global_transform.affine_inverse()
		var o := to_local * origin
		var d := to_local.basis * direction
		if absf(d.z) < 0.00001:
			return miss
		var t := -o.z / d.z
		if t < 0.0:
			return miss
		var p := o + d * t
		var u := p.x + 0.5
		var v := 0.5 - p.y
		if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
			return miss
		return Vector2(u, v)

	## The card's corners as the camera sees them, for tests: its share of
	## the view's height and its middle on screen.
	func on_screen(cam: Camera3D) -> Rect2:
		var a := cam.unproject_position(_card.global_transform * Vector3(-0.5, 0.5, 0.0))
		var b := cam.unproject_position(_card.global_transform * Vector3(0.5, -0.5, 0.0))
		return Rect2(a, b - a).abs()


class AppIcon extends Control:
	signal tapped
	var app := ""
	var title := ""
	var badge := 0:
		set(value):
			if value != badge:
				badge = value
				queue_redraw()
	var tile := 78.0
	## Only the picture in its tile, for a row in a list.
	var plain := false
	var _hover := false

	func _init() -> void:
		custom_minimum_size = Vector2(92, 116)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_set_hover.bind(true))
		mouse_exited.connect(_set_hover.bind(false))

	func _set_hover(on: bool) -> void:
		_hover = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			tapped.emit()

	func _draw() -> void:
		var box := Rect2(Vector2((size.x - tile) * 0.5, 0.0 if plain else 4.0), Vector2(tile, tile))
		var cut := tile * 0.18
		var outline := PackedVector2Array([box.position + Vector2(cut, 0), Vector2(box.end.x, box.position.y),
				Vector2(box.end.x, box.end.y - cut), box.end - Vector2(cut, 0), Vector2(box.position.x, box.end.y),
				box.position + Vector2(0, cut)])
		draw_colored_polygon(outline, SYS_HOVER if _hover else Color(0.055, 0.06, 0.068))
		var edge := outline.duplicate()
		edge.append(outline[0])
		draw_polyline(edge, Color(SYS, 0.9 if _hover else 0.4), 2.0, true)
		_draw_glyph(box.get_center() + Vector2(0, 2), tile / 70.0)
		if plain:
			return
		var font := get_theme_default_font()
		var text := title
		var font_size := 21
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2((size.x - width) * 0.5, box.end.y + 22.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				font_size, Color.WHITE if _hover else UiTheme.INK)
		if badge > 0:
			var shown := str(badge) if badge < 100 else "99+"
			var text_w := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
			var tag := Rect2(Vector2(box.end.x - 16.0, box.position.y - 6.0), Vector2(maxf(26.0, text_w + 10.0), 26.0))
			draw_rect(tag, MARK)
			draw_rect(tag, SCREEN_BG, false, 2.0)
			draw_string(font, Vector2(tag.get_center().x - text_w * 0.5, tag.position.y + 20.0), shown,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 19, SCREEN_BG)

	## Each app's picture in accent lines, `k` scaling it.
	func _draw_glyph(c: Vector2, k: float) -> void:
		var ink := SYS.lightened(0.15) if _hover else SYS
		var w := 2.6 * k
		match app:
			"contacts":
				draw_arc(c + Vector2(-6, -8) * k, 7.0 * k, 0.0, TAU, 20, ink, w, true)
				draw_arc(c + Vector2(-6, 16) * k, 14.0 * k, PI * 1.08, PI * 1.92, 16, ink, w, true)
				draw_arc(c + Vector2(11, -5) * k, 5.5 * k, 0.0, TAU, 16, Color(ink, 0.6), w, true)
				draw_arc(c + Vector2(13, 15) * k, 11.0 * k, PI * 1.15, PI * 1.85, 12, Color(ink, 0.6), w, true)
			"messages":
				var b := PackedVector2Array([c + Vector2(-20, -15) * k, c + Vector2(20, -15) * k, c + Vector2(20, 9) * k,
						c + Vector2(-4, 9) * k, c + Vector2(-13, 18) * k, c + Vector2(-13, 9) * k, c + Vector2(-20, 9) * k,
						c + Vector2(-20, -15) * k])
				draw_polyline(b, ink, w, true)
				for i in 3:
					draw_rect(Rect2(c + Vector2(-11 + i * 9, -5) * k, Vector2(4, 4) * k), ink)
			"invites":
				var r := Rect2(c + Vector2(-21, -14) * k, Vector2(42, 28) * k)
				draw_rect(r, ink, false, w)
				draw_polyline(PackedVector2Array([r.position, c + Vector2(0, 3) * k, Vector2(r.end.x, r.position.y)]), ink, w, true)
			"news":
				draw_rect(Rect2(c + Vector2(-16, -20) * k, Vector2(32, 40) * k), ink, false, w)
				draw_rect(Rect2(c + Vector2(-10, -13) * k, Vector2(20, 7) * k), ink)
				for i in 3:
					draw_line(c + Vector2(-10, 0 + i * 6.5) * k, c + Vector2(10 if i % 2 == 0 else 4, 0 + i * 6.5) * k, ink, 2.0 * k)
			"racing":
				# A chequered flag on its pole.
				draw_line(c + Vector2(-15, -20) * k, c + Vector2(-15, 21) * k, ink, w, true)
				for row in 3:
					for col in 4:
						var cell := Rect2(c + Vector2(-13 + col * 7.5, -19 + row * 7.5) * k, Vector2(7.5, 7.5) * k)
						if (row + col) % 2 == 0:
							draw_rect(cell, ink)
				draw_rect(Rect2(c + Vector2(-13, -19) * k, Vector2(30, 22.5) * k), ink, false, 2.0 * k)
			"servers":
				# A mast sending out rings.
				draw_line(c + Vector2(0, -4) * k, c + Vector2(0, 20) * k, ink, w, true)
				draw_line(c + Vector2(-9, 20) * k, c + Vector2(9, 20) * k, ink, w, true)
				draw_circle(c + Vector2(0, -6) * k, 3.5 * k, ink)
				for i in 2:
					var r := (11.0 + i * 8.0) * k
					draw_arc(c + Vector2(0, -6) * k, r, PI * 0.78, PI * 1.22, 10, Color(ink, 1.0 - i * 0.35), w, true)
					draw_arc(c + Vector2(0, -6) * k, r, -PI * 0.22, PI * 0.22, 10, Color(ink, 1.0 - i * 0.35), w, true)
			"notes":
				# A sheet with a turned corner and lines of writing.
				var sheet := PackedVector2Array([c + Vector2(-15, -20) * k, c + Vector2(6, -20) * k, c + Vector2(15, -11) * k,
						c + Vector2(15, 20) * k, c + Vector2(-15, 20) * k, c + Vector2(-15, -20) * k])
				draw_polyline(sheet, ink, w, true)
				draw_polyline(PackedVector2Array([c + Vector2(6, -20) * k, c + Vector2(6, -11) * k,
						c + Vector2(15, -11) * k]), ink, 2.0 * k, true)
				for i in 3:
					draw_line(c + Vector2(-8, -3 + i * 7) * k, c + Vector2(8 if i < 2 else 2, -3 + i * 7) * k,
							Color(ink, 0.7), 2.0 * k, true)
			"mirror":
				var ring := PackedVector2Array()
				for i in 33:
					var angle := TAU * i / 32.0
					ring.append(c + Vector2(cos(angle) * 14.0, sin(angle) * 20.0) * k)
				draw_polyline(ring, ink, w, true)
				draw_line(c + Vector2(-6, -3) * k, c + Vector2(3, -12) * k, Color(ink, 0.7), 2.0 * k, true)
				draw_line(c + Vector2(-5, 6) * k, c + Vector2(7, -6) * k, Color(ink, 0.45), 2.0 * k, true)
			"console":
				# DEV MODE: a terminal's prompt.
				draw_rect(Rect2(c + Vector2(-21, -16) * k, Vector2(42, 32) * k), ink, false, w)
				draw_polyline(PackedVector2Array([c + Vector2(-13, -6) * k, c + Vector2(-5, 0) * k,
						c + Vector2(-13, 6) * k]), ink, w, true)
				draw_line(c + Vector2(-1, 7) * k, c + Vector2(12, 7) * k, ink, w, true)
			"report":
				# A bug: a round body, a head and three legs a side.
				draw_arc(c + Vector2(0, 4) * k, 11.0 * k, 0.0, TAU, 20, ink, w, true)
				draw_arc(c + Vector2(0, -12) * k, 5.5 * k, 0.0, TAU, 14, ink, w, true)
				draw_line(c + Vector2(0, -6) * k, c + Vector2(0, 15) * k, Color(ink, 0.6), 2.0 * k, true)
				for i in 3:
					var y := -2.0 + i * 7.0
					draw_line(c + Vector2(-10, y) * k, c + Vector2(-20, y - 4.0 + i * 4.0) * k, ink, 2.0 * k, true)
					draw_line(c + Vector2(10, y) * k, c + Vector2(20, y - 4.0 + i * 4.0) * k, ink, 2.0 * k, true)
			"settings":
				var gear := PackedVector2Array()
				var teeth := 8
				for i in teeth * 4 + 1:
					var angle := TAU * i / (teeth * 4.0)
					var outer := (i % 4) < 2
					gear.append(c + Vector2.from_angle(angle + PI / (teeth * 4.0)) * (19.0 if outer else 14.0) * k)
				draw_polyline(gear, ink, w * 0.85, true)
				draw_arc(c, 6.0 * k, 0.0, TAU, 16, ink, w, true)


## A pop-up while the phone is away, thrown up as a hologram rather than
## laid on a card (Caleb's "come in more immersively, lose the border on
## the left"): no panel, no edge bar, just light. It arrives the way the
## watch's card does: a hairline of light draws out (`_rule`), the words'
## plane unfolds upward off it (`open_time`) and the words decode in left
## to right (`type_rate`), behind a soft haze that only darkens the world
## enough to read them, with no edge of its own (`HAZE_SHADER`). It leaves
## by folding back into the line, which then draws in.
##
## First person it stands a little ahead, above and right of the eyes
## (`ahead`, `up`, `right`), along the body's heading so it stays put as you
## look up, the same way the emote wheel stands off the wrist
## (`Hud.EmoteHolo`). Third person the eyes are near the middle of the view
## and the same spot sat on the crosshair (Caleb's shot), so there it stands
## just past the head in the view's upper right (`tp_across`, `tp_lift`,
## like `HoloScreen`), the same size to the eye. Square to the camera,
## drawn over the world, view only, your own phone only, never in a mirror.
class NoticeHolo extends Node3D:
	const TINT := Color(0.93, 1.0, 1.0)
	## How dark the rim round every letter is.
	const RIM := 0.9
	## Over 1, so the words read as light even against a bright sky.
	const GLOW := 1.35
	## The soft dark behind the words: strongest under them and fading to
	## nothing well before the quad's edge, so no card shows. `open` folds it
	## onto its base, `alpha` fades it, and faint scan lines run through it.
	const HAZE_SHADER := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, blend_mix, shadows_disabled;
uniform vec3 glow : source_color = vec3(0.35, 0.95, 1.0);
uniform float alpha = 1.0;
uniform float open = 1.0;
void fragment() {
	// A soft rounded pool, densest under the words and gone well before
	// the quad's edge, so no outline ever shows.
	vec2 d = abs(UV - 0.5) * 2.0;
	float r = pow(pow(d.x, 4.0) + pow(d.y, 4.0), 0.25);
	float shade = 1.0 - smoothstep(0.25, 1.0, r);
	float lines = 0.5 + 0.5 * sin(UV.y * 160.0 - TIME * 6.0);
	float sweep = smoothstep(0.1, 0.0, abs(fract(TIME * 0.35) * 1.6 - 0.3 - UV.x));
	ALBEDO = mix(vec3(0.0, 0.015, 0.025), glow, 0.06 * lines + 0.08 * sweep);
	ALPHA = shade * 0.8 * alpha * open;
}
"""
	## The hairline the words stand on: bright at the end it draws out from,
	## thinning along its length, with a small glowing point where the light
	## comes from. `reach` is how much of it is drawn, 0 to 1.
	const RULE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_disabled, shadows_disabled;
uniform vec3 glow : source_color = vec3(0.35, 0.95, 1.0);
uniform float alpha = 1.0;
uniform float reach = 1.0;
void fragment() {
	float along = UV.x;
	float across = abs(UV.y - 0.5) * 2.0;
	float drawn = smoothstep(reach, reach - 0.04, along);
	float core = 1.0 - smoothstep(0.0, 0.35, across);
	float halo = (1.0 - across) * 0.35;
	float fade = mix(1.0, 0.25, along);
	float node = smoothstep(0.03, 0.0, along) * 1.5;
	float flick = 0.92 + 0.08 * sin(TIME * 47.0);
	ALBEDO = glow * (core + halo) * (fade + node) * drawn * alpha * flick;
}
"""
	const SCRAMBLE := "#%&*+=/<>?0123456789"
	var ahead := 0.6
	var up := 0.17
	var right := 0.2
	var read_at := 0.6
	## Third person: how far (m) past the head from the camera it stands, and
	## where its left edge and its middle sit, as shares of the view's half
	## width right of the crosshair and half height above it.
	var tp_behind := 0.25
	var tp_across := 0.3
	var tp_lift := 0.55
	## The words' width, metres at arm's length.
	var width := 0.3
	var pixel := 0.00055
	## Seconds for the line to draw out, for the words' plane to unfold, and
	## characters decoded a second once it has.
	var draw_time := 0.14
	var open_time := 0.16
	var type_rate := 70.0
	## 0 the line, 1 fully up; and how much of the line is drawn.
	var open := 0.0
	var reach := 0.0
	var _label: Label3D
	var _measure: Label3D
	var _haze: MeshInstance3D
	var _rule: MeshInstance3D
	var _haze_mat: ShaderMaterial
	var _rule_mat: ShaderMaterial
	var _text := ""
	var _age := 0.0
	var _last_frame := -10
	var _rng := RandomNumberGenerator.new()

	func _ready() -> void:
		top_level = true
		_haze_mat = _shader(HAZE_SHADER, 1)
		_rule_mat = _shader(RULE_SHADER, 2)
		_haze = _quad(_haze_mat, "Haze")
		_rule = _quad(_rule_mat, "Rule")
		_label = _words("Words")
		_measure = _words("Measure")
		_measure.visible = false
		for part: VisualInstance3D in [_haze, _rule, _label]:
			part.layers = 1 << (MirrorScript.MIRROR_LAYER - 1)

	func _process(delta: float) -> void:
		if visible:
			_age += delta

	func _words(part_name: String) -> Label3D:
		var label := Label3D.new()
		label.set_meta("holo", false)  # its own look, not floating world text (HoloText)
		label.name = part_name
		label.no_depth_test = true
		label.shaded = false
		label.double_sided = true
		label.font_size = 40
		label.outline_size = 14
		label.outline_modulate = Color(0.0, 0.03, 0.05, RIM)
		label.modulate = TINT
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.render_priority = 3
		label.outline_render_priority = 2
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(label)
		return label

	func _shader(code: String, priority: int) -> ShaderMaterial:
		var shader := Shader.new()
		shader.code = code
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = priority
		return mat

	func _quad(mat: ShaderMaterial, part_name: String) -> MeshInstance3D:
		var part := MeshInstance3D.new()
		part.name = part_name
		part.mesh = QuadMesh.new()
		part.material_override = mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
		return part

	## Where the words' left edge stands for `who` in first person: from the
	## eyes along the aim's heading (never its pitch, so it stays put as you
	## look up).
	func spot_for(who: Node3D) -> Vector3:
		var aim: Vector3 = who.call("get_aim_dir")
		var heading := Vector3(aim.x, 0.0, aim.z)
		heading = heading.normalized() if heading.length() > 0.01 else -who.global_basis.z
		var side := heading.cross(Vector3.UP).normalized()
		return (who.call("get_eye_position") as Vector3) + heading * ahead + Vector3.UP * up + side * right

	## Third person: the same, but in the view's upper right just past the
	## head (`tp_behind`), and how much it grows there to read the same.
	func third_person_spot(who: Node3D, cam: Camera3D) -> Array:
		var view := cam.global_transform
		var head := view.affine_inverse() * (who.call("get_eye_position") as Vector3)
		var depth := maxf(-head.z, 0.5) + tp_behind
		var half_tall := depth * tan(deg_to_rad(cam.fov) * 0.5)
		var shown := cam.get_viewport().get_visible_rect().size if cam.get_viewport() else Vector2(16.0, 9.0)
		var half_wide := half_tall * (shown.x / maxf(shown.y, 1.0))
		return [view * Vector3(half_wide * tp_across, half_tall * tp_lift, -depth), depth / read_at]

	## True while the words are still arriving (the line drawing, the plane
	## unfolding or the words decoding).
	func arriving() -> bool:
		return _age < draw_time + open_time + _text.length() / type_rate

	## The words as shown `_age` into the arrival: decoded up to a point that
	## runs left to right, a couple of scrambled characters just ahead of it.
	func shown_words() -> String:
		var start := draw_time * 0.6 + open_time * 0.5
		var count := int(maxf(_age - start, 0.0) * type_rate)
		if count >= _text.length():
			return _text
		var out := _text.left(count)
		for i in range(count, mini(count + 2, _text.length())):
			var ch := _text[i]
			out += ch if ch == " " else SCRAMBLE[_rng.randi() % SCRAMBLE.length()]
		return out

	func show_text(text: String, alpha: float, who: Node3D, cam: Camera3D) -> void:
		var frame := Engine.get_process_frames()
		if text != _text or frame - _last_frame > 2:
			_text = text
			_age = 0.0
			_measure.text = text
			Sfx.play("watch_tick", null, -16.0)
		_last_frame = frame
		var at := spot_for(who)
		var grow := 1.0
		var facing := Basis.IDENTITY
		if cam != null:
			facing = cam.global_basis.orthonormalized()
			if cam.global_position.distance_to(who.call("get_eye_position") as Vector3) >= HoloScreen.THIRD_PERSON_AT:
				var spot := third_person_spot(who, cam)
				at = spot[0]
				grow = spot[1]
			else:
				grow = clampf(cam.global_position.distance_to(at) / read_at, 1.0, 6.0)
		global_transform = Transform3D(facing.scaled_local(Vector3.ONE * grow), at)
		# Arriving: the line draws out, then the plane unfolds off it.
		# Leaving (`alpha` falling over the pop-up's last moments): the
		# plane folds back down first, then the line draws in.
		var arrive_reach := ease(clampf(_age / draw_time, 0.0, 1.0), 0.4)
		var arrive_open := ease(clampf((_age - draw_time * 0.6) / open_time, 0.0, 1.0), 0.4)
		reach = minf(arrive_reach, clampf(alpha / 0.45, 0.0, 1.0))
		open = minf(arrive_open, clampf((alpha - 0.35) / 0.65, 0.0, 1.0))
		_label.text = shown_words()
		for label: Label3D in [_label, _measure]:
			label.pixel_size = pixel * GameSettings.text_share()
			label.width = width / pixel
		var box := _measure.get_aabb()
		var pad := Vector2(0.03, 0.012)
		var size := Vector2(maxf(box.size.x, 0.05), maxf(box.size.y, 0.02))
		var base := -size.y * 0.5 - pad.y * 0.6
		# The words stand on the line; the plane they are on unfolds upward
		# from it, and the haze round them with it.
		var left := -size.x * 0.5
		_label.position = Vector3(left - box.position.x, base + pad.y * 0.6 - box.position.y * open, 0.0)
		_label.scale = Vector3(1.0, maxf(open, 0.001), 1.0)
		_label.visible = open > 0.02
		var flicker := 1.0 if not arriving() else 0.8 + 0.2 * _rng.randf()
		_label.modulate = Color(TINT * GLOW, alpha * flicker)
		_label.outline_modulate.a = RIM * alpha
		var haze_size := Vector2(size.x * 1.45 + pad.x * 2.0, size.y * 2.6 + pad.y * 2.0)
		(_haze.mesh as QuadMesh).size = haze_size
		_haze.position = Vector3(0.0, base + (pad.y * 0.6 + size.y * 0.5) * open, 0.0)
		_haze.scale = Vector3(1.0, maxf(open, 0.001), 1.0)
		_haze_mat.set_shader_parameter("alpha", alpha)
		_haze_mat.set_shader_parameter("open", open)
		var rule_size := Vector2(size.x + pad.x, 0.007)
		(_rule.mesh as QuadMesh).size = rule_size
		_rule.position = Vector3(left - pad.x * 0.5 + rule_size.x * 0.5, base, 0.0)
		_rule_mat.set_shader_parameter("reach", reach)
		_rule_mat.set_shader_parameter("alpha", alpha)


## A row in a list that opens something when tapped, its buttons aside.
class TapRow extends PanelContainer:
	signal tapped

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_light.bind(true))
		mouse_exited.connect(_light.bind(false))

	func _light(on: bool) -> void:
		if on:
			var lit := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
			lit.bg_color = SYS_HOVER
			lit.border_color = Color(SYS, 0.5)
			add_theme_stylebox_override("panel", lit)
		else:
			remove_theme_stylebox_override("panel")

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			tapped.emit()


## The small arrow at the end of a row that opens: down shut, up open.
class Fold extends Control:
	var open := false

	func _init() -> void:
		custom_minimum_size = Vector2(16, 16)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var tip := -4.0 if open else 4.0
		draw_polyline(PackedVector2Array([c + Vector2(-7, -tip), c + Vector2(0, tip), c + Vector2(7, -tip)]),
				DIM_INK, 2.5, true)


## A live reading on the home screen (who is about, what is waiting): a line
## or two under a small heading, a face before them (`lead`) and a line of
## faces under them (`people`). Tap it to open what it tells of.
class Readout extends TapRow:
	var heading: Label
	var value: Label
	var detail: Label
	var lead: HBoxContainer
	var people: HBoxContainer

	func _init() -> void:
		super()
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(line)
		lead = HBoxContainer.new()
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", -2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(lead)
		line.add_child(box)
		heading = _line("", 18, SYS)
		value = _line("", 26, UiTheme.INK)
		detail = _line("", 20, DIM_INK)
		for label: Label in [heading, value, detail]:
			box.add_child(label)
		people = HBoxContainer.new()
		people.add_theme_constant_override("separation", 8)
		# A little air over the faces.
		var air := MarginContainer.new()
		air.add_theme_constant_override("margin_top", 6)
		air.mouse_filter = Control.MOUSE_FILTER_IGNORE
		air.add_child(people)
		box.add_child(air)
		for row: HBoxContainer in [lead, people]:
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.visible = false
			row.child_entered_tree.connect(func(_child: Node) -> void: row.visible = true)

	func show_reading(kind: String, main: String, more: String) -> void:
		heading.text = kind
		heading.visible = kind != ""
		value.text = main
		detail.text = more
		detail.visible = more != ""

	func clear_people() -> void:
		for row: HBoxContainer in [lead, people]:
			row.visible = false
			for child in row.get_children():
				row.remove_child(child)
				child.queue_free()

	static func _line(text: String, font_size: int, color: Color) -> Label:
		var label := Label.new()
		label.text = text
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", color)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return label


## The status bar's link strength: four stepped bars, lit by `strength`.
## Off the network they all stay dim; nothing flashes.
## The status bar's power button: a ring broken at the top with a bar
## through the gap. Two taps quit the game (`ask_quit`).
class PowerButton extends Control:
	signal tapped
	var _hover := false

	func _init() -> void:
		custom_minimum_size = Vector2(26, 26)
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = "Quit the game"
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			tapped.emit()

	func _draw() -> void:
		var ink := SYS.lightened(0.2) if _hover else Color(UiTheme.INK, 0.8)
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.36
		draw_arc(c, r, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 20, ink, 2.0, true)
		draw_line(c + Vector2(0, -r - 2.0), c + Vector2(0, -r * 0.15), ink, 2.0, true)


class SignalBars extends Control:
	var strength := 0:
		set(value):
			if value != strength:
				strength = value
				queue_redraw()

	func _init() -> void:
		custom_minimum_size = Vector2(30, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in 4:
			var h := 5.0 + i * 4.0
			var lit := i < strength
			draw_rect(Rect2(Vector2(i * 7.5, size.y - h), Vector2(5.0, h)),
					SYS if lit else Color(1, 1, 1, 0.18))


## The device's frame round the glass: gunmetal with an accent edge, screws
## in the corners, a speaker slot and camera over the glass, and the chin
## under it with the maker's mark. Drawn in the screen's own viewport, so it
## is part of the face.
class Chassis extends Control:
	## Where the glass sits (left, top, right, bottom insets, pixels).
	var glass := Vector4(22, 44, 22, 104)
	## The chin's notice light: amber while there is news (a pop-up up, an
	## unread message, an open invite), dark otherwise.
	## The maker's mark's face (`Phone.display_font`).
	var mark_font: Font
	var lit := false:
		set(value):
			if value != lit:
				lit = value
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var body := StyleBoxFlat.new()
		body.bg_color = CASE_COLOR.lightened(0.08)
		body.border_color = Color(0.05, 0.05, 0.055)
		body.set_border_width_all(4)
		body.set_corner_radius_all(30)
		body.anti_aliasing_size = 1.5
		draw_style_box(body, Rect2(Vector2.ZERO, size))
		# A lighter band down the top and a fine accent line round the glass.
		var shine := StyleBoxFlat.new()
		shine.bg_color = Color(1, 1, 1, 0.035)
		shine.corner_radius_top_left = 28
		shine.corner_radius_top_right = 28
		draw_style_box(shine, Rect2(Vector2(4, 4), Vector2(size.x - 8, glass.y * 0.6)))
		var inner := Rect2(Vector2(glass.x, glass.y), size - Vector2(glass.x + glass.z, glass.y + glass.w))
		var edge := StyleBoxFlat.new()
		edge.bg_color = Color(0, 0, 0, 0)
		edge.border_color = Color(SYS, 0.5)
		edge.set_border_width_all(2)
		edge.set_corner_radius_all(16)
		edge.anti_aliasing_size = 1.2
		draw_style_box(edge, inner.grow(4))
		# Screws.
		for at: Vector2 in [Vector2(20, 20), Vector2(size.x - 20, 20), Vector2(20, size.y - 20), Vector2(size.x - 20, size.y - 20)]:
			draw_circle(at, 6.0, Color(0.05, 0.05, 0.055))
			draw_circle(at, 4.5, Color(0.32, 0.32, 0.34))
			draw_line(at + Vector2(-3, -3), at + Vector2(3, 3), Color(0.08, 0.08, 0.08), 1.5)
		# Speaker slot and camera.
		var slot := StyleBoxFlat.new()
		slot.bg_color = Color(0.03, 0.03, 0.035)
		slot.set_corner_radius_all(3)
		draw_style_box(slot, Rect2(Vector2(size.x * 0.5 - 40, glass.y * 0.36), Vector2(80, 6)))
		draw_circle(Vector2(size.x * 0.5 + 64, glass.y * 0.36 + 3), 5.0, Color(0.03, 0.03, 0.035))
		draw_circle(Vector2(size.x * 0.5 + 64, glass.y * 0.36 + 3), 2.0, Color(0.2, 0.35, 0.5))
		# The chin: the maker's mark, and the notice light on its corner.
		var font: Font = mark_font if mark_font != null else get_theme_default_font()
		var chin := size.y - glass.w
		var mark := "VERGE"
		var mark_w := font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string(font, Vector2((size.x - mark_w) * 0.5, chin + 20.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color(0.55, 0.55, 0.56))
		var light := Vector2(size.x - 44, chin + 20.0)
		draw_circle(light, 5.0, Color(0.03, 0.03, 0.035))
		draw_circle(light, 3.5, Color(MARK, 0.95) if lit else Color(0.16, 0.16, 0.17))


## The dark glass behind every screen: a plain deep gradient, so only
## what the page says is drawn on it (Caleb: no decoration that means
## nothing).
class Backdrop extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rows := 24
		for i in rows:
			var t := float(i) / rows
			draw_rect(Rect2(Vector2(0, size.y * t), Vector2(size.x, size.y / rows + 1.0)),
					SCREEN_BG.lerp(Color(0.012, 0.016, 0.02), t))


## A hardware key on the device's chin: back (a chevron) or home (a ring).
class ChinKey extends Control:
	signal tapped
	var kind := "home"
	var _hover := false

	func _init() -> void:
		custom_minimum_size = Vector2(52, 44)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(_set_hover.bind(true))
		mouse_exited.connect(_set_hover.bind(false))

	func _set_hover(on: bool) -> void:
		_hover = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			tapped.emit()

	func _draw() -> void:
		var c := size * 0.5
		var cap := StyleBoxFlat.new()
		cap.bg_color = Color(0.09, 0.09, 0.1) if not _hover else SYS_HOVER
		cap.border_color = Color(0.03, 0.03, 0.035)
		cap.set_border_width_all(2)
		cap.set_corner_radius_all(8)
		draw_style_box(cap, Rect2(Vector2.ZERO, size))
		var ink := SYS if _hover else Color(0.6, 0.58, 0.55)
		if kind == "back":
			draw_polyline(PackedVector2Array([c + Vector2(5, -9), c + Vector2(-5, 0), c + Vector2(5, 9)]), ink, 3.0, true)
		else:
			draw_arc(c, 9.0, 0.0, TAU, 20, ink, 3.0, true)


## The faces this phone has seen: account id -> the look they wore last,
## kept in a file of its own so a friend who is offline still has a face.
## View only. Nothing is asked of a server for it.
class Faces:
	## The most it remembers; past it the one seen longest ago goes.
	const KEPT := 80
	const SafeFile := preload("res://core/account/safe_file.gd")

	## Where they are kept; "" keeps them for this run only (a test).
	var path := "":
		set(value):
			path = value
			_load()
	var _looks := {}
	var _changed := false

	func of(id: String) -> Dictionary:
		return _looks.get(id, {})

	func remember(id: String, look: Variant) -> void:
		if id == "" or typeof(look) != TYPE_DICTIONARY or look.is_empty():
			return
		var clean := FacePictures.Human.sanitize(look)
		if _looks.get(id, {}) == clean:
			return
		_looks.erase(id)
		_looks[id] = clean
		_changed = true
		while _looks.size() > KEPT:
			_looks.erase(_looks.keys()[0])

	func save() -> void:
		if path != "" and _changed:
			_changed = false
			SafeFile.write(path, JSON.stringify(_looks))

	func _load() -> void:
		if path == "":
			return
		var text := SafeFile.read(path)
		var kept: Variant = JSON.parse_string(text) if text != "" else null
		if typeof(kept) == TYPE_DICTIONARY:
			for id: Variant in kept:
				remember(str(id), kept[id])
		_changed = false
