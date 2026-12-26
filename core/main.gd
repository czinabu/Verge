extends Node
## Entry point. Switches between your home base, the plaza and a raid, solo
## or online.
##
## The game opens in your home base, never on a menu screen. Its stations open
## what the menu used to hold (`Hub`): loadout, mastery, wardrobe, records,
## and trader. Going online is the phone's Servers app. The watch opens squad
## portals out.
## Joining a server puts you in its plaza; a world's lobby on that server is
## your home base again, showing the stash that server keeps for you.
##
## A stay in a world is a string of lives. Dying keeps you in the world: the
## HUD shows what it cost and Enter drops you back in with whatever your
## loadout can still supply. You go home by signing out (L).
##
## Run with `-- --server [--world <id>] [--port <n>] [--bots <n>] [--squad-spawn]
## [--accounts <folder>] [--no-rewind] [--no-plaza] [--health-log <secs>]` for a dedicated server: no hub, no
## window needed. It runs the plaza (the social safe zone) on the port, and
## each raid world on the ports after it; `--world` runs just that one world,
## and `--no-plaza` runs it alone on the port. Player stashes are saved in the
## accounts folder (`user://accounts` unless given) and shared by all of them.
## The arena runs too, on `--arena-port` (the port plus `ARENA_PORT_OFFSET`
## unless given); `--no-arena` leaves it out.

const JOIN_TIMEOUT := 12.0
## After a dropped connection the game tries to get back in on its own for
## this long (a body left standing waits out the sign-out time, 30 s after a
## fight, from when the server notices), each try given `RECONNECT_TIMEOUT`.
var reconnect_window := 30.0
## The seed a solo world starts from; -1 (always, in play) for a random one.
## A bench sets it to compare builds on the same battle.
var raid_seed := -1
const RECONNECT_TIMEOUT := 5.0
## A server started here runs every world, and needs a while before it listens.
## An encrypted connection to a port nothing listens on yet fails at once, so
## the tries come about a second apart: enough of them to reach the deadline.
const HOST_JOIN_ATTEMPTS := 45
## However many attempts are left, a server of your own that has not let you
## in by then is given up on (and started once more, `HOST_RESTARTS`), so the
## travel screen never waits forever.
const HOST_JOIN_DEADLINE := 45.0
const HOST_RESTARTS := 1
## Signed in, asked to walk in (a plaza, a gate, the arena): the server has
## this long to put you there before the trip counts as failed.
const DEPLOY_TIMEOUT := 20.0
## A server of your own moves up by this many ports when its own are taken
## (by a server an earlier game left running), at most `HOST_PORT_TRIES` times.
const HOST_PORT_STEP := 100
const HOST_PORT_TRIES := 5
## While a server of your own runs, this game touches this file every
## `HEARTBEAT_EVERY` seconds; the server stops once it is `HEARTBEAT_STALE`
## seconds old (long enough for a slow load to never stop it mid-play).
const HOST_HEARTBEAT := "user://host_heartbeat"
const HEARTBEAT_EVERY := 1.0
const HEARTBEAT_STALE := 60
## The solo player's renown key in a raid, so it carries across their lives.
## A cluster's worlds stop this many seconds after the program that started
## them stops touching their heartbeat, and a world that stopped by itself
## is started again once it has been this long since its last start.
const CLUSTER_HEARTBEAT_STALE := 15
const CLUSTER_RESTART_AFTER := 5.0
const LOCAL_OWNER := "local"
const StashRules := preload("res://core/account/stash_rules.gd")
const AccountService := preload("res://core/account/account_service.gd")
const AccountLink := preload("res://core/account/account_link.gd")
const ServerTrust := preload("res://core/net/server_trust.gd")
const NameplatesScript := preload("res://core/ui/nameplates.gd")
const ScoreboardScript := preload("res://core/ui/scoreboard.gd")
const PhoneScript := preload("res://core/phone/phone.gd")
const BugReportScript := preload("res://core/report/bug_report.gd")
const MirrorScript := preload("res://core/visual/mirror.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const StartScript := preload("res://core/start.gd")
const BaseHudScript := preload("res://core/ui/base_hud.gd")
const BenchViewScript := preload("res://core/ui/bench_view.gd")
const ArenaHudScript := preload("res://core/arena/arena_hud.gd")
## The arena listens this many ports above the raid server.
const ARENA_PORT_OFFSET := 10
const PlazaViewScript := preload("res://core/social/plaza_view.gd")
const WarRoomPanel := preload("res://core/social/war_room_panel.gd")
const ClanPanel := preload("res://core/social/clan_panel.gd")
const ContractPanel := preload("res://core/economy/contract_panel.gd")
const MarketPanel := preload("res://core/economy/market_panel.gd")
const TerminalStyle := preload("res://core/ui/terminal_style.gd")
const Contracts := preload("res://core/economy/contracts.gd")
## The plaza holds more people than a raid.
const PLAZA_PLAYERS := 32
const SHOP_PANEL := "res://core/economy/shop_panel.gd"
const Economy := preload("res://core/economy/economy.gd")
const SafetyNets := preload("res://core/economy/safety_nets.gd")
## Who the phone hears salvage and insurance news from (`_safety_net_news`).
const CLAIMS_ID := "claims"
const CLAIMS_NAME := "Claims Office"
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
## DEV MODE: temporary, see `core/dev/dev_mode.gd`.
const DevMode := preload("res://core/dev/dev_mode.gd")
const OfflineRecord := preload("res://core/progression/offline_record.gd")
const DevToolsScript := preload("res://core/dev/dev_tools.gd")  # DEV MODE
const DevConsole := preload("res://core/dev/dev_console.gd")  # DEV MODE
## The new player's tour: the handler on the phone (see "new player's tour").
const Onboarding := preload("res://core/progression/onboarding.gd")
## DEV MODE: where a dev server keeps its accounts, apart from real ones.
const DEV_ACCOUNTS := "user://accounts_dev"

var hub: Hub
## The 2D viewport the hub lives in. Its picture goes on the screen of the
## station you are using (`_station_screen`), or fills the window while
## travelling between places (`_travel`).
var hub_screen: SubViewport
## The live screen on the station in use, else null.
var station_screen: WorldScreen
var _travel: CanvasLayer
var raid: Raid
var controller: PlayerController
var hud: Hud
var nameplates: CanvasLayer
var scoreboard: CanvasLayer
## The quick-chat lines players say, over their heads and into the phone's
## nearby log (`QuickChat.View`).
var quick_chat: QuickChat.View
## On a race track: the local racer's view of the race (lights, splits,
## board and ghost).
var race_view: RaceView
var net: NetSession
## The phone every player carries: the game's menu, in the hub and in a raid.
var phone: CanvasLayer
## The Mirror app's lights (`_make_dressing_light`): a key light high off
## the front three-quarter, the side the dressing room's camera stands, how
## bright it is, a fainter rim light behind the other shoulder that lifts
## the outline off a dark room, and how far (radians) a pixel's drag turns
## the dressing room's view.
var _dressing_light: OmniLight3D
var dressing_light_energy := 1.3
var dressing_rim_energy := 0.6
var dressing_turn_per_pixel := 0.008
## The mirror standing in front of the player while the phone's Mirror app is
## up, else null.
var mirror: Node3D
## The wardrobe's glass while the Mirror app was opened from it
## (`_use_wardrobe`): first person looks into it instead of a mirror of its
## own. It belongs to the base and is never freed here.
var _wardrobe_glass: Node3D
## How far (radians) the view turns right of the wardrobe's glass.
var wardrobe_turn := 0.2
## The home base while the player is walking around it, else null.
var base: HomeBase
## A base still going up a step a frame under the lane (`_open_base`): it is
## `base` once it stands. Whether its gear changed meanwhile (`_refresh_base`).
var _raising: HomeBase
var _raising_stale := false
## The same for a solo world (`start_raid`): it is `raid` once it stands.
var _raising_world: Raid
var base_hud: CanvasLayer
## The view at the gunsmith bench while the player works it, else null.
var bench_view: Node3D
var plaza_view: CanvasLayer
## The shop screen while trading at a plaza storefront, else null.
var shop_view: ShopView
## Sends what the phone's Report app writes (`BugReport`).
var bug_report: Node
var dev_tools: Node  # DEV MODE
## The storefront terminal's live screen showing `shop_view`, else null.
var shop_screen: WorldScreen
var _shop_viewport: SubViewport
## Server: every session it runs (the plaza first, then the raid worlds).
var sessions: Array[NetSession] = []
## Server: the line to the account service, on a server that shares its
## accounts (`--account-url`); null on one that keeps its own.
var account_link: AccountLink
## Server: the programs a cluster started (`_run_cluster`), each {"id",
## "port", "args", "pid", "started"}.
var _cluster: Array[Dictionary] = []
## Client: the sign-in token each server address last handed out
## (`NetSession.ticket`), shown instead of the secret on the next trip there.
var _tickets := {}
## A recovery code typed in the phone's Servers app (`Phone.recover_account`),
## sent with the next sign-in only (`NetSession.recovery`), then forgotten.
var _recovery_code := ""
## Client: what a server of your own is handed with your profile, and shown
## again as you sign in to it (`_hand_over_profile`, `NetSession.host_pass`).
## Made new each time the game starts.
var _host_pass := Crypto.new().generate_random_bytes(24).hex_encode()
## Client: where this server's plaza is, once you have been in it. Leaving a
## world's lobby or finishing a run leads back there. Port -1 means no plaza.
var _plaza_address := ""
var _plaza_port := -1
var _server_pid := -1
## The `Profile` save the server we host was handed (the dev save in dev
## mode). Its snapshots go back into that save only, so a dev server never
## writes into the real profile, nor a real server into the dev one.
var _hosted_save := ""
## The profile as that server was last handed it (`_hand_over_profile`).
var _handed := ""
var _join_attempts := 0
## A trip to a server of your own: when it is given up on (msec ticks, 0 for
## no limit), how many more times the server may be started again, and the
## world it runs.
var _join_deadline := 0
var _beat_left := 0.0
var _host_restarts_left := 0
var _host_world := ""
var _join_address := ""
var _join_port := NetSession.DEFAULT_PORT
## Reconnecting after a drop: when it is given up on (msec ticks, 0 when not
## reconnecting), what to say then, and whether a body was left out in a world.
var _reconnect_until := 0
var _reconnect_note := ""
var _reconnect_body := false
## Word for the player about a reconnect, shown where the trip lands them.
var _back_notice := ""
## Online: the raid lobby's port, while visiting that server's arena.
var _lobby_port := -1
var _lobby_address := ""
## Heading out by the base's door to a remembered server: if it cannot be
## reached, a server of your own is started instead.
var _door_fallback := false
## Where a server started from here listens, and anything more to start it
## with (a test keeps its accounts apart this way).
var host_port := NetSession.DEFAULT_PORT
var host_args := PackedStringArray()
## The address typed in the phone's Servers app, kept as the door's destination once the
## server has let you in.
var _remember_address := ""
## Through a plaza gate into a world: deploy straight in on arrival rather
## than stopping in that world's lobby.
var _gate_deploy := false
## The session connected ahead of a trip (see "travel ahead"), where it
## leads, and how long it has gone unused.
var _ahead: NetSession
var _ahead_host := ""
var _ahead_port := -1
var _ahead_unused := 0.0
var _ahead_check := 0.0
var _ahead_retry := {}   # "host:port" -> msec before which it is not tried again
var _prepared := {}      # world id -> true once its map was prepared ahead (`_load_ahead`)
## How near a plaza doorway (in metres) the game connects ahead to where it
## leads, how long an unused connection is kept once you walk away, and how
## long a server that would not take one is left alone.
var ahead_range := 16.0
var ahead_linger := 20.0
var ahead_retry := 30.0
## Seconds a connection ahead may take to connect before it is given up. On
## Windows a server that is not there is not refused at once (ENet waits out
## its own long timeout), so the game gives up on its own clock.
var ahead_give_up := 6.0
## Seconds a trip runs before the lane says what is taking so long; on
## arrival, how long the lane's jump builds before the new place shows, and
## how long it then takes to clear onto it.
var travel_quiet := 1.2
var arrival_hold := 0.3
var arrival_fade := 0.5
## A trip loaded here in the game itself (solo, or home to your own base)
## takes no time at all; the lane runs only this long, the walk through the
## portal being the trip (Caleb: "the portal is only as long as it takes
## to load the world").
var quick_trip := 0.2
## On arrival the lane runs on while the new place's decoration is still
## being built a slice at a time under it (`Look.spread_dressing`), so the
## world stands without a long frame. It holds as long as that takes; this
## is only a safety for a build that never ends (past it the lane clears and
## what is left goes on being built a slice a frame in view).
var dress_wait := 30.0
## Walking into a portal, how long its way in (`PortalVeil.IN`) takes to open
## and bring the lane up to fill the view before the trip starts; arriving,
## how long the way out (`PortalVeil.OUT`) takes to open the world through
## the lane. Both play in the world, against whichever camera draws.
var plunge_time := 0.45
## How long the walk through a portal's surface takes (`PortalVeil.THROUGH`).
var through_time := 0.6
var emerge_time := 0.7
## A sign-out with no ring of its own to leave by (`_leave_by_portal`): how
## long its portal stands before it takes you, so you see what happened.
var sign_out_beat := 1.0
## The portal's way in or out playing now, or null.
var _veil: Node3D = null
## The on-foot view (first or third person) last used, kept across places
## and lives, so a third-person trip comes out behind your body.
var _view_mode := PlayerController.ViewMode.FIRST
## Whether a server of your own starts in the background while you are in
## your base (`_warm_server`) and stays up when you come home
## (`_keeps_server`), how long one takes to start, and the one running: its
## plaza's port, the world it runs ("" every world) and when it was started.
var warm_server := true
## The same without a display, for a bench: tests start and stop their own.
var warm_headless := false
## The world a server started ahead runs ("" every world, what the door asks).
var warm_world := ""
var server_boot := 20.0
var _server_port := -1
var _server_for := ""
## DEV MODE: whether it was started in dev mode, which it is told once.
var _server_dev := false
var _server_started := 0
var _warm_check := 0.0
## Online: seconds to the next report of where you stand in a shared base.
var _base_presence_left := 0.0
const BASE_PRESENCE_EVERY := 0.1
## Online: a squadmate's base to drop in on once signed in to the program
## their base is on (`_on_base_visit_elsewhere`), by account id, or "".
var _pending_visit := ""
var _dress_waited := 0.0
var _trip_work := Callable()
## The start screen's flare until your view stands (`_lift_opening`).
var _opening: CanvasLayer
## Between places: the start screen's lane between worlds (`TitleBackdrop`,
## drawn in a world of its own into `_lane_view`), shown full-view through
## `_cover` (`GateLook.transit`, a flare in the destination's colour over
## it), the world it leads to, and the line saying what a slow trip waits for.
var _cover: ColorRect
var _lane_view: SubViewport
var _lane: TitleBackdrop
var _arrive_time := 0.0
var _travel_to: WorldDef = null
var _travel_text: Label
var _travelling := false
## Whether the place is left out of the view now (`_draw_place`).
var _place_out := false
## Seconds since the passage began (the trip, then the arrival).
var _travel_time := 0.0
## The passage's own look (the lane, the view between places over it, a
## portal's way in and out) is drawn once, out of sight, soon after the game
## opens (`_warm_passage`), so the first step into a portal compiles none
## of its shaders in that frame (a cold first trip froze for seconds there).
## Seconds in the base before it runs; -1 once it has.
var passage_warm_after := 1.0
var _passage_warm_left := 0.0
var _passage_warmed := false
var _passage_warm_view: SubViewport
## Arriving: once the place stands and is dressed, the lane holds until the
## new place draws smoothly under it (Caleb: "the teleporting screen should
## take as long as it needs to smoothly load up the next world"), its
## materials' first draws, which compile them, taken under the lane rather
## than in view: `settle_frames` frames in a row each under `settle_ms`, or
## within `settle_spread` of each other (a slower computer's steady frame),
## for at most `settle_wait` seconds.
var settle_frames := 4
var settle_ms := 40.0
var settle_spread := 1.4
var settle_wait := 3.0
var _settle_waited := 0.0
var _settle_times: Array[float] = []
## Where the hand-off of your profile to a server you host waits for it.
const HOST_PROFILE := "user://host_profile.json"
## The local player's last life, while they are down.
var _death_result := {}
## Joining a world's session through a squad portal: `_gate_deploy` drops
## you in as soon as signed in, and this lands you at its outpost.
var _portal_deploy := false
## Where that portal trip lands you (`Raid.PORTAL_DROP`, or the edge drop
## picked on the watch, `Raid.EDGE_DROP`).
var _portal_drop := Raid.PORTAL_DROP
## The watch's last portal choice (`Portal.watch_choices`): whether you
## picked a world's edge drop, kept until the trip it opened lands you.
var _portal_choice := ""
## Time.get_ticks_msec() from which a dead player may drop back in.
var _redeploy_at := 0
## How many game ticks one drawn frame may catch up on when no server is
## involved (solo and the base): a tick that costs most of its 16.7 ms
## plus the frame's drawing otherwise snowballs into Godot's default of up
## to 8 ticks a frame (a 120-bot Ashfront ran about 7 ticks a frame, 10
## fps). At 2 a heavy fight runs a little slower than real time at a
## playable frame rate instead. Online the client keeps the default: the
## server plays one input a tick, so a client that fell behind would have
## its inputs guessed. A server is headless and keeps it too.
var solo_catch_up := 2
## Godot's own default for the above.
const ENGINE_CATCH_UP := 8
## How many items the server's account held at the last snapshot, so the
## tour can tell a depot banking (the stash grows mid-life). -1 unknown.
var _tour_stash_size := -1
## The tour's light over the next thing to use (`TourGuide`), in the place
## you are; null while there is nothing to point at.
var _tour_guide: TourGuide
## Seconds to the next look for what the guide points at.
var _tour_guide_look := 0.0
## The gate whose console the phone's "Heading out now" Join walks you to
## (`walk_to_muster`), "" for none, until Time.get_ticks_msec() passes
## `_muster_walk_until`; and the light standing on it.
var _muster_walk := ""
var _muster_walk_until := 0
var _muster_guide: TourGuide
const MUSTER_WALK_SECONDS := 300.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	# Enemies on or off in every world this program runs (`Raid.enemies`).
	Raid.enemies = Raid.enemies_wanted(args)
	Raid.enemy_cap = Raid.enemy_cap_wanted(args)
	# The near cap is part of the same budget: no enemy cap, no near cap.
	Raid.near_full_cap = maxi(int(ProjectSettings.get_setting("ares/stability/enemies_full_detail", 0)), 0) \
			if Raid.enemy_cap > 0 else 0
	# Every life a raid here finishes goes in the life log (`LifeLog`), to
	# tune the worlds from: `--life-log <dir>` puts it elsewhere.
	var log_at := args.find("--life-log")
	LifeLog.directory = args[log_at + 1] if log_at >= 0 and log_at + 1 < args.size() else "user://life_log"
	if "--account-service" in args:
		_run_account_service(args)
		return
	if "--server" in args:
		if "--cluster" in args:
			_run_cluster(args)
		else:
			_run_dedicated_server(args)
		return
	hub_screen = SubViewport.new()
	hub_screen.name = "HubScreen"
	hub_screen.size = Vector2i(1280, 720)
	hub_screen.disable_3d = true
	hub_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(hub_screen)
	hub = Hub.new()
	hub.name = "Hub"
	hub_screen.add_child(hub)
	_travel = CanvasLayer.new()
	_travel.name = "Travel"
	var picture := TextureRect.new()
	picture.texture = hub_screen.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_travel.add_child(picture)
	_travel.visible = false
	add_child(_travel)
	# The passage through a portal: the moment you step in, a tunnel of
	# light in the colour of where you are going, its far end opening onto
	# that place as you arrive.
	var fade := CanvasLayer.new()
	fade.name = "TravelFade"
	fade.layer = 90
	_lane_view = SubViewport.new()
	_lane_view.name = "Lane"
	_lane_view.own_world_3d = true
	_lane_view.size = Vector2i(1280, 720)
	_lane_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_lane_view)
	_lane = TitleBackdrop.new()
	_lane.amber_every = 2
	# A trip's lane is a closed tunnel to where you are going.
	_lane.enclosed = true
	_lane.jump_time = arrival_hold + arrival_fade
	_lane.process_mode = Node.PROCESS_MODE_DISABLED
	_lane_view.add_child(_lane)
	_cover = ColorRect.new()
	_cover.name = "Passage"
	_cover.color = Color(0.0, 0.0, 0.0, 0.0)
	_cover.material = Look.gate_transit(_lane_view.get_texture())
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.add_child(_cover)
	_travel_text = Label.new()
	_travel_text.name = "Status"
	_travel_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_travel_text.add_theme_font_size_override("font_size", 18)
	_travel_text.add_theme_constant_override("outline_size", 6)
	_travel_text.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_travel_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_travel_text.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_travel_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_travel_text.offset_top = -72.0
	_travel_text.offset_bottom = -44.0
	_travel_text.visible = false
	_cover.add_child(_travel_text)
	hub.online_status_changed.connect(func(text: String) -> void:
		_travel_text.text = text.to_upper())
	add_child(fade)
	hub.closed.connect(_on_station_closed)
	hub.online_equip_requested.connect(func(slot: String, item_id: String) -> void:
		if net:
			net.equip(slot, item_id))
	hub.online_pick_requested.connect(func(track: String, variant_id: String) -> void:
		if net:
			net.pick_mastery(track, variant_id))
	hub.online_buy_requested.connect(func(shop_id: String, item_id: String) -> void:
		if net:
			net.buy(shop_id, item_id))
	hub.online_sell_requested.connect(func(item_id: String, count: int) -> void:
		if net:
			net.sell(item_id, count))
	hub.online_craft_requested.connect(func(item_id: String) -> void:
		if net:
			net.craft(item_id))
	hub.online_insure_requested.connect(func(action: String, item_id: String) -> void:
		if net:
			net.insure(action, item_id))
	hub.online_contract_requested.connect(func(action: String, job_id: String) -> void:
		if net:
			net.contract_ask(action, job_id))
	_setup_phone()
	hub.look_changed.connect(func(appearance: Dictionary) -> void:
		Profile.set_appearance(appearance, hub.character.owned)
		_wear_look()
		if base != null and not base.read_only:
			base.show_paints(_my_look().get("paints", {}))
			base.show_trail(_my_look().get("trail", ""))
		if net != null:
			net.send_look(Profile.appearance))
	hub.character.tried.connect(_wear_look)
	hub.character.saves_changed.connect(Profile.set_saved_looks)
	# The game opens in the world: your home base, under the start screen's
	# flare until your view stands.
	_opening = get_tree().root.get_node_or_null(StartScript.OPENING_CURTAIN) as CanvasLayer
	go_home()
	_tour_start()


## Between places the hub's travel screen fills the window; anywhere else it
## is only ever seen on a station's screen.
func _process(delta: float) -> void:
	_cap_catch_up()
	if controller != null and is_instance_valid(controller):
		_view_mode = controller.view_mode
	if controller != null and is_instance_valid(controller) and phone != null:
		controller.mirror_focus = 1.0 if phone.mirror_on_face() else 0.0
	_warm_check -= delta
	if _warm_check <= 0.0:
		_warm_check = 1.0
		_warm_server()
	if _server_pid > 0:
		_beat_left -= delta
		if _beat_left <= 0.0:
			_beat()
			_watch_host_trip()
	if _travel != null:
		_travel.visible = hub.visible and hub.station == ""
		# On the way, or the place reached still going up under the lane.
		var unbuilt := _travel.visible or _leaving or _still_dressing(delta)
		_fade_travel(unbuilt or _still_settling(delta), delta)
		_draw_place(not unbuilt)
		_ahead_check -= delta
		if _ahead_check <= 0.0:
			_ahead_check = 0.5
			_tick_ahead(0.5)
	if controller != null and is_instance_valid(controller) and controller.wrist_raised:
		_tour_event("watch")
	if phone != null:
		# Between places nobody sees a pop-up: it keeps its time for after.
		phone.notices_paused = _cover != null and _cover.color.a > 0.5
	_warm_passage(delta)
	_tour_flight_tick(delta)
	_tour_guide_tick(delta)
	_muster_guide_tick()
	_send_base_presence(delta)
	_keep_mirror_view()
	_lift_opening()


