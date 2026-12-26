class_name Combat
extends RefCounted
## The single entry point for dealing damage.
## It asks the current world whether the hit is allowed, so PvP rules,
## friendly fire and safe zones are decided by the world, not by weapons.

## False on a client of an online raid. Hits are then decided by the server
## and arrive as health updates, so nothing is dealt here.
static var authoritative := true
## Lag compensation, set by an online server (`NetSession`). Called with an
## attacker, it returns where the other actors were on that attacker's screen
## when they attacked, as {Actor: Vector3}. Empty means "where they are now".
static var rewind := Callable()


## True when `a` and `b` stand on one side: clanmates, a player signed on
## with the other's army, or two bots of one faction (every player is a side
## of their own).
static func same_side(a: Actor, b: Actor) -> bool:
	if a.clan != "" and a.clan == b.clan:
		return true
	if a.allegiance != "" and b.faction == a.allegiance:
		return true
	if b.allegiance != "" and a.faction == b.allegiance:
		return true
	return not BotBrain.is_person(a) and not BotBrain.is_person(b) and a.faction == b.faction


static func deal(target: Object, info: DamageInfo) -> bool:
	if target is Node and (target as Node).is_in_group("vehicles"):
		return _deal_vehicle(target as Node, info)
	var actor := target as Actor
	if actor == null or actor.is_dead or not authoritative:
		return false
	# Rules come from the raid the target stands in, and a hit never crosses
	# from one raid into another.
	var world := Worlds.of(actor)
	if world and (world.safe_zone or not world.can_damage(info.source, actor, info)):
		return false
	# At home nobody hurts anyone, but in the sparring room (`HomeBase.can_damage`).
	var home := HomeBase.of(actor) if world == null else null
	if home != null and not home.can_damage(info.source, actor):
		return false
	if info.source is Node and Raid.of(info.source) != null and not Raid.together(info.source, actor):
		return false
	# Clanmates stand together: no friendly fire.
	var mate := info.source as Actor
	if mate and is_instance_valid(mate) and mate != actor and mate.clan != "" and mate.clan == actor.clan:
		return false
	# An army never hurts a player signed on with it (DESIGN.md "Army
	# contracts"). The other way round is allowed: it is a betrayal
	# (`Raid._on_army_hurt`).
	if mate and is_instance_valid(mate) and actor.allegiance != "" and mate.faction == actor.allegiance:
		return false
	# Attacking gives up your own drop-in protection, and nothing gets
	# through someone else's.
	var striker := info.source as Actor
	if striker and is_instance_valid(striker):
		striker.protected_left = 0.0
	if actor.protected_left > 0.0:
		return false
	# DEV MODE: god mode (`Raid.dev_cheats`).
	if actor.dev_invulnerable or actor.submerged:
		return false
	actor.modify_incoming(info)
	if info.amount > 0.0:
		actor.health.apply_damage(info)
	var attacker := info.source as Actor
	if attacker and is_instance_valid(attacker):
		attacker.hit_confirmed.emit(actor, info, actor.is_dead)
		if attacker != actor:
			actor.visor.note_hit_from(attacker.global_position)
	return true


## A hit on a vehicle (`Vehicle.take_hit`). The world's rules are asked
## about its rider (whoever's machine it is, the same as hurting them), or
## about the vehicle itself when nobody rides it; a rider's drop-in
## protection and a clan's shield it too, and nobody hurts their own ride.
static func _deal_vehicle(vehicle: Node, info: DamageInfo) -> bool:
	if not authoritative or not vehicle.call("can_be_hurt"):
		return false
	if Raid.of(vehicle) == null:
		return false
	var crew: Array[Actor] = []
	for one: Variant in [vehicle.get("rider")] + (vehicle.get("passengers") as Array):
		if one != null and is_instance_valid(one) and not (one as Actor).is_dead:
			crew.append(one)
	var world := Worlds.of(vehicle)
	var stand_in: Node = crew[0] if not crew.is_empty() else vehicle
	if world and (world.safe_zone or not world.can_damage(info.source, stand_in, info)):
		return false
	if info.source is Node and Raid.of(info.source) != null and not Raid.together(info.source, vehicle):
		return false
	var striker := info.source as Actor
	for one in crew:
		if one == striker or one.protected_left > 0.0:
			return false
		if striker and is_instance_valid(striker) and striker.clan != "" and striker.clan == one.clan:
			return false
	if striker and is_instance_valid(striker):
		striker.protected_left = 0.0
	return bool(vehicle.call("take_hit", info))


