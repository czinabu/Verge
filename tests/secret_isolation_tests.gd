extends RefCounted
## Sign-in secrets stay on the account service (docs/systems/online.md,
## "Where secrets may be"): a player signs in, moves and recovers through a
## game server's link while the service stops and starts, and then every file
## either program wrote, every backup, every kept answer, every account
## snapshot and every line logged is searched for what was used. Then the
## names backups leave out, who may read a key file, and what a bug or crash
## report blanks.
##
## Real sockets, in real time, like a `NetSession` group.
## `-- --groups secret_isolation` runs just these.

const Accounts := preload("res://core/account/stash_service.gd")
const AccountService := preload("res://core/account/account_service.gd")
const AccountLink := preload("res://core/account/account_link.gd")
const SafeFile := preload("res://core/account/safe_file.gd")
const ServerTrust := preload("res://core/net/server_trust.gd")
const BugReportScript := preload("res://core/report/bug_report.gd")
const CrashReportScript := preload("res://core/report/crash_report.gd")
const PORT := 25495
const OWNER_ONLY := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER


## Keeps every line and error logged, from any thread.
class Lines extends Logger:
	var text := ""
	var _lock := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		_add(code + " " + rationale)

	func _log_message(message: String, _error: bool) -> void:
		_add(message)

	func _add(line: String) -> void:
		_lock.lock()
		text += line + "\n"
		_lock.unlock()


static func run(t: Node) -> void:
	print("Secret isolation: secrets stay on the account service, out of files, logs, snapshots and backups")
	var root := "user://test_secrets_%d" % Time.get_ticks_usec()
	await _nothing_written(t, root)
	_calls(t)
	_backup_leftovers(t, root)
	_private_files(t, root)
	_reports(t)
	t._wipe_dir(root)


