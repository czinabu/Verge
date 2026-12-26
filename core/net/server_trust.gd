extends RefCounted
## Encrypted connections (DESIGN.md section 14): ENet's DTLS, with each
## server's own certificate remembered by the game the first time it joins
## (trust on first use, as ssh does), so no domain or paid certificate is
## needed.
##
## Server side: `identity(dir)` makes a key and a self-signed certificate on
## the first start and keeps them in `dir` (beside the accounts, so a Docker
## volume keeps them), shared by every session in the process.
##
## Client side: `attempts_for(host)` lists how `NetSession.join` tries to
## connect, in order:
## - "official": a server in `OFFICIAL_HOSTS`, checked against the
##   certificate built into this game for it (`OFFICIAL_CERTS`; a host with
##   none there is checked against the system's authorities and its host
##   name instead). Never remembered and never warned about: it either
##   checks out or the join fails.
## - "pinned": a server this game has met before, checked against the
##   certificate it showed then. A different one fails the handshake.
## - "first": a server not met before (or this computer's own, `is_loopback`):
##   encrypted but not checked. It is only asked for its certificate, and
##   sent nothing that signs in.
## - "met": the connection that follows "first", checked against the
##   certificate the server just named, so the sign-in goes to whoever
##   holds that certificate's key and to nobody else. It is remembered once
##   it lets you in (this computer's own only until the game closes,
##   `local_met`, so its next join skips "first").
## - "probe": after "pinned" failed, an unchecked connection that sends no
##   secret, only to fetch the certificate the server shows now. A different
##   one is "this server changed", shown on the phone's Servers app.
## - "plain": an unencrypted connection that sends only the version, so a
##   server from before encryption can say it is out of date.
##
## Who a game is to a server (`realm`): a game never shows two servers the
## same sign-in secret, or whoever runs one could sign in as its players on
## another. It keeps one key that never leaves the computer and makes a
## secret from it for each realm (`Profile.secret_for`): "official" for
## every official server (they share their accounts), and
## "server:<certificate>" for any other, this computer's own included,
## named by the certificate the connection was checked against, never by
## one a server only claims, and not by its address, which changes and
## which one server has several of (a server at home is 127.0.0.1 to its
## host and a public address to their friends).
##
## Load with `const ServerTrust := preload("res://core/net/server_trust.gd")`.

const SafeFile := preload("res://core/account/safe_file.gd")

## Hosts of official servers (none yet), as a player's game addresses them.
const OFFICIAL_HOSTS: Array[String] = []
## The certificate each official host shows (PEM, the text of its
## `server_identity/server.crt`; docs/hosting.md, "Make a server official"),
## built into the game so it is checked from the very first join and nobody
## can stand in for the server. A host left out must show a certificate the
## system's authorities vouch for.
const OFFICIAL_CERTS := {}

## The official list as it is used. Tests fill these; nothing else writes them.
static var official_hosts: Array[String] = OFFICIAL_HOSTS.duplicate()
static var official_certs: Dictionary = OFFICIAL_CERTS.duplicate()
## The name every server's own certificate is made out to, and checked against.
const COMMON_NAME := "Project Ares server"
## The realm that is not one server's certificate (`realm`).
const REALM_OFFICIAL := "official"
const KEY_FILE := "server.key"
const CERT_FILE := "server.crt"
## How long a server's own certificate lasts.
const CERT_YEARS := 20

## Where this game keeps the certificates of servers it has met: one
## ConfigFile, section "servers", host -> certificate (PEM).
static var known_path := "user://known_servers.cfg"
## This computer's own servers are encrypted but never pinned: nobody can
## stand between a game and a server on the same machine, and a dev server
## and a normal one keep different certificates. Tests turn it off.
static var trust_loopback := true

static var _identities := {} # dir -> [CryptoKey, X509Certificate]
static var _local_met := {} # "host:port" of this computer's own servers -> certificate (PEM)


