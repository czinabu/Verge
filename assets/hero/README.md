# Hero models

Bought-in models with their own painted, worn PBR materials, used in place of
the greybox and pack models where they are present. They are free on Fab under
the Fab Standard License, which lets them ship inside the game (packed in its
`.pck`) but not be handed out as they are. They are committed here only
because this repository is private (Caleb made it so for them): if it is
ever made public again, these files must come out of it and its history
first. Without them the game falls back to the pack models
(`Look.HERO_GUNS`) and the Scrapper wears the scrambler
(`VehicleModel._enduro`).

To rebuild them, download the four listings below and run
`tools/hero_models` on the downloads (see the header of
`tools/hero_models/build_hero_models.gd`). It turns each one to the game's
axes, fits the bike to the game's wheelbase, cuts its steering front end out,
packs each model's PBR maps (shrunk to 2048 or less) into one GLB, and writes:

| File | Plays as | From |
| --- | --- | --- |
| `Hero_Rifle.glb` | the "rifle" tag (the Ashfront Carbine) | Sci-Fi_Gun, Abhiraj Pratap Singh: https://www.fab.com/listings/f9714aeb-d2ac-4d34-b7c4-c4ff73b4c9eb |
| `Hero_Marksman.glb` | the "marksman" tag (the Longshot DMR) | Sci-Fi Weapon Sniper Gun, WhiteDragonPlayland (`SK_Weapon_Sniper`, rest pose): https://www.fab.com/listings/ce8c1704-8a4b-4827-a255-eb702b04eb94 |
| `Hero_Pistol.glb` | the "sidearm" tag (the Service Pistol) | Modern Sci-fi Pistol, zimaBLUE (GLB with the 2K PBR set): https://www.fab.com/listings/f0b59cc8-1a81-416c-9939-70a129c76663 |
| `Enduro.glb` | the Scrapper's "enduro" body | Post Apocalyptic Motorcycle, Rigged Off Road Enduro Bike, RetroStyle Games (the Dirty texture set): https://www.fab.com/listings/2ba45f8e-de1d-40c0-b306-3d68839f3d32 |
