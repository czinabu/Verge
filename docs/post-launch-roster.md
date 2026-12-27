# Post-launch weapons, vehicles, abilities and artifacts (candidates)

Two new guns were taken out of this list's "later" and are built before launch
(Caleb, 2026-12-25): the Cell Rifle, a Rare rifle that strips armor (built,
DESIGN.md "Gun roles"), and the Skyguard Flak
Launcher, a Rare launcher for fliers (built, the same table).

A written list for later updates, not a build order. Nothing below is built, and
none of it settles an open decision: Caleb picks what ships. Every entry is
data (an `ItemDB` item with tags and stats), so none needs a new class, except
where a row says "needs a mechanic". Ships are in a separate doc and left out.

Stat sketches are relative to the item named, taken from `core/items/item_db.gd`
and the gun table in DESIGN.md "Gun roles". Re-measure with `gun_bench` and
`duel_bench` before any number is believed.

## Where the roster is thin

| Type | Common | Uncommon | Rare | Epic | Relic |
| --- | --- | --- | --- | --- | --- |
| Rifle / AR | Scrap Rifle | Ashfront Carbine | Cell Rifle | none | none |
| SMG | none | Stinger | none | none | none |
| Marksman / sniper | none | none | Longshot DMR | none | none |
| Shotgun | none | none | Breacher | none | none |
| Launcher | none | none | Skyguard Flak Launcher | none | none |
| Sidearm | Service Pistol | Hornet | Warden Hand Cannon | none | none |
| Power weapon | none | none | none | Rail Lance, Helion, Arc Mortar, Storm Cannon | none |
| One-hand melee | Scrap Blade, Gutter Knife | Splitter Axe, Marsh Hookblade | none | none | none |
| Two-hand melee | none | Breaker Hammer, Reed Spear | Arc Blade, Lancer Spear | none | none |
| Ground vehicle | none | Scrapper Bike | Raider Hoverbike, Warden Rover | Bulwark Mech | none |
| Aircraft | none | none | none | Shrike Jet | none |

Findings:

1. **Relic has no weapon or vehicle.** Relic exists only for artifacts and the
   Lattice Shard. Top tier gear is the obvious hole.
2. **Epic firearms are all power weapons**, which are loot-only racks. There is
   no Epic you can buy or craft, and no Epic melee.
3. **Rare has no SMG and one rifle**, and Common has no second primary.
4. **No sniper** (the DMR is a marksman rifle) and no semi-auto/burst rifle.
5. **Melee stops at Rare.** No Rare one-hander, no Epic or Relic anything.
6. **Vehicles have nothing Common**, nothing for water or ice, no light
   wheeled option besides the Scrapper, and no Relic.

Design rule for the additions: each slot below is a sidegrade or a new role,
never a flat upgrade, matching how the Marsh weapons were done.

## Firearms

