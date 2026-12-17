# Concourse verification · Phase 1B

16 December 2026 · Godot 4.7.2 stable · Windows · Vulkan Forward+ · RTX 5070

**Hold additional visual detail.** Both camera modes miss the populated frame-time budget. The two views cost about the same. The earlier static plaza images lack the benchmark's player load and cannot establish headroom.

## Populated district tour

Measured on the local working tree based on `a75c3360`. Each run requested a 1600 × 900 window, High, separate render thread, seed 7, 20 seconds of warm-up and 30 seconds of measurement. The original runs did not log the effective viewport size. One controlled player plus 31 stationary visitors and the normal client locals were present. The harness moved the player across eight sites and turned the camera at each. These are solo client measurements, with no network round trips.

| Metric | First person | Third person | [Target](systems/performance.md) |
|---|---:|---:|---:|
| Frames sampled | 1,307 | 1,306 | — |
| Average FPS | 43.6 | 43.5 | Within 15% between views |
| Median frame | 19.50 ms | 19.43 ms | ≤11 ms |
| 99th percentile | 42.47 ms | 43.46 ms | ≤25 ms |
| Frames ≥50 ms | 5 | 6 | ≤5 |
| Physics tick, averaged slowest per second | 9.71 ms | 9.33 ms | ≤9 ms |
| Average renderer CPU | 6.36 ms | 6.10 ms | ≤7 ms |
| Average GPU | 1.76 ms | 1.76 ms | — |
| Mean draw calls | 3,085 | 2,948 | ≤3,500 per frame |
| Errors during measurement | 1 | 1 | 0 |

Mean draw calls do not bound peaks. The GPU figures and physics results point toward CPU work as the first place to investigate. The [previous measurements](systems/performance.md) already missed both frame-time targets at 17.79 and 18.04 ms median. These are historical comparisons. Several things can change between runs, including which visitors are visible, so the difference does not isolate the cost of the new art.

The separate-thread renderer reported an empty image in `_texture_2d_update` once **inside each measured interval**. Earlier [camera notes](systems/camera-and-views.md) mention this error during startup. Startup also logged model ownership warnings. Shutdown reported renderer finalization and leaked resources. Keep these separate from the in-run error.

## Walk and visual checks

Both camera modes completed all 13 waypoints using movement input with the normal local crowd and 31 stand-ins. The route starts on the arrival ring, walks south to Market Row, comes back around the spire, passes east of the fountain and ends at the Ashfront console. The first route hit a stationary visitor near the north exit. The final route takes the open lane through the visitor ring. This checks one reproducible path, not general crowd avoidance or manual play.

| First person | Third person |
|---|---|
| ![Spire from the promenade](art/concourse/verification/first_plaza.png) | ![Spire with the player in view](art/concourse/verification/third_plaza.png) |
| ![Market Row from eye height](art/concourse/verification/first_market.png) | ![Market Row behind the player](art/concourse/verification/third_market.png) |
| ![Ashfront console at the end of the walk](art/concourse/verification/first_console.png) | ![Ashfront console from behind the player](art/concourse/verification/third_console.png) |

- **Seats.** All eight benches use a shared convex hull with rounded ends. Physics rays hit the top at all 32 inside samples and reached the floor at all 32 corner samples outside the curve.
- **Gates.** Reviewed all six development previews and the [launch terrace on Low](art/concourse/verification/gates_wide.png). Ashfront and Frostline are open in the launch view. The other two bays remain sealed. The contrast adjustment is opt-in for the open plaza windows. The travel backdrop keeps the original lighting, and the sealed teaser has its own branch.
- **Performance follow-up.** Repeat the timed tour with one player and the normal locals, then with 32 players. Use the built-in `--probe-process` and `--probe` separately to break down client work. Compare the same route and preset before reducing visual fidelity or changing population.

## Automated tests

The local Godot runs passed **12,284 checks** with zero failed assertions. All 296 offline groups completed with 9,811 checks. The three network runs passed 903, 874 and 696 checks. Hosted CI was not run. The offline process still logged resource cleanup warnings on exit.

The first offline run failed in the Frostline engine test. While the test waited for navigation to bake, enough simulated time could pass for guards to go to sleep. A missing guard then interrupted cleanup, and later groups failed too. In `tests/engine_tests.gd` the test now wakes guards after the bake. Gameplay and assertions are unchanged. A separate rerun of the affected groups plus the plaza passed 867 checks, excluded from the total above.

## Phase 1C · Crowd and renderer profiling

Repeated the High first-person tour with the normal locals, seed 7 and the same 20 s warm-up and 30 s sample. The full case adds 31 stationary, equipped visitors around arrival. Each row ran separately.

