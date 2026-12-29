# Verge workboard

The one shared status page for everyone building Verge. The AIs cannot see each other, so this file is how they stay aware of each other's work. Paste it into a new ChatGPT or Gemini chat (or keep a copy in their Project files) before asking for anything, and bring results back to Claude so they get logged here.

**Who does what.** Claude (builder, owns the repo): gameplay, netcode, animation, Godot integration, tests, PRs, performance, importing and fixing outside assets, and writing the prompts for the other two. ChatGPT (GPT-6.3 Astra): key art only, as a Blender Python script that exports a `.glb`, plus reviews of short gameplay clips (one question per clip). Gemini (4 Neon): concept art, reference images, art briefs, lore, item and dialogue drafts, quick Godot questions, long-document reading. Codex: stopped as of 2026-12-17; its work was handed to Claude (see below).

**Last updated:** 2026-12-29. Keep it to about one page; one line per entry, newest first, dated.

## In progress (Claude)

- 2026-12-29: Punches and katana cuts go hips, chest, hand instead of all at once; when a blow lands is unchanged. Rules in `docs/systems/melee.md` "Hips, chest, hand".
- 2026-12-27: The four new launch vehicles: the Comet road bike (#814), the Outrider sidecar (#815) and the Husky snow bike (#816) are in, and the Javelin solo hoverbike is built (DESIGN.md section 8, "New machines"). The rest wait until after launch.
- 2026-12-27: Ship flight brought up to the newest Kiru Gate (Neon Trench's new name); rules in `docs/systems/ships.md`.
- 2026-12-25: Portal trips without a stutter, and shorter; rules in `docs/systems/smooth-trips.md`.
- 2026-12-25: Frostline's beacon sign-out cut from 20 s to 10 s.
- 2026-12-25: Gun attachments made fair trade-offs, and spray spread that lasts until the trigger rests.
- 2026-12-25: The phone held out to the right, so the light it throws shows in third person (follows #796, merged).
- 2026-12-25: More to practise in the base's flight hall: four more drills, a ring run, landings and air targets.
- 2026-12-25: Smoother strafing in a duel: long passing steps, clean turns and stops, with every melee weapon.
- 2026-12-24: Worn surfaces on armor plates.
- 2026-12-24: Ground and surface detail.
- 2026-12-25: A bigger sparring ring in the base, with AI bouts at three levels and bouts with friends (#797).
- 2026-12-26: A bike or hoverbike left rolling no longer falls through the ground.

## Waiting on Caleb

- Half an hour on the reference PC to time third-person Ashfront (after #772), the Concourse's new sky, traffic and shops, and portal trips (#808).
- Playtest the ship flight prototype again, now flying like the newest Kiru Gate: does it feel right? (DESIGN.md section 16.)
- Playtest Frostline's beacon run (#774): its numbers are placeholders.
- Review ideas needing a yes or no: a player kill gives one real item, the fallen Colossus as loot, army troops that fly, shorter portal trips.
- Six Concourse and base lore notes invent or contradict canon Caleb has not settled.
- Official server: none is running; Caleb chose to wait (2026-12-23).

## Waiting on ChatGPT / Gemini

Nothing right now.

When Claude hands one off, add a line: the task, the tool, the date, and where its prompt lives (a file under the project folder, or the repo path).

## Waiting on a system (from Gemini's item draft)

- Frostline: Thermal Beacon Flare (warmth placed in the world), Stilled-Core Mantle (no cloak slot).
- Toxic zones: Soot-Clear Draught, Ash-Storm Rebreather. Climbing: Iron Slag-Hook. Numbers in the project folder `gemini/consumables_v1/`.
- Concourse and base draft: cosmetics with no model or slot, emote props, base upgrades as items, trophies (shelf held at launch), drinks and materials.

## Paused

- 2026-12-17: Codex is stopped; Claude owns all code. Frostline art (the cut-off shelter and snow pass) is paused until the Blue Divide PR lands; later cliff, snow and shelter work comes in only as standalone assets.

## Recently delivered

- 2026-12-29: #822 the jog and sprint: elbow and wrist each on their own time, as in captured runners, with checks for arm timing, a steady head and clean loops (Claude).
- 2026-12-28: #820 every melee weapon held where it really is and landing with its right end (Claude).
- 2026-12-27: #819 melee combos that flow, at a pace set by each weapon's weight, with enemies that breathe and take turns (Claude).
- 2026-12-27: #811 knife blows seen from third person, a free hand that swings beside every one-handed weapon, and arms that never bend like they are dislocated in any melee weapon (Claude).
- 2026-12-26: #810 pressure and finishing blows: parries and clean hits wear an enemy's guard, and any melee weapon finishes a broken one (Claude).
- 2026-12-27: #814 the Comet, a road-racing motorbike: fastest on roads, found at Ashfront's strongpoints (Claude).
- 2026-12-27: Concept sheets for the new bikes, hoverbikes, rovers, mechs and aircraft, in the project folder `vehicle-concepts/concepts/` (Gemini).
- 2026-12-25: #794 the katana, spear, hammer, axes and knife each get a stance, blocks, string and finisher of their own, and the hammer fights like a great sword (melee rework, piece 3) (Claude).
- 2026-12-25: The Stilled Engine's way into the Coil Galleries no longer looks sealed by a wall of ice.
- 2026-12-25: #792 the jog reworked: taller, a full arm swing, shoulders that turn; #791 no more unseen enemies shooting after a respawn; #790 swords against guns: a melee kill gives stamina back, a sprinting heavy turns bullets aside; #789 melee footwork on the move (melee rework, piece 4) (Claude).
- 2026-12-25: #788 the ground dodge (Alt): a leap into a roll that follows your speed and direction, and a step back; #787 jumps and landings (movement rebuild, piece 7, the last) (Claude).
- 2026-12-25: #802 the Skyguard Flak Launcher, a carried gun for people in the air (the second new gun for launch) (Claude).
- 2026-12-25: #806 the phone held out to the right, so the light it throws shows in third person; #805 Frostline's beacon sign-out cut from 20 s to 10 s (Claude).
- 2026-12-25: #801 the Cell Rifle, an energy rifle that strips armor; #798 gun attachments made fair trade-offs, and spray spread that lasts until the trigger rests; #799 a reflex sight you can see through and wider scopes; #803 a new way to inspect what is in the hand (Claude).
- 2026-12-25: #800 the Stilled Engine's inside redesigned as a frozen furnace (Caleb's pick): same rooms and fights, new models, light and air. Rules in `docs/systems/frostline.md` (Claude).
- 2026-12-25: #797 a bigger sparring ring with AI bouts and bouts with friends; #796 the phone drawn from a thigh pocket; #795 more to practise in the flight hall (Claude).
- 2026-12-24: #786 one-handed sword and hookblade swings that flow, #783 bare hands that flow (melee rework, pieces 2 and 1) (Claude).
- 2026-12-24: #778 saved looks, locked rows and try-ons in the Mirror app (sharing a look not built); #775 phone polish: portraits, one button a person, clearer home screen (Claude).
- 2026-12-24: #784 crouch and slide, #782 starts, stops and turns, #776 running backward and diagonals, #763 walk and slow run (movement rebuild, pieces 6, 5, 4 and 3) (Claude).
- 2026-12-24: #774 Frostline's beacon run, a reason to push deeper; #766 notes to find in Ashfront and Frostline and a Notes app on the phone (Claude).
- 2026-12-24: #769, #773 Ashfront remembers its war, with a weekly winner who holds the Foundry and hangs banners (Claude).
- 2026-12-24: #771 button prompts lie on their objects; #768 sign-outs leave through a portal; #757 text size and comfort settings (Claude).
- 2026-12-24: #765 the Outfitter, Garage, Furnisher and Tailor rebuilt like the Armory (#758), collision fixed in #767 (Claude).
- 2026-12-24: #764 armor you can hear and an effect for putting it on; #760 fuller explosions and smoke (Claude).
- 2026-12-24: #772 cheaper posing of nearby bodies; #770 benchmarks and tests no longer touch the player's data; test fixes #761, #777 (Claude).
- 2026-12-24: Rising air in Ashfront, Frostline and the Dune Sea (last step of the flight mastery plan), #753 and #756; rules in `docs/DESIGN.md` "Rising air" (Claude).
- 2026-12-24: #748 blades with weight (Caleb picked Steel first); rules in `docs/systems/melee.md` and `audio.md`, pictures in the project folder `blades/` (Claude).
- 2026-12-24: #759 new run; #755 item pictures and better-or-worse marks in shops; #754 the tour teaches takeoff; #750 night sky and #752 flying craft in the Concourse; #749, #751 sparring room; #746 less blocky Ashfront buildings (Claude).
- 2026-12-23: #743 Concourse background towers, #745 new sprint, and earlier review, security, ship prototype and Grey Matriarch (ChatGPT) work. Details in git history.

## Next up

The longer order is in [ROADMAP.md](ROADMAP.md).

1. Melee rework, after every weapon has its own set: the bare hands and the one-handed sword (saber) brought up to the katana's body turn, staged for third person, with a sword parry for each side.
2. What is left in the December reviews: loose gear that swings, armor paint by zone, more clothing, faces and hair, enemy and vehicle finish, one shared interface style, plaza signs, world detail kits, small melee clip faults.
3. Frame budget: Ashfront and the Concourse crowd are over the 11 ms median target at the last PC timings (see `docs/systems/performance.md`).
4. Online checks that failed once on main, cause not found: `strongpoints` body heat and `online_lag_compensation`.
5. Early Access launch polish behind `LaunchScope`: see `docs/launch-checklist.md` and `docs/design-gaps.md`.
6. After Early Access: ships and space travel.

## How to update this board

- Claude edits it whenever work starts, is handed off, or lands; it is a docs-only change, so it needs no game tests.
- Handing work to ChatGPT or Gemini: add a line under "Waiting on", with the prompt's location. When the result comes back, move it to "Recently delivered" with where it landed.
- Whoever reports work done outside the repo (Codex, ChatGPT, Gemini) tells Claude in the project chat, and Claude logs it.
- Trim "Recently delivered" to about ten lines; older history lives in git and `docs/HANDOFF.md`.
