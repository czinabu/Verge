extends Node
## Autoload `Sfx`: placeholder sounds synthesized in code, so the game has audio
## feedback before any real sound assets exist. Does nothing on a headless
## server. A recorded sound in `RECORDED_DIR` replaces its synthesized one
## when the file is there (`recorded`); without it the synth plays.

const RATE := 22050
const GameSettings := preload("res://core/settings/game_settings.gd")

## How close a round must pass the listener to be heard going by, and how
## far from its shooter it must be (your own shots never whizz).
const PASS_RADIUS := 2.5
const PASS_CLEAR := 4.0

## Recorded sounds (Sonniss GDC bundle clips, see `assets/LICENSES.md`).
## They are kept out of the public repository, so each one is optional: a
## checkout without the files keeps the synthesized voice. Several takes of
## one sound are played in turn at random.
const RECORDED_DIR := "res://assets/sounds/"
const RECORDED := {
	"wind": ["wind_storm"],
	"war_rumble": ["war_rumble"],
	"far_boom": ["far_boom_1", "far_boom_2", "far_boom_3"],
}
const RECORDED_LOOPS := ["wind", "war_rumble"]

var _streams := {}
var _enabled := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_enabled = DisplayServer.get_name() != "headless"
	if not _enabled:
		return
	_rng.seed = 99
	_streams["shot"] = _noise_burst(0.16, 30.0, 0.9, 110.0)
	# Each kind of gun has a voice of its own (the item's `shot_sound`), so a
	# fight can be read by ear: a sharp pistol crack, a fast light SMG, a
	# deep shotgun boom, a long marksman report and the hand cannon's thump.
	_streams["shot_pistol"] = _noise_burst(0.12, 38.0, 0.85, 165.0)
	_streams["shot_smg"] = _noise_burst(0.09, 52.0, 0.85, 195.0)
	_streams["shot_shotgun"] = _noise_burst(0.34, 11.0, 0.95, 68.0)
	_streams["shot_dmr"] = _noise_burst(0.32, 13.0, 0.9, 82.0)
	_streams["shot_cannon"] = _noise_burst(0.28, 15.0, 0.8, 58.0)
	# A round that passes close by: a short hiss that bends down as it goes.
	_streams["whizz"] = _whizz(0.16)
	# A round striking the world near you, and the hit marker's own voices:
	# a bright ping for a head, a dull tick for plates soaking it, and a
	# glassy crack when the plates give out.
	# A soldier calling out a target: a short rising radio chirp.
	_streams["alert"] = _tones([740.0, 1110.0, 1480.0], 0.22, 9.0, 0.35)
	_streams["impact"] = _noise_burst(0.05, 70.0, 0.95, 420.0)
	_streams["headshot"] = _tones([2250.0, 3380.0], 0.13, 24.0, 0.4)
	_streams["armor_hit"] = _tones([1050.0, 1580.0], 0.06, 55.0, 0.3)
	_streams["armor_break"] = _tones([2900.0, 3720.0, 4610.0], 0.32, 10.0, 0.42)
	# A pull on a gun with nothing left is a thin dry click.
	_streams["dry_fire"] = _tones([3200.0], 0.03, 90.0, 0.25)
	_streams["slam"] = _noise_burst(0.4, 9.0, 0.9, 55.0)
	_streams["block"] = _noise_burst(0.1, 40.0, 0.5, 220.0)
	_streams["hurt"] = _noise_burst(0.14, 22.0, 0.25, 85.0)
	_streams["swing"] = _whoosh(0.2)
	_streams["dash"] = _whoosh(0.28)
	# Someone else's blow coming (`Actor.telegraph`), told apart by shape
	# alone: a light is one short high ring, a heavy a hum rising until it
	# lands, and a blow no guard stops two low knocks.
	_streams["tell_light"] = _bell([2350.0], 0.14, 0.5)
	_streams["tell_heavy"] = _swell(150.0, 520.0, 0.45, 0.5)
	_streams["tell_unblockable"] = _knocks(92.0, 2, 0.11, 0.8)
	_streams["hit"] = _tones([1500.0], 0.05, 60.0, 0.35)
	_streams["kill"] = _tones([900.0, 1350.0], 0.16, 18.0, 0.4)
	_streams["parry"] = _tones([1800.0, 2700.0, 3650.0], 0.35, 11.0, 0.45)
	_streams["ability"] = _tones([520.0, 1040.0, 1560.0], 0.3, 9.0, 0.4)
	_streams["loot"] = _tones([660.0, 990.0], 0.14, 20.0, 0.3)
	# Scrip (`ScripCoins`): a pile spilling out of a body is a quick cascade
	# of small clinks; each few chits that land in you ring a glassy bell,
	# played a step higher each time up a scale, and the last lands with a
	# bright chord.
	_streams["scrip_spill"] = _clinks(0.6, 18)
	_streams["scrip_chime"] = _bell([1046.5], 0.45, 0.32)
	_streams["scrip_tick"] = _tones([3600.0, 5400.0], 0.03, 110.0, 0.2)
	_streams["scrip_cash"] = _bell([1046.5, 1318.5, 1568.0, 2093.0], 0.9, 0.3)
	_streams["thrust"] = _thrust_loop(0.6)
	# Each flight rig's own voice, heard by everyone near (`ActorSkin`, the
	# style pass): a jetpack's deep roar with a crackle in it, the air
	# tearing over spread wings, boots' soft hiss on a skate and the pop of
	# a kick or a dash; and the wind rushing past your own ears at speed.
	_streams["jet_roar"] = _air_loop(1.2, 0.08, 55.0, 0.18, 0.06)
	_streams["wing_rush"] = _air_loop(2.0, 0.3, 0.0, 0.0, 0.0)
	_streams["skate_hum"] = _air_loop(1.0, 0.6, 310.0, 0.08, 0.0)
	_streams["boot_pop"] = _noise_burst(0.16, 26.0, 0.9, 140.0)
	_streams["air_rush"] = _air_loop(3.0, 0.12, 0.0, 0.0, 0.0)
	# A storm's wind around you (`WeatherView`): a low, slow howl.
	_streams["wind"] = _wind_loop(3.0)
	# A rain storm round you: a steady bright hiss with drops pattering in it.
	_streams["rain"] = _rain_loop(3.0)
	# Power weapons: sci-fi placeholders, picked by each gun's `shot_sound`.
	_streams["rail"] = _tones([140.0, 2300.0, 3450.0], 0.6, 6.0, 0.55)
	_streams["plasma_shot"] = _tones([220.0, 330.0, 95.0], 0.35, 8.0, 0.5)
	_streams["arc_shot"] = _tones([480.0, 960.0, 1210.0], 0.22, 14.0, 0.4)
	_streams["pulse"] = _tones([620.0, 1240.0], 0.07, 45.0, 0.3)
	# The flak launcher's hollow thump, and its shell going off in the air.
	_streams["shot_flak"] = _noise_burst(0.3, 14.0, 0.9, 62.0)
	_streams["flak_burst"] = _noise_burst(0.4, 12.0, 0.9, 90.0)
	_streams["plasma_burst"] = _noise_burst(0.7, 6.0, 0.95, 42.0)
	# The watch: a rising digital sweep as something materializes out of it,
	# the same falling as it goes back in, a soft chime once the watch is
	# rested, and a low buzz when it is asked for something while resting.
	_streams["summon"] = _sweep(380.0, 1900.0, 0.42, 0.35)
	_streams["store"] = _sweep(1600.0, 340.0, 0.3, 0.3)
	_streams["watch_ready"] = _tones([1320.0, 1980.0], 0.25, 12.0, 0.25)
	# Flying techniques, heard by the flier alone (`FlightCue`): a
	# bright ring for one timed right.
	_streams["flight_hit"] = _bell([1318.5, 1975.5, 2637.0], 0.55, 0.4)
	# Ring races, heard by the racer alone (`RingView`): off the start, a
	# ring gone through (pitched up along the lap), a lap closed, and one
	# that is your best.
	_streams["ring_start"] = _bell([523.3, 784.0], 0.7, 0.36)
	_streams["ring_pass"] = _bell([784.0], 0.5, 0.32)
	_streams["ring_lap"] = _bell([784.0, 1046.5], 0.9, 0.36)
	_streams["ring_best"] = _bell([784.0, 1046.5, 1318.5, 1568.0], 1.3, 0.38)
	_streams["watch_refused"] = _tones([150.0, 157.0], 0.2, 14.0, 0.45)
	# The phone buzzing in its holster: a short low rattle, twice.
	_streams["phone_buzz"] = _tones([172.0, 181.0], 0.38, 7.0, 0.35)
	# Airborne sign-out: a rising tone played from the beacon column.
	_streams["beacon"] = _tones([520.0, 780.0, 1040.0], 0.55, 3.5, 0.5)
	# Thin ice: a sharp crack with a low groan under it as it strains, and a
	# heavy splintering crash as it gives way.
	_streams["ice_crack"] = _noise_burst(0.45, 9.0, 0.75, 48.0)
	_streams["ice_break"] = _noise_burst(1.1, 3.5, 0.95, 36.0)
	# A linked faction's call for help: two quick rising chirps.
	_streams["grid_call"] = _sweep(700.0, 2600.0, 0.32, 0.4)
	# The war you cannot see (`Soundscape`): a deep, constant roll under
	# everything, a far gun's thump with its echo rolling back off the rim,
	# and a muffled burst of far gunfire.
	_streams["war_rumble"] = _rumble_loop(4.0)
	_streams["far_boom"] = _far_boom(2.6)
	_streams["far_fire"] = _far_fire(9)
	# A fighter going over low: a roar that swells and tears away.
	_streams["jet_pass"] = _jet_pass(3.4)
	# An army's push on a strongpoint: a long low war horn, heard far off.
	_streams["war_horn"] = _tones([98.0, 147.0, 196.0], 1.8, 1.4, 0.6)
	# The war's artillery (`ShellView`): a falling whistle as a shell comes
	# in, and its blast, a deep crack with a long roll after it.
	_streams["shell_whistle"] = _sweep(2300.0, 700.0, 1.1, 0.3)
	_streams["shell_blast"] = _noise_burst(1.6, 3.2, 0.95, 38.0)
	# A bloater bursting (`Raid.cloud_burst`): a wet, soft pop with a hiss of
	# spores after it.
	_streams["spore_burst"] = _noise_burst(0.9, 5.0, 0.85, 70.0)
	# The race radio: a short burst of static as a rival keys up.
	_streams["radio"] = _noise_burst(0.14, 26.0, 0.7, 1300.0)
	for sound: String in RECORDED:
		var stream := recorded(sound)
		if stream != null:
			_streams[sound] = stream
	_load_weapon_sounds()
	_load_world_sounds()
	get_tree().node_added.connect(_on_node_added)


