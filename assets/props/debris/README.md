# Scanned debris, set pieces and cliffs (free Megascans)

Rubble, litter, barricade walls, barrels, scrap, broken concrete, burnt trees
and cliffs from free Quixel Megascans on Fab, under the Fab Standard License:
free, any engine, commercial use, no credit, but they may ship only inside the
game, never handed out as loose files. So they are committed only because
this repository is private: it must stay private while they are in it (or
they come out again). Without them the game still runs and draws its own made
pieces (`GroundDress.debris_mesh`), plain boxes (`ScanProps.draw`) and rocks
(`PlanetProps`).

To add one, or bring them all back, download each one below from Fab at Medium quality
(the FBX zip), unzip each into its own folder in one downloads folder, and run

```
godot --headless --path . -s tools/megascans/ms_import.gd -- <downloads folder>
godot --headless --path . --import
```

which writes the meshes (`.glb`, thinned to a game's budget) and their maps,
shrunk, here, the set pieces into `assets/props/scans` and the cliffs into
`assets/props/rocks` (`cliff_*`). Then set the maps' import to VRAM compressed
with mipmaps (and the `_NormalGL` ones as normal maps). The table
in `tools/megascans/ms_import.gd` says which download each one comes from.

| In the game | Fab download |
| --- | --- |
| `chunk_concrete_a`, `chunk_concrete_b` | Concrete Rubble (rhlxZ) |
| `chunk_cinder` | Broken Cinder Blocks (rieq0) |
| `slab_concrete` | Concrete Debris (vlsscck) |
| `slab_asphalt` | Asphalt Debris Pack (tlhjacuva) |
| `plate_sheet` | Urban Shanty Town Sheet Metal Corrugated 02 (xmoobai) |
| `plate_scrap` | Industrial Abandoned Factory Debris Scrap Metal Rusted (xjijfel) |
| `rod_bar` | Industrial Dock Scrap Bar Metal Rusty 01 (ydpfdjn) |
| `rod_beam` | Military Trenches Ground Beam Metal Rocky (ydzncev) |
| `pile_bricks` | Bricks Rubble (rirxx) |
| `pile_construction` | Construction Rubble (rimaG) |
| `pile_concrete` | Urban Ruin Rubble Pile Concrete M (xjiiee3) |
| `pile_ruin` | Urban Ruin Rubble Pile Concrete L (xjiocea) |
| `pile_spill` | Concrete Rubble Pile (ujriaadga) |
| `pile_brick_spill` | Industrial Abandoned Factory Rubble Pile Brick L (xeznehd) |
| `litter_ammo` | Military Ammo Can (uephdgehw) |
| `litter_box` | Military Trenches Storage Box Metal Rusted (vlqjdbr) |
| `litter_crate` | Military Wooden Box (ud4nfhofa) |
| `litter_crate_long` | Wooden Ammo Crate (ue1jcibfa) |
| `litter_wheel` | Rusty Wheel (vj2meecs) |
| `litter_tank` | Rusty Metal Tank (wcvodhd) |
| `cover_barrier` (scans) | Old Concrete Barrier (vkurdfd) |
| `cover_sandbag_a` (scans) | Military Trenches Wall Extrusion Metal Corrugated 02 (ydxkaf0) |
| `cover_sandbag_b` (scans) | Military Trenches Wall Mixed (ydxlegi) |
| `cover_sheet_a` (scans) | Military Trenches Wall Metal Corrugated 09 (ydxmbed) |
| `cover_sheet_b` (scans) | Military Trenches Wall Metal Corrugated 12 (ydxkbamga) |
| `barrel_a`, `barrel_b` (scans) | Rusty Metal Barrel (tewscfuda, ui1maewga) |
| `scrap_generator` (scans) | Industrial Junkyard Scrap Generator Rusty (xgziege) |
| `scrap_fuel_tank` (scans) | Industrial Sawmill Fuel Tank Metal Rusty 01 (ybzhaix) |
| `scrap_drum` (scans) | Urban Gas Station Barrel Metal Rusty (yhejbjh) |
| `ruin_pipe` (scans) | Concrete Pipe (vilidio) |
| `ruin_beam_a`, `ruin_beam_b` (scans) | Urban Ruin Beam Piece Concrete S 01, 02 (wmklbf1, wmklbcq) |
| `ruin_frame` (scans) | Urban Ruin Building Structure Concrete M 02 (wmklbaq) |
| `ruin_wall_a`, `ruin_wall_b` (scans) | Broken Wall (slunl, taqgH) |
| `tree_burnt_a`, `tree_burnt_b`, `tree_burnt_c` (scans) | Military Trenches Tree Burnt 01, 03, 04 (ydytdb3, ydytdbi, ydytcjk) |
| `cliff_sharp` (rocks) | Sharp Cliff (rcygn) |
| `cliff_quarry` (rocks) | Quarry Cliff (ubotbfjda) |
| `cliff_coast` (rocks) | Huge Nordic Coastal Cliff (venrdcgga) |
