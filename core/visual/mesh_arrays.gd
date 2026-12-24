class_name MeshArrays
extends RefCounted
## A mesh's surface arrays, read from the renderer once and kept (view
## only). `Mesh.surface_get_arrays` copies the surface back from the
## graphics card and waits for it, which stalls the frame, and with a
## separate render thread stalls it every time; the same body parts, worn
## pieces and kit models are read again on every spawn and every baked
## pose. Read through here instead, and treat what comes back as read-only:
## it is shared with every other caller (copy it before changing it).
##
## A mesh whose surfaces change (`Resource.changed`, which `ArrayMesh`
## sends when surfaces are added or cleared) is dropped and read afresh.
## Entries for meshes that are gone are swept out as the cache grows, so an
## endless session that keeps building bodies does not keep every one.

const GearShapes := preload("res://core/visual/gear_shapes.gd")

## "instance id:surface" -> [WeakRef to the mesh, arrays].
static var _cache := {}
## Meshes already watched for changes, by instance id.
static var _watched := {}
## The size at which the cache is next swept of meshes that are gone.
static var _sweep_at := 256


## Surface `s` of `mesh`'s arrays (`Mesh.surface_get_arrays`), shared.
static func of(mesh: Mesh, s: int) -> Array:
	var id := mesh.get_instance_id()
	var key := "%d:%d" % [id, s]
	var entry: Variant = _cache.get(key)
	if entry != null and (entry[0] as WeakRef).get_ref() == mesh:
		return entry[1]
	# What is kept is the finished surface, not the one drawn till a worker has it.
	GearShapes.settle(mesh)
	var arrays := mesh.surface_get_arrays(s)
	_keep(mesh, s, arrays)
	return arrays


## Hands `of` the arrays a surface was just made from (after
## `add_surface_from_arrays`), so a mesh built in code is never read back.
## `arrays` is shared from then on: never change it.
static func keep(mesh: Mesh, s: int, arrays: Array) -> void:
	_keep(mesh, s, arrays)


static func _keep(mesh: Mesh, s: int, arrays: Array) -> void:
	var id := mesh.get_instance_id()
	_cache["%d:%d" % [id, s]] = [weakref(mesh), arrays]
	if not _watched.has(id):
		_watched[id] = true
		mesh.changed.connect(_forget.bind(id), CONNECT_ONE_SHOT)
	if _cache.size() >= _sweep_at:
		_sweep()


## How many surfaces are kept (for checks).
static func size() -> int:
	return _cache.size()


static func _forget(id: int) -> void:
	_watched.erase(id)
	var prefix := "%d:" % id
	for key: String in _cache.keys():
		if key.begins_with(prefix):
			_cache.erase(key)


static func _sweep() -> void:
	for key: String in _cache.keys():
		if (_cache[key][0] as WeakRef).get_ref() == null:
			_cache.erase(key)
			_watched.erase(int(key.get_slice(":", 0)))
	_sweep_at = maxi(256, _cache.size() * 2)
