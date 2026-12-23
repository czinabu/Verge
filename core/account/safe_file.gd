extends RefCounted
## Server saves that never leave half a file, and rolling backups of them.
##
## `write` puts the text beside the real file and swaps it in, so a crash
## mid-write leaves the old file whole. If the swap itself was cut short, the
## new text is still in the ".tmp" beside it, and `read` and `exists` find it
## there. `StashService`, `SocialService` and `ClanService` all save this way.
##
## `backup` copies a whole save folder into a dated folder of its own and
## keeps only the newest few, so a bad save or a bug that empties a stash can
## be undone by hand (docs/hosting.md, "Backups").
##
## Load with `const SafeFile := preload("res://core/account/safe_file.gd")`.

const TEMP := ".tmp"


## Saves `text` at `path` whole or not at all. Returns false (with a warning)
## if it could not be written. `private` is for a key: only the user this
## program runs as may read the file (nothing changes on Windows, where the
## user's own folder is already theirs alone).
static func write(path: String, text: String, private := false) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + TEMP
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("SafeFile: could not write %s" % temp)
		return false
	if private:
		keep_private(temp)
	file.store_string(text)
	file.close()
	# A rename over the old file replaces it in one step. Only where that is
	# refused is the old file removed first; `read` still finds the ".tmp".
	if DirAccess.rename_absolute(temp, path) == OK:
		return true
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(temp, path) == OK


## Lets only the user this program runs as read and write the file at `path`.
static func keep_private(path: String) -> void:
	FileAccess.set_unix_permissions(path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)


## True if `path` was saved, even if its last swap was cut short.
static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + TEMP)


## The saved text at `path`, or "" if there is none. A file left only as its
## ".tmp" (the swap was cut short) is read from there.
static func read(path: String) -> String:
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path)
	if FileAccess.file_exists(path + TEMP):
		return FileAccess.get_file_as_string(path + TEMP)
	return ""


## The saved JSON at `path`, or null if there is none or it does not parse.
## A whole file that does not parse falls back to a ".tmp" that does.
static func read_json(path: String) -> Variant:
	var data: Variant = JSON.parse_string(read(path)) if exists(path) else null
	if data == null and FileAccess.file_exists(path) and FileAccess.file_exists(path + TEMP):
		data = JSON.parse_string(FileAccess.get_file_as_string(path + TEMP))
	return data


## Copies every file under `dir` (its subfolders too) into a new folder
## under `into`, named by the time, and deletes all but the newest `keep`
## backups there. Files and folders whose name fits one of `skip` (a name,
## or a pattern with `*`) are left out. Returns the
## new folder, or "" if there was nothing to copy (unless `allow_empty`).
static func backup(dir: String, into: String, keep: int, skip := PackedStringArray(), allow_empty := false) -> String:
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "").replace("-", "").replace("T", "-")
	var target := into.path_join(stamp)
	var n := 1
	while DirAccess.dir_exists_absolute(target):
		n += 1
		target = into.path_join("%s-%d" % [stamp, n])
	if _copy_tree(dir, target, skip) == 0 and not allow_empty:
		DirAccess.remove_absolute(target)
		return ""
	prune(into, keep)
	return target


## Copies the backup folder `made` into `into` under the same name and
## deletes all but the newest `keep` there: a second home for backups, on
## another disk or a folder that is synced off the machine. Returns false if
## nothing could be copied.
static func copy_backup(made: String, into: String, keep: int) -> bool:
	if made == "" or into == "" or not DirAccess.dir_exists_absolute(made):
		return false
	if _copy_tree(made, into.path_join(made.trim_suffix("/").get_file())) == 0:
		return false
	prune(into, keep)
	return true


## The backups under `into`, oldest first.
static func backups_in(into: String) -> PackedStringArray:
	var dirs := DirAccess.get_directories_at(into) if DirAccess.dir_exists_absolute(into) else PackedStringArray()
	dirs.sort()
	return dirs


## Deletes all but the newest `keep` backups under `into`.
static func prune(into: String, keep: int) -> void:
	var dirs := backups_in(into)
	for i in maxi(0, dirs.size() - maxi(keep, 1)):
		_remove_tree(into.path_join(dirs[i]))


static func _copy_tree(from: String, to: String, skip := PackedStringArray()) -> int:
	var copied := 0
	DirAccess.make_dir_recursive_absolute(to)
	for file in DirAccess.get_files_at(from):
		if _skipped(file, skip):
			continue
		if file.ends_with(TEMP) and FileAccess.file_exists(from.path_join(file.trim_suffix(TEMP))):
			continue
		if DirAccess.copy_absolute(from.path_join(file), to.path_join(file)) == OK:
			copied += 1
	for sub in DirAccess.get_directories_at(from):
		if _skipped(sub, skip):
			continue
		copied += _copy_tree(from.path_join(sub), to.path_join(sub), skip)
	return copied


static func _skipped(name: String, skip: PackedStringArray) -> bool:
	for pattern in skip:
		if name.match(pattern):
			return true
	return false


static func _remove_tree(dir: String) -> void:
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)
