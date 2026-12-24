class_name FlightTape
extends RefCounted
## One flight as it was flown, for a drill's ghost (`FlightDrills`): the
## body's way (a `RaceGhost`, sampled the same way), how the body was held at
## each sample, and when its technique was hit. Plain data: it never draws.
##
## Kept packed (`to_data`), a few KB a flight: a sample's pose is the
## skeleton's place on the body and `BONES`' turns, four bytes a turn.

## The bones a pose keeps: enough to read a dive, a skate or a pull-out.
const BONES: Array[String] = ["Hips", "Abdomen", "Torso", "Chest", "Neck", "Head",
	"Shoulder.L", "UpperArm.L", "LowerArm.L", "Wrist.L", "Shoulder.R", "UpperArm.R", "LowerArm.R", "Wrist.R",
	"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]
## Bytes a pose takes: the skeleton's place (three 16-bit) and turn, then
## each bone's turn.
const POSE_BYTES := 6 + 4 + 20 * 4
## A pose's place is kept in these steps of a metre.
const PLACE_STEP := 0.001

var path := RaceGhost.new()
## Seconds into the flight the technique was hit, or -1 for never.
var hit_at := -1.0
var _poses := PackedByteArray()


func seconds() -> float:
	return path.lap_time


## Adds the body at `time`: where it is, its heading and how it is held
## (`pose_of`, or [] where there is no skeleton to read).
func record(time: float, at: Vector3, yaw: float, pose: Array) -> void:
	var before := path.samples()
	path.record(time, at, yaw)
	if path.samples() == before:
		return
	var bytes := PackedByteArray()
	bytes.resize(POSE_BYTES)
	if pose.size() == BONES.size() + 1:
		var place: Transform3D = pose[0]
		for i in 3:
			bytes.encode_s16(i * 2, clampi(roundi(place.origin[i] / PLACE_STEP), -32000, 32000))
		_put(bytes, 6, place.basis.get_rotation_quaternion())
		for i in BONES.size():
			_put(bytes, 10 + i * 4, pose[i + 1])
	_poses.append_array(bytes)


static func _put(bytes: PackedByteArray, at: int, turn: Quaternion) -> void:
	bytes.encode_s8(at, roundi(turn.x * 127.0))
	bytes.encode_s8(at + 1, roundi(turn.y * 127.0))
	bytes.encode_s8(at + 2, roundi(turn.z * 127.0))
	bytes.encode_s8(at + 3, roundi(turn.w * 127.0))


static func _turn(bytes: PackedByteArray, at: int) -> Quaternion:
	var turn := Quaternion(bytes.decode_s8(at), bytes.decode_s8(at + 1), bytes.decode_s8(at + 2), bytes.decode_s8(at + 3))
	return turn.normalized() if turn.length_squared() > 1.0 else Quaternion.IDENTITY


## How `skeleton` is held now, for `record`: its place in the frame of a body
## standing `at` facing `yaw`, then the turns of `BONES`. Read it in the
## skeleton's `skeleton_updated`, or the arms' own work is not in it.
static func pose_of(skeleton: Skeleton3D, at: Vector3, yaw: float) -> Array:
	var body := Transform3D(Basis(Vector3.UP, yaw), at)
	var out: Array = [body.affine_inverse() * skeleton.global_transform]
	for bone in BONES:
		var i := skeleton.find_bone(bone)
		out.append(skeleton.get_bone_pose_rotation(i) if i >= 0 else Quaternion.IDENTITY)
	return out


## Puts `skeleton` (a copy, `size` its scale) where and how the body was
## `time` seconds in, in the space the flight was recorded in.
func pose(skeleton: Skeleton3D, time: float, size: Vector3) -> void:
	var n := _poses.size() / POSE_BYTES
	var body := path.sample(time)
	if n == 0:
		skeleton.transform = body.scaled_local(size)
		return
	var along := clampf(time / RaceGhost.STEP, 0.0, n - 1.0)
	var a := int(along) * POSE_BYTES
	var b := mini(int(along) + 1, n - 1) * POSE_BYTES
	var w := along - int(along)
	var from := Vector3(_poses.decode_s16(a), _poses.decode_s16(a + 2), _poses.decode_s16(a + 4)) * PLACE_STEP
	var to := Vector3(_poses.decode_s16(b), _poses.decode_s16(b + 2), _poses.decode_s16(b + 4)) * PLACE_STEP
	var turn := _turn(_poses, a + 6).slerp(_turn(_poses, b + 6), w)
	skeleton.transform = body * Transform3D(Basis(turn).scaled_local(size), from.lerp(to, w))
	for i in BONES.size():
		var bone := skeleton.find_bone(BONES[i])
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, _turn(_poses, a + 10 + i * 4).slerp(_turn(_poses, b + 10 + i * 4), w))


## Packed for a file.
func to_data() -> Dictionary:
	return {"secs": snappedf(path.lap_time, 0.001), "hit": snappedf(hit_at, 0.001), "path": path.to_packed(),
			"poses": Marshalls.raw_to_base64(_poses.compress(FileAccess.COMPRESSION_DEFLATE))}


## Back from `to_data`, or null when the data is not a flight.
static func from_data(data: Variant) -> FlightTape:
	if not data is Dictionary:
		return null
	var secs := float(data.get("secs", -1.0))
	var kept := RaceGhost.from_packed(data.get("path"), "", secs)
	if kept == null or secs <= 0.0:
		return null
	var tape := FlightTape.new()
	tape.path = kept
	tape.hit_at = float(data.get("hit", -1.0))
	var packed := Marshalls.base64_to_raw(str(data.get("poses", "")))
	var want := kept.samples() * POSE_BYTES
	if not packed.is_empty():
		tape._poses = packed.decompress(want, FileAccess.COMPRESSION_DEFLATE)
	if tape._poses.size() != want:
		tape._poses = PackedByteArray()
	return tape
