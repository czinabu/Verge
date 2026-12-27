# Asset licenses

Everything in `assets/` comes from free packs under permissive licenses. All
3D models, textures and skies are CC0 1.0 (public domain): no attribution is
required, and they can ship in a commercial game. The font is under the SIL
Open Font License. Credit is given here anyway.

Only add assets whose license allows redistribution in a public repository,
and add a row for each new source.

| Folder | What | Author | License | Source |
| --- | --- | --- | --- | --- |
| `assets/characters` `George` `Leela` `Mike` `Stan` | Animated Mech Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/animatedmech.html |
| `assets/characters` `Enemy_*` | Cyberpunk Game Kit | Quaternius | CC0 1.0 | https://quaternius.com/packs/cyberpunkgamekit.html |
| `assets/characters/humans` `rig_m` | Ultimate Modular Men (`Swat` repacked as GLB with its animations; kept only as the source `tools/human_rig` carries the game's own clips from) | Quaternius | CC0 1.0 | https://quaternius.com/packs/ultimatemodularcharacters.html |
| `assets/characters/humans` `rig_f` | Ultimate Modular Women (`Soldier`, repacked and kept the same way) | Quaternius | CC0 1.0 | https://quaternius.com/packs/ultimatemodularwomen.html |
| `assets/characters/humans` `body_m` `body_f` and their textures | Universal Base Characters, Standard (`Superhero_Male` and `Superhero_Female` with the pack's hairstyles and eyebrows, rebuilt by `tools/human_rig` with textures shrunk to 2048 and 1024) | Quaternius | CC0 1.0 | https://quaternius.itch.io/universal-base-characters |
| `assets/characters/humans` `body_rm` `body_rf` and their textures | Universal Base Characters, Source tier (`Regular_Male` and `Regular_Female` from `ubc_source`, with the Standard tier's hairstyles, rebuilt by `tools/human_rig` with hair textures shrunk to 1024) | Quaternius | CC0 1.0 | https://quaternius.itch.io/universal-base-characters |
| `assets/characters/humans` `body_m` `body_f` `body_rm` `body_rf` (animations) | Universal Animation Library, Source tier (bought; the Unreal-Godot `UAL1.glb`), and Universal Animation Library 2, Source tier (bought; `Unreal-Godot/UAL2.glb`) (clips carried onto the bodies by `tools/human_rig`) | Quaternius | CC0 1.0 | https://quaternius.itch.io/universal-animation-library |
| `assets/characters/humans/clips` `verge_sword` `verge_grips_m` `verge_grips_f` `verge_grips_rm` `verge_grips_rf` | The game's own clips and fitted finger grips, keyed in Blender by `tools/blender` on the bodies above (only bone rotations, no meshes) | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/characters/humans/clips` `verge_fists_m` `verge_fists_f` `verge_fists_rm` `verge_fists_rf` | The bare hands' clips, keyed from whole-body poses in Blender by `tools/blender/clips/fists.py` | Made for this project | Project's own | |
| `assets/characters/humans/clips` `verge_crouch_m` `verge_crouch_f` `verge_crouch_rm` `verge_crouch_rf` | The crouched stand, the crouched walks and the slide, posed from scratch in Blender by `tools/blender/clips/crouch.py` (only bone rotations, no meshes) | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/characters/humans/clips` `verge_roll_m` `verge_roll_f` `verge_roll_rm` `verge_roll_rf` | The ground roll over each shoulder and the step back, posed from scratch in Blender by `tools/blender/clips/roll.py` (only bone rotations, no meshes) | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/characters/humans/clips` `verge_jump_m` `verge_jump_f` `verge_jump_rm` `verge_jump_rf` | The jump, the running leap off either foot, the long fall and the two landings, posed from scratch in Blender by `tools/blender/clips/jump.py` (only bone rotations, no meshes) | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/characters/humans/clips` `verge_gait_m` `verge_gait_f` `verge_gait_rm` `verge_gait_rf` | The forward run and the sprint, keyed in Blender by `tools/blender/clips/gait.py` from motion capture: CMU Graphics Lab Motion Capture Database subjects 35 (jogs) and 16 (runs), in Bruce Hahne's BVH conversion, averaged and mirrored into one cycle each by `tools/blender/mocap/gait_cycle.py` (only the derived tables in `tools/blender/clips/mocap/` are kept, no capture files) | CMU Graphics Lab | Free for research and commercial use, no credit required ("This data is free for use in research and commercial projects worldwide"; the acknowledgement it asks for applies to published papers) | http://mocap.cs.cmu.edu |
| `assets/characters/humans/ubc_source` (Regular male and female, heads, hairstyles, beards, textures; unedited glTF exports, hashes match the source copy) | Universal Base Characters, Source tier (bought by Quaternius's customers, re-shared with its own `License_Source.txt`, CC0 1.0 Universal) | Quaternius | CC0 1.0 | https://quaternius.itch.io/universal-base-characters |
| `assets/buildings` | The game's own building models, built in Blender from code by `tools/blender/build_buildings.py` (`tools/blender/buildings`) | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/buildings/ashfront/forge.glb` | Ashfront's Forge, built in Blender from code by ChatGPT (GPT-6.3 Astra) for this project; its script is `tools/blender/astra/forge.py` | Made for this project | CC0 1.0 | `tools/blender/astra` |
| `assets/buildings/plaza/gate.glb` | The Concourse's world gate arch, built in Blender from code by ChatGPT (GPT-6.3 Astra) for this project; its script is `tools/blender/astra/gate.py` | Made for this project | CC0 1.0 | `tools/blender/astra` |
| `assets/props/ice/beacon.glb` | Frostline's warm beacon, built in Blender from code by ChatGPT (GPT-6.3 Astra) for this project; its script is `tools/blender/astra/beacon.py` | Made for this project | CC0 1.0 | `tools/blender/astra` |
| `assets/weapons/verge` `Verge_*`, `attachments/Verge_Att_*` and `melee/Verge_*` | The game's own guns, attachments and melee weapons, built in Blender from code by `tools/blender/build_guns.py` (`tools/blender/guns`) and `tools/blender/melee.py` | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/weapons/verge` `Verge_*_Wear.png`, `assets/textures/gear/gun_detail.png` | The guns' and attachments' baked wear and markings, and the grain they share, made from code by `tools/blender/gunskin.py` and `tools/materials/gun_detail.py` (lettering in Rajdhani, below) | Made for this project | CC0 1.0 | `tools/blender`, `tools/materials` |
| `assets/textures/gear/armor_detail.png` | The grain armor, helmets and packs share, made from code by `tools/materials/armor_detail.py` out of this project's own gear finishes | Made for this project | CC0 1.0 | `tools/materials` |
| `assets/props/ice` | Frostline's cliff band, basalt columns, fallen rock, heater huts, boulders, icefalls and pressure ridges, and the Stilled Engine's inside (`engine/`), built in Blender from code by `tools/blender/ice/cliff_band.py`, `basalt.py`, `heater_hut.py`, `boulders.py`, `icefall.py`, `pressure_ridge.py` and `engine_kit.py` | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/weapons/verge/fx` | The firing effects' solid pieces (muzzle-flash shapes, spent cases, the Helion's rocket, the Arc Mortar's charge, the rail slug), built in Blender from code by `tools/blender/fx/build_fx.py` | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/textures/fx` | The explosion, thrown-earth and smoke pictures, simulated and drawn from code by `tools/blast_sheets/build_sheets.py` | Made for this project | CC0 1.0 | `tools/blast_sheets` |
| `assets/gear/chips` | The ability chips (Phase Step, Kinetic Barrier, Shock Pulse), the wrist port they sit in and Kinetic Barrier's hex shell, built in Blender from code by `tools/blender/chips.py` | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/gear/relics` | The artifacts' relics (Time Rewind, Phase Cloak, Overclock Core, Static Bloom), built in Blender from code by `tools/blender/relics.py` | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/characters/creatures` | The wildlife's bodies (the Spore Marsh's beasts and bosses, Frostline's feral stalker), their baked hide textures, the tiled scale and fur detail and their attack clips, sculpted and keyed in Blender from code by `tools/blender/creatures` on the skeleton of `Leela.glb`; the Grey Matriarch's script (`matriarch.py`) is by ChatGPT (GPT-6.3 Astra) for this project | Made for this project | CC0 1.0 | `tools/blender` |
| `assets/sounds/world/relic_*.ogg` | The artifacts' relic sounds (opening, each one going off, the cloak ending, the burnout, the ready bell), made from code only by `assets/sounds/world/make_relic_sounds.py` | Made for this project | CC0 1.0 | `assets/sounds/world` |
| `assets/sounds/world/chip_*.ogg` | The ability chips' sounds (the charge, each chip firing, the shell's hits and break, the ready chime), made from code only by `assets/sounds/world/make_chip_sounds.py` | Made for this project | CC0 1.0 | `assets/sounds/world` |
| `assets/sounds/world/impact_plate_*.ogg` `impact_pad_*.ogg` `plate_break_*.ogg` `armor_lost_*.ogg` | Armor being shot and breaking, made from code and from this folder's own CC0 takes (`impact_*`, `melee_*`, listed here) by `assets/sounds/world/make_armor_sounds.py` | Made for this project | CC0 1.0 | `assets/sounds/world` |
| `assets/sounds/world/wear_*.ogg` `armor_on_*.ogg` `armor_off_*.ogg` | What each kind of armor adds to a footstep, and a frame going on and coming off, made from code and from this folder's own CC0 takes (`impact_*`, `melee_*`, listed here) by `assets/sounds/world/make_wear_sounds.py` | Made for this project | CC0 1.0 | `assets/sounds/world` |
| `assets/sounds/world/swing_{knife,blade,katana,axe,spear,hammer}_*.ogg` | Each kind of melee weapon cutting the air, made from code and from this folder's own CC0 takes (listed here) by `assets/sounds/world/make_swing_sounds.py` | Made for this project | CC0 1.0 | `assets/sounds/world` |
| `assets/sounds/world/portal_*.ogg` | The portals' sounds (a ring opening, the hum of an open one, going through, folding away and snapping shut), made from code only by `assets/sounds/world/make_portal_sounds.py` | Made for this project | CC0 1.0 | `assets/sounds/world` |
| `assets/weapons` `AR_*` `SMG_*` `Sniper_*` `Pistol_1` | Sci-Fi Modular Gun Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/scifimodularguns.html |
| `assets/weapons` `Shotgun_1` `Knife` `Axe` | Survival Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/survival.html |
| `assets/weapons` `Sword` `Hammer` | Modular Weapons Pack (`Sword.glb`, and `Hammer_Double.glb` renamed) | Quaternius | CC0 1.0 | https://quaternius.com/packs/medievalweapons.html |
| `assets/weapons` `Katana` | Animated Knight Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/knightcharacter.html |
| `assets/props` (most files) | Cyberpunk Game Kit | Quaternius | CC0 1.0 | https://quaternius.com/packs/cyberpunkgamekit.html |
| `assets/props` `Backpack` `GasCan` `PropaneTank` `Trashcan` `Tent` `Bonfire` | Survival Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/survival.html |
| `assets/props` `Streetlight_*` `TrafficLight` `Sign_Stop` | Modular Streets Pack | Quaternius | CC0 1.0 | https://quaternius.com/packs/modularstreets.html |
| `assets/props` `Wreck_Tank` | Animated Tanks Pack (`Tank.glb`, renamed) | Quaternius | CC0 1.0 | https://quaternius.com/packs/animatedtanks.html |
| `assets/props/megakit` | Modular Sci-Fi Megakit, Source tier (walls, columns and props, repacked as GLB unchanged; its three trim sheets' and two prop sheets' base colour and normal maps in `textures`, scaled to 1024; prop models stripped of their texture links) | Quaternius | CC0 1.0 | https://quaternius.com/packs/modularscifimegakit.html |
| `assets/textures` | Asphalt021, Bricks066, Concrete012, Grass007, Ground031, Ground037, Ground079L, Ground098, Ground110, Ice001, Metal063, Road001, MetalPlates015A, Rock051, Rock060, Snow008A, Snow008C (Color and NormalGL, resized to 1K; Roughness too, 1K, for Grass007, Ground031, Ground079L, Ground098, Ground110, Ice001, Rock051, Rock060, Snow008A and Snow008C) | ambientCG | CC0 1.0 | https://ambientcg.com |
| `assets/textures/stains` | Scorch, oil, rust, soot and skid marks, made from code only by `tools/stains/make_stains.py` | Made for this project | CC0 1.0 | `tools/stains` |
| `assets/textures` | Bricks097, Concrete035, CorrugatedSteel009, Metal021 (Color, NormalGL and Roughness, 1K, unedited): the Blender buildings' walls and steel | ambientCG | CC0 1.0 | https://ambientcg.com |
| `assets/props/rocks` | moon_rock_01 to 07, rock_07, rock_09, rock_face_01 (meshes only, normalised and thinned by `tools/rocks`; 1K Color and NormalGL maps) | Poly Haven | CC0 1.0 | https://polyhaven.com/models/rocks |
| `assets/sky` | kloppenheim_06_puresky (2K HDRI) | Poly Haven | CC0 1.0 | https://polyhaven.com/a/kloppenheim_06_puresky |
| `assets/sky` | evening_road_01_puresky (the clouds of its 4K HDRI, made into `evening_road_01_clouds.jpg` by `tools/sky_clouds`, the Concourse's night) | Poly Haven | CC0 1.0 | https://polyhaven.com/a/evening_road_01_puresky |
| `assets/fonts` | Oxanium (variable, the title screen and splash), license in `assets/fonts/OFL-Oxanium.txt` | Severin Meyer | SIL OFL 1.1 | https://github.com/google/fonts/tree/main/ofl/oxanium |
| `assets/fonts` | Rajdhani SemiBold | Indian Type Foundry | SIL OFL 1.1, see `assets/fonts/OFL.txt` | https://github.com/google/fonts/tree/main/ofl/rajdhani |

`assets/textures/gear` (the gear finishes: plate, fabric, webbing and rubber maps) were made for this project in Material Maker from the graphs in `tools/materials/` and are CC0: nothing to credit.

`assets/textures/SteelWorn` and `assets/textures/ConcreteCast` (world surfaces) were made for this project in Material Maker from the graphs in `tools/materials/` and are CC0: nothing to credit. So are `assets/textures/GlacialIce` (Frostline's ice, `tools/materials/src/glacial_ice.glsl`) `assets/textures/FrostRock` (the glacier's rock, `tools/materials/src/frost_rock.glsl`), and `assets/textures/RiverIce` and `assets/textures/ThinIce` (Frostline's frozen river and lake, `river_ice.glsl` and `thin_ice.glsl`), and `assets/textures/WoodPlanks` and `assets/textures/Leather` (the base lounge's floor and sofa, `wood_planks.glsl` and `leather.glsl`). ConcreteCast is laid over the ambientCG Concrete012 scan (CC0, above).

`assets/branding` (the placeholder logo: `icon.png`, `icon.ico`, `splash.png`) was made for this project by `assets/branding/make_logo.py` and is CC0; the splash sets its name in Oxanium.

## Project-built 3D models (CC0 1.0)

| Folder | What | Author | License | Source |
| --- | --- | --- | --- | --- |
| `assets/gear/helmets/helm_*.glb` | All seven helmet models (`helm_apex`, `helm_ember`, `helm_ronin`, `helm_scav`, `helm_seeker`, `helm_spotter`, `helm_warden`), built in Blender (`tools/blender/helmets.py`) | Project Verge (`tools/blender/helmets.py`) | CC0 1.0 | Original project work |
| `assets/vehicles/verge/Verge_Scrapper.glb` | Scrapper off-road enduro motorcycle (`Verge_Scrapper.glb`, 13 parts, procedural PBR materials in Blender) | Project Verge (`tools/blender/vehicles/scrapper.py`) | CC0 1.0 | Original project work |
| `assets/vehicles/verge/Verge_Comet.glb` | Comet road-racing motorcycle (`Verge_Comet.glb`, 9 parts, procedural PBR materials in Blender) | Project Verge (`tools/blender/vehicles/comet.py`) | CC0 1.0 | Original project work |
| `assets/vehicles/verge/Verge_Outrider.glb` | Outrider sidecar motorcycle (`Verge_Outrider.glb`, 7 parts, procedural PBR materials in Blender) | Project Verge (`tools/blender/vehicles/outrider.py`) | CC0 1.0 | Original project work |
| `assets/vehicles/verge/Verge_Husky.glb` | Husky snow bike (`Verge_Husky.glb`, 7 parts, procedural PBR materials in Blender) | Project Verge (`tools/blender/vehicles/husky.py`) | CC0 1.0 | Original project work |
| `assets/vehicles/verge/Verge_Javelin.glb` | Javelin solo hoverbike (`Verge_Javelin.glb`, 4 parts, procedural PBR materials in Blender) | Project Verge (`tools/blender/vehicles/javelin.py`) | CC0 1.0 | Original project work |
| `assets/props/debris/`, `assets/props/scans/`, `assets/props/rocks/cliff_*.glb` | Battlefield debris (21 meshes), set pieces (19 meshes), and stratified cliff outcrops (3 meshes), textured via shared CC0 maps in `assets/textures/` | Project Verge (`tools/blender/props/build_props.py`, `build_cliffs.py`) | CC0 1.0 | Original project work |

## Sounds

| Folder | What | Author | License | Source |
| --- | --- | --- | --- | --- |
| `assets/sounds` (not in this repository, see its `README.md`) | Clips from Extreme Winds Vol. 1 (344 Audio), Sci-Fi Drones (Cinematic Sound Design) and Effective Trailer Booms Vol. 2 (Federico Soler), cut, filtered and looped | Sonniss #GameAudioGDC 2026 bundle | Sonniss GDC bundle license: royalty-free, commercial use, no attribution; may ship inside the game but not be sold or handed out as they come | https://gdc.sonniss.com |

| `assets/sounds/world` (`step_*`: footsteps on hard ground, dirt, snow, grass and wood; `engine_*`: the ground, hover and air engine loops) | Impact Sounds (`footstep_*`) and Sci-Fi Sounds (`spaceEngineLow_004`, `spaceEngineSmall_002`, `spaceEngineLarge_002`), cut, mixed (the dirt steps are the concrete taps dulled with a little of the grass under them), made mono and crossfaded into loops by `assets/sounds/world/make_world_sounds.py` | Kenney (www.kenney.nl) | CC0 1.0 | https://kenney.nl/assets/impact-sounds, https://kenney.nl/assets/sci-fi-sounds (fetched from the GitHub mirror `series-ai/jam-ready-assets`, which carries each pack's CC0 `License.txt`) |

| `assets/sounds/world` (the takes `<voice>_N.ogg`: the melee's swing, dash, block, parry and slam, hurt, a body going down, the reload's clacks and the dry click, looting, rounds striking flesh, hard ground, metal, soft ground and wood, a machine landing, the hits (`melee_hit`, `melee_heavy`, `melee_armor`, `block`, `parry`, `hurt`, `impact_flesh`, `slam`: layered with a crack and a falling sine made in code by `make_punch`, from Impact Sounds (`impactPunch_*`, `impactSoft_heavy_*`, `impactMetal_heavy_*`, `impactPlate_medium_*`, `explosionCrunch_*` from Sci-Fi Sounds) and RPG Audio and Foley Sounds (`knifeSlice*`, `chop`, `swordMetal*`, `platesHit*`, `hitHelmet*`, `stoneHit*`, `stonesHit*`)), banking, a sign-out starting, called off and done, the phone opening and closing, screen taps, and the watch's raise, lower, tick and open) | Foley Sounds (`woosh*`, `swordMetal*`, `hitHelmet*`, `platesHit*`), RPG Audio (`cloth*`, `dropLeather`, `handleSmallLeather` and the like), Interface Sounds (`confirmation_*`, `maximize_*`, `minimize_*`, `error_*`, `select_*`, `open_*`, `close_*`, `tick_*`), Impact Sounds (`impact*`) and Sci-Fi Sounds (`forceField_*`), layered, pitched, filtered and made mono by `assets/sounds/world/make_world_sounds.py` (`VOICES`) | Kenney (www.kenney.nl) | CC0 1.0 | https://kenney.nl/assets/foley-sounds, https://kenney.nl/assets/rpg-audio, https://kenney.nl/assets/interface-sounds, https://kenney.nl/assets/impact-sounds, https://kenney.nl/assets/sci-fi-sounds (fetched from the GitHub mirror `series-ai/jam-ready-assets`, which carries each pack's CC0 `License.txt`) |

| `assets/sounds/world/crowd_murmur.ogg` (the Concourse crowd's murmur) | Voiceover Pack (male and female words), dozens of them layered over each other at their own pitches, low-passed past knowing any word, with a little room, by `assets/sounds/world/make_world_sounds.py` (`make_murmur`) | Kenney (www.kenney.nl) | CC0 1.0 | https://kenney.nl/assets/voiceover-pack (fetched from the GitHub mirror `series-ai/jam-ready-assets`, which carries the pack's CC0 `License.txt`) |

`assets/sounds/world/wind_cold.ogg` (Frostline's wind), `music_plaza.ogg` (the start screen, home and the Concourse's music), `music_ashfront.ogg` and `music_frostline.ogg` (those worlds' pieces), `skid.ogg` (a tyre's squeal on a slide), `emote_cheer_N.ogg` (the cheer's claps) and `emote_dance.ogg` (the dance's beat) were made for this project from code by `assets/sounds/world/make_world_sounds.py` and are CC0: no samples, nothing to credit.

`assets/sounds/weapons` (every gun's shots, each kind of gun's reload, the hit and kill confirms, the held breath behind a scope, draws, spent cases landing, the rail's charge and the rotary cannon's spin) was made for this project from code by `assets/sounds/weapons/make_weapon_sounds.py` and is CC0: no samples but the recordings below, nothing to credit.

`assets/sounds/weapons/recorded` (24 short cuts of real gunshots, laid under the ballistic guns' shots `shot_*`; not shipped as files) is cut by `cut_recordings.py` there from The Free Firearm Sound Library by Ben Jaszczak, CC0 1.0, https://opengameart.org/content/the-free-firearm-sound-library (fetched from the GitHub mirror `buddingmonkey/FreeFirearmsSFXLibrary`, which carries the CC0 `LICENSE`).

`assets/portal_views` (the places seen through a watch portal) are pictures of this game itself, taken by `tests/visual/portal_views.gd` and cut by `tools/portal_views/crop.py`.

Shaders in `assets/shaders` were written for this project.

## Code libraries

| Folder | What | Author | License | Source |
| --- | --- | --- | --- | --- |
| `addons/godot-sqlite` | godot-sqlite 4.7 (GDExtension, release builds for Windows, macOS and Linux x86_64 only), used by the server's account store | Piet Bronders & Jeroen De Geeter | MIT, see `addons/godot-sqlite/LICENSE.md` | https://github.com/2shady4u/godot-sqlite (tag `v4.7-assetlib`) |

## Where the files were fetched from

The build machine could not reach the authors' sites, so the files were taken
from public GitHub mirrors that redistribute them unchanged under the same
license. The license terms are the authors' own, linked above.

- Quaternius models: https://github.com/trebeljahr/quaternius-showcase
  (commit c06a6fa), which lists each pack's license in its `LICENSES.md`.
- Quaternius human packs (with their animations and the pack's CC0 `License.txt`): https://github.com/osman-1002/3D-3rd-Person-Godot-Game-With-GenAI-Integration at commit `108740b`, under `addons/`
- Quaternius Modular Sci-Fi Megakit and Sci-Fi Essentials Kit, Source tier (with each pack's CC0 `License.txt`): https://github.com/LinuxGroove/verdigris-protocol at commit `c5c4d46`, under `addons/quaternius/` (Caleb's call to use this copy)
- ambientCG textures and the Poly Haven sky:
  https://github.com/petroulacl/fps-buildings-env-kit (commit 1dd8e93).
- Universal Base Characters Source glTF exports: https://github.com/slopwarefactory/terra (`art/characters/quaternius/universal-base-characters`, files fetched through Git LFS and checked against its `SHA256SUMS`; `License_Source.txt` kept beside them).
- Rajdhani: https://github.com/google/fonts
- MetalPlates015A (Color, NormalGL, Roughness) and the evening_road_01_puresky sky were downloaded straight from ambientCG and Poly Haven.

CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/