## Godot's catch-up ticks a frame: `solo_catch_up` while nothing here
## talks to a server (no client session, not hosting sessions), else the
## engine's own default.
func _cap_catch_up() -> void:
	var online := sessions.size() > 0 or (net != null and is_instance_valid(net))
	var steps := ENGINE_CATCH_UP if online else solo_catch_up
	if Engine.max_physics_steps_per_frame != steps:
		Engine.max_physics_steps_per_frame = steps


## The cap is the whole program's: put back as it was when Main goes (a
## test that made one and freed it must not leave the next with it).
func _exit_tree() -> void:
	Engine.max_physics_steps_per_frame = ENGINE_CATCH_UP
	Look.in_play = false
	_draw_place(true)
	while not _left_over.is_empty():
		_free_left_over()


## The start screen's flare, left up over the change of scene
## (`Start.OPENING_CURTAIN`), goes the moment your view stands: the first
## process step with your camera placed, so the next frame drawn is the base
## as it should look, with no fade over it (a playtest found a held flare
## and a fade read as washed-out frames).
func _lift_opening() -> void:
	if _opening == null:
		return
	if is_instance_valid(_opening) and (controller == null or not is_instance_valid(controller)):
		return
	if is_instance_valid(_opening):
		_opening.queue_free()
	_opening = null
	# Your own body is dressed whole in this frame, the still curtain's last;
	# from the next on nobody's new armor holds one up.
	Look.set_deferred("in_play", DisplayServer.get_name() != "headless")


## Between places the view is the lane between worlds, the start screen's
## own (never a dark or flat screen), turned toward where you are going: its
## accent gates in that world's gate colour, its name on the signs, a flare
## of that colour as you step in. When the place stands the lane jumps, as
## Start does, and its flare clears onto the world. Only a trip that drags
## on says, in a small line at the foot of the view, what it is waiting for.
func _fade_travel(travelling: bool, delta: float) -> void:
	if _cover == null:
		return
	var mat := _cover.material as ShaderMaterial
	if travelling and not _travelling:
		_travel_time = 0.0
		_dress_waited = 0.0
		_settle_waited = 0.0
		_settle_times.clear()
		# Whatever world is built under the lane is dressed a slice a frame.
		Look.spread_dressing = true
		_cover.color.a = 1.0
		_lane.cruise()
		_aim_lane()
		_size_lane_view()
	elif travelling:
		_cover.color.a = 1.0
	elif _travelling:
		_cover.color.a = 1.0
		_arrive_time = 0.0
		_lane.jump()
		# A trip that came to nothing: back among the people who had left.
		get_tree().call_group("crowd", "come_back")
	elif _cover.color.a > 0.0:
		# A long frame (the new place's last pieces being built) must not
		# skip the arrival: it plays out over frames that are drawn.
		var step := minf(delta, 1.0 / 30.0)
		_arrive_time += step
		if _arrive_time > arrival_hold:
			if not _emerge():
				_cover.color.a = move_toward(_cover.color.a, 0.0, step / maxf(arrival_fade, 0.01))
	_travelling = travelling
	# Spreading ends with the decoration, not with the lane: a place still
	# being dressed when `dress_wait` runs out goes on a slice a frame in
	# view, instead of building what is left in one long frame (a playtest's
	# 562 ms Concourse frame on a slower computer).
	if not travelling and Look.spread_dressing and not Look.is_dressing():
		Look.spread_dressing = false
	# Out of the lane nothing of it is drawn or run (a portal's way in or out
	# draws it too, out in the world).
	var veiled := _veil != null and is_instance_valid(_veil)
	var showing := _cover.color.a > 0.0
	if not showing and not veiled and (_cover.visible or _lane.process_mode != Node.PROCESS_MODE_DISABLED):
		_lane.hush()
	_cover.visible = showing
	_lane.process_mode = Node.PROCESS_MODE_INHERIT if showing or veiled else Node.PROCESS_MODE_DISABLED
	_lane_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if showing or veiled else SubViewport.UPDATE_DISABLED
	_travel_time += delta
	_travel_text.visible = travelling and _travel_time > travel_quiet
	if mat != null and showing:
		# The step in flares; on arrival the light at the end rushes in and
		# the flare rises with it to swallow the view.
		var flare := 0.9 * exp(-_travel_time * 5.0) if travelling else pow(clampf(_arrive_time / maxf(arrival_hold, 0.01), 0.0, 1.0), 2.0)
		mat.set_shader_parameter("flare", flare)


## Walking into a portal at `at` (a portal `size` metres across) to `to`
## (null for home): its way in plays out in the world (`PortalVeil.IN`),
## the lane opening in the portal and coming up to fill the view, and on the
## frame it fills it the view between places takes over and `go` starts the
## trip. Given the portal's `surface` (a sheet it shows its light on), you
## go through that instead (`PortalVeil.THROUGH`): it turns into the lane
## and the camera is carried through it, the view between places taking
## over as the camera reaches it. Without a camera or art (headless) `go`
## runs at once. A second step in while one plays is ignored.
func _plunge(at: Vector3, size: float, to: WorldDef, go: Callable, surface: MeshInstance3D = null) -> void:
	if _leaving:
		return
	if _veil != null and is_instance_valid(_veil):
		if _veil.mode != Look.PortalVeil.OUT:
			return
		_veil.queue_free()
		_veil = null
	var camera := get_viewport().get_camera_3d()
	var place: Node = raid if raid != null else base
	if camera == null or _cover == null or place == null or not Look.enabled:
		go.call()
		return
	_travel_to = to
	_lane.cruise()
	_aim_lane()
	_size_lane_view()
	var type: PlanetType = to.planet_type() if to != null else null
	var light := Look.GateLook.world_light(type)
	var veil: Node3D = null
	if surface != null and is_instance_valid(surface):
		veil = Look.portal_through(place, surface, _lane_view.get_texture(), light, through_time)
		if veil != null:
			var me: Variant = base.player if base != null else (raid.player if raid != null else null)
			veil.set("carry_body", me if is_instance_valid(me) else null)
	if veil == null:
		veil = Look.portal_veil(place, Look.PortalVeil.IN, at, size, _lane_view.get_texture(), light, plunge_time)
	if veil == null:
		go.call()
		return
	_veil = veil
	if raid == null and to == Worlds.social_world():
		_reach_out()
	# You going through, in your own ears: it swells as the lane fills the
	# view and falls away into the lane's rush.
	Sfx.play("portal_through", null, PortalSound.THROUGH_DB)
	if base_hud != null and is_instance_valid(base_hud):
		base_hud.passing = true
	veil.finished.connect(_plunged.bind(veil, go), CONNECT_ONE_SHOT)


## The way in has filled the view: the view between places is up on this
## same frame, showing the same picture, and the trip goes once the crowd has.
func _plunged(veil: Node3D, go: Callable) -> void:
	if is_instance_valid(veil):
		veil.queue_free()
	if _veil == veil:
		_veil = null
	_cover.color.a = 1.0
	_cover.visible = true
	(_cover.material as ShaderMaterial).set_shader_parameter("flare", 0.9)
	if base_hud != null and is_instance_valid(base_hud):
		base_hud.passing = false
	await _crowd_leaves()
	go.call()


## How long a frame the crowd of a place takes to leave it (milliseconds),
## and whether it is at it: the lane is up and the trip has yet to begin.
var crowd_ms := 4.0
var _leaving := false


## The people of the place you leave go ahead of it, a few a frame
## (`PlazaLocals.make_way`): with all of them going in the frame that takes
## the place down, that one held the lane for over 20 ms more. Where there
## is no crowd the trip goes at once.
func _crowd_leaves() -> void:
	_leaving = true
	while get_tree().get_nodes_in_group("crowd").any(func(crowd: Node) -> bool: return crowd.call("make_way", crowd_ms)):
		await get_tree().process_frame
	_leaving = false


## Arriving, once the lane has flared: the way out of the lane plays out in
## the new place (`PortalVeil.OUT`), the world opening through a hole ahead
## of you as you come through, instead of the view between places fading.
## False (and it fades) without a camera or art.
func _emerge() -> bool:
	if _veil != null and is_instance_valid(_veil):
		return _veil.mode == Look.PortalVeil.OUT
	var camera := get_viewport().get_camera_3d()
	var place: Node = raid if raid != null else base
	if camera == null or place == null or not Look.enabled or not camera.is_inside_tree():
		return false
	# The lane you come out of is the one to where you are, whatever the
	# trip was last aimed at on the way (a reconnect asks for no place).
	if raid != null and raid.world != _travel_to:
		_travel_to = raid.world
		_aim_lane()
	var type: PlanetType = _travel_to.planet_type() if _travel_to != null else null
	var ahead := camera.global_position - camera.global_basis.z * 4.0
	var veil := Look.portal_veil(place, Look.PortalVeil.OUT, ahead, 2.0, _lane_view.get_texture(),
			Look.GateLook.world_light(type), emerge_time)
	if veil == null:
		return false
	_veil = veil
	veil.finished.connect(func() -> void:
		if _veil == veil:
			_veil = null
		veil.queue_free(), CONNECT_ONE_SHOT)
	_cover.color.a = 0.0
	return true


## The lane's viewport at the window's shape, drawn at most 1280 wide: a
## lane of glowing lines needs no more.
func _size_lane_view() -> void:
	var window := get_viewport().get_visible_rect().size
	if window.y > 0.0:
		var scale := minf(1.0, 1280.0 / window.x)
		_lane_view.size = Vector2i(maxi(int(window.x * scale), 64), maxi(int(window.y * scale), 36))


## Whether the view draws the place at all: not while the lane covers one
## that is still going up. Nobody sees it there, yet every frame would draw
## the half-built world behind the lane, and each new thing coming into it
## held that frame until the renderer had what it draws it with (about ten
## long frames in a first trip to Ashfront). By the time the place stands
## all that has been made in the background, and it is drawn whole, still
## under the lane until it runs smoothly (`_settled`). A trip that comes to
## nothing draws the place you never left again.
func _draw_place(drawn: bool) -> void:
	var out := not drawn and _cover != null and _cover.color.a >= 1.0
	if out == _place_out:
		return
	_place_out = out
	get_viewport().disable_3d = out


## True while a trip has reached its place but the place's decoration is
## still being built under the lane, for at most `dress_wait` seconds.
func _still_dressing(delta: float) -> bool:
	if not _travelling or not Look.is_dressing() or _dress_waited >= dress_wait:
		return false
	_dress_waited += minf(delta, 1.0 / 30.0)
	_settle_times.clear()
	return true


## True while the place stands dressed under the lane but does not draw
## smoothly yet (`_settled`).
func _still_settling(delta: float) -> bool:
	return _travelling and not _settled(delta)


## True once the place under the lane has drawn `settle_frames` frames in a
## row smoothly: each under `settle_ms`, or all within `settle_spread` of
## each other; or once `settle_wait` seconds have gone. `delta` is the frame
## just drawn. With nothing drawn (headless, no camera) it is settled at once.
func _settled(delta: float) -> bool:
	if not Look.enabled or get_viewport().get_camera_3d() == null or settle_frames <= 0:
		return true
	_settle_waited += delta
	if _settle_waited >= settle_wait:
		return true
	_settle_times.append(delta * 1000.0)
	if _settle_times.size() > settle_frames:
		_settle_times.pop_front()
	return _smooth(_settle_times)


## Whether the last frame times (ms) read as smooth drawing: `settle_frames`
## of them, each under `settle_ms`, or all within `settle_spread` of each other.
func _smooth(times: Array[float]) -> bool:
	if times.size() < settle_frames:
		return false
	var low: float = times.min()
	var high: float = times.max()
	return high < settle_ms or high <= maxf(low, 1.0) * settle_spread


## Draws the passage's look once, out of sight, so the first trip compiles
## none of its shaders as you step in: the lane (aimed at a world, so its
## light, window and weather are built), the view between places over it
## and a portal's way in and out, each in a small viewport of its own that
## is drawn for a couple of frames and freed. View only; nothing when
## headless or once done.
func _warm_passage(delta: float) -> void:
	if _passage_warmed or _cover == null or not Look.enabled:
		return
	if _travelling or _veil != null or base == null or controller == null or not is_instance_valid(controller):
		_passage_warm_left = passage_warm_after
		return
	if _passage_warm_view == null:
		_passage_warm_left -= delta
		if _passage_warm_left > 0.0:
			return
		var worlds := Worlds.raid_worlds()
		var to: WorldDef = worlds[0] if not worlds.is_empty() else null
		var type: PlanetType = to.planet_type() if to != null else null
		_lane.aim(to, Look.gate_color(type))
		_lane.hush()
		_lane_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		var view := SubViewport.new()
		view.name = "PassageWarm"
		view.own_world_3d = true
		view.size = Vector2i(64, 36)
		view.msaa_3d = get_viewport().msaa_3d
		view.screen_space_aa = get_viewport().screen_space_aa
		view.use_hdr_2d = get_viewport().use_hdr_2d
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var camera := Camera3D.new()
		view.add_child(camera)
		add_child(view)
		var lane_picture := _lane_view.get_texture()
		var light := Look.GateLook.world_light(type)
		for mode in [Look.PortalVeil.IN, Look.PortalVeil.OUT]:
			var veil := Look.portal_veil(view, mode, Vector3(0.0, 0.0, -3.0), 2.0, lane_picture, light, 3600.0)
			if veil != null:
				veil.set_process(false)
		# A watch portal's look too, so opening the first one compiles nothing.
		var opening := Look.portal_opening("", 30.0, light, type, true)
		if opening != null:
			opening.position = Vector3(0.0, -1.25, -4.0)
			view.add_child(opening)
			opening.call("show_open", 1.0, 0.0)
		var cover := ColorRect.new()
		cover.material = Look.gate_transit(lane_picture)
		cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.add_child(cover)
		_passage_warm_view = view
		_passage_warm_left = 3.0
		return
	# A few frames drawn, then it goes.
	_passage_warm_left -= 1.0
	if _passage_warm_left > 0.0:
		return
	_passage_warm_view.queue_free()
	_passage_warm_view = null
	_passage_warmed = true


## How far the lane has cleared onto the new place: 0 while the trip runs,
## 1 once the place stands and the lane is gone.
func passage_open() -> float:
	if _cover == null or _travelling:
		return 0.0
	if _veil != null and is_instance_valid(_veil) and _veil.mode == Look.PortalVeil.OUT:
		return _veil.progress
	return 1.0 - _cover.color.a


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		quit_game()
		return
	if what == NOTIFICATION_PREDELETE:
		Look.spread_dressing = false
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_stop_local_server()
		for program in _cluster:
			if int(program.get("pid", -1)) > 0:
				OS.kill(int(program.pid))
		_cluster.clear()


# ------------------------------------------------------------- quitting ----

## True while a solo quit waits for the body to finish its countdown.
var quitting := false


## Quits the game, from the phone's power button, Settings or the window's
## close button. Online, or where nothing is at stake, it quits at once (a
## server keeps a body standing for its countdown, `Raid.remove_player`).
## Solo out in a world the same happens here before the game closes: the
## body stands, helpless, for the sign-out time (longer after a fight), and
## if it survives what it carries goes home; killed first, it is a death,
## with the insured item recalled and salvage paid. Asked again meanwhile,
## the game quits at once and what was carried is lost.
func quit_game() -> void:
	if quitting or not _solo_life_at_stake():
		get_tree().quit()
		return
	quitting = true
	if controller != null and is_instance_valid(controller):
		# Hands off the body: it stands still, as a dropped connection's does.
		controller.set_physics_process(false)
		controller.set_process_unhandled_input(false)
	if phone != null and phone.is_open:
		phone.close()
	raid.remove_player(raid.player)
	if hud != null and is_instance_valid(hud):
		var state := raid.state_for(raid.player)
		hud.notify("Quitting: your body stands for %d s, then your gear goes home"
				% ceili(state.sign_out_left if state != null else raid.world.sign_out_time))


## What quitting would do to what you carry, for the phone (`Phone.quit_note`).
func quit_note() -> String:
	if quitting:
		return "Your body is counting down. Quitting now loses what you carry."
	if raid == null or not _out_in_a_world() or _is_down():
		return ""
	var wait := ceili(raid.world.sign_out_time)
	if net != null:
		return "Your body stays standing for %d s (longer after a fight). If it survives, what you carry goes home." % wait
	return "Your body stands for %d s first (longer after a fight). If it survives, what you carry goes home." % wait


## True while quitting solo would put the gear carried at stake: alive out
## in a world where gear is at risk.
func _solo_life_at_stake() -> bool:
	return net == null and _out_in_a_world() and not _is_down() and raid.player != null \
			and is_instance_valid(raid.player) and not raid.player.is_dead \
			and raid.can_abandon(raid.player)


# ------------------------------------------------------------- home base ----

## Takes you home: your own base, showing the stash the hub keeps on show
## (the local profile's, or the server's while in a lobby). Already there, it
## just shows the gear again. `result` is how the last life ended, if any.
## Under the lane the base goes up over some frames (`_open_base`), so await
## this before using `base`.
func go_home(result := {}) -> void:
	if raid != null:
		return
	# DEV MODE: refill the dev stash after a run (or swap saves if it changed).
	Profile.apply_dev_mode()
	if base != null and base.read_only:
		leave_base()
	if base == null:
		await _open_base(hub.stash_items(), hub.current_loadout(), "", hub.base_upgrades(), hub.base_plan())
	else:
		hub.close()
		_refresh_base()
		# Signed in with the base already open: others may now see you in it.
		_join_base_room()
	_update_door()
	if not result.is_empty() and base_hud and hub.result_text() != "":
		base_hud.show_notice(hub.result_text(), 8.0)
	# Home again: an update still waiting is told once more.
	if phone != null:
		phone.remind_update()


## Opens your own base. Kept for callers that want the base by name.
func enter_base() -> void:
	go_home()


## Opens someone else's base to look around. Nothing in it can be equipped.
## `stash`, `loadout` and `upgrades` (their base's upgrades, so you see the
## base they have built) are that player's, as their server reports them.
func visit_base(owner_name: String, stash: Array, loadout: Dictionary, upgrades: Array = [], plan := {}) -> void:
	await _open_base(stash, loadout, owner_name if owner_name != "" else "Raider", upgrades, plan)
	_update_door()


## Opens a base. Under the lane between worlds it goes up a step a frame
## (`HomeBase.rising`), the lane staying over it, and is `base` only once it
## stands: built whole it froze the first frame of the way home for a second.
func _open_base(stash: Array, loadout: Dictionary, owner_name: String, upgrades: Array = [], plan := {}) -> void:
	if base != null or raid != null:
		return
	if _raising != null or _raising_world != null:
		leave_base()
	var fresh := HomeBase.new()
	fresh.name = "HomeBase"
	fresh.owner_name = owner_name
	fresh.read_only = owner_name != ""
	if fresh.read_only:
		# A visitor wears their own loadout, as their friends see them, and
		# online may change it at the locker by the door (the guest locker).
		fresh.wear = hub.current_loadout()
		fresh.guest_locker = net != null and is_instance_valid(net) and hub.in_lobby()
	if not fresh.read_only:
		fresh.paints = _my_look().get("paints", {})
		fresh.trail = RigTrail.clean(_my_look().get("trail", ""))
	fresh.show_gear(stash, loadout, upgrades, plan)
	if net != null and is_instance_valid(net) and not net.account.is_empty():
		fresh.my_id = str(net.account.get("account_id", ""))
		fresh.spar_online = true
	fresh.spar_asked.connect(func(op: String, value: int) -> void:
		if net != null and is_instance_valid(net):
			net.spar(op, value))
	fresh.spar_reported.connect(func(packet: PackedByteArray, state: Array) -> void:
		if net != null and is_instance_valid(net):
			net.send_spar_report(packet, state))
	fresh.spar_struck.connect(func(hit: Array) -> void:
		if net != null and is_instance_valid(net):
			net.send_spar_hit(hit))
	if not fresh.read_only:
		fresh.set_scrip(hub.scrip())
	if net != null and is_instance_valid(net):
		# The briefing room's world board reads the server's news of its
		# worlds: the session's own dictionary, so it stays current.
		fresh.world_status = net.world_status
	add_child(fresh)
	if fresh.rising:
		_raising = fresh
		_raising_stale = false
		hub.freshen()
		await fresh.raised
		# Called off in the very frame it stood (`leave_base`): on its way out.
		if _raising != fresh:
			return
		_raising = null
	hub.close()
	base = fresh
	base.equip_requested.connect(_on_base_equip)
	base.upgrade_requested.connect(_on_base_upgrade)
	base.room_placed.connect(_on_base_room_placed)
	base.paint_requested.connect(_on_base_paint)
	base.trail_requested.connect(_on_base_trail)
	base.leave_requested.connect(_on_base_door)
	base.station_requested.connect(open_station)
	base.seat_requested.connect(_on_base_seat)
	base.bench_used.connect(open_bench)
	base.plan_used.connect(open_bench.bind("plan"))
	base.war_used.connect(open_bench.bind("war"))
	base.war_portal_requested.connect(_on_war_portal)
	base.portal_entered.connect(func(destination: String) -> void: walk_through_portal.call_deferred(destination))
	base.player_replaced.connect(func(_actor: Actor) -> void: _attach_base_view())
	if not base.read_only:
		base.target_hit.connect(_tour_event.bind("target"))
	_attach_base_view()
	base_hud = BaseHudScript.new()
	base_hud.name = "BaseHud"
	base_hud.setup(base, controller)
	base_hud.contracts = _held_contracts()
	base.add_child(base_hud)
	_apply_settings()
	if _raising_stale:
		_raising_stale = false
		_refresh_base()
	_load_ahead(Worlds.social_world())
	_tour_check()
	_tour_show()
	_tour_remind()
	_join_base_room()


## Online: tells the server you are in this base, so whoever else is in it
## with you sees you and you see them (shared visits).
func _join_base_room() -> void:
	if base == null or net == null or not is_instance_valid(net) or net.account.is_empty():
		return
	base.my_id = str(net.account.get("account_id", ""))
	base.spar_online = true
	net.open_base_room(base.read_only)


## Who is in this base with you changed: their bodies come and go, and put
## on what they wear and how they look.
func _on_base_room_changed(members: Array) -> void:
	if base == null:
		return
	var mine: String = str(net.account.get("account_id", "")) if net != null else ""
	var here := {}
	for member: Variant in members:
		if typeof(member) != TYPE_DICTIONARY:
			continue
		var id := str(member.get("id", ""))
		if id == "" or id == mine:
			continue
		here[id] = true
		var loadout: Dictionary = member.get("loadout", {}) if typeof(member.get("loadout")) == TYPE_DICTIONARY else {}
		var kit := HomeBase.worn_kit(loadout)
		var body: Variant = base.guests.get(id)
		if body == null or not is_instance_valid(body):
			body = base.add_guest(id, str(member.get("name", "Raider")), kit)
		else:
			base.refit_guest(id, kit)
		var look: Variant = member.get("look", {})
		if typeof(look) == TYPE_DICTIONARY and (body as Actor).get_meta("guest_look", null) != look:
			(body as Actor).set_meta("guest_look", look)
			Look.set_appearance(body, look)
	for id: String in base.guests.keys():
		if not here.has(id):
			base.remove_guest(id)


## The sparring ring's card in the base you are in changed. Someone waiting
## in a corner is news wherever in the base you stand.
func _on_spar_card(card: Dictionary) -> void:
	if base == null:
		return
	var waited := base.spar_waiting()
	base.take_spar_card(card)
	var waits := base.spar_waiting()
	if waits != "" and waits != waited and base_hud:
		base_hud.show_notice("%s wants to spar. Take the other corner in the sparring room." % waits, 6.0)


func _on_spar_report(account_id: String, packet: PackedByteArray, state: Array) -> void:
	if base != null and base.spar != null:
		base.spar.fight.take_report(account_id, packet, state)


func _on_spar_hit(hit: Array) -> void:
	if base != null and base.spar != null:
		base.spar.fight.take_hit(hit)


func _on_base_presence(account_id: String, data: Array) -> void:
	if base != null and data.size() == 3:
		base.guest_moved(account_id, data[0], data[1], data[2])


## Dropping in on a squadmate whose base is on another of this server's
## programs (one per world): the game goes to that program's lobby the way
## the phone's Join goes to a world, without deploying, and asks there.
func _on_base_visit_elsewhere(owner_id: String, world_id: String) -> void:
	var world := Worlds.get_world(world_id)
	if raid != null or world == null:
		return
	var way := _route(world_id)
	if way.is_empty():
		phone.show_notice("Their base is on a part of this server you cannot reach.")
		return
	_pending_visit = owner_id
	phone.close()
	leave_base()
	net.queue_free()
	net = null
	_show_travel("On the way to your squadmate's base...", world)
	_begin_join(way[0], way[1], 3)


