extends RefCounted
## Ashfront's thick air (Caleb's picks, "Big lit explosions" and "Thick air
## around you"): the big guns' shells land only out where nobody can go,
## each lighting the haze for a moment and leaving a column that is cleared
## in time, more of them as the war heats up and none on a machine that
## keeps no far war; and the ash flakes and sparks kept at the camera.
## The test runner finds this file by itself.

const AshfrontMap := preload("res://worlds/ashfront/map.gd")
const Barrage := preload("res://worlds/ashfront/barrage.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	print("Ashfront's barrage and thick air")
	var map := Node3D.new()
	t.add_child(map)
	var barrage: Node3D = Barrage.new()
	barrage.shelves = AshfrontMap.SHELVES
	barrage.flats = AshfrontMap.shelf_flats()
	barrage.ground_at = func(_x: float, _z: float) -> float: return 50.0
	map.add_child(barrage)
	barrage.set_process(false)
	# Every spot is past the edge walls and the rim fort, never on the field.
	var nearest := INF
	for i in 400:
		var at: Vector3 = barrage.call("_spot")
		nearest = minf(nearest, maxf(absf(at.x), absf(at.z)))
	t.check(nearest > AshfrontMap.FIELD + 50.0 and nearest > 317.0,
			"shells land only past the rim (nearest %.0f m out on an axis)" % nearest)
	# A shell lights up, then goes dark; its column hangs, then is cleared.
	barrage.call("land", Vector3(-400, 50, 120))
	t.check(int(barrage.call("lit")) == 1 and int(barrage.call("clouds")) == 1, "a shell lights a blast and leaves a column")
	for i in 120:
		barrage.call("_step", 1.0 / 60.0)
	t.check(int(barrage.call("lit")) == 0, "the flash, its light and the glow in the haze die within two seconds")
	for i in Barrage.CLOUDS + 4:
		barrage.call("land", Vector3(-400, 50, 120 + i))
	t.check(int(barrage.call("clouds")) == Barrage.CLOUDS and int(barrage.call("lit")) <= Barrage.LIGHTS,
			"at most %d columns and %d lights at once" % [Barrage.CLOUDS, Barrage.LIGHTS])
	for i in int(float(barrage.get("smoke_life")) * 10.0) + 10:
		barrage.call("_step", 0.1)
	t.check(int(barrage.call("clouds")) == 0, "the columns are cleared once they have hung their time")
	# More with the war, fewer where less of the far war is kept. On Full
	# and in clear air, whatever groups before left set.
	var kept := GameSettings.war_scenery
	var cover := Look.weather_cover
	GameSettings.war_scenery = 0
	Look.weather_cover = 0.0
	map.set_meta("war_intensity", 0.0)
	var quiet: float = barrage.call("shells_per_second")
	map.set_meta("war_intensity", 1.0)
	var all_out: float = barrage.call("shells_per_second")
	t.check(quiet > 0.0 and all_out > quiet * 4.0, "more shells in all-out war (%.2f/s) than quiet (%.2f/s)" % [all_out, quiet])
	GameSettings.war_scenery = GameSettings.WAR_SCENERY.size() - 1
	var least := GameSettings.war_share()
	t.check(is_equal_approx(float(barrage.call("shells_per_second")), all_out * least),
			"the far war's share thins the shells too")
	GameSettings.war_scenery = kept
	Look.weather_cover = cover
	map.free()
	# The thick air at the camera: ash flakes and sparks, packed close.
	var was := Look.enabled
	Look.enabled = true
	var holder := Node3D.new()
	t.add_child(holder)
	for pair: Array in [["flakes", 0.1], ["sparks", 0.02]]:
		var kind: String = pair[0]
		Look.weather(holder, kind, AshfrontMap.NEAR_AIR.x, AshfrontMap.NEAR_AIR.y)
		var near := holder.get_node_or_null("Weather") as GPUParticles3D
		var box := AshfrontMap.NEAR_AIR.x * 2.0
		var per_m3 := float(near.amount) / (box * box * AshfrontMap.NEAR_AIR.y) if near != null else 0.0
		t.check(near != null and per_m3 > float(pair[1]), "%s fill the air at the camera (%.2f a cubic metre)" % [kind, per_m3])
		if kind == "flakes" and near != null:
			var flake := (near.draw_pass_1 as QuadMesh).material as StandardMaterial3D
			t.check(flake.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED
					and flake.distance_fade_min_distance > 0.5 and flake.distance_fade_max_distance > flake.distance_fade_min_distance,
					"a flake fades out before it reaches the lens, so none blots out the view")
		if near != null:
			near.free()
	holder.free()
	Look.enabled = was
