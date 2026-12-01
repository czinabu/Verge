# Blender tools

Verge's animation clips are written as data and built by Blender running
headless (the `bpy` module, version pinned in `BPY_VERSION`, installed by
`run.sh` on first use). Nobody needs Blender open: the Python here is the
source, and every clip file is rebuilt from it.

- `vb.py`: shared helpers. Loads a game body (`assets/characters/humans/body_*.glb`)
  so clips fit the skeleton the game ships, puts a melee model in the hand,
  sets up a plain studio and renders.
- `keyer.py`: turns a clip spec into a clip (IK hands and feet, arcs through the
  keys, the trunk turning from the hips up), bakes it, checks it against the
  melee rules (the weapon arm's reach, the zone in front of the eyes) and exports
  it with its timing marks.
- `clips/<set>.py`: the specs, one file per weapon or set.
- `build_clips.py`: builds a set, renders each clip from the side, the front and
  the eyes (GIF and contact sheet), and with `--export` writes the clips-only GLB.
- `render_clips.py`: renders any clip already on a body, such as the library's.

```
tools/blender/run.sh tools/blender/build_clips.py -- --set sword --out /tmp/sword        # build and render
tools/blender/run.sh tools/blender/build_clips.py -- --set sword --norender \
    --export assets/characters/humans/clips/verge_sword.glb                                # write the game's file
tools/blender/run.sh tools/blender/render_clips.py -- --clips Sword_Light_A --weapon sword --out /tmp/lib
```

The export writes `<file>.glb` (the armature and the clips, no meshes; track
paths match every body, so the game adds them to a body's animation player as
they are) and `<file>.glb.marks.json` (each clip's timing marks in frames at 30
a second: windup start, the swing's lead, the hit, the end of the
follow-through, back at ready). Rename the marks file to `<file>.marks.json`
beside the clip in `assets/`.

The eye view is placed where the game's first-person camera is
(`ActorSkin.eye_point`), with the head and hair hidden as the game hides them,
so a clip is checked from the eyes before it reaches the game.
