# Hero models

Bought-in models (now only the enduro; the bought-in guns were removed for our
own, `assets/weapons/verge`) with their own painted, worn PBR materials, used in place of
the greybox and pack models where they are present. They are free on Fab under
the Fab Standard License, which lets them ship inside the game (packed in its
`.pck`) but not be handed out as they are. They are committed here only
because this repository is private (Caleb made it so for them): if it is
ever made public again, these files must come out of it and its history
first. Without them the Scrapper wears the scrambler
(`VehicleModel._enduro`).

To rebuild them, download the listing below and run
`tools/hero_models` on the downloads (see the header of
`tools/hero_models/build_hero_models.gd`). It turns each one to the game's
axes, fits the bike to the game's wheelbase, cuts its steering front end out,
packs each model's PBR maps (shrunk to 2048 or less) into one GLB, and writes:

| File | Plays as | From |
| --- | --- | --- |
| `Enduro.glb` | the Scrapper's "enduro" body | Post Apocalyptic Motorcycle, Rigged Off Road Enduro Bike, RetroStyle Games (the Dirty texture set): https://www.fab.com/listings/2ba45f8e-de1d-40c0-b306-3d68839f3d32 |
