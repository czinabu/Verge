# Post-launch weapons, vehicles, abilities and artifacts (candidates)

A written list for later updates, not a build order. Nothing here is built, and
none of it settles an open decision: Caleb picks what ships. Every entry is
data (an `ItemDB` item with tags and stats), so none needs a new class, except
where a row says "needs a mechanic". Ships are in a separate doc and left out.

Stat sketches are relative to the item named, taken from `core/items/item_db.gd`
and the gun table in DESIGN.md "Gun roles". Re-measure with `gun_bench` and
`duel_bench` before any number is believed.

## Where the roster is thin

| Type | Common | Uncommon | Rare | Epic | Relic |
| --- | --- | --- | --- | --- | --- |
| Rifle / AR | Scrap Rifle | Ashfront Carbine | none | none | none |
| SMG | none | Stinger | none | none | none |
| Marksman / sniper | none | none | Longshot DMR | none | none |
| Shotgun | none | none | Breacher | none | none |
| Sidearm | Service Pistol | Hornet | Warden Hand Cannon | none | none |
| Power weapon | none | none | none | Rail Lance, Helion, Arc Mortar, Storm Cannon | none |
| One-hand melee | Scrap Blade, Gutter Knife | Splitter Axe, Marsh Hookblade | none | none | none |
| Two-hand melee | none | Breaker Hammer, Reed Spear | Arc Blade, Lancer Spear | none | none |
| Ground vehicle | none | Scrapper Bike | Raider Hoverbike, Warden Rover | Bulwark Mech | none |
| Aircraft | none | none | none | Kestrel Jet | none |

Findings:

1. **Relic has no weapon or vehicle.** Relic exists only for artifacts and the
   Lattice Shard. Top tier gear is the obvious hole.
2. **Epic firearms are all power weapons**, which are loot-only racks. There is
   no Epic you can buy or craft, and no Epic melee.
3. **Rare is thin for rifles and SMGs**, and Common has no second primary.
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
| Dune Skiff | Hover-skimmer | Uncommon | Fast over sand, weak on rock | 28 m/s on sand, 18 elsewhere, 180 health, passenger seat, sand grip bonus | Dunes |
| Snowcat Tracker | Tracked | Uncommon | Frostline workhorse, ice-safe, slow | 16 m/s, weight 2.5 (holds thin ice), 400 health, 2 seats, 2 crates | Frostline |
| Frost Sled | Sled-bike | Rare | Slick ground is its home, ignores the 35% ice grip | 27 m/s, grip x1 on snow and ice (others lose 25 to 65%), 190 health | Frostline |
| Reaper Buggy | Rover | Rare | Light scout, fast and open; a cheaper rover | 27 m/s, 450 health, 2 seats plus roof gun, small arms share 0.4 | Dunes raiders |
| Marsh Amphibian | Boat-rover | Rare | Crosses water and mud the Warden Rover bogs in | 17 m/s land, 14 m/s water, 600 health, 3 seats | Spore Marsh |
| Skirmish Gunship Bike | Hover | Epic | Front gun on a Raider chassis | Raider stats with a fixed forward gun (mount 30 dmg, 0.1 interval, 120 rounds), 260 health | Legion |
| Siege Crawler | Walker | Epic | Slow artillery platform, crew of two | 6 m/s, 1,400 health, a mortar seat (Arc Mortar like projectile, 2 s reload), weak flanks | Ashfront, Dunes |
| Strider Scout | Walker | Epic | Lighter, faster mech sidegrade to the Bulwark | 14 m/s, 550 health, no jump-jets cooldown, one cannon, small arms share 0.3 | Rift |
| Rift Wyvern | Aircraft | Epic | Slow gunship that can hover in the Rift's updrafts | 28 m/s, can hover, 600 health, gunner seat, no missiles | The Rift |
| Titan Hauler | Truck | Epic | Moves a whole squad's cargo, trade-off target | 12 m/s, 8 crate points, 1,500 health, 4 seats, weight 8 | Dunes convoys |
| Legion Command Walker | Walker | Relic | Squad-sized mech with shield; the endgame vehicle | 10 m/s, 2,200 health, 3 seats, front arc shield absorbs 1,500 damage then drops for 40 s, 120 s recharge | Ashfront Warlord |
| Leviathan Skiff | Aircraft | Relic | Rift reward, built from Leviathan parts | Kestrel stats plus hover and a rear turret, 90 s recharge, one per account recharge | The Rift |

