class_name LoreObject
extends Interactable
## Something left behind to read (docs/systems/lore.md): a plate, a pair of
## tags, a radio, a page, on a stake a map stands in the ground. The words
## are its world's (`Lore`). Reading it is the reader's alone: the player
## controller asks for it (`PlayerController.lore_read`), the phone shows it
## and the profile keeps it, so nothing here runs on a server and the same
## one can be read by everyone, again and again.

const GROUP := "lore_objects"
## What the eyes catch: a little bigger than the stake, so it is easy to look at.
const REACH := Vector3(0.7, 1.5, 0.6)
## The stake itself, which is as solid as it looks.
const STAKE := Vector3(0.1, 1.35, 0.1)

## Its note's id in the world's `lore.json`.
var id := ""


static func make(p_id: String, at: Vector3, yaw: float) -> LoreObject:
	var made := LoreObject.new()
	made.id = p_id
	made.name = "Lore"
	made.position = at
	made.rotation.y = yaw
	return made


func _ready() -> void:
	add_to_group(GROUP)
	var box := BoxShape3D.new()
	box.size = REACH
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = REACH.y * 0.5
	add_child(shape)
	SolidProp.box(self, STAKE, Transform3D(Basis.IDENTITY, Vector3(0, STAKE.y * 0.5, -0.05)))


func note() -> Dictionary:
	return Lore.find(id)


func get_prompt() -> String:
	return "[F] Read the %s" % str(note().get("object", "note"))


## The player read `read_id`: this one's lamp goes out if it is the same.
func mark_read(read_id: String) -> void:
	if read_id == id:
		LoreView.put_out(self)