## The owner of the base you are in opened a portal: it opens here too, and
## walking through takes you where it goes on your own kit.
func _on_base_portal(destination: String, at: Transform3D) -> void:
	if base != null and base.read_only and base.open_shared_portal(destination, at) and base_hud:
		base_hud.show_notice("%s opened a portal to %s. Walk through it to go together." % [base.owner_name,
				Portal.title_of(destination)])


## The owner of the base you are visiting changed it: see it as it is now.
func _on_base_gear_changed(owner_stash: Array, owner_loadout: Dictionary, owner_upgrades: Array,
		owner_plan: Dictionary) -> void:
	if base != null and base.read_only:
		base.show_gear(owner_stash, owner_loadout, owner_upgrades, owner_plan)


## Online, ten times a second while anyone else is in your base: where you
## stand and what you are doing.
func _send_base_presence(delta: float) -> void:
	_base_presence_left -= delta
	if _base_presence_left > 0.0:
		return
	_base_presence_left = BASE_PRESENCE_EVERY
	if base == null or net == null or not is_instance_valid(net) or net.base_room.size() < 2:
		return
	var me: Actor = base.player
	if me == null or not is_instance_valid(me) or (base.spar != null and base.spar.fight.mine() and base.spar.ring_taken()):
		# In a bout with a friend, the ring's own report says it, sooner.
		return
	net.send_base_presence([base.to_local(me.global_position), me.velocity, me.cmd.to_array()])


## Gives the base's player a camera and controls. Called again whenever
## their loadout changes, which makes them a new actor wearing it.
func _attach_base_view() -> void:
	if base == null:
		return
	var view_third := _view_mode == PlayerController.ViewMode.THIRD
	if controller != null and is_instance_valid(controller):
		view_third = controller.is_third_person()
		controller.get_parent().remove_child(controller)
		controller.queue_free()
	Look.set_appearance(base.player, _my_look())
	controller = PlayerController.new()
	controller.phone_out = phone != null and phone.held()
	controller.setup(base.player)
	controller.portal_requested.connect(_on_portal_requested)
	controller.race_requested.connect(_on_race_requested)
	if race_view != null and is_instance_valid(race_view):
		controller.ghost_pick = race_view.ghost_pick
	if phone != null:
		# The phone is held by this body's own hand, in every view.
		phone.set_holder(controller.actor)
	# The watch's summon works at home too: vehicles unpack in the base and
	# a weapon picked is equipped.
	controller.toy_throw_requested.connect(_on_toy_throw_requested)
	controller.toy_hold_requested.connect(_on_toy_hold_requested)
	controller.pack_requested.connect(_on_pack_requested)
	controller.summon_requested.connect(_on_summon_requested)
	controller.store_requested.connect(_on_store_requested)
	base.add_child(controller)
	if base.wall_mirror != null:
		base.wall_mirror.setup(controller.actor, controller.camera)
	# The view is the player's choice: a change of gear keeps it.
	controller.view_mode = PlayerController.ViewMode.THIRD if view_third else PlayerController.ViewMode.FIRST


## Closes the base, whatever comes next, one still going up under the lane
## (`_open_base`) included, and so is a solo world doing that (`start_raid`).
func leave_base() -> void:
	if _raising_world != null:
		_take_down(_raising_world, RAID_PIECES)
		_raising_world = null
	if _raising != null:
		_take_down(_raising, BASE_PIECES)
		_raising = null
	if base == null:
		return
	if net != null and is_instance_valid(net):
		net.close_base_room()
	hub.close()
	_unmount_station_screen()
	_take_down(base, BASE_PIECES)
	base = null
	base_hud = null
	bench_view = null
	controller = null


## Where the base's door leads from here.
func _update_door() -> void:
	if base == null:
		return
	if base.read_only:
		base.door_text = "Back to your base"
		base.door_title = "YOUR BASE"
	elif hub.in_lobby():
		base.door_text = hub.leave_text()
		base.door_title = "EXIT"
	else:
		base.door_text = "Head out to %s" % _outside_name()
		base.door_title = _outside_name().to_upper()


## Sits the player on a lounge seat (`HomeBase.Seat`).
func _on_base_seat(point: Vector3, yaw: float) -> void:
	if controller != null and is_instance_valid(controller):
		controller.sit_down(point, yaw)


## The door: home from a visit, out of a server's lobby, or out into the
## plaza from your own base.
func _on_base_door(through := false) -> void:
	if base == null:
		return
	if not through:
		# Its way in plays out first, through the door's portal (`_plunge`).
		var door: Node3D = base.door
		var at := door.global_position if door != null else base.global_position
		_plunge(at, 1.3, null if base.read_only else Worlds.social_world(), _on_base_door.bind(true), base.door_surface())
		return
	if base.read_only:
		_lane_trip("Going home...", null, go_home)
	elif hub.in_lobby():
		leave_server()
	else:
		head_out()


## What is outside the base's door: the social world, by its own name.
func _outside_name() -> String:
	var plaza := Worlds.social_world()
	return plaza.display_name if plaza != null else "the server"


## On the way out through your own base's door (`_plunge`): connects to where
## `head_out` will join, so that the half second a connection takes passes
## while you are carried through. `_try_join` takes it over (`_take_ahead`).
func _reach_out() -> void:
	if raid != null or net != null or base == null or base.read_only or hub.in_lobby():
		return
	var social := Worlds.social_world().id
	var door := Profile.door_server()
	if door != "":
		var at := _address_in(door)
		if at[0] != "":
			_connect_ahead(at[0], at[1], social)
	elif _own_server_fits("") and not port_free(_server_port):
		_meet_own_server()
		_hand_over_profile()
		_connect_ahead("127.0.0.1", _server_port, social)


## Out of your own base by its door, with no screen in the way: to the server
## the door leads to (`Profile.door_server`: the one last joined from the
## phone's Servers app, else the official one), else to a server of your own. Worlds are chosen out there, at its gates.
func head_out() -> void:
	if raid != null or net != null or base == null or base.read_only:
		return
	_show_travel("Heading out to %s..." % _outside_name(), Worlds.social_world())
	var door := Profile.door_server()
	if door != "":
		_door_fallback = true
		join_online(door, false)
	else:
		host_and_join()
	if net == null and raid == null:
		# It never got going (no server could start): back to the base, with
		# the reason on the travel line.
		var reason := hub.online_status()
		await go_home()
		if base_hud and reason != "":
			base_hud.show_notice(reason)


## The phone's Servers app: host a server here (`address` "") or join one,
## heading out of the base the way the door does. Only from home: a solo
## run has to end first.
func _go_online_from_phone(address: String) -> void:
	if net != null:
		return
	if raid != null:
		phone.show_notice("Go home first: you go online from your base.")
		return
	phone.close()
	if address == "":
		_show_travel("Starting a server...", Worlds.social_world())
		host_and_join()
	else:
		_show_travel("Connecting to %s..." % _server_name(address), Worlds.social_world())
		join_online(address)
	if net == null and raid == null:
		# It never got going (no server could start): back to the base,
		# with the reason on the phone.
		go_home()


## The phone's Servers app: off the server altogether, home to your solo
## base. Not from out in a world, where leaving goes through a sign-out.
func _leave_from_phone() -> void:
	if net == null:
		return
	if raid is Arena:
		phone.show_notice("Step out of the arena first, then leave the server.")
		return
	if raid != null and not raid.world.safe_zone:
		phone.show_notice("Sign out from your watch first, then leave the server.")
		return
	phone.close()
	if raid != null:
		_leave_raid()
	_plaza_port = -1
	leave_server()


## The phone's Servers app asked to restart into a downloaded update while
## online: off the server first (as leaving it from the phone would be,
## never from out in a world), then the game restarts into the new build.
func _restart_for_update() -> void:
	if Updater.state != "ready":
		return
	if net != null:
		if _away_from_quiet():
			phone.show_notice("Leave this place first (sign out from your watch out in a world), then restart for the update.")
			return
		_leave_from_phone()
		if net != null:
			return
	Profile.save()
	Updater.restart_now()


## Out in a world, the arena or a race, where a pop-up about an update could
## cost a fight: the phone keeps the news until the player is home or in the
## plaza (`Phone.update_hold`, `remind_update`).
func _away_from_quiet() -> bool:
	return raid != null and is_instance_valid(raid) and not raid.world.safe_zone


## The gunsmith bench (or with `target` "plan", the plan table) was taken
## up: the view moves in to it and the mouse works it until the player steps
## away (`BenchView`).
func open_bench(target := "bench") -> void:
	if base == null or base.read_only or bench_view != null:
		return
	bench_view = BenchViewScript.new()
	bench_view.name = "BenchView"
	bench_view.base = base
	bench_view.target = target
	bench_view.closed.connect(_on_bench_closed)
	base.add_child(bench_view)
	bench_view.focus()
	if base_hud:
		base_hud.visible = false
	if controller != null and is_instance_valid(controller):
		controller.input_blocked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Stepped away from the bench: the room takes the mouse back.
func _on_bench_closed() -> void:
	bench_view = null
	if base_hud:
		base_hud.visible = true
	if controller != null and is_instance_valid(controller) and not phone.is_open:
		controller.input_blocked = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A station in your base opens its screen over the room.
func open_station(id: String) -> void:
	if base == null or (base.read_only and not base.guest_may_use(id)):
		return
	var console := base.station(id)
	if console == null:
		return
	if id == "wardrobe":
		_use_wardrobe()
		return
	hub.open_station(id, [] if base.read_only else base.also_shows(id))
	if not hub.visible:
		return
	# The screen comes up on the console itself and the view moves in to it.
	_unmount_station_screen()
	station_screen = WorldScreen.new()
	station_screen.name = "LiveScreen"
	station_screen.size = HomeBase.SCREEN_SIZE
	station_screen.viewport = hub_screen
	console.screen.add_child(station_screen)
	station_screen.focus()
	if base_hud:
		base_hud.visible = false
	if controller != null and is_instance_valid(controller):
		controller.input_blocked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The wardrobe is a mirror: you turn to it and the phone comes up on its
## Mirror app, with this glass as the mirror in first person (the dressing
## room in third, as anywhere). No screen and no flat customizer.
func _use_wardrobe() -> void:
	var glass: Node3D = base.wardrobe_mirror
	var me := _my_actor()
	if glass == null or not is_instance_valid(glass) or me == null or controller == null \
			or not is_instance_valid(controller):
		return
	_wardrobe_glass = glass
	var to := glass.global_position - me.global_position
	to.y = 0.0
	if to.length() > 0.05:
		if controller.active_view() == PlayerController.ViewMode.THIRD:
			# Third person's dressing room stands its camera out in front of
			# you: turned from the glass, it has the room to stand in (facing
			# the glass it was pressed against the wall behind it).
			controller.yaw = atan2(to.x, to.z)
		else:
			# Square to the glass, turned a touch right so it stands clear of
			# the phone's screen on the right.
			controller.yaw = atan2(-to.x, -to.z) - wardrobe_turn
		# The phone takes the hands at once (input blocked), so the body is
		# turned through its command now, not on the next free tick.
		me.cmd.yaw = controller.yaw
	controller.pitch = 0.0
	if phone.mirror_open():
		_on_mirror_changed(true)
	else:
		phone.open("mirror")


## Takes the live screen off its console and gives the view back.
func _unmount_station_screen() -> void:
	if station_screen != null and is_instance_valid(station_screen):
		station_screen.unfocus()
		station_screen.queue_free()
	station_screen = null


## Stepped away from a station: the room takes the mouse back.
func _on_station_closed() -> void:
	_unmount_station_screen()
	# The trader or the fabricator may have changed the stash and what you
	# can afford: the room shows the same stash the screen did.
	_refresh_base()
	if base_hud:
		base_hud.visible = true
	if controller != null and is_instance_valid(controller) and not phone.is_open:
		controller.input_blocked = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Between places (connecting, travelling): no world, just the passage,
## aimed at world `to` when the trip is to one (its colours), else plain.
func _show_travel(text: String, to: WorldDef = null) -> void:
	_travel_to = to
	# From this moment a world that arrives is built a slice a frame, not
	# only once the lane is up (`_fade_travel`, next process step): a trip
	# whose connection was made ahead is welcomed into the world in the same
	# frame, and Ashfront built at once was a frozen frame of seconds.
	if Look.enabled and _cover != null:
		Look.spread_dressing = true
	Look.awaited_place = to.id if to != null else ""
	_load_ahead(to)
	if _travelling and _lane != null:
		# Already between places, and the trip goes on somewhere else: the
		# lane turns toward it.
		_aim_lane()
	leave_base()
	hub.set_online_status(text)
	hub.show_travel()


## Has what a place is built from ready before you are there, on other
## threads: what every copy of its map shares worked out
## (`WorldDef.prepare_map`), the files it is dressed from loaded
## (`Look.load_ahead`) and the shaders of its materials made
## (`Look.make_kinds`). The Concourse's as soon as you are home, a world's as
## you near a gate to it or open a portal there. The Concourse's files are
## kept, since every trip leads back to it.
func _load_ahead(world: WorldDef) -> void:
	if world == null:
		return
	if not _prepared.has(world.id):
		_prepared[world.id] = true
		Look.prepare_ahead(world.id, world.prepare_map)
		Look.make_kinds(world.art_kinds())
	if Look.enabled:
		Look.load_ahead(world.id, world.art_files(), world.safe_zone)


## A trip whose place is built here in the game (a solo world, home to your
## own base): the lane runs at once and for `quick_trip` seconds, then `work`
## builds the place under it and the lane clears onto it, the same as a trip
## over the network.
func _lane_trip(text: String, to: WorldDef, work: Callable) -> void:
	_show_travel(text, to)
	_trip_work = work
	get_tree().create_timer(quick_trip).timeout.connect(_end_lane_trip)


func _end_lane_trip() -> void:
	var work := _trip_work
	_trip_work = Callable()
	if work.is_valid():
		work.call()


## Turns the lane toward where the trip goes (`_travel_to`).
func _aim_lane() -> void:
	var type: PlanetType = _travel_to.planet_type() if _travel_to != null else null
	_lane.aim(_travel_to, Look.gate_color(type))
	var mat := _cover.material as ShaderMaterial
	if mat != null:
		Look.aim_gate_transit(mat, type)


## Gear used in the base changes the loadout the same way the hub's pickers
## do: straight into the profile solo, as a request to the server online.
func _on_base_equip(slot: String, item_id: String) -> void:
	if hub.in_lobby():
		if net:
			net.equip(slot, item_id)
		return
	if item_id == "":
		Profile.unequip(slot)
	else:
		Profile.equip(slot, item_id)
	_refresh_base()


## An upgrade confirmed at its bulkhead in the base: bought from the profile
## solo, asked of the server online (which answers with a fresh account).
func _on_base_upgrade(upgrade_id: String) -> void:
	if base == null or base.read_only:
		return
	if hub.in_lobby():
		if net:
			net.buy_upgrade(upgrade_id)
		return
	var result := Profile.buy_upgrade(upgrade_id)
	if base_hud:
		base_hud.show_notice("%s is yours." % BaseUpgrades.title(upgrade_id) if result.ok else str(result.get("error", "")))
	_refresh_base()


## A change picked at the base's plan table (a room moved, a hub shape, a
## room style; `BasePlan.change`): kept in the profile solo, asked of the
## server online (which answers with a fresh account).
func _on_base_room_placed(key: String, value: String) -> void:
	if base == null or base.read_only:
		return
	if hub.in_lobby():
		if net:
			net.place_room(key, value)
		return
	var result := Profile.place_room(key, value)
	if not result.ok and base_hud:
		base_hud.show_notice(str(result.get("error", "")))
	_refresh_base()


## An armor paint picked at a stand's swatch: it goes in the look (the
## paints are cosmetic, like clothing, and travel and are checked with it),
## so the body, the stands and, online, everyone else see it.
func _on_base_paint(frame_look: String, paint: String) -> void:
	if base == null or base.read_only:
		return
	var next := Profile.appearance.duplicate(true)
	var paints: Dictionary = next.get("paints", {}).duplicate()
	if paint == "":
		paints.erase(frame_look)
	else:
		paints[frame_look] = paint
	next["paints"] = paints
	var owned := Economy.unlocked_outfits(hub.stash_items())
	Profile.set_appearance(next, owned)
	hub.character.owned = owned
	hub.character.set_appearance(Profile.appearance)
	_wear_look()
	if net != null:
		net.send_look(Profile.appearance)
	_refresh_base()


## A thruster trail picked at a rig stand's swatch: it goes in the look,
## like an armor paint (`_on_base_paint`).
func _on_base_trail(trail: String) -> void:
	if base == null or base.read_only:
		return
	var next := Profile.appearance.duplicate(true)
	if trail == "":
		next.erase("trail")
	else:
		next["trail"] = trail
	var owned := Economy.unlocked_outfits(hub.stash_items())
	Profile.set_appearance(next, owned)
	hub.character.owned = owned
	hub.character.set_appearance(Profile.appearance)
	_wear_look()
	if net != null:
		net.send_look(Profile.appearance)
	_refresh_base()


## Shows the base whatever the hub would show now.
func _refresh_base() -> void:
	# One still going up shows what changed once it stands (`_open_base`).
	_raising_stale = _raising != null
	if base and base.read_only:
		# A visitor changed their loadout at the guest locker: they wear it.
		base.wear = hub.current_loadout()
		base.suit_up()
	if base and not base.read_only:
		base.show_paints(_my_look().get("paints", {}))
		base.show_trail(_my_look().get("trail", ""))
		base.set_scrip(hub.scrip())
		base.show_gear(hub.stash_items(), hub.current_loadout(), hub.base_upgrades(), hub.base_plan())
		_tour_check()
		# A rig put on or off changes what the flying step says.
		_tour_show()


# ----------------------------------------------------------------- arena ----

## Opens the arena: the server's while online (from its lobby, or from inside
## a world such as the plaza through its arena gate), or a solo one against
## bot gladiators.
func open_arena() -> void:
	if raid is Arena or (base != null and base.read_only) or LaunchScope.holds("arena"):
		return
	if net != null:
		if raid == null and not hub.in_lobby():
			return
		leave_base()
		# Leave the lobby (or the plaza or world you are in) for the arena
		# session on the same server. Leaving the arena comes back here.
		var arena := _route(Arena.ArenaVenue.ID)
		if arena.is_empty():
			arena = [_join_address, _join_port + ARENA_PORT_OFFSET]
		_lobby_port = _join_port
		_lobby_address = _join_address
		if raid != null:
			_leave_raid()
		else:
			net.queue_free()
			net = null
		_show_travel("Entering the arena...")
		_begin_join(arena[0], arena[1], 3)
		return
	if raid != null:
		_leave_raid()
	leave_base()
	hub.close()
	var arena := Arena.new()
	arena.name = "Raid"
	raid = arena
	add_child(arena)
	# Your own loadout, but nothing leaves the stash: no gear is at risk here.
	var kit := StashRules.checkout(Profile.stash.duplicate(), Profile.loadout.duplicate(), Arena.ArenaVenue.new())
	arena.start_solo(kit, Profile.mastery.active_picks())
	_attach_player_view()


func leave_arena() -> void:
	if not raid is Arena:
		return
	var back_online := net != null and _lobby_port > 0
	_leave_raid()
	hub.refresh_gear()
	if back_online:
		_join_port = _lobby_port
		_join_address = _lobby_address
		_lobby_port = -1
		_show_travel("Leaving the arena...")
		_begin_join(_join_address, _join_port, 3)
		return
	go_home()


# ------------------------------------------------------------------ solo ----

func start_raid(world_id: String, drop := "") -> void:
	var world := Worlds.get_world(world_id)
	if world == null or raid != null or _raising_world != null or net != null or _tour_refuses(world):
		return
	# Through a squad portal: out of the base and into the world. Under the
	# lane it goes up over many frames, the lane staying over it, and is
	# `raid` only once it stands (as a base is, `_open_base`).
	leave_base()
	var fresh := world.new_raid()
	fresh.name = "Raid"
	_raising_world = fresh
	add_child(fresh)
	await fresh.raise(world, raid_seed)
	# Called off in the very frame it stood (`leave_base`): on its way out.
	if _raising_world != fresh:
		return
	raid = fresh
	_raising_world = null
	hub.close()
	# DEV MODE
	Profile.apply_dev_mode()
	raid.dev_cheats = DevMode.raid_cheats()
	# Your kit leaves the stash only now: quitting while the world went up
	# would have lost it.
	var kit := Profile.checkout_loadout(world)
	raid.start(world, raid_seed, kit, Profile.mastery.active_picks(),
			LOCAL_OWNER, Profile.renown, drop, Profile.insured_in(kit))
	raid.set_standing(raid.player, Profile.army_standing)
	_attach_player_view()
	raid.player_finished.connect(_on_solo_finished)
	raid.player_banked.connect(func(actor: Actor, _items: Array) -> void:
		if raid != null and actor == raid.player:
			_tour_event("banked"))
	_tour_check()


## The contracts held, for the watch: the server's account's online, the
## solo board's (`Profile.contracts`) solo.
func _held_contracts() -> Array[Dictionary]:
	return Contracts.held(net.account.get("contracts")) if net != null else Contracts.held(Profile.contracts_state())


## The player's chosen look, limited to the clothing they own where they are:
## the local stash solo, the server's stash in a lobby.
func _my_look() -> Dictionary:
	return Look.clean_appearance(Profile.appearance, Economy.unlocked_outfits(hub.stash_items()))


## Gives the local player's current actor a camera, controls and a HUD. Called
## again every time they drop back in, because each life is a new actor.
func _attach_player_view() -> void:
	_death_result = {}
	for old: Node in [controller, hud]:
		if old != null and is_instance_valid(old):
			old.get_parent().remove_child(old)
			old.queue_free()
	if net == null:
		# Solo: every new life wears the chosen look. Online the server sends it.
		Look.set_appearance(raid.player, _my_look())
	controller = PlayerController.new()
	# The view you had (first or third person) goes with you to each place.
	controller.view_mode = _view_mode
	controller.phone_out = phone != null and phone.held()
	controller.setup(raid.player)
	if phone != null:
		# The phone is held by this body's own hand, in every view.
		phone.set_holder(controller.actor)
	controller.sign_out_requested.connect(func() -> void: _on_sign_out_requested.call_deferred())
	controller.abandon_requested.connect(func() -> void: _on_abandon_requested.call_deferred())
	controller.redeploy_requested.connect(func() -> void: _on_redeploy_requested.call_deferred())
	controller.drop_requested.connect(func(index: int) -> void: _on_drop_requested.call_deferred(index))
	controller.toy_throw_requested.connect(_on_toy_throw_requested)
	controller.toy_hold_requested.connect(_on_toy_hold_requested)
	controller.pack_requested.connect(_on_pack_requested)
	controller.summon_requested.connect(_on_summon_requested)
	controller.store_requested.connect(_on_store_requested)
	controller.pack_drop_requested.connect(_on_pack_drop_requested)
	controller.lore_read.connect(func(object: LoreObject) -> void: _on_lore_read.call_deferred(object.id))
	controller.ping_requested.connect(_on_ping_requested)
	controller.portal_requested.connect(_on_portal_requested)
	raid.add_child(controller)
	hud = Hud.new()
	hud.setup(raid, controller)
	hud.contracts = _held_contracts()
	# War news buzzes the phone instead of scrolling over the screen.
	if phone != null:
		hud.notice_sink = phone.show_notice
	raid.add_child(hud)
	_tour_show()
	_tour_remind()
	if nameplates != null and is_instance_valid(nameplates):
		# The same world, a new life: they only need to know who you are now.
		nameplates.viewer = raid.player
		scoreboard.roster.set_me(raid.player)
		if quick_chat != null and is_instance_valid(quick_chat):
			quick_chat.viewer = raid.player
		return
	quick_chat = QuickChat.View.new()
	quick_chat.name = "QuickChat"
	quick_chat.setup(raid)
	quick_chat.muted = _has_muted
	quick_chat.heard.connect(_on_line_heard)
	raid.add_child(quick_chat)
	nameplates = NameplatesScript.new()
	nameplates.name = "Nameplates"
	nameplates.setup(raid)
	raid.add_child(nameplates)
	scoreboard = ScoreboardScript.new()
	scoreboard.name = "Scoreboard"
	scoreboard.setup(raid)
	raid.add_child(scoreboard)
	_apply_settings()
	if phone != null and phone.is_open:
		phone.close()
	if raid is Arena:
		var arena_hud := ArenaHudScript.new()
		arena_hud.name = "ArenaHud"
		arena_hud.setup(raid)
		arena_hud.leave_requested.connect(leave_arena)
		arena_hud.booth_changed.connect(_on_booth_changed)
		raid.add_child(arena_hud)
	if raid is Race:
		# Solo, the league is the local profile's (online it is the server's).
		if raid.mode == Raid.Mode.SOLO and (raid as Race).league_bank == null:
			(raid as Race).league_bank = Race.ProfileLeagueBank.new()
		race_view = RaceView.new()
		race_view.setup(raid)
		race_view.watching_changed.connect(_on_race_watching)
		race_view.league_source = phone.racing
		raid.add_child(race_view)


