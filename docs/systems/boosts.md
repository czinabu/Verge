# Carried boosts: warmers and stamina drinks

Rules for things a player takes out of the pack that last a while: hand
warmers and warming drinks against Frostline's cold, and stamina drinks
with their crash. These are part of the rules in `CLAUDE.md` that must not
be broken; change this file in the same PR as the code. The numbers began
as Gemini's design (project folder `gemini/consumables_v1/`) and were fitted
to the game's own cold and stamina.

- `Boosts` (`core/items/boosts.gd`) is the whole rule set, one per `Actor`
  (`Actor.boosts`). An item's tag picks what it does and its stats tune it,
  so a new warmer or drink is data in `ItemDB` (the content checker knows
  the keys, `READ_ELSEWHERE`'s "consumable"):
  - "warmer": keeps out `insulation` of the cold for `boost_time`. At most
    `MAX_WARMERS` (2) burn at once, together no more than `WARMERS_CAP`
    (25%); one more refreshes the one nearest out.
  - "warm_drink": gives back `body_heat` at once, keeps out `insulation` for
    `boost_time` and stops the cold draining at all for its first
    `cold_guard` seconds; another refreshes it, never stacks. A heal may
    carry the tag too (the Ember-Spiced Ration warms a little as it heals).
  - "stim": `stamina` back at once, regen `regen` faster and every stamina
    cost (`Actor.spend_stamina`) `stamina_cost` cheaper for `boost_time`.
    Another before it ends restarts it and stacks a dose; when it ends,
    stamina regen is `crash_regen` slower for `crash_time` a stacked dose
    (the crash). A dose taken in the crash counts as stacked too.
  - "use_time" (else `Actor.heal_duration`) and "walk_only" (no sprint
    while using it) are read for any use, heals included.
- The cold reads boosts only through `Raid.insulation_of`: the frame's
  "insulation" plus the boosts', capped at `Boosts.INSULATION_CAP` (85%),
  so a storm on the glacier still bites; a frame that keeps out more on its
  own keeps its share. The guard (`Boosts.guarded`) stops body heat falling
  in `Raid._tick_cold`.
- Stamina: sprinting is free in Verge, so Gemini's "sprint drain" cut is a
  cut to every stamina cost (dash, slide, melee, blocking).
- Using one: the watch's pack list click (`PlayerController.take_picked_from_pack`)
  sends the same request as a summon; `Raid.summon` hands a boost to
  `Raid.use_item`, which refuses warmth where nothing is cold and otherwise
  starts `Actor.begin_use`. It never rests the watch. A use is the heal's
  timer (`Actor.heal_time_left`): hands busy with the heal's pose, no weapon
  ready, and a hit cuts it off with the item kept. When it ends the item
  goes and `Boosts.take` runs, on the authority only. Heals with a boost in
  them (the ration, the Redline ampoule) still go on the heal key.
- Timers count down on every machine (`Boosts.tick`, from
  `Actor._simulate_timers`). Online the server raises `Boosts.serial` on
  every change it makes (a take, a use begun or cut off), and the owner is
  sent the whole set with the use under way (`NetSession._boosts`,
  `Boosts.pack`, `Actor.follow_use`), so their stamina is predicted with the
  same numbers. Everyone else gets only what shows: four state bits
  (`ActorCommand.STATE_WARMED`, `STATE_STEAMING`, `STATE_STIMMED`,
  `STATE_CRASHED`, from `Boosts.state_bits`, read through `show_bits` and
  `looks_*`).
- Feedback is on the watch and the body only, never the visor or a screen
  overlay, and the same in first and third person:
  - The worn watch's face (`Hud.Wrist._boost_face`) shifts from cyan to
    amber while warm, pulses lime on a stim and flickers a jagged red in the
    crash; a thin arc over the bezel (`Arc`, `ARC_SHADER`) drains with what
    is left. Resting after a summon still breathes amber over it.
  - The body (`ActorSkin._update_boosts`, within `boost_range`): warmers
    glow faint orange at both hands; a warming drink's guard puffs steam off
    the collar, thick for its first `steam_thick_time`; a stim quickens the
    breathing you hear and the crash makes it slow and heavy (within
    `boost_breath_range`); in the cold, the breath fog comes quicker under
    either. Bodies with no boost (every bot) return at once.
- Items: Pocket Ember Core (warmer), Amber-Marrow Flask (warming drink),
  Ember-Spiced Ration (heal with warmth) in Frostline; Soot-Clear Draught
  (stim, in Ashfront and Frostline) and the Redline Trench Ampoule (heal
  with a short stim) in Ashfront. Checked by `tests/boosts_tests.gd`.
- Not yet: the Thermal Beacon Flare (warmth placed in the world) and the
  Stilled-Core Mantle (a cloak with no slot), the draught's ash clearing,
  the rebreather and the climbing hook (`docs/WORKBOARD.md`). Drinking uses
  the heal's bandage pose until a drinking clip exists.
