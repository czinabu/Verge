extends Node
## Autoload `Profile`: what the player keeps between raids. Shared by all worlds.
## This is the save for solo play. Online, the server keeps its own copy of
## your stash (`core/account/stash_service.gd`) and this one is not used.
##
## Gear rules: the stash is safe. Whatever is in the loadout leaves the stash
## when you deploy, and only comes back if you leave the world alive.

const SAVE_PATH := "user://profile.json"
## DEV MODE: the separate save dev mode plays on (`core/dev/dev_mode.gd`), so
## the real stash above is never touched by it.
const DEV_SAVE_PATH := "user://profile_dev.json"
const DevMode := preload("res://core/dev/dev_mode.gd")
const MasteryBook := preload("res://core/progression/mastery_book.gd")
## The same gear rules the server's StashService uses.
const StashRules := preload("res://core/account/stash_rules.gd")
## The same money rules the server's StashService uses.
const Economy := preload("res://core/economy/economy.gd")
## The same home base upgrade rules the server's StashService uses.
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
## The same blueprint and crafting rules the server's StashService uses.
const Crafting := preload("res://core/progression/crafting.gd")
const SafetyNets := preload("res://core/economy/safety_nets.gd")
const Human := preload("res://core/visual/human.gd")
## The new player's tour (the handler on the phone).
const Onboarding := preload("res://core/progression/onboarding.gd")
const RaceLeague := preload("res://core/race/race_league.gd")
const Contracts := preload("res://core/economy/contracts.gd")
const ArmyStanding := preload("res://core/economy/army_standing.gd")
const BeaconRun := preload("res://core/raid/beacon_run.gd")
## Given once to every new player: a first gun, a frame, some healing and the
## starter motorbike (DESIGN.md section 8).
const WELCOME_CRATE: Array[String] = ["rifle_carbine", "frame_trooper", "medkit", "medkit", "bike_scrapper"]
## Later one-time crates, by name, granted to existing profiles. None for
## now: gear to test new features with comes from dev mode, never from a
## crate every player gets (Caleb's call, before the friends playtest).
const GEAR_CRATES := {}
## A save older than this is set back to a fresh player once, keeping who
## you are (name, look, online secret, controls), with the old save kept
## beside it at `FRESH_START_BACKUP`. 1: clears the free test gear, base
## upgrades and anything dev mode leaked in before the playtest.
const FRESH_START := 1
const FRESH_START_BACKUP := "user://profile_before_fresh_start.json"
## Beside every solo save: the last save that read back whole
## (`save`), loaded if the save itself cannot be read (`load_profile`).
const BACKUP := ".bak"
## Beside a save that could be read neither way: a copy of it, kept so a
## fresh start never writes over the only copy of a broken save.
const BROKEN := ".broken"
const SafeFile := preload("res://core/account/safe_file.gd")
const ServerTrust := preload("res://core/net/server_trust.gd")
## In `sign_in_was`: the account is kept under `online_secret`.
const OLD_SECRET := "old"
## In `sign_in_was`, in place of a realm: any server on this computer.
const OWN_SERVERS := "local"
## In `home_server`: a server of your own, chosen over the official one.
## No address looks like it.
const OWN_DOOR := "*own"
## Who you are, kept whatever happens to the rest of the save (`use_save`,
## `start_fresh`).
const WHO: Array[String] = ["player_name", "last_server", "home_server", "online_secret", "identity_key",
		"sign_in_was", "appearance", "saved_looks"]
## The part of `WHO` that signs you in.
const SIGN_IN: Array[String] = ["online_secret", "identity_key", "sign_in_was"]

