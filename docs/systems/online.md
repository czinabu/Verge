# Online play

Rules for sign-in, encryption, input and movement netcode, lag compensation, the account service, server stashes, several sessions in one process, one program per world and travel. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- A secret for each server. A game never shows two servers the same
  sign-in secret, or whoever runs one could sign in as its players on
  another (a community server's host on the official servers). It keeps
  one key that never leaves the computer (`Profile.identity_key`: not in a
  hello, not in the profile a server of your own is handed) and makes a
  secret from it for each realm (`Profile.secret_for`, an HMAC of the
  realm). `ServerTrust.realm` says who a game is to the server a
  connection reaches: "official" for every official server (they share
  their accounts), and "server:<certificate>" for any other, the one
  solo play starts on this computer included, named by the certificate
  the connection was checked against: never by one the server only
  claims in an answer, and never by its address, which changes and which
  one server has several of (a server at home is 127.0.0.1 to its host
  and a public address to their friends). So a server not met before is
  sent no secret, token or pass on the unchecked "first" connection; it
  is asked for its certificate (the same `probe` hello), and the game
  connects again checked against that certificate ("met") before it
  signs in. This computer's own servers are met that way each time the
  game runs and kept until it closes (`ServerTrust.local_met`), so later
  trips make one connection. A server of your own knows its host by a
  pass, not by a secret: the game makes one each time it starts, hands
  it over with the profile (`Profile.host_handoff`, `Main._host_pass`)
  and shows it as it signs in to this computer (`NetSession.host_pass`,
  "host" in the hello; `StashService._adopt_host_profile`).
  `NetSession` takes the secret from
  `sign_in`, a callable `Main` points at `Profile.sign_in_for`; the plain
  `secret` is for tests and benches. Anything new that proves who a
  player is follows the same rule: made per realm, sent only where
  `ServerTrust.realm` is not "". Older saves held one secret for every
  server (`Profile.online_secret`), and accounts are kept under it. They
  move one at a time: the game offers the old secret as "was" beside the
  new one, only to the realms that have already seen it (the official
  servers, any on this computer, and the servers it had met when the key
  was made; `Profile.sign_in_was`), and `AccountAuth.sign_in` moves an account
  that knows "was" to the new secret, after which the old one and its
  token sign in no more. Nothing new is ever made from the old secret. A
  server stops taking old secrets with `--no-old-secrets`
  (`AccountAuth.takes_old_secrets`, set through `StashService.takes_old_secrets`), which an official server should once
  its players have moved, since anyone the old secret was shown to can
  make the move first; an account left behind moves with a recovery code.
  A player who trusts a server's changed certificate (the Servers app)
  carries the account over the same way (`Profile.server_changed`).
  Checks: `tests/credential_tests.gd`, and `_secret_per_server` in
  `tests/server_auth_tests.gd`.
- Signing in is part of the connection (DESIGN.md section 14): a client
  sends its version and sign-in through `SceneMultiplayer.auth_callback`
  (`NetSession._server_auth`, `_client_auth`) and counts as connected only
  once the server accepts, so an old game or a wrong secret never reaches
  the session. Who a player is gets decided in one place,
  `AccountAuth.sign_in_with(credentials)` (`core/account/account_auth.gd`,
  reached through `StashService.sign_in_with`, which only adds the
  "offline" claim), by "method": the name and
  the secret for that server (above), or a token. A sign-in with the secret hands back a token
  (`NetSession.ticket`, kept per address by `main.gd`) that the game shows
  the next server instead of the secret, and that every server of one
  account service accepts; one that has run out is answered `"again":
  "secret"` on the same connection. The third method is "recovery": the
  name, the account's recovery code and the new computer's secret, which
  the account takes on (the old secret and any token stop working, the
  code is used up). A code comes from `AccountAuth.make_recovery_code`,
  asked for in the phone's Servers app (`NetSession.request_recovery_code`)
  and shown there once; the account keeps only its hash, and a new code
  cancels the last. Typed into the Servers app's "Move your account here"
  card, it rides the next sign-in only (`NetSession.recovery`,
  `Main._recovery_code`). Every sign-in may also carry "offline", the
  solo save's claim (`OfflineRecord`, `NetSession.offline`), which the
  server cleans and keeps for titles, the record and the base's look only
  (`docs/systems/economy-and-progression.md`). A store login (Steam) is a new method
  there that ends in an account id, never a second path into a session. Both sides' messages always carry "protocol", so any two
  versions can say which one needs the update. `NetSession.PROTOCOL` is
  the handshake's own version and nothing else's: never raise it for a new
  or changed message. What a build says once signed in is its manifest
  (`core/net/net_manifest.gd`, `NetManifest`), read off the code: every
  `@rpc` method by name, argument types and how it is sent, plus every
  `WIRE_` constant. A game shows its manifest's digest as it signs in and
  the server lets in only its own; one turned away is sent the server's
  manifest and build number, so it says which side is older
  (`NetSession.outdated`, "either" between builds with no number) and its
  log names what differs. So a new, removed or changed RPC needs nothing
  else; a change to what an existing message carries raises (or adds) the
  `const WIRE_<WHAT>` beside the code that packs it; a script whose
  constants are the format lists their prefixes in `WIRE_ALSO`
  (`ActorCommand`'s flag bits); and a script with RPCs or packing of its
  own goes in `NetManifest.PARTS` once. An older game is pointed at
  `NetSession.UPDATE_URL` from the phone's Servers app. Every connection is
  encrypted with ENet DTLS (`core/net/server_trust.gd`): a server makes its
  own certificate on first start, kept beside the accounts, and a game
  remembers it per address once the server it named lets it in ("met") and warns on the Servers app if it
  changes (never for this computer's own server, nor for official hosts in
  `ServerTrust.OFFICIAL_HOSTS`: those are checked from the first join
  against the certificate built into the game for them,
  `ServerTrust.OFFICIAL_CERTS`, or against the system's authorities when
  none is, and are refused outright if it does not match, with nothing
  remembered and no offer to trust it; docs/hosting.md "Make a server
  official"). The secret is
  only ever sent encrypted; the checks that send none (`probe`, `plain`)
  are how a game learns a server changed or is from before encryption. `server_relay` is
  off: clients only talk to the server. Every `any_peer` RPC starts with
  `_allow(kind)` (`NetSession.RequestLimits`, per player, refilled by server
  tick), and a new one must too. Server saves that are files (clans, phone
  records, the JSON fallback) go through `core/account/safe_file.gd`
  (written whole, then swapped in); accounts are in SQLite (below). The
  `StashService` keeps rolling backups of the whole save folder
  (`backup_if_due`, `backup_dir`), the database copied with
  `AccountStore.backup_to`, never as the live file, and copies each one to
  a second folder when given one (`backup_copy_to`, `--backup-copy` or
  `VERGE_BACKUP_COPY`: a folder that leaves the machine). The service key
  and the certificate are never in a backup (`BACKUP_SKIP`). An account that
  cannot be read is never replaced by a new account.
- Where secrets may be. A player's secret, "was", token and recovery code
  are only ever kept by their own game and, as a hash, by the program that
  holds the accounts (tokens in its memory only). On official servers that
  is the account service: a world's program passes a sign-in on over its
  link and writes none of it down, and no snapshot it is sent holds a hash
  or a salt. So:
  - A service call that is given or answers a secret is never in
    `AccountService.HELD` (its answer would be kept in the database and
    every backup) and never "sure" in `AccountLink` (it would be written to
    the unsent file).
  - Nothing logs a secret, a sign-in's credentials or a whole hello. What
    leaves the computer in a bug or crash report has anything shaped like
    one blanked as well (`BugReport.blank_secrets`).
  - A new key file goes in `StashService.BACKUP_SKIP` with a pattern for
    what a crash leaves of it, and is written readable by its own user only
    (`SafeFile.write(path, text, true)`, `SafeFile.keep_private`). A
    service key under another name is left out through `backup_skip`.
  - A backup holds the accounts' salted hashes, without which nobody could
    sign in after it is put back, and nothing that signs in by itself. Old
    account files the database has imported (`.json.imported`) stay out.
  A world's program does see a sign-in go by, so it is run only by whoever
  runs the official servers. `tests/secret_isolation_tests.gd` signs in
  every way and then searches every file, backup, kept answer, snapshot
  and log line for what was used: a new way to sign in is added there.
- Online movement: a client numbers every input and each packet repeats
  every input the server has not received yet (up to
  `NetSession.MAX_INPUTS_PER_PACKET`, packed small by `pack_inputs` so a
  full packet fits in one datagram; the command's flags take 40 bits, the
  low 32 and then a byte of their own, so a new press past bit 31 needs no
  new layout), so a press survives a run of lost
  packets. The server plays them in order, one per tick, as soon as it has
  them (`NetSession.InputBuffer`): nothing is held back to smooth a bad
  connection, because a held input is input delay. A tick with nothing to
  play is a guess (the held keys carry on) that counts as the next input,
  and the real one is skipped when it arrives late, keeping its presses
  and any held key that went down in it (a one-tick tap of the trigger is a
  shot, see `InputBuffer._late_taps`); inputs that stay spare are trimmed. Each state entry carries the input
  number the actor had been simulated up to (guesses included), and a
  player's own entry also carries the newest input received, which is the
  answer that stops the resending. The client corrects its own
  actor by comparing the server's position with its remembered prediction for
  that input (`NetSession._history`), never with its current position, and
  blends every correction over several ticks. Everyone else is corrected
  the same way: the view runs on the client's own clock
  (`NetSession._advance_view`), never on when updates arrive, and an update
  is compared with where the client showed that body at the update's
  server tick (`NetSession.Trail`, `_note_shown`), never with where it is
  now, so a late update moves nobody (that was the uneven stepping on a
  jittery connection; feel it with `--jitter`). Nothing is held back to
  smooth them either. Keep `Actor` movement
  deterministic from its `ActorCommand` so prediction keeps matching.
- Stamina: a client hears of no blow on a guard, so every state carries how
  much its actor has spent (`ActorCommand.STATE_SPENT_MASK`, six bits,
  `Actor.spent_bits`). Your own is compared with what this game had after
  the same input (`NetSession._match_stamina`), like your position. Someone
  else's is only shown (`Actor.stamina_seen`, read through
  `stamina_share`): their `stamina` stays this machine's own guess, because
  a swing arrives together with the stamina it has already cost, and played
  from the server's number it would often be refused.
- Weapon switches seen by others: a switch reaches viewers as a press in
  one state update (`NetSession._switches`), and updates go unreliably, so
  every entry also carries what is drawn (`active_weapon_index`, after the
  reach mark) and a viewer's copy of someone else follows it when no
  switch of its own is in that update (`_follow_drawn`). Two updates that
  land before one is applied keep the switch (`_receive_state`); only -1
  is "no switch", since `HOLSTER` and `FISTS` are below it.
- Dropping in: a client builds the whole world in the frame `_welcome`
  arrives and draws it in the next few, which takes seconds on a slow
  machine or a first run that compiles its shaders. Three things keep that
  stall from breaking the link (playtest round 6, where the server let go
  of the client and refused everything it sent after as a broken
  handshake):
  - The server holds everything heavy until the client says it is done,
    in two steps (`_world_built`, each sent `BUILT_AFTER_FRAMES` drawn
    frames after the client built the map at `_welcome`, then after its
    own body came in with the world; the server's `_building`, `_built`,
    or `BUILD_WAIT_TICKS` at the most for each). Until the first, a new
    arrival is not in `_joined_peers` (nothing the world tells everyone),
    is not sent the world snapshot (`_send_world`) or its watch, and is
    not pinged. Until the second, which follows the long frame of
    spawning and dressing everyone in the snapshot, it gets no state
    updates and is still not pinged. The
    client's network buffer holds only 64 KB ("Buffer full, dropping
    packets!" past that). Every reliable message answered only after the
    stall makes ENet count the stall as its round trip and throttle the
    link to one datagram at a time, so the world then took a minute to
    arrive. Anything new that sends a peer a burst or a per-tick stream
    must keep to this.
  - Its body cannot be hurt meanwhile: drop-in protection stays full
    until the world is built, then counts down as usual.
  - Both ends let a link go quiet for `LINK_TIMEOUT_MIN_MS` (20 s, ENet's
    own is 5 s) and let ENet's throttle recover within seconds
    (`_hold_link`).

  `tests/online_world_build_tests.gd` stalls a client nine seconds as it
  builds the world beside a 150-bot battle, and three more as the world
  comes in. The online frame bench
  (`tests/frame_bench.gd --mode online`) starts its server with
  `ARES_FIGHT_DROP=1`, which makes its "Into the fight" drop land right
  beside the thickest fighting (`Raid._fight_spot`), and
  `ARES_STEADY_ARMY=1`, which takes the world's war reinforcements away as
  the solo bench does (a body arriving is dressed in one frame, the
  commonest hitch, so the two must see the same arrivals); nothing else
  sets either.
- Lag compensation: each input also carries the server tick the client's view
  had reached, and the server keeps half a second of past positions. The
  player aimed at the frame drawn before that tick's step, so the server
  tests targets one tick earlier (`NetSession._seen_positions`); a tick off
  puts a running body some 10 cm from where it was drawn, which a person's
  hit zones (`HitBody`) notice. Attacks
  judge targets at `Combat.positions_seen_by(attacker)` (shots via
  `Combat.trace`), never by reading other actors' `global_position` directly,
  so a lagging player hits what was on their screen. A vehicle the local
  player rides is predicted and corrected against `NetSession._ride_history`
  like the player's own actor: its position and heading eased in, its
  `speed`, `slip` and a bump's `knock` and `spin` fixed at once (only the
  server moves a vehicle yours runs into, so a bump is often first seen in
  the correction).
- The guard is judged from the defender's side the same way: the server
  keeps how far behind it each player's latest input was made
  (`Actor.view_behind`, from the seen tick), and a melee cut reaching a
  player whose guard is down waits up to that long (at most
  `MeleeWeapon.parry_slack`, 0.15 s) for a guard they had already raised on
  their screen (`MeleeWeapon._late_hits`). One that rises in that time is
  judged as raised `view_behind` before it came (a parry inside
  `parry_window`); one raised after the cut showed there is too late. A
  guard already up counts `view_behind` too (`_guard_age`), so one raised too
  early on their screen is a timed block, lag or none. The
  claimed lag is capped at the slack, so an old view tick buys a cheat no
  more than honest lag gets. Without it a guard 0.12 s early failed every
  time at 100 ms of round trip (`tests/online_parry_tests.gd`, a bench
  that prints its table; `tests/melee_late_guard_tests.gd` checks the rule
  without a network).
- The account service (DESIGN.md section 14): official servers share one
  set of accounts, kept by one headless program, `-- --account-service`
  (`core/account/account_service.gd`: the same `StashService` on SQLite,
  with the market's board beside it). A game server started with
  `--account-url` holds an `AccountLink` (`core/account/account_link.gd`) in
  `NetSession.stash` instead of a `StashService`; any other server keeps
  its own accounts and nothing moves between the two kinds. The link offers
  the `StashService` calls, so a session never asks which it holds: every
  call that asks the accounts for something is made with `await` (free on
  a `StashService`, which answers at once), and what follows an `await`
  checks the player is still there (`NetSession._here`). Never read
  `_api.get_remote_sender_id()` after one. A new account call goes in
  `StashService`, `AccountLink` and `AccountService.CALLS` together. The
  link has three kinds of call: read at once from its copy of the accounts
  signed in on that server (`snapshot`, `scrip_of`, `showcase`; the service
  keeps the copy fresh and `account_changed` says when); awaited, giving up
  as "unanswered" after `ANSWER_TIMEOUT` (sign-in, equip, buy, deploy); and
  sure, kept and sent again until answered, for what the server alone
  knows (`bank`, `settle`, `cancel_deploy`, `change_scrip`, `record_arena`).
  The service does every request once: its receipt is written in the same
  transaction as its changes (`StashService.begin_hold` / `end_hold`,
  `AccountStore.write`'s `receipt`), so a new call that changes an account
  goes in `AccountService.HELD`. The market is the exception (the board has
  its own file), so a market request is sent once and never again. A
  deploy belongs to the server that made it (`Account.deployed_by`): only
  that server banks into it or settles it, a deploy never answered is
  undone by its own request id (`undo_deploy`), and a game server that
  starts afresh has its deploys returned. The service never returns a
  deploy just because it restarted (`returns_lost_deploys` off). Game
  servers prove the service key (`AccountService.load_key`) and players
  never reach the service. Where servers share the service it also keeps
  the clans, the phone's records and presence, so every world's program
  agrees: `NetSession` asks through `AccountLink.clan` and `social` (the
  service runs `ClanService.ask` and `SocialService.run`), reads clans
  from the link's copy (`AccountLink.clans`, a `ClanService` loaded with
  `load_state`, never written there) and is pushed its own players' phone
  snapshots. A server with its own accounts keeps its own `ClanService`
  and `SocialService` and makes the same two calls on them, so a new clan
  or phone request is a new action in `ClanService.ask` or
  `SocialService.run`, never a branch in `NetSession`. Presence is by
  seat (`SocialService.player_online`'s `seat`): travel signs a player in
  to two worlds for a moment, and they go offline only when the last seat
  goes. One sign-in an account across those programs: a sign-in that is
  not `ahead` (the hello's flag, passed on in the credentials) marks the
  account as arriving on that server, and when that server puts it online
  on the phone the service tells every other server that has it
  ({"push": "elsewhere"}, `AccountLink.signed_in_elsewhere`), which lets
  that connection go exactly as a newer sign-in in its own session does
  (`NetSession._let_go`, `_replaced`). Never push at the sign-in itself:
  the old seat going first takes the player offline, and their squad with
  them. A link also writes its sure requests to a file in its own folder
  (`unsent_<server id>.dat`, whenever one is added or answered) and a
  program started again reads them back and sends them first under the
  ids they had; its hello then says "kept", so the service leaves that
  server's deploys alone until the link's own `release_deploys` arrives
  after them. Receipts are kept a day (`AccountService.RECEIPT_LIFE`) so
  a kept request the service had already done is answered, not done
  again. A new sure call needs nothing more: it is kept like the rest
  (`tests/official_server_tests.gd`).
- Online, the server owns each player's stash, loadout and mastery
  (`core/account/stash_service.gd`). A client's kit or picks are never trusted;
  the server gets them from `StashService.deploy` and applies results with
  `StashService.settle`. `NetSession` does both. A client only signs in
  (name plus `Profile.online_secret`) and sends requests (equip, pick, deploy)
  from the lobby; it never sends a kit, and online play never reads or writes
  the local `Profile` stash, with one exception: one player state.
  The service keeps accounts in SQLite (`core/account/account_store.gd`,
  `accounts.sqlite` in its `save_dir`, through `addons/godot-sqlite`): every
  `_save` is one transaction, and changes to several accounts that must
  happen together (a trade) go through `StashService.transaction`, never one
  ledger call after another. Never read or write account files directly;
  old ones are imported once by `AccountStore.open`. A build without the
  library falls back to JSON files. On a
  server you host yourself (`main.gd host_and_join`, the base's door) you
  are the player you are at home: the client hands the server your profile
  (`--host-profile`, read once into `StashService.host_profile`, claimed only
  with your own name and secret), and every account snapshot that comes back
  while you are not deployed becomes your profile again
  (`Main._keep_profile_in_step`, `Profile.adopt_account`). "Your own" is the
  server this game started, known by its ports (`Main._is_own_server`), never
  just any server on this computer: a playtest server run beside the game has
  a stash of its own, and would otherwise overwrite the solo one. What is handed is
  `StashRules.CARRIED`, whole, never merged. Your own server starts in the
  background while you are home (`Main._warm_server`, Caleb's pick: for
  `warm_world`, once a second checking you are in your base, not read-only,
  with a door that leads to no other server, `Profile.door_server`; it stops once you are let in anywhere else), so heading out joins a server that
  is already up (`_join_local_server`) instead of waiting `server_boot`
  seconds for one. Before every join the client writes your profile again
  (`_hand_over_profile`, `HOST_PROFILE`), and a server kept running reads
  it once at your sign-in (`StashService.host_profile_file`,
  `_adopt_host_profile`: your own name and secret only, then the file is
  deleted), so gear changed at home since it started goes out with you. Anyone else's server keeps a
  stash of its own. The hub shows the server's account snapshot while
  in a lobby (`Hub.enter_lobby`). Stash rules live once, in `core/account/stash_rules.gd`,
  shared by `Profile` and the service.
- A friends' server runs several `NetSession`s in one process (plaza on
  the port, raid worlds after it, `main.gd start_server`), each raid in its
  own 3D world (`NetSession.isolated`) and all sharing one `StashService`.
  Never use `Worlds.current` for rules: ask `Worlds.of(node)` or
  `Raid.of(node)`, and filter any scan of the "actors" group with
  `Raid.together`.
- One program per world (DESIGN.md section 14, "Scaling"): on servers that
  share an account service each world is its own program, `--server --only
  <world id>` (`main.gd start_one`), and `--server --cluster` runs the set
  on one machine, starting again any that stops (`Main._run_cluster`). So
  nothing may assume the other worlds are in the same process: a program
  tells the service where it is and how it is doing
  (`NetSession._announce`, `AccountLink.announce`) and learns the others
  from the service's directory (`AccountLink.worlds`, `worlds_changed`).
  Routes (`NetSession.routes`: world id to a port on the same host, or
  "host:port"; read on a client with `Main._route`) and `world_status`
  both come from that directory, or from the sessions in the process on a
  friends' server (`NetSession._gather_status`, `_routes_out`); anything
  else one world needs to know of another goes the same way, never
  through a reference to its session. Every program of a set shares one
  certificate (`ServerTrust.identity`, made once, safely when several
  start together), so a game trusts them all after the first.
- Travel hides its wait (DESIGN.md section 14): the game connects and
  signs in ahead with a second `NetSession` (`ahead`, `Main._tick_ahead`,
  `_trip_ahead` says where a doorway, an open portal or a sign-out leads;
  a sign-out through a portal out of a world leads where that portal does)
  and the trip adopts it (`Main._take_ahead` in `_try_join`). One that has
  not connected within `ahead_give_up` seconds is dropped like a failed one
  (`Main._give_up_ahead`): on Windows a server that is not there is never
  refused, and ENet would wait out its own long timeout. A session
  that is ahead never shows anything, never deploys and is never given a
  body: the server reclaims a body left standing only at the join
  (`NetSession._request_join`), keeps `lobby_room` connections spare for
  them and refuses a full world there, by name. A world whose ground is
  slow to work out offers `WorldDef.prepare_map`, run on a worker thread:
  it may only compute plain data kept under a lock (heights, collision),
  never touch the scene tree. Between places the view is the lane
  between worlds (`TitleBackdrop`, the start screen's, in a viewport and
  world of its own, `Main._lane_view`), shown through `GateLook.transit`
  (the one cover allowed over the view), never a dark or flat screen.
  `_show_travel` is given the world a trip leads to and `TitleBackdrop.aim`
  makes it that world's lane, all from its `WorldDef` and `PlanetType`,
  never by name: its gates, rails and streaks in its gate colour, the dark
  and haze from its sky, its weather drifting through (`WEATHER_KINDS`, by
  the planet's air, else its storm, in place of the start screen's dust),
  its name on the signs, its wind, rain or snow wind and, where anyone may
  fight, its war swelling as you go (silent headless, `hush` when the lane
  goes), and at the far end a light in the world's light
  (`GateLook.world_light`) with a window onto the world (its gate's glimpse)
  drawing nearer (`end_far` to `end_near`). With no world (home, an address)
  it is the start screen's lane with a warm light at its end. On a trip
  the lane is a closed tunnel (`TitleBackdrop.enclosed`, set by `Main`;
  `lane_tunnel.gdshader`): its walls in the destination's sky with threads
  of its light running toward you, lit by the light at the end as they
  near it, a lit rim round the window onto the world, and the view's edges
  drawn in (`gate_transit`'s `focus`), so the eye goes down it to where
  you are going; the open guide lines are left out there. The start
  screen keeps its open lane. The end's glow falls to nothing inside its
  quad, so it never shows as a square. Stepping in
  flares in that light; when the place stands the lane jumps as Start does,
  throws you into the light and the flare rises to swallow the view, then
  clears onto the world (`arrival_hold`, then `arrival_fade`), paced on
  drawn frames so a long last frame cannot skip it. A trip built in the game
  itself (solo through a portal, home from a solo life, a sign-out through
  a portal that goes on, home from a visited base) rides it too
  (`Main._lane_trip`): the lane runs `quick_trip` seconds, then the place is
  built under it. A trip that goes on while the lane runs turns it toward
  the new place. A world built under the lane is never one long frame: its
  decoration (a map's `Dressing`, `Look.dressing`) is built a slice a frame
  while the lane covers the view (`Look.spread_dressing`, each loop calling
  `await Look.breathe(art)`, `dress_slice_ms` a frame), and the lane runs
  on, cruising, until it is done (`Main._still_dressing`; `dress_wait`,
  30 s, is only a safety for a build that never ends) and then until the
  place draws smoothly under it (Caleb: "the teleporting screen should
  take as long as it needs to smoothly load up the next world"):
  `Main._settled` waits for `settle_frames` frames in a row each under
  `settle_ms`, or all within `settle_spread` of each other (a slower
  computer's steady frame), at most `settle_wait` seconds, so the first
  draws of the new place's materials land under the lane, not in view.
  Headless nothing waits on drawing. Spreading ends with the
  decoration, not the lane: past `dress_wait` the lane clears and the rest
  goes on a slice a frame in view, never in one long frame. Nothing built
  between places that nobody sees is built then: the hub console's
  station pages, rebuilt when a server sends your account as you sign in
  (thousands of nodes, 450 to 630 ms on Caleb's PC), wait for the next
  station opened (`Hub.pages_stale`). The passage's own look (the lane
  aimed at a world, `gate_transit`, a portal's way in and out) is drawn
  once in a small viewport of its own soon after the game opens
  (`Main._warm_passage`), so the first step into a portal compiles none of
  its shaders. A map's last batches go in a frame at a time too (the
  Concourse's `_flush_seams`, a 770 ms frame) and Ashfront's scenery past
  the rim (`_build_scenery`, a 750 ms frame) is added a piece a frame as
  decoration. Every step is awaited in order, so a map's `_art_rng` gives the
  same decoration either way, and nothing that runs per frame may draw on
  it (Ashfront's far flashes have their own). Nothing solid goes in a
  decoration (Meridian's spectacle is solid, so it is built at once).
  The Concourse a client builds from the server's word (`Raid.start_client`
  inside `NetSession._welcome`, one network message) was the trip's one
  long frame (Caleb's 1.6 s, 3,300 nodes): under the lane its map builds
  its deck at once and the rest a little a frame (`_pause`, through
  `Look.breathe`): a step, a shop or an avenue at a time, each step's
  collision as a body of its own (`_seal_solids`), and each machine on
  show on a frame of its own once the place stands (`_vehicle_shows`). It
  counts as being dressed until it stands (`Look.building`, `Look.built`,
  `Look.is_building`), and `PlazaView` then sets up the crowd, the War
  Room and the gates' signs a frame apart. A server's copy, and any copy
  built off the lane, is built at once. While spreading, the end-of-frame
  dressing (`Look._dress_when_ready`) dresses at most `dress_per_frame`
  nodes a frame: one shop display's model is over a hundred nodes. The
  trip bench names where each long frame's nodes went (`N under <path>`),
  and turns on `Look.report_slow`: a build step between two `breathe`s, or
  an end-of-frame dressing, that runs past `slow_ms` prints what it was and
  where it was called from. A map built a little a frame gets its draw
  distances once it stands (`Look.built`), not only as it joins the world.
  A safe zone's people count as its decoration: each local is a dressed
  body, so `PlazaLocals._populate` stands them up one at a time, dressing
  each at once (`Look.dress_actor_now`, never the end-of-frame dressing
  that built them all in one frame, the Concourse's 2.4 s stall) and
  breathing between them, and holding still (not processed) until the last
  is up, so the frames do not grow with the crowd, then waking them
  `wake_per_frame` a frame, two (a body's first pose costs far more than the
  rest: the whole crowd woken at once was a 1.2 s frame); the Concourse's
  megacity is spread the same way (`Megacity.build` with its `art`, its
  mesh building breathing every few dozen boxes). A crowd anything spawns
  under the lane does the same. While spreading, the end-of-frame dressing
  of bodies, shop displays and other pieces (`Look._dress_when_ready`)
  also waits for a frame with room left in its slice (the Concourse's
  displays, all dressed on its first frame, were 170 ms). People's body files, and the hero
  model (the Scrapper bike), load on a thread when
  the game starts (`Look.warm_people`), so the first body, rack or showroom
  dressed never loads them in its frame (a body was the longest frame of
  an arrival in the Concourse and Frostline; a bought-in gun on a shop rack was
  1.2 s, the Scrapper on show 1 s). A map that collects many collision shapes in
  one body adds the body once they are all in (the Concourse's
  `_solid_body`): shapes added one by one to a body already in the world
  cost the build a long frame.
  Spreading starts the moment a trip is shown (`Main._show_travel` sets
  `Look.spread_dressing`), not when the lane's next step brings it up: a
  trip whose connection was made ahead is welcomed into the world in the
  same frame, and Ashfront built at once was a 15 s frozen frame on
  Caleb's PC. Anything a map lays by the thousand shares its meshes and
  looks things up once (`GroundDress.debris` lays one shared mesh a piece
  with the look on the node, `scans_of` asks the disk once a kind: a copy
  of a scan and a disk check each piece were 10 s of that frame), and a
  grid worked out over the whole field asks each thing only of the cells
  near it, the parts that never change worked out once in `prepare_map`
  (Ashfront's `cover_gaps`, `_fixed_open`). A world map may build its
  gameplay layout a step a frame on a client under the lane, like the
  Concourse (Ashfront's `_pause` between its build steps and every 20
  approach-cover pieces, `Look.building`/`Look.built`): `Raid._setup`
  then waits for the map to stand before reading its markers, and the raid
  does not tick meanwhile, and `NetSession` tells the server the world is
  built only once it stands. Every step is awaited in order, so the
  layout's random numbers come out the same; a server or solo copy is
  built at once. Plain data a decoration step works out at length (mesh
  arrays) may go to another thread while the lane runs
  (`Look.off_thread`, Ashfront's scars through `GroundDress.mark_arrays`);
  such a job only reads the map and never touches the scene tree.
  `--arrival-only` (`tests/visual/arrival.gd`) measures it per world, a
  safe zone with its people, and the frame after the build
  (`*_first_frame`); `--world <id>` measures one. `--trip-only`
  (`tests/visual/trip.gd`) times the real trip out of the base to the
  Concourse through a server of your own, every frame from the door until
  the lane is gone, and for each long frame what it went to (the scripts,
  the drawing, the main view's drawing on the processor and the graphics
  card, render pipelines compiled). `--trips N` goes home through the
  Concourse's door and out again. It waits `--home-wait` seconds (20) at
  home before each trip, as a player would, so the background server is
  up; `--cold` turns the background server off and times a trip that
  starts the server too, and `--full-server` goes through the door with
  the whole server rather than the plaza and one world. `--to <world id>`
  goes on from the Concourse through that world's gate (one trip a run:
  a world has no door home), and each leg prints when the lane comes and
  goes and whether a world built then is spread.
  A portal's way in and out play in the world, never as a cut or a flat
  fade (Caleb: "an immersive transition in and out of a portal"): walking
  into a portal that starts a trip (a gate, the lift home, the base's
  door) runs `Main._plunge` first, which opens the lane inside the portal
  and brings it up to fill the view over `plunge_time` (`PortalVeil.IN`,
  `Look.portal_veil`); arriving, once the lane has flared, `Main._emerge`
  opens the new place through the lane ahead of you over `emerge_time`
  (`PortalVeil.OUT`) instead of fading the view between places. The veil
  reads the lane's own viewport at the screen's place with the same edge
  and flare as `gate_transit.gdshader`, so the hand-over to the view
  between places (or from it) shows the same picture on the same frame.
  It is placed against whichever camera draws, so first and third person
  play it alike. A portal with a surface of its own (the base's door,
  `HomeBase.door_surface`, and each gate's "Glimpse" sheet) is walked
  through instead (Caleb: "it doesnt feel like im actually walking
  through the portal"): `PortalVeil.THROUGH` (`Look.portal_through`) lays
  the same surface over it and turns it into the lane over the first half
  of `through_time`, while your body's look (its "Skin", never the actor:
  `carry_body`) flies on through it, leaning in, and the camera follows as
  the game placed it, first or third person, carried straight on rather
  than swung round square on (Caleb: "rather than just getting dragged
  aside") and never past the surface. It runs after the view is placed
  each frame (`process_priority`); the view between places takes over the
  frame the camera reaches the surface. The view you had (first or third
  person) goes with you to each place (`Main._view_mode`), so a
  third-person way out opens behind your body.
  `--portal-passage-only --from gate` walks on through a Concourse gate.
  A squad portal (`Portal`, its look in `docs/systems/portal-look.md`) is walked through at its own ring, wherever it
  stands and whatever it leads to: `Main.walk_through_portal` finds the ring
  you are in and `go_through_portal` plays the way in through its
  `Portal.surface` (a sheet never drawn itself, meta "over": the passage
  fades in over the ring's own look) before the trip begins. A portal to the
  plaza goes through its ring too, never by way of the base's door. A trip
  that is refused (no route, the tour) plays no way in. A sign-out that ends
  by walking into the ring it kept open goes on through that ring
  (`_through_sign_out_ring`), and so does one home that ends on its
  countdown while its ring stands near by in view. Any other finished
  sign-out (L or the watch, a ring left behind) opens a portal in front of
  you, to wherever it leads (`_sign_out_leads`), which takes you after
  `sign_out_beat` (`_leave_by_portal`). That ring is the player's own view
  only and sends nobody anywhere; input is off, and a flying or riding body
  is held where it is, until you are through. An abandoned life is a death:
  no portal, only the beat. `--sign-out-only [--view third] [--air] [--home]`
  (`tests/visual/sign_out.gd`) shoots it.
  Deploying from a world's own lobby (your base there) rides the lane like
  every other trip. No prompt is shown while a way in plays
  (`BaseHud.passing`). `--portal-ring-only [--view third] [--to plaza]`
  (`tests/visual/portal_ring.gd`) shoots it frame by frame.
  The lane itself lasts as long as loading does (Caleb: "the portal is only
  as long as it takes to load the world"): a trip loaded in the game
  itself runs `quick_trip` (0.2 s), the arrival flare `arrival_hold`
  (0.3 s).
  The way out shows the lane to where you are: `_emerge`
  aims it at the place you arrive in, and a reconnect keeps it aimed at
  the place you are going back to (unaimed, it is the start screen's
  lane, every world's name in turn). Headless, or with no camera, the trip goes at once and the
  view fades as before. `--portal-passage-only [--view third]`
  (`tests/visual/portal_passage.gd`) shoots it frame by frame.
  Outside a trip the lane is neither drawn nor run. One
  small line at the foot of the view says what a trip slower than
  `travel_quiet` waits for.
- A sign-out through a portal to another place (`Portal.goes_on`) settles
  like any sign-out first: the server sends `run_finished` only after
  `stash.settle`, so the gear is home before the game goes on.
  `Main._return_to_lobby` then joins the destination's session straight
  away (`_onward_route`, worked out before the old session is freed),
  deploying with `Raid.PORTAL_DROP` for a world; no server sends anyone
  from one world's session to another, and the result's "door" is checked
  with `Portal.is_place` like anything else a client is told.
- A two-player run against the official layout, end to end:
  `tools/online_playtest/run.sh <godot>` (its README lists the steps). Run
  it after a change to sign-in, travel, squads or the account service, and
  before a playtest on the official server.

## The sparring ring

Two people in a shared base can fight a bout (home-base.md "The ring"). This
is the one exception to "anything that changes a result runs on the server":
nothing simulates a base there, and a bout is worth nothing, so nothing said
about one may ever pay, unlock, or go on a record. If bouts ever should, they
belong in an arena session.

- The server keeps the card (`NetSession._base_bouts`, `SparBout`): who holds
  which corner, the round, the score. `_request_spar` takes "take", "leave",
  "goal" and "beaten"; you can only ever say that you were beaten yourself,
  in the round being fought, and never that you won. Whoever is gone from the
  room gives up their corner.
- Each fighter's game sends its inputs and its body's state 30 times a second
  (`_request_spar_report`, each packet repeating the last few inputs), and
  the other plays them on the guest's body (`SparFight.Echo`), so its blade
  swings with the timing and warnings of anyone's. Ordinary base presence is
  not sent meanwhile.
- The defender's game settles every blow on its own player: a parry is what
  you saw on your own screen. It tells the striker what came of it
  (`_request_spar_hit`), for their hit marker and stagger.
- The server passes on only checked packets (`SparFight.clean_report`,
  `clean_hit`), only from the two in the bout, only within the room, under
  the "spar" and "spar_report" request limits. Raise `SparFight.WIRE_SPAR`
  when the packet's fields change.
- A changed game could refuse to lose. That is accepted, since there is
  nothing to win.