| Name | Type | Rarity | Role | Stat sketch | Fits |
| --- | --- | --- | --- | --- | --- |
| Rustbucket Revolver | Sidearm | Common | Cheap accurate backup that needs headshots | Pistol 28 dmg, 6 shots, 0.35 s interval, falloff to 70 m; Service Pistol is 22 dmg, 12 shots | Dunes raiders, Ashfront Tide |
| Scrap Scattergun | Shotgun | Common | Starter close option | 6 pellets of 12, 2 shells, break-action reload 2.8 s; Breacher is 8 x 14, 6 shells | Dunes raiders |
| Pipe SMG | SMG | Common | Weak but free close spray | Stinger damage 15, interval 0.08, mag 30, falloff 10 to 24 m | Tide, raiders |
| Legion Marksman Rifle | Semi-auto rifle | Uncommon | Mid range, rewards pacing | 36 dmg, interval 0.22, mag 15, 1.6 head mult, no armor pierce; sits between carbine and DMR | Ashfront Legion (their marksman bot already carries this role) |
| Frostline Bolt Rifle | Sniper | Uncommon | Slow single shot, cold-resistant | 85 dmg, 1.1 s bolt cycle, mag 5, range 260, slow ADS 0.5 s; two body hits drop a mid kit | Frostline Wardens |
| Tide Burst Carbine | Burst rifle | Uncommon | Three-round burst, tight at range | 3 x 20 dmg, 0.05 s inside burst, 0.45 s between; carbine accuracy | Ashfront Tide |
| Marsh Sporegun | Rifle | Uncommon | Sidegrade: poison cloud on hit | 16 dmg, interval 0.14, tags hits with a 4 s damage-over-time, needs a wildlife blueprint | Spore Marsh (craft) |
| Ridgeback LMG | LMG | Rare | Suppression, slow, heavy | 22 dmg, interval 0.075, mag 90, spin-up 0.4 s, move speed x0.85 when firing | Legion heavies, Ashfront |
| Vanguard Battle Rifle | Rifle | Rare | Rifle that beats armor | 34 dmg, 0.16 interval, 0.25 armor pierce, mag 24; carbine plus plate punch | Legion elite |
| Tempest Pump | Shotgun | Rare | Faster but narrower than the Breacher | 6 x 16, 0.55 s pump, tight 3.0 spread, range 32 | Frostline ferals |
| Dune Anti-Material Rifle | Sniper | Rare | Hard counter to vehicles and plates | 140 dmg, 1.6 s cycle, mag 3, 0.6 armor pierce, bonus x2 vs vehicle hulls | Dunes raiders and convoys |
| Basalt Flare Pistol | Sidearm | Rare | Utility: lights a target for squad and burns | 30 dmg plus 3 s burn, 2 shots, long reload | The Rift |
| Warden Autocannon | Heavy rifle | Epic | Craftable top rifle, not a rack drop | 40 dmg, 0.12 interval, mag 30, 0.35 pierce, high recoil; blueprint from a boss | Frostline Heart Warden |
| Gravemaker Rail Sniper | Sniper | Epic | One shot per magazine, long charge | 190 dmg, wall pierce 1, 1.2 s charge, 6 rounds, no beam trail; sits under Rail Lance because it is weaker and buyable | Spire raiders in the Rift |
| Cinder Twin Pistols | Sidearm | Epic | Dual-wield burst, short range | 2 x 18 dmg, 0.09 interval, falloff 8 to 22 m | Ashfront Warlord |
| Leviathan Spine Cannon | Power | Relic | Rift reward, one per outing, kills fliers | 150 dmg bolt, 3 shots, pierce 4, tracks fliers like the Helion but with a lock tone; dropped by the Sky Leviathan | The Rift |
| Heartfire | Rifle | Relic | Prestige, no stat gap over a Carbine but unique behaviour: every kill refunds 3 rounds | Carbine stats, kill refund, Relic skin | Any boss drop |

Needs a mechanic: Sporegun (damage over time, if none exists), Flare Pistol
(burn and light tag), Anti-Material Rifle (vehicle damage multiplier). Others
are pure data.

## Melee

