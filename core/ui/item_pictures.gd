class_name ItemPictures
extends PictureSheet
## Small colour pictures of items for the console lists
## (docs/systems/ui-phone-watch.md): each item's own model
## (`ItemCard.model_for`), laid on its best side.

const ItemCard := preload("res://core/ui/item_card.gd")
const WatchModels := preload("res://core/ui/watch_models.gd")

## A picture on the sheet, in pixels: twice the size a row shows it at.
const CELL := Vector2i(176, 88)
const COLUMNS := 12
const PER_METRE := 100.0
const CAMERA_AT := 6.0
## How much of its picture a model fills.
const FILL := 0.92

static var _shared: ItemPictures


## The one sheet the whole game shares, made on first use. Null headless.
static func shared(tree: SceneTree) -> ItemPictures:
	if DisplayServer.get_name() == "headless" or tree == null:
		return null
	if not is_instance_valid(_shared):
		_shared = ItemPictures.new()
		_shared.name = "ItemPictures"
		tree.root.add_child.call_deferred(_shared)
	return _shared


func _init() -> void:
	super(CELL, COLUMNS, ItemDB.all_ids().size())


func _furnish(room: SubViewport, camera: Camera3D) -> void:
	ItemCard.Preview.light(room)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CELL.y / PER_METRE
	camera.position = Vector3(0, 0, CAMERA_AT)
	camera.near = 0.1
	camera.far = CAMERA_AT * 2.0


## A weapon's big files (`Look.weapon_files`).
func _files(id: String) -> Array:
	return Look.weapon_files(id)


func _make(id: String) -> Node3D:
	var model: Node3D = ItemCard.model_for(id)
	return WatchModels.laid(model, id, Vector2(CELL) * FILL / PER_METRE) if model != null else null


## An item's picture in a row.
class Thumb:
	extends PictureSheet.Thumb

	const SIZE := Vector2(CELL) * 0.5

	func _init(item_id := "") -> void:
		super(item_id if ItemDB.has_item(item_id) else "")
		custom_minimum_size = SIZE

	func sheet() -> PictureSheet:
		return ItemPictures.shared(get_tree())
