class_name DamageInfo
extends RefCounted
## Describes one hit. Every damage source (guns, melee, slams, the storm) uses
## this so worlds can filter or modify damage in one place.

var amount := 0.0
## The Actor that caused it, or null for world damage.
var source: Node = null
## "bullet", "melee", "slam", "storm", "void", ...
var kind := "bullet"
var position := Vector3.ZERO
## Set by the target's guard: part of the hit was blocked, or all of it parried.
## For melee: the `MeleeWeapon.Dir` the swing comes from, as the attacker sees
## it. Below zero means the hit has no direction.
var direction := -1
## A guard that stops this hit pays this many times the usual stamina.
var guard_mult := 1.0
## How a string of melee blows ended with this one (`MeleeWeapon.ending`, or
## the weapon's own `MeleeWeapon.finish`), "" for any other blow.
var ending := ""
## The finishing blow on a broken guard (`MeleeWeapon.can_finish`).
var finisher := false
## Share of this hit a guard lets through, timed or not (a late cut's
## `MeleeWeapon.late_bite`); a parry still stops it all.
var guard_bite := 0.0
## Share of this hit that goes straight past armor (0 to 1). Blades slip
## between plates, so melee ignores armor (`MeleeWeapon.armor_pierce`).
var armor_pierce := 0.0
## Armor torn off by this hit, as a share of its amount, on top of what the
## armor soaks: a two-handed weapon breaks plates for the guns that follow.
var armor_break := 0.0
## How hard the hit is on plates and on the body under them: each point the
## armor soaks costs it `armor_mult` points, and what gets through does
## `flesh_mult` of itself. 1 and 1 for an ordinary round; an energy bolt
## strips plates and does less to flesh (`Gun.armor_mult`).
var armor_mult := 1.0
var flesh_mult := 1.0
## The item that fired or swung it, or "" (a gun sets it). A blade's guard
## reads its tags to tell small arms from rounds it cannot stop.
var weapon_id := ""
var blocked := false
## Blocked by a guard raised just in time (`MeleeWeapon.timed_window`).
var timed := false
## The hit landed on the target's head.
var headshot := false
## Which of the target's hit zones a shot struck (`HitBody`: "head", "body",
## "limb" or "weak"), or "" for a hit that is not a shot's.
var zone := ""
## Which part of a vehicle's zone it struck (a rover's wheel, `Vehicle.hull_hit`), or -1.
var part := -1
var parried := false
## Set by the target's health: plates soaked part of this hit, and this hit
## was the one that left them empty. The hit marker reads both.
var armored := false
var armor_broke := false


static func make(p_amount: float, p_source: Node, p_kind: String, p_position := Vector3.ZERO) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = p_amount
	info.source = p_source
	info.kind = p_kind
	info.position = p_position
	return info
