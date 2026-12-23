# What a watch portal looks like

Rules for the look of a squad portal (`Portal`, opened from the watch or the
war table). These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing it, and keep it up to date in the
same PR. Where portals lead and who may use them is `docs/DESIGN.md` "Squad
portals"; walking through one is `docs/systems/online.md`; its sounds are
`docs/systems/audio.md`.

## Open Window (Caleb's pick, 22 December 2026)

A clean cut in the air with the other place right behind it: an upright oval
(`PortalOpening.SIZE`, 1.8 by 2.5 m) standing on the ground, one thin steady
edge, the place's colour on the ground in front, and a few specks of its
weather drifting out. No frame, no pad, no swirl over the view.

- `Portal` keeps the timing and the plain greybox ring, which a server and
  the headless tests see. `Look.portal_opening` gives the look
  (`core/visual/portal_opening.gd`, `portal_opening.gdshader`) and `Portal`
  calls its `show_open`. First and third person see the same thing.
- It opens as a slit that runs up, then parts (`show_open`), over
  `unfold_time`: a moment at home, the whole countdown out in a world.
- `Portal.surface` is the hidden sheet the way through starts from. It is
  the size of the opening (`Portal.opening`); change them together.

## The place inside is a picture, never a second camera

A live view would draw a world twice, and the other world is not even
loaded. Each place has a picture of itself taken all the way round from
where a portal lands you (`WorldDef.portal_view`, `Portal.HOME_VIEW`). The
shader lays it on a floor and a far wall (`portal_reach`) and traces the
eye's ray to them, so its ground meets yours and the view shifts as you
move. The picture settings of the world you stand in are undone (`grade`),
so Ashfront is as red seen from Frostline as from home. The eye counts as
no higher than `look_height`, so you see the place and not only its ground.

Take a picture again when an arrival changes a lot, and for a new world
(without one, its portal shows only its light):

```
godot --path . --resolution 1024x1024 res://tests/visual_check.tscn -- <dir> --portal-views-only --places <id>
python3 tools/portal_views/crop.py <dir> <id>
```

The way it faces is `HEADINGS` in `crop.py`: pick what says the place at a
glance, since from 3 m only about 35 degrees of it show. Import it for the
graphics card with mipmaps (`compress/mode=2`, high quality), as the others.

## Colours

`Portal.color_of`: home is warm white, a world its `portal_color` or else
its gate's colour. No two places share one, and none is red:
`BARRED_COLOR` means only "not your squad", whose place is dimmed too.

## Cost

One sheet, one light with no shadow (it fades out from 40 m) and 14 small
particles: 5 draw calls with the sign, counted in the home base by
`--portal-look-only --shots opening`. The picture (about 4 MB on the
graphics card) loads off the main thread. `Main._warm_passage` draws an
opening once soon after the game starts, so the first portal compiles
nothing. Not yet timed on the reference PC.

`--portal-look-only` takes the four matched views; `tests/portal_look_tests.gd`
holds the rules above.
