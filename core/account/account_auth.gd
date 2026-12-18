extends RefCounted
## Server side: who a player is. Checks a sign-in (the secret the game keeps
## for this server, a token an earlier sign-in handed out, or a recovery
## code), hands out and checks tokens, and makes recovery codes. Everything
## past the account id it ends in (the stash, loadout, mastery) is
## `StashService`'s, which holds one of these and offers its calls
## (`StashService.sign_in_with`, `sign_in`, `verify`, `recover`,
## `make_recovery_code`), so nothing outside the two ever asks which one
## answers.
##
## Load with `const AccountAuth := preload("res://core/account/account_auth.gd")`
## (no `class_name`, so it works before Godot rescans the project).
##
## What it keeps of an account is its `salt`, `secret_hash` and
## `recovery_hash` (only hashes, never a secret or a code). The account
## records themselves are the stash's: this asks it for them and to save
## them (`load_account`, `_save`, `_is_saved`), to make a new one
## (`_new_account`) and, once a sign-in is good, to do what signing in does
## to the account (`_signed_in`: gear crates, the host's profile, dev mode).
## Tokens are kept in memory only: a token that is gone just means signing
## in with the secret again.
##
## Every call that can fail returns a Dictionary with "ok" (bool) and, when
## false, "error" (a short reason a client can show).

const MIN_NAME := 3
const MAX_NAME := 20
const MIN_SECRET := 16
## How long a sign-in token is good for, in seconds (see `sign_in_with`).
const TOKEN_LIFE := 12.0 * 3600.0
## Recovery codes (`make_recovery_code`): letters and digits that cannot be
## mistaken for each other (no 0/O, 1/I/L), 16 of them in groups of 4. 32
## letters make 80 random bits, far past guessing.
const RECOVERY_LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const RECOVERY_LENGTH := 16

## Whether an account still kept under the one secret older games showed
## every server moves to the secret a game now keeps for this server alone,
## when the game shows both (`sign_in`, "was"). Anyone the old secret was
## ever shown to can make that move first, so a server whose accounts
## matter turns this off (`--no-old-secrets`) once its players have signed
## in with the new game; an account left behind moves with a recovery code.
var takes_old_secrets := true

## The `StashService` whose accounts these are. Weak, since it holds this.
var _stash: WeakRef
## Sign-in tokens: the hash of each token -> {"account", "until" (unix time)},
## and each account's current one.
var _tokens := {}
var _token_of := {}


func _init(stash: RefCounted) -> void:
	_stash = weakref(stash)


# --- Names and secrets ---------------------------------------------------------

## A fresh random secret to `sign_in` with (tests and benches; a game makes
## one for each server from a key it keeps, `Profile.secret_for`). Whoever
## holds it owns the account, so never log it.
static func new_secret() -> String:
	return Crypto.new().generate_random_bytes(24).hex_encode()


## Turns a shown name into an account id: lower case letters, digits, _ and -.
## Returns "" if the name is not usable.
static func id_for_name(shown_name: String) -> String:
	var id := ""
	for c in shown_name.strip_edges().to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-":
			id += c
		elif c == " ":
			id += "_"
	if id.length() < MIN_NAME or id.length() > MAX_NAME:
		return ""
	return id


## A new salt for an account's hashes.
static func new_salt() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


static func hash_secret(salt: String, secret: String) -> String:
	return (salt + ":" + secret).sha256_text()


# --- Signing in ----------------------------------------------------------------

## Signing in, however the player proves who they are. `credentials` names a
## "method":
##   "secret"  {"name", "secret", "was", "host"}: the name and the secret
##             the game keeps for this server (`sign_in`). The account is
##             made the first time a name is seen. "was" is optional: the
##             secret an account from before each server had its own is
##             kept under. So is "host": the pass of the player hosting
##             this server on their own computer (`StashService.host_profile`).
##   "token"   {"token"}: a token an earlier sign-in handed out (below).
##   "recovery" {"name", "code", "secret"}: the account's recovery code, from
##             a computer whose game holds another secret (`recover`). The
##             account takes on that secret, so the old computer's stops
##             working, and the code is used up.
## A new way to sign in (a store login such as Steam, checked with the
## store's web service) is a new method here that ends in an account id, and
## nothing past this call changes: everything else is keyed by that id.
##
## Returns {"ok", "account_id", "created"} and, after a "secret" sign-in,
## "token": a random string good for `TOKEN_LIFE` that stands for this
## sign-in. The game keeps it and shows it to the next server it travels to
## instead of its secret; that server asks `verify`. An account has one
## token at a time: signing in with the secret again replaces it. A refused
## token answers {"ok": false, "error", "expired": true}: sign in with the
## secret.
func sign_in_with(credentials: Dictionary) -> Dictionary:
	match str(credentials.get("method", "secret")):
		"secret":
			var result := sign_in(str(credentials.get("name", "")).left(64), str(credentials.get("secret", "")).left(256),
					str(credentials.get("was", "")).left(256), str(credentials.get("host", "")).left(256))
			if result.ok:
				result["token"] = _issue_token(result.account_id)
			return result
		"token":
			return verify(str(credentials.get("token", "")).left(256))
		"recovery":
			var recovered := recover(str(credentials.get("name", "")).left(64), str(credentials.get("code", "")).left(64),
					str(credentials.get("secret", "")).left(256))
			if recovered.ok:
				recovered["token"] = _issue_token(recovered.account_id)
			return recovered
	return _fail("This server does not know that way of signing in.")


## Whose sign-in `token` stands for: {"ok", "account_id", "created": false},
## or a refusal with "expired" set.
func verify(token: String) -> Dictionary:
	var entry: Variant = _tokens.get(token.sha256_text())
	if token == "" or entry == null or float(entry.until) < Time.get_unix_time_from_system() \
			or _stash.get_ref().load_account(str(entry.account)) == null:
		var refused := _fail("Sign in again.")
		refused["expired"] = true
		return refused
	return {"ok": true, "account_id": str(entry.account), "created": false}