## Tests turn this off so they never touch a real save.
var persist := true
## Whether `reset` starts the new player's tour. Tests turn this off: a
## profile reset in a check is a player who knows the game, free to go into
## a full-loot world (`Onboarding.locks`); the tour's own checks turn it on.
var tour_on_reset := true
## The file this profile saves to: `SAVE_PATH`, or `DEV_SAVE_PATH` in dev mode.
var save_path := SAVE_PATH
var stash: Array[String] = []
## Slot name (see Loadout.SLOTS) -> item id. A missing slot is bare.
var loadout := {}
var welcome_granted := false
## The `FRESH_START` this save has had.
var fresh_start := FRESH_START
var crates_granted: Array[String] = []
## Weapon, ability and frame mastery. Never lost on death.
var mastery := MasteryBook.new()
## Shown to other players online, and the last server address joined.
var player_name := "Raider"
var last_server := "127.0.0.1"
## Where your base's door leads: the address of the server you last joined
## from the phone's Servers app, `OWN_DOOR` for a server of your own, started
## on this computer, or "" for wherever the door leads by itself (`door_server`).
var home_server := ""
## The secret games from before each server had its own showed every
## server they joined. Never made any more, and kept only to move the
## accounts made with it (`sign_in_for`); "" on a newer save.
var online_secret := ""
## What proves an online account is yours: a key made on first use that
## never leaves this computer. Each server is shown a secret of its own made
## from it (`secret_for`), so nobody who runs one server can sign in as you
## on another.
var identity_key := ""
## Realm (`ServerTrust.realm`) -> where the account there may still be kept
## under another secret, offered with the next sign-in as "was"
## (`sign_in_for`): `OLD_SECRET` for `online_secret`, else the realm whose
## secret it is (a server whose certificate changed, `server_changed`).
## Cleared for a realm once it signs in (`signed_in_as`).
var sign_in_was := {}
## How your character looks (see `core/visual/human.gd`). Cosmetic only.
var appearance := Human.player_look({})
## The looks kept in the Mirror app (`Human.saved_looks`), on this computer
## only: no server is told of them.
var saved_looks := []
## Lives started, and lives that ended by leaving alive. The names are from
## when a life was a timed raid; they stay so old saves keep loading.
## Lifetime renown: only ever grows, and sets your rank (see `RenownLedger`).
var renown := 0
var raids_played := 0
var raids_extracted := 0
var kills := 0
## Money for the hub shops. Safe between raids: only gear is ever at risk.
var scrip := Economy.STARTING_SCRIP
var arena_wins := 0
var arena_losses := 0
## The week (`Contracts.week_of`) the Blade Tournament's weekly prize was
## last won, or -1: the prize is paid once a week (`Arena._crown`).
var arena_prize_week := -1
## The home base upgrades owned (ids from `BaseUpgrades`). Never lost. A save
## from before upgrades existed has none: the starter bunker.
var base_upgrades: Array[String] = []
## Which room stands in which socket off the base's hub (`BasePlan`). Only
## where things stand: never lost, and changed for free at the plan table.
var base_plan: Dictionary = BasePlan.clean(null)
## The blueprints known (blueprint item ids, see `Crafting`). Never lost.
var blueprints: Array[String] = []
## Standing with each army a contractor has worked for ({army: points},
## `ArmyStanding`). Never lost.
var army_standing := {}
## The most legs of a beacon run brought home in one life (`BeaconRun`).
var deepest_run := 0
## The contract board's jobs played solo (`Contracts`: offers, held jobs and
## their progress), taken at the records board in the base. Solo play is
## offline play: these count only here and never move to an online account
## (Caleb's call, 2 December 2026). Online, the server keeps its own.
var contracts := {}
## The insurance policy (`SafetyNets`): {"item", "ready_at"}.
var insurance := SafetyNets.fresh()
## The racing league (`RaceLeague`): rating, league, rivals beaten and
## recent results. Only live races in Meridian move it.
var racing := RaceLeague.fresh()
## How far through the new player's tour this player is (`Onboarding`). A
## view of their own progress, kept only here: a server never reads it.
var onboarding := Onboarding.fresh()
## The notes read out in the worlds (ids in their `lore.json`, `Lore`), in
## the order found. The player's own record and never worth anything, so it
## is kept here online too and no server reads it.
var lore_found: Array[String] = []


func _ready() -> void:
	# A dedicated server never uses the solo profile, so it never writes one
	# (it would race the game that started it for the same files).
	if "--server" in OS.get_cmdline_user_args():
		persist = false
	# A new player starts with nothing on; a save replaces it.
	loadout = StashRules.new_player_loadout()
	load_profile()
	grant_welcome_crate()
	grant_gear_crates()
	# DEV MODE: start on the dev save if dev mode was left on.
	DevMode.ensure_loaded()
	apply_dev_mode()


## DEV MODE: puts this profile on the save dev mode asks for (the dev save
## while it is on, the real one otherwise) and, while on, tops the dev stash
## up with everything. Call again whenever dev mode changes or after a run.
func apply_dev_mode() -> void:
	use_save(DEV_SAVE_PATH if DevMode.active() else SAVE_PATH)
	if save_path == DEV_SAVE_PATH:
		scrip = DevMode.top_up(stash)
		DevMode.top_up_base(base_upgrades)
		DevMode.top_up_blueprints(blueprints)
		save()