## Weapon voices made by `assets/sounds/weapons/make_weapon_sounds.py`
## (from code, with a CC0 recording of a real gun under each ballistic one).
## Each gun voice is three takes for each of `PLACES` and two far off; a
## checkout without the files keeps the synth.
const WEAPON_DIR := "res://assets/sounds/weapons/"
## Every gun voice a `shot_sound` can name, and how loud it sits against the
## others in dB (a fast gun is quieter a round, so a burst is not a wall).
const GUN_VOICES := {
	"shot_scrap": -1.0, "shot_carbine": -1.0, "shot_smg": -4.5, "shot_dmr": 0.0,
	"shot_shotgun": 0.0, "shot_pistol": -3.0, "shot_mpistol": -5.5, "shot_cannon": 0.0,
	"rail": 0.0, "plasma_shot": -1.0, "arc_shot": -2.0, "pulse": -6.0, "shot_cell": -3.0,
	"shot_flak": -1.0, "flak_burst": -2.0,
}
## Older names that still reach a voice: the plain "shot" every gun had.
const GUN_ALIASES := {"shot": "shot_carbine"}
## One-shots in that folder that replace a synthesized voice of the same
## name (the hit marker's voices, the draws, a charge and a spin).
const WEAPON_ONE_SHOTS := ["hit", "headshot", "armor_hit", "armor_break", "kill",
		"breath_in", "breath_out", "breath_gasp", "draw_gun", "draw_blade", "rail_charge", "storm_spin"]