## Server: this server's key and certificate, made and saved in `dir` on the
## first start. With `persist` false they are made in memory only.
##
## Several programs may share `dir` (one program per world shows one
## certificate, so a game that travels between them meets the server it
## remembers) and start at the same moment. So a new pair is written to a
## folder of its own and moved into place in one step: whichever program
## gets there first wins, and the others read what it wrote.
static func identity(dir: String, persist := true) -> Array:
	if _identities.has(dir):
		return _identities[dir]
	var pair := _load_identity(dir) if persist else []
	if not pair.is_empty():
		print("Server: certificate %s" % fingerprint(pem_of(pair[1])))
		_identities[dir] = pair
		return pair
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var now := Time.get_datetime_dict_from_system(true)
	var from := "%04d0101000000" % (int(now.year) - 1)
	var to := "%04d0101000000" % (int(now.year) + CERT_YEARS)
	var cert := crypto.generate_self_signed_certificate(key, "CN=%s,O=Project Ares,C=US" % COMMON_NAME, from, to)
	pair = [key, cert]
	if persist:
		var clean := dir.trim_suffix("/")
		var made := "%s.new-%d-%d" % [clean, OS.get_process_id(), randi()]
		DirAccess.make_dir_recursive_absolute(made)
		if not _save_identity(made, key, cert):
			push_warning("ServerTrust: could not save the server's certificate in %s" % dir)
		elif DirAccess.rename_absolute(made, clean) == OK:
			print("Server: made a new certificate %s" % fingerprint(pem_of(cert)))
		else:
			# Another program put its pair there first: that one is this
			# server's certificate.
			var theirs := _load_identity(dir)
			if theirs.is_empty():
				# No pair there after all (an empty folder in the way): save into it.
				DirAccess.make_dir_recursive_absolute(clean)
				if not _save_identity(clean, key, cert):
					push_warning("ServerTrust: could not save the server's certificate in %s" % dir)
				else:
					print("Server: made a new certificate %s" % fingerprint(pem_of(cert)))
			else:
				pair = theirs
				print("Server: certificate %s" % fingerprint(pem_of(pair[1])))
		if DirAccess.dir_exists_absolute(made):
			for file in DirAccess.get_files_at(made):
				DirAccess.remove_absolute(made.path_join(file))
			DirAccess.remove_absolute(made)
	_identities[dir] = pair
	return pair


## Saves the pair in `dir`, the key readable by this program's user only.
static func _save_identity(dir: String, key: CryptoKey, cert: X509Certificate) -> bool:
	if key.save(dir.path_join(KEY_FILE)) != OK:
		return false
	SafeFile.keep_private(dir.path_join(KEY_FILE))
	return cert.save(dir.path_join(CERT_FILE)) == OK


## The pair saved in `dir`, or [] if there is none to read.
static func _load_identity(dir: String) -> Array:
	var key := CryptoKey.new()
	var cert := X509Certificate.new()
	var key_path := dir.path_join(KEY_FILE)
	var cert_path := dir.path_join(CERT_FILE)
	if FileAccess.file_exists(key_path) and FileAccess.file_exists(cert_path) \
			and key.load(key_path) == OK and cert.load(cert_path) == OK:
		return [key, cert]
	return []


## A certificate as PEM text. Written out and read back, since
## `save_to_string` ends its text with a NUL the engine complains about.
static func pem_of(cert: X509Certificate) -> String:
	var path := OS.get_temp_dir().path_join("ares_cert_%d_%d.crt" % [OS.get_process_id(), randi()])
	if cert.save(path) != OK:
		return ""
	var pem := FileAccess.get_file_as_string(path).strip_edges() + "\n"
	DirAccess.remove_absolute(path)
	return pem


## Server: the DTLS setup for this server's identity.
static func server_options(dir: String, persist := true) -> TLSOptions:
	var pair := identity(dir, persist)
	return TLSOptions.server(pair[0], pair[1])


## Client: the connection modes `NetSession.join` tries for `host`, in order.
static func attempts_for(host: String, port := 0) -> Array[String]:
	if is_official(host):
		return ["official"]
	if trust_loopback and is_loopback(host):
		if local_met(host, port) != "":
			return ["met", "first"]
		return ["first"]
	if known(host) != "":
		return ["pinned", "probe", "plain"]
	return ["first", "plain"]


## Client: sets `peer` (made by `create_client`, not yet polled) up for
## `mode`. "plain" leaves it unencrypted.
## "met" checks against `met`, the certificate the server named (PEM).
static func setup_client(peer: ENetMultiplayerPeer, host: String, mode: String, met := "") -> Error:
	match mode:
		"met":
			var named := X509Certificate.new()
			if met == "" or named.load_from_string(met) != OK:
				return ERR_INVALID_DATA
			return peer.host.dtls_client_setup(COMMON_NAME, TLSOptions.client(named))
		"official":
			var built_in := str(official_certs.get(host, ""))
			if built_in == "":
				return peer.host.dtls_client_setup(host, TLSOptions.client())
			var official := X509Certificate.new()
			if official.load_from_string(built_in) != OK:
				return ERR_INVALID_DATA
			return peer.host.dtls_client_setup(COMMON_NAME, TLSOptions.client(official))
		"pinned":
			var cert := X509Certificate.new()
			if cert.load_from_string(known(host)) != OK:
				return ERR_INVALID_DATA
			return peer.host.dtls_client_setup(COMMON_NAME, TLSOptions.client(cert))
		"first", "probe":
			return peer.host.dtls_client_setup(host, TLSOptions.client_unsafe())
	return OK


