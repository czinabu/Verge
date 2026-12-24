# Verge workboard

The one shared status page for everyone building Verge. The AIs cannot see each other, so this file is how they stay aware of each other's work. Paste it into a new ChatGPT or Gemini chat (or keep a copy in their Project files) before asking for anything, and bring results back to Claude so they get logged here.

**Who does what.** Claude (builder, owns the repo): gameplay, netcode, animation, Godot integration, tests, PRs, performance, importing and fixing outside assets, and writing the prompts for the other two. ChatGPT (GPT-6.3 Astra): key art only, as a Blender Python script that exports a `.glb`, plus reviews of short gameplay clips (one question per clip). Gemini (4 Neon): concept art, reference images, art briefs, lore, item and dialogue drafts, quick Godot questions, long-document reading. Codex: stopped as of 2026-12-17; its work was handed to Claude (see below).

**Last updated:** 2026-12-24. Keep it to about one page; one line per entry, newest first, dated.

## In progress (Claude)

- 2026-12-24: Armor you can hear, and an effect for putting it on.
- 2026-12-24: Lore objects to find in the worlds (the text is already in each world's `lore.json`).
- 2026-12-24: The other Market Row shops, after the Armory (#758).
- 2026-12-24: The walk and slow run animations (movement rebuild, piece 3).
- 2026-12-24: Cheaper posing of nearby bodies, to win back third-person frame time in Ashfront. The backpedal and diagonals wait for it.
- 2026-12-24: #757 text size and comfort settings, open for Caleb to merge.
- 2026-12-24: #761 fix for a toy vehicle check that counted too early, open for Caleb to merge. A `strongpoints` body heat check also failed once on main; cause not found.

## Waiting on Caleb

- Playtest the ship flight prototype (#730): does it feel like Neon Trench? (DESIGN.md section 16.)
- Official server: none is running; Caleb chose to wait (2026-12-23).
- Six Concourse and base lore fragments are flagged for canon Caleb has not settled.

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

- 2026-12-24: #760 fuller explosions and smoke: filmed fireballs, lit smoke, thrown ground and scorches (Claude).
- 2026-12-24: #758 the Concourse's Armory fitted out as a gunsmith's showroom, the pilot for Market Row (Claude).
- 2026-12-24: #759 a new run, empty-handed and with a gun up (movement rebuild, piece 2) (Claude).
- 2026-12-24: #755 item pictures and better-or-worse marks in shop and station lists; #754 the new player's tour teaches takeoff (Claude).
- 2026-12-24: #753, #756 rising air in Frostline, the Dune Sea and Ashfront's burning wrecks, the last flight plan step (Claude).
- 2026-12-24: #748 blades with weight (Caleb picked Steel first): worn steel, an edge trail, swings and sounds of their own; rules in `docs/systems/melee.md` and `audio.md`, pictures in the project folder `blades/` (Claude).
- 2026-12-24: #750 a moonlit night sky and #752 real flying craft on lanes in the Concourse (Claude).
- 2026-12-24: #749, #751 a sparring room beside the base's firing range, the last melee duel review item (Claude).
- 2026-12-24: #746 Ashfront's buildings less blocky, every one but the Forge (Claude).
- 2026-12-23: #743 believable Concourse background towers (Caleb's ask and pick): pale stone and neon on every tower within 900 m, rooms behind the glass, a matching monorail and skyways; rules in `docs/systems/social-and-plaza.md`, pictures in the project folder `concourse-skyline/` (Claude).
- 2026-12-23: #745 a new sprint, the first piece of the movement rebuild (Claude).
- 2026-12-23: Earlier that day: weapon, armor, melee and flight review work, base polish, sign-in security, the ship prototype and the Grey Matriarch (ChatGPT). Details in git history.

## Next up

The longer order is in [ROADMAP.md](ROADMAP.md).

1. Movement rebuild, after the walk: backpedal and diagonals; starts, stops and turns; crouch and slide; jump and landing.
2. What is left in the December reviews, such as ground surfaces, phone polish and one shared interface style.
3. Concourse crowd: the median frame is still over the 11 ms target (see `docs/systems/performance.md`).
4. Early Access launch polish behind `LaunchScope`: see `docs/launch-checklist.md` and `docs/design-gaps.md`.
5. After Early Access: ships and space travel.

## How to update this board

- Claude edits it whenever work starts, is handed off, or lands; it is a docs-only change, so it needs no game tests.
- Handing work to ChatGPT or Gemini: add a line under "Waiting on", with the prompt's location. When the result comes back, move it to "Recently delivered" with where it landed.
- Whoever reports work done outside the repo (Codex, ChatGPT, Gemini) tells Claude in the project chat, and Claude logs it.
- Trim "Recently delivered" to about ten lines; older history lives in git and `docs/HANDOFF.md`.
