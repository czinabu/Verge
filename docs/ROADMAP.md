# Verge roadmap

The order of the work from today to Early Access and past it, in four
phases. Each line is one piece of work and who owns it, per the AI tool
split: **Claude** (builds everything in the repo), **ChatGPT** (key art as
a Blender script that exports a `.glb`, and gameplay clip reviews),
**Gemini** (concept art, briefs, lore, item and dialogue drafts, long
reads), **Caleb** (decisions, money, his PC). Where two own a line, the
first leads.

This page is the order, not the status. What is running right now, and
what is waiting on ChatGPT or Gemini, is on the
[workboard](WORKBOARD.md). What Early Access ships is in
[launch-scope](systems/launch-scope.md), its to-do list is the
[launch checklist](launch-checklist.md), and the long-term game plan is
[DESIGN.md](DESIGN.md) section 12. No dates are set.

**Last updated:** 2026-12-23. Move a line to the workboard's "Recently
delivered" when it lands, and strike it here.

## Phase 1: Now (make the base solid)

Clean up what the Codex handover left, harden accounts, and prove online
play with two real players.

- Merge #652, the Scrapper textures and Engine test fix. *Claude*
- Get the crowded Concourse inside its frame budget; it is CPU-bound on
  actor and pose work, not draws ([verification](CONCOURSE_VERIFICATION.md)). *Claude, on Caleb's PC*
- Finish the two-player online test: two machines, one server, a full
  life each (deploy, fight, bank, die, sign out). *Claude, with Caleb*
- Split sign-in, hashing, tokens and recovery out of `StashService` into
  their own unit. *Claude (Fable, approved)*
- Credential isolation, first half in review: a sign-in secret for each
  server, so a community server cannot sign in as its players on the
  official ones. *Claude (Fable, approved)*
- Credential isolation, the rest: secrets only on the account service, none in logs,
  snapshots or backups. *Claude (Fable, approved)*
- Break `core/net/net_session.gd` up by responsibility, one slice a PR,
  behaviour unchanged. *Claude (Fable for the netcode slices; tell Caleb first)*
- ChatGPT art pilot: about three key assets spread across the launch
  places (Concourse, Ashfront, Frostline, Home Base), each checked against
  the asset specs (tris, LODs, collision) and measured against the frame
  budget before it enters the repo. Its own thread. *ChatGPT art; Claude
  writes the prompts, imports and measures*
- Run the official server on Caleb's machine and point the game at it by
  default ([hosting](hosting.md)). *Claude, with Caleb*

## Phase 2: Next (launch worlds and the playtest)

Bring each launch place up to the art direction at its frame budget, then
play it with friends and set the numbers.

- Launch world passes, one PR per place, each with measured numbers
  against [performance](systems/performance.md): Concourse, then Ashfront,
  Frostline (after the Blue Divide art) and Home Base. *Claude; Gemini for
  concept references*
- Player identity and movement pass: armor, helmets and rigs read well in
  a crowd and up close, same body in both views. *Claude*
- Scale up ChatGPT key art one launch world at a time, if the pilot
  passed on look and frame budget. *ChatGPT art; Claude prompts, imports
  and measures*
- Laptop check: 60 fps on Low from Caleb's F9 recording. *Claude*
- Friends playtest on the official server, then tune prices, drop rates
  and balance from the life log. *Caleb, Claude; ChatGPT reviews clips*
- Progression numbers: Mk2 mastery gate, Mk2 helmets, bounty payouts.
  *Caleb decides; Gemini drafts tables; Claude builds*
- Seasons designed for the first content update. *Caleb; Gemini drafts*
- Item, lore and dialogue text for the launch worlds, landed as data files.
  *Gemini drafts; Claude lands*

## Phase 3: Launch (Early Access on Steam)

What has to happen in the last month or so ([steam](steam.md)).

- Steamworks app, the fee, store page. *Caleb*
- Capsule art, screenshots and trailer footage. *Gemini concepts; Claude
  captures in-game shots and footage; Caleb picks*
- Steam identity: Steam login as one more sign-in method that ends in an
  account id, or Caleb's call to add it after launch. *Caleb decides; Claude
  builds*
- Server monitoring: uptime, crashes, tick time and sign-in failures,
  with an alert to Caleb. *Claude*
- Privacy policy and terms: fill the placeholders in `docs/legal/`.
  *Claude drafts; Caleb reads and publishes*
- The new player tour's reminder to make a recovery code. *Claude*

## Phase 4: Later (after Early Access)

In order, one world or system per update
([post-launch roster](post-launch-roster.md), DESIGN.md section 12).

- Spore Marsh and the Pit, then the Dune Sea, the Basalt Rift and
  Meridian; each opened by `LaunchScope`, with its own art pass and
  measurements. *Claude; ChatGPT hero art; Gemini concepts and lore*
- Ships and space travel, in five steps starting with a dev-only flight
  prototype (DESIGN.md section 16). *Claude*
- Ashfront battlefield polish and the enemy rework. *Claude; ChatGPT hero
  enemies*
- Blender melee clips for the axe, knife, hammer, spear and katana, and
  unarmed melee phase 2. *Claude*
- Supply meteor event, the gadget roster, persistent war and seasons.
  *Claude; Gemini drafts*
- Linux self-updates, and the one-time Steam account link. *Claude*
- VR mode (DESIGN.md section 15). *Claude*

## Caleb's open decisions

Nothing above settles these; they are listed in DESIGN.md section 13
(flight numbers, flying bots, gadgets, paid season track, hired hands,
unarmed details, progression and economy numbers, ship prices and names),
plus Steam login timing.