| Players | Render thread | FPS | Median | p99 | Frames ≥50 ms | In-run errors |
|---|---|---:|---:|---:|---:|---:|
| 1 | Separate | 92.8 | 10.57 ms | 17.48 ms | 0 | 0 |
| 32 | Separate | 44.9 | 18.85 ms | 41.85 ms | 5 | 1 |
| 32 | Safe | 31.2 | 31.35 ms | 57.00 ms | 34 | 0 |

The first two stops near arrival were the slowest with 32 players, at 36.77 and 33.81 ms median. Draw calls averaged 3,067 but peaked at 7,569. With one player the peak was 2,366. The benchmark now saves a `districts` array in the plaza JSON with coordinates, frame count, median, p99, peak draws and logged error count. A renderer message can arrive after the work that triggered it.

At the fixed spawn camera, `--probe` counted 4,030 visible mesh instances across 31 visitors. Disabling their shadows temporarily took draws from 6,895 to 2,492. Hiding those bodies took the count to 1,846. The separate `--probe-process --probe-frames 26` run estimated the biggest changes when pausing skin updates (18.65 ms) and actor simulation (17.02 ms) across 143 actors. Those measurements overlap. They cannot be added together or attributed solely to visitors.

The empty texture update was logged at the first stop in the populated separate-thread test. The Safe comparison missed both timing targets by a wider margin. Keep the renderer setting unchanged. Further diagnosis should isolate the first gear inspection and any new label glyphs drawn at arrival. The trigger is still unconfirmed.

### Rejected experiments

Combining the meshes of stowed weapons by material caused script errors with folding blades during setup. Restricting this to guns with shared material instances avoided those script errors. That third-person run reached 45.0 FPS, 18.89 ms median, 44.02 ms p99 and 7,956 peak draws. It still missed budget and had a worse p99 than the earlier third-person tour. Neither change was retained. The absence of an in-run texture error on that last run does not establish a fix.

## Phase 1C · Jetpack shadows

Other players in the Concourse now use one shadow mesh for the jetpack shell and both fixed nozzle housings. The visible meshes and materials stay in place. The fitted straps, markers, flames, wings, boots, weapons and the camera wearer's own rig are unchanged. Each jetpack tier shares its geometry across visitors. The shadow follows the rig and is excluded from fitting.

At the same fixed spawn camera, the original probe counted 1,250 shadow-casting surfaces across the visitors. The new probe counted 723. That removes 17 surfaces per visitor with the starter pack. Total draws fell from 6,895 to 4,768, a 31% reduction. The benchmark's temporary shadow-off check now hides shadow-only meshes, since turning their shadows off would make them visible. Use the normal fully rendered measurement for comparisons.

| Populated tour | Mean draws | Peak draws | FPS | Median | p99 | Texture errors |
|---|---:|---:|---:|---:|---:|---:|
| First person before | 3,067 | 7,569 | 44.9 | 18.85 ms | 41.85 ms | 1 |
| First person after | 2,406 | 6,139 | 44.8 | 18.92 ms | 42.38 ms | 1 |
| Third person before (Phase 1B) | 2,948 | Unrecorded | 43.5 | 19.43 ms | 43.46 ms | 1 |
| Third person after | 2,419 | 6,516 | 41.0 | 20.84 ms | 46.71 ms | 2 |
| Third person repeat | 2,419 | 6,540 | 43.5 | 19.47 ms | 44.69 ms | 1 |

The change reduced average draws by 22% in first person and 18% in third person. The first two stops in first person took 36.69 and 33.22 ms median. There is no clear FPS improvement. Peak draws and frame times are still over budget. Investigate the CPU cost of posing and stepping other players before increasing the art load. The texture update error also remains open.

The fixed-camera capture and both new third-person runs were 1920 × 1080 despite the window size requested by the benchmark. The harness now logs the viewport and includes it in saved results. The earlier effective resolutions are unknown, so the timing comparisons are indicative.

The local headless rerun passed 308 checks in `hung_shadow,rig_models,flight_rig,plaza,plaza_life,still_display`. The new vertex checks covered all three tiers and confirmed that identical packs reuse a mesh. Godot reported leaked rendering resources on shutdown. The full offline and network suite counts above belong to Phase 1B.

## Phase 1C · Character animation and CPU · 17 December

The script profiler pointed to repeated writes to transforms above entire equipment trees. The actor now avoids reassigning an unchanged heading or hand position and pitch. Idle melee visuals compare the interpolated transform before writing and combine both rotation changes. These changes apply across worlds and keep the simulation ticks and inputs intact.

Only the Concourse changes its pose schedule. Other players use the same zoom-adjusted thresholds as locals. Inside 15 m, visible characters still update every frame. Outside that range the existing pose budget handles less frequent updates. Distant offscreen bodies beyond 90 m use a 24-frame interval and refresh on re-entry. Empty weapon holders on locked bystanders skip the hand reset on frames without a pose, except during a switch or toy action. The camera owner keeps the existing animation schedule.

