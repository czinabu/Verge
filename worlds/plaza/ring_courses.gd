extends RefCounted
## The Concourse's ring courses (`map.gd` `ring_courses()`; the rules are in
## `core/race/ring_races.gd`): one for each kind of rig, all starting at the
## ring of light on the flight club's roof, and one for bikes, starting on
## the loop road behind it.
##
## Laid out by hand against the towers, bridges, trees and shops, and flown
## by a scripted pilot on everyone's first gear (`tests/ring_courses_tests.gd`,
## which also fails when a ring or the line through them meets anything
## solid). When the city moves, move the rings, give the course a new id (its
## board's laps were flown on the old one) and tape the coach's laps again
## (`tests/ring_record.tscn`).
##
## Each asks for what its rig is best at (DESIGN.md "Ring races and time
## trials"):
##   wings    one long sweep round the whole city, high and low in turn: dive
##            into the low rings, skim, and swoop up to the high ones. Open
##            sky all the way, since wings fold under a roof or a bridge.
##   jetpack  under a skybridge, round the spire and back, short enough for
##            one bar of heat if the dives are used to climb out of.
##   boots    between the apartment blocks, up over a skybridge, along Market
##            Row under its canopy, and home up the club's front.
##   bike     a weave on and off the loop road, on the floor all the way.
##
## Load with `const RINGS := preload("res://worlds/plaza/ring_courses.gd")`.

## Each ring: [its middle, its radius, optionally the way through it].
const COURSES: Array[Dictionary] = [
	{"id": "wings", "title": "WINGS", "kind": "wings", "color": Color(0.25, 0.9, 1.0), "rings": [
		[Vector3(-189, 15.7, -11), 3.2, Vector3.FORWARD],
		[Vector3(-181, 4.8, -72), 4.5], [Vector3(-150, 14, -125), 4.5], [Vector3(-97.5, 4.8, -156), 4.5],
		[Vector3(-36.5, 14, -159.5), 4.5], [Vector3(25, 4.8, -153), 4.5], [Vector3(86.5, 14, -151), 4.5],
		[Vector3(141.5, 4.8, -123.5), 4.5], [Vector3(183, 14, -78.5), 4.5], [Vector3(208.5, 4.8, -22.5), 4.5],
		[Vector3(206.5, 14, 38.5), 4.5], [Vector3(167.5, 4.8, 84.5), 4.5], [Vector3(112, 14, 112), 4.5],
		[Vector3(66, 4.8, 153), 4.5], [Vector3(9.5, 14, 176.5), 4.5], [Vector3(-52, 4.8, 173), 4.5],
		[Vector3(-105, 14, 141.5), 4.5], [Vector3(-153, 4.8, 103), 4.5], [Vector3(-184.5, 14, 50.5), 4.5]]},
	{"id": "jetpack", "title": "JETPACK", "kind": "jetpack", "color": Color(1.0, 0.7, 0.35), "rings": [
		[Vector3(-189, 15.7, -11), 3.2, Vector3.FORWARD],
		[Vector3(-180, 6, -56), 4.5], [Vector3(-142, 12, -102), 4.5],
		[Vector3(-78.5, 6.5, -78.5), 4.5, Vector3(1, 0, 1)], [Vector3(-36, 12, -37), 4.5],
		[Vector3(4, 11.5, -27), 4.5], [Vector3(27, 11.5, 2), 4.5], [Vector3(1, 11.5, 30), 4.5],
		[Vector3(-40, 11.5, 45), 4.5], [Vector3(-78.5, 6.5, 78.5), 4.5, Vector3(-1, 0, 1)],
		[Vector3(-118, 12, 91), 4.5], [Vector3(-166, 9, 77), 4.5], [Vector3(-187.5, 13.5, 36), 4.5]]},
	{"id": "boots", "title": "BOOTS", "kind": "boots", "color": Color(1.0, 0.3, 0.85), "rings": [
		[Vector3(-189, 15.7, -11), 3.2, Vector3.FORWARD],
		[Vector3(-186, 4, -50), 3.2], [Vector3(-166, 2.8, -58), 3.0],
		[Vector3(-148, 2.8, -27), 3.0, Vector3.BACK], [Vector3(-148, 2.8, 27), 3.0, Vector3.BACK],
		[Vector3(-128, 8, 64), 3.0], [Vector3(-90, 18.4, 68), 3.0, Vector3(0.75, 0, 0.66)],
		[Vector3(-70, 18.4, 88), 3.0, Vector3(0.6, 0, 0.8)], [Vector3(-62, 8, 122), 3.0],
		[Vector3(-36, 2.8, 152), 3.0], [Vector3(0, 2.8, 138), 3.0, Vector3.FORWARD], [Vector3(2.4, 2.8, 112), 3.0],
		[Vector3(-2.4, 2.8, 84), 3.0], [Vector3(-2, 2.8, 57), 3.0], [Vector3(-27, 2.8, 45), 3.0],
		[Vector3(-64, 2.8, 21), 3.0], [Vector3(-111, 2.8, 2), 3.0], [Vector3(-146, 4, 3), 3.0],
		[Vector3(-173, 15.2, 12), 3.2, Vector3(-0.9, 0, 0.1)]]},
	{"id": "bike", "title": "BIKE", "kind": "bike", "color": Color(0.6, 1.0, 0.55), "rings": [
		[Vector3(-222, 1.8, 0), 4.5, Vector3.FORWARD],
		[Vector3(-197, 1.8, -83.5), 4.5], [Vector3(-111, 1.8, -111), 4.5], [Vector3(-48.5, 1.8, -158.5), 4.5],
		[Vector3(14.5, 1.8, -138), 4.5], [Vector3(78, 1.8, -146.5), 4.5], [Vector3(158, 1.8, -147.5), 4.5],
		[Vector3(146, 1.8, -80), 4.5, Vector3(0.8, 0, 0.6)], [Vector3(222, 1.8, -7.5), 4.5],
		[Vector3(207.5, 1.8, 59.5), 4.5], [Vector3(133, 1.8, 83), 4.5], [Vector3(83, 1.8, 133), 4.5],
		[Vector3(53, 1.8, 212.5), 4.5], [Vector3(0, 1.8, 222), 4.5], [Vector3(-60, 1.8, 208.5), 4.5],
		[Vector3(-74, 1.8, 145), 4.5], [Vector3(-107.5, 1.8, 107.5), 4.5, Vector3(-1, 0, -1)],
		[Vector3(-148.5, 1.8, 60), 4.5], [Vector3(-210.5, 1.8, 48.5), 4.5]]},
]
