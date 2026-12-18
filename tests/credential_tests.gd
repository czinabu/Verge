extends RefCounted
## Checks that no two servers are shown the same sign-in secret
## (docs/systems/online.md, "A secret for each server"): whoever runs a
## community server cannot sign in as its players on the official servers,
## on another community server or on a player's own.
##
## The game keeps one key that never leaves the computer (`Profile.identity_key`)
## and makes a secret from it for each realm (`ServerTrust.realm`,
## `Profile.secret_for`). An account made by an older game, which showed
## every server one secret, moves the first time its player signs in
## (`StashService.sign_in`, "was").
## `-- --groups CredentialTests` runs just these.

const Accounts := preload("res://core/account/stash_service.gd")
const ServerTrust := preload("res://core/net/server_trust.gd")
const KNOWN := "user://test_credential_servers.cfg"


static func run(t: Node) -> void:
	print("Credentials: a secret for each server, and old accounts move to theirs")
	var was_path := ServerTrust.known_path
	var was_loopback := ServerTrust.trust_loopback
	ServerTrust.known_path = KNOWN
	DirAccess.remove_absolute(ProjectSettings.globalize_path(KNOWN))
	var friend := ServerTrust.pem_of(ServerTrust.identity("user://test_credential_friend", false)[1])
	var stranger := ServerTrust.pem_of(ServerTrust.identity("user://test_credential_stranger", false)[1])
	_realms(t, friend, stranger)
	_secrets(t, friend, stranger)
	_old_accounts(t)
	_old_saves(t, friend, stranger)
	_changed_server(t, friend, stranger)
	ServerTrust.known_path = was_path
	ServerTrust.trust_loopback = was_loopback
	DirAccess.remove_absolute(ProjectSettings.globalize_path(KNOWN))
	_fresh_profile()


static func _fresh_profile() -> void:
	Profile.reset()
	Profile.online_secret = ""
	Profile.identity_key = ""
	Profile.sign_in_was = {}


## Who a game is to a server: the official ones together, and any other by
## the certificate the connection is checked against.
static func _realms(t: Node, friend: String, stranger: String) -> void:
	ServerTrust.trust_loopback = true
	t.check(ServerTrust.realm("127.0.0.1", "first") == "" and ServerTrust.realm("203.0.113.9", "first") == "",
			"a server never met is nobody yet, this computer's own included")
	t.check(ServerTrust.realm("203.0.113.9", "probe") == "" and ServerTrust.realm("203.0.113.9", "plain") == ""
			and ServerTrust.realm("203.0.113.9", "pinned") == "",
			"nor is one reached without a check")
	var named := ServerTrust.realm("203.0.113.9", "met", friend)
	t.check(named.begins_with("server:") and named == ServerTrust.realm_of(friend)
			and named != ServerTrust.realm("203.0.113.9", "met", stranger),
			"anyone else's server is named by its certificate")
	ServerTrust.remember("203.0.113.9", friend)
	ServerTrust.remember("friend.example", friend)
	t.check(ServerTrust.realm("203.0.113.9", "pinned") == named and ServerTrust.realm("friend.example", "pinned") == named
			and ServerTrust.known_realms() == [named],
			"so it is the same server at every address it has")
	var officials := ServerTrust.official_hosts.duplicate()
	ServerTrust.official_hosts = ["play.example"] as Array[String]
	t.check(ServerTrust.realm("play.example", "official") == ServerTrust.REALM_OFFICIAL,
			"and every official server is one realm, since they share their accounts")
	ServerTrust.official_hosts = officials
	t.check(ServerTrust.realm("127.0.0.1", "met", friend) == named,
			"a server at home is the same one to its host as to the friends who join its address")
	t.check(Array(ServerTrust.attempts_for("127.0.0.1", 4000)) == ["first"], "this computer's own is met afresh each time the game runs")
	ServerTrust.note_local("127.0.0.1", 4000, friend)
	t.check(Array(ServerTrust.attempts_for("127.0.0.1", 4000)) == ["met", "first"]
			and Array(ServerTrust.attempts_for("127.0.0.1", 4001)) == ["first"] and ServerTrust.known("127.0.0.1") == "",
			"and after that joined straight away, checked against what it showed, without being pinned")
	ServerTrust.note_local("127.0.0.1", 4000, "")


## One key, a secret for each realm, and none says anything about another.
static func _secrets(t: Node, friend: String, stranger: String) -> void:
	_fresh_profile()
	var official := Profile.secret_for(ServerTrust.REALM_OFFICIAL)
	var local := Profile.secret_for("server:another")
	var theirs := Profile.secret_for(ServerTrust.realm_of(friend))
	var other := Profile.secret_for(ServerTrust.realm_of(stranger))
	var all := [official, local, theirs, other]
	var distinct := {}
	for secret: String in all:
		distinct[secret] = true
	t.check(distinct.size() == 4 and all.all(func(secret: String) -> bool:
				return secret.length() >= Accounts.MIN_SECRET and secret != Profile.identity_key),
			"the official servers and every other server are each shown a different secret")
	t.check(official == Profile.secret_for(ServerTrust.REALM_OFFICIAL) and Profile.secret_for("") == "",
			"the same one every time, and none for a server that is nobody yet")
	t.check(not Profile.sign_in_for(ServerTrust.REALM_OFFICIAL).has("was") and Profile.online_secret == "",
			"a new player has no older secret to offer anyone")
	var key := Profile.identity_key
	Profile.load_dict(Profile.to_dict())
	t.check(Profile.identity_key == key and Profile.secret_for(ServerTrust.REALM_OFFICIAL) == official,
			"the key is kept in the save")
	Profile.start_fresh()
	t.check(Profile.identity_key == key, "and a fresh start keeps who you are")

	# What the review asked for: a community server's host tries the secret
	# its player showed it on the official servers.
	var officials := Accounts.new()
	officials.persist = false
	var community := Accounts.new()
	community.persist = false
	t.check(officials.sign_in("Mara", official).ok and community.sign_in("Mara", theirs).ok,
			"a player makes an account on the official servers and on a community server")
	t.check(not officials.sign_in("Mara", theirs).ok and not officials.sign_in("Mara", theirs, theirs).ok
			and not community.sign_in("Mara", official).ok,
			"what the community server was shown does not sign in as them on the official ones")


