# Floating world text (holograms)

Rules for the words that hang in the world: every `Label3D` in a world, the
plaza, the base, the arena or a race (signs, name tags, prompts, checkpoint
numbers, boards). Read this before adding or restyling one, and keep it up
to date in the same PR.

## One look, put on by `Look`

- Gameplay and map scripts keep making plain `Label3D`s (text, size, colour,
  billboard). `Look._on_node_added` hands each one to `HoloText.dress`
  (`core/visual/holo_text.gd`), view only, never headless.
- The words: the label's own hue made bright (plain white or grey becomes
  the systems cyan, `UiTheme.SYSTEM`), unshaded, in the shared face
  (`HoloText.font`, the game's Rajdhani opened up a little), with a dark
  outline so they read against a bright sky. The words never flicker:
  readability comes first.
- The plate: words that float (any billboard label, or one with meta
  `holo_plate` true) get a faint projected field behind them: dark glass,
  screen-space scanlines, a slow sweep, a frame with corner brackets and a
  lit emitter edge along the bottom. Under it, a very faint fan of light
  rises from a small lens point (the projection), except over a body's head
  (a label whose parent is an `Actor`) or where meta `holo_beam` is false.
- Words printed on a wall, a screen, a board or the ground (not billboarded)
  get the words only, unless they float and ask for the plate.
- Opt out with meta `holo` false: text that belongs to the watch, the phone,
  a gun's readout, the emote wheel, a speech panel or the title screen keeps
  its own look. A screen-sized marker (`fixed_size`) gets the words only.

- A label made while a place goes up under the lane has its letters drawn off
  the frame first (`await Look.letters(self, text, font_size)`) and is dressed
  in the same step (`Look.dress_label_now`): one shop sign's letters cost 15 ms
  the first time they show (`smooth-trips.md`).

- Names of things on show are not holograms: they are printed on a plate
  fixed to what holds the thing (`HomeBase._name_tag`, home-base.md "Names
  and cards"). A hologram is for what a machine projects.
- A card read against clutter takes darker glass (meta `holo_glass`, 0 to 1;
  the more solid, the less it glows) and more room round its words (meta
  `holo_margin`, a multiple), as the base's item card does.

## Prompts

What a key does to a thing lies on that thing like light thrown on it, never
flat on the screen (the December 2026 interface review; Caleb picked this
look over a tag floating above the thing). `WorldPrompt` (`core/ui/world_prompt.gd`)
draws it: the key as a key cap, the words beside it, and at most one smaller
line under them. View only; each view that offers something has one (`Hud`,
the base's HUD, `PlazaView`, `RaceView`, the arena's HUD) and calls
`offer(thing, "[F] ...")` every frame, `null` for nothing.

- An `Interactable` gives its size from its collision (`prompt_box`), so a
  new one needs nothing. A marker you stand at (a portal, a desk, a booth)
  has its prompt on its "Screen" child, or where its meta "prompt_at" says:
  a point on the thing, in the marker's frame. Set one or the other on a new
  marker, or the prompt hangs in the air over the spot you stand on.
- Written "[F]" as ever; `WorldPrompt` puts in the bound key. Words with no
  key ("Taken") get no key cap.
- It lies along the top edge of the side facing you, over the crosshair
  and never on it. A console's lies on its cabinet, clear of its screen's own
  words (`Interactable.words_above`, `prompt_box`). Seen more than `most_turned` degrees edge-on it stands up off
  the side, to stay readable.
- It is the same size on the screen near and far, drawn over whatever is in
  front of it, kept in view when a marker is behind you, and placed after the
  camera has moved. It grows with the player's text size; high contrast puts
  a dark plate behind it.
- It hides with its HUD and with `show_aim(false)`, and a mirror leaves it
  out (`Mirror.HELD_LAYER`).
- The line under the crosshair is only for what belongs to no thing out
  there: signing out, banking, healing, a reload, where to land, the tour's
  hints. Never put a prompt for an object there.

`tests/world_prompt_tests.gd` checks it; look at it with
`visual_check.tscn -- <dir> --prompts-only [--place range,base,plaza]
[--kinds talk,shop]`.

## Cost

- One shared shader, one material per billboard mode, depth test and
  sidedness (`HoloText._material`), the colour and size per plate as
  instance uniforms: a plate is one more transparent draw and no script
  work a frame. Scanlines, sweep, flicker and the beam all run on the GPU.
- The plate copies its label's layers and visibility range, so a name tag
  that fades at 14 m takes its plate with it. Words with no range of their
  own keep showing far off, but their plate stops at
  `plate_range_per_metre` times its width (at least `plate_min_range`),
  so a place full of signs draws only the plates near enough to matter.
- A plate follows its words when they change (a countdown, a board of
  times): `Look._refit_holo_labels` looks at `holo_refits_per_frame`
  labels a frame, in turn, never all of them.
- A plate that turns to face you keeps its node's scale, as a `Label3D`'s
  own billboard does, so words under a shrunk parent (the room names on the
  base's plan table, a miniature) get a plate and beam their own size, not
  a full-size wall over the table.
- Never put a `ShaderMaterial` on a `Label3D` itself: Godot does not hand
  the glyph texture to an override, so the words vanish into boxes.

## Checking it

`tests/holo_text_tests.gd` checks the colours, which labels get plates,
the opt-outs, shared materials and refitting. The drafts render on the
Test Range: `visual_check.tscn -- <dir> --holo-text-only` (plain, words
only, and as dressed in the game, near and far). The plan table's names:
`--holo-plan-only` (`--tag`, `--bare` for no plates). To find a plate out of
proportion anywhere, `--holo-survey-only [--place <id>]` lists every plated
label in the base, the Concourse and each world with the size its words and
plate are drawn at, flagging scaled, big and small ones.