The headless script profiler averaged 30.22 ms before and 22.63 ms after. Three broken samples were excluded by the profiler in the first run. The 16 s headless samples had profiler overhead and variable spikes. Use them to identify work, not as a measure of gameplay FPS.

The same 32-player High tour ran with a separate render thread and seed 7. The first two arrival stops fell from 36.69 and 33.22 ms median to 22.30 and 18.41 ms in first person. The before values below are from the last jetpack runs. These comparisons are across sessions, with stationary stand-ins and normal moving locals.

| Populated tour | FPS | Median | p99 | Mean draws | Peak draws | Frames ≥50 ms | Texture errors |
|---|---:|---:|---:|---:|---:|---:|---:|
| First person before | 44.8 | 18.92 ms | 42.38 ms | 2,406 | 6,139 | 6 | 1 |
| First person after | 58.6 | 16.05 ms | 35.16 ms | 2,332 | 5,365 | 3 | 4 |
| Third person before (repeat) | 43.5 | 19.47 ms | 44.69 ms | 2,419 | 6,540 | 7 | 1 |
| Third person after | 61.8 | 15.63 ms | 33.89 ms | 2,266 | 5,558 | 2 | 3 |

Both new runs logged 1920 × 1080. Neither met the 11 ms median, 25 ms p99 or 3,500 peak draw target. The renderer logged empty texture updates at the first stop in both views. Keep the amount of detail and the population steady while investigating. The tests use equipped stationary stand-ins. Watch moving players at the distance boundaries during a live playtest.

Local CPU regression runs passed 1,051 checks in six groups and 335 in sixteen additional groups, with zero failures. The full suite was not rerun for these edits. Cleanup warnings remain at shutdown.

### Visitor isolation at arrival

The new `--probe-visitors` mode uses the fixed spawn camera with 31 equipped visitors. It leaves actor physics active, runs 15 settling frames and samples 120 frames per state. It restores the normal scene between changes. Draw calls are the final frame of each interval.

| State | Median frame | Draw calls |
|---|---:|---:|
| Normal | 16.80 ms | 3,832 |
| Hide 3,720 visible equipment nodes | 16.72 ms | 2,073 |
| Restore | 17.40 ms | 3,832 |
| Pause 31 visitor skin subtrees with equipment visible | 14.58 ms | 3,831 |
| Restore | 16.84 ms | 3,831 |

Hiding the gear removed many draws but changed timing by less than the variation between normal samples. Pausing the skin subtrees saved about 2.5 ms compared with the adjacent normal intervals. This includes animation, skeleton modifiers and other visual updates. It cannot isolate a single function. The camera here differs from the rotating tour, so do not extrapolate that saving across the route. Profile those updates at the first two stops before removing visual detail.

### Fixed arrival comparisons · 17 December

Use the first-person command below with `--probe-arrival --probe-frames 120`
in place of `--save`. Keep the console log. The probe uses the first two
tour positions, (0, 1, 12) and (9, 1, 30), facing the well at pitch −0.05.
It settles for three seconds at each stop, then brackets each change with
normal samples. It waits 20 frames before sampling each state and checks
the camera after each interval. Stand-ins stay equipped and the locals
continue their routines.

- **Clips paused** holds each visitor's AnimationPlayer at its current time.
- **Modifiers off** disables active SkeletonModifier3D children, including
  joint limits, while clips continue.
- **Gear fixed** holds visible equipment meshes in world space. This tests
  transform propagation. Gear scripts and bone attachments still run.

Compare each median with both surrounding normals and check the final
draw count for an unexpected change. These effects can overlap. Repeat
small differences before acting on them. Headless runs exercise the probe
but cannot establish rendered frame cost.

First windowed pass (`.godot/arrival/window.log`), Godot 4.7.2, RTX 5070,
1920 × 1080 High, separate thread, first person, seed 7, 20 s warm-up,
120 frames per state. Both camera checks passed. The 31 equipped visitors
had 1,271 active modifiers and 3,720 visible gear meshes.

| State in run order | Stop 1 median ms | Stop 2 median ms |
|---|---:|---:|
| Normal | 18.656 | 18.239 |
| Clips paused | 17.368 | 18.329 |
| Normal | 17.380 | 18.625 |
| Modifiers off | 17.362 | 19.431 |
| Normal | 17.212 | 19.535 |
| Gear fixed | 16.448 | 19.445 |
| Normal | 17.880 | 19.709 |

