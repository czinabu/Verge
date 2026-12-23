class_name PortalSound
extends Node3D
## A portal, heard (`docs/systems/audio.md`). `Sfx` hangs one on every squad
## portal (`Portal`) as it comes into the game: the ring blooming open, its
## hum while it stands, and it folding away. View only, so never on a
## headless server, and it reads only what every client already has of the
## ring (its age and how far it is unfolded), so everyone near hears the same.
##
## The portals that always stand open (the base's door, the Concourse's
## gates) have only the hum (`standing`). Kept affordable: past `reach` from
## the ear nothing is done but one distance check, and the hum stops.

## How far into "portal_open" the ring blooms, and so how long before a ring
## is fully open the sound starts (`BLOOM` in `make_portal_sounds.py`).
const OPEN_LEAD := 0.5
## How loud (dB) you going through is, in your own ears (`Main._plunge`).
const THROUGH_DB := -2.0

## How far off (m) the hum is heard at full sound detail, and how far the
## ring opening and closing carry.
var reach := 16.0
var cue_reach := 45.0
## The hum's volume (dB) fully open, and its pitch as the ring starts to
## unfold and once it is open: over a sign-out's long unfolding it is heard
## winding up.
var hum_db := -16.0
var start_pitch := 0.6
var open_pitch := 1.0
## How loud (dB) the ring opening and closing are.
var open_db := -7.0
var close_db := -8.0
## How fast (per second) the hum follows the ring.
var follow := 8.0

## The ring this is the sound of, or null for one that always stands open.
var portal: Portal = null
var _hum: AudioStreamPlayer3D
var _opened := false
var _closed := false
var _heard := 0.0


## Gives `at` (a door or a gate that never closes) a portal's hum at
## `offset` in its space, heard `p_reach` m off. Null where there is no
## sound (a headless server).
static func standing(at: Node3D, offset: Vector3, p_reach: float, p_db: float, p_pitch := 1.0) -> PortalSound:
	if Sfx.get_stream("portal_hum") == null:
		return null
	var sound := PortalSound.new()
	sound.name = "PortalSound"
	sound.reach = p_reach
	sound.hum_db = p_db
	sound.open_pitch = p_pitch
	sound.position = offset
	at.add_child(sound)
	return sound


func _ready() -> void:
	portal = get_parent() as Portal
	if portal != null:
		position.y = portal.ring_radius


## The sound the ring makes this moment ("" for none), each once: "portal_open"
## so that it blooms as the ring is fully open (at once for a quick ring, at
## the end of the countdown for one out of a world), and "portal_close" as it
## starts to fold. One first seen already open (`age` past its unfolding)
## never plays its opening.
func cue(age: float, unfold: float, time_left: float, fold: float) -> String:
	if not _opened and age >= unfold - OPEN_LEAD:
		_opened = true
		if age < unfold:
			return "portal_open"
	# A ring held open for someone rests exactly at the start of its fold.
	if not _closed and time_left < fold - 0.01:
		_closed = true
		return "portal_close"
	return ""


## The hum's pitch and volume (dB) on a ring `openness` (0 to 1) unfolded.
func hum_voice(openness: float) -> Vector2:
	var open := clampf(openness, 0.0, 1.0)
	return Vector2(lerpf(start_pitch, open_pitch, open), hum_db + linear_to_db(maxf(sqrt(open), 0.001)))


func _process(delta: float) -> void:
	var open := 1.0
	if portal != null:
		open = portal.openness()
		var sound := cue(portal.age, portal.unfold_time, portal.time_left(), portal.fold_time)
		if sound != "":
			_play_cue(sound)
	var camera := get_viewport().get_camera_3d()
	var far := reach * lerpf(0.6, 1.0, Sfx.sound_detail())
	if camera == null or camera.global_position.distance_squared_to(global_position) > far * far:
		if _hum != null and _hum.playing:
			_hum.stop()
			_heard = 0.0
		return
	if _hum == null:
		var stream := Sfx.get_stream("portal_hum")
		if stream == null:
			return
		_hum = AudioStreamPlayer3D.new()
		_hum.name = "Hum"
		_hum.stream = stream
		_hum.unit_size = reach * 0.25
		_hum.max_distance = reach
		add_child(_hum)
	_heard = lerpf(_heard, open, 1.0 - exp(-follow * delta))
	var voice := hum_voice(_heard)
	_hum.pitch_scale = voice.x
	_hum.volume_db = voice.y
	if not _hum.playing:
		# Not all in step, by where it stands: two gates side by side would
		# beat as one.
		_hum.play(fposmod(global_position.x * 0.7 + global_position.z * 1.3, _hum.stream.get_length()))


## The ring gone before it folded (a sign-out called off, another opened in
## its place) snaps shut. Never when the whole place goes:
## then the ring itself was never asked to go.
func _exit_tree() -> void:
	if portal != null and not _closed and portal.is_queued_for_deletion():
		_closed = true
		_play_cue("portal_snap")


func _play_cue(sound: String) -> void:
	Sfx.play(sound, global_position, open_db if sound == "portal_open" else close_db, cue_reach, 7.0)