## An account from before each server had its own secret moves to it the
## first time its player shows both.
static func _old_accounts(t: Node) -> void:
	var stash := Accounts.new()
	stash.persist = false
	var old := Accounts.new_secret()
	var mine := Accounts.new_secret()
	var id: String = stash.sign_in("Olde Hand", old).account_id
	var token: String = stash.sign_in_with({"method": "secret", "name": "Olde Hand", "secret": old}).token
	t.check(not stash.sign_in("Olde Hand", mine).ok and not stash.sign_in("Olde Hand", mine, Accounts.new_secret()).ok,
			"a new secret alone, or with the wrong old one, is still someone else")
	var moved := stash.sign_in_with({"method": "secret", "name": "Olde Hand", "secret": mine, "was": old})
	t.check(moved.ok and moved.account_id == id and not moved.created,
			"shown with the secret the account was made with, the new one takes its place")
	t.check(not stash.sign_in("Olde Hand", old).ok and not stash.verify(token).ok,
			"the old secret signs in no more, nor a token it was given")
	t.check(stash.sign_in("Olde Hand", mine).ok and stash.sign_in("Olde Hand", mine, old).ok,
			"and the new one does from then on")
	t.check(not stash.sign_in("Olde Hand", Accounts.new_secret(), old).ok,
			"so whoever else was shown the old secret cannot take the account after its player has")
	var fresh := stash.sign_in("Newcomer", mine, old)
	t.check(fresh.ok and fresh.created and not stash.sign_in("Newcomer", old).ok,
			"a new account is made under the new secret only")

	var strict := Accounts.new()
	strict.persist = false
	strict.takes_old_secrets = false
	strict.sign_in("Olde Hand", old)
	t.check(not strict.sign_in("Olde Hand", mine, old).ok and strict.sign_in("Olde Hand", old).ok,
			"a server that has stopped taking old secrets moves nobody")


## A save from an older game: its one secret is offered once more to the
## servers that have already seen it, and to no other.
static func _old_saves(t: Node, friend: String, stranger: String) -> void:
	_fresh_profile()
	ServerTrust.forget("203.0.113.9")
	ServerTrust.forget("friend.example")
	ServerTrust.remember("friend.example", friend)
	var old := Accounts.new_secret()
	var save := Profile.to_dict()
	save.erase("identity_key")
	save.erase("sign_in_was")
	save["online_secret"] = old
	Profile.load_dict(save)
	var known := ServerTrust.realm_of(friend)
	var unknown := ServerTrust.realm_of(stranger)
	t.check(Profile.sign_in_for(ServerTrust.REALM_OFFICIAL).get("was", "") == old
			and Profile.sign_in_for(unknown, true).get("was", "") == old
			and Profile.sign_in_for(known).get("was", "") == old,
			"an older save offers its secret to the official servers, any on this computer and the ones it had met")
	t.check(not Profile.sign_in_for(unknown).has("was") and Profile.sign_in_for(unknown).secret != old,
			"and never to a server met since, which could try it on the others")
	t.check(Profile.sign_in_for(known).secret != old and Profile.identity_key != old
			and old not in Profile.secret_for(ServerTrust.REALM_OFFICIAL),
			"the new secrets are not made from the old one, which every server joined has seen")

	# The whole move, on a server that kept the account under the old secret.
	var stash := Accounts.new()
	stash.persist = false
	stash.sign_in(Profile.player_name, old)
	var first := Profile.sign_in_for(known)
	t.check(stash.sign_in(Profile.player_name, first.secret, first.get("was", "")).ok, "the account moves as its player signs in")
	Profile.signed_in_as(known)
	var next := Profile.sign_in_for(known)
	t.check(not next.has("was") and stash.sign_in(Profile.player_name, next.secret).ok
			and Profile.sign_in_for(ServerTrust.REALM_OFFICIAL).get("was", "") == old,
			"and the old secret is not shown there again, while the servers not joined yet still get it once")
	Profile.load_dict(Profile.to_dict())
	t.check(not Profile.sign_in_for(known).has("was") and Profile.sign_in_for(unknown, true).get("was", "") == old,
			"which the save remembers")


## A server whose certificate changed, once its player trusts the new one
## (the phone's Servers app), is still the server the account is on.
static func _changed_server(t: Node, friend: String, stranger: String) -> void:
	_fresh_profile()
	var before := ServerTrust.realm_of(friend)
	var after := ServerTrust.realm_of(stranger)
	var stash := Accounts.new()
	stash.persist = false
	stash.sign_in(Profile.player_name, Profile.secret_for(before))
	Profile.server_changed(before, after)
	var mine := Profile.sign_in_for(after)
	t.check(mine.get("was", "") == Profile.secret_for(before) and mine.secret == Profile.secret_for(after)
			and stash.sign_in(Profile.player_name, mine.secret, mine.get("was", "")).ok,
			"trusting a server's new certificate carries the account over to it")
	Profile.signed_in_as(after)
	t.check(not Profile.sign_in_for(after).has("was"), "once")
	_fresh_profile()