Needs a mechanic: water driving (Marsh Amphibian), tracked handling, ice grip
exemption, a walker shield, seat-borne artillery, hover on aircraft. The first
batch to ship should be the data-only ones.

## Abilities and artifacts

Today: three ability chips (`chip_barrier` Uncommon, `chip_blink` and
`chip_pulse` Rare, all in `Ability`, effect picked by stats), six melee
techniques that ride on weapons (counter stance, ground pound, guard hook,
shadow step, trip, vault), and four artifacts, all Relic (Time Rewind, Phase
Cloak, Overclock Core, Static Bloom). Gaps: no Common or Epic chip, no
Relic chip, no chip that works with guns or flight, and artifacts have no
tier below Relic, so there is no step up to them.

### Ability chips

| Name | Rarity | Role | Stat sketch | Fits |
| --- | --- | --- | --- | --- |
| Patch Burst | Common | Self heal, short | heal 20 over 3 s, cooldown 30 s, cancels if hit for over 30 | Any |
| Dash Pad | Common | Short sprint burst | +40% speed 1.5 s, cooldown 12 s, stamina 15 | Tide, raiders |
| Snap Shield | Uncommon | Frontal block, no stamina | 3 s, blocks 70% from the front only, cooldown 18 s; Barrier is 60% from all sides, 20 s | Legion |
| Smoke Veil | Uncommon | Cover for a push or sign-out | smoke cloud 6 m for 8 s, cooldown 24 s, blocks bot senses | Frostline Wardens |
| Grapple Line | Rare | Pull to a surface or pull a small target | range 25, pulls you at 20 m/s, cooldown 14 s; needs a hook point | Ashfront ruins, Rift |
| Overwatch Ping | Rare | Squad intel, reveal on hit | marks anyone you shoot for 6 s for your squad, cooldown 20 s | Any |
| Static Decoy | Rare | Body double that draws bot fire | 8 s, 120 health, cooldown 25 s | Any |
| Gravity Well | Epic | Crowd control | 5 m pull for 2 s, 40 damage, cooldown 30 s; Shock Pulse is stagger only | Rift |
| Phase Step Mk2 | Epic | Blink with a short invulnerable frame | 12 m range, cooldown 10 s, 0.2 s hit immunity, loud flash at both ends | Any |
| Rally Beacon | Epic | Squad buff | 8 m aura for 10 s, +15% damage reduction and stamina regen, cooldown 45 s | Squads |
| Second Wind | Relic | Once per life, survive a lethal hit | at 1 health, heal 40% and 1.5 s immunity; the chip burns out | Any |

### Melee techniques (new `ability` values on weapons)

| Name | Weapon fit | Effect |
| --- | --- | --- |
| Riposte | Cutlass, Arc Blade | Parry window opens a free counter heavy on a clean block |
| Whirl | Glaive, Greatsword | Spin hit around you, 60 damage, long recovery |
| Chain Pull | Chain Whip | Yank a target one step in, stagger 0.5 s |
| Cold Snap | Frost Pick | Next hit slows 30% for 3 s |
| Leap Strike | Strider-class weapons | Air-lunge extended with a slam on landing |

### Artifacts

Artifacts stay earned, never sold, one per outing. Proposal: add Rare and
Epic artifacts as lesser versions, so Relic is a prize, not the only tier.

| Name | Rarity | Role | Stat sketch | Fits |
| --- | --- | --- | --- | --- |
| Echo Lantern | Rare | Reveal | shows heat trails of anyone within 25 m for 8 s, cooldown 90 s | Marsh, Frostline |
| Ember Seed | Rare | Self revive lite | at 0 health, return at 25% once per outing | Any |
| Decoy Shell | Rare | Escape | cloak-like decoy for 4 s, you are visible, cooldown 120 s | Raiders |
| Gale Core | Epic | Flight | refunds all rig heat once, plus a 4 s burst climb; Overclock is 10 s of no heat | Rift |
| Tether Stone | Epic | Squad | links you to a squadmate for 15 s, shared damage 50% | Squads |
| Dead Mans Signal | Epic | Last stand | on death, drops a loud beacon and your bag glows for 20 s so squad can recover it | Any |
| Frost Core | Epic | Zone | freezes ground in 8 m for 10 s: slippery for enemies, 35% grip | Frostline |
| Singularity Seed | Relic | Space control | collapses 10 m of space, pulling bodies in, then bursts 120 damage; rare boss drop | Rift |
| World Lens | Relic | Total info | shows every actor within 60 m through walls for 5 s, cooldown 150 s | Any boss drop |
| Warden Heart | Relic | Survival | 8 s of immunity to melee and 50% to bullets, cooldown 180 s | Frostline Heart Warden |

