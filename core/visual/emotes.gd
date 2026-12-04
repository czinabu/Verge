class_name Emotes
extends RefCounted
## The emotes (DESIGN.md "Emotes"): what each is called and how long it
## plays. Picked on the emote key's quick wheel (`PlayerController.open_emote_wheel`),
## whose inner ring they are (the outer holds the quick-chat lines,
## `QuickChat`), played by
## the controller as the held `ActorCommand.emote` (its number here, counting
## from 1), and posed on the one body by `Locomotion.emote_pose` from
## `ActionPose.emote`, so every view and every machine shows the same one.
## View only: nothing in the simulation reads an emote.

## Every emote, in the order the watch turns through them.
const IDS: Array[String] = ["wave", "salute", "point", "cheer", "sit", "lean", "dance", "taunt"]

## Stances that are not on the wheel but travel the same way, numbered
## after `IDS`: "mirror" is the stand while the Mirror app is up: the
## phone out of the hand and the arms easy at the sides (Caleb's call), so
## you, a mirror and everyone else see the face and the suit, not someone
## reading a phone. A pose shows only with the phone out
## (`ActionPose.mirror_stand`); it never plays as an emote.
const POSES: Array[String] = ["mirror"]

## What the watch calls each.
const NAMES := {"wave": "Wave", "salute": "Salute", "point": "Point", "cheer": "Cheer",
	"sit": "Sit down", "lean": "Lean back", "dance": "Dance", "taunt": "Taunt"}

## Seconds an emote plays before it ends on its own; 0 holds it until you
## move (a sit, a lean, a dance).
const SECONDS := {"wave": 2.6, "salute": 2.2, "point": 2.4, "cheer": 2.8,
	"sit": 0.0, "lean": 0.0, "dance": 0.0, "taunt": 2.6}


## The emote's number as `ActorCommand.emote` carries it (0 for none).
static func number_of(id: String) -> int:
	if id in POSES:
		return IDS.size() + POSES.find(id) + 1
	return IDS.find(id) + 1


## The emote with that number, or "" for none (or one this game lacks).
static func id_of(number: int) -> String:
	if number > IDS.size() and number <= IDS.size() + POSES.size():
		return POSES[number - IDS.size() - 1]
	return IDS[number - 1] if number >= 1 and number <= IDS.size() else ""


static func name_of(id: String) -> String:
	return NAMES.get(id, id.capitalize())


## How long emote `id` plays (0: until you move).
static func seconds_of(id: String) -> float:
	return float(SECONDS.get(id, 0.0))


## Which way slice `i` of the quick emote wheel lies from its middle, on a
## screen (y down): the first at the top, then round clockwise
## (`PlayerController.wheel_slice` reads a pull the same way).
static func slice_dir(i: int) -> Vector2:
	var turn := TAU * float(i) / float(IDS.size())
	return Vector2(sin(turn), -cos(turn))


# The quick wheel has two rings: the emotes on the inner one and the
# quick-chat lines (`QuickChat.IDS`) on the outer one, slice for slice, so
# a pull picks the slice and how far it goes picks the ring
# (`PlayerController.wheel_slice`). A wheel index counts the emotes first,
# then the lines.

## How many things the wheel holds, both rings.
static func wheel_size() -> int:
	return IDS.size() + QuickChat.IDS.size()


## 0 for the inner ring (an emote), 1 for the outer (a quick-chat line).
static func wheel_ring(index: int) -> int:
	return 0 if index < IDS.size() else 1


## The quick-chat line at wheel `index`, or "" for an emote.
static func wheel_line(index: int) -> String:
	return QuickChat.IDS[index - IDS.size()] if index >= IDS.size() and index < wheel_size() else ""


## What the wheel calls the thing at `index`.
static func wheel_label(index: int) -> String:
	if wheel_ring(index) == 1:
		return QuickChat.name_of(wheel_line(index))
	return name_of(IDS[clampi(index, 0, IDS.size() - 1)])


## Which way wheel `index` lies from the middle (`slice_dir`, either ring).
static func wheel_dir(index: int) -> Vector2:
	return slice_dir(posmod(index, IDS.size()))