| Name | Type | Rarity | Role | Stat sketch | Fits |
| --- | --- | --- | --- | --- | --- |
| Pipe Club | One-hand | Common | Slow starter alternative to the knife | light 24, heavy 52, reach 2.3, stagger on heavy | Dunes, Tide |
| Scrap Hatchet | One-hand | Common | Throwable chopping tool | light 22, heavy 48; thrown 40 dmg, 2.5 s to recall | Dunes raiders |
| Cutlass | One-hand | Rare | Fast blade with the best parry of any one-hander | light 24, heavy 58, parry window 0.22, riposte after a clean parry | Tide |
| Frost Pick | One-hand | Rare | Guard crush plus slow | like the Splitter Axe (crush 2.0), light hit slows 15% for 2 s | Frostline Wardens |
| Chain Whip | Two-hand | Uncommon | Longest light reach, soft damage | reach 4.4, light 20, heavy 44 pulls the target a step | Dunes |
| Legion Glaive | Two-hand | Rare | Wide arc polearm, crowd control | light 30, heavy 70, reach 3.6, arc 120, slow heavy windup 0.55 | Legion |
| Rift Greatsword | Two-hand | Epic | Highest sustained damage, stamina hungry | light 38, heavy 95, windup 0.3 / 0.65, stamina 22 / 45, parries break on heavy | Rift raiders |
| Warden Maul | Two-hand | Epic | Crowd breaker above the Breaker Hammer | light 52, heavy 110, slam 110 over 7 m, ground pound stuns 1 s | Frostline Engine bosses |
| Twin Fang Daggers | Dual | Epic | Fastest melee, best backstab | light 15 at 0.05 s windup, backstab x2.6, no heavy block | Marsh Lurker blueprint |
| Voltaic Blade | One-hand | Relic | Arc-charged: every third hit chains to a target within 4 m | Arc Blade damage, chain 15, parry window 0.26 | Boss drop |
| Leviathan Tooth | Two-hand | Relic | Rift reward, wide slam leaves a short fire patch | light 34, heavy 90, slam 120 / 7 m, burn 3 s | The Rift |

Needs a mechanic: Chain Whip's pull, Scrap Hatchet's throw, Voltaic chain,
Twin dual wield (the watch and arm already carry one handed items, dual is new).

## Vehicles

| Name | Type | Rarity | Role | Stat sketch | Fits |
| --- | --- | --- | --- | --- | --- |
| Rustwheel Trike | Bike | Common | Starter ground option, everyone gets one | 18 m/s, boost 24, 160 health, one seat, loud; Scrapper is 24 / 32, 220 | Ashfront, Dunes |
| Snowcat Tracker | Tracked | Uncommon | Frostline workhorse, ice-safe, slow | 16 m/s, weight 2.5 (holds thin ice), 400 health, 2 seats, 2 crates | Frostline |
| Marsh Amphibian | Boat-rover | Rare | Crosses water and mud the Warden Rover bogs in | 17 m/s land, 14 m/s water, 600 health, 3 seats | Spore Marsh |
| Skirmish Gunship Bike | Hover | Epic | Front gun on a Raider chassis | Raider stats with a fixed forward gun (mount 30 dmg, 0.1 interval, 120 rounds), 260 health | Legion |
| Strider Scout | Walker | Epic | Lighter, faster mech sidegrade to the Bulwark | 14 m/s, 550 health, no jump-jets cooldown, one cannon, small arms share 0.3 | Rift |
| Rift Wyvern | Aircraft | Epic | Slow gunship that can hover in the Rift's updrafts | 28 m/s, can hover, 600 health, gunner seat, no missiles | The Rift |
| Legion Command Walker | Walker | Relic | Squad-sized mech with shield; the endgame vehicle | 10 m/s, 2,200 health, 3 seats, front arc shield absorbs 1,500 damage then drops for 40 s, 120 s recharge | Ashfront Warlord |
| Leviathan Skiff | Aircraft | Relic | Rift reward, built from Leviathan parts | Shrike stats plus hover and a rear turret, 90 s recharge, one per account recharge | The Rift |

