class_name Interactable
extends StaticBody3D
## Anything an Actor can look at and use with the interact key.


func _init() -> void:
	collision_layer = Actor.LAYER_INTERACT
	collision_mask = 0


func get_prompt() -> String:
	return "Use"


func interact(_actor: Actor) -> void:
	pass


## True for a thing with words of its own over its `prompt_box` (a console's
## screen), which the prompt must not cover.
func words_above() -> bool:
	return false


## The box round what the eyes catch, in this node's own frame: where the
## prompt for it stands (`WorldPrompt`).
func prompt_box() -> AABB:
	var out := AABB()
	for child in get_children():
		var col := child as CollisionShape3D
		if col == null or col.shape == null:
			continue
		var box := col.shape as BoxShape3D
		var part := col.transform * (AABB(-box.size * 0.5, box.size) if box != null else col.shape.get_debug_mesh().get_aabb())
		out = part if not out.has_volume() else out.merge(part)
	return out