Final-frame draws ranged from 4,785 to 4,819 and 5,272 to 5,287.
Holding gear still saved 1.10 ms and 0.18 ms relative to the mean of the
two adjacent normal medians. The second difference was smaller than the
drift between those normals. Neither animation nor modifiers gave a clear
gain across both stops. Repeat gear measurements in reverse stop order
and isolate gear script work before changing visuals. Empty texture errors
appeared before sampling and four times between stops, with none logged
within either seven-sample block. The render thread may report late.

### Idle equipment updates · 17 December

The `idle_gear` test observed unnecessary transform notifications below
the skin root, idle gun, held model, slung weapon and visor strip before
the change. All five now stay quiet at rest. The tests also displace the
gun, model and skin, change seats and change health to verify recovery.
The skin defers the weapon fitting list until its kit check changes.

The new `--probe-gear` option runs alone or after `--probe-arrival`. It
times 31 batches after one warm-up batch, with zero time step and one
update per equipped visitor. The headless smoke run used seed 7 with
the stops reversed (`.godot/arrival/reverse.log`). Other headless tests
were active. Treat these medians as leads only.

| Work across 31 visitors | Median µs |
|---|---:|
| Holsters, switching, folding and grip placement | 563 |
| Armor, pack, suit and fit checks | 247 |
| Helmet, lamp and vitals | 306 |
| Flight rig | 94 |
| Body attitude and boarding | 206 |

This excludes `Gun.tick`, rendering and the normal pose schedule. For
the windowed comparison repeat the original profile, then add
`--reverse-arrival --probe-gear` on the second pass. Keep separate logs
and compare normal intervals first. No rendered speedup has been verified
for the idle equipment changes.

### Windowed equipment comparison · 17 December

Both runs completed at 1920 × 1080 High with the same seed, view, renderer,
visitors and sample lengths as the original. Each entry is the median of
four normal interval medians in ms. Lower is faster. Logs live under
`.godot/arrival/`.

| Log | Stop 1 | Stop 2 |
|---|---:|---:|
| window.log (before) | 17.63 | 19.08 |
| idle-forward.log | 18.26 | 20.23 |
| idle-reverse.log | 18.30 | 19.82 |

Both passes were slower than the earlier baseline. The reverse run included
a 27.184 ms normal interval at stop 2. The timing variation and lack of
an interleaved baseline leave the cause unresolved. Holding gear still
helped at stop 1 in both runs. At stop 2 it helped in forward order but
was slower than both adjacent normal intervals in reverse order.

The reverse run measured 555 µs for weapons, 250 µs for worn kit, 311 µs
for visor, 144 µs for rig and 208 µs for attitude per batch of 31 skins.
Empty texture messages continued before and between stops, with none
logged inside the timed blocks. Compare both versions in one session
before deciding whether to keep the performance changes.

## Reproduce

From the repository root, use Godot on PATH. Run timing tests alone. Keep generated captures under the ignored `.godot` directory.

For the CPU profile, run `godot --headless --path . -s res://tools/profile/profile.gd -- --out .godot/phase1c/profile --top 18 --spikes 0.05 -- --mode solo --world plaza --players 32 --bots 0 --look --seed 7 --graphics 0 --warmup 10 --seconds 16`. For the visitor comparison, append `--probe-visitors` to the first-person timing command and omit `--save`. The probe prints its results to the console.

For Phase 1C, repeat the first-person command with `--players 1`, then with 32 and `--render-thread safe` for the renderer comparison. Give each run a separate save path. For the fixed-camera probes use 32 players, separate thread and `--warmup 12`. Replace the save option with `--probe` or `--probe-process --probe-frames 26` in separate runs.

```powershell
$out = (New-Item -ItemType Directory -Force .godot/phase1b).FullName
foreach ($view in 'first','third') {
    godot --windowed --render-thread separate --path . res://tests/frame_bench.tscn -- --mode solo --world plaza --bots 0 --players 32 --look --graphics 0 --seed 7 --seconds 30 --view $view --save "$out/$view.json"
}
```

The walk harness steers the controller toward waypoints and pauses for captures. The fixed simulation step below makes the route reproducible. Do not use it to measure FPS.

```powershell
foreach ($view in 'first','third') {
    godot --windowed --fixed-fps 20 --path . res://tests/frame_bench.tscn -- --mode solo --world plaza --bots 0 --players 32 --look --graphics 0 --seed 7 --warmup 4 --walk-plaza "$out/walk" --view $view
}
New-Item -ItemType Directory -Force -Path "$out/dev","$out/launch" | Out-Null
godot --windowed --resolution 1280x720 --path . res://tests/visual_check.tscn -- "$out/dev" --gates-only
godot --windowed --resolution 1280x720 --path . res://tests/visual_check.tscn -- "$out/launch" --gates-only --playtest --low
```