## Whether the player has muted the account `account_id` (online only:
## solo there is nobody else). Asked by the quick-chat lines.
func _has_muted(account_id: String) -> bool:
	return net != null and net.has_muted(account_id)


## A quick-chat line someone near said: into the phone's nearby log.
func _on_line_heard(_speaker: Actor, who: String, text: String, mine: bool) -> void:
	if phone != null and is_instance_valid(phone):
		phone.add_nearby_line("You" if mine else who, text)


## Watching a race from its desk: the character stands still and the HUD
## steps aside while the race view's chase camera follows the racers.
func _on_race_watching(on: bool) -> void:
	_show_overlays(not on)
	if controller != null and is_instance_valid(controller):
		controller.input_blocked = on or phone.is_open


## A pick on the race icon: the ghost is this view's own, the rest are
## asked of the race (the server's, online).
func _on_race_requested(action: String) -> void:
	if not raid is Race:
		return
	if action == "ghost":
		# Turns through your best, a friend's, the board leader's and none.
		var at := Race.GHOST_PICKS.find(controller.ghost_pick)
		controller.ghost_pick = Race.GHOST_PICKS[(at + 1) % Race.GHOST_PICKS.size()]
		if race_view != null and is_instance_valid(race_view):
			race_view.ghost_pick = controller.ghost_pick
		return
	(raid as Race).ask(action)


## Took up or put down a bookmaker's booth in the arena: like a station, the
## character stops, the mouse is free and the HUD steps aside.
func _on_booth_changed(open: bool) -> void:
	_show_overlays(not open)
	if controller != null and is_instance_valid(controller):
		controller.input_blocked = open or phone.is_open
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open or phone.is_open else Input.MOUSE_MODE_CAPTURED


## One solo life ended. A death keeps you in the world; leaving goes home.
func _on_solo_finished(_actor: Actor, result: Dictionary) -> void:
	if quitting:
		# The quit's countdown ended (home, or killed): saved, then gone.
		Profile.save()
		get_tree().quit()
		return
	_tour_life_ended(result)
	_sign_out_sound(result)
	_safety_net_news(result)
	_contract_news(result)
	if result.get("outcome", "") == "died" and not result.get("abandoned", false):
		_show_death(result)
		return
	_leave_by_portal(result, _go_after_solo.bind(result))


func _go_after_solo(result: Dictionary) -> void:
	# Through a portal out of the world to somewhere else: the gear is home,
	# and the trip goes on from the base as if through a portal opened there,
	# all in one ride down the lane.
	var door := str(result.get("door", ""))
	if Portal.goes_on(door):
		_leave_raid()
		hub.refresh(result)
		_lane_trip("Travelling to %s..." % Portal.title_of(door), Worlds.get_world(door),
				_home_then_portal.bind(result, door))
		return
	_show_hub(result)


## Where a portal trip to `destination` lands you: at the world's edge if
## that is what you picked for it on the watch (`Portal.landing_of`), else
## at its gate outpost. The pick is used up by the trip.
func _take_landing(destination: String) -> String:
	var drop := Raid.PORTAL_DROP
	if _portal_choice != "" and Portal.place_of(_portal_choice) == destination:
		drop = Portal.landing_of(_portal_choice)
	_portal_choice = ""
	return drop


## Home with a life's result, and on at once through a portal to `door`.
func _home_then_portal(result: Dictionary, door: String) -> void:
	await go_home(result)
	go_through_portal(door)


## A finished contract buzzes the phone with what it paid: the server's
## online, the solo board's (`Profile.contract`) solo.
func _contract_news(result: Dictionary) -> void:
	var finished: Array = result.get("contracts_finished", [])
	if not finished.is_empty() and phone != null:
		phone.show_notice("Contract done: %s   +%d scrip" % [", ".join(finished), int(result.get("contract_scrip", 0))])


## The claims office (`SafetyNets`) messages the phone with what a death's
## salvage and insurance sent home, so there is a record of it.
func _safety_net_news(result: Dictionary) -> void:
	if phone == null:
		return
	var lines: Array[String] = []
	var recalled := str(result.get("recalled", ""))
	if recalled != "":
		lines.append("Your insured %s was recalled home. The policy is spent; a new one is ready in %s."
				% [ItemDB.item_name(recalled), SafetyNets.wait_text(SafetyNets.COOLDOWN)])
	var salvaged: Array = result.get("salvaged", [])
	if not salvaged.is_empty():
		lines.append("Salvage from your %s: %s, in your stash." % [ItemDB.summarize(salvaged),
				SafetyNets.describe(result.get("salvage", []))])
	if not lines.is_empty():
		phone.add_local_message(CLAIMS_ID, CLAIMS_NAME, " ".join(lines))


func _show_death(result: Dictionary) -> void:
	_death_result = result
	_redeploy_at = Time.get_ticks_msec() + int(raid.world.redeploy_delay * 1000.0)
	if hud != null and is_instance_valid(hud):
		hud.show_death(result, raid.world.redeploy_delay)


func _is_down() -> bool:
	return raid != null and not _death_result.is_empty()


## A number key, while down: drop back in at the place with that number.
func _on_drop_requested(index: int) -> void:
	if not _is_down():
		return
	var choices := raid.drop_choices("" if net else LOCAL_OWNER)
	if index < choices.size():
		_on_redeploy_requested(choices[index].id)


## Enter, while down: drop back into the same world. `drop` is where to land
## (an id from `Raid.drop_choices`); left empty, the world picks.
func _on_redeploy_requested(drop := "") -> void:
	if not _is_down() or Time.get_ticks_msec() < _redeploy_at:
		return
	if net:
		# `joined` follows and attaches the view to the new actor.
		net.deploy(drop)
		return
	Profile.apply_dev_mode()  # DEV MODE
	var kit := Profile.checkout_loadout(raid.world)
	var actor := raid.add_player(kit, Profile.mastery.active_picks(), "You",
			LOCAL_OWNER, Profile.renown, drop, Profile.insured_in(kit))
	raid.set_standing(actor, Profile.army_standing)
	_attach_player_view()


## The player threw the toy vehicle in their hand. The world decides the rest.
func _on_toy_throw_requested(item_id: String) -> void:
	if base != null and raid == null:
		base.throw_toy(base.player, item_id)
		return
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.throw_toy(item_id)
	else:
		raid.throw_toy(raid.player, item_id)


## The player took a toy into their hand or put it back. The world shows it.
func _on_toy_hold_requested(item_id: String) -> void:
	if base != null and raid == null:
		base.hold_toy(base.player, item_id)
		return
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.hold_toy(item_id)
	else:
		raid.hold_toy(raid.player, item_id)


## The player picked a weapon in their pack on the watch. The world decides
## whether it materializes.
func _on_summon_requested(item_id: String) -> void:
	if base != null and raid == null:
		if not base.read_only and Loadout.summonable(item_id):
			_on_base_equip(Loadout.weapon_slot(item_id), item_id)
		return
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.summon(item_id)
	else:
		raid.summon(raid.player, item_id)


## The watch's store: the weapon in hand goes back into the pack. At home
## that takes it off the loadout, back onto its rack.
func _on_store_requested(item_id: String) -> void:
	if base != null and raid == null:
		if not base.read_only and Loadout.summonable(item_id):
			_on_base_equip(Loadout.weapon_slot(item_id), "")
		return
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.store(item_id)
	else:
		raid.store(raid.player, item_id)


## The pack list's drop: the world puts the item on the ground, or refuses.
func _on_pack_drop_requested(item_id: String) -> void:
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.drop(item_id)
	else:
		raid.drop_item(raid.player, item_id)


## The player pinged where they are looking, from the watch.
func _on_ping_requested() -> void:
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.ping()
	else:
		raid.ping(raid.player)


## A destination picked at the briefing room's war table: the view steps
## back and the squad portal opens, as the watch's does (in the base both
## open it inside the briefing room's way in, `HomeBase.war_portal_spot`).
func _on_war_portal(destination: String) -> void:
	if bench_view != null and is_instance_valid(bench_view):
		bench_view.leave()
	if base != null and is_instance_valid(base):
		_on_portal_requested(destination)


## The player picked a destination on the watch's portal icon: a squad
## portal opens in front of them, if this is a safe space. In your base the
## base opens it; in a world the world's authority does.
func _on_portal_requested(destination: String) -> void:
	_portal_choice = destination
	destination = Portal.place_of(destination)
	var why := ""
	if _tour_refuses(Worlds.get_world(destination)):
		return
	_load_ahead(Worlds.get_world(destination))
	if raid == null and base != null:
		why = base.open_portal(destination)
		if why == "" and destination != Portal.PLAZA and net != null and is_instance_valid(net) and base.portal != null:
			# Whoever is in your base with you sees it open and may follow.
			net.share_base_portal(destination, base.portal.transform)
		if base_hud:
			base_hud.show_notice(why if why != "" else "Portal to %s open. Walk through it." % Portal.title_of(destination))
		return
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.open_portal(destination)
	else:
		why = raid.open_portal(raid.player, destination)
		if why != "":
			raid.player.notice.emit(why)


## Walked into an open squad portal to `destination`: through the ring you
## stepped into (the nearest one going there), then on.
func walk_through_portal(destination: String) -> void:
	go_through_portal(destination, _ring_to(destination))


## The open squad portal to `destination` nearest you, within a few steps, or
## null. In your base that is the base's; in a world, any the raid keeps.
func _ring_to(destination: String) -> Portal:
	var rings: Array = raid.portals if raid != null else ([base.portal] if base != null else [])
	# Signed out online, the server has taken your body: it may be freed.
	var me: Variant = raid.player if raid != null else (base.player if base != null else null)
	var from := Vector3.INF
	if is_instance_valid(me) and (me as Actor).is_inside_tree():
		from = (me as Actor).global_position
	elif get_viewport().get_camera_3d() != null:
		from = get_viewport().get_camera_3d().global_position
	var best: Portal = null
	var best_gap := 5.0
	for found: Variant in rings:
		if not is_instance_valid(found) or (found as Portal).destination != destination:
			continue
		var gap := (found as Portal).global_position.distance_to(from)
		if gap < best_gap:
			best_gap = gap
			best = found
	return best


## The way in through the squad portal `ring`, then `go`.
func _plunge_ring(ring: Portal, to: WorldDef, go: Callable) -> void:
	_plunge(ring.surface.global_position, ring.ring_radius, to, go, ring.surface)


## The end of a life that leaves the world: `go`, by way of a portal. A
## finished sign-out goes through the ring it was opened with, or else one
## opens in front of you and takes you after a beat (`sign_out_beat`). A life
## given up (`Raid.abandon`) is a death, with no portal: only the beat.
func _leave_by_portal(result: Dictionary, go: Callable) -> void:
	if _through_sign_out_ring(result, go):
		return
	var to := _sign_out_leads(result)
	var ring: Variant = _open_way_out(to) if result.get("outcome", "") == "left" else null
	await get_tree().create_timer(sign_out_beat).timeout
	if is_instance_valid(ring) and raid != null and raid.is_ancestor_of(ring):
		_plunge_ring(ring, _lane_world(to), go)
	else:
		go.call()


## A sign-out that ended with the portal it was started through standing
## open for you: the way in plays through that ring, then `go`. One on to
## somewhere else ends as you walk into it; one home ends with its countdown,
## so it counts only near by and in view. False when it ended any other way.
func _through_sign_out_ring(result: Dictionary, go: Callable) -> bool:
	var door := str(result.get("door", ""))
	if result.get("outcome", "") != "left" or not Portal.is_place(door):
		return false
	var ring := _ring_to(door)
	if ring == null or (door == Portal.HOME and not _in_view(ring)):
		return false
	_plunge_ring(ring, _lane_world(door), go)
	return true


## The world the lane shows on the way to a portal's `destination` (null for
## home and the arena).
func _lane_world(destination: String) -> WorldDef:
	return Worlds.social_world() if destination == Portal.PLAZA else Worlds.get_world(destination)


## Whether `ring` stands open to you ahead of the camera, or round you.
func _in_view(ring: Portal) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not ring.usable:
		return false
	var gap := ring.global_position - camera.global_position
	gap.y = 0.0
	var ahead := -camera.global_basis.z
	ahead.y = 0.0
	return gap.length() < 0.5 or gap.normalized().dot(ahead.normalized()) > 0.6


## Where a finished sign-out takes you, as a portal's destination: where its
## door led, else the plaza of the server you are on, else home. The same
## answer `_return_to_lobby` and `_go_after_solo` act on.
func _sign_out_leads(result: Dictionary) -> String:
	var door := str(result.get("door", ""))
	var was_safe := raid != null and raid.world.safe_zone
	if not was_safe and Portal.goes_on(door) and (net == null or not _onward_route(door).is_empty()):
		return door
	if net != null and not was_safe and _plaza_port >= 0 and door != Portal.HOME:
		return Portal.PLAZA
	return Portal.HOME


## Opens the portal a finished sign-out leaves by in front of you, for your
## eyes only: the sign-out is settled, and it sends nobody anywhere. You wait
## for it where you are, held up if you were flying or riding. Null without a
## camera or art (headless).
func _open_way_out(to: String) -> Portal:
	var camera := get_viewport().get_camera_3d()
	if raid == null or camera == null or not Look.enabled:
		return null
	if controller != null and is_instance_valid(controller):
		controller.input_blocked = true
	var space := raid.get_world_3d().direct_space_state
	var eye := camera.global_position
	var feet := eye.y - 1.6
	var reach := 2.6
	# Signed out online, the server has taken your body: it may be freed.
	var me: Variant = raid.player
	if is_instance_valid(me) and (me as Actor).is_inside_tree():
		var body := me as Actor
		eye = body.get_eye_position()
		feet = body.global_position.y
		body.protected_left = maxf(body.protected_left, 10.0)
		var ride: Variant = body.vehicle
		if is_instance_valid(ride):
			reach = 5.0
			(ride as Node).set_physics_process(false)
		if is_instance_valid(ride) or not body.is_on_floor():
			body.velocity = Vector3.ZERO
			body.set_physics_process(false)
	else:
		var down := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.DOWN * 4.0, Actor.LAYER_WORLD)
		var hit := space.intersect_ray(down)
		if not hit.is_empty():
			feet = hit.position.y
	var at := Portal.spot(space, eye, -camera.global_basis.z, feet, reach)
	return raid.show_portal(to, at, true, 0.0, "", 0.6)


## Walked through a squad portal: off to `destination` (a world id or the
## arena's), landing at its gate outpost (`Raid.PORTAL_DROP`). From your own
## base solo that starts the world here; online it deploys on the server,
## by way of that world's session when it is another one. `Portal.PLAZA`
## goes out of your base the way its door does, and `Portal.HOME` from the
## plaza goes home the way its lift does. (A portal home out in a
## world is a sign-out, which ends in `_return_to_lobby`.) Given the `ring`
## you walked into, a trip that can go plays its way in first, through that
## ring (`_plunge`); a refused one plays none.
func go_through_portal(destination: String, ring: Portal = null) -> void:
	var again := go_through_portal.bind(destination)
	if destination == Portal.PLAZA:
		if raid == null and base != null and not base.read_only:
			if ring != null:
				_plunge_ring(ring, Worlds.social_world(), _on_base_door.bind(true))
			else:
				# Already between places (`_home_then_portal`): no door to
				# walk up to under the lane.
				_on_base_door(true)
		return
	if destination == Portal.HOME:
		if net != null and raid != null and raid.world.safe_zone and not _home_route().is_empty():
			if ring != null:
				_plunge_ring(ring, null, again)
			else:
				open_home_base()
		return
	if destination == Arena.ArenaVenue.ID:
		if ring != null and not LaunchScope.holds("arena"):
			_plunge_ring(ring, null, again)
		else:
			open_arena()
		return
	var world := Worlds.get_world(destination)
	if world == null or world.safe_zone or _tour_refuses(world):
		return
	var lobby := net != null and raid == null and hub.in_lobby() and net.world_id == destination
	var way := _route(destination) if net != null and not lobby else []
	var goes := (raid == null and base != null and not base.read_only) if net == null else (lobby or not way.is_empty())
	if goes and ring != null:
		_plunge_ring(ring, world, again)
		return
	var drop := _take_landing(destination)
	if net == null:
		if goes:
			_lane_trip("Travelling to %s..." % world.display_name, world, start_raid.bind(destination, drop))
		return
	if lobby:
		# Your base is this world's lobby: down the lane from it, as through
		# a gate (a refusal brings you back, `lobby_error`).
		_gate_deploy = true
		_show_travel("Travelling to %s..." % world.display_name, world)
		net.deploy(drop)
		_expect_arrival()
		return
	if way.is_empty():
		var why := "%s is not running on this server." % world.display_name
		if base_hud:
			base_hud.show_notice(why)
		elif plaza_view:
			plaza_view.show_notice(why)
		return
	_gate_deploy = true
	_portal_deploy = true
	_portal_drop = drop
	if raid != null:
		_leave_raid()
	else:
		net.queue_free()
		net = null
	_show_travel("Travelling to %s..." % world.display_name, world)
	_begin_join(way[0], way[1], 3)


## The player asked to pack the vehicle they are looking at onto their watch.
func _on_pack_requested() -> void:
	if base != null and raid == null:
		base.pack_vehicle(base.player)
		return
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if net:
		net.pack_vehicle()
	else:
		raid.pack_vehicle(raid.player)


## L: alive, start or cancel a sign-out. Down, go home.
func _on_sign_out_requested() -> void:
	if raid == null or raid.player == null or not is_instance_valid(raid.player):
		return
	if raid is Arena:
		leave_arena()
		return
	if _is_down():
		if net:
			_return_to_lobby(_death_result)
		else:
			_show_hub(_death_result)
		return
	var signing_out := raid.sign_out_progress(raid.player) >= 0.0
	if net:
		net.sign_out(not signing_out)
	elif signing_out:
		raid.cancel_sign_out(raid.player)
	else:
		raid.begin_sign_out(raid.player)


## The watch's Abandon was held: this life ends where it stands, as a death
## (`Raid.abandon`), and the game goes straight home.
func _on_abandon_requested() -> void:
	if raid == null or raid.player == null or not is_instance_valid(raid.player) or _is_down():
		return
	if net:
		net.abandon()
	else:
		raid.abandon(raid.player)


func _show_hub(result: Dictionary) -> void:
	_leave_raid()
	hub.refresh(result)
	_lane_trip("Going home...", null, go_home.bind(result))


func _leave_raid() -> void:
	close_shop()
	_death_result = {}
	controller = null
	hud = null
	nameplates = null
	scoreboard = null
	quick_chat = null
	if net:
		_take_down(net, RAID_PIECES + 1)
		net = null
		raid = null
	elif raid:
		_take_down(raid, RAID_PIECES)
		raid = null


## How far down a raid and a base are taken apart (`_take_down`): a crowd's
## people and a map's buildings stand three levels under their raid, a base's
## furniture two under it.
const RAID_PIECES := 3
const BASE_PIECES := 2
## Milliseconds a step of clearing away what is left of them takes.
var clear_ms := 1.5
## What is left of them: [a piece out of the tree, how many levels under it
## are still to be freed on their own] each, the last first.
var _left_over: Array[Array] = []
var _clearing := false


## Takes down a place you have gone from. The Concourse is over ten thousand
## nodes, and freeing them in one go held the first frame of the lane for
## about 150 ms. So it leaves the world whole, and what runs it goes at once,
## while the people and pieces standing `deep` levels down are freed a few at
## a time between the next place's building steps (`Look.breathe`). With no
## art (headless) it all just goes.
func _take_down(place: Node, deep: int) -> void:
	if not Look.enabled or _cover == null:
		place.queue_free()
		return
	# Once whatever is running now, maybe a signal of its own, is done.
	_come_apart.call_deferred(place.get_instance_id(), deep)


func _come_apart(id: int, deep: int) -> void:
	var place := instance_from_id(id) as Node
	if place == null:
		return
	for crowd in get_tree().get_nodes_in_group("crowd"):
		if place.is_ancestor_of(crowd):
			for body: Node in crowd.call("gone"):
				_left_over.append([body, 0])
	if place.get_parent() != null:
		place.get_parent().remove_child(place)
	_shed(place, deep)
	place.free()
	if not _clearing:
		_clear_left_over()


## Hands `node`'s children over to be freed on their own, and theirs in turn,
## down to `deep` levels under it.
func _shed(node: Node, deep: int) -> void:
	# All asked for at once: Godot sorts them again after each one that goes.
	var children := node.get_children()
	for i in range(children.size() - 1, -1, -1):
		node.remove_child(children[i])
		_left_over.append([children[i], deep - 1])


func _clear_left_over() -> void:
	_clearing = true
	# Materials looked at already: the pieces share most of theirs.
	var seen := {}
	while not _left_over.is_empty():
		if not await Look.breathe(self):
			return
		var until := Time.get_ticks_usec() + int(clear_ms * 1000.0)
		while not _left_over.is_empty() and Time.get_ticks_usec() < until:
			_free_left_over(seen)
	_clearing = false


## Frees the next piece, or has it come apart in turn. With `seen` the
## shaders it was drawn with stay, for the next place that has the same.
func _free_left_over(seen: Variant = null) -> void:
	var last: Array = _left_over.pop_back()
	# Some go with another piece whose script looks after them.
	if not is_instance_valid(last[0]):
		return
	var piece: Node = last[0]
	if int(last[1]) > 0 and piece.get_child_count() > 0:
		_left_over.append([piece, 0])
		_shed(piece, last[1])
	else:
		if seen != null:
			Look.MaterialKinds.keep(piece, seen)
		piece.free()


# ----------------------------------------------------------------- phone ----

func _setup_phone() -> void:
	GameSettings.ensure_loaded()
	phone = PhoneScript.new()
	phone.name = "Phone"
	add_child(phone)
	if DisplayServer.get_name() != "headless":
		phone.faces.path = "user://phone_faces.json"
	phone.opened_changed.connect(_on_phone_opened)
	phone.settings_changed.connect(_apply_settings)
	phone.dev_mode_changed.connect(_on_dev_mode_changed)  # DEV MODE
	phone.quit_requested.connect(quit_game)
	phone.quit_note_for = quit_note
	# Closing the window quits the same way, so a solo life's gear is never
	# thrown away by the close button (`quit_game`).
	get_tree().auto_accept_quit = false
	phone.set_wardrobe(hub.character)
	phone.mirror_changed.connect(_on_mirror_changed)
	phone.dressing_dragged.connect(_on_dressing_dragged)
	phone.held_changed.connect(_on_phone_held)
	phone.preview_changed.connect(_on_phone_preview)
	phone.tour_requested.connect(_on_tour_requested)
	phone.host_requested.connect(_go_online_from_phone.bind(""))
	phone.join_requested.connect(_go_online_from_phone)
	phone.recover_requested.connect(func(address: String, code: String) -> void:
		_recovery_code = code
		_go_online_from_phone(address)
		if net == null:
			_recovery_code = "")
	phone.join_world_requested.connect(join_world)
	phone.muster_walk_requested.connect(walk_to_muster)
	phone.leave_server_requested.connect(_leave_from_phone)
	phone.update_restart_requested.connect(_restart_for_update)
	phone.update_hold = _away_from_quiet
	hub.online_status_changed.connect(phone.set_link_status)
	bug_report = BugReportScript.new()
	bug_report.name = "BugReport"
	add_child(bug_report)
	bug_report.finished.connect(func(ok: bool, note: String) -> void: phone.set_report_status(note, ok))
	phone.report_requested.connect(func(text: String) -> void: bug_report.send(text, report_context()))
	# Crash and error reports (`CrashReport`) carry the same plain facts.
	CrashReport.context_source = report_context
	# DEV MODE: the dev tools' keys (performance capture, bug snapshot).
	dev_tools = DevToolsScript.new()  # DEV MODE
	dev_tools.name = "DevTools"  # DEV MODE
	dev_tools.context_source = report_context  # DEV MODE
	dev_tools.body_source = func() -> Variant: return controller.actor if controller != null and is_instance_valid(controller) else null  # DEV MODE
	dev_tools.notice.connect(_dev_notice)  # DEV MODE
	add_child(dev_tools)  # DEV MODE
	phone.console_command.connect(_run_console)  # DEV MODE


