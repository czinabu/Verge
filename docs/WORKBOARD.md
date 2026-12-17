# Verge workboard

The one shared status page for everyone building Verge. The AIs cannot see each other, so this file is how they stay aware of each other's work. Paste it into a new ChatGPT or Gemini chat (or keep a copy in their Project files) before asking for anything, and bring results back to Claude so they get logged here.

**Who does what.** Claude (builder, owns the repo): gameplay, netcode, animation, Godot integration, tests, PRs, performance, importing and fixing outside assets, and writing the prompts for the other two. ChatGPT (GPT-6.3 Astra): key art only, as a Blender Python script that exports a `.glb`, plus reviews of short gameplay clips (one question per clip). Gemini (4 Neon): concept art, reference images, art briefs, lore, item and dialogue drafts, quick Godot questions, long-document reading. Codex: stopped as of 2026-12-17; its work was handed to Claude (see below).

**Last updated:** 2026-12-17. Keep it to about one page; one line per entry, newest first, dated.

## In progress (Claude)

- 2026-12-17: Astra pilot for launch-world art: waiting on ChatGPT (see below); import, before/after shots and frame numbers land in the same draft PR.
- 2026-12-17: The roadmap, `docs/ROADMAP.md` (the order of the work in four phases; this board keeps the status), docs-only draft PR.
- 2026-12-17: Codex handover, saved as two draft PRs: the Concourse art and crowd CPU pass, and Frostline's Blue Divide art (Narrows to Lakeshore, `worlds/frostline/map.gd` only). Backup of the uncommitted checkout in `C:\Users\caleb\projectares-renders\codex-backup`.
- 2026-12-17: This board (`docs/WORKBOARD.md`), draft PR.
- 2026-12-17: Design ships and space travel (design only, no code yet). See `docs/DESIGN.md` when it lands; no settled decisions yet.
- 2026-12-16: PR #652 (draft): Scrapper bike textures fixed on Godot 4.7 (ICC-profile JPEGs), plus an order-dependent Engine test fix. Offline tier green on the Linux laptop.
- Open problem: the crowded Concourse misses its frame budget and is CPU-bound (the `docs/systems/performance.md` target is unmet). Diagnosis is done; the fix is not.

## Waiting on ChatGPT / Gemini

Nothing is waiting right now. When Claude hands one off, add a line: the task, the tool, the date, and where its prompt lives (a file under the project folder, or the repo path).

- 2026-12-17, ChatGPT (Astra): pilot of three hero models for the launch worlds (Ashfront's Forge, the Concourse's world gate arch, Frostline's warm beacon), each a Blender Python script exporting a `.glb`. Prompts and reference shots: `astra-pilot/` in the project folder (`prompts.md`). Optional Gemini concept for the Forge first. Results go to `astra-pilot/returns/`; Claude imports, fits to budget and shows before and after in this PR.

## Paused

- 2026-12-17: Codex is stopped; Claude owns all code. Frostline art (the cut-off shelter and snow pass) is paused until the Blue Divide PR lands; later cliff, snow and shelter work comes in only as standalone assets.

## Recently delivered

- 2026-12-09: #651 empty-handed idle stand gets a slow breath and drift (Claude).
- 2026-12-09: #648 one momentum pipeline: sprint, slide, jump and flight chain (Claude).
- 2026-12-09: #646 official server readiness: one sign-in per account, kept results, backups, built-in certificates (Claude).
- 2026-12-09: #649, #650 run and sprint keyed at game speed; parry window widened to 0.3 s (Claude).
- 2026-12-08: #647 bots react to gunfire; #645 melee steering and dodge-cancel; #644 vaulting and mantling; #643 kick with any weapon; #642 camera pull-back, head bob, landing nod (Claude).
- 2026-12-08: Gemini's concept-art brief and the concept-art review are done; chosen pieces were brought in by Claude. Animation reference GIFs and sheets live in the project folder under `animation/`.
- 2026-12-08: Session handoff summary of #634 to #640 is in `docs/HANDOFF.md`.

## Next up

The longer order is in [ROADMAP.md](ROADMAP.md).

1. Get the Concourse frame rate inside budget with a crowd, on top of the Concourse handover PR (Codex's equipment pass measured no speedup).
2. Decide the ships and space travel design with Caleb (DESIGN.md open decisions are Caleb's call).
3. Early Access launch polish behind `LaunchScope`: see `docs/launch-checklist.md` and `docs/design-gaps.md`.
4. Merge #652 once checks pass.

## How to update this board

- Claude edits it whenever work starts, is handed off, or lands; it is a docs-only change, so it needs no game tests.
- Handing work to ChatGPT or Gemini: add a line under "Waiting on", with the prompt's location. When the result comes back, move it to "Recently delivered" with where it landed.
- Whoever reports work done outside the repo (Codex, ChatGPT, Gemini) tells Claude in the project chat, and Claude logs it.
- Trim "Recently delivered" to about ten lines; older history lives in git and `docs/HANDOFF.md`.