## `source` made a noise at `at` heard `radius` metres away: every other actor
## in its raid within that range is told (`Actor.heard`). Only a person's
## noise counts (a bot has a "Brain"), so bot battles never pull patrols
## about. Guns make noise when they fire; melee never calls this, which is
## what makes a blade kill silent. Authority only: hearing changes what bots do.
static func noise(source: Actor, at: Vector3, radius: float) -> void:
	if source == null or radius <= 0.0 or not authoritative or not source.is_inside_tree():
		return
	if source.get_node_or_null("Brain") is BotBrain:
		return
	var reach := radius * radius
	# Nearest first: only the nearest few bots go to look (`BotBrain.noise_lookers`).
	var near: Array[Actor] = []
	for node: Variant in ActorIndex.near(source.get_tree(), at, radius):
		var other := node as Actor
		if other == null or other == source or other.is_dead:
			continue
		if other.global_position.distance_squared_to(at) > reach or not Raid.together(source, other):
			continue
		near.append(other)
	near.sort_custom(func(a: Actor, b: Actor) -> bool:
		return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for other in near:
		other.heard.emit(at, source)


## True when a hit from `trace` landed on an actor's head: in its "head"
## zone (`HitBody`), where the shooter saw it.
static func is_headshot(hit: Dictionary) -> bool:
	if hit.is_empty() or not hit.get("collider") is Actor:
		return false
	return hit.get("zone", "") == "head"


## Where `attacker` saw the other actors, as {Actor: Vector3}. Attacks look up
## a target with `seen.get(target, target.global_position)`, so a player on a
## slow connection hits what was on their screen, not what the server has
## moved on to. Empty offline, for bots, and with no delay to make up.
static func positions_seen_by(attacker: Actor) -> Dictionary:
	if attacker == null:
		return {}
	# The attacker's own raid first: a server may run more than one.
	var raid := Raid.of(attacker)
	var source := raid.rewind if raid != null and raid.rewind.is_valid() else rewind
	if not source.is_valid():
		return {}
	var seen: Variant = source.call(attacker)
	return seen if seen is Dictionary else {}


## Traces a shot from `from` to `to` by `shooter`. Returns {"position",
## "collider", "normal"} for the first thing hit, with "feet" (where a hit
## actor stood) and "zone" (the `HitBody` zone it struck: "head", "body",
## "limb" or "weak") for an actor, or an empty Dictionary for a miss. Actors
## are hit where the shooter saw them (`positions_seen_by`), on the shapes
## of their models (`HitBody`), not their capsules. Actors in `ignore`
## (a round's bodies already pierced) are passed through.
static func trace(shooter: Actor, from: Vector3, to: Vector3, ignore: Array = []) -> Dictionary:
	var seen := positions_seen_by(shooter)
	if seen.is_empty():
		return sweep(shooter, from, to, shooter, ignore)
	# Rewound bodies cannot be moved inside the physics engine for one query,
	# so walls come from the engine and bodies are tested where they were.
	var space := shooter.get_world_3d().direct_space_state
	var result := {}
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Actor.LAYER_WORLD))
	if not wall.is_empty():
		to = wall.position
		result = {"position": wall.position, "collider": wall.collider, "normal": wall.normal}
	var nearest := from.distance_to(to)
	var hull := vehicle_hit(shooter, from, to, shooter, seen)
	if not hull.is_empty() and hull.distance < nearest:
		nearest = hull.distance
		result = hull
	for node in shooter.get_tree().get_nodes_in_group("actors"):
		var other := node as Actor
		if other == null or other == shooter or other.is_dead or not Raid.together(shooter, other) or other in ignore:
			continue
		var at: Vector3 = seen.get(other, other.global_position)
		var bound := HitBody.bounds(other)
		var centre: Vector3 = at + Basis(Vector3.UP, other.global_rotation.y) * (bound[0] as Vector3)
		if Geometry3D.get_closest_point_to_segment(centre, from, to).distance_to(centre) > bound[1]:
			continue
		var hit := HitBody.ray(other, from, to, at)
		if hit.is_empty() or hit["distance"] >= nearest:
			continue
		nearest = hit["distance"]
		result = {"position": hit["position"], "collider": other, "feet": at, "zone": hit["zone"],
				"normal": -(to - from).normalized()}
	return result