## DEV MODE: a command typed on the phone's Console app.
func _run_console(line: String) -> void:
	var body: Actor = controller.actor if controller != null and is_instance_valid(controller) else null
	phone.add_console_lines(DevConsole.run(line, raid, body, net != null, self))


## DEV MODE: the console's `range`: from your own base solo, down the lane to
## the Test Range (`WorldDef.dev_only`, never offered to players), or with
## `space` to the space sandbox. False where it cannot go.
func open_test_range(id := "range") -> bool:
	var world := Worlds.get_world(id)
	if world == null or net != null or raid != null or base == null or base.read_only:
		return false
	_lane_trip("Travelling to %s..." % world.display_name, world, start_raid.bind(world.id))
	return true


## DEV MODE: a dev tool's line, on whichever HUD is up.
func _dev_notice(text: String) -> void:
	if raid != null and hud != null and is_instance_valid(hud):
		hud.notify(text)
	elif base_hud != null and is_instance_valid(base_hud):
		base_hud.show_notice(text, 8.0)
	print(text)


## What a bug report says about where the player is and what they were
## doing (`BugReport`): plain values, never anything secret.
func report_context() -> Dictionary:
	var context := {}
	if raid != null and raid.world != null:
		context["place"] = "%s (%s)" % [raid.world.display_name, raid.world.id]
	elif base != null:
		context["place"] = "someone else's base" if base.read_only else "home base"
	else:
		context["place"] = "travelling"
	context["online"] = ("on " + phone.link_where) if net != null and phone.link_where != "" \
			else ("online" if net != null else "solo")
	var body: Actor = controller.actor if controller != null and is_instance_valid(controller) else null
	if body != null and is_instance_valid(body):
		var at := body.global_position
		context["position"] = "%.1f, %.1f, %.1f" % [at.x, at.y, at.z]
		context["view"] = "third person" if controller.is_third_person() else "first person"
		context["health"] = "%d / %d" % [int(body.health.health), int(body.health.max_health)]
	context["fps"] = "%d" % int(Engine.get_frames_per_second())
	if raid != null and raid.war != null:
		context["war"] = "%.2f" % raid.war.intensity
	if raid != null and raid.weather != null and raid.weather.active() and body != null and is_instance_valid(body):
		context["storm"] = "%s, %.2f here" % [raid.weather.kind, raid.weather.strength_at(body.global_position)]
	var life := _last_life_line()
	if life != "":
		context["last_life"] = life
	return context


## The newest line the life log wrote here (solo lives only: online the
## server keeps them), or "".
func _last_life_line() -> String:
	var dir := LifeLog.directory
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		return ""
	var newest := ""
	for name in DirAccess.get_files_at(dir):
		var path := dir.path_join(name)
		if newest == "" or FileAccess.get_modified_time(path) > FileAccess.get_modified_time(newest):
			newest = path
	if newest == "":
		return ""
	var lines := FileAccess.get_file_as_string(newest).strip_edges().split("\n")
	return lines[lines.size() - 1] if not lines.is_empty() else ""


## Hands on the phone: the character stops, raises it (everyone sees) and the
## mouse is free. Putting it away in a raid takes the mouse back.
func _on_phone_opened(open: bool) -> void:
	if controller != null and is_instance_valid(controller):
		# A station screen still open behind the phone keeps the mouse.
		var arena_hud := raid.get_node_or_null("ArenaHud") if raid != null else null
		var screen_open: bool = hub.station != "" or shop_view != null or bench_view != null \
				or (arena_hud != null and arena_hud.booth_open)
		controller.input_blocked = open or screen_open
		controller.phone_out = phone.held() if phone != null else open
		if phone != null:
			phone.set_holder(controller.actor)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open or screen_open else Input.MOUSE_MODE_CAPTURED


## Something left to read out in the world was read (`LoreObject`): kept in
## the profile, its lamp goes out, and the phone comes up with its words.
func _on_lore_read(id: String) -> void:
	if phone == null or phone.is_open or Lore.find(id).is_empty():
		return
	if Profile.find_lore(id):
		get_tree().call_group(LoreObject.GROUP, "mark_read", id)
	phone.read_note(id)


## The phone went down to look in the mirror, or came back up: the hand
## follows (`ActorCommand.phone`, so everyone sees it); the phone stays
## open, so the character still stands and the mouse stays free.
func _on_phone_held(held: bool) -> void:
	if controller != null and is_instance_valid(controller):
		controller.phone_out = held


## A view setting's slider is dragged on the phone: the view shows itself
## as it really is meanwhile, so the change is seen live.
func _on_phone_preview(on: bool) -> void:
	if controller != null and is_instance_valid(controller):
		controller.phone_preview = on


# ---------------------------------------------------- new player's tour ----
# A handler messages a new player step by step on the phone (`Onboarding`),
# and the step's objective sits on the watch card and the visor. Each step
# finishes on the action itself; this section reports the actions
# (`_tour_event`) and what is already true (`_tour_check`). It is only a
# view of the player's progress and never changes a rule of the game. Dev
# mode never runs it.

## The key the tour's pop-ups go under on the phone (`Phone.show_notice`).
const TOUR_NOTICE := "tour"
## How long a rig must hold the player up, without landing, to count as
## having flown (s): longer than a stray hop, well short of overheating.
var tour_fly_time := 1.0
var _tour_flown := 0.0


## True while the tour runs here (never in dev mode).
func _tour_running() -> bool:
	return Onboarding.is_active(Profile.onboarding) and not DevMode.active()  # DEV MODE


func _tour_names() -> Dictionary:
	return Onboarding.names(PhoneScript.key_name("check_wrist"), PhoneScript.key_name("weapon_1"),
			PhoneScript.key_name("jump"), PhoneScript.key_name("sprint"))


func _tour_has_messages() -> bool:
	return phone != null and phone.local_messages.any(func(m: Dictionary) -> bool:
		return m.from == Onboarding.HANDLER_ID)


## Puts the handler's messages so far on the phone (they are not saved, only
## how far the tour got) and buzzes the current objective. Does nothing if
## they are there already or the tour is not running.
func _tour_start() -> void:
	if phone == null or not _tour_running() or _tour_has_messages():
		return
	var names := _tour_names()
	var texts := Onboarding.messages(Profile.onboarding, names)
	for text in texts:
		phone.add_local_message(Onboarding.HANDLER_ID, Onboarding.HANDLER_NAME, text, "", true)
	# Only the newest is unread.
	phone.read_upto[Onboarding.HANDLER_ID] = texts.size() - 1
	phone.refresh(false)
	_tour_remind()


## The player did `event` (see `Onboarding.notify`).
func _tour_event(event: String) -> void:
	if _tour_running() and Onboarding.notify(Profile.onboarding, event):
		_tour_settle()
		_tour_moved()


## Passes every step whose action is already done: gear on, standing in the
## plaza, a contract held, out in a world. A later step already done passes
## the ones before it too (`Onboarding.catch_up`), so leaving the base before
## the test lane never leaves its step stuck on the visor.
func _tour_check() -> void:
	if _tour_running() and _tour_settle():
		_tour_moved()


## Feeds the tour what is true now until it stops moving. True if it moved.
func _tour_settle() -> bool:
	var moved := false
	var again := true
	while again and _tour_running():
		again = false
		for fact in _tour_facts():
			if Onboarding.catch_up(Profile.onboarding, fact):
				moved = true
				again = true
	return moved


func _tour_facts() -> Array[String]:
	var facts: Array[String] = []
	var kit := hub.current_loadout()
	for slot: String in ["primary", "sidearm", "melee"]:
		if str(kit.get(slot, "")) != "":
			facts.append("equipped")
			break
	if raid != null and is_instance_valid(raid) and raid.world != null and raid.world.safe_zone:
		facts.append("plaza")
	if not _held_contracts().is_empty():
		facts.append("contract")
	if _out_in_a_world():
		facts.append("deployed")
	return facts


## True while in a world where gear is at risk (not the plaza or the arena).
func _out_in_a_world() -> bool:
	return raid != null and is_instance_valid(raid) and raid.world != null and not raid.world.safe_zone \
			and raid.world.gear_at_risk and not (raid is Arena)


## The tour moved on: saved, the handler sends the next step (or the
## goodbye) and the objective changes.
func _tour_moved() -> void:
	Profile.save()
	var names := _tour_names()
	if Onboarding.is_active(Profile.onboarding):
		if not _tour_has_messages():
			_tour_start()
		else:
			phone.add_local_message(Onboarding.HANDLER_ID, Onboarding.HANDLER_NAME,
					Onboarding.fill(Onboarding.current(Profile.onboarding).message, names), "", true)
			_tour_remind()
	elif Profile.onboarding.get("state", "") == Onboarding.DONE and phone != null:
		phone.add_local_message(Onboarding.HANDLER_ID, Onboarding.HANDLER_NAME,
				Onboarding.fill(Onboarding.DONE_MESSAGE, names), "", true)
		phone.show_notice("%s: %s" % [Onboarding.HANDLER_NAME, Onboarding.fill(Onboarding.DONE_TITLE, names)],
				-1.0, TOUR_NOTICE, true)
	_tour_show()


## Pops up the step the tour is on ("Handler: <objective>"), ahead of other
## news, in place of the step before it if that was still up or waiting
## (`Phone.show_notice`'s key): a step already done is never told.
func _tour_remind() -> void:
	if phone == null:
		return
	if not _tour_running():
		phone.drop_notice(TOUR_NOTICE)
		return
	Sfx.play("phone_buzz")
	phone.show_notice("%s: %s" % [Onboarding.HANDLER_NAME, Onboarding.objective(Profile.onboarding, _tour_names())],
			-1.0, TOUR_NOTICE, true)


## A life ended: a sign-out from a world counts as getting loot home.
## A finished sign-out chimes as you go home (a death has its own sound,
## heard where the body fell).
func _sign_out_sound(result: Dictionary) -> void:
	if result.get("outcome", "") == "left":
		Sfx.play("sign_out_done")


func _tour_life_ended(result: Dictionary) -> void:
	if result.get("outcome", "") == "left" and _out_in_a_world():
		_tour_event("banked")


## The objective on whichever HUD is up, what to press for a step with
## nothing to walk to (on the line under the crosshair), the guide's light
## and the phone's Settings button.
func _tour_show() -> void:
	var names := _tour_names()
	var line := Onboarding.objective(Profile.onboarding, names) if _tour_running() else ""
	var hint := Onboarding.hint(Profile.onboarding, names) if _tour_running() else ""
	if Onboarding.mark(Profile.onboarding, names) == "rig" and not _tour_wears_rig():
		hint = ""
	if hud != null and is_instance_valid(hud):
		hud.objective = line
		hud.tour_hint = hint
	if base_hud != null and is_instance_valid(base_hud):
		base_hud.objective = line
		base_hud.tour_hint = hint
	if phone != null:
		phone.tour_running = _tour_running()
	if plaza_view != null and is_instance_valid(plaza_view):
		var closed: Array = []
		if _tour_running():
			for world in Worlds.raid_worlds():
				if Onboarding.locks(Profile.onboarding, world):
					closed.append(world.id)
		plaza_view.tour_closed = closed
	# Look again for what the guide points at.
	_tour_guide_look = 0.0


## Where the player is now: the base or the world, or null between places.
func _tour_place() -> Node3D:
	if raid != null and is_instance_valid(raid):
		return raid
	if base != null and is_instance_valid(base) and not base.read_only:
		return base
	return null


## True (and the handler says why, on the phone) if the tour keeps `world`
## closed: a full-loot world before the tour is finished or skipped
## (`Onboarding.locks`). Dev mode never runs the tour, so never locks.
func _tour_refuses(world: WorldDef) -> bool:
	if world == null or not _tour_running() or not Onboarding.locks(Profile.onboarding, world):
		return false
	if phone != null:
		Sfx.play("phone_buzz")
		phone.show_notice("%s: %s" % [Onboarding.HANDLER_NAME, Onboarding.fill(Onboarding.LOCKED_MESSAGE, _tour_names())],
				-1.0, "tour_locked", true)
	return true


## The player's own body where they are, or null.
func _tour_body() -> Actor:
	var place := _tour_place()
	if place == raid and place != null:
		return raid.player
	if place == base and place != null:
		return base.player
	return null


func _tour_wears_rig() -> bool:
	return str(hub.current_loadout().get("rig", "")) != ""


## Reports "flew" once a rig has held the player up for `tour_fly_time`.
func _tour_flight_tick(delta: float) -> void:
	var body := _tour_body() if _tour_running() else null
	if body == null or not is_instance_valid(body) or body.is_on_floor():
		_tour_flown = 0.0
		return
	var rig := body.flight
	if rig.is_thrusting or rig.is_hovering or rig.is_skimming or rig.is_gliding:
		_tour_flown += delta
		if _tour_flown >= tour_fly_time:
			_tour_event("flew")


## Keeps the guide's light over what the current step points at
## (`Onboarding.mark`), looked for again every `TourGuide.LOOK_EVERY`, and
## takes it away when there is nothing (no tour, nothing to walk to, or the
## thing is not in this place).
func _tour_guide_tick(delta: float) -> void:
	var place := _tour_place()
	var body := _tour_body()
	var running := _tour_running() and place != null and body != null and is_instance_valid(body)
	if not running:
		_drop_tour_guide()
		return
	_tour_guide_look -= delta
	if _tour_guide_look <= 0.0 or _tour_guide == null or not is_instance_valid(_tour_guide):
		_tour_guide_look = TourGuide.LOOK_EVERY
		var route := _tour_route(Onboarding.mark(Profile.onboarding, _tour_names()), place)
		var at: Variant = _tour_mark_at(route[0], place, body)
		if at == null:
			_drop_tour_guide()
			return
		if _tour_guide == null or not is_instance_valid(_tour_guide) or _tour_guide.get_parent() != place:
			_drop_tour_guide()
			_tour_guide = TourGuide.new()
			_tour_guide.name = "TourGuide"
			place.add_child(_tour_guide)
		_tour_guide.target = at
		_tour_guide.text = route[1]
	_tour_guide.follow(body.global_position, delta)


func _drop_tour_guide() -> void:
	if _tour_guide != null and is_instance_valid(_tour_guide):
		_tour_guide.queue_free()
	_tour_guide = null


## Where the guide goes for `mark` from `place`, and what it says:
## [mark, words]. A step done out in a world, seen from where that world is
## not, leads the way there: from the base to its way out, and from a safe
## zone to the gentle world's gate (a save left on "bank" at home, Caleb's
## "the markers don't show"), with the step and that leg written over it.
func _tour_route(mark: String, place: Node3D) -> Array:
	var names := _tour_names()
	var objective := Onboarding.objective(Profile.onboarding, names)
	var out_there := mark == "depot" or mark.begins_with("portal:")
	if place == base and out_there:
		return ["door", "%s\nOut to %s first" % [objective, names.plaza]]
	if place == base and mark == "lane" and base.lane_targets.is_empty() and not base.targets.is_empty():
		return [mark, "Hit a target on the firing range"]
	var safe := place == raid and raid != null and raid.world != null and raid.world.safe_zone
	if safe and mark == "depot" and str(names.gentle_id) != "":
		return ["portal:world:%s" % names.gentle_id, "%s\nThrough the gate to %s" % [objective, names.gentle]]
	return [mark, objective]


## Where in `place` the step's `mark` is (see `Onboarding.STEPS`), or null
## when it is not there: a weapon on show not on yet, the test lane's
## plates, a flight rig on show while none is worn, the base's way out, a safe zone's portal by destination, or the
## depot or gate outpost nearest `body`.
func _tour_mark_at(mark: String, place: Node3D, body: Actor) -> Variant:
	if mark == "":
		return null
	if place == base:
		match mark:
			"gear":
				# Gear the player owns first (the welcome crate's rifle the
				# handler names), else any weapon on show.
				var owned := hub.stash_items()
				var fallback: Variant = null
				for display in base.displays:
					if is_instance_valid(display) and not display.equipped \
							and display.slot in ["primary", "sidearm", "melee"]:
						if display.item_id in owned:
							return display.global_position
						if fallback == null:
							fallback = display.global_position
				return fallback
			"lane":
				# The starter bunker's test lane, or once the firing range is
				# built (which clears the lane) the range's targets: a hit on
				# either finishes the step.
				var plates: Array = base.lane_targets.filter(func(target: Variant) -> bool:
					return is_instance_valid(target))
				if plates.is_empty():
					plates = base.targets.filter(func(target: Variant) -> bool:
						return is_instance_valid(target))
				if not plates.is_empty():
					return (plates[plates.size() / 2] as Node3D).global_position
			"rig":
				if not _tour_wears_rig():
					for display in base.displays:
						if is_instance_valid(display) and display.slot == "rig":
							return display.global_position
			"door":
				if base.door != null and is_instance_valid(base.door):
					return base.door.global_position
		return null
	if mark.begins_with("portal:"):
		var destination := mark.trim_prefix("portal:")
		for node in get_tree().get_nodes_in_group("portal"):
			if node is Node3D and place.is_ancestor_of(node) and str(node.get_meta("destination", "")) == destination:
				return (node as Node3D).global_position
		return null
	if mark == "depot":
		var best: Variant = null
		var best_d := INF
		for group: String in ["depot", "outpost"]:
			for node in get_tree().get_nodes_in_group(group):
				if node is Node3D and place.is_ancestor_of(node):
					var d := body.global_position.distance_squared_to((node as Node3D).global_position)
					if d < best_d:
						best_d = d
						best = (node as Node3D).global_position
		return best
	return null


## The phone's Settings asked to skip the tour or play it again.
func _on_tour_requested(action: String) -> void:
	match action:
		"skip":
			if not Onboarding.is_active(Profile.onboarding):
				return
			Onboarding.skip(Profile.onboarding)
			Profile.save()
			phone.add_local_message(Onboarding.HANDLER_ID, Onboarding.HANDLER_NAME, Onboarding.SKIP_MESSAGE)
		"replay":
			Onboarding.restart(Profile.onboarding)
			Profile.save()
			phone.clear_local_messages(Onboarding.HANDLER_ID)
			_tour_start()
			_tour_check()
	_tour_show()


# ---------------------------------------------------------------- mirror ----

## The local player's character wherever they stand: a world, or the home base.
func _my_actor() -> Actor:
	if raid != null and is_instance_valid(raid) and raid.player != null and is_instance_valid(raid.player):
		return raid.player
	if base != null and is_instance_valid(base) and base.player != null and is_instance_valid(base.player):
		return base.player
	return null


## The phone's Mirror app came up or went away. Up, first person gets a
## mirror standing in front of the player, wherever they are, and third
## person a dressing room (Caleb's pick): the camera swings round in front
## of the character (`PlayerController.dressing_room`) with the phone's
## hologram beside them. Either way a soft light stands in front so the
## outfit is seen whatever the sun is doing (`dressing_light`). It goes
## when the app or the phone does.
func _on_mirror_changed(up: bool) -> void:
	_put_away_mirror()
	if not up:
		_wardrobe_glass = null
		# Whatever was being tried on comes off with the mirror.
		hub.character.set_try_ons(false)
	var me := _my_actor()
	if not up or me == null or me.is_dead or controller == null or not is_instance_valid(controller) \
			or controller.actor != me:
		phone.set_mirror_up(false)
		return
	_show_aim(false)
	_dressing_light = _make_dressing_light(me)
	if controller.active_view() == PlayerController.ViewMode.THIRD:
		controller.dressing_room = true
		controller.dressing_turn = 0.0
		phone.dressing = true
		phone.set_mirror_up(false)
		phone.refresh()
		return
	# Level the gaze so the glass is in view. The camera mode stays as it is.
	controller.pitch = clampf(controller.pitch, -0.15, 0.05)
	if _wardrobe_glass != null and is_instance_valid(_wardrobe_glass) and _wardrobe_glass.is_inside_tree() \
			and _wardrobe_glass.global_position.distance_to(me.global_position) < 4.0:
		controller.phone_mirror = _wardrobe_glass
		phone.set_mirror_up(true)
		return
	mirror = MirrorScript.new()
	mirror.name = "Mirror"
	mirror.setup(me, controller.camera)
	me.get_parent().add_child(mirror)
	controller.phone_mirror = mirror
	phone.set_mirror_up(true)


func _put_away_mirror() -> void:
	if mirror != null and is_instance_valid(mirror):
		mirror.queue_free()
	mirror = null
	if _dressing_light != null and is_instance_valid(_dressing_light):
		_dressing_light.queue_free()
	_dressing_light = null
	if phone != null:
		phone.dressing = false
	if controller != null and is_instance_valid(controller):
		controller.phone_mirror = null
		controller.dressing_room = false
	_show_aim(true)


## Switching view with the Mirror app up swaps the mirror for the dressing
## room or back.
func _keep_mirror_view() -> void:
	if phone == null or not phone.mirror_open() or controller == null or not is_instance_valid(controller):
		return
	_keep_try_on()
	var third := controller.active_view() == PlayerController.ViewMode.THIRD
	var glass_up := mirror != null or (controller.phone_mirror != null and is_instance_valid(controller.phone_mirror))
	if (glass_up or phone.dressing) and third != phone.dressing:
		_on_mirror_changed(true)


## A drag beside the phone in the dressing room turns the view round you.
func _on_dressing_dragged(pixels: float) -> void:
	if controller != null and is_instance_valid(controller):
		controller.dressing_turn = wrapf(controller.dressing_turn - pixels * dressing_turn_per_pixel, -PI, PI)


## A soft light in front of the character at chest height, view only, so
## the Mirror app shows the outfit lit even with the sun behind them.
func _make_dressing_light(me: Actor) -> OmniLight3D:
	var light := _dressing_lamp("DressingLight", dressing_light_energy)
	var angle: float = controller.dressing_angle
	var key_way := Basis(Vector3.UP, controller.yaw + angle) * Vector3.FORWARD
	me.get_parent().add_child(light)
	light.global_position = me.global_position + Vector3.UP * 2.0 + key_way * 1.5
	# The rim goes with the key (a child of it), placed in the world.
	var rim := _dressing_lamp("DressingRim", dressing_rim_energy)
	rim.top_level = true
	light.add_child(rim)
	var rim_way := Basis(Vector3.UP, controller.yaw + PI - angle) * Vector3.FORWARD
	rim.global_position = me.global_position + Vector3.UP * 1.9 + rim_way * 1.2
	return light


