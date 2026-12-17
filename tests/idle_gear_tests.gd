extends RefCounted
## A write to an unchanged parent transform still dirties its descendants.
## Count notifications on real gear, with animation stopped between checks.

class Counter extends Node3D:
	var count := 0

	func _ready() -> void:
		set_notify_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			count += 1

	static func watch(parent: Node3D) -> Counter:
		var counter := Counter.new()
		parent.add_child(counter)
		counter.force_update_transform()
		counter.count = 0
		return counter

	func unchanged() -> bool:
		force_update_transform()
		return count == 0


static func run(t: Node) -> void:
	var was_on := Look.enabled
	Look.enabled = true
	var actor := Actor.new()
	t.add_child(actor)
	actor.set_physics_process(false)
	Loadout.equip(actor, ["rifle_scrap", "visor_scav"])
	Loadout.arrive_unarmed(actor)
	Look.dress_actor_now(actor)
	await t.frames(5)
	var skin := actor.get_node("Skin")
	var gun := actor.weapons[0] as Gun
	var held := gun.visual.get_node("Model") as Node3D
	var sling: Node3D = skin._stowed[gun].get_node("Part")
	var fill: MeshInstance3D = skin._vitals.find_child("Fill", true, false)
	skin._update_glide(0.0)
	skin._carry_moving()
	skin._update_stowed()
	gun.tick(0.016)
	var body_watch := Counter.watch(skin)
	var gun_watch := Counter.watch(gun.visual)
	var held_watch := Counter.watch(held)
	var sling_watch := Counter.watch(sling)
	var fill_watch := Counter.watch(fill)
	skin._carry_moving()
	t.check(held_watch.unchanged(), "resting weapon model stays put")
	gun.tick(0.016)
	t.check(gun_watch.unchanged(), "settled recoil leaves the gun alone")
	skin._update_stowed()
	t.check(sling_watch.unchanged(), "idle sling stays put")
	skin._update_vitals()
	t.check(fill_watch.unchanged(), "steady health leaves the visor strip alone")
	skin._update_glide(0.0)
	t.check(body_watch.unchanged(), "a steady attitude leaves the skin root alone")
	gun.visual.position.z = 0.04
	gun.visual.rotation.x = 0.1
	gun.tick(0.016)
	t.check(gun.visual.position.z == 0.0 and gun.visual.rotation.x == 0.0, "dressed recoil still resets")
	var rest := sling.position
	skin.locomotion.ride_weight = 1.0
	skin._update_stowed()
	var lifted := (sling.get_meta("bone_at") as Transform3D).basis * (sling.position - rest)
	t.check(lifted.is_equal_approx(Vector3.UP * skin.ride_sling_lift), "the sling clears a seat")
	skin.locomotion.ride_weight = 0.0
	skin._update_stowed()
	t.check(sling.position.is_equal_approx(rest), "the sling settles back at the fitted offset")
	actor.health.health = actor.health.max_health * 0.5
	skin._update_vitals()
	t.check(is_equal_approx(fill.scale.x, 0.5), "the visor strip still follows health")
	var mat := fill.material_override as StandardMaterial3D
	actor.health.health = actor.health.max_health * 0.1
	skin._update_vitals()
	t.check(mat.emission == Color(1.0, 0.25, 0.15) and mat.emission_enabled, "low health still lights the warning")
	actor.health.health = actor.health.max_health
	skin._update_vitals()
	t.check(mat.emission == actor.visor.glass_color and is_equal_approx(mat.emission_energy_multiplier, 1.8),
			"recovery restores the visor colour and steady light")
	held.position.x += 0.1
	skin._carry_moving()
	t.check(held.transform == held.get_meta("held_at"), "a displaced weapon returns to its grip")
	var attitude: Transform3D = skin.transform
	skin.position.y += 0.1
	body_watch.force_update_transform()
	body_watch.count = 0
	skin._update_glide(0.0)
	t.check(not body_watch.unchanged() and skin.transform == attitude, "a changed skin transform still propagates")
	actor.queue_free()
	Look.enabled = was_on
	await t.frames(2)
