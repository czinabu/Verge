extends RefCounted
## Test runs and the player's data: the suite and the benchmarks work in a
## user folder of their own (`Boot`), and switching saves never trades a
## sign-in key for an empty one (`Profile.use_save`).

const Boot := preload("res://core/boot.gd")


static func run(t: Node) -> void:
	t.check(OS.get_user_data_dir().get_file() == Boot.TEST_FOLDER, "a test run has a user folder of its own")
	t.check(Boot.test_scene(["res://tests/frame_bench.tscn"]) != ""
			and Boot.test_scene(["tests\\battle_bench.tscn"]) != ""
			and Boot.test_scene(["--path", ".", "res://tests/visual_check.tscn"]) != "",
			"benchmarks and renders count as test runs")
	t.check(Boot.test_scene(["--path", "."]) == "" and Boot.test_scene(["res://scenes/main.tscn"]) == "",
			"the game itself does not")

	var first := "user://test_who_first.json"
	var second := "user://test_who_second.json"
	var before: Dictionary = Profile.to_dict()
	var path: String = Profile.save_path
	var key := "ab".repeat(32)
	Profile.persist = true
	Profile.save_path = second
	Profile.reset()
	Profile.identity_key = key
	Profile.sign_in_was = {"local": "old"}
	Profile.save()
	Profile.save_path = first
	Profile.identity_key = ""
	Profile.online_secret = ""
	Profile.sign_in_was = {}
	Profile.use_save(second)
	t.check(Profile.identity_key == key and Profile.sign_in_was == {"local": "old"},
			"a save that never signed in leaves the other one's sign-in")
	Profile.use_save(first)
	t.check(Profile.identity_key == key, "a sign-in still comes along to a save without one")
	Profile.persist = false
	Profile.save_path = path
	Profile.load_dict(before)
	for file: String in [first, second]:
		for suffix: String in ["", ".bak"]:
			DirAccess.remove_absolute(file + suffix)