## One of the Mirror app's lamps: a fill, not a lamp you see. It puts no
## glint on anything, and leaves the mirror's frame alone (it stands right
## by the frame, which showed it as a bright blot down the middle of the
## view).
func _dressing_lamp(lamp_name: String, energy: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = lamp_name
	light.light_energy = energy
	light.omni_range = 4.5
	light.shadow_enabled = false
	light.light_specular = 0.0
	light.light_cull_mask = MirrorScript.ALL_LAYERS & ~(1 << (MirrorScript.MIRROR_LAYER - 1))
	return light


## The crosshair (and the melee marks round it) on whichever HUD is up.
func _show_aim(on: bool) -> void:
	for overlay: Node in [hud, base_hud]:
		if overlay != null and is_instance_valid(overlay) and overlay.has_method("show_aim"):
			overlay.show_aim(on)


## DEV MODE: dev mode or one of its cheats was switched on the phone. The
## stash swaps at once in the base; in a solo world the cheats change at once
## and the stash follows on the next drop or the trip home.
func _on_dev_mode_changed() -> void:
	if net != null:
		# The save swaps once you are home, never while a server you host is
		# still sending your account back (that is how dev gear would leak).
		phone.show_notice("Online, dev mode comes with a server you host from here. Leave and host again to pick this up.")
		return
	if raid != null:
		if net == null:
			raid.set_dev_cheats(DevMode.raid_cheats())
		return
	Profile.apply_dev_mode()
	hub.refresh_gear()
	_refresh_base()
	# The tour pauses in dev mode and picks up again after it.
	_tour_start()
	_tour_show()


## Puts a new look on the player's character at once, wherever they are.
## Online the server checks it and shows it to everyone (`NetSession.send_look`).
## Clothes being tried on in front of the mirror go on this game's copy of
## the body only: the save and the server never hear of them.
func _wear_look() -> void:
	var me := _my_actor()
	if me != null and not me.is_dead:
		Look.set_appearance(me, hub.character.appearance if hub.character.trying() else _my_look())


## While something is being tried on, puts it back when the body was dressed
## again meanwhile (the server passing on a colour just picked, a new body).
func _keep_try_on() -> void:
	if not hub.character.trying():
		return
	var me := _my_actor()
	if me != null and not me.is_dead and me.get_meta("appearance", {}) != hub.character.appearance:
		_wear_look()


## Pushes the phone's settings into the raid view, if there is one.
func _apply_settings() -> void:
	if controller != null and is_instance_valid(controller):
		controller.mouse_sensitivity = GameSettings.mouse_sensitivity
		controller.invert_y = GameSettings.invert_y
		controller.base_fov = GameSettings.field_of_view
		controller.base_fov_third = GameSettings.field_of_view_third
		controller.third_person_distance = GameSettings.camera_distance
		controller.eye_pullback = GameSettings.eye_pullback
	if nameplates != null and is_instance_valid(nameplates):
		nameplates.visible = GameSettings.show_nameplates


## Accepted an invite to this server's raid: deploy from the lobby.
func _on_world_invite_accepted(invite: Dictionary) -> void:
	join_world(str(invite.get("world_id", "")))


## Goes to the world `world_id` on this server, where a friend or squadmate
## is (the phone's Join, or an accepted world invite): from the plaza, the
## arena or your base the way a squad portal goes (`go_through_portal`),
## landing with your squad at the gate outpost; to the plaza through the
## base's door. Out in a world where gear is at stake you sign out first,
## because there is no way out of a world but a sign-out.
func join_world(world_id: String) -> void:
	var world := Worlds.get_world(world_id)
	if _tour_refuses(world):
		return
	if net == null:
		phone.show_notice("Join a server first, from the Servers app.")
		return
	if world == null:
		phone.show_notice("That world is not running on this server.")
		return
	if raid != null and raid.world.id == world_id:
		phone.show_notice("You are already in %s." % world.display_name)
		return
	if raid != null and raid.world.gear_at_risk and not raid.world.safe_zone and not (raid is Arena):
		phone.show_notice("Sign out first, then join them in %s." % world.display_name)
		return
	phone.close()
	if world.safe_zone:
		if raid == null and base != null and not base.read_only:
			_on_base_door()
		elif raid is Arena:
			leave_arena()
		else:
			phone.show_notice("Head out to %s from your base's door." % world.display_name)
		return
	go_through_portal(world_id)


## The phone's "Heading out now" Join: walks you to `world_id`'s gate
## console in the Concourse (docs/solo-and-community.md 2.3). In the
## Concourse a light stands on the console (`_muster_guide_tick`);
## anywhere else you go to the Concourse first, the way the phone's Join
## does, and the light is there when you arrive.
func walk_to_muster(world_id: String) -> void:
	var world := Worlds.get_world(world_id)
	var hub := Worlds.social_world()
	if world == null or hub == null:
		return
	if net == null:
		phone.show_notice("Join a server first, from the Servers app.")
		return
	if raid != null and raid.world.gear_at_risk and not raid.world.safe_zone and not (raid is Arena):
		phone.show_notice("Sign out first, then head out to %s from its gate." % world.display_name)
		return
	_muster_walk = world_id
	_muster_walk_until = Time.get_ticks_msec() + int(MUSTER_WALK_SECONDS * 1000.0)
	if raid != null and raid.world.safe_zone:
		phone.close()
		phone.show_notice("Walk to the %s gate's console." % world.display_name)
		return
	join_world(hub.id)


## Keeps a light on the console `walk_to_muster` asked for while you are in
## the Concourse, until you use it or `MUSTER_WALK_SECONDS` pass.
func _muster_guide_tick() -> void:
	var body: Actor = raid.player if raid != null and is_instance_valid(raid) and raid.world.safe_zone else null
	if _muster_walk != "" and Time.get_ticks_msec() > _muster_walk_until:
		_muster_walk = ""
	if _muster_walk == "" or body == null or not is_instance_valid(body) or raid.map == null:
		if _muster_guide != null and is_instance_valid(_muster_guide):
			_muster_guide.queue_free()
		_muster_guide = null
		return
	if _muster_guide == null or not is_instance_valid(_muster_guide) or _muster_guide.get_parent() != raid:
		var console: Node3D = null
		for node in get_tree().get_nodes_in_group("portal"):
			if raid.map.is_ancestor_of(node) and str(node.get_meta("destination", "")) == "muster:" + _muster_walk:
				console = node as Node3D
		if console == null:
			_muster_walk = ""
			return
		if _muster_guide != null and is_instance_valid(_muster_guide):
			_muster_guide.queue_free()
		_muster_guide = TourGuide.new()
		_muster_guide.name = "MusterGuide"
		raid.add_child(_muster_guide)
		_muster_guide.target = console.global_position
		var world := Worlds.get_world(_muster_walk)
		_muster_guide.text = "Heading out to %s" % (world.display_name if world != null else _muster_walk)
	_muster_guide.follow(body.global_position, get_process_delta_time())


## Accepted an invite to someone's home base.
func _on_base_visit_requested(owner_name: String, owner_stash: Array, owner_loadout: Dictionary,
		owner_upgrades: Array = [], owner_plan := {}) -> void:
	if raid != null:
		phone.show_notice("Finish this run first, then visit %s's base." % owner_name)
		return
	# In a base (yours or someone else's): walk out and into theirs.
	leave_base()
	phone.close()
	visit_base(owner_name, owner_stash, owner_loadout, owner_upgrades, owner_plan)


# ---------------------------------------------------------------- online ----

func _run_dedicated_server(args: PackedStringArray) -> void:
	var port := int(_arg(args, "--port", str(NetSession.DEFAULT_PORT)))
	# DEV MODE: `--dev-host` gives the host (whoever claims `--host-profile`
	# with its secret) the dev stash, only on a server run from the editor,
	# and keeps this server's accounts apart.
	var dev_host := "--dev-host" in args and DevMode.available()
	var accounts := _arg(args, "--accounts", DEV_ACCOUNTS if dev_host else "")
	# `--no-zone-rules`: no gate shelter and no hazards (the test suite's servers).
	if "--no-zone-rules" in args:
		Raid.zone_rules = false
	# An official server keeps no accounts of its own: `--account-url` names
	# the account service it shares them through (DESIGN.md section 14).
	var service_url := _arg(args, "--account-url", "")
	if service_url != "":
		var folder := accounts if accounts != "" else "user://accounts"
		account_link = AccountLink.new()
		account_link.name = "AccountLink"
		account_link.url = service_url
		account_link.save_dir = folder
		account_link.server_id = _arg(args, "--server-id", _arg(args, "--only", "server-%d" % port))
		account_link.key = AccountService.load_key(_arg(args, "--service-key", folder.path_join(AccountService.KEY_FILE)))
		if account_link.key == "":
			push_error("Server: no service key for the account service (set %s or pass --service-key <file>)"
					% AccountService.KEY_ENV)
			get_tree().quit(1)
			return
		add_child(account_link)
		print("Server: accounts are kept by the account service at %s (this server is %s)"
				% [service_url, account_link.server_id])
	_server_backup_copy = _backup_copy(args)
	_server_old_secrets = "--no-old-secrets" not in args
	var err: Error
	var only := _arg(args, "--only", "")
	if only != "":
		# One world and nothing else in this program (DESIGN.md section 14,
		# "Scaling"): the plaza, a raid world or the arena, by its id.
		err = start_one(only, port, int(_arg(args, "--bots", "-1")), "--squad-spawn" in args, accounts,
				"--no-rewind" not in args, _arg(args, "--public-host", ""))
	else:
		err = start_server(_arg(args, "--world", ""), port, "--no-plaza" not in args,
				int(_arg(args, "--bots", "-1")), "--squad-spawn" in args, accounts,
				"--no-rewind" not in args,
				-1 if "--no-arena" in args else int(_arg(args, "--arena-port", str(port + ARENA_PORT_OFFSET))))
	if err != OK:
		push_error("Server: could not listen from port %d (%s)" % [port, error_string(err)])
		get_tree().quit(1)
		return
	var health_every := float(_arg(args, "--health-log", "60"))
	if health_every > 0.0:
		var health := ServerHealth.new()
		health.interval = health_every
		health.sessions = sessions
		add_child(health)
	# A server started by a game (`host_and_join`) stops with that game, so a
	# game stopped from the editor or crashed never leaves one holding the
	# ports for the next: the game keeps touching its heartbeat file, and once
	# that goes stale the server quits.
	var heartbeat := _arg(args, "--heartbeat", "")
	if heartbeat != "":
		var watch := Timer.new()
		watch.name = "HeartbeatWatch"
		watch.wait_time = 2.0
		watch.autostart = true
		var stale_after := float(_arg(args, "--heartbeat-stale", str(HEARTBEAT_STALE)))
		watch.timeout.connect(func() -> void:
			if heartbeat_stale(heartbeat, -1.0, stale_after):
				print("Server: the game that started this server is gone; stopping")
				get_tree().quit())
		add_child(watch)
	var handed := _arg(args, "--host-profile", "")
	if handed != "" and FileAccess.file_exists(handed):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(handed))
		DirAccess.remove_absolute(handed)
		# Only a server with accounts of its own takes on its host's profile:
		# the shared accounts are never fed from a local save.
		if data is Dictionary and not net.stash.is_remote():
			net.stash.host_profile = data
	if handed != "" and not net.stash.is_remote():
		# Handed again before every join (`_hand_over_profile`), so a server
		# started ahead takes the profile as it is when you head out.
		net.stash.host_profile_file = handed
	if dev_host and not net.stash.is_remote() and not net.stash.host_profile.is_empty():  # DEV MODE
		net.stash.dev_host = true
		print("Server: dev mode for the host (accounts in %s)" % accounts)


## Where a server copies each backup of its accounts besides the folder
## beside them: `--backup-copy <folder>`, else the environment variable
## `VERGE_BACKUP_COPY` (for a container), else nowhere.
var _server_backup_copy := ""
## Server: whether accounts still kept under the one secret older games
## showed every server may move to this server's own (`--no-old-secrets`
## turns it off, `StashService.takes_old_secrets`).
var _server_old_secrets := true


func _backup_copy(args: PackedStringArray) -> String:
	return _arg(args, "--backup-copy", OS.get_environment("VERGE_BACKUP_COPY").strip_edges())


## Runs the account service, the program official servers share their
## accounts through (`core/account/account_service.gd`): `-- --account-service`
## with `--port`, `--accounts <folder>` and `--bind <address>` ("*" to listen
## beyond this computer) and `--backup-copy <folder>`. No world runs here and
## no player connects.
func _run_account_service(args: PackedStringArray) -> void:
	var service := AccountService.new()
	service.name = "AccountService"
	var folder := _arg(args, "--accounts", "")
	if folder != "":
		service.stash.save_dir = folder
	service.bind = _arg(args, "--bind", service.bind)
	service.stash.backup_copy_to = _backup_copy(args)
	service.stash.takes_old_secrets = "--no-old-secrets" not in args
	var key_file := _arg(args, "--service-key", "")
	if key_file != "":
		service.key = AccountService.load_key(key_file, true)
		service.stash.backup_skip = [key_file.get_file(), key_file.get_file() + ".*"]
	add_child(service)
	var port := int(_arg(args, "--port", str(AccountService.DEFAULT_PORT)))
	var err := service.start(port)
	if err != OK:
		push_error("AccountService: could not start on port %d (%s)" % [port, error_string(err)])
		get_tree().quit(1)
		return
	var store: RefCounted = service.stash.store()
	print("AccountService: listening on %s:%d, accounts in %s (%s)" % [service.bind, port,
			ProjectSettings.globalize_path(service.stash.save_dir), store.kind if store != null else "not saved"])
	print("AccountService: game servers need the key in %s" % ProjectSettings.globalize_path(
			key_file if key_file != "" else service.stash.save_dir.path_join(AccountService.KEY_FILE)))


## Starts every session of a server. With a plaza it listens on `port`, and
## the raid worlds follow on the next ports; without one, a single world runs
## on `port`. `world_id` "" runs every raid world (the first one only when
## there is no plaza to reach the others from). All sessions share one stash
## service, so an account is the same wherever it shows up. The arena runs on
## `arena_port` (below zero: no arena). Every session knows the way to the
## others (`NetSession.routes`), so a portal opened anywhere can lead on.
func start_server(world_id: String, port: int, with_plaza := true, bots := -1, squad := false,
		accounts := "", rewind := true, arena_port := -1) -> Error:
	var plaza := Worlds.social_world() if with_plaza else null
	var worlds: Array[WorldDef] = []
	if Worlds.get_world(world_id) != null and not Worlds.get_world(world_id).safe_zone:
		worlds.append(Worlds.get_world(world_id))
	elif plaza != null:
		worlds = Worlds.raid_worlds()
	else:
		worlds.append(Worlds.raid_worlds()[0])
	var routes := {}
	var next_port := port + 1 if plaza != null else port
	for world in worlds:
		var session := NetSession.new()
		session.name = "Net" if sessions.is_empty() else "Net_%s" % world.id
		session.bot_count = bots
		session.squad_spawn = squad
		session.lag_compensation = rewind
		session.isolated = plaza != null or worlds.size() > 1
		session.routes = routes
		if sessions.is_empty():
			if account_link != null:
				session.stash = account_link
			else:
				if accounts != "":
					session.stash.save_dir = accounts
				session.stash.backup_copy_to = _server_backup_copy
				session.stash.takes_old_secrets = _server_old_secrets
		else:
			session.stash = sessions[0].stash
			session.social = sessions[0].social
			session.clans = sessions[0].clans
			session.market = sessions[0].market
		add_child(session)
		var err := session.host(world.id, next_port, world.max_players)
		if err != OK:
			return err
		print("Server: running %s on port %d" % [world.id, next_port])
		routes[world.id] = next_port
		sessions.append(session)
		next_port += 1
	net = sessions[0]
	# Open the accounts now (importing old account files once), not at the
	# first sign-in, so the log says where they are kept.
	var store: RefCounted = net.stash.store()
	if store != null:
		print("Server: accounts in %s (%s)" % [ProjectSettings.globalize_path(store.dir), store.kind])
	# The launch holds the Pit back (`LaunchScope`): no arena session at all.
	if arena_port >= 0 and not LaunchScope.holds("arena"):
		var arena := NetSession.new()
		arena.name = "Net_%s" % Arena.ArenaVenue.ID
		arena.isolated = true
		arena.stash = net.stash
		arena.social = net.social
		arena.clans = net.clans
		arena.market = net.market
		arena.lag_compensation = rewind
		arena.routes = routes
		add_child(arena)
		if arena.host(Arena.ArenaVenue.ID, arena_port) == OK:
			print("Server: running the arena on port %d" % arena_port)
			routes[Arena.ArenaVenue.ID] = arena_port
			sessions.append(arena)
		else:
			# The raid worlds matter more than the arena: carry on without it.
			push_warning("Server: no arena, port %d is taken" % arena_port)
			arena.queue_free()
	if plaza != null:
		var session := NetSession.new()
		session.name = "Net_%s" % plaza.id
		session.isolated = true
		session.stash = net.stash
		session.social = net.social
		session.clans = net.clans
		session.market = net.market
		session.routes = routes
		add_child(session)
		var err := session.host(plaza.id, port, PLAZA_PLAYERS)
		if err != OK:
			return err
		print("Server: running %s on port %d" % [plaza.id, port])
		routes[plaza.id] = port
		sessions.push_front(session)
	return OK


## Starts the one session of a program that runs a single world: the plaza,
## a raid world or the arena, by its id, on `port`. With an account service
## (`--account-url`) it finds the other worlds through the service's
## directory and they find it, each a program of its own; without one it is
## a world alone. `public_host` is the address players reach it at when
## that is not the one the other worlds are on.
func start_one(world_id: String, port: int, bots := -1, squad := false, accounts := "", rewind := true,
		public_host := "") -> Error:
	var world := NetSession.world_for(world_id)
	if world == null:
		push_error("Server: there is no world called %s" % world_id)
		return ERR_DOES_NOT_EXIST
	var session := NetSession.new()
	session.name = "Net"
	session.bot_count = bots
	session.squad_spawn = squad
	session.lag_compensation = rewind
	session.public_host = public_host
	if account_link != null:
		session.stash = account_link
	else:
		if accounts != "":
			session.stash.save_dir = accounts
		session.stash.backup_copy_to = _server_backup_copy
		session.stash.takes_old_secrets = _server_old_secrets
	add_child(session)
	var err := session.host(world.id, port, PLAZA_PLAYERS if world.safe_zone else world.max_players)
	if err != OK:
		return err
	print("Server: running %s on port %d" % [world.id, port])
	sessions.append(session)
	net = session
	var store: RefCounted = net.stash.store()
	if store != null:
		print("Server: accounts in %s (%s)" % [ProjectSettings.globalize_path(store.dir), store.kind])
	return OK


## `-- --server --cluster`: every world as a program of its own on this
## machine (DESIGN.md section 14, "Scaling"), so each uses a processor core
## of its own and a crash takes down one world, not all of them. This
## program is the account service (accounts, clans, phone records, the
## market and the directory of worlds) and starts the rest: the plaza on
## `--port`, each raid world on the ports after it and the arena ten above,
## the same ports a server that runs everything in one program uses. A world
## that stops is started again. `--world <id>` runs only that raid world
## behind the plaza; `--bots`, `--squad-spawn`, `--no-zone-rules`,
## `--no-rewind`, `--health-log`, `--public-host` and `--no-arena` go to the
## worlds. The service listens on `--account-port`, on this machine only,
## and copies its backups to `--backup-copy <folder>` as well.
func _run_cluster(args: PackedStringArray) -> void:
	var port := int(_arg(args, "--port", str(NetSession.DEFAULT_PORT)))
	var folder := _arg(args, "--accounts", "user://accounts")
	var service_port := int(_arg(args, "--account-port", str(AccountService.DEFAULT_PORT)))
	var service := AccountService.new()
	service.name = "AccountService"
	service.stash.save_dir = folder
	service.stash.backup_copy_to = _backup_copy(args)
	service.stash.takes_old_secrets = "--no-old-secrets" not in args
	add_child(service)
	var err := service.start(service_port)
	if err != OK:
		push_error("Cluster: the account service could not start on port %d (%s)" % [service_port, error_string(err)])
		get_tree().quit(1)
		return
	print("Cluster: account service on port %d, accounts in %s" % [service_port,
			ProjectSettings.globalize_path(folder)])
	# The worlds share one certificate, made here before any of them starts,
	# so a game that travels between them meets the server it remembers.
	var servers := ProjectSettings.globalize_path(folder.path_join("servers"))
	DirAccess.make_dir_recursive_absolute(servers)
	ServerTrust.identity(servers.path_join("server_identity"))
	var heartbeat := servers.path_join("cluster_heartbeat")
	var shared := PackedStringArray(["--accounts", servers,
			"--account-url", "ws://127.0.0.1:%d" % service_port,
			"--service-key", ProjectSettings.globalize_path(folder.path_join(AccountService.KEY_FILE)),
			"--heartbeat", heartbeat, "--heartbeat-stale", str(CLUSTER_HEARTBEAT_STALE)])
	for flag in ["--squad-spawn", "--no-zone-rules", "--no-rewind"]:
		if flag in args:
			shared.append(flag)
	for flag in ["--health-log", "--public-host"]:
		if _arg(args, flag, "") != "":
			shared.append_array([flag, _arg(args, flag, "")])
	var plaza := Worlds.social_world()
	var worlds: Array[WorldDef] = []
	var named := Worlds.get_world(_arg(args, "--world", ""))
	if named != null and not named.safe_zone:
		worlds.append(named)
	else:
		worlds = Worlds.raid_worlds()
	var programs: Array[Dictionary] = []
	if plaza != null:
		programs.append({"id": plaza.id, "port": port, "args": shared})
	var next_port := port + 1
	for world in worlds:
		var world_args := shared.duplicate()
		if _arg(args, "--bots", "") != "":
			world_args.append_array(["--bots", _arg(args, "--bots", "")])
		programs.append({"id": world.id, "port": next_port, "args": world_args})
		next_port += 1
	if "--no-arena" not in args and not LaunchScope.holds("arena"):
		programs.append({"id": Arena.ArenaVenue.ID, "port": int(_arg(args, "--arena-port",
				str(port + ARENA_PORT_OFFSET))), "args": shared})
	var beat := func() -> void:
		var file := FileAccess.open(heartbeat, FileAccess.WRITE)
		if file != null:
			file.store_string(str(Time.get_unix_time_from_system()))
			file.close()
	beat.call()
	for program in programs:
		_cluster_start(program)
	# The worlds stop when this program does (their heartbeat), and one that
	# stops by itself is started again.
	var watch := Timer.new()
	watch.name = "ClusterWatch"
	watch.wait_time = 1.0
	watch.autostart = true
	watch.timeout.connect(func() -> void:
		beat.call()
		for program in programs:
			if (int(program.pid) <= 0 or not OS.is_process_running(int(program.pid))) \
					and Time.get_ticks_msec() - int(program.started) > CLUSTER_RESTART_AFTER * 1000.0:
				print("Cluster: %s stopped; starting it again" % program.id)
				_cluster_start(program))
	add_child(watch)
	_cluster = programs


## Starts (again) one world's program of a cluster.
func _cluster_start(program: Dictionary) -> void:
	var args := server_process_args(PackedStringArray(["--server", "--only", str(program.id),
			"--port", str(program.port), "--server-id", str(program.id)]))
	args.append_array(program.args)
	program["pid"] = OS.create_process(OS.get_executable_path(), args)
	program["started"] = Time.get_ticks_msec()
	print("Cluster: %s on port %d (process %d)" % [program.id, program.port, program.pid])


## The command line that starts this program again as a headless server
## with the game's own arguments `user_args`. From the editor or a checkout
## it names the project with `--path`; an exported game never does, because
## release templates refuse `--path` and stop at once (the installed game's
## "server stopped before it was ready"), and it finds its pack beside the
## exe without one.
static func server_process_args(user_args: PackedStringArray, exported := OS.has_feature("template")) -> PackedStringArray:
	var args := PackedStringArray(["--headless"])
	if not exported:
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append("--")
	args.append_array(user_args)
	return args


## Starts a server on this machine as a second process, then joins it.
## `world_id` "" runs every world behind the plaza's gates, which is what the
## base's door and the phone's Servers app ask for; naming one runs only that world.
func host_and_join(world_id := "") -> void:
	if raid != null or net != null:
		return
	_door_fallback = false
	_remember_address = ""
	_host_restarts_left = HOST_RESTARTS
	if _own_server_fits(world_id):
		# Started ahead in the background (`_warm_server`), or still up from
		# the last trip: no waiting for it to start (Caleb's pick).
		_join_local_server()
		return
	_start_local_server(world_id)


## Starts a server of your own in the background while you are in your base
## (Caleb: trips out took 14 s starting it each time), so heading out only
## joins it. Not in a visited base, a lobby, a game that heads out to a
## remembered server, or headless (tests start their own).
func _warm_server() -> void:
	if base == null or base.read_only or raid != null or net != null or hub.in_lobby() \
			or not _wants_server() or _own_server_fits(warm_world):
		return
	_start_local_server(warm_world, false)


## Whether this game has a server of your own ready while you are home.
func _wants_server() -> bool:
	return warm_server and Profile.door_server() == "" and (warm_headless or DisplayServer.get_name() != "headless")


## Whether the server this game started is still up, and is the one a trip
## out for `world_id` would start now.
func _own_server_fits(world_id: String) -> bool:
	return _server_pid > 0 and _server_for == world_id and _server_dev == DevMode.active() \
			and OS.is_process_running(_server_pid)


## Whether it stays up while you are home, instead of stopping as you leave
## it and another starting in its place (up to `server_boot` seconds): going straight
## out again waited for the new one. It takes on your profile at each
## sign-in (`_hand_over_profile`), and its worlds go on as any server's do.
## Nothing there may change your account meanwhile: the player market would,
## and is held back at launch (docs/systems/economy-and-progression.md).
func _keeps_server() -> bool:
	return _wants_server() and _own_server_fits(warm_world)


