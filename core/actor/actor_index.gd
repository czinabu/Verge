class_name ActorIndex
extends RefCounted
## Every actor in the tree sorted into a flat grid of cells, so a search
## for who is near a point looks at the few cells round it instead of every
## actor in the world. A battle's bots each look for a target, a scent or a
## crowd a few times a second, and a scan of the whole "actors" group for
## each of those grows with the square of the bodies in it: 150 bots and 32
## players on a server is tens of thousands of distance checks a tick.
##
## Built once per tick (or drawn frame) on the first ask and thrown away on
## the next, so it is never out of date by more than what bodies move in
## one tick. `near` hands back everyone in the cells a ball of `radius`
## (plus `SLACK`) touches, in the group's own order: callers keep their own
## exact distance checks and tie breaks, so a search finds what a scan of
## the whole group would have found. An actor entering or leaving the tree
## rebuilds it at the next ask (`Actor._enter_tree`, `_exit_tree`).
##
## Only for searches by where bodies stand now. Lag compensation's rewound
## positions (`Combat.sweep`'s `seen`) still scan the group.

## Metres a cell is across: about half a bot's sight, so a target search
## looks at a handful of cells.
const CELL := 24.0
## Metres added to every search, for bodies that moved since the build in
## the same tick (a thinned bot's long step, a fast vehicle's rider).
const SLACK := 6.0
## Off, `near` returns the whole group: for before-and-after comparisons.
static var enabled := true

static var _cells := {}
static var _all: Array = []
static var _tree_id := 0
static var _physics_frame := -1
static var _process_frame := -1
## Bumped when an actor enters or leaves the tree (`changed`).
static var _version := 0
static var _built_version := -1


## Says the group changed: the next ask rebuilds.
static func changed() -> void:
	_version += 1


## The actors standing within about `radius` of `at` (never fewer than
## that), in the "actors" group's order. Read-only: do not change it.
static func near(tree: SceneTree, at: Vector3, radius: float) -> Array:
	_refresh(tree)
	if not enabled or radius == INF:
		return _all
	var reach := radius + SLACK
	var lo := _cell_of(at - Vector3(reach, 0.0, reach))
	var hi := _cell_of(at + Vector3(reach, 0.0, reach))
	if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) > _cells.size():
		# A search wider than the field: every cell is cheaper as the list.
		return _all
	var found := []
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell: Variant = _cells.get(Vector2i(x, z))
			if cell != null:
				found.append_array(cell)
	if found.is_empty():
		return []
	# Back into the group's order, so ties fall as a full scan's would.
	found.sort()
	var out := []
	out.resize(found.size())
	for i in found.size():
		out[i] = _all[found[i]]
	return out


static func _cell_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


static func _refresh(tree: SceneTree) -> void:
	var physics := Engine.get_physics_frames()
	var process := Engine.get_process_frames()
	if physics == _physics_frame and process == _process_frame and _built_version == _version \
			and _tree_id == tree.get_instance_id():
		return
	_physics_frame = physics
	_process_frame = process
	_built_version = _version
	_tree_id = tree.get_instance_id()
	_all = tree.get_nodes_in_group("actors")
	_cells.clear()
	for i in _all.size():
		var node: Variant = _all[i]
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var key := _cell_of((node as Node3D).global_position)
		var cell: Variant = _cells.get(key)
		if cell == null:
			_cells[key] = [i]
		else:
			(cell as Array).append(i)