const WEAPON_LOOPS := ["storm_spin"]
## Each kind of gun's reload (`ReloadCues.KINDS`): a voice for each thing the
## hand does ("reload_<kind>_<step>"), a few takes each.
const RELOAD_VOICES := {
	"pistol": ["out", "in", "back", "home"], "smg": ["out", "in", "back", "home"],
	"rifle": ["out", "in", "back", "home"], "marksman": ["out", "in", "back", "home"],
	"heavy": ["out", "in", "back", "home"], "revolver": ["out", "in", "shut", "back"],
	"shotgun": ["shell", "back", "home"], "cell": ["out", "in", "back", "home"],
}
## Where a shot heard from far off starts to give way to its far take, and
## where only the far take is left. Sound is given its travel time past
## `FAR_FROM` (`SOUND_SPEED`), so a distant fight is seen before it is heard.
const FAR_FROM := 35.0
const FAR_ONLY := 110.0
const SOUND_SPEED := 343.0
## The kinds of place a shot answers to (`place_at`), each with takes of its
## own: the open, a passage, a room and a hall.
const PLACES := ["out", "tight", "in", "hall"]
## A roof within `ROOF_REACH` over a shot always makes it an indoor one; a
## higher one, up to `HALL_REACH`, only with walls round it too, so a bridge
## far overhead is still the open.
const ROOF_REACH := 9.0
const HALL_REACH := 30.0
## Walls are looked for this far off, three ways across, both sides; this
## many of the six must be there for a place to count as closed in.
const WALL_REACH := 40.0
const WALLS_CLOSED := 4
## A passage is no wider than this at its narrowest and no higher over the
## shot; a hall is at least this wide, or high and at least half so.
const TIGHT_WIDTH := 5.0
const TIGHT_ROOF := 3.5
const HALL_WIDTH := 16.0
const HALL_ROOF := 6.0
## How long one look round is trusted for the same shooter.
const PLACE_TRUST := 0.4
## Spent cases landing (`case_fell`): each case `ShotFx` throws has takes for
## these grounds, and each of `StruckGround.KINDS` sounds like one of them.
const CASES := ["rifle", "pistol", "shell", "cell"]
const CASE_GROUNDS := ["hard", "metal", "wood", "soft"]
const CASE_BY_GROUND := {"hard": "hard", "ice": "hard", "metal": "metal", "wood": "wood",
		"dirt": "soft", "soft": "soft", "snow": "soft"}
## How far off (m) a case is heard, how many landings are heard a second (all
## guns together), and how fast one must land to be heard at all.
const CASE_REACH := 12.0
const CASES_A_SECOND := 14.0
const CASE_SPEED := 1.0

var _places := {}
var _case_budget := 0.0
var _case_budget_at := 0
var _own := {}


func _load_weapon_sounds() -> void:
	for voice: String in GUN_VOICES:
		for place: String in PLACES + ["far"]:
			var stream := _takes(voice + "_" + place, 3 if place != "far" else 2)
			if stream != null:
				_streams[voice + "_" + place] = stream
		# The plain name plays the outdoor take, for anything that asks for it.
		if _streams.has(voice + "_out"):
			_streams[voice] = _streams[voice + "_out"]
	for alias: String in GUN_ALIASES:
		if _streams.has(GUN_ALIASES[alias] + "_out"):
			_streams[alias] = _streams[GUN_ALIASES[alias] + "_out"]
	for case: String in CASES:
		for ground: String in CASE_GROUNDS:
			var voice := "case_%s_%s" % [case, ground]
			var stream := _takes(voice, 3)
			if stream != null:
				_streams[voice] = stream
	for kind: String in RELOAD_VOICES:
		for step: String in RELOAD_VOICES[kind]:
			var voice := "reload_%s_%s" % [kind, step]
			var stream := _takes(voice, 3)
			if stream != null:
				_streams[voice] = stream
	for sound: String in WEAPON_ONE_SHOTS:
		var path: String = WEAPON_DIR + sound + ".ogg"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream is AudioStreamOggVorbis and sound in WEAPON_LOOPS:
				(stream as AudioStreamOggVorbis).loop = true
			_streams[sound] = stream


## `count` takes of one sound in a randomizer that never plays the same take
## twice running, with a touch of pitch so a burst never repeats itself.
static func _takes(base: String, count: int) -> AudioStream:
	var pick := AudioStreamRandomizer.new()
	pick.random_pitch = 1.04
	pick.random_volume_offset_db = 0.8
	pick.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for i in count:
		var path := WEAPON_DIR + "%s_%d.ogg" % [base, i + 1]
		if ResourceLoader.exists(path):
			pick.add_stream(-1, load(path))
	return pick if pick.streams_count > 0 else null


## The voice a gun's `shot_sound` names, after its aliases.
static func gun_voice(sound: String) -> String:
	return GUN_ALIASES.get(sound, sound)


## A gun going off at `at`, fired by `shooter`. Your own is played flat the
## moment it fires (no position, no travel). Anyone else's is placed in the
## world: near it is the full shot, far off its far take after the sound's
## travel time, and the near one answers the place (`place_at`): a passage
## slaps back, a room is close, a hall swells, the open echoes. `reach` and
## `unit` are as `play`'s.
func shot(sound: String, at: Vector3, shooter: Node, own: bool, volume_db := 0.0,
		reach := 220.0, unit := UNIT_SIZE) -> void:
	if not _enabled:
		return
	var voice := gun_voice(sound)
	if not _streams.has(voice + "_out"):
		play(sound, null if own else at, volume_db, reach, unit)
		return
	var trim: float = GUN_VOICES.get(voice, 0.0)
	if own:
		_play_own(_room_voice(voice, shooter, at), volume_db + trim)
		return
	var ear := _ear(shooter)
	var far := ear.distance_to(at) if ear.is_finite() else 0.0
	var fade := far_share(far)
	if fade < 1.0:
		play(_room_voice(voice, shooter, at), at, volume_db + trim + linear_to_db(maxf(1.0 - fade, 0.001)), reach, unit)
	if fade > 0.0 and _streams.has(voice + "_far") and far <= reach:
		var player := _player_3d(voice + "_far", at, volume_db + trim + linear_to_db(fade) + 4.0,
				reach, unit * 2.5)
		get_tree().create_timer((far - FAR_FROM) / SOUND_SPEED).timeout.connect(player.play)


## How much of a shot `distance` metres off is its far take: none inside
## `FAR_FROM`, all of it past `FAR_ONLY`.
static func far_share(distance: float) -> float:
	return clampf((distance - FAR_FROM) / (FAR_ONLY - FAR_FROM), 0.0, 1.0)