## Starts the server for `host_and_join` (again, on a retry) and, unless
## `join` is false (started ahead, `_warm_server`), joins it.
func _start_local_server(world_id: String, join := true) -> void:
	_host_world = world_id
	_stop_local_server()
	# A server an earlier game left running (stopped from the editor, or a
	# crash) may still hold the ports: joining it would wait on a server that
	# is not ours, so this one moves to free ports instead.
	var port := free_host_port(host_port, _ports_needed(world_id))
	if port < 0:
		hub.set_online_status("Could not start a server: its ports are in use on this computer.")
		return
	var args := server_process_args(PackedStringArray(["--server", "--port", str(port),
			# The server stops when this game does, however this game ends.
			"--heartbeat", ProjectSettings.globalize_path(HOST_HEARTBEAT)]))
	_beat()
	args.append_array(host_args)
	if world_id != "":
		args.append_array(["--world", world_id])
	if DevMode.active():  # DEV MODE: your account gets everything on your own server
		args.append("--dev-host")
	_hand_over_profile()
	args.append_array(["--host-profile", ProjectSettings.globalize_path(HOST_PROFILE)])
	_server_pid = OS.create_process(OS.get_executable_path(), args)
	if _server_pid <= 0:
		if join:
			hub.set_online_status("Could not start a server on this computer.")
		return
	_server_port = port
	_server_for = world_id
	_server_dev = DevMode.active()
	_server_started = Time.get_ticks_msec()
	if join:
		_join_local_server()


## Joins the server of your own started for this game, handing it your
## profile as it is now.
func _join_local_server() -> void:
	# Already on its way there with the profile (`_reach_out`), unless
	# something changed at home since. Handing over the same one again would
	# leave it lying there for a later sign-in to take on, old by then.
	if not is_instance_valid(_ahead) or not _ahead.is_live() or _ahead_port != _server_port or _handoff() != _handed:
		_drop_ahead()
		_meet_own_server()
		_hand_over_profile()
	# Still starting (up to `server_boot` seconds): the line says so.
	var booting := Time.get_ticks_msec() - _server_started < int(server_boot * 1000.0)
	hub.set_online_status("Starting a server..." if booting else "Heading out...")
	_join_deadline = Time.get_ticks_msec() + int(HOST_JOIN_DEADLINE * 1000.0)
	_begin_join("127.0.0.1", _server_port, HOST_JOIN_ATTEMPTS)


## On your own server you are the player you are at home: it takes on your
## profile (loadout, stash, scrip...) each time you sign in, and hands it
## back as you play. Written fresh before every join, so a server started
## ahead (`_warm_server`) never takes an old copy.
func _hand_over_profile() -> void:
	# It is taken on at a sign-in with your pass, not at one with the token
	# of your last trip, which a server still up since then would accept.
	_tickets.erase("127.0.0.1")
	# The save this server's snapshots may go back into (see `_keep_profile_in_step`).
	_hosted_save = Profile.save_path
	_handed = _handoff()
	var handoff := FileAccess.open(HOST_PROFILE, FileAccess.WRITE)
	if handoff != null:
		handoff.store_string(_handed)
		handoff.close()


func _handoff() -> String:
	return JSON.stringify(Profile.host_handoff(_host_pass))


## A server of your own keeps its certificate in a folder here: known from
## there (`ServerTrust.meet_own`), so the first trip to each of its places
## need not spend a connection on asking for it.
func _meet_own_server() -> void:
	var accounts := _arg(host_args, "--accounts", DEV_ACCOUNTS if DevMode.active() else "user://accounts")
	ServerTrust.meet_own(accounts.path_join("server_identity"), _ports_needed(_server_for).map(
			func(offset: int) -> int: return _server_port + offset))


## The ports a server of your own listens on from `port`: the plaza, every
## raid world after it (just one with `world_id`) and the arena.
func _ports_needed(world_id: String) -> Array[int]:
	var count := 1 if world_id != "" else Worlds.raid_worlds().size()
	var offsets: Array[int] = []
	for i in count + 1:
		offsets.append(i)
	offsets.append(ARENA_PORT_OFFSET)
	return offsets


## The first base port from `port`, stepping by `HOST_PORT_STEP`, whose
## `offsets` are all free to listen on here; -1 if none is.
static func free_host_port(port: int, offsets: Array[int]) -> int:
	for attempt in HOST_PORT_TRIES:
		var base := port + attempt * HOST_PORT_STEP
		var free := true
		for offset in offsets:
			if not port_free(base + offset):
				free = false
				break
		if free:
			return base
	return -1


## Whether a server could listen on this UDP port here.
static func port_free(port: int) -> bool:
	var udp := PacketPeerUDP.new()
	var ok := udp.bind(port) == OK
	udp.close()
	return ok


## `address` is "host" or "host:port". With `remember` the base's door leads
## there from now on, once the server has let you in.
func join_online(address: String, remember := true) -> void:
	if raid != null or net != null:
		return
	_door_fallback = _door_fallback and not remember
	_remember_address = address.strip_edges() if remember else ""
	var at := _address_in(address)
	if at[0] == "":
		hub.set_online_status("Type the server's address first.")
		return
	hub.set_online_status("Connecting to %s..." % _server_name(at[0]))
	_join_deadline = 0
	_begin_join(at[0], at[1], 1)


## [host, port] of an `address` typed as "host" or "host:port".
static func _address_in(address: String) -> Array:
	var host := address.strip_edges()
	if ":" in host:
		return [host.get_slice(":", 0), int(host.get_slice(":", 1))]
	return [host, NetSession.DEFAULT_PORT]


## What to call the server at `address` to the player: an official one has no
## address worth showing.
static func _server_name(address: String) -> String:
	return "the official server" if ServerTrust.is_official(address.get_slice(":", 0)) else address


## Whether `host`:`port` is the server this game started for itself: one of
## its ports, not just any server on this computer. A playtest server run
## beside the game (`tools/host/host_playtest.bat`) is on this computer too,
## and keeps a stash of its own.
func _is_own_server(host: String, port: int) -> bool:
	return _server_pid > 0 and host == "127.0.0.1" and _server_port > 0 \
			and port >= _server_port and port <= _server_port + ARENA_PORT_OFFSET


func _begin_join(host: String, port: int, attempts: int) -> void:
	phone.link_where = "your own server" if _is_own_server(host, port) \
			else _server_name(_plaza_address if _plaza_port >= 0 and _plaza_address != "" else host)
	_join_address = host
	_join_port = port
	_join_attempts = attempts
	_try_join()


func _try_join() -> void:
	_join_attempts -= 1
	# Already connected ahead of this trip (`_connect_ahead`): that session
	# carries on as this one, signed in or about to be.
	var ahead := _take_ahead(_join_address, _join_port)
	net = ahead if ahead != null else _new_session(_join_address)
	if ahead == null:
		add_child(net)
	net.signed_in.connect(_on_online_signed_in)
	net.account_changed.connect(_on_online_account_changed)
	net.lobby_error.connect(func(reason: String) -> void:
		hub.set_online_status(reason)
		if _gate_deploy and raid == null:
			# The gate could not drop you in: wait in that world's lobby.
			_gate_deploy = false
			_portal_deploy = false
			await go_home()
		if base_hud:
			base_hud.show_notice(reason)
		if shop_view != null and is_instance_valid(shop_view) and shop_view.panel.has_method("show_message"):
			shop_view.panel.call("show_message", reason)
		if raid != null and hud != null and is_instance_valid(hud):
			hud.notify(reason))
	net.joined.connect(_on_online_joined)
	net.failed.connect(_on_online_failed)
	net.disconnected.connect(_on_online_disconnected)
	net.run_finished.connect(_on_online_finished)
	net.world_invite_accepted.connect(_on_world_invite_accepted)
	net.base_visit_requested.connect(_on_base_visit_requested)
	net.base_room_changed.connect(_on_base_room_changed)
	net.base_presence_received.connect(_on_base_presence)
	net.spar_card_changed.connect(_on_spar_card)
	net.spar_report_received.connect(_on_spar_report)
	net.spar_hit_received.connect(_on_spar_hit)
	net.base_gear_changed.connect(_on_base_gear_changed)
	net.base_portal_opened.connect(_on_base_portal)
	net.base_visit_elsewhere.connect(_on_base_visit_elsewhere)
	net.portal_travel.connect(func(destination: String) -> void: walk_through_portal.call_deferred(destination))
	phone.set_session(net)
	if ahead == null:
		var err := net.join(_join_address, _join_port)
		if err != OK:
			_on_online_failed("Could not open a connection (%s)." % error_string(err))
			return
	elif not net.account.is_empty():
		# It signed in while you were still on your way.
		_on_online_signed_in.call_deferred(net.account)
	# A server that never answers should not leave the hub waiting forever.
	# By id: the session may be gone by then (a trip through a gate frees it).
	var session := net.get_instance_id()
	get_tree().create_timer(RECONNECT_TIMEOUT if _reconnect_until > 0 else JOIN_TIMEOUT).timeout.connect(func() -> void:
		if net != null and net.get_instance_id() == session and net.account.is_empty():
			_on_online_failed("The server did not answer."))


## A session for the server at `host`, signing in as this player. Not in
## the tree and not connecting yet.
func _new_session(host: String) -> NetSession:
	var session := NetSession.new()
	session.name = "Net"
	session.player_name = Profile.player_name
	# A secret of its own for each server, so none can sign in as this
	# player anywhere else (`ServerTrust.realm`).
	session.sign_in = Profile.sign_in_for
	# A server of your own knows you by the pass it was handed with your profile.
	session.host_pass = _host_pass if ServerTrust.is_loopback(host) else ""
	# Travelling on within the same servers: the token the last one gave.
	session.ticket = str(_tickets.get(host, ""))
	session.recovery = _recovery_code
	session.look = Profile.appearance
	# Offline play counts online only for what can't be traded
	# (`OfflineRecord`). Dev mode's save is never claimed.
	session.offline = {} if DevMode.active() else OfflineRecord.claim_of(Profile)
	# `-- --lag 120 --loss 10 --jitter 60` fakes a bad connection:
	# milliseconds of delay each way, the percent of input packets lost, and
	# up to that many more milliseconds, unevenly, on the server's updates.
	var args := OS.get_cmdline_user_args()
	session.simulated_lag = float(_arg(args, "--lag", "0")) / 1000.0
	session.simulated_loss = float(_arg(args, "--loss", "0")) / 100.0
	session.simulated_jitter = float(_arg(args, "--jitter", "0")) / 1000.0
	return session


# ------------------------------------------------------- travel ahead ----
# Travel that hides its wait (DESIGN.md section 14). While you stand at a
# gate, or a portal you may use is open, or your sign-out is counting down,
# the game already connects and signs in to where that leads, on a second
# session that does nothing else, and has the destination's ground worked
# out on another thread. Stepping through then only waits for the deploy,
# behind a short fade. The session is dropped again if you never go.

## Where the player looks about to travel: [host, port, world id], or [].
func _trip_ahead() -> Array:
	if net == null or net.account.is_empty() or _reconnect_until > 0 or _join_attempts > 0:
		return []
	var destination := ""
	if raid != null and raid.player != null and is_instance_valid(raid.player) and not raid.player.is_dead:
		var me := raid.player
		for portal in raid.portals:
			if is_instance_valid(portal) and portal.usable and portal.is_open() and not portal.signs_out \
					and portal.global_position.distance_to(me.global_position) < ahead_range * 2.0:
				destination = portal.destination
		if destination == "" and raid.world.safe_zone:
			# The nearest doorway that leads to another server (not a shop).
			var nearest := ahead_range
			for node in get_tree().get_nodes_in_group("portal"):
				var gate := node as Node3D
				if gate == null or raid.map == null or not raid.map.is_ancestor_of(gate):
					continue
				var gap := gate.global_position.distance_to(me.global_position)
				var leads := str(gate.get_meta("destination", ""))
				if gap < nearest and not _where_leads(leads).is_empty():
					nearest = gap
					destination = leads
		var state := raid.state_for(me)
		if destination == "" and state != null and state.sign_out_left >= 0.0 and not raid.world.safe_zone \
				and not raid is Arena:
			# Signing out: back to the plaza, unless a portal out of the world
			# you are signing out through (the nearest open one of your side)
			# leads on somewhere else.
			destination = Portal.PLAZA
			var nearest := ahead_range
			for portal in raid.portals:
				if is_instance_valid(portal) and portal.usable and portal.signs_out \
						and portal.global_position.distance_to(me.global_position) < nearest:
					nearest = portal.global_position.distance_to(me.global_position)
					destination = portal.destination
	elif raid == null and base != null and hub.in_lobby() and base.portal != null and is_instance_valid(base.portal):
		destination = base.portal.destination
	return _where_leads(destination)


## Where a doorway's or a portal's `destination` is served: [host, port,
## world id], or [] when it leads nowhere else (a shop, the world you are
## already signed in to).
func _where_leads(destination: String) -> Array:
	var way: Array = []
	var world_id := destination.trim_prefix("world:")
	if destination == "":
		return []
	elif destination == Portal.PLAZA:
		if _plaza_port >= 0 and not _at_plaza():
			way = [_plaza_address, _plaza_port]
			world_id = Worlds.social_world().id if Worlds.social_world() != null else ""
	elif destination == Portal.HOME or destination == "home":
		way = _home_route()
		world_id = ""
	elif world_id == Arena.ArenaVenue.ID or (Worlds.get_world(world_id) != null and world_id != net.world_id):
		way = _route(world_id)
	if way.is_empty() or (way[0] == _join_address and way[1] == _join_port):
		return []
	return [way[0], way[1], world_id]


func _tick_ahead(delta: float) -> void:
	var want := _trip_ahead()
	if _ahead != null:
		if not is_instance_valid(_ahead):
			_ahead = null
		elif not want.is_empty() and want[0] == _ahead_host and want[1] == _ahead_port:
			_ahead_unused = 0.0
		else:
			_ahead_unused += delta
			if not want.is_empty() or _ahead_unused > ahead_linger:
				_drop_ahead()
	if _ahead == null and not want.is_empty():
		_connect_ahead(want[0], want[1], want[2])


## Connects and signs in to `host`:`port` without going there, and has
## `world_id` made ready meanwhile (`_load_ahead`).
func _connect_ahead(host: String, port: int, world_id := "") -> void:
	_load_ahead(Worlds.get_world(world_id))
	var key := "%s:%d" % [host, port]
	if Time.get_ticks_msec() < int(_ahead_retry.get(key, 0)):
		return
	var session := _new_session(host)
	session.name = "NetAhead"
	session.ahead = true
	add_child(session)
	session.failed.connect(_on_ahead_lost.bind(session.get_instance_id()))
	session.disconnected.connect(_on_ahead_lost.bind("", session.get_instance_id()))
	_ahead = session
	_ahead_host = host
	_ahead_port = port
	_ahead_unused = 0.0
	if session.join(host, port) != OK:
		_on_ahead_lost("", session.get_instance_id())
		return
	get_tree().create_timer(ahead_give_up, true, false, true).timeout.connect(
			_give_up_ahead.bind(session.get_instance_id()))


## A connection ahead that has not connected after `ahead_give_up` seconds
## is dropped like one that failed.
func _give_up_ahead(session: int) -> void:
	if _ahead == null or not is_instance_valid(_ahead) or _ahead.get_instance_id() != session:
		return
	if not _ahead._is_connected():
		_on_ahead_lost("", session)


## The session connected ahead could not get in, or lost its connection:
## nothing is shown, the trip is made the plain way if it comes to it, and
## that server is left alone for a while.
func _on_ahead_lost(_reason: String, session: int) -> void:
	if _ahead == null or not is_instance_valid(_ahead) or _ahead.get_instance_id() != session:
		return
	_ahead_retry["%s:%d" % [_ahead_host, _ahead_port]] = Time.get_ticks_msec() + int(ahead_retry * 1000.0)
	_drop_ahead()


func _drop_ahead() -> void:
	if _ahead != null and is_instance_valid(_ahead):
		_ahead.queue_free()
	_ahead = null
	_ahead_port = -1


## The session connected ahead to `host`:`port`, handed over to become the
## game's own; null if there is none there that is still good.
func _take_ahead(host: String, port: int) -> NetSession:
	if _ahead == null or not is_instance_valid(_ahead):
		_ahead = null
		return null
	if _ahead_host != host or _ahead_port != port or not _ahead.is_live():
		_drop_ahead()
		return null
	var session := _ahead
	_ahead = null
	_ahead_port = -1
	for handler: Dictionary in session.failed.get_connections() + session.disconnected.get_connections():
		(handler["signal"] as Signal).disconnect(handler["callable"])
	session.ahead = false
	return session


## Signed in: the hub becomes that server's lobby.
func _on_online_signed_in(account: Dictionary) -> void:
	if net.ticket != "":
		_tickets[_join_address] = net.ticket
	Profile.signed_in_as(net.realm)
	_recovery_code = ""
	if net.recovered:
		net.recovered = false
		phone.show_notice("Your account is on this computer now. Make a new recovery code in the Servers app.")
	phone.set_update_needed(false)
	phone.set_server_changed({})
	_tour_stash_size = (account.get("stash", []) as Array).size()
	_join_attempts = 0
	_join_deadline = 0
	_host_restarts_left = 0
	_door_fallback = false
	var back_notice := _reconnected_notice()
	_keep_profile_in_step(account)
	if not _is_own_server(_join_address, _join_port):
		# One started ahead in your base (`_warm_server`) has nobody to serve.
		_stop_local_server()
	if _remember_address != "":
		# The official server is where the door leads by itself: its address is
		# not kept, so the door follows it if it moves. Dev mode's door does
		# not lead there, so there it is.
		var official := _remember_address == ServerTrust.default_host() and not DevMode.active()
		Profile.home_server = "" if official else _remember_address
		Profile.save()
		_remember_address = ""
	if net.resuming:
		# Back after a drop to the body still standing: the server puts you
		# in it (`joined` follows), so nothing is deployed.
		var resumed := Worlds.get_world(net.world_id)
		if resumed != null and not resumed.safe_zone and _lobby_port < 0:
			hub.enter_lobby(account, resumed)
			hub.set_leave_text("Back to %s" % Worlds.social_world().display_name if _plaza_port >= 0 else "Leave the server")
		hub.set_online_status("Back in your body...")
		_expect_arrival()
		return
	_back_notice = back_notice
	if _lobby_port > 0:
		# Signed in to the arena: walk straight into the stands.
		hub.update_account(account)
		net.deploy()
		_expect_arrival()
		return
	var world := Worlds.get_world(net.world_id)
	if world.safe_zone:
		# The server's front door is its plaza: walk straight in.
		_plaza_address = _join_address
		_plaza_port = _join_port
		hub.set_online_status("Entering %s..." % world.display_name)
		# Whichever way you come, you arrive on the ring round the spire.
		net.deploy()
		_expect_arrival()
		return
	# A world's lobby is your home base, showing what this server keeps for
	# you. A portal from the watch deploys into this world; its door leads back.
	hub.set_online_status("")
	hub.enter_lobby(account, world)
	hub.set_leave_text("Back to %s" % Worlds.social_world().display_name if _plaza_port >= 0 else "Leave the server")
	if _gate_deploy:
		# Through a plaza gate, or a squad portal (landing at its outpost):
		# straight into the world.
		hub.set_online_status("Deploying to %s..." % world.display_name)
		net.deploy(_portal_drop if _portal_deploy else "")
		_portal_deploy = false
		_expect_arrival()
		return
	await go_home()
	if _pending_visit != "":
		# Here to drop in on a squadmate's base: ask again, on this program.
		net.visit_base(_pending_visit)
		_pending_visit = ""
		_back_notice = ""
		return
	if base_hud:
		var text := _back_notice if _back_notice != "" else \
				"Connected to %s. Open a portal from your watch to deploy." % world.display_name
		base_hud.show_notice(text, 8.0 if _back_notice != "" else 6.0)
	_back_notice = ""


## Asked to walk in: a server that never puts you there should not leave
## the travel screen up forever. By id, like the join timeout.
func _expect_arrival() -> void:
	var session := net.get_instance_id()
	get_tree().create_timer(DEPLOY_TIMEOUT).timeout.connect(func() -> void:
		if net != null and net.get_instance_id() == session and raid == null and base == null:
			_on_online_failed("The server did not let you in."))


func _on_online_account_changed(account: Dictionary) -> void:
	_keep_profile_in_step(account)
	# The server sends the account mid-life when a depot banks into it: the
	# stash grows while the player is alive out in a world.
	var stash_size := (account.get("stash", []) as Array).size()
	if _tour_stash_size >= 0 and stash_size > _tour_stash_size and _out_in_a_world() \
			and raid.player != null and is_instance_valid(raid.player) and not raid.player.is_dead:
		_tour_event("banked")
	_tour_stash_size = stash_size
	_tour_check()
	if shop_view != null and is_instance_valid(shop_view):
		shop_view.panel.set("account", account)
		shop_view.panel.call("refresh")
	if plaza_view != null and is_instance_valid(plaza_view):
		plaza_view.account = account
	if raid == null:
		hub.update_account(account)
		_refresh_base()
		# Buying or selling clothing changes what the server lets you wear.
		if net != null:
			net.send_look(Profile.appearance)


func _on_online_joined(p_raid: Raid) -> void:
	_gate_deploy = false
	leave_base()
	hub.close()
	raid = p_raid
	hub.set_online_status("")
	_attach_player_view()
	if raid.world.safe_zone:
		plaza_view = PlazaViewScript.new()
		plaza_view.name = "PlazaView"
		plaza_view.setup(raid, net.routes, net.world_status)
		raid.add_child(plaza_view)
		net.world_status_changed.connect(plaza_view.refresh_heat.unbind(1))
		plaza_view.portal_used.connect(use_portal)
		plaza_view.account = net.account
		# The gate consoles' muster screens follow the phone's snapshot.
		plaza_view.set_social(net.social_state)
		net.social_changed.connect(plaza_view.set_social)
		_tour_show()
		plaza_view.contract_asked.connect(func(action: String, job_id: String) -> void:
			if net:
				net.contract_ask(action, job_id))
	if _back_notice != "" and hud != null and is_instance_valid(hud):
		hud.notify(_back_notice)
	_back_notice = ""
	_tour_check()
	# Somewhere quiet: news of an update held back out in a world is told now.
	if raid.world.safe_zone and phone != null and phone.update_owed():
		phone.remind_update()


## A player in the plaza stepped into a portal and asked to go.
func use_portal(destination: String, through := false) -> void:
	if net == null or raid == null or not raid.world.safe_zone:
		return
	if not through and (destination.begins_with("world:") or destination in ["home", "leave"]):
		var world := Worlds.get_world(destination.trim_prefix("world:")) if destination.begins_with("world:") else null
		if destination.begins_with("world:"):
			# Refused: said so, with no way in played.
			if world == null or _route(destination.trim_prefix("world:")).is_empty():
				plaza_view.show_notice("That world is not running on this server.")
				return
			if _tour_refuses(world):
				return
		if destination == "home" and _home_route().is_empty():
			return
		# A trip: its way in plays out first, through the portal you stepped
		# into (`_plunge`).
		var gate := PlazaViewScript.portal_at(raid, raid.player.global_position) \
				if raid.player != null and is_instance_valid(raid.player) else null
		var at := gate.global_position + Vector3(0, 1.6, 0) if gate != null else \
				(raid.player.global_position + Vector3(0, 1.6, 0) if raid.player != null and is_instance_valid(raid.player) else Vector3.ZERO)
		var sheet := gate.get_node_or_null("Glimpse") as MeshInstance3D if gate != null else null
		_plunge(at, 1.6, world, use_portal.bind(destination, true), sheet)
		return
	if destination.begins_with("world:"):
		var world := Worlds.get_world(destination.trim_prefix("world:"))
		var way := _route(destination.trim_prefix("world:"))
		if world == null or way.is_empty():
			plaza_view.show_notice("That world is not running on this server.")
			return
		# A squad through a gate lands together, at the outpost its portal
		# would (docs/solo-and-community.md 2.3: the gate takes a muster's
		# squad together). Asked before leaving, which may drop the session.
		var squadded := not (net.social_state.get("squad", {}) as Dictionary).is_empty()
		_leave_raid()
		_show_travel("Travelling to %s..." % world.display_name, world)
		_gate_deploy = true
		if squadded:
			_portal_deploy = true
			_portal_drop = Raid.PORTAL_DROP
		_begin_join(way[0], way[1], 3)
	elif destination.begins_with("muster:"):
		var gate := destination.trim_prefix("muster:")
		net.muster(PlazaViewScript.muster_action(gate, net.social_state), gate)
		if gate == _muster_walk:
			_muster_walk = ""
	elif destination.begins_with("shop:"):
		open_shop(destination.trim_prefix("shop:"))
	elif destination == Arena.ArenaVenue.ID:
		open_arena()
	elif destination == "home":
		open_home_base()
		return
	elif destination == "leave":
		_leave_raid()
		leave_server()
	elif destination == "clans":
		open_clans()
	elif destination == "contracts":
		open_contracts()
	elif destination == "war_room":
		open_war_room()
	elif destination == "market":
		open_market()
	else:
		plaza_view.show_notice("Opening soon.")