## The first thing on the segment `from`-`to` as bodies stand now: walls
## from the physics engine, bodies on their hit zones (found by their
## `HitBody.HitArea`, then tested shape by shape). The same answer as
## `trace` without lag compensation, for anything that is not a shooter's
## aim: a flying round, a crosshair, a beam. `space_of` gives the world and
## `skip` (an actor, or null) is never hit, nor any actor in `ignore`.
static func sweep(space_of: Node3D, from: Vector3, to: Vector3, skip: Actor = null, ignore: Array = []) -> Dictionary:
	if not space_of.is_inside_tree():
		return {}
	var space := space_of.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, Actor.LAYER_WORLD | Actor.LAYER_HITS)
	query.collide_with_areas = true
	# Shot from inside a big body's ball still finds it.
	query.hit_from_inside = true
	var exclude: Array[RID] = []
	if skip != null and is_instance_valid(skip):
		exclude.append(skip.get_rid())
		if skip.hit_area() != null:
			exclude.append(skip.hit_area().get_rid())
	for other: Variant in ignore:
		if other is Actor and is_instance_valid(other) and (other as Actor).hit_area() != null:
			exclude.append((other as Actor).hit_area().get_rid())
	var best := vehicle_hit(space_of, from, to, skip)
	var best_d: float = best.distance if not best.is_empty() else INF
	# Each ball the ray passes is tested and set aside, nearest first, until
	# a wall or a struck zone is nearer than the next ball.
	for i in 24:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var d := from.distance_to(hit.position)
		if d >= best_d:
			break
		var area := hit.collider as HitBody.HitArea
		if area == null:
			return {"position": hit.position, "collider": hit.collider, "normal": hit.normal}
		exclude.append(hit.rid)
		var other := area.actor
		if other == null or not is_instance_valid(other) or other.is_dead:
			continue
		var struck := HitBody.ray(other, from, to)
		if struck.is_empty() or struck["distance"] >= best_d:
			continue
		best_d = struck["distance"]
		best = {"position": struck["position"], "collider": other, "feet": other.global_position,
				"zone": struck["zone"], "normal": -(to - from).normalized()}
	return best


## The nearest vehicle hull on the segment `from`-`to` (`Vehicle.hull_hit`)
## in `space_of`'s raid, as a hit with "collider" the vehicle, "zone" and
## "part" (a wheel), "distance", or {}. The ride `skip` sits on is passed
## through; with `seen` (lag compensation) a ridden vehicle is struck where
## the shooter saw its rider. An airship is never struck: its weak spots are.
static func vehicle_hit(space_of: Node, from: Vector3, to: Vector3, skip: Actor = null, seen := {}) -> Dictionary:
	if not space_of.is_inside_tree():
		return {}
	var own: Node = skip.vehicle if skip != null and is_instance_valid(skip) else null
	var best := {}
	var best_d := INF
	for node in space_of.get_tree().get_nodes_in_group("vehicles"):
		if node == own or not node is Node3D or bool(node.get("floats")) or float(node.get("max_health")) <= 0.0:
			continue
		if not Raid.together(space_of, node):
			continue
		var shift := Vector3.ZERO
		var rider: Variant = node.get("rider")
		if not seen.is_empty() and rider != null and is_instance_valid(rider) and seen.has(rider):
			shift = (seen[rider] as Vector3) - (rider as Actor).global_position
		var centre := (node as Node3D).global_position + shift
		if Geometry3D.get_closest_point_to_segment(centre, from, to).distance_to(centre) > float(node.call("hull_reach")):
			continue
		var hit: Dictionary = node.call("hull_hit", from, to, shift)
		if hit.is_empty() or hit.distance >= best_d:
			continue
		best_d = hit.distance
		best = {"position": hit.position, "collider": node, "zone": hit.zone, "part": hit.wheel,
				"distance": hit.distance, "normal": -(to - from).normalized()}
	return best


## Where the segment `from`-`to` enters an actor body standing at `feet`,
## `height` tall (`Actor.body_height`: lower while crouched) and `radius`
## wide (`Actor.body_radius`), as [point], or [] if it misses.
static func capsule_entry(from: Vector3, to: Vector3, feet: Vector3, height := Actor.BODY_HEIGHT,
		radius := Actor.BODY_RADIUS) -> Array:
	var half := maxf(height * 0.5 - radius, 0.0)
	var center := feet + Vector3(0.0, height * 0.5, 0.0)
	var closest := Geometry3D.get_closest_points_between_segments(from, to,
			center - Vector3(0.0, half, 0.0), center + Vector3(0.0, half, 0.0))
	if closest[0].distance_to(closest[1]) > radius:
		return []
	# The ball around the nearest point of the body's spine gives the entry.
	var enter := Geometry3D.segment_intersects_sphere(from, to, closest[1], radius)
	return [enter[0] if not enter.is_empty() else from]