## Saves to the current file, then switches to `path` and loads it. Who you
## are (name, look, online secret, controls) comes along, so dev mode and
## online play see the same player.
func use_save(path: String) -> void:
	if path == save_path:
		return
	save()
	var keep := {}
	for key in WHO:
		keep[key] = get(key)
	save_path = path
	reset()
	identity_key = ""
	online_secret = ""
	sign_in_was = {}
	load_profile()
	grant_welcome_crate()
	grant_gear_crates()
	# A save that never signed in has no sign-in of its own to bring: the
	# other one keeps its key (dev mode switches here on every launch).
	if str(keep.identity_key) == "" and str(keep.online_secret) == "":
		for key: String in SIGN_IN:
			keep.erase(key)
	for key: String in keep:
		set(key, keep[key])
	save()


func reset() -> void:
	crates_granted.clear()
	mastery.clear()
	stash.clear()
	loadout = StashRules.new_player_loadout()
	welcome_granted = false
	fresh_start = FRESH_START
	raids_played = 0
	raids_extracted = 0
	kills = 0
	renown = 0
	scrip = Economy.STARTING_SCRIP
	arena_wins = 0
	arena_losses = 0
	arena_prize_week = -1
	racing = RaceLeague.fresh()
	base_upgrades.clear()
	base_plan = BasePlan.clean(null)
	blueprints.clear()
	army_standing = {}
	deepest_run = 0
	contracts = {}
	insurance = SafetyNets.fresh()
	onboarding = Onboarding.fresh() if tour_on_reset else Onboarding.finished()
	lore_found.clear()


## Keeps a note read out in a world. True the first time.
func find_lore(id: String) -> bool:
	if id in lore_found:
		return false
	lore_found.append(id)
	save()
	return true


func record_arena(won: bool) -> void:
	if won:
		arena_wins += 1
	else:
		arena_losses += 1
	save()


## The Blade Tournament's weekly prize for `week`: its items go in the
## stash, once a week. False, changing nothing, if this week's was paid.
func arena_prize(week: int, items: Array) -> bool:
	if week == arena_prize_week:
		return false
	arena_prize_week = week
	add_to_stash(items)
	return true


## A live race's result for this racer (`RaceLeague.clean_result`): moves
## the league standing and pays its scrip.
func record_race(result: Dictionary) -> Dictionary:
	var applied := RaceLeague.apply(racing, result, Contracts.today())
	racing = applied.state
	scrip = Economy.add(scrip, int(applied.scrip))
	save()
	return applied


## Notes a lap on a track and machine (`RaceLeague.note_best`): true when it
## is a new best, which is saved. Its ghost is kept by the race's bank.
## Solo: fits a tuning kit to a machine (`RaceLeague.set_kit`).
func tune_race(machine: String, kit: String) -> bool:
	if not RaceLeague.set_kit(racing, machine, kit):
		return false
	save()
	return true


func keep_race_best(track_id: String, machine: String, lap: float) -> bool:
	if not RaceLeague.note_best(racing, track_id, machine, lap):
		return false
	save()
	return true


func grant_welcome_crate() -> void:
	if welcome_granted:
		return
	welcome_granted = true
	add_to_stash(WELCOME_CRATE)


## Grants every gear crate this profile has not had yet.
func grant_gear_crates() -> void:
	for crate: String in GEAR_CRATES:
		if crate not in crates_granted:
			crates_granted.append(crate)
			add_to_stash(GEAR_CRATES[crate])


## Adds items to the stash. Starter kit items are free and never stashed,
## and a blueprint not known yet is learned instead of stored.
func add_to_stash(ids: Array) -> void:
	StashRules.add_items(stash, ids)
	Crafting.learn(stash, blueprints)
	save()


## Puts a stash item in a loadout slot. Returns false if it does not fit.
func equip(slot: String, id: String) -> bool:
	if not StashRules.can_equip(stash, slot, id):
		return false
	loadout[slot] = id
	save()
	return true


func unequip(slot: String) -> void:
	loadout.erase(slot)
	save()


func equipped(slot: String) -> String:
	return loadout.get(slot, "")


## Drops loadout entries whose item is no longer in the stash (lost in a raid).
func validate_loadout() -> void:
	StashRules.validate_loadout(stash, loadout)
	save()


