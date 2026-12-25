class_name NavTiles
extends RefCounted
## A world's navigation mesh cut into square tiles, so a bot's path search
## looks only at the ground round it (`docs/systems/bots.md`, "Paths").
##
## Godot finds the polygons under a path's two ends by checking every
## polygon of every region in the map, so one path on a map-sized mesh
## costs in proportion to the whole map (Ashfront's 31,000 polygons: about
## 2 ms a path, most of a slow tick's cost). `Raid` cuts each big baked
## mesh into tiles right after `bake_navigation` (`split_all`): one
## `NavigationRegion3D` a tile under the baked region, which is switched
## off and emptied. The tiles share their border vertices exactly, so the map joins
## them edge to edge and a path crosses them as before. A path query then
## names only the tiles round its two ends (`around`), and a lookup of the
## nearest walkable point only the tiles round the point (`closest_point`).
##
## A mesh under `min_polygons` (an arena, a small range) is left whole, and
## a map with no tiles answers every query as before.

## How wide a tile is (metres). Smaller tiles search less ground but make a
## path's tile list longer; 48 m keeps a typical 60 m path to a dozen tiles.
static var tile_size := 48.0
## A baked mesh with fewer polygons than this is left whole.
static var min_polygons := 3000
## Off: meshes are left whole and every query searches the whole map (for
## comparisons, `tests/nav_tiles_tests.gd`).
static var enabled := true

## Tiled meshes by the source mesh's instance id, shared by every raid that
## uses the same baked mesh (a world's maps keep theirs in `_shared`):
## [tile size, { Vector2i: NavigationMesh }].
static var _cut := {}
## The tiles in each navigation map: map RID -> { owner instance id ->
## [tile size, { Vector2i: RID }] }. The owner is the baked region; its
## entry goes once it is freed.
static var _maps := {}


## Works out where bots can walk on what stands under `region`, into `mesh`,
## and gives it to `region` (a map's `bake_navigation`). At once, unless the
## world is going up over many frames (`Raid.going_up`): then only the ground
## is read here and the rest is another thread's, the cutting into tiles
## (`split`) with it, or it held the picture for a second and more. Await it;
## false if the world went meanwhile, and nothing is to be kept of it.
static func bake(region: NavigationRegion3D, mesh: NavigationMesh) -> bool:
	var raid := Raid.of(region)
	if raid == null or not raid.going_up:
		region.navigation_mesh = mesh
		region.bake_navigation_mesh(false)
		return true
	if not await Look.breathe(region):
		return false
	var ground := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, ground, region)
	var tiles: Variant = await Look.off_thread(region, func() -> Dictionary:
		NavigationServer3D.bake_from_source_geometry_data(mesh, ground)
		return _cut_up(mesh) if enabled and mesh.get_polygon_count() >= min_polygons else {},
			Look.spread_dressing, true)
	if tiles == null:
		return false
	if not (tiles as Dictionary).is_empty():
		_cut[mesh.get_instance_id()] = [tile_size, tiles]
	region.navigation_mesh = mesh
	return true


## Cuts every big baked mesh under `root` into tiles (`split`).
static func split_all(root: Node) -> void:
	if not enabled or root == null:
		return
	for node in root.find_children("*", "NavigationRegion3D", true, false):
		if node.has_meta("nav_tile"):
			continue
		split(node as NavigationRegion3D)


## Cuts one region's baked mesh into tiles under it, and switches the
## region itself off. Does nothing to a small mesh or one already cut.
static func split(region: NavigationRegion3D) -> void:
	if not enabled or region == null or not region.is_inside_tree() or not region.enabled:
		return
	var mesh := region.navigation_mesh
	if mesh == null or mesh.get_polygon_count() < min_polygons:
		return
	var tiles := _tiles_of(mesh)
	var map := region.get_navigation_map()
	var rids := {}
	for key: Vector2i in tiles:
		var tile := NavigationRegion3D.new()
		tile.name = "NavTile_%d_%d" % [key.x, key.y]
		tile.set_meta("nav_tile", true)
		tile.navigation_layers = region.navigation_layers
		tile.enter_cost = region.enter_cost
		tile.travel_cost = region.travel_cost
		tile.use_edge_connections = region.use_edge_connections
		tile.navigation_mesh = tiles[key]
		region.add_child(tile)
		# The tile mesh is in the region's own space, as the baked mesh was.
		tile.transform = Transform3D.IDENTITY
		rids[key] = tile.get_rid()
	# Switched off, and emptied on the server: Godot still hooks links and
	# edges to a switched-off region's polygons, so a link (a Rootway's
	# mouth) could land on them and lead nowhere. The node keeps its mesh.
	region.enabled = false
	NavigationServer3D.region_set_navigation_mesh(region.get_rid(), NavigationMesh.new())
	if not _maps.has(map):
		_maps[map] = {}
	(_maps[map] as Dictionary)[region.get_instance_id()] = [float(_cut[mesh.get_instance_id()][0]), rids,
			region.global_transform]


