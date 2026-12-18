extends RefCounted
## Offline play counting online only for what can't be traded
## (docs/solo-and-community.md 1.1 B, `OfflineRecord`). The test runner
## finds this file by itself and calls `run(t)`.

const StashService := preload("res://core/account/stash_service.gd")
const OfflineRecord := preload("res://core/progression/offline_record.gd")
const RenownLedger := preload("res://core/progression/renown_ledger.gd")
const Hub := preload("res://core/ui/hub.gd")


## Stands in for the `Profile` autoload: the fields a claim is read from.
class FakeProfile:
	extends RefCounted
	var renown := 0
	var raids_played := 0
	var raids_extracted := 0
	var kills := 0
	var base_upgrades: Array[String] = []
	var scrip := 0
	var blueprints: Array[String] = []


static func run(t: Node) -> void:
	print("Offline record")
	_pure(t)
	_server(t)
	var session := NetSession.new()
	session.player_name = "Lone Wolf"
	session.secret = StashService.new_secret()
	session.offline = {"renown": 2600}
	session._join_mode = "official"
	var hello: Dictionary = session._hello()
	t.check(hello.get("offline", {}).get("renown") == 2600, "the game sends its offline claim when it signs in")
	session.free()


static func _pure(t: Node) -> void:
	var profile := FakeProfile.new()
	profile.renown = 3000
	profile.raids_played = 12
	profile.raids_extracted = 5
	profile.kills = 80
	profile.scrip = 999999
	profile.base_upgrades.assign(["armory_alcove", "hub_ring"])
	var claim := OfflineRecord.claim_of(profile)
	t.check(claim.renown == 3000 and claim.lives == 12 and claim.signed_out == 5 and claim.kills == 80,
			"a claim carries the offline renown and record")
	t.check(claim.designs == ["hub_ring"], "a claim carries the design unlocks, never the upgrades that do something")
	t.check(not claim.has("scrip") and not claim.has("stash") and not claim.has("blueprints") and not claim.has("mastery"),
			"a claim carries nothing that can be traded")

	var junk := OfflineRecord.clean({"renown": -50, "kills": 1e15, "lives": "lots", "designs": ["armory_alcove", "nope", 7]})
	t.check(junk.renown == 0 and junk.kills == OfflineRecord.CAP and junk.lives == 0 and (junk.designs as Array).is_empty(),
			"a forged claim is clamped and loses anything that is not a design")
	t.check(OfflineRecord.clean("junk") == OfflineRecord.fresh(), "junk is an empty record")

	var raised := OfflineRecord.merge(claim, {"renown": 100, "kills": 200, "designs": ["finish_brass"]})
	t.check(raised.renown == 3000 and raised.kills == 200 and raised.lives == 12,
			"a claim only ever raises what is kept")
	t.check("hub_ring" in raised.designs and "finish_brass" in raised.designs, "designs from every claim are kept")

	t.check(OfflineRecord.title_renown({"renown": 500, "offline": {"renown": 2100}}) == 2600,
			"the rank reads online and offline renown together")
	t.check(RenownLedger.rank_for(OfflineRecord.title_renown({"renown": 0, "offline": claim})) \
			== RenownLedger.rank_for(3000), "offline renown alone earns its title online")
	t.check(OfflineRecord.look_upgrades(["armory_alcove"], claim) == ["armory_alcove", "hub_ring"],
			"the base's look adds the offline designs to what was bought")
	t.check(Hub.offline_text(OfflineRecord.fresh()) == "" and "kills 80" in Hub.offline_text(claim),
			"the records board shows an offline record only when there is one")


static func _server(t: Node) -> void:
	var dir := "user://test_offline_accounts_%d" % Time.get_ticks_usec()
	var service := StashService.new()
	service.save_dir = dir
	var secret := StashService.new_secret()
	var claim := {"renown": 2600, "lives": 9, "signed_out": 4, "kills": 60, "designs": ["hub_ring"]}
	var signed := service.sign_in_with({"method": "secret", "name": "Lone Wolf", "secret": secret, "offline": claim})
	t.check(signed.ok, "a sign-in with an offline claim goes through")
	var id: String = signed.account_id
	var snap := service.snapshot(id)
	var fresh := StashService.new()
	fresh.save_dir = dir + "_fresh"
	var plain := fresh.snapshot(str(fresh.sign_in("Lone Wolf", secret).account_id))
	t.check(snap.renown == 0 and snap.raids_played == 0 and snap.kills == 0, "the online record stays the server's own")
	t.check(snap.offline.renown == 2600 and snap.offline.lives == 9, "the offline record is kept beside it")
	t.check(RenownLedger.rank_for(OfflineRecord.title_renown(snap)) == RenownLedger.rank_for(2600),
			"the online rank counts offline renown")
	t.check(snap.scrip == plain.scrip and snap.stash == plain.stash and snap.blueprints == plain.blueprints \
			and snap.mastery == plain.mastery and snap.army_standing == plain.army_standing,
			"items, scrip, blueprints, mastery and standing stay offline")
	t.check("hub_ring" in snap.base_upgrades, "an offline design unlock dresses the online base")
	t.check(service.place_room(id, "shape", "ring").ok, "the plan table takes an offline design")
	var bought := service.buy_upgrade(id, "hub_ring")
	t.check(not bought.ok and service.snapshot(id).scrip == snap.scrip, "an offline design is never bought twice")
	var token: String = signed.token
	service.sign_in_with({"method": "token", "token": token, "offline": {"renown": 10, "kills": 70}})
	snap = service.snapshot(id)
	t.check(snap.offline.renown == 2600 and snap.offline.kills == 70,
			"a later claim, by token too, raises the record and never lowers it")
	var restarted := StashService.new()
	restarted.save_dir = dir
	t.check(restarted.snapshot(id).offline.renown == 2600, "the offline record is saved with the account")

	# The host of their own server: the account already is their offline
	# save, so a claim would count it twice.
	var host_dir := dir + "_host"
	var host := StashService.new()
	host.save_dir = host_dir
	var host_secret := StashService.new_secret()
	var host_pass := StashService.new_secret()
	host.host_profile = {"player_name": "Home Host", "host_pass": host_pass, "renown": 2600}
	var hosted := host.sign_in_with({"method": "secret", "name": "Home Host", "secret": host_secret, "host": host_pass,
			"offline": {"renown": 2600}})
	var host_snap := host.snapshot(str(hosted.account_id))
	t.check(host_snap.renown == 2600 and host_snap.offline.renown == 0 and OfflineRecord.title_renown(host_snap) == 2600,
			"the host's own offline save is not counted twice")
	service.close()
	restarted.close()
	fresh.close()
	host.close()
	for folder: String in [dir, dir + "_fresh", host_dir]:
		_remove(folder)


static func _remove(path: String) -> void:
	var folder := DirAccess.open(path)
	if folder == null:
		return
	for file in folder.get_files():
		folder.remove(file)
	for sub in folder.get_directories():
		_remove(path.path_join(sub))
	DirAccess.remove_absolute(path)