Needs a mechanic: Second Wind (a death hook), Tether Stone (damage link),
World Lens (wall reveal for all), Gravity Well (pull), Grapple Line (hook points).

### Artifacts as held items (Caleb's call, 1 December 2026)

An artifact becomes a physical object that starts on the watch and is
spawned into the hand and used there, the way a toy vehicle is thrown from
the watch. This replaces "one effect on a button"; the stats above still
pick the effect.

- **Spawn.** Pick it on the watch (the same carousel as the toy vehicles).
  It appears in the dominant hand and the weapon holsters, as with a carry.
  Put away, it folds back to the watch. A watch recharge follows each use,
  scaled by weight like vehicles (`watch_recharge`), on top of the artifact's
  own cooldown.
- **Use.** The use is a visible action with the object in hand: lift the
  Rewind lens, crush the Bloom core, raise the Cloak charm. The windup is
  readable, so it can be interrupted and countered. Cancelling puts it away
  with no charge spent.
- **Same in both views.** One model and one pose set, only the camera
  differs (project rule).
- **While held.** It uses a hand, so you cannot shoot or swing and use it
  at once, and the effect has a short windup (0.4 to 1.0 s by artifact).
  Taking damage during the windup interrupts it, unless the artifact says
  otherwise.
- **One use, then gone (Caleb's call).** An artifact is spent when used:
  the object is consumed and does not come back from the watch. Use it
  whenever you like once you have it, so the choice is when to spend it.
  This replaces the cooldowns and charges in the table above (Cloak,
  Overclock and Bloom had cooldowns), so those become single uses; the
  `watch_recharge` wait no longer applies. A used artifact is not lost on
  signing out: only an unused one carries home or drops.
- **Loss.** Being shot while it is in your hand and not yet used makes you
  drop it: it lands on the ground unused and anyone can take it, and
  whoever picks it up may use it at once. Dying drops it in the bag as
  before.
- **Chip tie-in.** Chips stay on a key. Artifacts are the deliberate,
  visible, in-hand tools; chips are the reflexes.
- **Build notes.** Data: a `held` artifact stat (model, hand, windup, put
  away time). Needs new code for the hand spawn, which should reuse the
  vehicle toy path on the watch and the carry poses in
  `docs/systems/bodies-and-animation.md`. Server decides the effect, as now.

### Chip feedback (Caleb's calls, 1 December 2026)

Chips stay simple: a press on command and a plain cooldown. The engagement
comes from feedback, none of it a flat overlay.

- **Cooldown on the helmet display.** The visor (`Visor`, the wearer's
  display) shows each chip's cooldown as a ring around its icon and a ready
  chime and glint when it returns. Helmet-less, the same ring shows on the
  watch. Nothing is drawn as a screen overlay.
- **Effects other players see.** Each chip has its own color, sound and
  body effect, readable from across a street, so it can be baited and
  countered. It is simulated from the command, so it shows the same online.
  Silent and invisible on a headless server (`Fx` and `Sfx` rule).
- **Per chip.** Phase Step: afterimage trail and landing ripple. Kinetic
  Barrier: hex shell that flashes on hits and cracks as it ends. Shock Pulse:
  ground ring, thrown dust and a bass thump. Patch Burst: green motes. Snap
  Shield: a panel unfolding from the forearm. Smoke Veil: lit swirling cloud.
  Gravity Well: dust pulled inward. Second Wind: time-slow flash and a
  heartbeat.
- **Armor reacts** while a chip is active: panels open, vents flare, trim
  lights pulse, the same in first and third person.
- **Cosmetic effect skins** (colors and trails per chip) can be sold later
  through the cosmetics economy.
- **Build notes.** Effect data per chip (color, sound, trail) on the item,
  dressed by `Look` and `Fx`; no gameplay change.

## Suggested first release order

1. Common and Uncommon fillers (Revolver, Scattergun, Pipe SMG, Marksman Rifle,
   Pipe Club, Chain Whip, Rustwheel Trike, Dune Skiff): cheap, fill the empty
   cells, no new systems beyond the Skiff's sand rule.
2. Rare diversity (Ridgeback, Vanguard BR, Cutlass, Frost Pick, Reaper Buggy,
   Frost Sled): each a clear new role.
3. Epic sidegrades and craftables (Warden Maul, Rift Greatsword, Strider Scout,
   Siege Crawler): one Epic per world.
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