## Takes the loadout out of the stash for a raid and returns the full kit:
## chosen gear and healing (see `StashRules.checkout`).
func checkout_loadout(world: WorldDef) -> Array[String]:
	if not world.gear_at_risk:
		# Nothing at stake (a race world): the same kit, but nothing leaves.
		return StashRules.checkout(stash.duplicate(), loadout.duplicate(), world)
	var kit := StashRules.checkout(stash, loadout, world)
	save()
	return kit


## Buys one item from a hub shop into the stash. Returns {"ok"} or {"ok": false, "error"}.
func buy(shop_id: String, item_id: String) -> Dictionary:
	return _bank(Economy.buy(stash, scrip, shop_id, item_id))


## Sells up to `count` of a stash item to the shops.
func sell(item_id: String, count: int = 1) -> Dictionary:
	return _bank(Economy.sell(stash, loadout, scrip, item_id, count))


## Sells every trade good (loot that is not gear) in the stash.
func sell_loot() -> Dictionary:
	return _bank(Economy.sell_loot(stash, scrip))


## Buys a home base upgrade (an id from `BaseUpgrades`): checks what it needs
## and its price, and takes the scrip. Returns {"ok"} or {"ok": false, "error"}.
func buy_upgrade(upgrade_id: String) -> Dictionary:
	return _bank(BaseUpgrades.buy(base_upgrades, scrip, upgrade_id))


## Changes the home base's plan (`BasePlan.change`): a room moved into a
## socket (the room there takes its old socket), or with `key` "shape" or
## "style:<room>" a hub shape or a room style the base's upgrades unlock.
## Free. Returns {"ok"} or {"ok": false, "error"}.
func place_room(key: String, value: String) -> Dictionary:
	var result := BasePlan.change(base_plan, base_upgrades, key, value)
	if not result.ok:
		return result
	base_plan = result.plan
	save()
	return {"ok": true}


## Crafts one item (an id from `Crafting.RECIPES`) at the gunsmith bench:
## checks the blueprint, takes the parts and the fee, and adds what was made
## to the stash. Returns {"ok"} or {"ok": false, "error"}.
func craft(item_id: String) -> Dictionary:
	return _bank(Crafting.craft(stash, blueprints, scrip, item_id))


## The insurance policy, lapsed first if its item is no longer in the stash.
## Read only at home, never while a deploy has the item out.
func insurance_policy() -> Dictionary:
	if SafetyNets.lapse(insurance, stash):
		save()
	return insurance


## Insures one stash item (`SafetyNets.insure`). Returns {"ok"} or
## {"ok": false, "error"}.
func insure(item_id: String) -> Dictionary:
	return _bank(SafetyNets.insure(insurance_policy(), stash, scrip, item_id, Time.get_unix_time_from_system()))


## Ends the policy, with no refund.
func cancel_insurance() -> Dictionary:
	var result := SafetyNets.cancel(insurance)
	if result.ok:
		save()
	return result


## The insured item if `kit` (just checked out for a deploy) carries it.
func insured_in(kit: Array) -> String:
	return SafetyNets.covered(insurance, kit)


## A finished life recalled `recalled` home: the policy pays out if it was
## the insured item.
func claim_insurance(recalled: String) -> void:
	if SafetyNets.claim(insurance, recalled, Time.get_unix_time_from_system()):
		save()


## Adds `delta` scrip (a cost when negative) for anything outside the
## shops, such as a wager. Refuses, changing nothing, if it would go below zero.
func change_scrip(delta: int) -> bool:
	if not Economy.can_change(scrip, delta):
		return false
	scrip = Economy.add(scrip, delta)
	save()
	return true


func _bank(result: Dictionary) -> Dictionary:
	scrip = result.scrip
	if result.ok:
		save()
	return result


## Saves a look. Parts from outfits that are neither starter clothing nor in
## `owned` (outfit ids) fall back to starter clothing. `owned` null means
## what the local stash unlocks; online, pass what the server's stash unlocks.
func set_appearance(p_appearance: Variant, owned: Variant = null) -> void:
	appearance = Human.player_look(p_appearance, owned_outfits() if owned == null else owned)
	save()


## Keeps the Mirror app's saved looks.
func set_saved_looks(looks: Array) -> void:
	saved_looks = Human.saved_looks(looks)
	save()


