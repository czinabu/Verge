# Things to find and read

Rules for the notes left in the worlds: what they say, where they stand and
where they are read. These are part of the rules in `CLAUDE.md` that must not
be broken: read this file before changing anything it covers, and keep it up
to date in the same PR.

- The words are data: `lore.json` beside a world's `world.gd`, one row a note
  (`id`, `kind`, `object`, `title`, `text` of 40 to 80 words). `Lore`
  (`core/world/lore.gd`) reads them for the worlds this build offers. A row
  with no `kind` has nothing standing for it yet, and one with a `flag` says
  something about the game's world that Caleb has not settled: neither is
  ever offered. The Concourse's and the home base's rows are still like that.
- The thing in the world is a `LoreObject` (`core/interact/lore_object.gd`), a
  stake the world's own map puts up (`_place_lore`) where the words are about,
  with no random numbers of its own. One note may stand in several places (the
  storm warning is inside every Ashfront gate). The stake is solid, as thin as
  it looks, and goes under the map's navigation region so bots walk round it;
  the bigger box you look at is on the interact layer only.
- Reading changes nothing in the world, so it never asks a server:
  `PlayerController` sees the interact key pressed on one (`lore_read`), `Main`
  keeps the note in the local profile (`Profile.lore_found`, online too) and
  takes the phone out at it. It pays nothing and must stay so, since the
  client alone says what was found. Everyone can read the same one, again and
  again.
- The words are read on the phone (the immersion rule: never an overlay), in
  its Notes app (`Phone.read_note`, `_draw_notes`): what you have found in each
  world, to read again anywhere. What is still out there shows only as a count,
  never a title or a place.
- The look is `LoreView` (`core/visual/lore_view.gd`), one shape a `kind`
  (`Lore.KINDS`): a blue lamp on top blinks until you have read it, seen from
  across a street and never across the map. No shadow, no light, no script a
  frame, 3 to 5 draws close by and none past `LAMP_SEEN`.
- A new note is a row with a `kind` and a `_read` line in the map.
  `tests/lore_tests.gd` checks that every note offered stands in its map, that
  you can walk up to it and that nothing solid is in the way. Look at them with
  `visual_check.tscn -- <dir> --lore-only [--place range,ashfront,frostline]`.