## Your own gun: one flat player per voice that plays every round over the
## last (`max_polyphony`), so a fast gun makes no new node a shot.
func _play_own(sound: String, volume_db: float) -> void:
	var player: AudioStreamPlayer = _own.get(sound)
	if player == null or not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		player.stream = _streams[sound]
		player.max_polyphony = 12
		add_child(player)
		_own[sound] = player
	player.volume_db = volume_db - 4.0
	player.play()


## `voice`'s takes for the place a shot at `at` goes off in.
func _room_voice(voice: String, shooter: Node, at: Vector3) -> String:
	var room := voice + "_" + place_of(shooter, at)
	return room if _streams.has(room) else voice + "_out"


## Which of `PLACES` a shot by `shooter` at `at` goes off in. One look round
## per shooter is trusted for `PLACE_TRUST` seconds: a gun firing twenty
## rounds a second asks once. View only: it reads the world, never changes it.
func place_of(shooter: Node, at: Vector3) -> String:
	if not _enabled or not shooter is Node3D or not shooter.is_inside_tree():
		return "out"
	var key := shooter.get_instance_id()
	var now := Time.get_ticks_msec() / 1000.0
	var seen: Variant = _places.get(key)
	if seen is Array and now - float(seen[0]) < PLACE_TRUST:
		return seen[1]
	var place := place_at((shooter as Node3D).get_world_3d(), at)
	if _places.size() > 256:
		_places.clear()
	_places[key] = [now, place]
	return place


## Which of `PLACES` `at` is in, from what is on the world layer round it: one
## look up and, only under a roof, six across. The open costs the one.
static func place_at(world: World3D, at: Vector3) -> String:
	if world == null:
		return "out"
	var roof := _clear(world, at, Vector3.UP, HALL_REACH)
	if roof == INF:
		return "out"
	var walls := 0
	var narrow := INF
	for i in 3:
		var across := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0)
		var one := _clear(world, at, across, WALL_REACH)
		var other := _clear(world, at, -across, WALL_REACH)
		walls += int(one < INF) + int(other < INF)
		narrow = minf(narrow, one + other)
	if roof > ROOF_REACH and walls < WALLS_CLOSED:
		return "out"
	if narrow <= TIGHT_WIDTH and roof <= TIGHT_ROOF:
		return "tight"
	if walls >= WALLS_CLOSED and (narrow >= HALL_WIDTH or (roof >= HALL_ROOF and narrow >= HALL_WIDTH * 0.5)):
		return "hall"
	return "in"


## How far the world is clear from `at` along `dir`: INF past `reach`.
static func _clear(world: World3D, at: Vector3, dir: Vector3, reach: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(at, at + dir * reach, Actor.LAYER_WORLD)
	var hit := world.direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else at.distance_to(hit.position)


## A spent case (one of `CASES`) came down at `at`, `speed` metres a second:
## it rings, knocks or pats by the ground it landed on (`StruckGround.of`),
## softer the slower it falls. Only near the ear, and only so many a second
## (`CASES_A_SECOND`, scaled by `sound_detail`); one thrown in flight, with
## no ground under it, is silent. View only. `ear` is the camera's place.
func case_fell(case: String, at: Vector3, speed: float, world: World3D, ear: Vector3) -> void:
	if not _enabled or world == null or speed < CASE_SPEED or ear.distance_squared_to(at) > CASE_REACH * CASE_REACH:
		return
	var now := Time.get_ticks_msec()
	var rate := CASES_A_SECOND * sound_detail()
	_case_budget = minf(_case_budget + (now - _case_budget_at) / 1000.0 * rate, rate * 0.25)
	_case_budget_at = now
	if _case_budget < 1.0:
		return
	_case_budget -= 1.0
	var voice := case_voice(case, world, at)
	if voice != "":
		play(voice, at, case_db(speed), CASE_REACH, 2.5)


## The voice of a case landing at `at`, or "" with no ground there.
static func case_voice(case: String, world: World3D, at: Vector3) -> String:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.5, Actor.LAYER_WORLD)
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	return "case_%s_%s" % [case, CASE_BY_GROUND.get(StruckGround.of(hit.collider, Worlds.current, hit.position)[0], "hard")]


## How loud (dB) a case landing `speed` metres a second is: well under the
## shot, and its second, slower bounce well under its first.
static func case_db(speed: float) -> float:
	return -9.0 + clampf(linear_to_db(speed / 5.0), -14.0, 0.0)


## Where the listener is: the camera of the viewport `node` is drawn in.
func _ear(node: Node) -> Vector3:
	if node == null or not node.is_inside_tree():
		return Vector3.INF
	var camera := node.get_viewport().get_camera_3d()
	return camera.global_position if camera != null else Vector3.INF


