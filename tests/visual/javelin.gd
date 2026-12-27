extends RefCounted
## `--javelin-only`, a mode `visual_check.gd` finds by itself: the Javelin
## (`bike_javelin`) on the Test Range. `-- <output_dir> --javelin-only` saves,
## to `<output_dir>/javelin/`, what `--comet-only` does for the Comet. Run it
## with `--fixed-fps 60`.

const Comet := preload("res://tests/visual/comet.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	args = args.duplicate()
	args.append_array(["--ride", "bike_javelin", "--dir", "javelin"])
	await Comet.shoot(v, out_dir, args)
