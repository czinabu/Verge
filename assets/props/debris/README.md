# Scanned debris and cliffs (free Megascans)

Rubble, scrap and cliffs from free Quixel Megascans on Fab, under the Fab
Standard License: free, any engine, commercial use, no credit, but they may
ship only inside the game, never handed out as loose files. So the converted
files are not in this public repository. Without them the game draws its own
made pieces (`GroundDress.debris_mesh`) and rocks (`PlanetProps`).

To put them in place, download each one below from Fab at Medium quality
(the FBX zip), unzip each into its own folder in one downloads folder, and run

```
godot --headless --path . -s tools/megascans/ms_import.gd -- <downloads folder>
godot --headless --path . --import
```

which writes the meshes (`.glb`, thinned to a game's budget) and their maps,
shrunk, here and the cliffs into `assets/props/rocks` (`cliff_*`). The table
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
| `cliff_sharp` (rocks) | Sharp Cliff (rcygn) |
| `cliff_quarry` (rocks) | Quarry Cliff (ubotbfjda) |
| `cliff_coast` (rocks) | Huge Nordic Coastal Cliff (venrdcgga) |
