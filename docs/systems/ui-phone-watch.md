# Phone, watch and menus

Rules for the phone and its settings, emotes and shortcut keys, bug reports, the new player's tour, opening in the world, menus in the world and the watch. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- The phone (`core/phone/phone.gd`) is the game's menu and only a view. Online,
  presence, contacts, messages, invites and news live on the server in
  `SocialService` (`core/social/social_service.gd`), keyed by the account id
  the peer signed in with, never by anything the client claims. `NetSession`
  turns phone requests into service calls and pushes each affected player a
  fresh `social_state` snapshot. A feature that adds a new place a player can be
  (base, social hub) reports it with `NetSession._set_presence(peer, where)` and
  a name in `SocialService.PLACE_NAMES`. Settings › Input lists
  every key once (Caleb: "easy to read and adjust"), in the groups of
  `Phone.KEY_GROUPS` (movement, combat, melee, gear, watch and phone,
  world and vehicles), a short name on the left and the key as a cap on
  the right from the live `InputMap`; a new input action needs a row in
  `KEY_GROUPS` and in `Phone.CONTROLS` (tests fail otherwise).
  `CONTROLS` is the how-to-play guide (flying, melee, the watch, vehicles),
  folded under the keys a section at a time (`Phone.guide_open`); a
  changed control needs its row's wording updated there. Clicking a cap
  and pressing a key or mouse button rebinds it (`Phone._capture_rebind`,
  `GameSettings.rebind`): an action already on that key takes the old one,
  so no two share a key, and the swap is said at the top
  (`Phone.swap_note`); Esc or a left click keeps it. A changed key has a
  reset beside its cap (`GameSettings.reset_binding`, which swaps back
  whatever took its old key) and "Reset every key" puts all back. Only
  what differs from `InputSetup`'s defaults is saved (`key_binds`, laid
  over the defaults by `GameSettings.apply_bindings`). News has two tabs
  (`Phone.NEWS_TABS`): the updates, and a roadmap
  (`SocialService.GAME_ROADMAP`, now, next and later, drawn from
  DESIGN.md and design-gaps.md with no dates); keep it in step with the
  gap list when a row is built or the plan changes.
  The screen keeps to the approved palette (`Phone.SYS` cyan for the
  device's systems, `Phone.MARK` amber only for marks that ask for you,
  unread counts, the notice light, a key waiting to be pressed, and
  `Phone.WARN` red for errors and blocked players), headings and the
  maker's mark (VERGE) in Oxanium (`Phone.display_font`), and nothing
  drawn that means nothing: no grid, emblem or vents (Caleb's call). A
  button set in a row keeps its words on one line (`Phone.fit_to_glass`),
  and a row of several buttons is a flow that wraps inside the glass.
  The home screen shows the time once, in the status bar. Over the apps it
  has two readings only (`Phone._update_readouts`): who is about, with the
  faces of friends and squad (a tap on one opens them), and the one thing
  most worth a look, an invite before an unread message before the news.
  An app has one name, on its icon and its page. See "People on the phone"
  below for the rows. A chat is
  bubbles, yours on the right, over a typing box held under the page
  (`Phone._dock`). The phone
  is a thing in the hand, never an overlay, and every view shows the same
  one: a rugged slab (`core/phone/handheld.gd`, its origin its middle) that
  lies in the palm of the character's own right hand, the fingers round its
  far edge and the thumb up its near one. The hand goes to the pocket on the
  front of the right thigh, draws it out, swings it up and out to the right and puts
  it back the same way (`Locomotion.phone_pose`, timed by
  `ActionPose.phone`: `phone_out_time`, `phone_away_time`), driven by
  `ActorCommand.phone`, a held flag, so everyone sees it. The phone hangs on
  the wrist's bone (`ActorSkin._update_phone`) and never moves in the hand;
  it shows only from the pocket on. A weapon is put away before the hand
  goes for it and drawn only once it is back (`ActorSkin.phone_busy`),
  quicker if fire or aim is held (`phone_drop_time`). `ActorSkin.handheld`
  answers only once it is up to be read (`phone_read_at`), which is when the
  view zooms in and the hologram rises. By eye:
  `visual_check.tscn -- <dir> --phone-hold-only`. Your own
  phone puts its screen, a `SubViewport` drawn with the device's frame and
  chin keys, on that handheld's face (`Phone.set_holder`,
  `ActorSkin.set_phone_screen`) and clicks are cast onto it; other players'
  show lit glass. It is held at chest height out to the right, past the
  shoulder and below the face (`Locomotion.phone_from_neck`), the head turned
  to it (`phone_look_aside`), the same hold in both views. Caleb's call: held
  in front of the chest, the back hid the phone and its light from the
  third-person camera. First person
  reads and clicks the handheld's own face: the eyes turn and drop to it
  (`PlayerController.phone_view_yaw`, `phone_view_pitch`) and the view
  zooms in until it stands `PlayerController.phone_zoom` of the view's
  height (`phone_zoomed`, `phone_fit_fov`). Third person never moves the
  camera for the phone (Caleb's call, replacing the old reading view and
  zoom): the screen is thrown up off the handheld as a hologram, like the
  watch's card off the wrist (`Phone.HoloScreen`, view only, your own
  phone only). It stands just past the character from the camera
  (`behind`), right of the crosshair, drawn over the world so a wall or
  the ground beside you never hides it (Caleb's "fix the projected phone":
  it used to be depth tested, and a wall to your right swallowed it),
  `tall` of the view's height and square to the camera so its text reads
  (scaled along its own axes, `scaled_local`: `Basis.scaled` stretches
  along the world's and skewed it whenever the view turned),
  on solid dark glass (`backing` 1, `TINT`): at 0.75 a base's bright
  lights showed through its words (Caleb's shots), so nothing behind it
  shows now; it still reads as a hologram by its light, scan lines and the
  beam. Where it stands follows Caleb's sketch: right of
  the crosshair, far enough past the hand to show the light between them,
  its middle a little over the view's (`across`, `lift`), and
  the light runs from the device into its near edge like a projector's cone
  (`beam_reach`); clicks are cast onto it (`HoloScreen.card_point`)
  instead of the device. Its text stays sharp drawn smaller than its
  texture because the hologram shader takes four taps across each
  pixel's footprint (`Hud.Wrist.HOLO_SHADER`, a viewport texture has no
  mipmaps), and its scan lines are faint (`HoloScreen.line_depth`) so they
  never dim a line of text. While the Mirror app is up (a mirror in first
  person, the dressing room in third) the body stops reading the phone and
  stands as it is to be looked at (Caleb's call): the phone out of the
  hand and the arms easy at the sides, the weapon still worn
  (`ActionPose.mirror_stand`, the plain `idle` clip), sent as the held
  "mirror" stance after the emotes (`Emotes.POSES`,
  `PlayerController.mirror_pose`), so every view, the glass and other
  players see the same stand. With nothing in the hand the screen stands
  on its own right of the body, a little further out
  (`HoloScreen.side`, `side_across`), opening where it stands, with no
  beam (Caleb: the projection was in the way). The Mirror app (Caleb's pick): in first person a
  mirror stands square in front of the body, never along the camera, close
  enough that you stand large in it (`Mirror.distance`), and wide enough
  to fill the view behind both you and the phone's screen
  (`Mirror.width`, `side_offset`), so no edge of it runs down the middle.
  Its reflection is drawn at about the screen's own sharpness
  (`Mirror._fit_resolution`, with the main view's smoothing and model
  detail) and the dressing light puts no glint on its frame. Caleb's "make the
  mirror easy to use and clear": the phone in the hand was too small to
  read with the mirror in view and you too small in the glass, so in first
  person the view frames your reflection, you left of the middle the whole
  body tall (`PlayerController.mirror_frame`, `mirror_left`, `mirror_fill`,
  view only: `yaw`, `pitch` and the aim stay put), and the phone throws its
  screen up beside you as the same hologram third person reads
  (`Phone._hold`); the phone in your hand is left out of the eyes' camera
  meanwhile, as your head is, so it never stands in front of your
  reflection (`Phone._keep_device_from_eyes`), and the hologram is kept out
  of the mirror's camera. In third person there is no mirror
  but a dressing room, framed as a game's wardrobe screen is (Caleb's "the
  angle is weird"): the camera swings round to the character's front
  three-quarter (`PlayerController.dressing_room`, `_dress_view`,
  `dressing_angle`), out at chest height (`dressing_distance`,
  `dressing_height`), and narrows its field of view until the whole body
  stands `dressing_fill` of the view, left of the middle (`dressing_left`)
  with the phone's screen on the right; a long lens from further off keeps
  the body in proportion, and a wall behind keeps the camera closer and
  widens the view to fit. Where it stands is found by sweeping a sphere
  wider than the camera out from the body (`_dress_clear`,
  `dressing_clearance`, never nearer than `dressing_near`), so a pillar or
  the wardrobe's own edge just beside the line pulls it in too instead of
  sliding across the near side of the frame as the view is turned. On the
  way in and out the camera swings round the body on an arc, angle,
  distance and height each eased and never nearer than
  `dressing_swing_clear`, not in a straight line, which cut through the
  head (playtest round 2's one frame of a giant face);
  `tests/dressing_room_tests.gd` checks both at the base's wardrobe. The base's wardrobe in third person turns you
  from its glass first (`Main._use_wardrobe`), so the camera has the room
  to stand in. Choosing a face row (hairstyle, facial hair, hair colour,
  eyes: `Phone.FACE_PICKS`, `mirror_on_face`) brings either view in close
  on the face (`PlayerController.mirror_focus`, `dressing_close`); every
  other row, the outfit and armour among them, keeps the whole body in view,
  and the app always opens on its first row (`Phone._sync_mirror`) so a hair
  row left from last time never opens close on the head; and the
  page says how to use it at the top,
  and a drag beside the hologram turns the view round you
  (`Phone.dressing`, `dressing_dragged`, `dressing_turn`). Switching view
  with the app up swaps one for the other (`Main._keep_mirror_view`), and
  either way a key light stands high off your front three-quarter and a
  fainter rim light behind the other shoulder, so the outfit shows and
  stands off a dark room whatever the sun does
  (`Main._make_dressing_light`, `dressing_rim_energy`, view only). The Mirror app's wheel works like a watch icon:
  it moves between rows, a click opens one for the wheel to turn, a right
  click closes it (`Phone._mirror_mouse`), and the page scrolls to keep
  the chosen row in view (`Phone._keep_in_view`, once the redrawn rows are
  laid out). The device and its text are sized to be read at that hold
  (`Handheld.HEIGHT`, `Phone.text_scale`, the first-person zoom and the
  hologram's size, Caleb's feedback); make it readable by size and zoom,
  never by bringing it to the face.
  The other hand hangs at the side while the phone is out
  (`Locomotion.phone_rest`). A new app is an entry in `Phone.APPS` with a line glyph in
  `Phone.AppIcon`. Going online is the Servers app (Caleb's call: no Uplink
  console in the base): it asks `Main` to host, join by address or leave
  (`host_requested`, `join_requested`, `leave_server_requested`) and shows
  `Hub.set_online_status`'s line (`Phone.set_link_status`). Settings are grouped in `Phone.SETTINGS_TABS`, and the dev
  switches live only on the Dev tab.
  Quitting the game is two taps from any page (Caleb's call): the status
  bar's power button (`Phone.PowerButton`) and Settings' System tab both
  go through `Phone.ask_quit`. The first tap arms it for
  `quit_confirm_time` and says what quitting does to the gear carried
  there (`Phone.quit_note`, read from `Main.quit_note`), the second asks
  `Main.quit_game`. Closing the window goes through the same call
  (`auto_accept_quit` is off in a game), so it never skips a solo
  countdown. Solo out in a world `quit_game` leaves the body standing
  as a server would (`Raid.remove_player`, hands off it) and closes once
  the life is settled; asked again meanwhile, it quits at once.
  Settings live in
  `core/settings/game_settings.gd` (its own save file); a server never reads them.
  Each one is a row in `GameSettings.SCHEMA` (its tab, section, kind,
  label, default and range or choices) plus its typed var, and the phone
  draws every tab's settings from that table (`Phone._draw_setting_rows`),
  so a new setting never touches the phone.
- Saved looks, locked rows and trying on (the player model review's step 7),
  all in the Mirror app and all in `CharacterPanel`; checks in
  `tests/saved_looks_tests.gd`, pictures with `--saved-looks-only`.
  - A saved look is what the mirror sets (`Human.mirror_look`): never the
    armor paints or the thruster trail, which are picked at the base's
    stands and stay as they are when a look is put on. Six at most
    (`Human.SAVED_MAX`), in the local profile (`Profile.saved_looks`, one of
    `WHO`), so no server hears of them. They are kept as chosen, owned or
    not; what may be worn is checked when one is put on (`wear_saved`), and
    plain clothes stand in for the rest. Each is a whole-body picture
    (`LookPictures`, a `PictureSheet`). The one worn is lit; removing it
    takes two taps.
  - A row's padlock only holds it against "Surprise me". A locked piece of
    clothing keeps the body it is cut for.
  - Trying on offers the clothing the Tailor sells (`Economy.stock`), never
    an outfit nothing hands out. What is tried on is in
    `CharacterPanel.appearance` but not in `worn()`: only `worn()` is ever
    announced (`changed`), saved or sent, so nobody else sees it and no
    server is asked. `Main._wear_look` puts it on this game's copy of the
    body, `_keep_try_on` puts it back if the server's word on the look
    takes it off, and it comes off when the Mirror app goes.
  - The wheel only moves between rows, so the page shows its top on the
    first row and its end on the last (`Phone._draw_mirror`).
- People on the phone (the interface review's "portraits, one main action
  per row, the rest behind a tap"): a person is one row wherever they are
  listed (`Phone._person`): portrait, name, where they are, one button
  (Join a friend out in a world, else Message; Unblock; on Recent, Add
  friend) and an arrow. A tap on the row opens it on everything else, one
  row at a time (`person_open`); a new thing to do with someone goes in
  that list, never as a second button on the shut row. Contacts is in
  groups (squad, heading out, friends, on this server, offline, blocked)
  and nobody is in two. Keep a page's words short: a line, not a
  paragraph, and nothing drawn for an empty list but one line.
  A portrait (`FacePictures.Portrait`) is the person's own body in the look
  they wear, bare headed, or their initials if this phone has never seen
  them. Looks are learned from bodies in your world (`Phone._learn_faces`:
  their "account" and "appearance" metas, when the phone opens and when the
  social state changes) and kept in `user://phone_faces.json`
  (`Phone.Faces`), so nothing is asked of a server and the snapshot stays
  small. Portraits and the lists' item pictures are both a `PictureSheet`
  (`core/ui/picture_sheet.gd`): one texture, each picture made once when a
  row in view asks for it. See the pages with
  `visual_check.tscn -- <dir> --phone-people-only`;
  `tests/phone_people_tests.gd` checks them.
- The Notes app holds what you have read out in the worlds; its rules are in
  `lore.md`. With the phone in hand no prompt offers
  anything to use (`Hud`), since no key reaches out then.
- Emotes (DESIGN.md "Emotes", `core/visual/emotes.gd`): picked on the
  emote key's quick wheel (below; they left the watch, Caleb's call), played by the
  controller as the held `ActorCommand.emote` (in the stance's byte,
  `EMOTE_SHIFT`), so they predict and replicate with no message of their
  own, and posed on the one body (`ActionPose.emote`, timed by each view;
  `Locomotion._emote_body` and `emote_pose`), the same in both views. View
  only: nothing in the simulation reads one. Moving, firing, drawing, the
  phone or watch, a vehicle or the air ends one, and starting one puts the
  weapon away (`PlayerController._tick_emote`). Only the cheer and the
  dance are heard (`docs/systems/audio.md`). A new emote is an
  `Emotes.IDS` entry and a pose (a held stance off the wheel, like the
  Mirror's, is an `Emotes.POSES` entry and never plays as an emote); check by eye with `visual_check.tscn --
  <dir> --emotes-only`. The emote key's quick wheel comes up without the
  watch (`PlayerController.open_emote_wheel`, `emote_wheel_open`; the
  mouse picks a slice, `wheel_slice`, and never turns the view while it is
  up), drawn on the visor (`VisorHud._draw_emote_wheel`) or, with no
  working visor, as a hologram from the wrist (`Hud.EmoteHolo`,
  `emote_wheel_holo`), the same in both views. Its outer ring holds the
  quick-chat lines (`QuickChat`, `core/social/quick_chat.gd`;
  docs/solo-and-community.md 2.2): a longer pull past `emote_wheel_ring`
  picks the line on the same slice (`Emotes.wheel_*` count the emotes, then
  the lines), and a click says it (`PlayerController.say_line`, at most one
  each `QuickChat.COOLDOWN`). A line is held as `ActorCommand.say` (four
  bits of its own from `FLAG_SAY_SHIFT`, in the inputs' top byte, held so
  the states keep it) for `QuickChat.SECONDS`, never ends an emote and is
  not cut short by moving. `QuickChat.View` (one per world, made by
  `Main`) looks at the players' `cmd.say` a few times a second and, for a
  new line said within `HEAR_RANGE`, puts a `SpeechPanel` card over the
  speaker's head (not your own with the camera in your head) and sends it
  to the phone's nearby log (`Phone.add_nearby_line`, the read-only
  "Nearby" conversation in Chat, never counted unread, the last
  `NEARBY_KEEP` lines). A line from someone the player muted shows
  nowhere: the server sends each player's body with its account id
  (`actor.get_meta("account")`), and the view asks `Main._has_muted`. Only
  players say lines; a new line is a `QuickChat.IDS` entry (eight, one a
  slice). Flying in first person the
  watch also throws a small hologram of your own body into the corner of
  the view (`FlightHolo`; its rules are in `camera-and-views.md`), turned
  off by the phone's "Flight hologram" toggle on the view tab
  (`GameSettings.flight_hologram`). Shortcut keys (DESIGN.md "Shortcut keys") only
  raise the same watch or take out the same phone at an icon or app
  (`PlayerController.watch_shortcut`, `quick_emote`, `Phone.shortcut`),
  never a menu of their own; a new one is an `InputSetup` action and a
  `Phone.CONTROLS` row, and no two actions share a key (a test checks it).
- The phone's pop-ups (`Phone.show_notice`) come one at a time in the order
  sent, never over each other (Caleb's "they stack in random order"): one
  sent while another is up waits (`notices_kept`, the oldest plain one
  dropped past it), the same words are never queued twice, and a `key`
  names news that a newer one replaces, up or waiting, so a stale step or
  update notice is never shown (`drop_notice` takes one down). `first`
  puts one ahead of plain news (the tour's step). While the screen is
  covered between places (`notices_paused`, set by `main.gd`) the one up
  keeps its time. A new kind of news that can go stale sends a key.
  A pop-up is never flat on the view (the immersion rule): it drops in as
  a banner across the top of the phone's own glass (plain glass with a
  hairline round it, no accent bar down one side), and while the phone
  is away the same words are thrown up as a hologram (`Phone.NoticeHolo`,
  view only, your own, never in a mirror). Caleb's "come in more
  immersively, lose the border on the left": it is light, never a card.
  No panel and no edge bar, only the words in the hologram tint over a
  soft haze with no edge of its own (`HAZE_SHADER`) and a hairline of
  light they stand on (`RULE_SHADER`). It arrives as the watch's card
  does: the line draws out (`draw_time`), the words' plane unfolds up off
  it (`open_time`) and the words decode in left to right (`type_rate`),
  with a quiet `watch_tick`; it leaves by folding back onto the line,
  which then draws in. First person it stands ahead, above and right of
  the eyes along the body's heading; third person that spot sat on the
  crosshair (Caleb's shot), so there it stands just past the head in the
  view's upper right (`tp_across`, `tp_lift`), the same size to the eye.
  Check it with `visual_check.tscn -- <dir> --notices-only` (Test Range,
  `--fixed-fps 30` for the arrival strip). The chin's
  light is amber while there is news (a pop-up, an unread message, an
  open invite).
- Bug reports (the must-work checklist's "Bug reporting with logs"): the
  phone's Report app (`Phone.report_requested`) hands `Main` a line of
  text, and `core/report/bug_report.gd` (`Main.bug_report`, view and
  client only) bundles it with the build, the machine, where the player is
  (`Main.report_context`, plain values, never a secret) and the game's
  log from this run and the run before (a crashed run's log is found on
  the next launch). It posts that to a Discord webhook as a message with
  the logs attached, at most one every `report_every`, and always keeps a
  copy under `BugReport.SAVE_DIR`. The webhook is never in the code: the
  Windows build of main stamps it into `ares/report/webhook` from the
  repository secret `BUG_REPORT_WEBHOOK` (`windows-client.yml`), and any
  other build only keeps the copy. A new fact worth having in a report is
  a key in `report_context`.
- Crash reports (`core/report/crash_report.gd`, the `CrashReport`
  autoload, right after `Updater`): errors the engine or a script logs (a
  `Logger`, `CrashReport.Watch`) and crashes go to Sentry on their own, as
  Sentry envelopes over plain HTTPS from GDScript (never the global random
  numbers, which a map's layout may draw from), so no native library
  ships and the self-updater carries it. Each spot once a run, at most
  `max_events` a run, one every `send_every`. A crash is found on the next
  launch: each process keeps a marker under `RUN_DIR` (by process id, so a
  server and a game on one PC keep apart) that a clean exit removes and
  that is touched every `heartbeat_every` while it runs (Godot can only ask
  whether its own children run, so an untouched marker, past
  `ALIVE_WINDOW`, is a dead run's; a second look comes once that window has
  passed, for a run that died just before), and a dead run's marker sends a fatal report with Godot's crash banner parsed
  from that run's log and the log attached (a client's run that ended with
  no banner is one grouped warning; a server's is nothing, since stopping a
  container ends it the same way). `always_track_call_stacks` is on so a
  release build's reports have script stacks. Nothing personal: no player,
  account or computer name, and `scrub` blanks home and save folder paths,
  IP and email addresses from every text and log; a new field in a report
  must stay that way. The phone's switch is `crash_reports` on Settings ›
  System, read from the saved file before each report so it holds from a
  launch's first report. The address (DSN) is never in the code: release
  builds of main stamp `ares/report/sentry_dsn` from the repository secret
  `SENTRY_DSN` (`windows-client.yml`, `steam.yml`) and a server can take
  `VERGE_SENTRY_DSN` from its environment (`compose.official.yaml`); with
  neither, nothing is watched or written. Reports carry `Main.report_context`
  (less the last life).
- The new player's tour (`core/progression/onboarding.gd`, static rules on
  a small dictionary in `Profile.onboarding`, run by `main.gd`'s "new
  player's tour" section): a handler contact messages a new player on the
  phone (`Phone.add_local_message`, kept on the phone only, so it works
  offline), one step at a time, and the step's objective is a small line on
  the watch card (`Hud.Wrist.objective`) and the visor glass (`Hud.objective`,
  drawn by `VisorHud._draw_objectives`), never an overlay. A new player
  has no helmet, so the tour also leads through the world (Caleb's "it
  doesn't follow the player"): each step names what it points at
  (`STEPS[i].mark`, `Onboarding.mark`: a weapon on show, the test lane (or the firing range's targets once it is built), a flight rig on show, the
  base's way out, a safe zone's portal by destination, the nearest depot),
  and `main.gd` stands the guide's light on it (`Main.TourGuide`, view only,
  only you see it, through walls), the objective and the distance written
  over it, its column fading as you get close (`_tour_guide_tick`,
  `_tour_mark_at`, looked for again every `TourGuide.LOOK_EVERY`). A step
  done out in a world, seen from where that world is not, leads the way
  there (`_tour_route`): from the base to its way out, from a safe zone to
  the gentle world's gate, that leg written under the step. A step
  with nothing to walk to (raising the watch) says what to press instead,
  on the line under the crosshair while nothing else is offered there
  (`Onboarding.hint`, `Hud.tour_hint`, `BaseHud.tour_hint`). The flying step
  does one and then the other: the light stands on the rig stand until a rig
  is worn, then the hint says how to take off, and a rig holding you up for
  `Main.tour_fly_time` finishes it (`_tour_flight_tick`). It is flown in the
  base's main room on the free jetpack, because a starter base cannot reach
  the flight drills (they are past the firing range's bulkhead). The handler's
  pop-up says the current step only (`_tour_remind`, key `TOUR_NOTICE`), on
  each step and again on arriving in a new place or a new life. Places are
  found through the map contract (`WorldDef`'s "portal", "depot" and
  "outpost" groups), never by world. Steps finish on the
  action itself, reported by `main.gd` as events (`_tour_event`) and as what
  is already true (`_tour_check`), never on a button. It is a view of the
  player's own progress, with one rule (Caleb's call): while it runs a
  full-loot world (gear at risk, not kept on death) is closed
  (`Onboarding.locks`), until the tour is finished or skipped. `main.gd`
  turns every way in back with the handler saying why
  (`_tour_refuses`: the plaza's gates, whose prompt says it is closed
  (`PlazaView.tour_closed`), a squad portal, the watch's portal, joining a
  friend, a solo start). It hands out nothing, and a server never reads
  it, so the lock is the client's (the tour lives in the local profile). It names worlds by what they are (`Onboarding.names`),
  never by id, picking the launch's worlds first (`LaunchScope.worlds`:
  Frostline to learn in, Ashfront for full loot, Caleb's call) in every
  build that has them. A save from before it starts it only if nothing was played or
  equipped. Settings' System tab skips or replays it, and dev mode never
  runs it. A new step is an entry in `Onboarding.STEPS` and an event reported
  where the action happens.
- The game opens in the world, never on a menu screen. Solo it boots into the
  home base; online, joining a server puts you in its plaza, and a world's
  lobby is the home base again on the server's stash. The base's door goes
  straight out to the plaza with no screen (`main.gd head_out`): it joins the
  server `Profile.door_server` names (the one last joined from the phone's
  Servers app, `home_server`; else the official one, `ServerTrust.default_host`,
  which is never shown by its address, `Main._server_name`; dev mode's door
  skips it) or
  starts one here that runs every world, since worlds are chosen at the
  plaza's gates, never before going online. Travel never strands you on
  the travel screen: a server of your own moves to free ports when an old
  one still holds them (`Main.free_host_port`), stops itself once the game
  that started it stops touching its heartbeat file (`--heartbeat`,
  `HEARTBEAT_STALE`), and is given `HOST_JOIN_DEADLINE` to let you in
  (watched every second, a stopped server noticed at once) before it is
  started once more and then given up on; a deploy that never arrives
  fails after `DEPLOY_TIMEOUT`. Every failed trip ends in `go_home` with
  the reason. `Hub` (`core/ui/hub.gd`)
  is never a main screen: it holds the screens that the base's stations
  (`HomeBase.STATIONS`, sections in `Hub.STATIONS`) show, and the travel
  screen shown while connecting. A new menu feature gets a station (or a
  phone app), not a button on a front screen. `main.gd go_home` is where
  every "back to the menu" path ends.
- Menus live in the world (Caleb's rule: as few flat menus as possible). A
  screen you use goes on a `WorldScreen` (`core/ui/world_screen.gd`): a panel
  in the room that shows a `SubViewport` and forwards the mouse and keys to
  it, with the view moving in to face it while in use. `Main` keeps the hub
  in `hub_screen` and mounts it on the used station's `Station.screen`. Do not
  add full-screen panels or overlays; information about a thing goes on or
  next to the thing (a `Label3D` tag, a sign) or into the phone. The HUD is
  for the crosshair, hit feedback and brief notices; a prompt stands on its
  thing (`world-text.md` "Prompts").
  Every screen you walk up to wears one frame, the console
  (`ConsoleScreen`, `core/ui/console_screen.gd`; Caleb picked this "ops
  console" look over a tile grid): where you are and the console's name at
  the top with what you carry on chips at its right, the console's tabs
  down a numbered rail on the left (1 to 9 jump; a console that shows
  several stations, a starter base's shared one, heads each station's
  lines), the page in the middle, and the keys along the foot with Step
  away (Esc) at its right. A page is a list (`ConsoleList`: one row a
  thing, a click picks it and never spends, Up and Down move the pick, a
  double click acts) with the item card beside it and the one thing to do
  on the big amber button under the card (`ConsoleAction`, E presses it),
  greyed with the reason when it cannot be done. The base's stations
  (`Hub.console`, each section a rail line, `Hub.SECTION_NAMES`) and the
  Concourse's terminals (`Main.ShopView`) both use it. A new screen is a
  page of a console, never a frame of its own; a page answers
  `console_tabs`, `console_chips`, `console_hints` and `console_action`
  as it needs (see the class's notes). The shops (`ShopPanel`) are built
  this way, and every base station's page is a `ConsolePage`
  (`core/ui/console_page.gd`): a short line on what the page is for (never
  a heading that repeats the console's title or rail line), filter chips
  over the list when it holds items (All, Guns, Blades, Gear, Mods, Loot,
  each with its count, `use_filters`, `ConsolePage.kind_of`), the list,
  the card, a line for what just happened, and the big button. The locker
  (`Hub.LockerPage`: every slot's gear under its slot's heading, Equip or
  Take off), the records board's stash (`Hub.StashPage`: the last life and
  your record over it, Equip for gear not worn), its contracts
  (`ContractPanel`: Take or Drop, the daily reroll a small button over the
  list; the Concourse's board shows the same page), mastery
  (`MasteryPanel`: each loadout track's variants under its level, Use), the
  fabricator (`CraftPanel`: Craft) and insurance (`InsurePanel`: Insure,
  or Cancel policy on the insured item). A page decides nothing itself: it
  asks the profile solo or the server online (`Hub.equip`, the panels'
  signals). Something that is not an item (a contract, a variant) shows on
  the card with `ItemCard.show_brief`, without a model. Check them by eye
  with `visual_check.tscn -- <dir> --stations-only --tag <name>`.
  A screen that lists items (the trader and the Concourse's storefronts,
  the locker, the fabricator, insurance, the market kiosk, the records
  board's stash) puts an `ItemCard` (`core/ui/item_card.gd`, view only)
  beside its list: the item pointed at, its model in a small lit window
  that stays still until dragged (`ItemCard.Preview`), its kind, what it
  is for in plain words (`about_text`), its numbers read off its stats
  (`facts`) and the screen's own notes (price, what you are short of).
  A list's row for an item (`ConsoleList.add_item`) carries the item's
  picture and a mark against what you wear: an arrow up (better), an arrow
  down (worse), a dash (level) or a hollow grey arrow (its slot is empty),
  never colour alone. The rule is the visor's own for loot
  (`VisorHud.versus_worn`, asked through `ItemCard.versus`), held against
  the loadout on show (the server's online). The card says why in a line
  and puts each number's difference beside it (`ItemCard.worn`,
  `differences`; a reworded fact keeps its number's key in `_numbers`).
  Insurance shows pictures only. The pictures (`ItemPictures`,
  `core/ui/item_pictures.gd`) are each model photographed once in a small
  studio and printed onto one sheet the whole game shares, on the graphics
  card, one at a time and only for rows that can be seen; a list never
  holds a model of its own. Check by eye in about a minute with
  `visual_check.tscn -- <dir> --item-lists-only --tag <name>`.
  A console list shows its picked row on the card (`card.show_item`);
  an older list hands each row over with `card.track(row, id)`; a new kind
  of item gets a line in `ItemCard.KINDS` and its facts. Check by eye with
  `visual_check.tscn -- <dir> --panels-only`. Those screens wear the
  terminal style (`core/ui/terminal_style.gd`, view only): the station
  screens (`Hub`) and the Concourse's terminals (`Main.ShopView`) set its
  `theme()` on their root, stand on its `Backdrop` (a lit terminal's
  glass: grid, scanlines, a slow sweep, amber corner brackets) and call
  `dress(root)` once built, which lights every title as a heading. Plates
  have cut corners (`TerminalStyle.plate`), amber where you can act, cyan
  where something is shown; a new screen of this kind uses them, never
  plain boxes. A list that scrolls inside a screen that scrolls (the item lists
  beside their card) keeps the mouse wheel to itself
  (`TerminalStyle.hold_wheel`, also applied by `dress` to any nested
  scroll): over it the wheel moves only the list, even at its end, so the
  page never jumps under the cursor (Caleb: two scroll bars fought); a new
  nested list calls it too.
- Mouse on a screen in the world (the phone, its hologram, a station's
  screen): a click or a drag is cast onto the screen and sent on in the
  screen's own pixels, its motion (`relative`, `velocity`) scaled by how
  many of them a pixel of the view spans (`Phone.screen_scale`,
  `WorldScreen._pixel_scale`), so a slider, a scroll bar or a list moves
  with the cursor. A view setting's slider that previews (the phone moves
  in the view meanwhile) is moved by the phone's own code, measured where
  the phone is at each motion (`Phone._drag_preview`), so its knob stays
  under the cursor (Caleb: the sliders ran ahead of the mouse). Clicks
  find the hologram before the hand, since the Mirror's stand holds no
  phone (`Phone.screen_point`). Checked in `tests/phone_input_tests.gd`.
- Scrip you pick up is counted on the watch (`Hud.ScripHolo`, mounted by
  `Hud.Wrist`): `+N` over the carried total, thrown from the watch to the
  emote wheel's spot along your heading (the same in both views) with a
  beam down to it, counting up with a click, holding a moment and fading,
  and the watch face glows gold while it counts. It is not on the card, so
  it shows with the watch down.
- The watch and the phone split the job (Caleb's rule, revised: the watch no
  longer carries vitals, heat and ammo; see DESIGN.md section 3). Vitals,
  flight heat and ammo are always in view on the visor and the gear (health
  arc, gun display, pack screen), so no key is needed to see them. The
  holographic watch (`Hud.Wrist`, raised with X) is for the things you choose
  to do in action: vehicles, the heavy weapon, artifacts, sign-out, banking,
  the map and pings, landing choices and the pack. The phone is for
  settings, talking to friends and players, and information (news, the war
  feed). A new in-raid action goes on the watch; a new social or info
  feature is a phone app. The watch is a card-sized hologram of icons in
  three tabs (`Hud.Wrist.TABS`, `TAB_SLOTS`, `SLOTS`; DESIGN.md section 3):
  Summon (weapons, vehicles, artifacts, the pack, with the pack's line
  under it; the helmet left the watch once it had its own key, K),
  Status (map, standing) and Mission (portal, contract, sign-out,
  abandon). The Abandon icon (`Hud.abandon_slot`) gives the life up where
  you stand (`Raid.abandon`, online `NetSession.abandon`): fire held on it
  for `PlayerController.abandon_hold` (3 s), from a click that began on
  it (`tick_abandon`), so a stray click never costs a life. Its line says
  what it would cost and what is already banked; it is an empty socket
  wherever `Raid.can_abandon` is false. Emotes
  (the emote key's wheel) and the squad ping (its own key) left the watch
  (Caleb's call): a watch icon must do something no key already does.
  The contract icon is the mission log (Caleb's ask): opened, the wheel
  turns through the tour's step and each contract held
  (`Hud.mission_entries`, `mission_slot`) and a click turns the picked one
  from on the visor's objective block to the main one (first and lit) to
  off it and back (`GameSettings.cycle_mission`, `untracked`,
  `main_mission`: view only, read by `VisorHud.objective_lines`).
  The map icon, while read, draws a small holographic map beside it
  (`Hud.map_marks`, `Card._draw_map`): only what the player is told, never
  other people. The Status icons open with a click like a carousel (Caleb's
  call): opened, the map fills most of the card beside the list of places
  and the card grows (`Wrist.map_grow`; Caleb's call, it replaced a
  tabletop hologram): the ground and buildings from above (`MapPicture`),
  each strongpoint named in a word (`Hud.short_name`), a scale bar, north,
  an amber line from you to the picked place's amber pin, and the waypoint as
  a star. The ground is drawn as carved relief (`Wrist.Relief`, a shader over
  `MapPicture`'s "heights"); the visor's minimap keeps the flat picture.
  The wheel turns through the nearest depot and gate outpost, every
  strongpoint nearest first with whether it is held or under attack, the
  hot zone, the event and the pings (`Hud.map_targets`), and a click sets the picked
  one as a waypoint only you see (`Hud.waypoint`: a column of light, a mark
  on the visor's strip and scope, cleared on arrival); Standing turns
  through three pages (`Hud.STANDING_PAGES`: at stake, safe, this life).
  The pack is an icon on the Summon tab (`Hud.pack_slot`) that opens as a
  list of what is carried with each item's worth; a click on gear in it
  puts it on through the same summon (`PlayerController.take_picked_from_pack`,
  `Loadout.wearable_from_pack`: weapons, helmets, frames, flight rigs and
  ability chips, never an artifact or attachment). `Raid.swap_worn` puts
  on a rig (`Loadout.wear_rig`, on the ground only, keeping the old rig's
  heat, the frame's scaling put back round it) or a chip
  (`Loadout.wear_ability`, starting on its cooldown) as it does a helmet,
  and clients follow through `NetSession._worn_changed`. An opened icon's list or
  page takes the card's right side (`Card._draw_panel`), with only the opened
  icon left beside it; a line's columns are split by tabs (`Hud.pack_line`) and a
  name too long for its column is cut with dots, never run into the next. A click on Sign out starts or cancels it like L
  (`PlayerController.is_on_sign_out`), and its icon carries what this life
  has banked (`Actor.banked_*`, sent to the owner only, `NetSession._banked`).
  Down, the death report's landing choices are picked with the wheel and a
  click (`drop_pick`, `click_landing`); the number keys and Enter still work. The open
  icon shows one short line, and controls are glyphs (wheel, click, key
  cap), never words. Three levels (Caleb's call): raised with X the watch
  is on its tab row (`PlayerController.watch_tabs`), where the wheel turns
  the tabs, the open one's name framed with arrows and the line under the
  row saying what it holds (`Wrist.TAB_LINES`, `Card.tabs`), and a click
  goes into the tab. In a tab the wheel moves across that tab's icons only
  and stops at its ends (`watch_focus`, `step_watch`); turning back to a
  tab lands on the icon last looked at there (`_tab_focus`). A click on an
  icon that holds several things (weapons, toys, artifacts, portal places:
  `watch_entries`) opens it (`PlayerController.watch_open`), the wheel then
  turns through them and stops at the list's ends, and a click acts. A
  right click backs out one level (`back_watch`): a list to its tab
  (`close_watch_icon`), a tab to the tab row, the tab row lowers the
  watch; it never aims. A shortcut key (the map) raises the watch straight
  into its tab. A closed icon shows the click glyph instead of
  the wheel (`Hud.mark_open`). The mouse only looks. While the watch is up the
  wheel never switches weapons. A new watch feature is a new slot on a
  tab, not a new line of text; something that only matters now and then is
  a pop-up line (`Wrist.show_card`'s `popup`), not a slot. The summon
  carousel (Caleb's call) shows only what is carried, never the stash:
  `Hud.weapon_entries` is only the weapons worn (Caleb's call; out in a
  world `PlayerController.watch_weapons` adds a last Fists entry that raises
  or lowers the bare hands, DESIGN.md "Unarmed"), and gear in
  the pack comes out through the pack's list (`Hud.pack_slot`, which shows
  the watch's rest as a ring): picking a weapon there asks the authority's
  `Raid.summon` (`NetSession.summon`
  online), which swaps it with the one worn in its slot through
  `Loadout.swap_weapon` (the old one goes in the pack with its rounds,
  `Actor.stowed_rounds`; clients copy it from `Actor.weapon_swapped`). It
  takes `Loadout.summon_time` by weight, during which the weapon cannot be
  used (`Actor.materialize_left`) and is drawn digitizing in on the one
  body (`ActorSkin._update_materialize`), then the watch rests
  (`Loadout.summon_cooldown`). A materialize is heard (`Sfx` "summon" and
  "store", played by `ActorSkin._update_materialize`); while the watch
  rests its face breathes amber (`Wrist.resting`), a refused pick buzzes
  and a chime says it is ready. Storing is the summon in reverse: a click
  on the weapon in hand asks `Raid.store` (`NetSession.store` online),
  which puts it in the pack with its rounds at once and starts
  `Loadout.store_weapon` (clients copy it from `Actor.weapon_stored`): the
  weapon fades out of the hand over `Loadout.store_time`
  (`Actor.dematerialize_left`, the same `_update_materialize` light run
  backwards), unusable and with no switching, then `Actor._tick_store`
  takes it off and leaves the hands empty. It needs room in the pack,
  never stores a heavy weapon, and does not rest the watch. At home it
  unequips the slot. Dropping (Caleb's call: a way to be rid of what you
  do not want): on the opened pack list the interact key (its cap is drawn
  beside the wheel, `Hud.key_cap`) drops the picked item instead of
  interacting (`PlayerController.drop_picked_from_pack`), and the watch
  stays on the list. The authority's `Raid.drop_item` (`NetSession.drop`
  online) takes it out of the pack it keeps and lays it at the player's
  feet in a bag anyone may loot, like a dead player's, cleared after
  `WorldDef.bag_lifetime`; drops within `Raid.drop_bag_reach` of the last
  share its bag, and a gun keeps its rounds in the bag
  (`LootContainer.ammo`), so dropping and taking it back never refills it.
  A safe zone, or a world where nothing is at stake (`gear_at_risk` off),
  refuses it (`Hud.can_drop_here`), so dropping is never a way to trade.
  The squad ping (`Raid.ping`, `pinged`) goes
  only to the pinger's side, like a visor tag. In third person the
  card rises off the worn watch with a glow on the arm (Caleb's feedback):
  it stands just past the character (`Wrist.tp_depth`, `tp_behind`), so the
  body passes in front of it and it reads as coming from the watch, beside
  the head clear of the crosshair, a third of the view tall, backed but still see-through (a hologram, Caleb's call)
  (`_tp_spot`, `_tp_size`, `tp_backing`), and from the eyes it has the
  same dark glass (`fp_backing`; Caleb's "a bit less transparent on
  both views", which also raised the phone's hologram `backing`); the arm and its
  pose stay the same, only where the light lands differs. It stays close to the body
  (Caleb's feedback): its lower edge sits just over the watch as the camera
  sees it (`_over_wrist`, `tp_over_wrist`), level with the shoulder, and
  only its bare right margin may tuck behind the head (`tp_tuck`), never
  its text, so the light rises from the wrist up into the card,
  with bands running out along it (`Wrist.BEAM_SHADER`, `_draw_beam`),
  never slanting down into it (Caleb's feedback). Vitals go on the card only where there is no visor
  to show them (no helmet). The watch works in the home base
  too (`BaseHud.wrist`), its card saying what each icon holds for the next
  deploy (`Hud.base_watch_slots`), and there its Summon tab is the whole
  collection (Caleb's call): every weapon and vehicle owned
  (`HomeBase.watch_weapons`, `watch_vehicles`). A vehicle thrown at home
  unpacks to be ridden in the base (`HomeBase.throw_toy`, `pack_vehicle`;
  `Vehicle.local_only`, since no server runs it) and a weapon picked is
  equipped through `equip_requested`. Out in a world summons work
  everywhere, the plaza included. Raised, the wrist comes up in front of
  the model's eyes as the camera has them (`WeaponArm.watch_point`, from
  `ActorSkin.eye_point`, so it stays put on the run and in view crouched),
  close enough to stay in the arm's reach and held like checking a watch
  (Caleb's ask: `WeaponArm.watch_from_eyes`, `watch_elbow`, `watch_curl`):
  the forearm across in front of the face with the elbow out at shoulder
  height and the relaxed hand pointing across, so it is in view in
  first person wherever you look, and the forearm rolls so the face, worn
  on the back of the wrist (`Hud.Wrist.FACE_AXIS`, out on the skin by
  `wrist_skin` and depth tested like anything worn, so a gun or hand in
  front of it hides it), looks at the eyes
  (`WeaponArm._face_watch`). From the eyes the card is placed for reading,
  not pinned to the wrist (Caleb's feedback: too small and off to the
  side): up and left of the crosshair, over the raised hand so the hand
  never shows through it (`Wrist.fp_at`), as deep as the wrist and a share
  of the view tall whatever the field of view (`fp_screen`, about one and a
  half times its old size), with the light still running up to it from
  the face. The card's text is sized to be read mid-fight and drawn with a
  dark rim round every letter on a darker plate (`Card._text`, `TEXT_RIM`,
  `PLATE`), with no scan lines or flicker over it (the shader's `calm`). The worn watch is a device, not a block (Caleb's ask,
  `Wrist._watch`): a strap of metal links round the wrist, a chunky
  eight-sided gunmetal case with screws and side keys, a dark glass face
  with one ring of light round it ("Face", tinted by health and the rest)
  and the projector lens in its middle, the still pieces merged one mesh per material (`Look.merge_pieces`). Check it by eye with
  `visual_check.tscn -- <dir> --watch-only` (`--base-watch-only` for just
  the base; `--watch-read-only` for the pack list read against Frostline's
  snow on both builds, bare and under a heavy frame, and a close look at
  the worn watch).
- The launch scope (`docs/systems/launch-scope.md`) hides the phone's
  Racing app and the "Invite to base" button, and leaves the artifact icon
  off the watch: ask `Hud.Wrist.row(tab)` and `tab_line`, never `TAB_SLOTS`
  directly, for the icons a tab shows.
- The watch's card (`Hud.Wrist.Card`) is redrawn every frame only while it
  is unfolded (`Card.shown`, set from the hologram's visibility in
  `Wrist.show_card`); folded away with the watch down it is not drawn at all
  (`tests/frame_cost_tests.gd`). What it shows (`watch_slots` and the
  rest) is worked out every frame only while the card can be seen, and
  every `Hud.watch_down_step` frames with the watch down
  (`docs/systems/view-budget.md`).

## The layered card

The watch's hologram is look A, "Field Projector" (Caleb's pick, December
2026, from Gemini's two looks; pictures in the project folder
`watch-redesign/`): dark smoked glass in layers with solid models on it. The
same in both views. `tests/watch_glass_tests.gd` checks it; look at it with
`visual_check.tscn -- <dir> --watch-look-only --worlds range` (the Test Range,
or `frostline,ashfront`).

- **Layers.** Two plain sheets stand behind the card, each a step up, left and
  back (`Wrist.sheet_step`, `_place_layers`), and the picked thing's model
  floats just in front of it on a quad of its own (`Card.lift`,
  `lift_height`). They trail the view's turns a little (`sway_per_turn`); the
  words never move, and nothing on show turns by itself.
- **Colours.** Cyan tells you things; amber (`Card.PICK`) marks only what is
  picked out: the pin and the way to it, and the open tab's line on the tab
  row. A looked-at tile or list row is lit cyan, with no bar beside it, and the
  picked model has no plate or line under it (Caleb: they read as vibecoded). A
  pulsing orange (`WARM`) still means something wants you.
- **Models.** `WatchModels` (`core/ui/watch_models.gd`) keeps one sheet of small
  pictures of `ItemCard.model_for`'s models in shaded light, built one a frame
  the first time a page asks and drawn again only when a new one is added. A
  page asks with `Card._draw_model(box, id, tint)`; a slot with a list gives its
  rows' item ids as "items". Pieces are renamed, so nothing looking under the
  player for a worn part finds one. None are built headless.
- **The visor stays off it.** `VisorHud.leave_clear(Wrist.covered(camera))` keeps
  everything the visor draws out of the hologram's part of the view; a word it
  would cut through is left out whole, and so is a minimap it stands over.
- **Room.** The card, its glass and the opened map (`map_grow`) stay up and left
  of the aiming circle, and in the view, in both views.

## Readable words

Rules for every word of light (Caleb's pick from the December 2026 interface
review: readability first). `tests/readable_ui_tests.gd` checks them; look at
them with `visual_check.tscn -- <dir> --readable-only` (the Test Range's bright
sky is the hardest place to read).

- Nothing on the visor is lettered under 18 pixels at 1080p
  (`VisorHud.text_floor`). The glass is laid out for a view 1080 tall and drawn
  bigger on a taller one (`_fit_glass`), so inside `VisorHud` `size` is in the
  glass's own pixels: put a world point on it with `_on_glass`, never with
  `unproject_position` alone.
- Words go near white with a dark rim (`Hud.word_ink`, `VisorHud._text`,
  `Card._text`): the device's own colour most of the way, a coloured word (an
  alert, a rarity, a squadmate) less, so it keeps its meaning. Lines, gauges
  and icons keep the full colour.
- A row you cannot have yet is greyed, never faded (`ConsoleList.Row.dimmed`):
  4.5 to 1 against the screen at least, and what it still needs is brighter.
- A prompt never writes a key of its own. A thing in the world says "[F]" for
  the interact key and whoever shows the line passes it through
  `Hud.with_keys`, which puts in the key the player has bound (a server may
  have written the line and cannot know it). Anything else asks
  `PhoneScript.key_name(action)`, or `Hud.key_cap` for a drawn key.

## Comfort settings

Settings, View, COMFORT (the December 2026 reviews: text size, contrast,
hologram opacity, colour-blind colours and a softer portal flash). All view
only, read live from `GameSettings`, and as they come nothing looks any
different. `tests/comfort_tests.gd` checks them; look at them with
`visual_check.tscn -- <dir> --comfort-only`.

- Text size (`GameSettings.text_share`) grows a whole readout, not its
  letters alone, so nothing runs into anything: the visor's glass is laid
  out bigger (`VisorHud.glass_scale`), the watch's card and the phone's card
  stand taller (`Wrist.fp_place`, `tp_most`, `Phone.HoloScreen`), and first
  person zooms further in on the phone in the hand (`phone_fit_fov`). The line
  under the crosshair goes through `Hud.fit_words`; names over players and
  the phone's pop-ups grow with it. A new readout on the view must grow too.
  Screens and signs out in the world keep their size: you walk up to them.
- High contrast letters words paler and more solid (`Hud.word_ink`), puts a
  dark plate behind each word on the visor (`VisorHud._text`) and never lets
  a hologram's glass be clear.
- Hologram opacity: any dark glass behind a hologram's words asks
  `GameSettings.glass(alpha)` how solid to be now. The watch and floating
  world text (`HoloText.fit_glass`) do. The phone's card is always solid.
- Colour-blind colours: a red, orange or green that means something (a
  threat, a warning, a squadmate) is drawn through `GameSettings.seen`,
  where it is drawn, never in the constant. The world itself, rarities (their
  name is written wherever they matter) and a helmet's own glass colour are
  left alone. The crosshair, hit marks and ammo screens ask
  `Crosshair.colors_now`, which takes its own colour-blind palette along with
  the red-green pick.
- Portal flash (`portal_flash`) goes to the three shaders a trip is drawn
  with as `flash`. The flare still covers the change of place, only darker,
  and all three must soften it with the same line, or the hand-over between
  them shows as a cut.