## The customizer outfits the clothing in the local stash unlocks.
func owned_outfits() -> Array[String]:
	return Economy.unlocked_outfits(stash)


## The key every sign-in secret is made from, created the first time. A
## save from before it had `online_secret` instead, and accounts kept under
## that: it is offered once more ("was") to the servers that have already
## seen it (your own, the ones this game had met, and the official ones)
## and to no server met later.
func get_identity_key() -> String:
	if identity_key.length() < 32:
		identity_key = Crypto.new().generate_random_bytes(32).hex_encode()
		if online_secret.length() >= 16:
			var seen: Array[String] = [ServerTrust.REALM_OFFICIAL, OWN_SERVERS]
			seen.append_array(ServerTrust.known_realms())
			for realm in seen:
				sign_in_was[realm] = OLD_SECRET
		save()
	return identity_key


## The secret this game signs in with to the servers of `realm`
## (`ServerTrust.realm`), and nowhere else: knowing one says nothing about
## another, nor about the key.
func secret_for(realm: String) -> String:
	if realm == "":
		return ""
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, get_identity_key().hex_decode(),
			("verge sign-in 1:" + realm).to_utf8_buffer()).hex_encode()


## What to sign in to `realm` with (`NetSession.sign_in`): {"secret"}, and
## "was" where the account may still be kept under another (`sign_in_was`).
## `local` is a server on this computer: an older save's secret is offered
## to any of those, every time, since a dev server and a normal one keep
## different accounts and the secret goes nowhere it has not been.
func sign_in_for(realm: String, local := false) -> Dictionary:
	var mine := {"secret": secret_for(realm)}
	var before := str(sign_in_was.get(realm, sign_in_was.get(OWN_SERVERS, "") if local else ""))
	if before == OLD_SECRET and online_secret.length() >= 16:
		mine["was"] = online_secret
	elif before != "" and before != OLD_SECRET and before != realm:
		mine["was"] = secret_for(before)
	return mine


## `realm` let this game in: its account is kept under the secret made for
## it from now on, and no other is offered there again.
func signed_in_as(realm: String) -> void:
	if sign_in_was.has(realm):
		sign_in_was.erase(realm)
		save()


## The player trusted a server whose certificate changed (the phone's
## Servers app): the account there is kept under what this game showed the
## old certificate, so that is offered to the new one once.
func server_changed(was_realm: String, now_realm: String) -> void:
	if was_realm == "" or now_realm == "" or was_realm == now_realm:
		return
	get_identity_key()
	sign_in_was[now_realm] = str(sign_in_was.get(was_realm, was_realm))
	sign_in_was.erase(was_realm)
	save()


## The address your base's door leads to, or "" for a server of your own:
## the one you chose, else the official server once there is one
## (DESIGN.md section 14, "Official servers by default").
func door_server() -> String:
	if home_server == OWN_DOOR:
		return ""
	if home_server != "":
		return home_server
	# DEV MODE: its unlocked gear is only on a server of your own.
	if DevMode.active():
		return ""
	return ServerTrust.default_host()


## The door leads to a server of your own from now on. Only a choice worth
## remembering once there is an official server to choose it over.
func use_own_server() -> void:
	home_server = OWN_DOOR if ServerTrust.default_host() != "" else ""
	save()


## What a server of your own on this computer is handed to make you the
## player you are at home (`StashService.host_profile`): this save and
## `host_pass`, which the game shows again as it signs in
## (`NetSession.host_pass`) and which is how that server knows you. Never
## the key, nor any secret.
func host_handoff(host_pass: String) -> Dictionary:
	var handed := to_dict()
	for key: String in ["identity_key", "online_secret", "sign_in_was"]:
		handed.erase(key)
	handed["host_pass"] = host_pass
	return handed