Picked on 2026-12-27 for after launch, in build order (Caleb left the picks to
Claude). Five candidates from the first list were folded into these and the
launch bikes: the Frost Sled is now the Husky (DESIGN.md section 8, "New
machines"), the Reaper Buggy the Dustrunner, the Titan Hauler the Longhorn,
the Siege Crawler the Palisade and the Dune Skiff the Ferry. Speeds are cruise
and boost in m/s; all numbers are first guesses.

| Name | Type | Job | Weakness | Stat sketch | Still needs |
| --- | --- | --- | --- | --- | --- |
| Ferry | Hover deck | An open raft: a driver and three standing passengers who shoot and jet off from it | No cover, stops slowly | 22 / 27, 450 health, 4 crew, crates | Passengers standing on a moving deck |
| Dustrunner | Rover | A two-seat buggy that hits and leaves | Light armor, big open wheels, its gun covers only the rear | 27 / 33, 450 health | A gun held to a rear arc |
| Longhorn | Rover | A six-wheel hauler and moving wall | Slow, a thin rear ramp, no gun | 17 / 21, 1,600 health, 4 crew, 10 crates | Six wheels, a working ramp |
| Swift | Aircraft | A cheap scout, the first step into flying | Unarmed, open cockpit | 32 / 42, 180 health | Slow flight checked |
| Palisade | Walker | Four legs and a cannon that digs in and becomes a wall | Slowest, cannot jump, open from behind | 7 / 10, 1,400 health, fires only dug in and forward | Four-legged walking, a walker's gun |
| Heron | Aircraft | A dropship for a squad; it may hover | Big, slow, loud, no guns of its own | 30 / 38, 700 health, pilot and 4 | Hover, a cabin of passengers |
| Paladin | Walker | A sword-and-shield mech | No ranged weapon, slow swings anyone can parry | 10 / 15, 900 health | Walker-sized melee and its animation |

The Bulwark's cannons and the Shrike's missiles come before any new walker or
armed aircraft.

Needs a mechanic: water driving (Marsh Amphibian), tracked handling, a walker shield, seat-borne artillery, hover on aircraft. The first
batch to ship should be the data-only ones.

## Abilities and artifacts (reorganised, 2 December 2026)

Four lanes, each with one job, so nothing overlaps. This replaces the first
pass at chips and artifacts, and builds on DESIGN.md sections 4 (Gadgets)
and 6 (Artifacts).

| Lane | Job | Rules |
| --- | --- | --- |
| Chips (gadgets) | Your repeatable tactical tool | A plain press on command and a regular cooldown. Pairs with a flight rig or answers one. Always has a visible effect and a counter. Data on `Ability`. |
| Artifacts | A rare, one-time moment | One per outing, one use then gone, held in the hand. Changes a fight in a way no chip can. Earned, never sold. |
| Visors and helmets | Information | Scan, thermal, zoom, threat sense. No chip or artifact gives general reveals. |
| Melee techniques | Weapon identity | Ride on the weapon (counter stance, ground pound, vault and so on). |

### Chips: five roles

Each role has at most two chips at launch of this list. Rarity: a chip
climbs through upgrade tiers (Common to Epic) so it keeps its job; it does
not become a different chip.

| Role | Job | Today | To add |
| --- | --- | --- | --- |
| Mobility | Reposition fast | Phase Step (Rare) | Grapple Line (Rare): hook a surface or wreck, pull yourself on it; pairs with wings |
| Defense | Survive a hit | Kinetic Barrier (Uncommon) | none; a front Snap Shield becomes a Barrier tier |
| Control | Own a space | Shock Pulse (Rare) | Gravity Well (Epic, DESIGN.md): drags fliers and vehicles down and slows them; the anti-air and anti-vehicle counter |
| Support | Help a squad | none | Field Patch (Uncommon): slow heal for you and a nearby squadmate |
| Counter | Answer a threat | none | Later: Flare (breaks heat-seeker locks), Harpoon Tether (drags a flier) |

Launch list: 3 existing plus Gravity Well, Grapple Line, Field Patch.

**Chip feedback (Caleb's calls).** A press on command and a plain cooldown.
- The cooldown shows on the visor (`Visor`) as a ring around the icon with a
  ready chime and glint; with no helmet it shows on the watch. No screen
  overlay.
- Every chip has its own color, sound and body effect that other players
  see, so it can be baited and countered. Simulated from the command, silent
  and invisible on a headless server (`Fx`, `Sfx`).
- Armor reacts while a chip is active (panels, vents, trim lights), the
  same in first and third person. Cosmetic effect skins can come later.
- Per chip: Phase Step leaves an afterimage trail and a landing ripple;
  Barrier is a hex shell that flashes on hits and cracks as it ends; Shock
  Pulse is a ground ring with thrown dust; Field Patch is green motes;
  Gravity Well pulls dust inward; Grapple Line is a visible taut line.

### Artifacts: held, one use

An artifact starts on the watch, spawns into the hand like a toy vehicle
and is used there (Caleb's calls, 1 December 2026).

- **Spawn.** Pick it on the watch carousel; it appears in the dominant
  hand and the weapon holsters. Put away, it folds back to the watch.
- **Use.** A visible action with a readable windup (0.4 to 1.0 s), so it
  can be interrupted. Same model and poses in first and third person.
- **One use, then gone.** It is consumed when used. Use it whenever you
  like; the choice is when to spend it. Replaces the cooldowns the built
  Cloak, Overclock and Bloom have today. An unused one carries home on
  sign-out (decided: Caleb left it to the design, 2 December 2026).
- **Dropped when shot.** Shot while it is in hand and unused, you drop it:
  it lands on the ground unused, and whoever picks it up may use it at
  once. Death drops it in the bag as before.
- **Build.** Data: a `held` stat (model, hand, windup, put-away time).
  New code for the hand spawn, reusing the toy-vehicle watch path and the
  carry poses. The server decides the effect.

Artifact list. Launch list is 6: the four built plus two from the design
doc. The rest is parked.

| Artifact | Tier | Moment it creates | Status |
| --- | --- | --- | --- |
| Time Rewind | Relic | Undo the last 4 s | Built |
| Phase Cloak | Relic | Near-invisible for 6 s | Built, needs single use |
| Overclock Core | Relic | 10 s of no heat, then burnout | Built, needs single use |
| Static Bloom | Relic | Shuts off every rig within 14 m | Built, needs single use |
| Mirror Plate | Epic | Sends the next missile or rail shot back | Launch list (new) |
| Ghost Uplink | Epic | Bank loot from anywhere, with a marker on you | Launch list (new) |
| Tether Anchor, Squad Link, Echo Recorder, Scrap Forge, Holo-Decoys | Rare to Epic | See DESIGN.md section 6 | Parked |
| Second Wind | Relic | Survive one lethal hit once | Parked (moved from chips) |
| Ember Seed, Dead Mans Signal | Rare, Epic | Revive lite, loud last-stand beacon | Parked |

### Parked and cut from the first pass

- Moved to tiers of an existing chip: Phase Step Mk2, Snap Shield, Patch
  Burst (a Field Patch tier), Dash Pad (a Phase Step tier at Common).
- Parked for later chips: Smoke Veil, Rally Beacon.
- Cut because the visor owns information: World Lens, Overwatch Ping, Echo
  Lantern. Cut as a duplicate of Holo-Decoys: Static Decoy.
- Melee techniques stay as the table of five from the weapon list:
  Riposte, Whirl, Chain Pull, Cold Snap, Leap Strike.

## Suggested first release order

1. Common and Uncommon fillers (Revolver, Scattergun, Pipe SMG, Marksman Rifle,
   Pipe Club, Chain Whip, Rustwheel Trike): cheap, fill the empty cells, no new
   systems.
2. Rare diversity (Ridgeback, Vanguard BR, Cutlass, Frost Pick, Dustrunner): each a clear new role.
3. Epic sidegrades and craftables (Warden Maul, Rift Greatsword, Strider Scout,
   Palisade): one Epic per world.
4. Relics last (Spine Cannon, Leviathan Tooth, Command Walker): boss and Rift
   rewards only, so they stay rare.

## Balance guardrails

- Run `gun_bench`, `duel_bench`, `battle_bench` and `race_bench` for anything
  added, and keep each gun's time to kill band in DESIGN.md "Gun roles".
- Every vehicle keeps a weakness and a counter (DESIGN.md section 8), and a
  watch recharge scaled by weight.
- Mastery pays for use, never for leaving alive (CLAUDE.md), so new weapons
  need nothing special.
- Launch holds back rovers, walkers, aircraft and artifacts (`LaunchScope`):
  new items with those tags stay held until the world list opens up.
- Open questions for Caleb: whether a Relic should ever be buyable, whether
  Epic firearms may leave racks (craft from blueprints) and whether dual wield
  is wanted.