static func _nothing_written(t: Node, root: String) -> void:
	var log_lines := Lines.new()
	OS.add_logger(log_lines)
	var dir := root.path_join("service")
	var service := _service(t, dir)
	var key := service.key
	var link := AccountLink.new()
	link.url = "ws://127.0.0.1:%d" % PORT
	link.key = key
	link.server_id = "world-a"
	link.save_dir = root.path_join("world")
	link.retry_every = 0.2
	t.add_child(link)
	await _until(t, link.is_up)

	# Every way of signing in, right and wrong, and a recovery code.
	var old := Accounts.new_secret()
	var mine := Accounts.new_secret()
	var next := Accounts.new_secret()
	var wrong := Accounts.new_secret()
	var first: Dictionary = await link.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": old})
	var ada := str(first.get("account_id", ""))
	var moved: Dictionary = await link.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": mine, "was": old})
	var refused: Dictionary = await link.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": wrong})
	var by_token: Dictionary = await link.sign_in_with({"method": "token", "token": moved.get("token", "")})
	var made: Dictionary = await link.make_recovery_code(ada)
	var recovered: Dictionary = await link.sign_in_with({"method": "recovery", "name": "Ada Vane",
			"code": made.get("code", ""), "secret": next})
	var unused: Dictionary = await link.make_recovery_code(ada)
	t.check(moved.get("ok", false) and not refused.get("ok", true) and by_token.get("ok", false)
			and recovered.get("ok", false) and unused.get("ok", false),
			"a player signs in, moves, is refused, travels and recovers through a game server")
	var secrets := {"service key": key, "first secret": old, "secret": mine, "new secret": next, "wrong secret": wrong,
			"first token": str(first.get("token", "")), "token": str(moved.get("token", "")),
			"recovered token": str(recovered.get("token", "")),
			"used code": str(made.get("code", "")), "code": str(unused.get("code", ""))}
	t.check(secrets.values().all(func(secret: String) -> bool: return secret.length() >= 16), "each with a secret to look for")

	# An answered change leaves a receipt; one asked while the service is away
	# is kept in the game server's file, and so might be a sign-in.
	await link.equip(ada, "primary", "")
	link.record_arena(ada, true)
	await _until(t, func() -> bool: return link.queued() == 0)
	service.stop()
	service.queue_free()
	await _until(t, func() -> bool: return not link.is_up())
	link.record_arena(ada, false)
	var away: Dictionary = await link.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": next})
	# The link writes it on a drawn frame, and after a long one several physics
	# frames pass before the next, so counting those can look too early.
	await _until(t, func() -> bool: return FileAccess.file_exists(link._kept_path()))
	t.check(away.get("unanswered", false) and FileAccess.file_exists(link._kept_path()),
			"with the service away a sign-in is not taken, and a result is kept in a file")
	var kept := str(Marshalls.base64_to_variant(SafeFile.read(link._kept_path())))
	t.check(kept.contains("record_arena") and _found(kept, secrets).is_empty(),
			"the kept file holds the result and no secret%s" % _found(kept, secrets))

	service = _service(t, dir)
	await _until(t, func() -> bool: return link.is_up() and link.queued() == 0)
	service.stash.backup_every = 3600.0
	var backup := service.stash.backup_if_due()
	t.check(backup != "" and FileAccess.file_exists(backup.path_join("accounts.sqlite")), "the service backs up")
	var receipts := ""
	var store: RefCounted = service.stash.store()
	store._exec("SELECT answer FROM receipts")
	var rows: Array = store._db.get("query_result")
	for row: Dictionary in rows:
		receipts += str(Marshalls.base64_to_variant(str(row.answer))) + "\n"
	t.check(not rows.is_empty() and _found(receipts, secrets).is_empty(),
			"the answers the service keeps hold none%s" % _found(receipts, secrets))
	var seen := str(link.snapshot(ada)) + str(service.stash.snapshot(ada)) + str(link._mirror) + str(link._phones)
	var hashes := {"hash": str(service.stash.load_account(ada).secret_hash), "salt": str(service.stash.load_account(ada).salt),
			"code hash": str(service.stash.load_account(ada).recovery_hash)}
	t.check(seen.contains("Ada Vane") and _found(seen, secrets).is_empty() and _found(seen, hashes).is_empty(),
			"what a game server holds of an account has no secret, nor the hash of one")
	link.queue_free()
	service.stop()
	service.queue_free()
	await t.frames(2)
	OS.remove_logger(log_lines)

	var on_disk: Array[String] = []
	var files := 0
	for folder: String in [dir, dir + "_backups", root.path_join("world")]:
		for path in _files(folder):
			files += 1
			var hex := FileAccess.get_file_as_bytes(path).hex_encode()
			for what: String in secrets:
				if what == "service key" and path == dir.path_join(AccountService.KEY_FILE):
					continue  # the one place it is kept
				if hex.contains(str(secrets[what]).to_utf8_buffer().hex_encode()) \
						or hex.contains(str(secrets[what]).replace("-", "").to_utf8_buffer().hex_encode()):
					on_disk.append("%s in %s" % [what, path])
	t.check(files >= 3 and on_disk.is_empty(), "no file or backup of either program holds one (%d files) %s" % [files, on_disk])
	t.check(log_lines.text.contains("AccountService:") and _found(log_lines.text, secrets).is_empty(),
			"nor does anything they logged%s" % _found(log_lines.text, secrets))


## Kept answers go in the database and its backups, so a call that is given
## or answers a secret is never one whose answer is kept.
static func _calls(t: Node) -> void:
	t.check("sign_in" not in AccountService.HELD and "recovery_code" not in AccountService.HELD,
			"the service never keeps the answer to a sign-in or a recovery code")


