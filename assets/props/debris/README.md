# CC0 debris, set pieces, and cliff outcrops

All meshes in `assets/props/debris/`, `assets/props/scans/`, and
`assets/props/rocks/cliff_*.glb` are original CC0 1.0 Blender models built for
Verge. None rely on third-party Fab/Megascans assets.

To regenerate any mesh in Blender 5.3:

```powershell
blender --background --python-exit-code 1 --python tools/blender/props/build_cliffs.py
blender --background --python-exit-code 1 --python tools/blender/props/build_props.py
```

- **Cliffs (`assets/props/rocks/cliff_*.glb`)**: normalized to `1.0 m` across
  and grounded at `y = 0`. `Planet.scan_material` pairs them with Verge's
  shared CC0 `Rock051` / `Rock060` PBR maps in `assets/textures/`.
- **Debris (`assets/props/debris/*.glb`, 21 meshes)**: normalized to `1.0 m`
  across, `y <= 0.45 m`, within the triangle budgets enforced by
  `tests/scanned_debris_tests.gd`.
- **Set pieces (`assets/props/scans/*.glb`, 19 meshes)**: built to exact
  collision dimensions (`AshfrontMap.SCRAP` and `_cover_scan`), verified by
  `tests/scan_props_tests.gd`.

Both debris and set pieces are shaded by `GroundDress.scan_material` using
shared CC0 PBR textures in `assets/textures/` (`Concrete035`, `Asphalt021`,
`Bricks097`, `CorrugatedSteel009`, `SteelWorn`, `WoodPlanks`, `Ground037`,
`Ground031`, `gear/rubber`).