func _player_3d(sound: String, at: Vector3, volume_db: float, reach: float, unit: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = _streams[sound]
	player.volume_db = volume_db
	player.unit_size = unit
	player.max_distance = reach
	add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	return player


## Plays a sound. With a position it is 3D and fades with distance; without
## one it plays flat, for the local player's own actions and UI.
## `reach` is how far away it can still be heard (gunfire carries further).
## How close a sound is at full volume, before it falls away with distance.
const UNIT_SIZE := 9.0


## `unit` is the distance it is heard at full volume: more carries further.
func play(sound: String, at: Variant = null, volume_db := 0.0, reach := 90.0, unit := UNIT_SIZE, pitch := 1.0) -> void:
	if not _enabled or not _streams.has(sound):
		return
	if at is Vector3:
		var player := AudioStreamPlayer3D.new()
		player.stream = _streams[sound]
		player.volume_db = volume_db
		player.pitch_scale = pitch
		player.unit_size = unit
		player.max_distance = reach
		add_child(player)
		player.global_position = at
		player.finished.connect(player.queue_free)
		player.play()
	else:
		var player := AudioStreamPlayer.new()
		player.stream = _streams[sound]
		player.volume_db = volume_db - 4.0
		player.pitch_scale = pitch
		add_child(player)
		player.finished.connect(player.queue_free)
		player.play()


## A round flew from `from` to `to`, fired by `shooter`: if it passed close
## to the listener (the camera) without stopping short of them, it is heard
## going by, from the point on its line nearest to them. Your own rounds
## never are. View only, like everything here.
func pass_by(from: Vector3, to: Vector3, shooter: Node) -> void:
	if not _enabled or shooter == null or not shooter.is_inside_tree():
		return
	var camera := shooter.get_viewport().get_camera_3d()
	if camera == null:
		return
	var ear := camera.global_position
	var near := near_miss(from, to, ear)
	if near.is_finite():
		play("whizz", near, -2.0 - 3.0 * near.distance_to(ear), 20.0)


## Where a round's line from `from` to `to` passes `ear` close enough to be
## heard going by (within `PASS_RADIUS`, well clear of the shooter, and not
## stopped before it got there), or a vector of INF when it does not.
static func near_miss(from: Vector3, to: Vector3, ear: Vector3) -> Vector3:
	var line := to - from
	var length := line.length()
	if length < 0.01 or from.distance_to(ear) < PASS_CLEAR:
		return Vector3.INF
	var t := clampf((ear - from).dot(line) / (length * length), 0.0, 1.0)
	if t * length < PASS_CLEAR or t > 0.98:
		return Vector3.INF
	var near := from + line * t
	return near if near.distance_to(ear) <= PASS_RADIUS else Vector3.INF


## The world's sounds made by `assets/sounds/world/make_world_sounds.py`
## (Kenney's CC0 footsteps and engines, and our own wind and music). Each
## is optional like the rest: a checkout without one goes without it.
const WORLD_DIR := "res://assets/sounds/world/"
## The grounds a footstep can sound like (`Footsteps.ground_at`), each five
## takes played at random.
const STEP_GROUNDS := ["hard", "dirt", "snow", "soft", "wood"]
## Pieces of music played through once, now and then (`music` with a gap):
## a war world's own.
const WORLD_PIECES := ["music_ashfront", "music_frostline"]
## The ability chips' sounds (`ChipView`, made by `make_chip_sounds.py`),
## each one file played as it is.
const CHIP_PIECES := ["chip_charge", "chip_blink", "chip_barrier", "chip_barrier_hit", "chip_barrier_break",
		"chip_pulse", "chip_ready"]
## The artifacts' relic sounds (`RelicView`, made by `make_relic_sounds.py`),
## each one file played as it is.
const RELIC_PIECES := ["relic_open", "relic_rewind", "relic_cloak_on", "relic_cloak_off", "relic_overclock",
		"relic_burnout", "relic_bloom", "relic_ready"]
## The portals' sounds (`PortalSound`, `Main._plunge`, made by
## `make_portal_sounds.py`), each one file played as it is; the hum of an
## open one, "portal_hum", is a loop.
const PORTAL_PIECES := ["portal_open", "portal_through", "portal_close", "portal_snap"]
## Seconds before a world's piece first plays (a random span), so it is
## heard early in a stay, not only after the first long gap.
const MUSIC_FIRST := Vector2(25.0, 70.0)
const WORLD_LOOPS := ["engine_ground", "engine_hover", "engine_air", "wind_cold", "music_plaza", "skid",
		"emote_dance", "crowd_murmur", "portal_hum"]
## Voices cut from Kenney's CC0 packs, each a few takes ("<voice>_N.ogg")
## played at random. One with the name of a synthesized voice replaces it
## (the melee's, "hurt", "loot"); the rest are new: a body
## going down, rounds striking by surface (`impact`), a machine landing,
## banking and signing out, the phone's and the watch's taps, and the
## cheer's claps (`Footsteps.emote_sound`; the dance's beat is a loop), what
## each kind of armor adds to a step (`Footsteps.FRAME_VOICES`), and a frame
## going on or coming off (`FrameDrawIn`).
const WORLD_VOICES := ["swing", "swing_knife", "swing_blade", "swing_katana", "swing_axe", "swing_spear", "swing_hammer",
		"dash", "block", "parry", "slam", "hurt", "death",
		"dry_fire", "loot",
		"impact_flesh", "impact_plate", "impact_pad", "impact_hard", "impact_metal", "impact_soft", "impact_wood",
		"melee_hit", "melee_heavy", "melee_armor", "plate_break", "armor_lost",
		"vehicle_land", "bank", "sign_out_start", "sign_out_cancel", "sign_out_done",
		"ui_tap", "phone_open", "phone_close", "watch_up", "watch_down", "watch_tick", "watch_open",
		"emote_cheer",
		"wear_webbing", "wear_plates", "wear_heavy", "wear_scrap", "wear_lacquer", "wear_quilt", "wear_shell",
		"armor_on_light", "armor_on_medium", "armor_on_heavy", "armor_off"]
## What a round striking each ground sounds like (`StruckGround.KINDS`).
const IMPACT_BY_GROUND := {"hard": "impact_hard", "dirt": "impact_soft", "snow": "impact_soft",
		"soft": "impact_soft", "wood": "impact_wood", "metal": "impact_metal",
		"ice": "impact_hard"}
## How far off (m) a round striking is heard at full sound detail, and how
## many strikes are heard a second, all guns together (a big fight fires
## hundreds; a few heard is the sound of it).
const IMPACT_REACH := 45.0
const IMPACTS_A_SECOND := 24.0
## How loud (dB) the music plays at full Music volume, before the slider
## (Caleb's ask: louder than it started, -6).
const MUSIC_DB := -1.0
## Seconds one track takes to fade into the next (or out to silence).
const MUSIC_FADE := 2.5
## Footsteps heard at most a second, all bodies together, at full sound
## detail; `sound_detail` scales it (your own are always heard).
const STEPS_A_SECOND := 28.0
## Engines running at once, at full sound detail (yours always runs).
const ENGINES_AT_ONCE := 6

var _music: AudioStreamPlayer
var _music_track := ""
var _music_tween: Tween
var _music_gap := Vector2.ZERO
var _music_wait: Timer
var _step_budget := 0.0
var _step_budget_at := 0
var _impact_budget := 0.0
var _impact_budget_at := 0
var engines_running := 0


func _load_world_sounds() -> void:
	for ground: String in STEP_GROUNDS:
		var pick := AudioStreamRandomizer.new()
		pick.random_pitch = 1.08
		pick.random_volume_offset_db = 1.5
		pick.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		for i in 5:
			var path := WORLD_DIR + "step_%s_%d.ogg" % [ground, i + 1]
			if ResourceLoader.exists(path):
				pick.add_stream(-1, load(path))
		if pick.streams_count > 0:
			_streams["step_" + ground] = pick
	for voice: String in WORLD_VOICES:
		var takes := AudioStreamRandomizer.new()
		takes.random_pitch = 1.06
		takes.random_volume_offset_db = 1.0
		takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		for i in 12:
			var take := WORLD_DIR + "%s_%d.ogg" % [voice, i + 1]
			if not ResourceLoader.exists(take):
				break
			takes.add_stream(-1, load(take))
		if takes.streams_count > 0:
			_streams[voice] = takes
	for piece: String in WORLD_PIECES + CHIP_PIECES + RELIC_PIECES + PORTAL_PIECES:
		var at: String = WORLD_DIR + piece + ".ogg"
		if ResourceLoader.exists(at):
			var once := load(at) as AudioStream
			if once is AudioStreamOggVorbis:
				(once as AudioStreamOggVorbis).loop = false
			_streams[piece] = once
	for sound: String in WORLD_LOOPS:
		var path: String = WORLD_DIR + sound + ".ogg"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
			_streams[sound] = stream


## How much of the game's sound detail is kept (footsteps a second, engines
## at once, how far they carry): the War scenery setting, which the Low and
## Lowest presets turn down for a laptop. 1 is all of it.
static func sound_detail() -> float:
	return float(GameSettings.WAR_SCENERY[clampi(GameSettings.war_scenery, 0,
			GameSettings.WAR_SCENERY.size() - 1)][1])


## Whether one more footstep may be heard now: all the bodies in earshot
## share `STEPS_A_SECOND` (scaled by `sound_detail`), so a crowd marching
## past costs no more than a squad. Your own steps never ask.
func take_step() -> bool:
	var now := Time.get_ticks_msec()
	var rate := STEPS_A_SECOND * sound_detail()
	_step_budget = minf(_step_budget + (now - _step_budget_at) / 1000.0 * rate, rate * 0.25)
	_step_budget_at = now
	if _step_budget < 1.0:
		return false
	_step_budget -= 1.0
	return true


## A round struck `collider` at `at` (a body when `on_body`): heard from
## there by what it hit, a wet thud in a body, a dry clack off its armor
## (`struck`, from `ShotFx.struck_on`), a crack off concrete, a ring off
## metal, a puff in dirt or snow. Only near the ear, and only so many a
## second (`IMPACTS_A_SECOND`, scaled by `sound_detail`). View only.
func impact(at: Vector3, collider: Object, on_body: bool, shooter: Node, struck := "") -> void:
	if not _enabled:
		return
	var ear := _ear(shooter)
	var reach := IMPACT_REACH * lerpf(0.6, 1.0, sound_detail())
	if not ear.is_finite() or ear.distance_squared_to(at) > reach * reach:
		return
	var now := Time.get_ticks_msec()
	var rate := IMPACTS_A_SECOND * sound_detail()
	_impact_budget = minf(_impact_budget + (now - _impact_budget_at) / 1000.0 * rate, rate * 0.25)
	_impact_budget_at = now
	if _impact_budget < 1.0:
		return
	_impact_budget -= 1.0
	play(impact_voice(collider, on_body, at, struck), at, -6.0, reach, 5.0)


## The voice of a round striking `collider` (a body when `on_body`, by what
## of it was `struck`).
static func impact_voice(collider: Object, on_body: bool, at := Vector3.ZERO, struck := "") -> String:
	if on_body:
		return {"plate": "impact_plate", "cloth": "impact_pad"}.get(struck, "impact_flesh")
	return IMPACT_BY_GROUND.get(StruckGround.of(collider, Worlds.current, at)[0], "impact_hard")


## How many engines may run at once at this sound detail.
static func engines_at_once() -> int:
	return maxi(2, roundi(ENGINES_AT_ONCE * sound_detail()))


## Plays `track` ("music_" + track in `WORLD_DIR`) as the music, fading out
## whatever played before; "" fades the music out. The same track again goes
## on where it is, so walking from the start screen into the base or the
## plaza never restarts it. With a `gap` (seconds, a random span) the track
## is a piece played through once now and then instead: first after
## `MUSIC_FIRST`, then again after each gap (`WorldDef.music_gap`).
func music(track: String, gap := Vector2.ZERO) -> void:
	if not _enabled or track == _music_track:
		return
	_music_track = track
	_music_gap = gap
	if _music_wait != null:
		_music_wait.stop()
	_fade_out_music()
	if track == "":
		return
	if gap != Vector2.ZERO:
		_wait_for_music(MUSIC_FIRST)
		return
	_start_music(_streams.get("music_" + track))


## The seconds to wait before a piece's next play, picked in `span`.
static func music_wait(span: Vector2, rng: RandomNumberGenerator) -> float:
	return rng.randf_range(minf(span.x, span.y), maxf(span.x, span.y))


func _wait_for_music(span: Vector2) -> void:
	if _music_wait == null:
		_music_wait = Timer.new()
		_music_wait.one_shot = true
		_music_wait.timeout.connect(_on_music_wait)
		add_child(_music_wait)
	_music_wait.start(music_wait(span, _rng))


func _on_music_wait() -> void:
	if _music_track == "" or _music_gap == Vector2.ZERO:
		return
	var piece: AudioStream = _streams.get("music_" + _music_track)
	if piece == null:
		return
	_start_music(piece)
	# The next play waits out the gap after this one ends.
	_wait_for_music(_music_gap + Vector2.ONE * piece.get_length())


func _fade_out_music() -> void:
	var old := _music
	_music = null
	if old != null and is_instance_valid(old):
		var out := create_tween()
		out.tween_property(old, "volume_db", -60.0, MUSIC_FADE)
		out.tween_callback(old.queue_free)


func _start_music(stream: AudioStream) -> void:
	if stream == null:
		return
	_fade_out_music()
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	# Its own bus, so the Music setting (`GameSettings.music_volume`) turns
	# it down without touching the game's sounds.
	_music.bus = AudioServer.get_bus_name(GameSettings.music_bus())
	_music.volume_db = -60.0
	add_child(_music)
	_music.play()
	if _music_tween != null:
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", MUSIC_DB, MUSIC_FADE)


## The track playing now ("" for none).
func music_track() -> String:
	return _music_track


## Gives every body its footsteps and every machine its engine as they come
## into the game, once the frame they came in on is done (as `Look` dresses
## them). View only: nothing here runs on a headless server.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		# Every button on a screen (the phone's, a terminal's) taps.
		(node as BaseButton).pressed.connect(play.bind("ui_tap", null, -12.0))
	elif node is Actor:
		_attach_when_ready.call_deferred(node.get_instance_id(), "Footsteps")
	elif node is Portal:
		_attach_when_ready.call_deferred(node.get_instance_id(), "PortalSound")
	elif node is CharacterBody3D and node.get_script() != null \
			and node.get_script().resource_path == Look.VEHICLE_SCRIPT:
		_attach_when_ready.call_deferred(node.get_instance_id(), "EngineSound")


func _attach_when_ready(id: int, what: String) -> void:
	var node := instance_from_id(id) as Node3D
	if node == null or not node.is_inside_tree() or node.has_node(what):
		return
	var sound: Node3D
	match what:
		"Footsteps":
			sound = Footsteps.new()
		"PortalSound":
			sound = PortalSound.new()
		_:
			sound = EngineSound.new()
	sound.name = what
	node.add_child(sound)


## The raw stream, for callers that manage their own looping player.
func get_stream(sound: String) -> AudioStream:
	return _streams.get(sound)


## The recorded stream for `sound`, or null when none of its files are here:
## one take as it is, several in a randomizer, a loop set to loop.
static func recorded(sound: String) -> AudioStream:
	var takes: Array[AudioStream] = []
	for take: String in RECORDED.get(sound, []):
		var path := RECORDED_DIR + take + ".ogg"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				takes.append(stream)
	if takes.is_empty():
		return null
	if sound in RECORDED_LOOPS:
		for stream in takes:
			if stream is AudioStreamOggVorbis:
				(stream as AudioStreamOggVorbis).loop = true
	if takes.size() == 1:
		return takes[0]
	var pick := AudioStreamRandomizer.new()
	pick.random_pitch = 1.06
	for stream in takes:
		pick.add_stream(-1, stream)
	return pick


func _noise_burst(duration: float, decay: float, noise_mix: float, thump_hz: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.45)
		var thump := sin(TAU * thump_hz * t) * exp(-t * decay * 0.6)
		samples.append((low * noise_mix + thump * 0.8) * exp(-t * decay))
	return _to_stream(samples, false)


func _whoosh(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	for i in count:
		var p := float(i) / count
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.08 + 0.25 * p)
		samples.append(low * sin(PI * p) * 0.7)
	return _to_stream(samples, false)


func _whizz(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var p := float(i) / count
		# Bright noise sliding down in pitch as the round goes by.
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), lerpf(0.9, 0.35, p))
		phase += TAU * lerpf(3200.0, 1100.0, p) / RATE
		var swell := sin(PI * pow(p, 0.6))
		samples.append((low * 0.6 + sin(phase) * 0.25) * swell * 0.8)
	return _to_stream(samples, false)