static func _backup_leftovers(t: Node, root: String) -> void:
	var dir := root.path_join("leftovers")
	var stash := Accounts.new()
	stash.save_dir = dir
	stash.backup_skip = ["my.key", "my.key.*"]
	stash.sign_in("Tova", Accounts.new_secret())
	var private := ["service_key", "service_key.tmp", "my.key", "my.key.tmp", "server_identity/server.key",
			"server_identity.new-12-34/server.key", "servers/server_identity/server.key",
			"servers/server_identity.new-5-6/server.key", "tova.json.imported", "tova.json.1700000000.imported"]
	for file: String in private + ["news.json", "servers/clans.json"]:
		SafeFile.write(dir.path_join(file), "x")
	DirAccess.rename_absolute(dir.path_join("service_key"), dir.path_join("service_key.tmp"))
	var made := stash.backup_if_due()
	var copied := _files(made).map(func(path: String) -> String: return path.trim_prefix(made + "/"))
	copied.sort()
	t.check(copied == ["accounts.sqlite", "news.json", "servers/clans.json"],
			"a backup leaves out every key, what a crash left of one, and old account files already imported %s" % [copied])
	stash.close()
	t._wipe_dir(dir + "_backups")


static func _private_files(t: Node, root: String) -> void:
	if OS.get_name() == "Windows":
		return  # no such permissions there
	var key_file := root.path_join("keys/service_key")
	var key := AccountService.load_key(key_file, true)
	t.check(key != "" and AccountService.load_key(key_file) == key
			and FileAccess.get_unix_permissions(key_file) == OWNER_ONLY,
			"only the service's own user may read the service key it makes")
	var identity := root.path_join("keys/server_identity")
	ServerTrust.identity(identity)
	t.check(FileAccess.get_unix_permissions(identity.path_join(ServerTrust.KEY_FILE)) == OWNER_ONLY
			and not ServerTrust._load_identity(identity).is_empty(),
			"nor the private key of a server's certificate, which still loads")


static func _reports(t: Node) -> void:
	var secret := Accounts.new_secret()
	var stash := Accounts.new()
	stash.persist = false
	var signed := stash.sign_in_with({"method": "secret", "name": "Rae", "secret": secret})
	var code := str(stash.make_recovery_code(signed.account_id).code)
	var text := "secret=%s token_%s code %s at res://core/main.gd:300, build 412, 2026-12-23 20:26:23" % [secret, signed.token, code]
	for blanked: String in [BugReportScript.blank_secrets(text), CrashReportScript.scrub(text),
			str(BugReportScript.compose(text, {}).text)]:
		t.check(not blanked.contains(secret) and not blanked.contains(str(signed.token)) and not blanked.contains(code)
				and blanked.contains("res://core/main.gd:300, build 412, 2026-12-23 20:26:23"),
				"a report blanks a secret, a token and a recovery code and leaves the rest")
	t.check(BugReportScript.blank_secrets("abcd-efgh-jkm2-npqr") == "<code>"
			and BugReportScript.blank_secrets("when-they-were-gone") == "when-they-were-gone",
			"a code typed in lower case too, but not four short words")
	var path := "user://test_secret_log.log"
	SafeFile.write(path, "a line\n%s\nthe end\n" % secret)
	var sent: String = BugReportScript._clean_tail(path).get_string_from_utf8()
	t.check(sent == "a line\n<secret>\nthe end\n", "and so does the log that goes with it")
	SafeFile.write(path, "é".repeat(20))
	t.check(BugReportScript.tail(path, 9).get_string_from_utf8() == "é".repeat(4), "a log is never cut inside a letter")
	DirAccess.remove_absolute(path)


# --- Helpers -------------------------------------------------------------------

static func _service(t: Node, dir: String) -> AccountService:
	var service := AccountService.new()
	service.stash.save_dir = dir
	service.stash.backup_every = 0.0
	t.add_child(service)
	t.check(service.start(PORT) == OK, "the account service starts")
	return service


static func _until(t: Node, condition: Callable, seconds := 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline and not condition.call():
		OS.delay_msec(2)
		await t.frames(1)
	return condition.call()


## The names of the `secrets` that are in `text`.
static func _found(text: String, secrets: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for what: String in secrets:
		if text.contains(str(secrets[what])):
			found.append(what)
	return found


static func _files(dir: String) -> Array:
	var out := []
	for file in DirAccess.get_files_at(dir):
		out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(sub)))
	return out
