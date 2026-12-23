# Verge workboard

The one shared status page for everyone building Verge. The AIs cannot see each other, so this file is how they stay aware of each other's work. Paste it into a new ChatGPT or Gemini chat (or keep a copy in their Project files) before asking for anything, and bring results back to Claude so they get logged here.

**Who does what.** Claude (builder, owns the repo): gameplay, netcode, animation, Godot integration, tests, PRs, performance, importing and fixing outside assets, and writing the prompts for the other two. ChatGPT (GPT-6.3 Astra): key art only, as a Blender Python script that exports a `.glb`, plus reviews of short gameplay clips (one question per clip). Gemini (4 Neon): concept art, reference images, art briefs, lore, item and dialogue drafts, quick Godot questions, long-document reading. Codex: stopped as of 2026-12-17; its work was handed to Claude (see below).

**Last updated:** 2026-12-23. Keep it to about one page; one line per entry, newest first, dated.

## In progress (Claude)

- 2026-12-23: No more text hanging in the air by the base's items (Caleb's pick): names printed on small plates fixed to what holds each item, and the card about the item you aim at opens beside it, never over it. Rules in `docs/systems/home-base.md` "Names and cards", checked by `tests/item_tags_tests.gd`, seen with `--item-tags-only`. Pictures in the project folder `base/floating-text/`.
- 2026-12-23: Base rooms easy to use (Caleb's ask): every style and hub shape measured for reach, walking room and overlaps, and the ones that failed rearranged (heavies and lifted vehicles hung too high to aim at with ease, price posts and packs stood behind other things). Rules in `docs/systems/home-base.md` "Room to use it", checked by `tests/base_layouts_tests.gd`; floor plans in the project folder `base/layouts/`. PR #722, merged.
- 2026-12-23: Home base polish pass (Caleb's ask): clean steel, lit doorways in each room's colour, bigger signs, a rack that shows its empty places, readable war table and world screens, marks and names in their place. Rules in `docs/systems/home-base.md` "The finish of a room"; pictures in the project folder `base/polish/`.
- 2026-12-23: Long guns held clear of the arm (Caleb circled the stock running through it) and aimed facing the target with the head up, not side-on: new carries and sights stance in `ActionPose`, checked by `tests/gun_fit_tests.gd`, seen with `--gun-fit-only`. Pictures in the project folder `animation/gun-fit/`. (Claude).
- 2026-12-23: The off hand stays on a gun all the way up to the eye (the thumb sank into the shotgun's pump for three frames, `hand_clear` red on main). (Claude).
- 2026-12-23: The other five helmets (Scav, Spotter, Seeker, Warden, Ember) in new looks to suit the new armor, from Caleb's picks of Gemini's pictures, with the light bar and lamp built in (`tests/helmet_models_tests.gd`). PR #721. Rules in `docs/systems/gear.md`; pictures in the project folder `helmet-redesign/`.
- 2026-12-23: Smoother enemy melee: all ten beast kinds draw back and strike with the whole body (standing, most showed nothing at all), and swordsmen and the knife runner no longer snap their wrists round mid-blow; the player's sword cuts share the fix. Timing and damage unchanged. Rules in `docs/systems/melee.md`; film in the project folder `animation/enemy-melee/`. PR #710.
- 2026-12-23: Armor redesigned to fit (Caleb's pick from Gemini's two looks): light and medium frames are plate carriers with angular plates and buckled straps, heavy ones hard shells, all laid close on the body on all four builds (`tests/armor_fit_tests.gd`), PR #708. Rules in `docs/systems/gear.md`; pictures in the project folder `armor-redesign/`.
- 2026-12-23: Hits keep your turn, clear warnings (Caleb's pick from the melee duel review, ranks 1 and 2): whoever lands a clean blow can press on with every weapon, and light, heavy and unblockable blows each look and sound different on the attacker instead of a yellow line on the screen. Rules in `docs/systems/melee.md`; pictures in the project folder `melee-duel-review/built/`.
- 2026-12-23: Parries and footwork (melee duel review, ranks 3 and 4): a guard raised too early only blocks, one parry earns one strong answer and never a kill from full health, and between two blades backing away is slower, a heavy keeps after you and a miss leaves the guard down a moment. Rules in `docs/systems/melee.md`. Combos (rank 5) come next (Claude).
- 2026-12-23: Armor that shows its hits, PR #703, merged (Caleb's pick from the armor review): plate and padding sounds, a break everyone near sees and hears, a visor stutter for the wearer, and marks, worn edges and ruined plates. Rules in `docs/systems/gear.md`; pictures in the project folder `armor-review-2026-12/built/`.
- 2026-12-23: The older modelled outfits' boots, trainers and dress shoes (Field kit, Hoodie, Street, Rigger, Homesteader, Trooper, Suit, Punk) have the newer ones' rounded toe, inside the sole. Pictures in the project folder `player-models/round-toes/`. PR #715.
- 2026-12-23: The last drawn outfits modelled: Drifter and Warlord (Builds A and C), Mystic (B and D), Void suit (all four), `tools/clothes/bought_last.py`. Every outfit a player can wear is now a real model; crowds and bots stay drawn. Pictures in the project folder `player-models/bought-outfits-3/`.
- 2026-12-23: More bought outfits modelled: Scout on all four builds, Sellsword and Envoy on Builds B and D (`tools/clothes/bought_more.py`). Pictures in the project folder `player-models/bought-outfits-2/`.
- 2026-12-23: Ronin and Apex in looks of their own (Caleb's picks from Gemini): Ronin a lopsided "Wandering Blade" in black lacquer, gold and crimson, Apex a white racing shell, "Slipstream". Armor in PR #713, merged; both helmets, modelled in Blender from his picks, in a second PR (`tests/armor_sets_tests.gd`). Rules in `docs/systems/gear.md`; pictures in the project folder `ronin-apex-redesign/`.
- 2026-12-23: The first bought outfits modelled on all four builds: Trooper, Suit and Punk (`tools/clothes/bought.py`), PR #705. Rules in `docs/systems/bodies-and-animation.md`; pictures in the project folder `player-models/bought-outfits/`.
- 2026-12-22: Crouched with a gun, the elbows hang down and in and the gun points ahead, instead of winging out with the rifle across the throat (Caleb's note on #700). PR #704. Rules in `docs/systems/bodies-and-animation.md`; pictures in the project folder `animation/wrists/`.
- 2026-12-23: Guns that work (Caleb's pick from the weapon review, ranks 1 to 3): one clean muzzle flash, slides, bolts, the pump, the revolver and triggers move on each shot, and each kind of gun has its own reload sounds, played as the hand does them. Rules in `docs/systems/guns-and-feel.md`; film in the project folder `weapon-review/`.
- 2026-12-23: Wrists on a gun stay in a person's range: the elbow swings and the hand turns a little on the gun instead of the wrist breaking (`WristEase`, `tests/wrist_ease_tests.gd`). PR #700. Rules in `docs/systems/bodies-and-animation.md`; pictures in the project folder `animation/wrists/`.
- 2026-12-23: Running down stairs stays on the steps: the body flew off every step's edge and came down three on; now it is set down on each (`Actor._step_down`, `tests/stairs_down_tests.gd`) and the feet reach them. Rules in `docs/systems/bodies-and-animation.md`; film in the project folder `animation/stairs-down/`.
- 2026-12-23: Feet meet the ground: people stand on the floor (they hung 10 cm over it, 7% short), each foot fits slopes, curbs and stairs, and steps are climbed smoothly (`tests/ground_fit_tests.gd`). Hit zones re-baked. Rules in `docs/systems/bodies-and-animation.md`; pictures in the project folder `animation/ground-fit/`.
- 2026-12-23: New watch portal look, "Open Window" (Caleb's pick from Gemini's two): a clean oval cut in the air with a real picture of the place inside, a colour per place, light on the ground, opening as a slit that parts. Rules in `docs/systems/portal-look.md`; pictures in the project folder `portal-look/`.
- 2026-12-23: Portal sounds: a ring blooming open, its hum, going through, folding and snapping shut, plus a hum on the base's door and the Concourse's gates. Made from code. Rules in `docs/systems/audio.md`; a preview clip in the project folder `portal-sounds/`.
- 2026-12-22: Modelled clothes: "Field kit" passed Caleb's pilot (PR #690) and is now on all four builds, with the free starter outfits Hoodie, Street, Rigger and Homesteader modelled too. The bought ones follow, a few at a time. Rules in `docs/systems/bodies-and-animation.md`, made by `tools/clothes`. PR #696.
- 2026-12-22: Strafes made for the game's speed: the hips and legs turn into the travel and run under the body while the chest stays on the aim (`tests/strafe_form_tests.gd`), keyed by `tools/blender/clips/gait.py`. Rules in `docs/systems/bodies-and-animation.md`; film in the project folder `animation/fast-strafes/`. PR #693.
- 2026-12-22: The player's skeleton keeps its shape: helper bones and new skin weights at the shoulders, elbows, forearms, hips and knees (bodies, suits and modelled clothes), and limbs no longer spin about their own length in a held pose. Same bones, proportions and clips. Rules in `docs/systems/bodies-and-animation.md` "How the skin follows the limbs"; pictures in the project folder `animation/skeleton/`. PR #695.
- 2026-12-22: Mountains hanging in the sky past Frostline's river mouth fixed: the far land now starts on the map's own edge (`tests/frostline_far_land_tests.gd`).
- 2026-12-22: PRs run one short "Quick check" job instead of the full suite; the full suite runs on main after each merge, or on a PR that touches netcode or has the `full-ci` label. Replaces the two CI entries below.
- 2026-12-18: Two-player online test on the official layout (account service plus plaza, Ashfront, Frostline as separate programs), scripted in `tools/online_playtest`: sign-in, stash, squad, travel, a kill, death and redeploy, sign-out with gear and Frostline all pass. Fixed: a squad going through a gate usually landed 350 m apart, because the trip took them offline and broke the squad up. Draft PR.
- 2026-12-23: Frostline's other heater huts and the strongpoints' huts wear the landmark's riveted bunker instead of plain boxes (built by Claude; the ChatGPT hut prompt is dropped, it would have clashed). Rules in `docs/systems/frostline.md`; pictures in the project folder `astra-pilot/huts/`.
- 2026-12-17: Astra pilot for launch-world art: all three ChatGPT models delivered and imported (Forge, world gate, warm beacon) in PR #657; before/after sheets in `astra-pilot/` in the project folder.
- 2026-12-18: CI skips the game tests on docs-only PRs (only `docs/**`, root `*.md`, `LICENSE` changed); a `changes` job decides and "Tests passed" still reports success. Anything else runs everything. Draft PR.
- 2026-12-18: Fix main's CI: a stale import cache that dropped the Scrapper's textures (the import now fails when it writes files that are not committed), and `online_arena` failing alone on a slow-starting server (sign-in retries now wait on time, not a count). Draft PR.
- 2026-12-23: Boots flying techniques (step 2 of the flight plan, after the jetpack's #672): speed from downhills, a free kick where the ground turns up, wall-to-wall kicks, a flip turn on Alt + S and dashes that reward rhythm. Rules in `docs/systems/gear.md`, `tests/boots_technique_tests.gd`. (Claude).
- 2026-12-23: Wings flying techniques (step 3 of the flight plan): a dive that deepens, a timed pull-out, skimming close to things, a turn at the top of a climb, and swoops that each cost a little height (Caleb's call). Rules in `docs/systems/gear.md`, `tests/wings_technique_tests.gd`; film in the project folder `animation/wings-techniques/` (Claude).
- 2026-12-22: The first-person flight hologram shows your real body and rig, seen from behind, with a ground plate, a heading arrow and the rig in its heat's colour (Caleb picked option B; pictures in the project folder `flight-hologram/`).
- 2026-12-17: Launch world items and lore from Gemini (`items_lore_v1.json`, raw draft in the project folder `gemini/`): 17 of 24 items in as data (frames and attachments in `ItemDB`, the rest in each world's `register_items`, all in their world's loot tables), the 10 lore fragments as `lore.json` in each world's folder, PR #660 (ready). Nothing shows lore in the world yet.
- 2026-12-17: Concourse and home base draft from Gemini (`items_lore_v2.json`, same folder), in the same PR: its 8 lore fragments as `worlds/plaza/lore.json` and `core/base/lore.json`, six of them flagged for canon Caleb has not settled. None of its 20 items fit a system that exists yet (below).
- 2026-12-17: Faster full CI (draft PR): offline tier split into 4 balanced shards and online into 4, group times refreshed from real CI logs. Was ~19 min end to end, expected ~7.
- 2026-12-23: Ships and space travel design written into DESIGN.md section 16, with `docs/systems/ships.md`. Docs only. (Claude).
- 2026-12-23: Ship flight prototype, dev only: Neon Trench's flight ported as `ShipFlight`, a prototype ship and an empty space sandbox (phone Console, `space`), PR #730. For Caleb to say whether the feel survives. Rules in `docs/systems/ships.md`. (Claude).
- Crowded Concourse (PR 658): people standing about are stepped and posed less often. With 32 players on the reference PC it went from about 63 to 76 fps, a 13 ms median and a 24.6 ms 1% worst. The game tick, the 1% worst and hitches are now within budget. Still 2 ms over the 11 ms median and over the peak draws.
- 2026-12-23: Concourse lighting pass (Caleb's ask, after Ashfront's): brighter warm lamp pools with a glow, downlights under the skybridges, small lamps set in the four wide ways, gate colours on the stone, a dimmer dusk with a rose haze. No more draws than before. Rules in `docs/systems/social-and-plaza.md`; pictures in the project folder `concourse-art-slice/lighting/`. (Claude).

## Waiting on ChatGPT / Gemini

- 2026-12-23: ChatGPT: the Grey Matriarch's own body, a `matriarch.py` for `tools/blender/creatures`. Prompt and files in the project folder `astra-pilot/send/matriarch/`.

When Claude hands one off, add a line: the task, the tool, the date, and where its prompt lives (a file under the project folder, or the repo path).

## Waiting on a system (from Gemini's item draft)

- Carried warmth (Frostline): Thermal Beacon Flare (warmth placed in the world) and Stilled-Core Mantle (no cloak slot). The warmers and warming drinks are in (below).
- Toxins: the Soot-Clear Draught's ash clearing and the Ash-Storm Rebreather (need toxic zones). Climbing: Iron Slag-Hook (needs a traversal system). Gemini's numbers for both are in the project folder `gemini/consumables_v1/`.
- From the Concourse and home base draft: cosmetics with no model or slot (Duskweave Poncho, Gatekeeper Visor Trim, Transit Badge); emote props (Holo-Flare Spinner, Synth-Cup, Neon Chalk, Signal Chime); base upgrades as items (Calibrator Bench, Gear Locker, Filter Blinds, Wrist-Dock, Tool Strip; base upgrades are bought with scrip today); its trophies (Cinder Core, Glacier Fang, Charred Pennant; the trophy shelf is held at launch); its drinks (Amber Tonic, Kettle Brew) and Concourse materials (no loot in the safe hub).
- Lore objects you pick up and read on the phone (the text is in each world's `lore.json`).

## Paused

- 2026-12-17: Codex is stopped; Claude owns all code. Frostline art (the cut-off shelter and snow pass) is paused until the Blue Divide PR lands; later cliff, snow and shelter work comes in only as standalone assets.

## Recently delivered

- 2026-12-22: Watch redesign, "Field Projector" (Caleb's pick from Gemini's two looks): the hologram is three sheets of dark glass with solid models of what you carry, a carved map, and a chunkier metal watch; the visor no longer draws over it. Rules in `docs/systems/ui-phone-watch.md` "The layered card"; pictures in the project folder `watch-redesign/`. PR #692.
- 2026-12-22: Smooth way in for squad portals (Caleb's first pick from the portal review): you walk through the watch portal's own ring, no cut to the lane and no flight across the base, plus the base door's black corners and the Concourse gate frames that vanished from 34 to 46 m. Rules in `docs/systems/online.md`; pictures in the project folder `portal-review/after/`. PR #694, merged.
- 2026-12-22: #687 Readable interfaces (Caleb's first pick from the interface review): bigger, brighter visor words that grow with the screen, a darker watch card with proper list columns, clear gate names, readable shop rows, prompts that follow your key settings. Rules in `docs/systems/ui-phone-watch.md` "Readable words"; pictures in the project folder `ui-review/after/`. (Claude).
- 2026-12-22: #685 Frostline's storm sky and lamp light, "Storm Break" (Caleb's pick from Gemini's two looks, with Blue Hour's lamp glow and ice reflections): heaped storm cloud with one bright break up the valley, cliff shade lifted off black, wide amber pools at the beacons, lamps lying on the ice. Rules in `docs/systems/frostline.md`; before, concept and after pictures in the project folder `frostline-sky/`. (Claude).
- 2026-12-22: #688 Ashfront in thick lit smoke, after Planet Doom (Caleb picked the strongest of three strengths): full by 170 m, fights at 30 m clear. Rules in `docs/systems/marsh-and-ashfront.md`; pictures in the project folder `ashfront-art-slice/lighting/`. (Claude).
- 2026-12-22: #684 Player model cleanup (Caleb's pick from the player model review): clean collar, waist and boot sole lines, natural brows under dyed hair, body textures compressed (312 to 70 MB). A pilot outfit of real modelled clothes (jacket, cargo trousers, boots) is next. (Claude).
- 2026-12-22: #686 Feet no longer slide over the ground on strafes, starts, stops and turning back: a foot holds its spot and steps (`tests/foot_plant_tests.gd`). Rules in `docs/systems/bodies-and-animation.md`; film in the project folder `animation/feet-hold/`. (Claude).
- 2026-12-22: #683 Player animation made fluid: feet step round on a turn, no chest shake in punches, and sword blows, the roll, the kick and the heal flow instead of snapping. Measured by the new `tests/anim_bench.tscn`; rules in `docs/systems/bodies-and-animation.md`. (Claude).
- 2026-12-22: #679 Concourse in pale stone (Caleb's pick from Gemini's two looks, "Grand Terminal" plus the other look's lit trees and climbing plants): one drawn floor, fluted walls, bronze lamps, new trees, benches and fountain. Rules in `docs/systems/social-and-plaza.md`; pictures in the project folder `concourse-art-slice/`. (Claude).
- 2026-12-22: #677 Carried gun jitter fixed: a gun's size was sometimes measured half way out of its holster (`tests/gun_box_tests.gd`). (Claude).
- 2026-12-22: #673 Flaky gun ready-pose check fixed: a gun held ready now has one resting place (`tests/gun_rest_tests.gd`). (Claude).
- 2026-12-22: #675 Ashfront's enemy limit (still 24) keeps places for its 4 raiders, and soldiers nobody would miss leave to make room for a warlord, so War night starts in a full world (`tests/enemy_budget_tests.gd`). (Claude).
- 2026-12-22: #682 lighting and effects on Ashfront's way in: floodlit gates, lamp glow and beams, a smouldering wreck, the Forge's furnace glow, ash blowing over the ground, ember streaks. Pictures in the project folder `ashfront-art-slice/lighting/` (Claude).
- 2026-12-22: #680 Ashfront's "buried front" look on the arrival stretch and all four gates (Caleb picked look A with look B's gate). Rules in `docs/systems/marsh-and-ashfront.md`; pictures in the project folder `ashfront-art-slice/` (Claude).
- 2026-12-22: #674 flight rigs remodelled, angular and tactical in dark paint (Caleb's pick): flat slot thrusters, boot shells fitted to the leg, wings that unfold like a machine and fit whole in the pack, Mk1 to Mk3 each more advanced. Rules in `docs/systems/gear.md`; pictures in the project folder `flight-rigs/remodel/`. (Claude).
- 2026-12-22: #672 jetpack flying techniques: speed you keep, a dive burn on Shift + C and a last-second landing burn on Space (DESIGN.md "Techniques") (Claude).
- 2026-12-22: Frostline world-art slice, direction B "shattered basalt" (Caleb's pick; A dropped), river-mouth portal exit to the Mouth Beacon, layout unchanged: built in PR #670 with the first heater hut as the landmark. Rules in `docs/systems/frostline.md`; before and after views in the project folder `frostline-art-slice/`. Also fixes flight rigs sinking into armor. Reference-PC frame times within budget; the slow game tick is the muzzle flash (about 9 ms a shot, on main too), for its own PR.
- 2026-12-22: Gemini concept paint-overs for the Frostline slice, direction B "Shattered Basalt" (4 frames matched to the before shots; brief in `frostline-art-slice/gemini_brief.md`). Direction A dropped (Gemini).
- 2026-12-20: #666 hand warmers, warming drinks and stamina drinks with a crash (`Boosts`, `docs/systems/boosts.md`), from Gemini's consumables design (Claude).
- 2026-12-20: #667 Concourse crowd: worn weapons baked into one mesh per material and gear shared between bodies; 32 players on the reference PC, peak draws about 4,300-4,900 down to 2,900-3,370 (Claude).
- 2026-12-23: Sign-in secrets stay on the account service: none in a file, log, snapshot or backup, key files private, and reports blank anything shaped like one. Rules in `docs/systems/online.md` "Where secrets may be", checked by `tests/secret_isolation_tests.gd` (Claude).
- 2026-12-18: #665 sign-in lifted out of the stash service into `AccountAuth` (Claude).
- 2026-12-17: #659 a sign-in secret for each server (credential isolation), rules in `docs/systems/online.md` (Claude).
- 2026-12-17: #652 Scrapper bike textures fixed on Godot 4.7, and an order-dependent Engine test (Claude).
- 2026-12-17: #656 the roadmap, `docs/ROADMAP.md`; #653 this board (Claude).
- 2026-12-17: #654, #655 Codex handover saved: the Concourse art and crowd CPU pass, and Frostline's Blue Divide art (Claude).
- 2026-12-09: #651 empty-handed idle stand gets a slow breath and drift (Claude).
- 2026-12-09: #648 one momentum pipeline: sprint, slide, jump and flight chain (Claude).
- 2026-12-09: #646 official server readiness: one sign-in per account, kept results, backups, built-in certificates (Claude).
- 2026-12-09: #649, #650 run and sprint keyed at game speed; parry window widened to 0.3 s (Claude).
- 2026-12-08: #647 bots react to gunfire; #645 melee steering and dodge-cancel; #644 vaulting and mantling; #643 kick with any weapon; #642 camera pull-back, head bob, landing nod (Claude).
- 2026-12-08: Gemini's concept-art brief and the concept-art review are done; chosen pieces were brought in by Claude. Animation reference GIFs and sheets live in the project folder under `animation/`.
- 2026-12-08: Session handoff summary of #634 to #640 is in `docs/HANDOFF.md`.

## Next up

The longer order is in [ROADMAP.md](ROADMAP.md).

1. Concourse crowd: the median frame (11.7 to 12.2 ms first person, 13.7 to 14.7 third, against 11) is the main thread's posing and stepping of the crowd; peak draws are within budget after the draws PR.
2. Later, after Early Access: ships and space travel. The flight prototype waits on Caleb's playtest (DESIGN.md section 16).
3. Early Access launch polish behind `LaunchScope`: see `docs/launch-checklist.md` and `docs/design-gaps.md`.

## How to update this board

- Claude edits it whenever work starts, is handed off, or lands; it is a docs-only change, so it needs no game tests.
- Handing work to ChatGPT or Gemini: add a line under "Waiting on", with the prompt's location. When the result comes back, move it to "Recently delivered" with where it landed.
- Whoever reports work done outside the repo (Codex, ChatGPT, Gemini) tells Claude in the project chat, and Claude logs it.
- Trim "Recently delivered" to about ten lines; older history lives in git and `docs/HANDOFF.md`.