func record_raid(result: Dictionary) -> void:
	raids_played += 1
	if result.get("outcome", "") == "left":
		raids_extracted += 1
	kills += result.get("kills", 0)
	renown += maxi(0, int(result.get("renown", 0)))
	scrip = Economy.add(scrip, Economy.payout(result))
	var gained: Dictionary = result.get("mastery_xp", {})
	for track: String in gained:
		mastery.add_xp(track, int(gained[track]))
	# Standing with the armies (`ArmyStanding`), and an army's paint at its top rank.
	var ranked := ArmyStanding.settle(army_standing, result, stash)
	if not (ranked.items as Array).is_empty():
		add_to_stash(ranked.items)
	# The deepest beacon run, and the paint for a whole one.
	var ran := BeaconRun.settle(deepest_run, result, stash)
	deepest_run = ran.deepest
	if not (ran.items as Array).is_empty():
		add_to_stash(ran.items)
	# The solo contract board's jobs count a sign-out and pay at once, as
	# the server's do (`StashService.settle`).
	var paid := Contracts.settle(contracts_state(), result, Contracts.today(), blueprints)
	scrip = Economy.add(scrip, int(paid.scrip))
	if not (paid.items as Array).is_empty():
		add_to_stash(paid.items)
	if not (paid.finished as Array).is_empty():
		# For the player's own report, as the server adds it online.
		result["contracts_finished"] = paid.finished
		result["contract_scrip"] = paid.scrip
	validate_loadout()


## The solo contract board, cleaned and brought up to today.
func contracts_state() -> Dictionary:
	contracts = Contracts.clean(contracts, Contracts.today())
	return contracts


## The solo contract board: "take" or "drop" job `job_id`, or "reroll"
## today's offers, by the same rules as the server's (`StashService.contract`).
func contract(action: String, job_id: String = "") -> Dictionary:
	var state := contracts_state()
	var result: Dictionary
	match action:
		"take":
			result = Contracts.take(state, job_id, Contracts.today())
		"drop":
			result = Contracts.drop(state, job_id, Contracts.today())
		"reroll":
			result = Contracts.reroll(state, Contracts.today())
		_:
			return {"ok": false, "error": "Unknown request."}
	if result.get("ok", false):
		save()
	return result


func stash_value() -> int:
	return ItemDB.total_value(stash)


## Takes on the player state (`StashRules.CARRIED`) of your account on a
## server you host yourself, where you are the same player: what you did
## there is what you have at home. `snapshot` is `StashService.snapshot`.
func adopt_account(snapshot: Dictionary) -> void:
	var data := to_dict()
	for key: String in StashRules.CARRIED:
		if snapshot.has(key):
			data[key] = snapshot[key]
	load_dict(data)


func save() -> void:
	if not persist:
		return
	# The save on disk becomes the backup only if it reads back whole, so a
	# broken file never pushes out the last good one.
	if typeof(SafeFile.read_json(save_path)) == TYPE_DICTIONARY:
		SafeFile.write(save_path + BACKUP, SafeFile.read(save_path))
	# Whole or not at all: a crash mid-save leaves the old file (or its
	# ".tmp") to load.
	if not SafeFile.write(save_path, JSON.stringify(to_dict(), "\t")):
		push_warning("Profile: could not write %s" % save_path)


## Everything the save holds, as plain data.
func to_dict() -> Dictionary:
	return {
		"version": 2,
		"stash": stash,
		"loadout": loadout,
		StashRules.BARE_KEY: true,
		"welcome_granted": welcome_granted,
		"fresh_start": fresh_start,
		"crates_granted": crates_granted,
		"mastery": mastery.to_dict(),
		"player_name": player_name,
		"last_server": last_server,
		"home_server": home_server,
		"online_secret": online_secret,
		"identity_key": identity_key,
		"sign_in_was": sign_in_was,
		"appearance": appearance,
		"saved_looks": saved_looks,
		"raids_played": raids_played,
		"raids_extracted": raids_extracted,
		"kills": kills,
		"renown": renown,
		"scrip": scrip,
		"arena_wins": arena_wins,
		"arena_losses": arena_losses,
		"arena_prize_week": arena_prize_week,
		"racing": racing,
		"base_upgrades": base_upgrades,
		"base_plan": base_plan,
		"blueprints": blueprints,
		"army_standing": army_standing,
		"deepest_run": deepest_run,
		"contracts": contracts,
		"insurance": insurance,
		"onboarding": onboarding,
		"lore_found": lore_found,
	}.duplicate(true)


func load_profile() -> void:
	if not persist or not (SafeFile.exists(save_path) or SafeFile.exists(save_path + BACKUP)):
		return
	var data: Variant = SafeFile.read_json(save_path)
	if typeof(data) != TYPE_DICTIONARY:
		data = SafeFile.read_json(save_path + BACKUP)
		if SafeFile.exists(save_path):
			SafeFile.write(save_path + BROKEN, SafeFile.read(save_path))
		if typeof(data) != TYPE_DICTIONARY:
			push_warning("Profile: save file is unreadable, starting fresh (kept as %s)" % (save_path + BROKEN))
			return
		push_warning("Profile: save file is unreadable, loaded the backup")
	load_dict(data)
	if save_path == SAVE_PATH and fresh_start < FRESH_START:
		SafeFile.write(FRESH_START_BACKUP, JSON.stringify(data, "\t"))
		start_fresh()


