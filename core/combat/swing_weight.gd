class_name SwingWeight
extends RefCounted
## What a melee weapon's weight does to how fast it can be swung (Caleb's
## call: speed follows weight, momentum, air drag, wind-up and follow-through).
##
## A blow is a weight on the end of an arm. The arm drives it round through
## `DRAW_ARC` into the strike with a steady pull, against the air; the faster
## and heavier it goes, the more it carries, and after the strike the same arm
## has to stop it before it can come back the other way. Two times come out:
## - `draw`: the least wind-up the weapon could honestly show.
## - `carry`: how long its momentum runs on past the strike. No next blow
##   starts sooner (`MeleeWeapon.carry_through`), however fast the button is
##   pressed.
##
## An item gives its `weight` (kg, `CarryLoad.weight_of`, the number on its
## card), `balance` (metres from the hands to where the weight sits, so a
## hammer's head tells more than a spear's shaft) and `face` (square metres
## it pushes through the air). Air is a small thing beside the weight, as it
## is in life: it takes a little speed from a broad head, and helps it stop.
##
## Free of randomness and of the tick, so a server and a client agree.

## The arm itself: how hard it is to turn (kg m2), and the hand's distance
## from the shoulder.
const ARM := 0.35
const ARM_LENGTH := 0.5
## How hard an arm drives a blow, and how hard it can brake one (N m); both
## hands on the grip do `TWO_HANDS` times as much.
const DRIVE := 330.0
const BRAKE := 215.0
const TWO_HANDS := 1.6
## Radians the weapon is driven through into the strike.
const DRAW_ARC := 1.0
## Half the air's density times the drag of a blunt shape.
const AIR := 0.75


## {"draw", "carry", "speed", "momentum"} for a weapon of `kg`: seconds,
## seconds, the weight's own m/s as it strikes, and kg m/s.
static func of(kg: float, balance: float, face: float, two_handed: bool) -> Dictionary:
	var radius := ARM_LENGTH + balance
	var turning := ARM + kg * radius * radius
	var hands := TWO_HANDS if two_handed else 1.0
	var drag := maxf(AIR * face * radius * radius * radius, 0.0001)
	# Driven through the arc: speed squared closes on where the air holds it.
	var spin := sqrt(DRIVE * hands / drag * (1.0 - exp(-2.0 * drag * DRAW_ARC / turning)))
	var brake := BRAKE * hands
	return {
		"draw": 2.0 * DRAW_ARC / spin,
		"carry": turning / sqrt(brake * drag) * atan(spin * sqrt(drag / brake)),
		"speed": spin * radius,
		"momentum": kg * spin * radius,
	}


## The same for the item `id`, from its stats.
static func of_item(id: String) -> Dictionary:
	var stats := ItemDB.item_stats(id)
	var kg := CarryLoad.weight_of(id) if ItemDB.has_tag(id, "melee") else 0.0
	return of(kg, float(stats.get("balance", 0.3)), float(stats.get("face", 0.01)),
			ItemDB.has_tag(id, "two_handed"))
