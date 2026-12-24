# Ring races

Rules for the courses of rings in the Concourse's sky: who judges them, what
the racer sees and what is kept (DESIGN.md section 2, "Ring races and time
trials"). These are part of the rules in `CLAUDE.md` that must not be broken:
read this file before changing anything it covers, and keep it up to date in
the same PR.

- The courses are the map's data. `ring_courses()` (the map contract in
  `WorldDef`) lists them; the Concourse's four are
  `worlds/plaza/ring_courses.gd`. `Raid.ring_races` (`RingRaces`,
  `core/race/ring_races.gd`) builds them on every machine, and a map without
  any pays for one check a tick. What a player could race on
  (`RingCourse.kind_of`) is read from the rig's stats or the vehicle they
  drive, never an item id.
- Nobody signs up and there is no menu. Going through a course's first ring
  on what the course is for starts the clock; the rings are taken in order,
  either way through; that first ring again is the finish and the start of
  the next lap. A missed ring can be taken coming back, and the start gone
  through early is a fresh start, never a lap. A run ends by itself after
  `patience` seconds without a ring (`first_patience` before the first one:
  most people through the gate are only passing), on another rig or bike, or
  on a step too long to be flight (`longest_step`: a portal, an Abandon).
  Leaving off costs nothing.
- The server judges. It takes each body's middle from one tick to the next
  and finds where in that step it went through the ring
  (`RingCourse.crossed`), so a time is finer than a tick. A client judges
  only its own player, as a guess, so a ring answers at once: a guess the
  server does not confirm within `confirm_in` seconds is taken back to the
  run it last told of. The server's rings are `slack` metres wider, so one
  you saw yourself go through counts. What it makes of a run goes to the
  racer alone (`NetSession._ring_news`).
- The boards are `RingBoards` (`core/race/ring_boards.gd`): one lap for each
  player on each rig or bike, the fastest 2,000 a course. A new best goes to
  everyone in the world with their own place on it
  (`NetSession._ring_boards`), as names and times, never an account's id.
  They are saved beside the accounts (`rings_<world>.json`) every
  `KEPT_SAVE_TICKS` and when the server stops, only where the stash persists.
  A course is saved by its `id`: move its rings and it is another course, so
  give it a new id, or laps of the old one stay on its board.
- What the racer sees and hears is `RingView` (`core/race/ring_view.gd`),
  made by `PlazaView` only where `Look` draws. It changes nothing in the
  race; it only hands back the times to chase, for the gap beside the clock
  (`RingRaces.chased`).
  - Keep it quiet. Caleb found the first flight cues, a ribbon and large
    rings, "way too distracting". So three rings at most are lit, for the
    racer alone, the next one far brighter than the two after it; a ring dims
    right by the eye (`near_lit` in `ring_course.gdshader`), or going through
    one in first person is a flash; and there is one faint ghost and one soft
    chime a ring.
  - The rings are things in the place, like the start ring, so they show with
    or without a helmet. The words are the visor's objectives line and the
    watch's (`RingRaces.line`, through `Hud.race_line`), and the next ring is
    marked on the visor's heading strip and map (`VisorHud.compass_marks`).
  - Standing within `start_near` metres of a start on what it is for shows
    the course's first two rings, fainter.
  - The ghost is `FlightGhost`, the one the base's drills use (`gear.md`), or
    a bike of light (`RaceView.build_ghost`). It flies the coach's lap (the
    map's `ring_coach()`: Wren, `worlds/plaza/ring_coach.json`) until yours
    beats it, then your own best. Your best laps are taped on your own disk
    (`user://ring_runs.json`) and decide nothing; the boards are the server's.
  - Wren's laps are flown by the tests' pilot (`tests/ring_pilot.gd`). Tape
    them again (`tests/ring_record.tscn`, headless, about 50 s) when a ring
    moves or a rig's flight or its flying poses change: `ring_courses` fails
    when the game no longer flies her times.
- Laying out a course. Each asks for what its rig does best, is flown clean on
  everyone's first gear, and goes through nothing solid and no door that takes
  you somewhere (a `walk_box`). Wings fold under a roof or a bridge, so theirs
  is open sky; the jetpack's fits one bar of heat if the dives are used. The
  `ring_courses` test flies all four with and without technique and fails
  when flying well stops paying.
- Laps pay nothing. A contract or a reward would count them on the server,
  from `RingRaces.news`.
- Tests: `ring_races` (the rules, the boards, a client's guesses, the view),
  `ring_courses` (the four courses flown), `ring_races_online` (a lap over a
  real connection, and the boards across a restart). Look at it with
  `visual_check.tscn -- <dir> --rings-only` (`--course`, `--views`, `--at`,
  `--still` for the club and its boards alone).