func _issue_token(account_id: String) -> String:
	_tokens.erase(_token_of.get(account_id, ""))
	var now := Time.get_unix_time_from_system()
	for hash: String in _tokens.keys():
		if float(_tokens[hash].until) < now:
			_token_of.erase(_tokens[hash].account)
			_tokens.erase(hash)
	var token := Crypto.new().generate_random_bytes(32).hex_encode()
	_tokens[token.sha256_text()] = {"account": account_id, "until": now + TOKEN_LIFE}
	_token_of[account_id] = token.sha256_text()
	return token


## Drops the account's token, if it has one (its secret changed).
func _drop_token(account_id: String) -> void:
	_tokens.erase(_token_of.get(account_id, ""))
	_token_of.erase(account_id)


## Signs in, creating the account (with the starter crates) the first time a
## name is seen. Returns {"ok", "account_id", "created"} or {"ok": false, "error"}.
##
## `was` is another secret the account may be kept under: the one secret
## older games showed every server they joined, or the one this game kept
## for the server before its certificate changed. An account that knows
## `was` and not `secret` takes on `secret` (and `was` stops working, with
## any token), so each account moves the first time its player signs in
## with a game that keeps a secret per server (`takes_old_secrets`).
## `host_pass` is the host's own game saying so (`StashService.host_profile`).
func sign_in(shown_name: String, secret: String, was := "", host_pass := "") -> Dictionary:
	var id := id_for_name(shown_name)
	if id == "":
		return _fail("Names are %d to %d letters, digits, _ or -." % [MIN_NAME, MAX_NAME])
	if secret.length() < MIN_SECRET:
		return _fail("Bad sign-in secret.")
	var stash: RefCounted = _stash.get_ref()
	var account: RefCounted = stash.load_account(id)
	if account != null:
		if hash_secret(account.salt, secret) != account.secret_hash:
			if not takes_old_secrets or was.length() < MIN_SECRET or was == secret \
					or hash_secret(account.salt, was) != account.secret_hash:
				return _fail("That name belongs to someone else.")
			account.secret_hash = hash_secret(account.salt, secret)
			_drop_token(id)
			stash._save(account)
		stash._signed_in(account, host_pass)
		return {"ok": true, "account_id": id, "created": false}
	if stash._is_saved(id):
		# The account is saved but could not be read: never start a new account
		# over it. The host can put one back from a backup.
		return _fail("This account could not be loaded. Ask the server's host to restore it from a backup.")
	var salt := new_salt()
	account = stash._new_account(id, shown_name.strip_edges().left(MAX_NAME), salt, hash_secret(salt, secret))
	stash._signed_in(account, host_pass)
	return {"ok": true, "account_id": id, "created": true}


# --- Recovery codes ------------------------------------------------------------

## A new recovery code for the account (DESIGN.md section 14, "Sign-in"):
## {"ok", "code"}, the code written "ABCD-EFGH-JKMN-PQRS". Only its hash is
## kept, so this is the one time it is shown; a new one replaces the last.
## Whoever holds it and the account's name can move the account to another
## computer (`recover`).
func make_recovery_code(account_id: String) -> Dictionary:
	var stash: RefCounted = _stash.get_ref()
	var account: RefCounted = stash.load_account(account_id)
	if account == null:
		return _fail("No such account.")
	var bytes := Crypto.new().generate_random_bytes(RECOVERY_LENGTH)
	var code := ""
	for i in RECOVERY_LENGTH:
		# 256 is a multiple of the 32 letters, so each is as likely as the next.
		code += RECOVERY_LETTERS[bytes[i] % RECOVERY_LETTERS.length()]
	account.recovery_hash = hash_secret(account.salt, code)
	stash._save(account)
	return {"ok": true, "code": format_recovery_code(code)}


## The letters of a recovery code as a player may type them: upper case,
## with anything that is not one of `RECOVERY_LETTERS` (spaces, dashes)
## left out.
static func clean_recovery_code(code: String) -> String:
	var clean := ""
	for c in code.to_upper():
		if c in RECOVERY_LETTERS:
			clean += c
	return clean


## A code's letters in groups of four, for reading off and writing down.
static func format_recovery_code(code: String) -> String:
	var groups: Array[String] = []
	for i in range(0, code.length(), 4):
		groups.append(code.substr(i, 4))
	return "-".join(groups)


## Moves the account named `shown_name` to a computer whose game holds
## `secret`, if `code` is its recovery code: the account takes on that
## secret (the old one stops working), any sign-in token is dropped and the
## code is used up. Returns what `sign_in` does.
func recover(shown_name: String, code: String, secret: String) -> Dictionary:
	var id := id_for_name(shown_name)
	if id == "":
		return _fail("Names are %d to %d letters, digits, _ or -." % [MIN_NAME, MAX_NAME])
	if secret.length() < MIN_SECRET:
		return _fail("Bad sign-in secret.")
	var stash: RefCounted = _stash.get_ref()
	var account: RefCounted = stash.load_account(id)
	var clean := clean_recovery_code(code)
	if account == null or account.recovery_hash == "" or clean.length() != RECOVERY_LENGTH \
			or hash_secret(account.salt, clean) != account.recovery_hash:
		return _fail("That name and recovery code do not match an account here.")
	account.secret_hash = hash_secret(account.salt, secret)
	account.recovery_hash = ""
	_drop_token(id)
	stash._save(account)
	stash._signed_in(account, "")
	return {"ok": true, "account_id": id, "created": false, "recovered": true}


static func _fail(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
