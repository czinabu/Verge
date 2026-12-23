# Early Access launch checklist

What has to be done before Verge goes on sale in Early Access on Steam
(Caleb's call, 28 November 2026). The scope itself (which worlds, features
and items ship) is in `docs/systems/launch-scope.md` and DESIGN.md "More
worlds". This file is the to-do list: tick a line in the PR that finishes
it.

It is called Early Access, not 1.0: the held-back worlds, the Pit and the
market come in later updates, and "1.0" waits until they are in.

## Must be done before launch

- [ ] **An official server.** Built: launch worlds only, one sign-in per
  account across worlds, a crashed world's unsent results kept, backups
  copied to a second folder that leaves the machine, and a certificate
  built into the game for each official host (`tests/official_server_tests.gd`),
  on top of the Phase 1 server and packaging hardening (per-IP auth rate
  limiting, backup safety, container and installer fixes). The base's door
  and the Servers app go to it by default once it is in the game
  (`tests/official_door_tests.gd`). Left: a server actually running, then its
  address and certificate put into the game once it is on a rented machine
  (docs/hosting.md, "Make a server official"). Hosting starts on Caleb's own machine
  (the paid server waits, Caleb's call); a rented one later. Owned by the
  "Plan what's left before release polish" thread; see `docs/hosting.md`.
- [x] **Account recovery code.** A one-time code on the phone's Servers app
  (`StashService.make_recovery_code` and "Move your account here", tested in
  `tests/account_recovery_tests.gd`). Still missing the new-player tour's
  reminder to make one and the one-time Steam link (design-gaps: "Official
  servers before Steam").
- [ ] **Steam.** What is left once the fee is paid, step by step, is in
  `docs/steam.md`.
  - [ ] Steamworks app (the $100 fee, about 30 days before release), store
    page, capsule art, screenshots and a trailer. Caleb's to do, once it
    can be paid for.
  - [x] Steam export presets ("Windows Steam", "Linux Steam": the release
    build plus the tag "steam") and a hand-run upload workflow
    (`.github/workflows/steam.yml`), which only exports until the Steam
    app's settings are added.
  - [x] The self-updater stays off in a copy Steam installed
    (`Updater.on_steam`), since Steam updates it.
  - [ ] Steam login, or a decision to add it a few weeks after launch
    (design-gaps: "Steam login"). Caleb's call.
  - [ ] A privacy policy and terms, since accounts live on our server.
    Drafts are in `docs/legal/`; they need a read-through and their
    placeholders filled before they are published.
- [ ] **A friends playtest** on the official server, to set the prices,
  drop rates and balance that are placeholders today.
- [ ] **Progression.** The mastery gate on Mk2, Mk2 helmets, bounties paying
  upgrade data. Needs Caleb's numbers. (What weapons gain per Mk is decided
  and built for the two guns with blueprints: handling only.)
- [ ] **Seasons designed** (built for the first content update, DESIGN.md
  "Seasons").
- [x] **The new player tour.** Full step sequence with `TourGuide` markers
  and cross-place routing from the base and the plaza for out-of-world steps
  such as banking (`Main._tour_route`).
- [x] **Crash-safe solo saves.** The profile and settings are written whole
  (`SafeFile`), and the last good profile save is kept and loaded if the
  save is torn (`Profile.BACKUP`).
- [x] **Audio basics.** Footsteps by the ground, engines on ridden
  vehicles, Frostline's cold wind beside Ashfront's distant war, and the
  plaza's track on the start screen, at home and in the Concourse with its
  own Music volume (`docs/systems/audio.md`). Worth a listen before launch.
- [ ] **Laptop performance.** 60 fps on Low, checked with Caleb's F9
  recording from the laptop.

## After launch

The Ashfront battlefield polish, further animation and vehicle polish
(initial canonical Y-up rig/twist bones, Blender helmets, CC0 prop/Scrapper
replacements, and melee/FPS smoothness passes are in), the deploy gates
showing their worlds, the enemy rework, a heavy weapon dropping into
the bag instead of on a rack, the insured seal on the watch and displays,
and Linux self-updates (Steam handles updates there). Then the Spore Marsh
and the Pit, the Dune Sea, the Basalt Rift and Meridian.