## Sets this profile back to a fresh player (see `FRESH_START`), keeping who
## you are. The welcome crate follows (`grant_welcome_crate`).
func start_fresh() -> void:
	var keep := {}
	for key in WHO:
		keep[key] = get(key)
	reset()
	for key: String in keep:
		set(key, keep[key])
	# Clothing bought before is gone with the stash.
	appearance = Human.player_look(appearance, owned_outfits())
	fresh_start = FRESH_START
	save()


## Takes on a save's data, checked as it goes.
func load_dict(data: Dictionary) -> void:
	stash.clear()
	for id: Variant in data.get("stash", []):
		if typeof(id) == TYPE_STRING and ItemDB.has_item(id) and not ItemDB.has_tag(id, "starter"):
			stash.append(id)
	loadout.clear()
	var saved_loadout: Variant = data.get("loadout", {})
	if typeof(saved_loadout) == TYPE_DICTIONARY:
		for slot: Variant in saved_loadout:
			if typeof(slot) == TYPE_STRING and typeof(saved_loadout[slot]) == TYPE_STRING:
				loadout[slot] = saved_loadout[slot]
	StashRules.upgrade_loadout(data, loadout)
	welcome_granted = bool(data.get("welcome_granted", false))
	fresh_start = int(data.get("fresh_start", 0))
	crates_granted.clear()
	for crate: Variant in data.get("crates_granted", []):
		if typeof(crate) == TYPE_STRING:
			crates_granted.append(crate)
	mastery.load_dict(data.get("mastery", {}))
	player_name = str(data.get("player_name", "Raider")).left(20)
	last_server = str(data.get("last_server", "127.0.0.1")).left(80)
	home_server = str(data.get("home_server", "")).left(80)
	online_secret = str(data.get("online_secret", "")).left(128)
	identity_key = str(data.get("identity_key", "")).left(128)
	sign_in_was = {}
	var was_data: Variant = data.get("sign_in_was")
	if was_data is Dictionary:
		for realm: Variant in (was_data as Dictionary).keys().slice(0, 256):
			sign_in_was[str(realm).left(128)] = str(was_data[realm]).left(128)
	# Kept as chosen: clothing bought on a server is not in the local stash.
	# What may actually be worn is checked wherever the look is used.
	appearance = Human.sanitize(data.get("appearance"))
	saved_looks = Human.saved_looks(data.get("saved_looks"))
	raids_played = int(data.get("raids_played", 0))
	raids_extracted = int(data.get("raids_extracted", 0))
	kills = int(data.get("kills", 0))
	renown = maxi(0, int(data.get("renown", 0)))
	scrip = Economy.read_saved(data)
	arena_wins = maxi(0, int(data.get("arena_wins", 0)))
	arena_losses = maxi(0, int(data.get("arena_losses", 0)))
	arena_prize_week = int(data.get("arena_prize_week", -1))
	racing = RaceLeague.clean(data.get("racing"))
	base_upgrades = BaseUpgrades.clean(data.get("base_upgrades"))
	base_plan = BasePlan.clean(data.get("base_plan"))
	blueprints = Crafting.clean(data.get("blueprints"))
	Crafting.learn(stash, blueprints)
	army_standing = ArmyStanding.clean(data.get("army_standing"))
	deepest_run = BeaconRun.clean(data.get("deepest_run"))
	contracts = data.get("contracts", {}).duplicate(true) if typeof(data.get("contracts")) == TYPE_DICTIONARY else {}
	insurance = SafetyNets.clean(data.get("insurance"))
	validate_loadout()
	lore_found.clear()
	if typeof(data.get("lore_found")) == TYPE_ARRAY:
		for note: Variant in data.lore_found:
			if note is String and note not in lore_found:
				lore_found.append(note)
	# A save from before the tour existed gets it only if it is a brand new
	# player's (nothing played, nothing on); anyone else already knows the way.
	if data.has("onboarding"):
		onboarding = Onboarding.clean(data.onboarding)
	elif raids_played == 0 and loadout.is_empty():
		onboarding = Onboarding.fresh()
	else:
		onboarding = Onboarding.finished()