func _tones(freqs: Array, duration: float, decay: float, gain: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	for i in count:
		var t := float(i) / RATE
		var v := 0.0
		for f: float in freqs:
			v += sin(TAU * f * t)
		samples.append(v / freqs.size() * exp(-t * decay) * gain)
	return _to_stream(samples, false)


## A struck bell on each of `freqs`: the note with a few brighter,
## slightly out-of-tune partials that die away faster than it does, and a
## tiny click at the strike, so it rings like glass or a small coin.
func _bell(freqs: Array, duration: float, gain: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var partials := [[1.0, 1.0, 6.0], [2.0, 0.5, 9.0], [2.76, 0.35, 14.0], [5.4, 0.18, 24.0]]
	for i in count:
		var t := float(i) / RATE
		var v := 0.0
		for f: float in freqs:
			for part: Array in partials:
				v += sin(TAU * f * float(part[0]) * t) * float(part[1]) * exp(-t * float(part[2]))
		var strike := exp(-t * 900.0) * 0.6
		var fade := clampf((duration - t) / 0.05, 0.0, 1.0)
		samples.append((v / (freqs.size() * 2.0) + strike) * gain * fade)
	return _to_stream(samples, false)


## A hum gliding smoothly from `from_hz` up to `to_hz`, louder all the way
## and cut off at its top.
func _swell(from_hz: float, to_hz: float, duration: float, gain: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var phase := 0.0
	for i in count:
		var p := float(i) / count
		phase += TAU * from_hz * pow(to_hz / from_hz, p) / RATE
		var v := sin(phase) + 0.45 * sin(phase * 2.0) + 0.2 * sin(phase * 3.02)
		samples.append(v / 1.65 * lerpf(0.15, 1.0, p * p) * clampf((1.0 - p) / 0.04, 0.0, 1.0) * gain)
	return _to_stream(samples, false)


## `count` hard low knocks at `hz`, `apart` seconds between them.
func _knocks(hz: float, count: int, apart: float, gain: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for i in int(apart * (count + 0.8) * RATE):
		var t := fmod(float(i) / RATE, apart) if float(i) / RATE < apart * count else float(i) / RATE - apart * (count - 1)
		# Clipped hard, so small speakers carry it on its overtones.
		var v := clampf(sin(TAU * hz * t * (1.0 + 0.5 * exp(-t * 40.0))) * 2.4, -1.0, 1.0)
		samples.append(v * exp(-t * 22.0) * clampf(t / 0.002, 0.0, 1.0) * gain)
	return _to_stream(samples, false)


## `count` small clinks scattered over `duration`, thick at first and
## thinning out, each a short high bell at its own pitch.
func _clinks(duration: float, count: int) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(duration * RATE))
	samples.fill(0.0)
	for k in count:
		var start := int(pow(_rng.randf(), 2.0) * (duration - 0.12) * RATE)
		var hz := _rng.randf_range(2200.0, 4200.0)
		var loud := _rng.randf_range(0.08, 0.2)
		for i in int(0.1 * RATE):
			var t := float(i) / RATE
			var at := start + i
			if at >= samples.size():
				break
			samples[at] += (sin(TAU * hz * t) + 0.4 * sin(TAU * hz * 2.7 * t)) * exp(-t * 60.0) * loud
	return _to_stream(samples, false)


## A tone gliding from `from_hz` to `to_hz`, broken into quick steps like
## something digital, rising then fading.
func _sweep(from_hz: float, to_hz: float, duration: float, gain: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var phase := 0.0
	for i in count:
		var p := float(i) / count
		var stepped := floorf(p * 14.0) / 14.0
		var hz := lerpf(from_hz, to_hz, stepped)
		phase += TAU * hz / RATE
		var shimmer := 0.75 + 0.25 * sin(TAU * 31.0 * p * duration)
		samples.append((sin(phase) + 0.35 * sin(phase * 2.0)) * sin(PI * p) * shimmer * gain)
	return _to_stream(samples, false)


func _thrust_loop(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.12)
		samples.append(low * 0.5 + sin(TAU * 70.0 * t) * 0.12)
	# Crossfade the tail into the head so the loop has no click.
	var fade := int(0.05 * RATE)
	for i in fade:
		var k := float(i) / fade
		samples[i] = samples[i] * k + samples[count - fade + i] * (1.0 - k)
	samples.resize(count - fade)
	return _to_stream(samples, true)


## A seamless loop of filtered noise (`smooth`: 0 dull .. 1 bright), with a
## hum at `tone_hz` (`tone` of it) and random crackles (`crackle` a sample).
func _air_loop(duration: float, smooth: float, tone_hz: float, tone: float, crackle: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	var pop := 0.0
	for i in count:
		var t := float(i) / RATE
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), smooth)
		if crackle > 0.0 and _rng.randf() < crackle * 0.01:
			pop = _rng.randf_range(-1.0, 1.0)
		pop *= 0.96
		samples.append(low * (0.9 - smooth * 0.5) + sin(TAU * tone_hz * t) * tone + pop * 0.4)
	var fade := int(0.1 * RATE)
	for i in fade:
		var k := float(i) / fade
		samples[i] = samples[i] * k + samples[count - fade + i] * (1.0 - k)
	samples.resize(count - fade)
	return _to_stream(samples, true)


func _wind_loop(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	var band := 0.0
	for i in count:
		var t := float(i) / RATE
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.02)
		band = lerpf(band, _rng.randf_range(-1.0, 1.0), 0.18)
		# Gusts: the howl swells and eases twice a loop.
		var swell := 0.55 + 0.45 * sin(TAU * t / duration * 2.0)
		samples.append((low * 1.6 + band * 0.25 * swell) * (0.5 + 0.5 * swell) * 0.6)
	var fade := int(0.2 * RATE)
	for i in fade:
		var k := float(i) / fade
		samples[i] = samples[i] * k + samples[count - fade + i] * (1.0 - k)
	samples.resize(count - fade)
	return _to_stream(samples, true)


func _rain_loop(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var smooth := 0.0
	var drop := 0.0
	for i in count:
		var t := float(i) / RATE
		var white := _rng.randf_range(-1.0, 1.0)
		# The hiss: white noise with its lowest part taken out.
		smooth = lerpf(smooth, white, 0.15)
		var hiss := white - smooth
		# Drops: short bright ticks scattered through it.
		if _rng.randf() < 0.0025:
			drop = _rng.randf_range(0.4, 1.0)
		drop *= 0.985
		var swell := 0.8 + 0.2 * sin(TAU * t / duration * 2.0)
		samples.append((hiss * 0.35 * swell + _rng.randf_range(-1.0, 1.0) * drop * 0.3) * 0.7)
	var fade := int(0.2 * RATE)
	for i in fade:
		var k := float(i) / fade
		samples[i] = samples[i] * k + samples[count - fade + i] * (1.0 - k)
	samples.resize(count - fade)
	return _to_stream(samples, true)


func _rumble_loop(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var deep := 0.0
	var deeper := 0.0
	for i in count:
		var t := float(i) / RATE
		deep = lerpf(deep, _rng.randf_range(-1.0, 1.0), 0.006)
		deeper = lerpf(deeper, deep, 0.02)
		# It swells and eases, like a battle beyond the hills.
		var swell := 0.7 + 0.3 * sin(TAU * t / duration * 3.0)
		samples.append(deeper * 9.0 * swell)
	var fade := int(0.3 * RATE)
	for i in fade:
		var k := float(i) / fade
		samples[i] = samples[i] * k + samples[count - fade + i] * (1.0 - k)
	samples.resize(count - fade)
	return _to_stream(samples, true)


func _far_boom(duration: float) -> AudioStreamWAV:
	var count := int(duration * RATE)
	var body := PackedFloat32Array()
	body.resize(count)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.03)
		body[i] = (low * 3.0 + sin(TAU * (40.0 - 12.0 * t) * t) * 0.7) * exp(-t * 3.2)
	# The echo off the rim: the same blast again, later and softer.
	var samples := body.duplicate()
	for echo: Vector2 in [Vector2(0.38, 0.45), Vector2(0.9, 0.28), Vector2(1.5, 0.15)]:
		var at := int(echo.x * RATE)
		for i in count - at:
			samples[at + i] += body[i] * echo.y
	return _to_stream(samples, false)


func _jet_pass(duration: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var count := int(duration * RATE)
	var low := 0.0
	var high := 0.0
	var phase := 0.0
	for i in count:
		var p := float(i) / count
		var noise := _rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.05)
		high = lerpf(high, noise, lerpf(0.5, 0.18, p))
		# The engine's whine drops in pitch as it goes by.
		phase += TAU * lerpf(900.0, 380.0, smoothstep(0.35, 0.65, p)) / RATE
		var swell := pow(sin(PI * pow(p, 0.7)), 2.0)
		samples.append((low * 2.2 + high * 0.5 + sin(phase) * 0.12) * swell * 0.55)
	return _to_stream(samples, false)


func _far_fire(rounds: int) -> AudioStreamWAV:
	var gap := 0.085
	var count := int((rounds * gap + 0.4) * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	for n in rounds:
		var start := int((n * gap + _rng.randf_range(0.0, 0.02)) * RATE)
		var loud := _rng.randf_range(0.6, 1.0)
		for i in int(0.12 * RATE):
			if start + i >= count:
				break
			var t := float(i) / RATE
			# Far away only the low crack is left.
			low = lerpf(low, _rng.randf_range(-1.0, 1.0), 0.12)
			samples[start + i] += (low * 1.8 + sin(TAU * 130.0 * t) * 0.4) * exp(-t * 38.0) * loud
	return _to_stream(samples, false)


func _to_stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