## The tiles of `map` round the box from `a` to `b`, widened by `margin`
## metres: what a path from `a` to `b` searches. Empty (the whole map) when
## the map has no tiles.
static func around(map: RID, a: Vector3, b: Vector3, margin: float) -> Array[RID]:
	var out: Array[RID] = []
	for entry: Array in _entries(map):
		var size: float = entry[0]
		var rids: Dictionary = entry[1]
		var inverse: Transform3D = (entry[2] as Transform3D).affine_inverse()
		var la := inverse * a
		var lb := inverse * b
		var lo := Vector2i(floori((minf(la.x, lb.x) - margin) / size), floori((minf(la.z, lb.z) - margin) / size))
		var hi := Vector2i(floori((maxf(la.x, lb.x) + margin) / size), floori((maxf(la.z, lb.z) + margin) / size))
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var rid: Variant = rids.get(Vector2i(x, z))
				if rid != null:
					out.append(rid)
	return out


## The nearest walkable point to `point`, looking only at the tiles round
## it (the whole map when it has no tiles, or none of them is near).
## Vector3.ZERO when the map has no walkable ground, as
## `NavigationServer3D.map_get_closest_point` answers.
static func closest_point(map: RID, point: Vector3) -> Vector3:
	# The tile the point is over, and its neighbours: a point near a tile's
	# border can be nearest to ground in the next one.
	var near := around(map, point, point, tile_size * 0.5)
	if near.is_empty():
		return NavigationServer3D.map_get_closest_point(map, point)
	var best := Vector3.ZERO
	var best_d := INF
	for rid in near:
		var on := NavigationServer3D.region_get_closest_point(rid, point)
		if on == Vector3.ZERO:
			continue
		var d := on.distance_squared_to(point)
		if d < best_d:
			best_d = d
			best = on
	return best


## Whether every tile of `map` has reached the navigation server and the
## map has joined it: a point on each tile is a point of the map, on a tile
## of a world that still stands. Tiles are built off the main thread, one by
## one, and the map after them, so on a slow machine a path or a lookup made
## just after the bake can miss some, or find the world before this one's
## (the game copes: a bot walks straight meanwhile). For tests: it asks the
## whole map twice a tile, so it is not cheap. True for a map with no tiles
## once the map is ready.
static func landed(map: RID) -> bool:
	if NavigationServer3D.map_get_iteration_id(map) <= 0:
		return false
	var standing := {}
	for entry: Array in _entries(map):
		for rid: RID in (entry[1] as Dictionary).values():
			standing[rid] = true
	for rid: RID in standing:
		if NavigationServer3D.region_get_iteration_id(rid) <= 0:
			return false
		var on := NavigationServer3D.region_get_random_point(rid, 0xFFFFFFFF, false)
		if on == Vector3.ZERO or NavigationServer3D.map_get_closest_point(map, on).distance_to(on) > 0.05 \
				or not standing.has(NavigationServer3D.map_get_closest_point_owner(map, on)):
			return false
	return true


## Whether `map` has tiles.
static func has_tiles(map: RID) -> bool:
	return not _entries(map).is_empty()


static func _entries(map: RID) -> Array:
	var regions: Variant = _maps.get(map)
	if regions == null:
		return []
	var out := []
	for id: int in (regions as Dictionary).keys():
		if not is_instance_id_valid(id):
			(regions as Dictionary).erase(id)
			continue
		out.append(regions[id])
	if (regions as Dictionary).is_empty():
		_maps.erase(map)
	return out


## The baked mesh cut into tiles (`_cut_up`), once for every raid that uses it.
static func _tiles_of(mesh: NavigationMesh) -> Dictionary:
	var key_id := mesh.get_instance_id()
	var cached: Variant = _cut.get(key_id)
	if cached != null and is_equal_approx(float(cached[0]), tile_size):
		return cached[1]
	var tiles := _cut_up(mesh)
	_cut[key_id] = [tile_size, tiles]
	return tiles


## Each polygon goes to the tile its middle is over, with its own copy of the
## vertices it uses (so tiles meet on exactly the same border points).
static func _cut_up(mesh: NavigationMesh) -> Dictionary:
	var vertices := mesh.vertices
	var groups := {}
	for i in mesh.get_polygon_count():
		var polygon := mesh.get_polygon(i)
		var middle := Vector3.ZERO
		for v in polygon:
			middle += vertices[v]
		middle /= float(polygon.size())
		var key := Vector2i(floori(middle.x / tile_size), floori(middle.z / tile_size))
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(polygon)
	var tiles := {}
	for key: Vector2i in groups:
		var tile := NavigationMesh.new()
		tile.cell_size = mesh.cell_size
		tile.cell_height = mesh.cell_height
		tile.agent_radius = mesh.agent_radius
		tile.agent_height = mesh.agent_height
		var index := {}
		var own := PackedVector3Array()
		var polygons := []
		for polygon: PackedInt32Array in groups[key]:
			var mapped := PackedInt32Array()
			for v in polygon:
				if not index.has(v):
					index[v] = own.size()
					own.append(vertices[v])
				mapped.append(int(index[v]))
			polygons.append(mapped)
		tile.vertices = own
		for mapped: PackedInt32Array in polygons:
			tile.add_polygon(mapped)
		tiles[key] = tile
	return tiles
