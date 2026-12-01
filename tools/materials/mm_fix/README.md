# Material Maker command-line export crash fix

Material Maker 1.8 crashes on `--export-material` with an access violation
(exit code -1073741819 / 0xC0000005) right after it prints "Output dir:".
Upstream issue: RodZill4/material-maker#1506.

Cause: the `mm_renderer` autoload creates its local RenderingDevice on a
worker thread and does not wait for it. The main scene (`parse_args.gd`)
starts the export in its `_ready` and compiles a compute shader on
`mm_renderer.rendering_device` while it is still null.

Fix: `mm_wait_device.gd` is registered as one more autoload. Autoloads run
`_ready` in order, before the main scene, so it blocks (up to 30 s) until
the renderer's device exists and its thread has finished.

## Installing

1. Copy `mm_wait_device.gd` next to `material_maker.exe`.
2. Create `override.cfg` next to `material_maker.exe` (Godot reads it at
   startup and merges it into the project settings) with the absolute,
   forward-slash path to the script:

   ```
   [autoload]

   mm_wait_device="*C:/Users/caleb/AresAssets/tools/material_maker/mm_wait_device.gd"
   ```

   The `*` makes it a singleton node so its `_ready` runs. The script lives
   outside Material Maker's packed project, so the path is absolute.

The editor itself is unaffected: the wait returns as soon as the device is up
(it prints `mm_wait_device: rendering device ready after N ms`).