## Client: who the game is to the server a `mode` connection to `host`
## reaches (see the top of this file), or "" where the server is not known
## for sure, and so is sent no secret. `met` is as for `setup_client`.
static func realm(host: String, mode: String, met := "") -> String:
	match mode:
		"official":
			return REALM_OFFICIAL
		"pinned":
			return realm_of(known(host))
		"met":
			return realm_of(met)
	return ""


## The certificate this computer's own server at `host`:`port` showed the
## last time this game joined it, since the game started, or "".
static func local_met(host: String, port: int) -> String:
	return str(_local_met.get("%s:%d" % [host, port], ""))


## Keeps (or with "" forgets) what `local_met` answers.
static func note_local(host: String, port: int, pem: String) -> void:
	if pem == "":
		_local_met.erase("%s:%d" % [host, port])
	else:
		_local_met["%s:%d" % [host, port]] = pem


## A server this game started for itself keeps its certificate in `dir`, on
## this same computer: it is known from there on each of `ports`, where it
## would otherwise be asked for it first ("first"). It is still checked
## against it ("met"), so another server there is found out.
static func meet_own(dir: String, ports: Array) -> void:
	var cert := X509Certificate.new()
	var path := dir.path_join(CERT_FILE)
	if not FileAccess.file_exists(path) or cert.load(path) != OK:
		return
	var pem := pem_of(cert)
	for port: int in ports:
		note_local("127.0.0.1", port, pem)


## The realm of the server that holds the certificate `pem`, or "".
static func realm_of(pem: String) -> String:
	var id := _cert_id(pem)
	return "server:" + id if id != "" else ""


## The realm of every server this game has met.
static func known_realms() -> Array[String]:
	var realms: Array[String] = []
	var file := ConfigFile.new()
	if file.load(known_path) == OK and file.has_section("servers"):
		for host in file.get_section_keys("servers"):
			var found := realm_of(str(file.get_value("servers", host, "")))
			if found != "" and found not in realms:
				realms.append(found)
	return realms


## Whether `host` is an official server.
static func is_official(host: String) -> bool:
	return host in official_hosts


## The official server a game goes to with no address typed (the base's door
## and the phone's Servers app): the first in the list, or "" with none.
static func default_host() -> String:
	return "" if official_hosts.is_empty() else official_hosts[0]


## Whether `host` is this computer.
static func is_loopback(host: String) -> bool:
	return host == "localhost" or host == "::1" or host.begins_with("127.")


## The certificate remembered for `host` (PEM), or "".
static func known(host: String) -> String:
	var file := ConfigFile.new()
	if file.load(known_path) != OK:
		return ""
	return str(file.get_value("servers", host, ""))


## Remembers `pem` as the certificate of `host` from now on.
static func remember(host: String, pem: String) -> void:
	if host == "" or pem == "" or is_official(host):
		return
	var file := ConfigFile.new()
	file.load(known_path)
	if str(file.get_value("servers", host, "")) == pem:
		return
	file.set_value("servers", host, pem)
	file.save(known_path)


## Forgets the certificate of `host`.
static func forget(host: String) -> void:
	var file := ConfigFile.new()
	if file.load(known_path) != OK or not file.has_section_key("servers", host):
		return
	file.erase_section_key("servers", host)
	file.save(known_path)


## A short fingerprint of a certificate for people to compare: the first 16
## hex digits of its SHA-256, in groups of four.
static func fingerprint(pem: String) -> String:
	var hex := _cert_id(pem)
	if hex == "":
		return "?"
	var groups: PackedStringArray = []
	for i in 4:
		groups.append(hex.substr(i * 4, 4).to_upper())
	return " ".join(groups)


## The SHA-256 of a certificate (hex), or "" if `pem` is not one.
static func _cert_id(pem: String) -> String:
	var cert := X509Certificate.new()
	if pem == "" or cert.load_from_string(pem) != OK:
		return ""
	var der := Marshalls.base64_to_raw("".join(Array(pem.split("\n")).filter(
			func(line: String) -> bool: return line != "" and not line.begins_with("-----"))))
	return _sha256(der) if not der.is_empty() else ""


static func _sha256(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()