## The clan hall's terminal: found, join or leave a clan. The server decides;
## the screen shows what it sends back.
func open_clans() -> void:
	if net == null or raid == null or shop_view != null:
		return
	var panel: Control = ClanPanel.new()
	panel.state = net.clan_state
	panel.asked.connect(func(action: String, a: String, b: String) -> void:
		if net:
			panel.show_message("")
			net.clan_ask(action, a, b))
	var session := net
	var on_change := func(state: Dictionary) -> void:
		if is_instance_valid(panel):
			panel.state = state
			panel.refresh()
	session.clan_changed.connect(on_change)
	panel.tree_exited.connect(func() -> void:
		if is_instance_valid(session) and session.clan_changed.is_connected(on_change):
			session.clan_changed.disconnect(on_change))
	_open_terminal(panel, "Clan hall")


## The contract board by the big screen: take, drop or reroll jobs. The
## server decides; a new account snapshot redraws it
## (`_on_online_account_changed`).
func open_contracts() -> void:
	if net == null or raid == null or shop_view != null:
		return
	var panel: Control = ContractPanel.new()
	panel.account = net.account
	panel.asked.connect(func(action: String, job_id: String) -> void:
		if net:
			net.contract_ask(action, job_id))
	_open_terminal(panel, "Contract board")


## The War Room console before the plaza's big screen: pick a world to see
## its map on the console and on the big screen (for you only), and deploy
## to it as its gate would (`use_portal`).
func open_war_room() -> void:
	if net == null or raid == null or shop_view != null:
		return
	var panel: Control = WarRoomPanel.new()
	panel.world_status = net.world_status
	panel.routes = net.routes
	var room: Node = plaza_view.war_room if plaza_view != null and is_instance_valid(plaza_view) else null
	var session := net
	var on_news := func(_status: Dictionary) -> void:
		if is_instance_valid(panel):
			panel.refresh()
	session.world_status_changed.connect(on_news)
	panel.picked.connect(func(world_id: String) -> void:
		if room != null and is_instance_valid(room):
			room.focus = world_id)
	panel.deploy_asked.connect(func(world_id: String) -> void:
		close_shop()
		use_portal("world:" + world_id))
	panel.tree_exited.connect(func() -> void:
		if room != null and is_instance_valid(room):
			room.focus = ""
		if is_instance_valid(session) and session.world_status_changed.is_connected(on_news):
			session.world_status_changed.disconnect(on_news))
	_open_terminal(panel, "War Room")
	if room != null and is_instance_valid(room):
		room.focus = panel.chosen


## The player market's kiosk in the plaza: buy what other players listed,
## and list your own stash items. The server keeps the board and decides
## every trade; the screen shows what it sends (`market_state`) and your
## account, and is kept fresh while open.
func open_market() -> void:
	if net == null or raid == null or shop_view != null or LaunchScope.holds("market"):
		return
	var panel: Control = MarketPanel.new()
	panel.account = net.account
	panel.state = net.market_state
	panel.asked.connect(func(action: String, item_id: String, a: int, b: int) -> void:
		if net:
			panel.show_message("")
			net.market_ask(action, item_id, a, b))
	var session := net
	var on_change := func(state: Dictionary) -> void:
		if is_instance_valid(panel):
			panel.state = state
			panel.refresh()
	session.market_changed.connect(on_change)
	panel.tree_exited.connect(func() -> void:
		if is_instance_valid(session):
			session.market_ask("close")
			if session.market_changed.is_connected(on_change):
				session.market_changed.disconnect(on_change))
	session.market_ask("view")
	_open_terminal(panel, "Market")


## A storefront in the plaza: the shop screen for that one shop, trading with
## the stash this server keeps for you. The shop screen belongs to the
## economy and is loaded by path, so a game without one just says so.
func open_shop(shop_id: String) -> void:
	if net == null or raid == null or shop_view != null:
		return
	if not ResourceLoader.exists(SHOP_PANEL):
		plaza_view.show_notice("Opening soon.")
		return
	var panel: Control = (load(SHOP_PANEL) as Script).new()
	panel.set("shop_filter", shop_id)
	panel.set("account", net.account)
	panel.connect("buy_requested", func(shop: String, item_id: String) -> void:
		if net:
			net.buy(shop, item_id))
	panel.connect("sell_requested", func(item_id: String, count: int) -> void:
		if net:
			net.sell(item_id, count))
	_open_terminal(panel, str((panel.call("console_tabs") as Array)[0][1]) if panel.has_method("console_tabs") else "Shop")


## Brings a panel up on the terminal of the doorway you stand in (its
## "Screen" node), or on a screen held up in front of you where there is none.
func _open_terminal(panel: Control, title := "Terminal") -> void:
	shop_view = ShopView.new()
	shop_view.name = "ShopView"
	shop_view.panel = panel
	shop_view.title = title
	shop_view.closed.connect(close_shop)
	# The shop comes up on the storefront's terminal, or on a screen held up
	# in front of you where a storefront has none.
	_shop_viewport = SubViewport.new()
	_shop_viewport.name = "ShopScreen"
	_shop_viewport.size = Vector2i(1280, 720)
	_shop_viewport.disable_3d = true
	_shop_viewport.add_child(shop_view)
	raid.add_child(_shop_viewport)
	shop_screen = WorldScreen.new()
	shop_screen.name = "LiveScreen"
	shop_screen.viewport = _shop_viewport
	var stall := PlazaViewScript.portal_at(raid, raid.player.global_position) if raid.player else null
	var mount := stall.get_node_or_null("Screen") as Node3D if stall else null
	if mount:
		mount.add_child(shop_screen)
	else:
		raid.add_child(shop_screen)
		var me := raid.player
		var ahead := Vector3(me.get_aim_dir().x, 0, me.get_aim_dir().z).normalized() if me else Vector3.FORWARD
		var at := (me.get_eye_position() if me else Vector3.ZERO) + ahead * 1.4
		shop_screen.global_transform = Transform3D(Basis.looking_at(ahead), at)
	shop_screen.focus()
	_show_overlays(false)
	# Nothing changes here until the server answers; a refusal says why.
	net.lobby_error.connect(func(reason: String) -> void:
		if shop_view != null and is_instance_valid(shop_view) and shop_view.panel.has_method("show_message"):
			shop_view.panel.call("show_message", reason))
	if controller != null and is_instance_valid(controller):
		controller.input_blocked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The HUD, nameplates, plaza prompts and the weapon in your hand step aside
## while a screen in the world is in use, so nothing is drawn over it.
func _show_overlays(on: bool) -> void:
	for layer: CanvasLayer in [hud, nameplates, plaza_view]:
		if layer != null and is_instance_valid(layer):
			layer.visible = on and (layer != nameplates or GameSettings.show_nameplates)
	# The weapon in your hand stays with your own camera; keep it out of the
	# screen's way.
	if controller != null and is_instance_valid(controller) and controller.actor != null \
			and is_instance_valid(controller.actor):
		controller.actor.hand.visible = on and not controller.actor.is_dead


func close_shop() -> void:
	if shop_view == null:
		return
	if shop_screen != null and is_instance_valid(shop_screen):
		shop_screen.unfocus()
		shop_screen.queue_free()
	shop_screen = null
	if _shop_viewport != null and is_instance_valid(_shop_viewport):
		_shop_viewport.queue_free()
	_shop_viewport = null
	shop_view = null
	_show_overlays(true)
	if controller != null and is_instance_valid(controller) and raid != null:
		controller.input_blocked = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The plaza's door to your home base. The base shows the stash this server
## keeps for you, which a world's lobby has at hand, so the trip goes by way
## of the first world's lobby (every lobby is your base); the base's own door
## leads back to the plaza.
func open_home_base() -> void:
	if net == null or raid == null:
		return
	var way := _home_route()
	if way.is_empty():
		return
	_leave_raid()
	_show_travel("Going home...")
	_begin_join(way[0], way[1], 3)


## Where the world `id` (or the arena) runs, as the server you are on told
## it: [host, port], or [] if it does not run there. A route on another
## machine belongs to the same servers, so the sign-in token goes with you.
func _route(id: String) -> Array:
	if net == null:
		return []
	var where: Variant = net.routes.get(id)
	if typeof(where) == TYPE_INT:
		return [_join_address, where]
	if typeof(where) == TYPE_STRING:
		var way := NetSession.split_address(where)
		if not way.is_empty() and not _tickets.has(way[0]) and _tickets.has(_join_address):
			_tickets[way[0]] = _tickets[_join_address]
		return way
	return []


## Where your base on this server is kept: the lobby of its first raid world.
func _home_route() -> Array:
	for world in Worlds.raid_worlds():
		var way := _route(world.id)
		if not way.is_empty():
			return way
	return []


## Whether the server you are on (or were last on) is the plaza's.
func _at_plaza() -> bool:
	return _plaza_port >= 0 and _join_port == _plaza_port and _join_address == _plaza_address


## Could not connect or sign in, or the connection dropped in the lobby.
func _on_online_failed(reason: String) -> void:
	_recovery_code = ""
	_pending_visit = ""
	var was_refused := net != null and (net.refused or net.outdated != "" or not net.identity_changed.is_empty())
	if net:
		if net.refused:
			_join_attempts = 0
		if net.outdated != "":
			# A version mismatch is not a missing server: no starting one of
			# our own instead. An older game is pointed at the update.
			_door_fallback = false
			phone.set_update_needed(net.outdated == "client")
		if not net.identity_changed.is_empty():
			# Not a missing server either: a different one at that address.
			# The phone's Servers app warns, and trusting it is the player's call.
			_door_fallback = false
			var changed := net.identity_changed.duplicate()
			changed["address"] = "%s:%d" % [_join_address, _join_port] \
					if _join_port != NetSession.DEFAULT_PORT else _join_address
			phone.set_server_changed(changed)
		net.queue_free()
		net = null
	if _reconnect_until > 0:
		# Reconnecting after a drop: keep trying until the window closes,
		# unless the server said no or our own server has stopped.
		if not was_refused and Time.get_ticks_msec() < _reconnect_until and not _hosted_server_stopped():
			hub.set_online_status("Connection lost. Reconnecting...")
			await get_tree().create_timer(1.0).timeout
			if net == null and raid == null and _reconnect_until > 0:
				_join_attempts = 1
				_try_join()
			return
		_end_reconnect(reason if was_refused else _reconnect_note)
		return
	if _join_attempts > 0 and _hosted_server_stopped():
		_join_attempts = 0
		reason = "Your server stopped before it was ready."
	if _join_attempts > 0 and _join_deadline > 0 and Time.get_ticks_msec() > _join_deadline:
		_join_attempts = 0
		reason = "Your server took too long to start."
	if _join_attempts > 0:
		# A server we just started needs a moment before it listens.
		await get_tree().create_timer(1.0).timeout
		if net == null and raid == null:
			_try_join()
		return
	_join_deadline = 0
	if _host_restarts_left > 0 and _server_pid > 0 and raid == null and _plaza_port < 0 and _lobby_port < 0:
		# A server of your own that never let you in: start it once more.
		_host_restarts_left -= 1
		_start_local_server(_host_world)
		if net != null:
			hub.set_online_status("%s Starting it again..." % reason)
			return
	_host_restarts_left = 0
	_remember_address = ""
	_portal_deploy = false
	_gate_deploy = false
	if _door_fallback and _lobby_port < 0 and raid == null:
		# The server the door remembers is not there: start your own instead.
		# The address stays remembered for the next time you head out.
		host_and_join()
		if net != null:
			hub.set_online_status("Could not reach %s. Starting a server of your own..." % _server_name(Profile.door_server()))
			return
	_door_fallback = false
	_stop_local_server()
	_plaza_port = -1
	hub.leave_lobby()
	if _lobby_port > 0:
		reason = "Could not enter the arena: %s" % reason
		_join_port = _lobby_port
		_join_address = _lobby_address
		_lobby_port = -1
	hub.set_online_status(reason)
	# Back home on the local stash, with a word on what went wrong. A base
	# open on the server's stash falls back to the local one.
	if raid == null:
		await go_home()
		_refresh_base()
		_update_door()
	if base_hud:
		base_hud.show_notice(reason)


## The connection dropped after signing in: in a lobby, in the plaza or out
## in a world. The game quietly tries to get back in (DESIGN.md section 14,
## "Reconnect on its own"): the same server, the same sign-in, for
## `reconnect_window`. Out in a world your body stands where you left it for
## its sign-out time (`Raid.remove_player`), and getting back before that
## ends puts you in it again (`NetSession._back`). Only if every try fails
## do you go home, with word of what happens to the body.
func _on_online_disconnected() -> void:
	var in_arena := raid is Arena
	var was_safe := raid != null and raid.world.safe_zone
	var at_stake := raid != null and not was_safe and not in_arena
	var replaced := net != null and net.replaced
	# Back to the same place: the lane keeps pointing at it (unaimed, it
	# showed every world's name on the way to the Concourse).
	var back_to: WorldDef = raid.world if raid != null else _travel_to
	_leave_raid()
	_reconnect_note = ("Lost the connection to the server." if not at_stake
			else "Lost the connection to the server. Your body stays in the world for a moment. "
			+ "If it survives, what you carried goes back to your stash there.")
	if in_arena:
		_reconnect_note = "Lost the connection to the arena. Your gear is safe."
	if replaced:
		_end_reconnect("Your account signed in from another game, so this one left the server.")
		return
	_reconnect_body = at_stake
	_reconnect_until = Time.get_ticks_msec() + int(reconnect_window * 1000.0)
	_show_travel("Connection lost. Reconnecting...", back_to)
	_begin_join(_join_address, _join_port, 1)


## Reconnecting failed: home on the local stash, saying why.
func _end_reconnect(reason: String) -> void:
	_reconnect_until = 0
	_reconnect_body = false
	_join_attempts = 0
	_stop_local_server()
	_plaza_port = -1
	if _lobby_port > 0:
		_join_port = _lobby_port
		_join_address = _lobby_address
		_lobby_port = -1
	hub.leave_lobby()
	hub.refresh({})
	hub.set_online_status(reason)
	await go_home()
	if base_hud:
		base_hud.show_notice(reason, 8.0)


## Signed in again after a drop: what to tell the player about the body
## they left, if anything. Ends the reconnecting.
func _reconnected_notice() -> String:
	if _reconnect_until <= 0:
		return ""
	var had_body := _reconnect_body
	_reconnect_until = 0
	_reconnect_body = false
	if net == null or net.resuming:
		return ""
	if net.missed_outcome == "left":
		return "Back online. Your body signed out while you were away: what it carried is in your stash."
	if net.missed_outcome == "died":
		return "Back online. Your body was killed while you were away."
	return "Back online." if not had_body else "Back online. Your body was no longer out there."


## One online life ended. The server has already settled it into your account
## there, and nothing is written to the local profile. A death keeps you in
## the world; a finished sign-out goes back to the lobby.
func _on_online_finished(result: Dictionary) -> void:
	_tour_life_ended(result)
	_sign_out_sound(result)
	_safety_net_news(result)
	_contract_news(result)
	if result.get("outcome", "") == "died" and not result.get("abandoned", false):
		_show_death(result)
		return
	_leave_by_portal(result, _return_to_lobby.bind(result))


func _return_to_lobby(result: Dictionary) -> void:
	if net == null:
		return
	var account := net.account
	var was_safe := raid != null and raid.world.safe_zone
	# Through a portal out of the world to another world or the arena: the
	# gear went home with the sign-out, and the trip goes on from there
	# (worked out while this session still knows the routes).
	var door := str(result.get("door", ""))
	var onward: Array = _onward_route(door) if not was_safe and Portal.goes_on(door) else []
	_leave_raid()
	hub.update_account(account)
	hub.refresh(result)
	if was_safe:
		# Signing out of the plaza itself leaves the server.
		leave_server()
		return
	if not onward.is_empty():
		if door == Arena.ArenaVenue.ID:
			# Leaving the arena comes back to this server's lobby: your base.
			_lobby_port = _join_port
			_lobby_address = _join_address
			_show_travel("Entering the arena...")
		else:
			_gate_deploy = true
			_portal_deploy = true
			_portal_drop = _take_landing(door)
			_show_travel("Travelling to %s..." % Portal.title_of(door), Worlds.social_world() if door == Portal.PLAZA else Worlds.get_world(door))
		_begin_join(onward[0], onward[1], 3)
		return
	# Back to the plaza if the server has one, else to the lobby. Through a
	# portal home it is your base: this world's lobby, whose door leads back
	# out to the plaza.
	if _plaza_port >= 0 and result.get("door", "") != Portal.HOME:
		_show_travel("Returning to %s..." % Worlds.social_world().display_name, Worlds.social_world())
		_begin_join(_plaza_address, _plaza_port, 3)
		return
	_show_travel("Going home..." if result.get("door", "") == Portal.HOME else "Returning to your base...")
	_begin_join(_join_address, _join_port, 3)


## Where a sign-out through a portal out of a world goes on to once the gear
## is home (`door`, the result's): [host, port] for another world (landing at
## its gate outpost) or the arena, or [] for home and the plaza, which
## `_return_to_lobby` reaches the usual way, and for a world these servers do
## not run (then it ends where any sign-out does).
func _onward_route(door: String) -> Array:
	if net == null:
		return []
	if door == Arena.ArenaVenue.ID:
		var arena := _route(door)
		return arena if not arena.is_empty() else [_join_address, _join_port + ARENA_PORT_OFFSET]
	var world := Worlds.get_world(door)
	if world == null or world.safe_zone or door == net.world_id:
		return []
	return _route(door)


## Disconnects from the lobby: back to the plaza if the server has one, else
## home to your solo base.
func leave_server() -> void:
	if raid != null:
		return
	_join_attempts = 0
	_lobby_port = -1
	if net:
		net.queue_free()
		net = null
	hub.leave_lobby()
	if _plaza_port >= 0 and not _at_plaza():
		# Leaving a world's lobby (your base on this server) leads back to the
		# plaza, onto the ring round its spire, not off the server.
		_show_travel("Returning to %s..." % Worlds.social_world().display_name, Worlds.social_world())
		_begin_join(_plaza_address, _plaza_port, 3)
		return
	_plaza_port = -1
	_drop_ahead()
	if not _keeps_server():
		_stop_local_server()
	if base == null and Look.enabled and _cover != null:
		# From out in a place, down the lane like any other way home.
		_lane_trip("Going home...", null, go_home)
		return
	hub.set_online_status("")
	go_home()


## On a server you host yourself your account is your profile: every fresh
## copy of it the server sends while you are not out in a world becomes your
## profile too, so going home keeps what you did there. (While deployed the
## account is missing the gear you carry; the profile keeps it until the life
## is settled, as the server would after a crash.) Anyone else's server keeps
## a stash of its own.
func _keep_profile_in_step(account: Dictionary) -> void:
	if _is_own_server(_join_address, _join_port) and account.get("ok", false) \
			and not account.get("deployed", false) and Profile.save_path == _hosted_save:
		Profile.adopt_account(account)


## Tells a server of our own this game is still here (see `HOST_HEARTBEAT`).
func _beat() -> void:
	_beat_left = HEARTBEAT_EVERY
	var file := FileAccess.open(HOST_HEARTBEAT, FileAccess.WRITE)
	if file != null:
		file.store_string(str(Time.get_unix_time_from_system()))
		file.close()


## Whether the game that started a server has stopped touching `path`.
static func heartbeat_stale(path: String, now := -1.0, stale_after := float(HEARTBEAT_STALE)) -> bool:
	if not FileAccess.file_exists(path):
		return true
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	return now - float(FileAccess.get_modified_time(path)) > stale_after


## On the way to a server of your own, not let in yet: a server that has
## stopped, or the trip's deadline passing, ends this try now rather than
## after the join's own timeout (`_on_online_failed` starts it again once).
func _watch_host_trip() -> void:
	if _join_deadline <= 0 or net == null or not net.account.is_empty():
		return
	var reason := ""
	if _hosted_server_stopped():
		reason = "Your server stopped before it was ready."
	elif Time.get_ticks_msec() > _join_deadline:
		reason = "Your server took too long to start."
	if reason != "":
		_join_attempts = 0
		_on_online_failed(reason)


## The server this game started is no longer running.
func _hosted_server_stopped() -> bool:
	return _is_own_server(_join_address, _join_port) and not OS.is_process_running(_server_pid)


func _stop_local_server() -> void:
	if _server_pid > 0:
		OS.kill(_server_pid)
		_server_pid = -1
	_server_port = -1
	_server_for = ""


static func _arg(args: PackedStringArray, flag: String, fallback: String) -> String:
	var index := args.find(flag)
	if index >= 0 and index + 1 < args.size():
		return args[index + 1]
	return fallback


## What a storefront's terminal shows: the shop panel on the screen's dark
## glass, and a way out (the button or Esc).
## The new player's tour's guide (`_tour_guide_tick`): a soft amber column
## of light standing on the thing the current step wants you to use, the
## step written over it with how far it is, seen through walls so it leads
## you from anywhere in the place. Only you see it, it is never solid, and
## it fades its column as you get close, leaving the words over the thing.
## View only: it reads the body's position and changes nothing.
class TourGuide:
	extends Node3D

	## Seconds between looks for where the step's thing is (a depot moves
	## nearer as you walk; a rack's weapon goes on).
	const LOOK_EVERY := 0.5
	const INK := Color(1.0, 0.78, 0.36)

	## Where it stands (the thing's own position).
	var target := Vector3.ZERO
	## The step's objective, written over it.
	var text := ""
	## The column's height over the thing, metres.
	var height := 2.4
	## Within this many metres the column fades out; the words stay.
	var near := 3.5
	## How fast it glides to a new spot, per second.
	var glide := 6.0

	var _column: MeshInstance3D
	var _ring: MeshInstance3D
	var _label: Label3D
	var _material: StandardMaterial3D
	var _time := 0.0
	var _placed := false

	func _init() -> void:
		top_level = true
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_material.no_depth_test = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.albedo_color = Color(INK, 0.5)
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.015
		shaft.bottom_radius = 0.06
		shaft.height = height
		shaft.radial_segments = 12
		shaft.rings = 1
		shaft.material = _material
		_column = MeshInstance3D.new()
		_column.name = "Column"
		_column.mesh = shaft
		_column.position = Vector3(0.0, height * 0.5, 0.0)
		_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_column)
		var torus := TorusMesh.new()
		torus.inner_radius = 0.34
		torus.outer_radius = 0.4
		torus.rings = 24
		torus.ring_segments = 6
		torus.material = _material
		_ring = MeshInstance3D.new()
		_ring.name = "Ring"
		_ring.mesh = torus
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)
		_label = Label3D.new()
		_label.name = "Words"
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.fixed_size = true
		_label.pixel_size = 0.0013
		_label.font_size = 40
		_label.outline_size = 10
		_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
		_label.modulate = INK.lightened(0.35)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_label.render_priority = 2
		add_child(_label)

	## Moves it toward `target` and writes the words for a body at `from`.
	func follow(from: Vector3, delta: float) -> void:
		if not _placed:
			global_position = target
			_placed = true
		else:
			global_position = global_position.lerp(target, clampf(glide * delta, 0.0, 1.0))
		_time += delta
		var away := Vector2(from.x - target.x, from.z - target.z).length()
		var lit := clampf((away - near * 0.5) / near, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(_time * 3.0)
		_material.albedo_color = Color(INK, lerpf(0.0, 0.32 + 0.2 * pulse, lit))
		_column.visible = lit > 0.01
		_ring.scale = Vector3.ONE * (1.0 + 0.12 * pulse)
		_ring.visible = lit > 0.01
		var top := height if lit > 0.01 else 0.7
		_label.position = Vector3(0.0, top + 0.25, 0.0)
		_label.text = text if away < near else "%s\n%d m" % [text, roundi(away)]

	## The words over it now (for tests).
	func words() -> String:
		return _label.text


class ShopView:
	extends Control

	signal closed

	var panel: Control
	## The terminal's name, big at its top.
	var title := "Terminal"
	## Where it stands, over the title.
	var crumb := "The Concourse"
	## The console frame it wears, the same as the base's stations.
	var console: ConsoleScreen

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		console = ConsoleScreen.new()
		console.crumb = crumb
		console.title = title
		console.closed.connect(func() -> void: closed.emit())
		add_child(console)
		# A page with a layout of its own (the shops) fills the frame; a
		# plain column scrolls in it.
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		console.add_page(panel, title, not panel.has_method("console_tabs") and not panel.has_method("console_action"))
		console.offer([panel])
		TerminalStyle.dress(self)

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			closed.emit()
