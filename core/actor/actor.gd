class_name Actor
extends CharacterBody3D
## A character in a raid: the player, a bot, or (later) a remote player.
##
## An Actor owns movement, health, inventory, weapons and the flight rig, and is
## driven only by its `cmd` (see ActorCommand). Controllers and AI live outside.

signal died(actor: Actor, info: DamageInfo)
signal landed(impact_speed: float)
## A power dive struck the ground (`_dive_landed`). Cosmetic.
signal special_landed
## Short messages for whoever is watching this actor (the HUD for the player).
signal notice(text: String)
## This actor's attack landed on `target`. Drives hit markers and sounds.
signal hit_confirmed(target: Actor, info: DamageInfo, lethal: bool)
## A person's gunfire within earshot (`Combat.noise`): bots on patrol go to
## look. Blades make none, so a melee kill alerts nobody.
signal heard(at: Vector3, source: Actor)
## The power weapon slot changed mid-raid (`Loadout.set_power`); "" is empty.
signal power_changed(item_id: String, mag: int, reserve: int)
## Loose rounds (`ammo_loose`) changed (`Ammo.set_loose`).
signal ammo_changed
## The helmet on the head changed (`Loadout.wear_helmet`); "" is bare-headed.
signal helmet_changed(item_id: String)
## The armor frame worn changed (`Loadout.wear_frame`); "" is none.
signal frame_changed(item_id: String)
## Its armor gave way, as this machine sees it (`PlateWear`). View only.
signal armor_broke
## The flight rig worn changed (`Loadout.wear_rig`); "" is none.
signal rig_changed(item_id: String)
## The ability chip in changed (`Loadout.wear_ability`); "" is none.
signal ability_changed(item_id: String)
## A weapon was materialized out of the pack in place of the one worn in its
## slot (`Loadout.swap_weapon`, the watch's summon).
signal weapon_swapped(item_id: String, mag: int, reserve: int)
## The weapon in hand started dematerializing back into the pack
## (`Loadout.store_weapon`, the watch's store), with the rounds it had.
signal weapon_stored(item_id: String, mag: int, reserve: int)
## Items this actor just took out of a container (`LootContainer.interact`),
## or a heavy weapon scanned off a rack, on the machine that decided it.
## Online `NetSession._looted` repeats it to the owner. Drives the visor's
## pickup feed; nothing in the simulation reads it.
signal looted(ids: Array[String])
## What this body carries weighs a new amount (`carry_kg`, `CarryLoad`).
signal carry_changed(kg: float)
## A blow (or a beast's lunge) is coming in `seconds`: the views give a
## cue (`telegraph`). Anything that winds up an attack may call it.
signal telegraphed(seconds: float, kind: String)

const LAYER_WORLD := 1
const LAYER_ACTORS := 2
const LAYER_INTERACT := 4
## Vehicles (`vehicle.gd`): a person walks into a parked bike rather than
## through it, and its rider is let through by a collision exception.
const LAYER_VEHICLES := 8
## Where shots find bodies (`HitBody.HitArea`): a ball round each body's hit
## zones, which nothing moves against.
const LAYER_HITS := 16
## The body's capsule. `Combat.trace` tests rewound bodies against the same shape.
const BODY_RADIUS := 0.4
const BODY_HEIGHT := 1.8
## How far down from the top of the body a hit counts as a headshot.
const HEAD_SIZE := 0.3
## How tall the body is crouched (`crouched`) or down in a slide: low cover
## of about this height hides it, collision, hitbox and all.
const CROUCH_HEIGHT := 1.3
## Where the hand sits on the body when a controller is not posing it.
const HAND_REST := Vector3(0.38, 1.25, -0.35)
## What an attack tells of itself (`telegraph`), by what answers it.
const TELL_LIGHT := "light"
const TELL_HEAVY := "heavy"
const TELL_UNBLOCKABLE := "unblockable"
## Each kind's voice (`Sfx`), its volume (dB) and how long its sound runs at
## normal pitch, 0 for one that is not fitted to the windup: a short high
## ring, a hum that rises until the blow lands, and two low knocks.
const TELL_VOICES := {
	TELL_LIGHT: ["tell_light", -8.0, 0.0],
	TELL_HEAVY: ["tell_heavy", -5.0, 0.45],
	TELL_UNBLOCKABLE: ["tell_unblockable", -3.0, 0.0],
}
## A turn lost for less than this (s) is over by the time a client hears of
## it, so it takes no swing back (`take_struck`).
const STRUCK_HEARD := 0.1

var faction := "raider"
var display_name := "Raider"
## The clan this actor fights for (its id), or "". Clanmates cannot hurt each
## other (`Combat.deal`). Set by the authority; never trusted from a client.
var clan := ""
## The clan's short tag, for views to show beside the name.
var clan_tag := ""
var is_player := false
var body_color := Color(0.25, 0.6, 1.0)

# Movement tuning.
var walk_speed := 6.0
var sprint_speed := 9.5
## A gun comes up from a sprint's port carry this long after the sprint ends
## before it can fire (`sprint_recover`), so sprinting costs a beat in a
## fight. Pulling the trigger ends a sprint.
var sprint_out_time := 0.2
## Seconds left before a gun can fire after a sprint.
var sprint_recover := 0.0
## How long a reload press is kept when the gun in hand cannot take it yet
## (drawing, healing, staggered), so the key never goes unanswered.
var reload_buffer := 0.4
var _reload_ask := 0.0
var jump_velocity := 7.0
var gravity := 20.0
## Seconds after walking off a ledge in which a jump press still jumps
## from the ground (coyote time).
var coyote_time := 0.12
## Seconds a jump press in the air is kept, so a press just before landing
## jumps on the landing tick (the jump buffer).
var jump_buffer_time := 0.12
## Letting go of jump while a ground jump still rises keeps this much of
## the climb: a tap is a short hop, a held key the full jump.
var jump_cut := 0.55
## Highest ledge (a curb, a stair) walked up without a jump, and down
## without leaving the ground.
var step_height := 0.35
## Vaulting and mantling (`_try_vault`): jump pressed on the ground while
## pushing forward into an obstacle whose top is `vault_min` to `vault_max`
## over the feet, with room over it, carries the body over it. One no
## deeper than `vault_depth` with lower ground beyond is vaulted (over and
## down the far side, keeping `vault_keep` of the run's speed); anything
## else is mantled (up onto its top, keeping `mantle_keep`). The wall is
## sought up to `vault_reach` ahead of the body's skin. Static ground only,
## found by physics queries alone, so a client predicts it the same.
var vault_min := 0.5
var vault_max := 1.4
var vault_reach := 0.7
var vault_depth := 1.2
## How far under the start a vault's far side may land; deeper, the vault
## ends that far down and the body falls the rest.
var vault_drop := 1.0
## Room kept over the top on the way across.
var vault_clear := 0.08
var vault_time := 0.55
var mantle_time := 0.7
var vault_keep := 1.0
var mantle_keep := 0.5
## Seconds left of the vault or mantle under way, its kind ("vault" or
## "mantle", "" when none) and its whole length, for views.
var vault_left := 0.0
var vault_kind := ""
var vault_length := 0.0
## Where it set off, where it ends and the obstacle's top (world), for views.
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
var vault_top := 0.0
## The way it goes (level) and the path the body follows, a polyline
## proved clear by the probe, walked at an even pace.
var _vault_dir := Vector3.ZERO
var _vault_path: PackedVector3Array = PackedVector3Array()
var _vault_speed_out := 0.0
var _coyote_left := 0.0
var _jump_buffer := 0.0
## A ground jump taken with jump held, still rising: letting go cuts it.
var _jump_rising := false
var ground_accel := 60.0
## The ground velocity the move keys ask for this tick (the way they point
## times the speed allowed now), set by the move. A melee strike's own step
## steers by it through its windup (`MeleeWeapon._carry_lunge`).
var walk_target := Vector3.ZERO
var air_accel := 14.0
## Momentum (see "The body's momentum" below). Landing or running faster
## than the legs go, with the keys held along it, the extra is run off at
## `carry_decel` (m/s^2) instead of stopped at `ground_accel`; the keys
## count as along it within `carry_cone` (the cosine of the angle between).
var carry_decel := 20.0
var carry_cone := 0.7
## In a plain fall or jump, this share of the speed over a sprint's bleeds
## off a second, keys held or not: a slide's little extra is as good as
## kept through a jump, and a rig's cruise speed is not hopped along with.
var air_carry_drag := 0.25
## Seconds a jetpack's or boots' cruise takes to bite after a jump or a
## fall turns into it: its braking of speed over its own eases in over
## them, from `flight_blend_floor` of its strength (`_rig_bite`).
var flight_blend := 0.15
var flight_blend_floor := 0.3
var max_fall_speed := 50.0
var dash_speed := 18.0
## Shooting from the air: guns spread this many degrees wider and bloom by
## this much more per shot, except in a rig's steady state (see `air_aim`).
var air_spread_deg := 1.5
var air_bloom_mult := 1.5
var dash_time := 0.18
var dash_cooldown := 0.8
## The dash is the evade (Caleb's call, DESIGN.md "Melee"): on the ground
## it is a roll whatever rig is worn (`dodge_style`), `roll_speed` or the
## run's pace if faster (up to `sprint_speed`) for `roll_time`, the hit body
## low through it (`roll_low`); and backing off, or with no way held, a quick
## step back that keeps facing the foe (`_steps_back`, the `step_*` values). In the air a rig with an air dash
## dashes (`_air_dash`); otherwise each rig dodges its own way: boots a jet
## sidestep (the dash, with its graze window), a jetpack a thrust burst
## (`thrust_dodge_mult` of the dash's speed) and wings a flap hop. Swings pass
## through a dodging body (`evade_left`, the dodge's middle `evade_share`
## of it), rounds do not, except a boots dash's graze. After it the body
## needs `dodge_recover` seconds before its weapon answers again, so a
## dodge spent is a moment given away. A blade or a fist answers sooner out of
## a roll (`roll_recover`): the body comes up into the blow.
var roll_speed := 5.2
var roll_time := 0.8
## A roll bursts away and slows as the feet come under the body: this many
## times its speed as it starts and as it ends, straight between, so it goes
## as far as at one speed, is off the line at once, and comes up at about a
## run's pace.
var roll_burst := Vector2(1.2, 0.8)
## Swings pass through a roll for this long (s) from its start, the leap and
## most of the tumble, and the body needs `roll_rest` on its feet after one
## before it can dodge again.
var roll_evade := 0.48
var roll_rest := 0.35
var roll_recover := 0.05
## The step back: its speed (or the run's, up to `walk_speed`), its length
## (s), its pace as it starts and ends, how long swings pass through it, how
## long the body rests after it, and how far round from straight ahead
## (radians) a dodge has to go to be one.
var step_speed := 5.4
var step_time := 0.5
var step_burst := Vector2(1.35, 0.45)
var step_evade := 0.34
var step_rest := 0.35
var step_from := deg_to_rad(112.0)
## A dodge out of a run bends the run's path into its own over this long (s),
## for a body faster than `turn_in_from` (m/s); a standing one goes at once.
var turn_in_time := 0.12
var turn_in_from := 2.0
## A dodge pressed this long (s) before the body can take it (the last one
## still resting, a stagger ending) is kept and goes then, the way the keys
## point then; an attack pressed this long before the weapon answers out of a
## roll is thrown as it does.
var dodge_keep := 0.15
var roll_press_keep := 0.3
## The shares of a roll: it leaps until the first with the hit body up, is
## down by the second, and comes up from the third to its end.
const ROLL_DOWN := Vector2(0.2, 0.42)
const ROLL_UP := 0.8
var thrust_dodge_mult := 1.25
var evade_share := 0.75
var dodge_recover := 0.2
## Seconds left in which a melee hit passes through (`dodge_style` decides
## how it looks).
var evade_left := 0.0
## Seconds left of the last dodge (rolling, stepping), for views.
var dodge_left := 0.0
## The style of the dodge under way ("" when none), how long it is, and how
## fast the body was going into it (m/s).
var dodge_shown := ""
var dodge_time := 0.0
var dodge_entry := 0.0
## The way the last roll or step back went, level, in world space: the move keys'
## way when it began (any of eight); with none held the way the body was still
## going, or straight back from a stand. Views turn
## the body to it (`roll_heading`).
var roll_dir := Vector3.ZERO
var _dodge_rest := 0.0
var _dodge_from := Vector3.ZERO
var _dodge_ask := 0.0
var _roll_press := 0.0
## Landing faster than this (m/s, about a 6 m drop) hurts: `fall_damage`
## health for every m/s over it, scaled by the rig (`FlightRig.fall_damage_mult`).
## Landing out of a glide never hurts.
var fall_safe_speed := 16.0
var fall_damage := 4.0
## How far over the head a roof counts as being indoors, for flight
## (`FlightRig.indoors`).
var roof_reach := 8.0

var eye_height := 1.6
## How tall the body stands: `BODY_HEIGHT` for a person. A world may make a
## big body taller (Ashfront's walkers) when it equips the bot; the capsule,
## `Combat.trace` and headshots all follow `body_height()`.
var stand_height := BODY_HEIGHT
## How wide the body is: `BODY_RADIUS` for a person. A world may make a
## big target fatter (a Sky Leviathan's engine pod) when it equips the bot;
## the capsule and `Combat.trace` follow it (`set_body_radius`).
var body_radius := BODY_RADIUS
## A weak spot: hits on it are multiplied by this, in `modify_incoming`. 1
## for no weak spot. Set by the world when it equips a bot, so it is the
## same on every machine. A shot that strikes a body with a baked weak zone
## (`HitBody`, "weak") is paid on that zone alone; a blade, a blast, or any
## hit on a body whose weak spot is not drawn as a zone is paid when it
## comes from behind (or from steeply above).
var rear_damage_mult := 1.0
## What a hit on a weak zone is multiplied by on a body whose world set no
## `rear_damage_mult`.
const WEAK_SPOT_MULT := 1.5
## How much harder enemies (never the cold, a fall or another player) hit this
## body, in `modify_incoming`: a leg of a beacon run (`BeaconRun`). Authority only.
var enemy_harm := 1.0
## Every hit is divided by this, in `modify_incoming`: a boss that grows
## tougher with the players round it (`WorldDef.boss_party_scale`). Only the
## authority sets it, since only the authority deals damage.
var toughness := 1.0
## How far round from straight behind a hit still counts as in the back.
var rear_arc_deg := 60.0
var interact_range := 3.5
var heal_duration := 3.0
var heal_amount := 50.0

# Stamina pays for melee, blocking and dashing.
var max_stamina := 100.0
var stamina := 100.0
var stamina_regen := 28.0
var stamina_regen_delay := 0.9
var dash_stamina := 20.0
var stagger_speed_mult := 0.35
## Being hit with no armor left slows you for a moment (DESIGN.md
## "Bullet weight"): walking speed times `hit_slow_mult` for `hit_slow_time`
## after any placed hit (`hit_mark`) that left no plates. Every machine
## works it out from the mark and the armor the state carries
## (`take_hit_mark`), so a client predicts its own slow with no new field.
var hit_slow_mult := 0.82
var hit_slow_time := 0.15
var hit_slow_left := 0.0
## A clean blow of a blade or a fist puts off this body's next swing
## (`MeleeWeapon._keep_turn`) so whoever landed it keeps the turn: seconds
## left. Only starting a swing, a kick or a weapon ability waits; the guard,
## the roll and the feet stay free, and a press made meanwhile plays after.
## The server's call; clients hear it in the state (`take_struck`).
var struck_left := 0.0
## Who a turn was last lost to, and how long (s) after it ran out a blow
## from anyone else takes no turn (`struck_rest`), so a crowd taking turns
## at one body can never keep it from swinging.
var struck_rest := 0.6
var _struck_by := 0
var _struck_rest_left := 0.0
## Sliding: pressing slide while running fast drops you low and skids you
## along the ground, from `slide_speed` (or your speed, if faster) down to
## `slide_end_speed` over `slide_time`. Jumping ends it and keeps the speed.
var slide_speed := 11.0
var slide_end_speed := 4.0
var slide_time := 0.8
## The least ground speed a slide can start from.
var slide_min_speed := 7.0
var slide_cooldown := 0.6
var slide_stamina := 10.0
## How far the eyes drop while sliding, and how fast they get there (per second).
var slide_eye_drop := 0.75
var crouch_rate := 8.0
## Crouching (`ActorCommand.crouch`, a held flag the controller toggles with
## the crouch key): a slow, quiet walk with the eyes `crouch_eye_drop` lower,
## the body `CROUCH_HEIGHT` tall, and guns `crouch_spread_mult` as wide.
## Bots notice a crouched actor outside their view only this much as close
## (`BotBrain.close_sense_range`), so sneaking up behind one works.
var crouch_speed := 3.0
var crouch_eye_drop := 0.4
var crouch_spread_mult := 0.75
var crouch_sense_mult := 0.4

## How often the actor is simulated: every tick (1), or every nth tick with
## the time made up in one longer step. The authority thins out bots that no
## player is near (`Raid._tick_detail`); a player's own actor is never thinned.
var tick_every := 1

var cmd := ActorCommand.new()
var health := HealthComponent.new()
var inventory := Inventory.new()
## Guns with an ammo kind reload from the pack's rounds (`Ammo`), not their
## own reserve. Set by `Raid.add_player` where gear is at risk.
var ammo_from_pack := false
## Rounds of each kind out of their stack, kind -> rounds (`Ammo.take`).
var ammo_loose := {}
## Of those, the free ones the scrap kit brought, kind -> rounds: spent
## first and never carried home or dropped as a stack (`Ammo.loose_stacks`).
var ammo_free := {}
var flight := FlightRig.new()
## Where flight ceilings are measured from: the raid's map unless set (a
## bench or test with no raid sets its own). See `ground_level`.
var ground_map: Node3D = null
var ability := Ability.new()
## The artifact carried on the watch for this outing. Always there;
## `Artifact.enabled` says whether one is worn.
var artifact := Artifact.new()
## The helmet. Always there; `Visor.enabled` says whether one is worn.
var visor := Visor.new()
## Where the worn helmet is (DESIGN.md "Helmet off"): 0 on the head, 1
## clipped to the hip, between while the off hand takes it off or puts it
## back. It follows the held `ActorCommand.helmet_off` at the pace of
## `helmet_stow_time`, so it predicts online and everyone sees the same; the
## visor stops working once it leaves the face (`HELMET_LIFTED`) and works
## again once it is back on. The skin shows the hand and the clip from it.
var helmet_stow := 0.0
## Seconds the whole take off (or put on) takes, hand up to hip.
var helmet_stow_time := 1.1
## How far into the take off the helmet leaves the head: the hand has
## reached it by then (`ActionPose.helmet_hand`).
const HELMET_LIFTED := 0.3
var weapons: Array[Weapon] = []
var active_weapon_index := 0
## The bare hands (DESIGN.md "Unarmed"): a melee weapon every actor has but
## never carries, so it is not in `weapons` (never in a slot, a bag, the
## carousel or the load). Drawn as `active_weapon_index` `FISTS`, by choice
## (the watch's Fists entry, Z Z) or by a pull of the trigger with nothing
## left to draw. Built from the "fists" item's stats.
var fists: MeleeWeapon
const FISTS := ActorCommand.FISTS
## Item ids of equipped gear (weapons, rig, armor). Dropped on death.
var gear_items: Array[String] = []
var frame_name := "No armor"
## The armor frame worn (an item id), "" for none. Set by `Loadout.wear_frame`.
var frame_id := ""
## The backpack worn (an item id), "" for the field pack. It sets the
## pack's capacity (`Loadout.wear_pack`); it and its contents count toward
## the carry weight.
var pack_id := ""
## Carry weight (`CarryLoad`): what the body carries, in kg, and what it
## does to moving, worked out again whenever what it carries changes
## (`mark_carry`). On a client the server's number is used (`carry_sent`,
## set by `NetSession`), since a client never sees anyone else's pack.
var carry_sent := -1.0
var _carry_kg := 0.0
var _carry_dirty := true
var _carry_known := false
## Ground speed, sprint and slide; acceleration and turning; jump take-off;
## all as multiples from the load (`CarryLoad`).
var carry_speed := 1.0
var carry_accel := 1.0
var carry_jump := 1.0
## Armor left on frames taken off into the pack (item id -> armor), so one
## put back on is no fresher than it was. A frame found comes whole.
var stowed_armor := {}
## How warm this actor looks through a thermal visor next to a bare body (1).
## Armor frames change it (see `Visor.heat_of`).
var heat_signature := 1.0
## Body heat, in a world that chills its players (`WorldDef.cold`): drained
## out in the open, refilled by warmth (`Raid._tick_cold`), and hurting once
## it is gone. Only the authority changes it; the owner's game is sent it
## (`NetSession._body_heat`).
var max_body_heat := 100.0
var body_heat := 100.0
## Standing in warmth now (a heater, a vent, a running engine). Authority
## and owner only.
var warming := false
## The army a player signed on with for this life (DESIGN.md "Army
## contracts", `Raid.sign_on`), or "". Its bots hold fire on them. Set by the
## authority and sent to the owner (`NetSession._contract`).
var allegiance := ""
## The job a contractor is working ({"army", "title", "stat", "goal",
## "have", "scrip", "items"}), or empty. Authority and owner only.
var field_job := {}
## Standing with each contract army ({army: points}, the account's plus this
## life's, `Raid.set_standing`), for the recruiters' prompts. Authority and
## owner only.
var army_standing := {}
## The bot faction hunting this player for a grudge (`Raid.grudges`), or "".
## Set by the authority and sent to the owner only, for the visor.
var hunted_by := ""
## Cold enough to shiver: body heat under `CHILL_SHARE`. The authority sets
## it and every client gets it in the state (`ActorCommand.STATE_CHILLED`),
## so everyone sees the shivering.
var shivering := false
const CHILL_SHARE := 0.35
## The last hit that makes the body flinch (`Locomotion` plays the pack's
## hit clips from it), packed by `_mark_hit`: where on the body it landed
## (`HIT_CHEST`...), which way it came from, how hard, and a count that
## changes with every hit. The authority sets it and every client gets it
## in the state, so everyone sees the same flinch. View only: nothing in
## the simulation reads it.
var hit_mark := 0
## The last reach into a container (`LootContainer`): a count that
## changes with every one, times four, plus what was reached into
## (`REACH_UP`, `REACH_BAG`, `REACH_CRATE`): a bag or a crate standing
## under `REACH_LOW` m above the feet, else something up at hand height.
## The authority sets it as it loots and every client gets it in the
## state, so everyone sees the hands go out for it (`Locomotion`). View
## only.
var reach_mark := 0
const REACH_LOW := 0.5
const REACH_UP := 0
const REACH_BAG := 1
const REACH_CRATE := 2
const HIT_CHEST := 1
const HIT_HEAD := 2
const HIT_STOMACH := 3
const HIT_LEFT := 4
const HIT_RIGHT := 5
## A death with no place (the cold, a storm, a blow a guard took, Abandon):
## the killing mark says so, and the body falls its plain way.
const HIT_NONE := 7
## Below this share of the eyes' height a hit is in the stomach (or lower);
## above `HIT_SHOULDER_SHARE`, and `HIT_SHOULDER_SIDE` m off the middle,
## in a shoulder.
const HIT_STOMACH_SHARE := 0.6
const HIT_SHOULDER_SHARE := 0.8
const HIT_SHOULDER_SIDE := 0.1
## How high a blow swung from a side lands, as a share of the eyes' height,
## and how far round to that side it is felt to come from.
const BLOW_SHARE := 0.88
const BLOW_ASIDE := 0.8
## The vehicle this actor is riding, or null. While riding, the vehicle moves
## the actor; weapons, healing and abilities still work.
var vehicle: Node3D = null
## Set while sitting on a seat (the lounge's sofa and stools): the body is
## held at `seat_point` (global) and takes no move of its own. The sit pose
## is the emote (`Emotes`), so every view shows it the same.
var seated := false
var seat_point := Vector3.ZERO

var is_dead := false
## Set in a safe zone: weapons can be drawn and shown but not used, and
## abilities and healing do nothing.
var weapons_locked := false
## Set in the home base off the shooting range (`HomeBase`): weapons can be
## drawn, held, aimed and reloaded, but the trigger, the melee swing, the
## kick, abilities, artifacts and healing do nothing. A pull of the trigger
## only clicks (`safety_click`). It lives in `Actor`, so any machine that
## simulates the actor enforces it the same way, in either view.
var fire_safe := false
## Seconds before the safety clicks again, so a held trigger is not a buzz.
var _safety_left := 0.0
## Set for a blades bout in the arena (`Arena._apply_rules`, on every
## machine from the bout's rules): no gun may be drawn, and one in hand is
## put away for the blade, so a fighter brings only their melee weapon.
var guns_locked := false
## Set for a bout in a home base's sparring ring (`HomeBase`): no ability
## chip, artifact or healing, only the blade and what it can do.
var blades_only := false
var heal_time_left := 0.0
## The use under way is a walk (an item's "walk_only": a warming drink).
var use_walk_only := false
## Carried boosts: warmers, a warming drink, a stim and its crash
## (`Boosts`, `docs/systems/boosts.md`). Only the authority starts one.
var boosts := Boosts.new()
## Seconds until a weapon summoned from the watch has finished materializing
## in the hand (it cannot be used until then), and how long that one takes.
var materialize_left := 0.0
var materialize_time := 0.0
## The heavy weapon takes the primary's place (Caleb's call): while it is
## out the primary waits in the watch, and whenever the primary next comes
## into the hand (a key, the watch, a spent heavy) it materializes over its
## summon time. The sidearm and blade stay instant from either.
var primary_in_watch := false
## Seconds until a weapon being stored through the watch has dematerialized
## out of the hand (`Loadout.store_weapon`), and how long that one takes.
## It cannot be used or switched from meanwhile, and is gone after.
var dematerialize_left := 0.0
var dematerialize_time := 0.0
## The weapon dematerializing, or null.
var _storing: Weapon = null
## Rounds left in guns put away in the pack by a summon: item id ->
## [magazine, reserve]. A gun summoned back comes as it was put away.
var stowed_rounds := {}
## The toy vehicle in the right hand (an item id off the watch), or "".
## Set only by whoever runs the world (`Raid.hold_toy`, `HomeBase.hold_toy`)
## and copied to clients by `NetSession`; nothing in the simulation reads
## it. Every view draws the toy in the one hand (`ActorSkin._update_toy`).
var toy_in_hand := ""
## The salvage crate held in both hands (`SalvageCrate`, the `Raid`'s
## `lift_crate`), or null. While one is held no weapon comes out, the walk
## slows to `crate_speed` with no sprint, and no rig lifts off.
var crate: SalvageCrate = null
var crate_speed := 0.6
## How many toy throws this actor has started. A view that sees it go up
## plays the throw (`ActionPose.toy_throw_t`); a count, not a flag, so a
## repeated or late copy plays it once.
var toy_throws := 0
var airborne_time := 0.0
## Airborne sign-out: a column everyone can see (DESIGN.md section 7). The
## authority sets it; clients copy it from the state snapshot. A Phase Cloak
## does not hide it.
var sign_out_beacon := false
var _beacon_hum := 0.0
## While staggered the actor cannot attack, block, dash or jump.
var stagger_left := 0.0
## Seconds left on the ground after a knockdown (`knock_down`), of
## `knocked_time` in all.
var knocked_left := 0.0
var knocked_time := 0.0
## Seconds an enemy bot whose guard broke still stands open to a finishing
## blow (`break_guard`, `MeleeWeapon.can_finish`). Its stamina stays empty
## meanwhile, and `guard_back` of it returns at the end. Counted on the
## authority only; `guard_broken` answers everywhere.
var broken_left := 0.0
var guard_back := 0.6
var _broken_was := false
## A yaw something asked this body to turn to (a shadow step lands facing
## the foe's back), or NAN. Whoever steers the body takes it: the player's
## controller turns the view to it; a bot's aim already follows its target.
var turn_request := NAN
## Seconds left of the current slide; above zero while sliding.
var slide_left := 0.0
## How far down into a slide the actor is, 0 standing to 1 down.
var slide_low := 0.0
## Crouched now. Follows `ActorCommand.crouch`, except that the actor stays
## down while there is no room overhead to stand (`room_to_stand`), and a
## slide that ends under something low ends crouched.
var crouched := false
## How far down into the crouch the actor is, 0 standing to 1 crouched. The
## eyes, the body's height and the skin's crouch pose follow it.
var crouch := 0.0
## After a parry, the next melee hit inside this window hits harder.
var riposte_left := 0.0
## Seconds left of drop-in protection: nothing can hurt this actor. It ends
## early the moment they attack someone (see `Combat.deal`).
var protected_left := 0.0
## Server: how far (seconds) the world this player last acted on trailed the
## server's, from their latest input's view tick (`NetSession`). 0 offline
## and for bots. A late guard is judged by it (`MeleeWeapon.parry_slack`).
var view_behind := 0.0
## DEV MODE: god mode, set by a solo `Raid` running `dev_cheats`. Checked in
## `Combat.deal`, like `protected_left`, so no hit gets through.
var dev_invulnerable := false
## A keeper under the water (the `Raid`'s keeper machinery, "boss_pool"):
## nothing hurts it while it is down. Set on the authority only.
var submerged := false
## Public reputation. Written by the `Raid` that decides it (online, copied
## from the server); read by nameplates and the HUD. See `RenownLedger`.
var renown := 0
## Scrip carried: pay that is lost with the body until it is banked. Written
## by the `Raid`, like renown.
var scrip := 0
## This life's contract counters so far (`Raid._count`), for views: the
## watch's contract icon reads it. Set by the authority, and online sent to
## the owner only. Counted toward contracts only on a sign-out.
var tally := {}
## What this life has sent home through depots so far, for views: the
## watch's sign-out icon reads it (`Hud.banked_line`). Items, their worth
## and the scrip banked. Set by the authority (`Raid._on_actor_banked`),
## and online sent to the owner only (`NetSession._banked`). Already in the
## stash, so a death never takes it.
var banked_count := 0
var banked_value := 0
var banked_scrip := 0
var rank := 0
var streak := 0
var bounty := 0
## Everyone can see where this actor is.
var exposed := false
var marked := false
var body_mesh: MeshInstance3D
## Holds the active weapon's model; the skin puts it in the model's hand.
var hand := Node3D.new()
## The weapon last put away with the holster key, drawn again by it.
var last_drawn := 0

var _ticks_waited := 0
var _dash_left := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector3.ZERO
var _dash_speed_now := 0.0
var _slide_cd := 0.0
## The air dash (the dash key in the air with a rig): a push, so the rig's
## own flight carries on underneath, its direction and cooldown. `air_dash_left` is the time it has left and
## `air_dash_side` how much of it runs sideways (-1 left to 1 right), for
## the skin's barrel roll.
var air_dash_left := 0.0
## Boots: seconds left in a dash's graze window (`FlightRig.graze_window`).
var graze_left := 0.0
var air_dash_side := 0.0
## The body's momentum. Its flat velocity each tick is put together in one
## place (`_simulate_movement`), from three kinds of thing:
## - its own momentum: what it carries from tick to tick, steered by
##   whatever drives it now (the legs, the air, a rig's skate, glide, cruise
##   or boost). An impulse changes it for good (`add_impulse`, a boots'
##   kick, a wing boost, a wall kick).
## - an override: a move that flies its own line for a while and hands the
##   momentum on when it ends (the dodge, the slide, the wings' dive).
## - pushes: carried on top for a tick at a time and never kept (the air
##   dash, a shove, the boots' lunge). `_push` adds one; after the move
##   `_settle_pushes` notes what of them a wall let through (`_carried`), and
##   the next tick `_own_momentum` takes exactly that back off. So a push
##   against the way the body flies costs it nothing once it is over, and
##   one along it leaves nothing behind.
## `_moved_vel` is the velocity the last tick left: when it is not the
## velocity now, something outside set it (the netcode, a teleport, a
## blade's lunge), and the pushes are taken off only as far as they are
## still in it.
var _pushes := Vector3.ZERO
var _carried := Vector3.ZERO
var _moved_vel := Vector3.INF
## The dodge's burst of speed is never carried on: out of an air dash the
## body comes back down to `_dash_keep` (the speed it went in with, or the
## legs') at `air_accel`, keys held or not.
var _dash_spent := false
var _dash_keep := 0.0
## Seconds left of a rig's bite easing in (`flight_blend`), and whether a
## rig flew the body last tick.
var _rig_blend_left := 0.0
var _rig_flew := false
## A shove from a blow (`shove`): the push, the seconds it has left and its
## whole length. A push: walking resumes underneath it.
var _shove_vel := Vector3.ZERO
var _shove_left := 0.0
var _shove_time := 0.0
var _air_dash_dir := Vector3.ZERO
var _air_dash_cd := 0.0
## How much of its speed this dash gives (`FlightRig.rhythm`).
var _air_dash_share := 1.0
## The flight rig's special (`FlightRig.special`, `_rig_special`): seconds
## left of its windup (the crouch before a lunge) and of the move itself,
## for views too, its velocity (the flat part of it a push), whether it
## pushed last tick, and who it has run into.
var special_windup_left := 0.0
## How low the lunge's windup crouches (`crouch`, 0 to 1), how near a body
## must come to be run into (m, flat), and the most upward speed kept as a
## lunge ends (m/s).
var special_crouch := 0.6
var special_reach := 1.1
var special_carry_rise := 4.0
## The wings' power dive: the least it drops (the line's downward share, 0
## to 1), the speed it sets off at, how fast it turns after the aim
## (rad/s), and how long before Space pulls out of it into a glide.
var dive_least_drop := 0.45
var dive_entry_speed := 14.0
var dive_turn_rate := 1.6
var dive_pull_after := 0.3
## A jetpack's hard burn reaches this far down under the nozzles (m).
var burn_reach := 4.0
## Which special is under way ("lunge", "dive"), for views too.
var special_kind := ""
var _dive_top := 0.0
var special_left := 0.0
var _special_vel := Vector3.ZERO
var _special_pushed := false
var _special_before := Vector3.ZERO
var _special_hit: Array = []
## Wings: how far the bank has rolled in, -1 to 1. It follows the strafe keys
## at `FlightRig.glide_bank_rate`, so a tap nudges the heading and a hold
## comes round at the full turn rate.
var _bank := 0.0
## Wings: the glide is still being launched (see `_glide_velocity`).
var _glide_launch := true
## Wings: the first spread since leaving the ground has not happened yet, so
## the launch carries the glide all the way to cruise (see `_glide_velocity`).
var _first_spread := true
## Where a swoop may climb back to: the height the glide last flew at its
## own speed (where a dive began), raised by what a boost bought. A pull-up
## climbs on its speed up to it and is slowed past it (`glide_climb_over`),
## so a swoop gives back the height a dive spent and never more.
var _glide_high := -INF
## Wings' techniques (`FlightRig.stoop_fall`, `pull_from`, `swoop_keep`,
## `hug_reach`, `wingover_time`): how long forward has been held in a glide
## and how deep the stoop is for it (0 to 1); the seconds since a dive was
## let go of (below 0: no pull-out under way), the speed it had, the share
## kept and whether back has been pressed since; the share of the height the
## next swoop may climb back, and whether one is owed for; and whether the
## ground or a roof is close below.
var stoop := 0.0
var _stoop_held := 0.0
var _pull_clock := -1.0
var _pull_speed := 0.0
var _pull_share := 0.0
var _pull_tried := false
var _swoop_share := 1.0
var _swoop_owed := false
var _hug_floor := false
## Seconds of a dive's speed still to be carried along close by (`hug_time`).
var _hug_left := 0.0
## A wingover: seconds left of the swing round and of holding the new
## heading, the velocity it began with, its side (1 right), whether its key
## is still held, how long this pull-up has climbed and how long ago it
## topped out.
var wingover_left := 0.0
var _wingover_hold_left := 0.0
var _wingover_from := Vector3.ZERO
var _wingover_side := 0.0
var _wingover_key := false
var _climb_time := 0.0
var _top_time := 0.0
var _strafe_was := 0.0
## Boots: the way out of the wall last kicked off this time in the air
## (`_wall_kick`), zero for none yet.
var _wall_kicked := Vector3.ZERO
## Two walls are different ones when they face at least this far apart (the
## dot of their ways out, at most).
const WALL_CHAIN_FACING := 0.5
## Boots' techniques (`FlightRig.slope_speed`, `flip_keep`, `rhythm_rest`):
## the grade under a skate along its way (up is positive, eased over
## `grade_follow` a second so one bump is not a hill), the seconds left to
## slope kick, whether a slope or wall kick carries this flight (its speed
## turns with the keys and never fades, sprint held) and at what speed, the
## seconds since the last dash or kick press (a slope kick leaves it rested,
## `_slope_kicked` this tick), and since the rig last cruised.
var grade_follow := 14.0
var slope_kick_left := 0.0
var _grade := 0.0
var _downhill := false
var _carrying := false
var _carry_speed := 0.0
## How fast the speed a chained wall kick gives back is forgotten once a wall
## has stopped the body (m/s a second).
var carry_forget := 6.0
var _since_press := 10.0
var _slope_kicked := false
var _since_cruise := 10.0
## How long after a cruise a back dash is still a flip: S pressed a moment
## before Alt has already braked out of it.
var flip_grace := 0.25
## A flip turn: seconds left of the swing round and of holding the new
## heading, the flat velocity it began with, and the way it goes.
var flip_left := 0.0
var _flip_hold_left := 0.0
var _flip_from := Vector3.ZERO
var _flip_way := Vector3.ZERO
## A pulled-up glide rising no faster than this (m/s) has topped its climb.
var climb_top := 3.0
## The view this near the flip's heading (radians) takes over the steering.
var flip_release := 0.9
## How far past the body's edge a wall still takes a boots' wall kick.
const WALL_KICK_REACH := 0.5
## Wings: seconds until a main gun can fire again after the wings fold.
var _wing_stow := 0.0
## Jetpack: the trigger pulled in a boost brings you upright into a hover,
## and the jets hold you there while it stays held (`_wants_hover`).
var _boost_flare := false
## Skating last tick: touching the floor mid-skate lifts you straight back up.
var _was_skating := false
## Jetpack: the heading a boost holds while free look is held (NAN: none,
## the boost follows the view).
var _boost_yaw := NAN
## How far a strafe key veers a boost off the view's heading (radians).
var boost_veer := 0.45
var _slide_dir := Vector3.ZERO
var _slide_from := 0.0
var _was_on_floor := true
## Standing still on solid ground (`_rest_move`): a body that asks for no
## move and stood unmoved on a plain static floor after its last real move
## gets that move's outcome again instead of a new physics move, which is
## the costliest thing an actor does a tick (about half of a battle's
## bodies are standing at any time). A real move still runs every
## `REST_RECHECK` ticks, and at once whenever anything differs: it was moved
## from outside (a teleport, a vehicle seat), it wants to move or jump, it
## rides an updraft, a dash or a lunge, or its floor is anything but a plain
## `StaticBody3D` (a lift, a vehicle, another body). Off with `rest_skip`.
static var rest_skip := true
const REST_RECHECK := 8
## Where the last real move left the body, the vertical speed it left, and
## how many moves have been skipped since; `_rest_ok` says that move stood
## still on a plain static floor.
var _rest_at := Vector3.INF
var _rest_vy := 0.0
var _rest_skipped := 0
var _rest_ok := false
## Where the feet last stood, and whether the worn rig counts its ceiling
## from there (`_ceiling_from_floor`, asked again when the rig changes).
var _floor_y := NAN
var _floor_rule_rig := "\n"
var _floor_rule := false
var _stamina_wait := 0.0
var _flash_left := 0.0
var _healing_with := ""
var _base_material: Material
var _hit_area: HitBody.HitArea
var _body_shape: CapsuleShape3D
var _body_col: CollisionShape3D


func _init() -> void:
	health.name = "Health"
	inventory.name = "Inventory"
	flight.name = "FlightRig"
	add_child(health)
	add_child(inventory)
	add_child(flight)
	ability.name = "Ability"
	ability.actor = self
	add_child(ability)
	artifact.name = "Artifact"
	artifact.actor = self
	add_child(artifact)
	visor.name = "Visor"
	visor.actor = self
	add_child(visor)
	hand.name = "Hand"
	hand.position = HAND_REST
	add_child(hand)


func _enter_tree() -> void:
	ActorIndex.changed()


func _exit_tree() -> void:
	ActorIndex.changed()


func _ready() -> void:
	add_to_group("actors")
	ActorIndex.changed()
	collision_layer = LAYER_ACTORS
	collision_mask = LAYER_WORLD | LAYER_ACTORS | LAYER_VEHICLES
	floor_snap_length = 0.3
	_build_body()
	_hit_area = HitBody.HitArea.new(self)
	add_child(_hit_area)
	# A world equips a bot after it enters the tree: sized once it is dressed.
	fit_hit_area.call_deferred()
	health.died.connect(_on_health_died)
	health.damaged.connect(_on_health_damaged)
	inventory.changed.connect(mark_carry)
	_make_fists()


func _make_fists() -> void:
	if fists != null:
		return
	fists = MeleeWeapon.new()
	Loadout._setup_weapon(fists, "fists", ItemDB.item_stats("fists"))
	fists.actor = self
	_watch_attacks(fists)
	add_child(fists)
	fists.visual = fists.build_visual()
	hand.add_child(fists.visual)
	fists.visual.visible = active_weapon_index == FISTS


func _build_body() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = BODY_RADIUS
	shape.height = BODY_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = BODY_HEIGHT * 0.5
	add_child(col)
	_body_shape = shape
	_body_col = col

	var plain := _plain_body()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_color
	body_mesh = MeshInstance3D.new()
	body_mesh.mesh = plain[0]
	body_mesh.material_override = mat
	body_mesh.position.y = 0.9
	add_child(body_mesh)

	# A visor so you can tell which way a greybox character is facing.
	var visor_mesh := MeshInstance3D.new()
	visor_mesh.mesh = plain[1]
	visor_mesh.position = Vector3(0, 0.65, -0.32)
	body_mesh.add_child(visor_mesh)


## The capsule and visor every actor shows until it is dressed, shared by them
## all: one of its own each was 0.3 ms an actor, in every crowd and army.
static var _plain: Array[Mesh] = []


static func _plain_body() -> Array[Mesh]:
	if _plain.is_empty():
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.4
		capsule.height = 1.8
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.05, 0.05, 0.05)
		var visor_box := BoxMesh.new()
		visor_box.size = Vector3(0.5, 0.15, 0.2)
		visor_box.material = dark
		_plain = [capsule, visor_box]
	return _plain


## Headings closer than this (radians) are the same: not written again
## (`_physics_process`), and no turn for `at_rest`.
const YAW_SAME := 0.00001


## Thins the actor out to one step every `every` ticks. `phase` spreads
## thinned actors over different ticks.
func thin(every: int, phase := 0) -> void:
	every = maxi(every, 1)
	if every == tick_every:
		return
	tick_every = every
	_ticks_waited = phase % every


## Whether the actor is simulated this tick. Whatever drives it (a bot's
## brain) asks before the actor's own step, and skips the same ticks.
func ticks_now() -> bool:
	return _ticks_waited + 1 >= tick_every


## Whether the actor took a step in the tick just gone.
func stepped() -> bool:
	return _ticks_waited == 0


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if tick_every > 1:
		if not ticks_now():
			_ticks_waited += 1
			return
		_ticks_waited = 0
		delta *= tick_every
	# A transform write dirties the entire equipped model. A heading reads
	# back wrapped to within half a turn (a yaw of 4.9 as -1.4), so compare
	# the angle between them, or half the bodies are written every tick.
	if absf(angle_difference(rotation.y, cmd.yaw)) > YAW_SAME:
		rotation.y = cmd.yaw
	if hand.position != HAND_REST:
		hand.position = HAND_REST
	var pitch := Vector3(cmd.pitch, 0.0, 0.0)
	if hand.rotation != pitch:
		hand.rotation = pitch
	_simulate_timers(delta)
	if seated:
		global_position = seat_point
		velocity = Vector3.ZERO
	elif vehicle == null:
		_simulate_movement(delta)
	elif crouched or crouch > 0.0 or slide_low > 0.0:
		# Seated: the vehicle carries the body; nobody rides crouched.
		crouched = false
		crouch = 0.0
		slide_low = 0.0
		_fit_body()
	_simulate_weapons(delta)
	ability.tick(delta)
	if cmd.ability_pressed and stagger_left <= 0.0 and not weapons_locked and not fire_safe and not blades_only:
		ability.activate()
	artifact.tick(delta)
	if cmd.artifact_pressed and stagger_left <= 0.0 and not weapons_locked and not fire_safe and not blades_only:
		artifact.activate()
	_simulate_helmet(delta)
	visor.tick(cmd, delta)
	if not weapons_locked and not fire_safe and not blades_only:
		_simulate_heal(delta)
	# On a client of an online raid, using things is the server's decision.
	if cmd.interact_pressed and Combat.authoritative:
		var target := find_interactable()
		var raid := Raid.of(self) if crate != null else null
		if raid != null:
			# Hands full: the crate goes into what you look at, or down.
			raid.set_down_crate(self, target)
		elif target:
			if target is LootContainer and not (target as LootContainer).pile:
				var kind := REACH_UP
				if target.global_position.y - global_position.y < REACH_LOW:
					kind = REACH_BAG if (target as LootContainer).is_bag else REACH_CRATE
				reach_mark = (((reach_mark >> 2) + 1) % 4096 << 2) | kind
			target.interact(self)
	if global_position.y < WorldDef.VOID_Y_MAX and _below_world():
		kill("void")
	_pulse_sign_out_beacon(delta)


## The helmet comes off onto the hip, or back on, as the command asks
## (`helmet_stow`). Bare-headed there is nothing to take off.
func _simulate_helmet(delta: float) -> void:
	if not visor.enabled:
		helmet_stow = 0.0
		visor.stowed = false
		return
	var off := cmd.helmet_off and not is_dead
	helmet_stow = move_toward(helmet_stow, 1.0 if off else 0.0, delta / maxf(helmet_stow_time, 0.01))
	visor.stowed = helmet_stow >= HELMET_LIFTED


## True while a helmet is worn and on the head, not clipped to the hip.
func helmet_on_head() -> bool:
	return visor.working()


## True while the lamp on the helmet's brow shines: switched on (the held
## `ActorCommand.lamp`), the helmet on the head and its wearer alive. On the
## hip it goes dark and comes back on with the helmet. The beam is drawn by
## `ActorSkin` (view only).
func lamp_lit() -> bool:
	return cmd.lamp and helmet_on_head() and not is_dead


## Fallen out of the world: below its `WorldDef.void_y`. Asked only once
## below the highest any world sets, so the walk up the tree is rare.
func _below_world() -> bool:
	var world := Worlds.of(self)
	return global_position.y < (world.void_y if world != null else WorldDef.VOID_Y_MAX)


func _simulate_timers(delta: float) -> void:
	stagger_left = maxf(0.0, stagger_left - delta)
	hit_slow_left = maxf(0.0, hit_slow_left - delta)
	if struck_left > 0.0:
		struck_left = maxf(0.0, struck_left - delta)
	else:
		_struck_rest_left = maxf(0.0, _struck_rest_left - delta)
	knocked_left = maxf(0.0, knocked_left - delta)
	if broken_left > 0.0:
		broken_left -= delta
		if broken_left <= 0.0:
			mend_guard()
	_show_guard_break()
	riposte_left = maxf(0.0, riposte_left - delta)
	protected_left = maxf(0.0, protected_left - delta)
	flight.jam_left = maxf(0.0, flight.jam_left - delta)
	graze_left = maxf(0.0, graze_left - delta)
	_stamina_wait = maxf(0.0, _stamina_wait - delta)
	boosts.tick(delta)
	if _stamina_wait <= 0.0 and broken_left <= 0.0:
		stamina = minf(max_stamina, stamina + stamina_regen * boosts.regen_mult() * delta)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and body_mesh:
			body_mesh.material_override = _base_material


## Takes stamina if there is enough. Returns false and takes nothing otherwise.
func spend_stamina(amount: float) -> bool:
	if amount <= 0.0:
		return true
	# A stim makes every cost cheaper (`Boosts.cost_mult`).
	amount *= boosts.cost_mult()
	if stamina < amount:
		return false
	stamina -= amount
	_stamina_wait = stamina_regen_delay
	return true


## Gives stamina back (a melee kill, `MeleeWeapon.kill_stamina`), up to full.
func gain_stamina(amount: float) -> void:
	stamina = minf(stamina + amount, max_stamina)


## A melee blow or a parry wears `amount` of this body's stamina away: its
## guard (`MeleeWeapon.pressure`). True when that emptied it.
func wear_guard(amount: float) -> bool:
	if amount <= 0.0 or stamina <= 0.0:
		return false
	stamina = maxf(0.0, stamina - amount)
	_stamina_wait = stamina_regen_delay
	return stamina <= 0.0


## This bot's guard gives way: it buckles, open to a finishing blow for
## `duration`. The authority's call; `MeleeWeapon` decides on whom.
func break_guard(duration: float) -> void:
	stamina = 0.0
	broken_left = duration
	var blade := get_active_weapon() as MeleeWeapon
	if blade != null:
		blade.drop_aim()
	stagger(duration, true)
	notice.emit("Guard broken")


## The broken guard is over: finished, or got back up.
func mend_guard() -> void:
	broken_left = 0.0
	stamina = maxf(stamina, max_stamina * guard_back)


## True while this body's guard is broken. A client reads it off what the
## server already sends: held off balance with no stamina left.
func guard_broken() -> bool:
	return broken_left > 0.0 or (stamina_seen >= 0.0 and stamina_seen < 0.01 and stagger_left > 0.0)


## The moment a bot's guard gives way, heard and seen on every machine: a
## crack and sparks at the chest. View only.
func _show_guard_break() -> void:
	var broken := not is_dead and guard_broken()
	if broken and not _broken_was and is_inside_tree() and MeleeWeapon.can_be_finished(self):
		var chest := global_position + Vector3.UP * stand_height * 0.6
		Sfx.play("parry", global_position, 2.0, 90.0, Sfx.UNIT_SIZE, 0.6)
		Sfx.play("impact_hard", global_position, 0.0, 90.0, Sfx.UNIT_SIZE, 0.8)
		var ahead := -global_basis.z
		for side: float in [-1.0, 1.0]:
			Fx.slash(get_parent(), chest + ahead * 0.25, global_basis.x * side + Vector3.UP * 0.5, ahead, Color(1.0, 0.8, 0.45), 1.0)
	_broken_was = broken


## Someone else's stamina as the server last said (0 to 1), below zero until
## it has. Their own `stamina` here is only this machine's guess from their
## presses, which hears of no guarded blow; it goes on deciding which of
## their swings are played, and this is only shown.
var stamina_seen := -1.0


## How much of its stamina this body has left, 0 to 1, as everyone sees it.
func stamina_share() -> float:
	return stamina_seen if stamina_seen >= 0.0 else clampf(stamina / maxf(max_stamina, 0.01), 0.0, 1.0)


## The stamina spent, as a state carries it (`ActorCommand.STATE_SPENT_MASK`).
func spent_bits() -> int:
	return roundi((1.0 - clampf(stamina / maxf(max_stamina, 0.01), 0.0, 1.0)) * 63.0) << ActorCommand.STATE_SPENT_SHIFT


## The share of stamina left that a state's flags say.
static func share_in(bits: int) -> float:
	return 1.0 - float((bits & ActorCommand.STATE_SPENT_MASK) >> ActorCommand.STATE_SPENT_SHIFT) / 63.0


func pause_stamina_regen() -> void:
	_stamina_wait = maxf(_stamina_wait, 0.2)


## Throws this body off balance for `duration`: an attack in progress is
## cut off and the guard drops. `quiet` (a light's hit stun) says nothing.
func stagger(duration: float, quiet := false) -> void:
	stagger_left = maxf(stagger_left, duration)
	if not quiet:
		notice.emit("Staggered")


## A clean melee blow from `by` puts off this body's next swing for
## `duration` (`struck_left`). A blow from someone else while that runs, or
## within `struck_rest` of it, takes nothing more.
func lose_turn(duration: float, by: Actor) -> void:
	var who := by.get_instance_id()
	if who != _struck_by and (struck_left > 0.0 or _struck_rest_left > 0.0):
		return
	_struck_by = who
	_struck_rest_left = struck_rest
	struck_left = maxf(struck_left, duration)


## The server's word on `struck_left`, on a client. A swing begun here in
## the moment before the word came never began on the server, which kept the
## press for later: it is taken back and kept here too.
func take_struck(seconds: float) -> void:
	if struck_left <= 0.0 and seconds > STRUCK_HEARD:
		struck_left = seconds
		var blade := get_active_weapon() as MeleeWeapon
		if blade != null:
			blade.hold_swing()
	elif absf(struck_left - seconds) > 0.15:
		struck_left = seconds


## Pushes this body along `push` (m/s, flat), easing off over `time` s: the
## jolt of a blow landing (`MeleeWeapon._react`). A newer, harder shove
## replaces a weaker one still going. The authority's call; clients see
## it in the positions it sends.
func shove(push: Vector3, time: float) -> void:
	push.y = 0.0
	var now := _shove_vel * (_shove_left / maxf(_shove_time, 0.001)) if _shove_left > 0.0 else Vector3.ZERO
	if push.length() < now.length() or time <= 0.0:
		return
	_shove_vel = push
	_shove_time = time
	_shove_left = time


## Knocks this body off its feet for `duration` (the hammer's ground
## pound): down on the ground and up again, staggered all the while and
## unable to walk. The server's call; clients see it through
## `ActorCommand.STATE_KNOCKED_DOWN`, and `ActorSkin` shows the fall.
func knock_down(duration: float) -> void:
	stagger_left = maxf(stagger_left, duration)
	if knocked_left <= 0.0:
		knocked_time = duration
	knocked_left = maxf(knocked_left, duration)
	knocked_time = maxf(knocked_time, knocked_left)
	notice.emit("Knocked down")


## How this body dodges now: "roll" on the ground, whatever rig is worn
## (Caleb's call; "backstep" when it goes back, `_steps_back`); in the air "jet_step" in boots, "thrust" in a
## jetpack, "flap" in wings, and a plain "dash" with no rig.
func dodge_style(on_floor := true) -> String:
	if on_floor:
		return "roll"
	if not flight.enabled or not flight.working():
		return "dash"
	if flight.glide_speed > 0.0:
		return "flap"
	if flight.graze_window > 0.0:
		return "jet_step"
	return "thrust"


## True when the dodge just begun goes back from the way the body aims: a step
## back that keeps facing the foe, as Souls-likes do it, not a somersault.
func _steps_back(yaw_basis: Basis) -> bool:
	return (yaw_basis * Vector3.FORWARD).dot(_dash_dir) < cos(step_from)


## Where the roll goes from the way the body faces now (radians, positive
## to the left, about pi straight back), for views.
func roll_heading() -> float:
	if roll_dir == Vector3.ZERO:
		return 0.0
	var local := global_basis.orthonormalized().inverse() * roll_dir
	return atan2(-local.x, -local.z)


## How far down a roll has the body, 0 to 1: up through the leap, down for
## the tumble (`ROLL_DOWN`), up again from `ROLL_UP`, so the hit body
## (`HitBody.zones`) is as low as the tumbling model.
func roll_low() -> float:
	if dodge_left <= 0.0 or dodge_shown != "roll":
		return 0.0
	var done := 1.0 - dodge_left / maxf(dodge_time, 0.001)
	return clampf(minf((done - ROLL_DOWN.x) / (ROLL_DOWN.y - ROLL_DOWN.x), (1.0 - done) / (1.0 - ROLL_UP)), 0.0, 1.0)


## True while a dodge and its recovery keep the weapon from answering.
func dodging() -> bool:
	return _dodge_rest > 0.0


## Gives the weapon in hand a chance to block or parry a hit.
func modify_incoming(info: DamageInfo) -> void:
	if evade_left > 0.0 and info.kind in ["melee", "slam", "hook"] and not is_dead:
		# Mid-dodge, a swing passes through.
		info.amount = 0.0
		notice.emit("Evaded")
		return
	var weapon := get_active_weapon()
	if weapon and not is_dead and stagger_left <= 0.0:
		weapon.modify_incoming(info)
	ability.modify_incoming(info)
	# Boots: a round that lands in a dash's graze window only grazes.
	if graze_left > 0.0 and info.kind == "bullet":
		info.amount *= flight.graze_mult
	if info.zone == "weak":
		# Struck on the weak spot itself: it reads as a critical hit, with the
		# head's marker and sound.
		info.amount *= rear_damage_mult if rear_damage_mult != 1.0 else WEAK_SPOT_MULT
		info.headshot = true
	elif rear_damage_mult != 1.0 and not (info.zone != "" and HitBody.has_weak(self)) and hit_from_behind(info):
		info.amount *= rear_damage_mult
	if toughness > 1.0:
		info.amount /= toughness
	if enemy_harm != 1.0 and info.source is Actor and is_instance_valid(info.source) \
			and (info.source as Actor).faction != faction:
		info.amount *= enemy_harm


## Whether a hit comes at the body's back (within `rear_arc_deg` of straight
## behind the way it faces) or from steeply above, judged from where the
## attacker stands, else from where the hit landed.
func hit_from_behind(info: DamageInfo) -> bool:
	var from := info.position
	if info.source is Node3D and is_instance_valid(info.source):
		from = (info.source as Node3D).global_position
	var to := from - (global_position + Vector3(0.0, stand_height * 0.5, 0.0))
	if to.length_squared() < 0.0001:
		return false
	to = to.normalized()
	if to.y > 0.8:
		return true
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length_squared() < 0.0001:
		return false
	var facing := Basis(Vector3.UP, cmd.yaw) * Vector3.FORWARD
	return facing.angle_to(flat.normalized()) >= PI - deg_to_rad(rear_arc_deg)

## Standing still with nothing asked of it: resting on a plain floor
## (`_after_move`), not told to move, turn, jump, crouch or stand, fire or
## block, switch weapons, and showing nothing (an emote, the watch, the
## phone, an inspect, a toy, the helmet on its way off or on). A client
## steps such a body less often in a safe zone (`WorldDef.rest_thin`) and
## poses it less often (`ActorSkin.rest_pose_steps`), and both go back to
## full the moment this ends.
func at_rest() -> bool:
	return _rest_ok and cmd.move == Vector2.ZERO and not cmd.jump and not cmd.primary \
			and not cmd.secondary and cmd.crouch == crouched and not is_dead and vehicle == null \
			and not seated and absf(angle_difference(rotation.y, cmd.yaw)) <= YAW_SAME \
			and cmd.emote == 0 and not cmd.watch_up and not cmd.phone and not cmd.inspect \
			and cmd.switch_weapon == -1 and toy_in_hand == "" \
			and helmet_stow == (1.0 if cmd.helmet_off and visor.enabled else 0.0)


## Whether this tick's move can be the last one's again (`rest_skip`):
## asked with the velocity set for the move, before it.
func _can_rest(rise: float) -> bool:
	if not rest_skip or not _rest_ok or _rest_skipped >= REST_RECHECK or rise != 0.0:
		return false
	if velocity.x != 0.0 or velocity.z != 0.0 or velocity.y > 0.0:
		return false
	return global_position == _rest_at


## Notes what a real move did, for `_can_rest`: whether the body stood
## still on a plain static floor, touching nothing else.
func _after_move(from: Vector3) -> void:
	_rest_skipped = 0
	_rest_at = global_position
	_rest_vy = velocity.y
	_rest_ok = false
	if not is_on_floor() or not from.is_equal_approx(global_position):
		return
	if velocity.x != 0.0 or velocity.z != 0.0 or get_platform_velocity() != Vector3.ZERO:
		return
	for i in get_slide_collision_count():
		var collider := get_slide_collision(i).get_collider()
		if not (collider is StaticBody3D) or collider is AnimatableBody3D:
			return
	_rest_ok = true


func _simulate_movement(delta: float) -> void:
	if vault_left > 0.0:
		_simulate_vault(delta)
		return
	var on_floor := is_on_floor()
	var yaw_basis := Basis(Vector3.UP, cmd.yaw)
	var wish := yaw_basis * Vector3(cmd.move.x, 0.0, -cmd.move.y)
	if wish.length() > 1.0:
		wish = wish.normalized()

	refresh_carry()
	var speed := sprint_speed if (cmd.sprint and cmd.move.y > 0.0) else walk_speed
	# Drinking a warming drink: a walk (`use_walk_only`, the item's "walk_only").
	if use_walk_only and heal_time_left > 0.0:
		speed = walk_speed
	if crate != null:
		# A crate in both hands: a slow walk, and no rig takes the weight.
		speed = walk_speed * crate_speed
		cmd.jump = false
		if not on_floor:
			cmd.jump_pressed = false
	# Looking through binoculars: no running, and a slow walk.
	if visor.is_zoomed():
		speed = walk_speed * visor.move_mult()
	if crouched and on_floor:
		speed = minf(speed, crouch_speed)
	var held := get_active_weapon()
	if held is Gun and ((held as Gun).is_aiming() or cmd.primary):
		# Aimed, or pulling the trigger, a sprint is only a walk.
		speed = minf(speed, walk_speed)
	if speed > walk_speed and on_floor and cmd.move.y > 0.0:
		sprint_recover = sprint_out_time
	if held:
		speed *= held.move_speed_mult()
	if flight.enabled:
		speed *= flight.ground_speed_mult
	speed *= carry_speed
	if hit_slow_left > 0.0:
		speed *= hit_slow_mult
	var staggered := stagger_left > 0.0
	if staggered:
		speed *= stagger_speed_mult
	if knocked_left > 0.0:
		# Down on the ground: no walking until back up.
		speed = 0.0
	# The body's own momentum: last tick's pushes taken back off, so
	# whatever drives it now carries on underneath them.
	var horizontal := _own_momentum()
	if _special_pushed:
		_special_pushed = false
		if special_left <= 0.0:
			# Over: back to the speed it set off with, whatever a body or
			# a wall glanced it into on the way.
			horizontal = _special_before
	if on_floor:
		flight.launched = false
		_first_spread = true
		_wall_kicked = Vector3.ZERO
		_carrying = false
	flight.refill(delta, on_floor)
	_measure_altitude(on_floor)
	_measure_indoors(on_floor)
	# A boost cut by the trigger flares upright into a hover while it is held.
	_boost_flare = cmd.primary and not on_floor and (_boost_flare or flight.is_boosting)
	# Gliding: holding jump while falling with wings carries you forward,
	# and letting go folds them (Caleb's call). Once gliding you stay
	# gliding while you climb on your speed. Soaring (held sprint), the
	# wings keep gliding with jump let go.
	# Coyote time: just off a ledge, a press is still a jump from the ground
	# (before a rig's own air press, and no glide starts on it).
	_coyote_left = coyote_time if on_floor else maxf(0.0, _coyote_left - delta)
	if global_position != _rest_at:
		# Put somewhere from outside (a teleport, out of a seat) since the
		# last move: it walked off no ledge.
		_coyote_left = 0.0
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	var coyote_jump := cmd.jump_pressed and not on_floor and _coyote_left > 0.0 \
			and velocity.y <= 0.0 and not staggered
	flight.is_gliding = flight.can_glide() and not on_floor and not staggered and not coyote_jump \
			and (cmd.jump or (flight.is_gliding and cmd.sprint and flight.can_soar())) \
			and (velocity.y < 0.0 or flight.is_gliding) \
			and not (flight.flap_hover and _wants_hover(on_floor, staggered))
	flight.is_soaring = flight.is_gliding and cmd.sprint and flight.can_soar() and not flight.overheated
	_ease_glide_trim(delta)
	_update_pull(delta)
	_update_wingover(horizontal, delta)
	_update_hug(horizontal)
	var flipped := _update_flip(wish, yaw_basis, on_floor, staggered, delta)
	flight.is_skating = _wants_skate(on_floor, staggered)
	_was_skating = flight.is_skating
	_update_grade(horizontal, delta)
	flight.is_skimming = flight.skim_ready() and cmd.jump and not on_floor and not staggered and not flight.is_skating \
			and not coyote_jump
	if not flight.is_gliding:
		_glide_high = -INF
		if not _glide_launch:
			_first_spread = false
		_bank = 0.0
		_glide_launch = true
	if _dash_spent and _dash_left <= 0.0 and horizontal.length() <= maxf(_dash_keep, speed) + 0.01:
		_dash_spent = false
	# A rig taking over from a jump or a fall bites over a moment.
	var rig_flies := flight.is_skating or flight.is_skimming or flight.is_gliding \
			or _wants_boost(on_floor, staggered) or _wants_hover(on_floor, staggered)
	if rig_flies and not _rig_flew and not on_floor:
		_rig_blend_left = flight_blend
	elif not rig_flies:
		_rig_blend_left = 0.0
	_rig_blend_left = maxf(0.0, _rig_blend_left - delta)
	_rig_flew = rig_flies
	walk_target = wish * speed
	if flight.is_skating:
		horizontal = _skate_velocity(horizontal, wish, yaw_basis, delta)
	elif on_floor:
		horizontal = _ground_velocity(horizontal, wish, speed, delta)
	elif flight.is_skimming:
		horizontal = horizontal.move_toward(wish * flight.skim_speed, flight.skim_accel * delta)
	elif flight.is_gliding:
		horizontal = _glide_velocity(horizontal, wish, yaw_basis, delta)
	elif _wants_boost(on_floor, staggered):
		pass  # Boosting: `_simulate_hover` flies the whole velocity.
	elif _wants_hover(on_floor, staggered):
		horizontal = _cruise_velocity(horizontal, wish, delta)
	else:
		horizontal = _air_velocity(horizontal, wish, speed, delta)

	_dash_cd = maxf(0.0, _dash_cd - delta)
	evade_left = maxf(0.0, evade_left - delta)
	dodge_left = maxf(0.0, dodge_left - delta)
	_dodge_rest = maxf(0.0, _dodge_rest - delta)
	_dodge_ask = dodge_keep if cmd.dash and on_floor else maxf(0.0, _dodge_ask - delta)
	if (cmd.dash or (_dodge_ask > 0.0 and on_floor)) and _dash_cd <= 0.0 and not staggered \
			and not _rig_dashes(on_floor) and spend_stamina(dash_stamina):
		_dodge_ask = 0.0
		var entry := Vector3(horizontal.x, 0.0, horizontal.z)
		var style := dodge_style(on_floor)
		_dash_dir = yaw_basis * Vector3.FORWARD
		if wish.length() > 0.1:
			_dash_dir = wish.normalized()
		elif style == "roll":
			_dash_dir = entry.normalized() if entry.length() > turn_in_from else yaw_basis * Vector3.BACK
		if style == "roll" and _steps_back(yaw_basis):
			style = "backstep"
		dodge_entry = entry.length()
		_dodge_from = entry
		match style:
			"roll":
				_dash_left = roll_time
				_dash_cd = roll_time + roll_rest
			"backstep":
				_dash_left = step_time
				_dash_cd = step_time + step_rest
			_:
				_dash_left = dash_time
				_dash_cd = dash_cooldown
		_dash_keep = maxf(horizontal.length(), speed)
		if style == "roll":
			# A roll out of a run keeps the run's pace, up to a sprint.
			_dash_speed_now = clampf(dodge_entry, roll_speed, maxf(roll_speed, sprint_speed))
		elif style == "backstep":
			_dash_speed_now = clampf(dodge_entry, step_speed, maxf(step_speed, walk_speed))
		else:
			_dash_speed_now = dash_speed * (thrust_dodge_mult if style == "thrust" else 1.0)
		graze_left = flight.graze_window if flight.working() and not style in ["roll", "backstep"] else 0.0
		evade_left = roll_evade if style == "roll" else (step_evade if style == "backstep" else _dash_left * evade_share)
		dodge_left = _dash_left
		dodge_time = _dash_left
		dodge_shown = style
		roll_dir = _dash_dir
		var melee := get_active_weapon() as MeleeWeapon
		_dodge_rest = _dash_left + (roll_recover if style in ["roll", "backstep"] and melee != null else dodge_recover)
		_roll_press = 0.0
		if melee != null:
			melee.on_dodge()
	if _dash_left > 0.0:
		var pace := 1.0
		var turned := 1.0
		if dodge_shown in ["roll", "backstep"]:
			# The middle of this tick's stretch, so it goes as far at any step.
			var burst := roll_burst if dodge_shown == "roll" else step_burst
			pace = lerpf(burst.y, burst.x, clampf((_dash_left - delta * 0.5) / maxf(dodge_time, 0.001), 0.0, 1.0))
			if dodge_entry > turn_in_from:
				turned = smoothstep(0.0, turn_in_time, dodge_time - _dash_left + delta)
		_dash_left -= delta
		horizontal = _dodge_from.lerp(_dash_dir * _dash_speed_now * pace, turned)
		slide_left = 0.0
		_dash_spent = true
	horizontal = _simulate_slide(horizontal, on_floor, staggered, delta)
	_simulate_crouch(delta)

	# Impulses go into the momentum; pushes ride on top of it for the tick.
	horizontal += _air_dash(wish, yaw_basis, on_floor, staggered, delta, flipped)
	if flip_left > 0.0:
		horizontal = _flip_velocity()
	_rig_special(wish, on_floor, staggered, delta)
	if _shove_left > 0.0:
		# Eases off over its length: a jolt, then the feet catch it.
		_push(_shove_vel * (_shove_left / maxf(_shove_time, 0.001)))
		_shove_left -= delta
	velocity.x = horizontal.x + _pushes.x
	velocity.z = horizontal.z + _pushes.z

	var ground_jump := (on_floor and (cmd.jump_pressed or _jump_buffer > 0.0) and not staggered) or coyote_jump
	if cmd.jump_pressed:
		_late_settling = false
	if ground_jump and _try_vault(wish, horizontal):
		_coyote_left = 0.0
		_jump_buffer = 0.0
		_jump_rising = false
		_simulate_vault(delta)
		return
	if ground_jump:
		velocity.y = jump_velocity * carry_jump
		_coyote_left = 0.0
		_jump_buffer = 0.0
		# Only a held key arms the cut: a bot's one-tick press jumps in full.
		_jump_rising = cmd.jump
	elif cmd.jump_pressed and not staggered and flight.is_gliding and flight.pulse_velocity > 0.0:
		# A wing pulse: up, keeping the airspeed.
		var pulse := flight.try_pulse(flight.lift_cap(gravity))
		if pulse > 0.0:
			velocity.y = maxf(velocity.y, pulse)
	elif cmd.jump_pressed and not staggered and not on_floor and _wall_kick():
		pass  # Kicked off a wall: free, once a time in the air.
	elif cmd.jump_pressed and not staggered and not on_floor and _late_burn(wish):
		pass  # The fall caught just above the ground.
	elif cmd.jump_pressed and not staggered and not on_floor and _slope_kick():
		pass  # Kicked off as the ground turned up.
	elif cmd.jump_pressed and not staggered:
		var burst := flight.try_burst(flight.lift_cap(gravity))
		if burst > 0.0:
			velocity.y = maxf(velocity.y, burst)
			if flight.burst_push > 0.0 and wish.length() > 0.1:
				# Boots kick you the way you steer, not only up.
				var along := Vector3(velocity.x, 0.0, velocity.z).dot(wish.normalized())
				var push := wish.normalized() * flight.kick_push(along, _since_press)
				velocity.x += push.x
				velocity.z += push.z
		elif not on_floor and not flight.is_gliding and not flight.is_skimming:
			# Nothing in the air took the press: keep it for the landing.
			_jump_buffer = jump_buffer_time
	if cmd.jump_pressed and not ground_jump:
		_jump_rising = false
	if cmd.dash or (cmd.jump_pressed and not ground_jump and not _slope_kicked):
		_since_press = 0.0
	else:
		_since_press += delta
	_slope_kicked = false
	# A jetpack's jets hold you up only while aim is held, and a boost lights
	# them too (Caleb's call: no hover that stays on by itself).
	flight.is_boosting = _wants_boost(on_floor, staggered)
	flight.is_hovering = flight.is_boosting or _wants_hover(on_floor, staggered)
	flight.is_coasting = false
	if _late_settling:
		_late_settling = not on_floor and not flight.is_hovering and not staggered \
				and vehicle == null and flight.working()
	if on_floor or velocity.y <= flight.max_rise_speed or (flight.is_hovering and not flight.is_boosting):
		_late_rising = false
	if not flight.is_boosting or not cmd.free_look:
		_boost_yaw = NAN
	if flight.is_hovering:
		_simulate_hover(delta)
	elif flight.is_skating:
		_simulate_skate(delta)
	elif flight.is_skimming:
		_simulate_skim(delta)
	else:
		# Wings cool only on the ground; boots only near a surface.
		flight.aloft = not on_floor and (flight.ground_cool_only or (flight.can_skim()
				and height_above_ground(flight.skim_probe) >= flight.skim_low))
		# Wings' thrust is the flapping of a hover only: Space from a fall
		# is the glide.
		var thrust := flight.tick(cmd.jump and not on_floor and not staggered and not flight.flap_hover
				and not _late_rising and not _late_settling,
				delta, flight.climb_heat_mult)
		velocity.y += (thrust - gravity) * delta
		if thrust > 0.0:
			# Under the ceiling the climb eases off and stops on it.
			velocity.y = minf(velocity.y, flight.max_rise_speed * flight.climb_room() * flight.indoor_factor())
		elif _late_settling:
			velocity.y = maxf(velocity.y, -late_burn_settle)
		if flight.is_gliding:
			# The wings catch a fall or a dive over a moment, never in one
			# tick: sinking faster than the glide allows eases back to it.
			var sink := -_glide_sink()
			var caught := velocity.y if velocity.y >= sink \
					else minf(sink, velocity.y + (gravity + flight.glide_catch_accel) * delta)
			# Pulling up with speed in hand climbs on it.
			var pull := -glide_trim() if wingover_left <= 0.0 else 0.0
			var air_speed := Vector2(velocity.x, velocity.z).length()
			var spare := air_speed - flight.glide_speed * flight.glide_stall
			if pull > 0.0 and spare > 0.1:
				# The lift fades out as the speed comes down to the stall.
				var lift := air_speed * sin(pull * 0.7) * clampf(spare / (flight.glide_speed * 0.15), 0.0, 1.0)
				# Banked, the pull goes into the turn more than into height.
				lift *= 1.0 - flight.glide_bank_lift_loss * absf(_bank)
				# Speed buys height only up to the ceiling; soaring, the
				# thrust climbs steadily, never in a zoom.
				lift = minf(lift, flight.lift_cap(gravity))
				if flight.is_soaring:
					lift = minf(lift, flight.soar_climb)
				caught = maxf(caught, minf(lift, velocity.y + (gravity + flight.glide_lift_accel) * delta))
			if velocity.y < -flight.glide_fall_speed - 2.0:
				_swoop_owed = true
			if caught > 0.0 and not flight.is_soaring and _glide_high > -INF:
				if _swoop_owed:
					# The bottom of a swoop: it gives back only its share of
					# the height the dive spent.
					_glide_high -= maxf(_glide_high - global_position.y, 0.0) * (1.0 - _swoop_share)
					_swoop_owed = false
					_swoop_share = flight.swoop_keep
				# A pull-up rises no faster than would carry it just up to the
				# glide's high point: a swoop gives back what the dive spent
				# (and a boost bought), never more.
				var rise := sqrt(2.0 * gravity * maxf(_glide_high - global_position.y, 0.0))
				if caught > rise:
					caught = move_toward(caught, rise, gravity * flight.glide_climb_over * delta)
			velocity.y = caught
	if _jump_rising and not ground_jump:
		if velocity.y <= 0.0 or flight.is_gliding or flight.is_hovering or flight.is_skating \
				or flight.is_skimming or special_left > 0.0:
			_jump_rising = false
		elif not cmd.jump:
			# Let go on the way up: a short hop.
			velocity.y *= jump_cut
			_jump_rising = false
	_take_gusts(on_floor, delta)
	velocity.y = maxf(velocity.y, -max_fall_speed)
	if special_left > 0.0 and special_kind == "dive":
		# The dive flies its whole line, over the glide, gravity and any push.
		velocity = _special_vel
		_pushes = Vector3.ZERO
	elif special_left > 0.0:
		# The lunge flies its own line, up or down too, over gravity.
		velocity.y = _special_vel.y

	# The air rising under an updraft carries the body along on top of its
	# own climb or fall: added for the move and taken off again after it.
	var rise := _ride_updraft(on_floor)
	if _glide_high > -INF:
		# What the air lifts a glide by is the wings' to keep: a later swoop
		# may climb that much higher (Caleb's call: rising air earns back
		# the height swoops cost).
		_glide_high += rise * delta
	velocity.y += rise
	var fall_speed := -velocity.y
	var gliding := flight.is_gliding
	var diving := special_left > 0.0 and special_kind == "dive"
	if _can_rest(rise):
		_rest_skipped += 1
		velocity.y = _rest_vy
		_carried = _pushes
	else:
		var from := global_position
		var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
		if tick_every > 1:
			# One longer step: the engine moves a body by one tick of velocity.
			velocity *= tick_every
			move_and_slide()
			velocity /= tick_every
		else:
			move_and_slide()
		_settle_pushes()
		if on_floor and not ground_jump and velocity.y <= 0.0:
			_step_up(from, motion)
			_step_down(motion)
		_after_move(from)
	if rise != 0.0:
		# Landed or bumped a roof: the slide already took the speed off.
		velocity.y = minf(velocity.y, 0.0) if is_on_floor() or is_on_ceiling() else velocity.y - rise

	var now_on_floor := is_on_floor()
	airborne_time = 0.0 if now_on_floor else airborne_time + delta
	if now_on_floor and not _was_on_floor:
		_slide_landing()
		landed.emit(maxf(fall_speed, 0.0))
		if diving:
			_dive_landed()
		_hurt_by_fall(fall_speed, gliding or diving)
	_was_on_floor = now_on_floor
	_moved_vel = velocity


## The body's own flat momentum at the start of a tick: its velocity with
## last tick's pushes taken off. Exactly, when nothing has touched the
## velocity since the move; set from outside, only as far as each push is
## still in it, so a velocity the server sent or a teleport's stop is
## never turned round by a push this side added.
func _own_momentum() -> Vector3:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var carried := _carried
	_carried = Vector3.ZERO
	_pushes = Vector3.ZERO
	if carried == Vector3.ZERO:
		return flat
	if velocity == _moved_vel:
		return flat - carried
	var dir := carried.normalized()
	return flat - dir * clampf(flat.dot(dir), 0.0, carried.length())


## Adds a push to this tick's move: flat speed carried on top of the body's
## own momentum and taken off again next tick.
func _push(flat: Vector3) -> void:
	_pushes += Vector3(flat.x, 0.0, flat.z)


## After the move: what is left of this tick's pushes in the velocity. A
## surface the move slid along took the same share off a push into it as
## off the body.
func _settle_pushes() -> void:
	_carried = _pushes
	if _carried == Vector3.ZERO:
		return
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		var into := _carried.dot(normal)
		if into < 0.0:
			_carried -= normal * into
	_carried.y = 0.0


## On the ground the legs take the body to the speed asked at
## `ground_accel`. Faster than that with the keys held along the way it
## goes (a landing out of a glide, a slide let go, a skate touched down),
## the extra is run off at `carry_decel` rather than stopped: let go of the
## keys, or turn away, and the feet plant as ever. A dodge's burst is never
## run off this way (`_dash_spent`).
func _ground_velocity(horizontal: Vector3, wish: Vector3, speed: float, delta: float) -> Vector3:
	var goal := wish * speed
	if wish.length() > 0.1 and stagger_left <= 0.0 and knocked_left <= 0.0 and not _dash_spent:
		var way := wish.normalized()
		var along := horizontal.dot(way)
		if along > goal.length() and along > horizontal.length() * carry_cone:
			goal = way * maxf(goal.length(), along - carry_decel * delta)
	return horizontal.move_toward(goal, ground_accel * carry_accel * delta)


## In a plain jump or fall you can steer, and you keep your momentum: the
## keys never brake speed along the way they point, they only turn it and
## make up what is short of the legs' speed (so they add none over what the
## body has). Speed over a sprint's bleeds off by `air_carry_drag`, and a
## dodge's burst comes back down to what it went in with (`_dash_spent`).
func _air_velocity(horizontal: Vector3, wish: Vector3, speed: float, delta: float) -> Vector3:
	var fast := horizontal.length()
	var carried := _carrying and cmd.sprint and fast <= flight.earned_top() + 0.01
	if _dash_spent and _dash_left <= 0.0 and fast > _dash_keep:
		horizontal *= move_toward(fast, _dash_keep, air_accel * carry_accel * delta) / fast
	if wish.length() > 0.01:
		var way := wish.normalized()
		var goal := way * maxf(speed * wish.length(), horizontal.dot(way))
		horizontal = horizontal.move_toward(goal, air_accel * carry_accel * delta)
	if carried and not _dash_spent and horizontal.length() > 0.5 and (wish.length() < 0.1 or horizontal.dot(wish) > 0.0):
		# Boots on a slope or wall kick: the keys turn the speed, none is lost.
		_carry_speed = maxf(fast, _carry_speed - carry_forget * delta)
		return horizontal * maxf(1.0, fast / horizontal.length())
	var top := sprint_speed * carry_speed * (flight.ground_speed_mult if flight.enabled else 1.0)
	fast = horizontal.length()
	if fast > top:
		horizontal *= (fast - (fast - top) * minf(air_carry_drag * delta, 1.0)) / fast
	return horizontal


## How hard a rig's cruise brakes speed it was handed over its own, 0 to 1:
## easing in over `flight_blend` after a jump or a fall turns into its
## flight. Inside its own speed a rig answers in full at once, so a tap of
## the jets still stops you over a spot, and its catch of a fall is as it
## was: the glide, the skate and a boost take on what they are handed by
## their own rates already.
func _rig_bite() -> float:
	if _rig_blend_left <= 0.0 or flight_blend <= 0.0:
		return 1.0
	return lerpf(flight_blend_floor, 1.0, 1.0 - _rig_blend_left / flight_blend)


## Starts a vault or mantle the way `wish` pushes if one is there (see
## `vault_min`): only pushing forward, on foot, hands free of a crate, not
## crouched, knocked down or flying. Returns whether it started.
func _try_vault(wish: Vector3, horizontal: Vector3) -> bool:
	if cmd.move.y < 0.3 or wish.length() < 0.3 or crate != null or crouched or knocked_left > 0.0 \
			or vehicle != null or flight.is_hovering or flight.is_skating:
		return false
	var dir := Vector3(wish.x, 0.0, wish.z).normalized()
	var found := _vault_probe(dir)
	if found.is_empty():
		return false
	vault_kind = found["kind"]
	vault_length = vault_time if vault_kind == "vault" else mantle_time
	vault_left = vault_length
	vault_from = global_position
	vault_top = found["top"]
	_vault_path = found["path"]
	vault_to = _vault_path[_vault_path.size() - 1]
	_vault_dir = dir
	var run := maxf(Vector2(horizontal.x, horizontal.z).length(), walk_speed)
	_vault_speed_out = run * (vault_keep if vault_kind == "vault" else mantle_keep)
	slide_left = 0.0
	_dash_left = 0.0
	return true


## Looks for something to vault or mantle `dir` (level, unit) of the body.
## Returns {} for nothing, else {kind, top, path}: the path a polyline from
## here, every leg of it swept clear with the body's own shape.
func _vault_probe(dir: Vector3) -> Dictionary:
	var t := global_transform
	var hit := KinematicCollision3D.new()
	if not test_move(t, dir * vault_reach, hit) or not _vault_solid(hit.get_collider()):
		return {}
	var normal := hit.get_normal()
	if normal.y > 0.3 or normal.dot(dir) > -0.5:
		return {}
	# How far ahead of the body's middle the face stands.
	var face := (hit.get_position() - global_position).dot(dir)
	# Up the face, high enough to clear the tallest vault.
	var rise := vault_max + vault_clear + 0.05
	var up := KinematicCollision3D.new()
	var high := t
	if test_move(high, Vector3.UP * rise, up):
		rise = up.get_travel().y
	high.origin += Vector3.UP * rise
	# Over the top, the whole body past the face.
	var over := dir * maxf(face + BODY_RADIUS + 0.1, 0.0)
	if test_move(high, over):
		return {}
	high.origin += over
	var down := KinematicCollision3D.new()
	if not test_move(high, Vector3.DOWN * (rise + 0.05), down) or not _vault_floor(down):
		return {}
	var top := high.origin.y + down.get_travel().y
	var height := top - global_position.y
	if height < vault_min or height > vault_max or rise < height + vault_clear:
		return {}
	var across := top + vault_clear
	# Up to the top, close to the face but not into it.
	var near := global_position + dir * maxf(face - BODY_RADIUS - 0.02, 0.0)
	var lift := Vector3(near.x, across, near.z)
	var path := PackedVector3Array([global_position])
	if not _vault_leg(path, lift):
		return {}
	var on_top := Vector3(high.origin.x, across, high.origin.z)
	# Thin, with lower ground beyond: over and down the far side.
	var far := on_top + dir * vault_depth
	var beyond := Transform3D(t.basis, on_top)
	if not test_move(beyond, far - on_top):
		beyond.origin = far
		var land := KinematicCollision3D.new()
		var fall := across - (global_position.y - vault_drop)
		var landed := test_move(beyond, Vector3.DOWN * fall, land)
		var floor_y := beyond.origin.y + (land.get_travel().y if landed else -fall)
		if top - floor_y > 0.35 and (not landed or _vault_floor(land)):
			var over_path := path.duplicate()
			if _vault_leg(over_path, on_top) and _vault_leg(over_path, far) \
					and _vault_leg(over_path, Vector3(far.x, floor_y, far.z)):
				return {"kind": "vault", "top": top, "path": over_path}
	# Up onto it.
	if not _vault_leg(path, on_top) or not _vault_leg(path, Vector3(on_top.x, top, on_top.z)):
		return {}
	return {"kind": "mantle", "top": top, "path": path}


## Adds a leg to a vault's path if the body's shape sweeps it clear (a
## touch within a hair of its end, the floor it comes down on, is clear).
func _vault_leg(path: PackedVector3Array, to: Vector3) -> bool:
	var from := path[path.size() - 1]
	var stop := KinematicCollision3D.new()
	if test_move(Transform3D(global_basis, from), to - from, stop) and stop.get_remainder().length() > 0.03:
		return false
	path.append(to)
	return true


## What may be vaulted: plain static ground, never a body or a vehicle.
func _vault_solid(collider: Object) -> bool:
	return collider is StaticBody3D and not (collider is AnimatableBody3D)


func _vault_floor(hit: KinematicCollision3D) -> bool:
	return _vault_solid(hit.get_collider()) and hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle


## Carries the body along the vault's path at an even pace, over gravity
## (the path was swept clear when it began), and lets it go at the end
## running the way it went.
func _simulate_vault(delta: float) -> void:
	var from := global_position
	vault_left = maxf(0.0, vault_left - delta)
	if knocked_left > 0.0:
		vault_left = 0.0
	var done := 1.0 - vault_left / maxf(vault_length, 0.001)
	global_position = _vault_point(done)
	if vault_left > 0.0:
		velocity = (global_position - from) / maxf(delta, 0.0001)
	else:
		vault_kind = ""
		velocity = _vault_dir * _vault_speed_out
		apply_floor_snap()
	_rest_at = global_position
	_rest_ok = false
	# Not on the floor through it: the first tick after lands (`landed`,
	# and a slide out of it with crouch held, `_slide_landing`).
	_was_on_floor = false
	airborne_time = 0.0


## Where on the path a share `done` (0 to 1) of the way along it lies. A
## leg's height counts `VAULT_UP_COST` of its length, so the body keeps
## going forward while it goes up and down (the clip shows the climb).
func _vault_point(done: float) -> Vector3:
	var total := 0.0
	for i in range(1, _vault_path.size()):
		total += _vault_cost(_vault_path[i] - _vault_path[i - 1])
	var left := total * clampf(done, 0.0, 1.0)
	for i in range(1, _vault_path.size()):
		var leg := _vault_cost(_vault_path[i] - _vault_path[i - 1])
		if left <= leg and leg > 0.0:
			return _vault_path[i - 1].lerp(_vault_path[i], left / leg)
		left -= leg
	return _vault_path[_vault_path.size() - 1]


const VAULT_UP_COST := 0.35


func _vault_cost(leg: Vector3) -> float:
	return Vector3(leg.x, leg.y * VAULT_UP_COST, leg.z).length()


## How far through the vault or mantle under way, 0 to 1 (0 when none).
func vault_done() -> float:
	if vault_left <= 0.0:
		return 0.0
	return 1.0 - vault_left / maxf(vault_length, 0.001)


## Walks up a ledge no higher than `step_height` (a curb, a stair) that
## stopped a move on the ground: up, on by what the move lost, and down onto
## it, only if all three are clear and it lands on walkable static ground.
## Never onto a body or a vehicle. Physics queries only, so a client
## predicts it the same.
func _step_up(from: Vector3, motion: Vector3) -> void:
	if not is_on_wall() or motion.length_squared() < 0.000001:
		return
	var dir := motion.normalized()
	# How far on the body's middle is from the ledge's edge it bumped.
	var edge := -1.0
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y < 0.7 and hit.get_normal().dot(dir) < -0.3:
			if not (hit.get_collider() is StaticBody3D):
				return
			edge = maxf(edge, (hit.get_position() - global_position).dot(dir))
	if edge < 0.0:
		return
	# On by what the move lost, and at least far enough to stand over the
	# ledge: the round foot of the capsule only sits flat on its top.
	var moved := global_position - from
	var lost := (motion - Vector3(moved.x, 0.0, moved.z)).dot(dir)
	var on := dir * clampf(maxf(lost, edge + 0.05), 0.0, BODY_RADIUS + 0.1)
	var t := global_transform
	if test_move(t, Vector3.UP * step_height):
		return
	t.origin += Vector3.UP * step_height
	if test_move(t, on):
		return
	t.origin += on
	var down := KinematicCollision3D.new()
	if not test_move(t, Vector3.DOWN * step_height, down):
		return
	if not (down.get_collider() is StaticBody3D) or down.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return
	t.origin += down.get_travel()
	if t.origin.y - global_position.y < 0.02:
		return
	global_position = t.origin
	velocity.y = 0.0
	apply_floor_snap()


## Keeps a body walking down a flight on its steps. The engine's floor snap
## refuses the edge of a step, which the capsule's round foot meets as steep
## ground, so the body flew off every edge and came down several steps on.
## Taken only over walkable static ground no further down than `step_height`,
## so a real ledge is still a fall. Physics queries only, so a client
## predicts it the same.
func _step_down(motion: Vector3) -> void:
	if is_on_floor() or motion.length_squared() < 0.000001 or special_left > 0.0 or flight.is_skating:
		return
	var down := KinematicCollision3D.new()
	if not test_move(global_transform, Vector3.DOWN * step_height, down) or not (down.get_collider() is StaticBody3D):
		return
	# Resting on an edge, the ground under the middle says whether it is a step.
	var foot := global_position + down.get_travel()
	var query := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * step_height,
			foot + Vector3.DOWN * step_height, LAYER_WORLD, [get_rid()])
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	if ground.is_empty() or not (ground["collider"] is StaticBody3D) \
			or (ground["normal"] as Vector3).angle_to(Vector3.UP) > floor_max_angle:
		return
	var snap := floor_snap_length
	var steepest := floor_max_angle
	floor_snap_length = step_height
	floor_max_angle = STEP_EDGE_ANGLE
	apply_floor_snap()
	floor_snap_length = snap
	floor_max_angle = steepest
	if is_on_floor():
		velocity.y = 0.0


## The steepest a step's edge may read under the round foot (radians).
const STEP_EDGE_ANGLE := deg_to_rad(88.0)


## A storm's gusts push a flight rig in the air (DESIGN.md "Weather: ash
## storms"), by its `gust_mult`. An acceleration, never a jolt, and a matter
## of where the actor is in the storm only, so a client predicts it.
func _take_gusts(on_floor: bool, delta: float) -> void:
	if on_floor or not flight.enabled or flight.gust_mult <= 0.0 or vehicle != null:
		return
	var raid := Raid.of(self)
	if raid == null or raid.weather.kind == "":
		return
	velocity += raid.weather.gust_at(global_position) * flight.gust_mult * delta


## How fast the air carries the actor up where it is (`Raid.rise_at`):
## only in the air and out of a vehicle. Wings riding it spend no glide
## stamina (`FlightRig.in_updraft`). A matter of where the actor is only,
## so a client predicts it.
func _ride_updraft(on_floor: bool) -> float:
	flight.in_updraft = false
	if on_floor or vehicle != null:
		return 0.0
	var raid := Raid.of(self)
	if raid == null or raid.world == null:
		return 0.0
	var rise := raid.rise_at(global_position)
	flight.in_updraft = rise > 0.0
	return rise


## A jetpack hovers in the air only while aim (`ActorCommand.secondary`,
## the right mouse button) is held: let go and you fall, or climb on held jump.
func _wants_hover(on_floor: bool, staggered: bool) -> bool:
	return (cmd.secondary or _boost_flare) and not on_floor and not staggered \
			and flight.can_hover() and not flight.overheated


## A jetpack boosts in the air on sprint, with any move key but back (the
## air dash is Alt's, Caleb's call: Shift is only speed): the jets light
## and speed you up head first along the view's heading, and the skin lays
## the body out prone as the speed builds (`ActorSkin._update_glide`). It
## needs no hover first. A press in the air starts it (so a sprinting jump
## off the ground stays a jump) and holding sprint keeps it going; with the
## jets already lit (aim held, or a boost running) holding it is enough,
## which is also how a remote player's boost follows the replicated jets.
## The boost is travel, not a fight (Caleb's call): aim or the trigger held
## brings you upright into a hover (`_boost_flare`), and a gun fires only
## `sprint_out_time` after the boost ends, as out of a sprint on the ground.
func _wants_boost(on_floor: bool, staggered: bool) -> bool:
	if on_floor or staggered or flight.boost_speed <= 0.0 or not flight.can_hover() or flight.overheated:
		return false
	if cmd.secondary or cmd.primary:
		return false
	if flight.can_skate() and height_above_ground(flight.skate_reach) < flight.skate_reach:
		return false  # Boots near the ground skate instead (`_wants_skate`).
	# Back held is no boost, but for the flip turn it made; a strafe key with it veers the boost
	# (`boost_veer`), as the air dash is Alt's now, not Shift's.
	if not cmd.sprint or (cmd.move.y < -0.1 and _flip_hold_left <= 0.0):
		return false
	return cmd.sprint_pressed or flight.is_hovering or _flip_hold_left > 0.0


## Jets lit: the rig carries your weight. Jump climbs, descend sinks, and a
## boost flies you head first along the view's heading, level unless jump or
## descend is held. The mouse's pitch never steers.
func _simulate_hover(delta: float) -> void:
	var climb := (1.0 if cmd.jump else 0.0) - (1.0 if cmd.descend else 0.0)
	flight.is_coasting = climb < 0.0 and not flight.is_boosting
	if flight.is_boosting:
		# Along the view's heading, level: jump and descend climb and sink.
		# The mouse's pitch only aims (Caleb's call: keys fly). Free look
		# held, the boost holds the heading it had and the view looks round
		# (like the wings); let go, it comes back round onto the view.
		if cmd.free_look and is_nan(_boost_yaw):
			var flat := Vector2(velocity.x, velocity.z)
			_boost_yaw = atan2(-velocity.x, -velocity.z) if flat.length() > 1.0 else cmd.yaw
		var heading := cmd.yaw if is_nan(_boost_yaw) else _boost_yaw
		sprint_recover = sprint_out_time
		var clumsy := flight.indoor_factor()
		var rise := flight.max_rise_speed * flight.climb_room() * clumsy if climb > 0.0 else climb * flight.descend_speed
		# Spooling up from slow it pulls hard, easing off near cruise speed.
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		var speed := flat.length()
		var going := clampf(speed / maxf(flight.boost_speed, 0.1), 0.0, 1.0)
		var accel := lerpf(maxf(flight.boost_launch_accel, flight.boost_accel), flight.boost_accel, going * going)
		# Descend held, a rig that dives tips over and falls on its jets.
		var diving := climb < 0.0 and flight.dive_speed > 0.0
		if diving:
			rise = -flight.dive_sink
		# A strafe key veers the boost off to that side of the view.
		var aim := _flip_way if _flip_hold_left > 0.0 \
				else Basis(Vector3.UP, heading - cmd.move.x * boost_veer) * Vector3.FORWARD
		if flip_left > 0.0:
			pass  # Swinging round: `_flip_velocity` flies it.
		elif speed > 2.0:
			# The flight path swings round toward the view at the rig's
			# rate, carrying its speed.
			var path := flat / speed
			var angle := path.signed_angle_to(aim, Vector3.UP)
			var step := clampf(angle, -flight.boost_turn_rate * delta, flight.boost_turn_rate * delta)
			path = path.rotated(Vector3.UP, step)
			# Still swinging round, it settles for less speed, as far as
			# the turn left to make (a full radian or more: all of the
			# bleed), and picks it back up out of the turn.
			var top := flight.boost_speed * clumsy * (1.0 - flight.boost_turn_bleed * minf(absf(angle - step), 1.0))
			flat = path * _boost_pace(speed, top, accel, diving, minf(absf(angle - step), 1.0), delta)
		else:
			flat = flat.move_toward(aim * flight.boost_speed * clumsy, accel * delta)
		# A dive only falls, and what a late burn threw up only slows as fast
		# as gravity takes it.
		var lift_accel := gravity if _late_rising or (diving and velocity.y > rise) else accel
		velocity = Vector3(flat.x, move_toward(velocity.y, rise, lift_accel * delta), flat.z)
		# Travel is cheap; a climb in a boost costs what any climb does, and a
		# dive is free: it is paid for in height (it does not cool either).
		if diving and velocity.y < 0.0:
			flight.tick(true, delta, 0.0)
			return
		flight.tick(true, delta, lerpf(flight.boost_heat_mult, maxf(flight.boost_heat_mult, flight.climb_heat_mult),
				flight.climb_room()) if climb > 0.0 else flight.boost_heat_mult)
		return
	var rise := flight.max_rise_speed * flight.climb_room() * flight.hover_factor() if climb > 0.0 \
			else climb * flight.descend_speed
	velocity.y = move_toward(velocity.y, rise, flight.hover_accel * delta)
	if flight.is_coasting:
		# Jets idle: sink, keep the speed, and cool off.
		flight.coast(delta)
		return
	var cruising := Vector2(velocity.x, velocity.z).length() > flight.fly_speed * 0.5
	var level := flight.cruise_heat_mult if cruising else flight.hover_heat_mult
	# Under the ceiling the climb eases off, and so does what it costs: held
	# on the ceiling, the jets only hold you there.
	flight.tick(true, delta, lerpf(level, flight.climb_heat_mult, flight.climb_room()) if climb > 0.0 else level)


## A boost's new speed after `delta`, at `speed` with `top` the speed it
## settles at: earned speed past the boost's own fades slowly
## (`FlightRig.earned_drag`, more in a turn, `turning` 0 to 1), and a dive
## builds it on the fall. Under a roof nothing is earned.
func _boost_pace(speed: float, top: float, accel: float, diving: bool, turning: float, delta: float) -> float:
	var own := flight.boost_speed
	if flight.earned_drag <= 0.0 or flight.indoor_factor() < 1.0 or (speed <= own and not diving):
		return move_toward(speed, top, accel * delta)
	var most := flight.earned_top()
	if speed > most:
		return move_toward(speed, most, accel * delta)
	var drag := flight.earned_turn_drag * turning
	if diving:
		var falling := clampf(-velocity.y / maxf(flight.dive_sink, 0.1), 0.0, 1.0)
		if speed < own:
			return move_toward(speed, top, accel * delta)
		return clampf(speed + (flight.dive_accel * falling - drag) * delta, own, most)
	return maxf(speed - (flight.earned_drag + drag) * delta, own)


## Whether a late burn would catch the fall right now
## (`FlightRig.late_burn_rise`). A ray down, only in a fast enough fall.
func late_burn_open() -> bool:
	var fall := -velocity.y
	if flight.late_burn_rise <= 0.0 or fall < flight.late_burn_min_fall or is_on_floor() \
			or vehicle != null or special_left > 0.0:
		return false
	return flight.late_burn_open(fall, height_above_ground(fall * flight.late_burn_window + 0.1))


## The jetpack's late burn (`FlightRig.late_burn_rise`): the fall caught
## just above the ground. Moving, it throws you back up and on; with no move
## key it only stops the fall, for a soft landing. A matter of the command
## and the map only, so a client predicts it.
func _late_burn(wish: Vector3) -> bool:
	if not late_burn_open() or not flight.try_late_burn():
		return false
	_jump_buffer = 0.0
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if wish.length() <= 0.1 and not flight.is_boosting:
		velocity.y = -late_burn_settle
		_late_settling = true
		return true
	velocity.y = minf(minf(-velocity.y * flight.late_burn_keep, flight.late_burn_rise), flight.lift_cap(gravity))
	_late_rising = true
	var way := flat.normalized() if flight.is_boosting and flat.length() > 1.0 else wish.normalized()
	var along := flat.dot(way)
	flat += way * clampf(flight.dive_speed - along, 0.0, flight.late_burn_push)
	velocity.x = flat.x
	velocity.z = flat.z
	return true


## A late burn with no move key sets you down at this sink, in m/s, the
## jets holding it to the ground (`_late_settling`) unless you press
## jump again, aim, boost or are staggered first (the press that lit it may
## stay held).
var late_burn_settle := 5.0
var _late_settling := false
## Rising on what a late burn threw up: past the jets' own climb, only
## gravity slows it.
var _late_rising := false


## Boots skate (Caleb's call: every rig cruises its own way): held sprint
## in the air, or on from a skate that touched down, within `skate_reach`
## of a surface. Back held brakes out of it.
func _wants_skate(on_floor: bool, staggered: bool) -> bool:
	if not flight.can_skate() or flight.overheated or staggered or not cmd.sprint or (cmd.move.y < -0.1 and _flip_hold_left <= 0.0):
		return false
	if on_floor and not _was_skating:
		return false
	return on_floor or height_above_ground(flight.skate_reach) < flight.skate_reach


## Skating: the boots carve after the view (and the strafe keys) at
## `skate_turn_rate`, speeding up to `skate_speed`. Faster than that, the
## speed is earned: it fades slowly, a downhill builds it and a climb takes
## it back (`FlightRig.slope_speed`).
func _skate_velocity(horizontal: Vector3, wish: Vector3, yaw_basis: Basis, delta: float) -> Vector3:
	var want := wish.normalized() if wish.length() > 0.1 else yaw_basis * Vector3.FORWARD
	if _flip_hold_left > 0.0:
		want = _flip_way
	var speed := horizontal.length()
	var heading := horizontal / speed if speed > 1.0 else want
	var angle := heading.signed_angle_to(want, Vector3.UP)
	var step := flight.skate_turn_rate * delta
	heading = heading.rotated(Vector3.UP, clampf(angle, -step, step))
	# A hard carve costs a little speed.
	var top := flight.skate_speed * flight.indoor_factor() * (1.0 - 0.15 * clampf(absf(angle), 0.0, 1.0))
	return heading * _skate_pace(speed, top, clampf(absf(angle), 0.0, 1.0), delta)


## A skate's new speed after `delta`: up to its own `top` as ever, and past
## `skate_speed` on what slopes and kicks have earned. Under a roof, or
## without slopes to ride, nothing is earned.
func _skate_pace(speed: float, top: float, turning: float, delta: float) -> float:
	var own := flight.skate_speed
	var most := flight.slope_speed
	if most <= own or flight.indoor_factor() < 1.0:
		return move_toward(speed, top, flight.skate_accel * delta)
	if speed > most:
		return move_toward(speed, most, flight.skate_accel * delta)
	var slope := _grade if absf(_grade) >= flight.slope_least else 0.0
	var gain := -flight.slope_pull * slope - flight.earned_drag - flight.earned_turn_drag * turning
	if speed < own - 0.05 or (speed <= own + 0.05 and gain <= 0.0):
		return move_toward(speed, top, flight.skate_accel * delta)
	return clampf(speed + gain * delta, own, most)


## True while a skate rides a downhill steep enough to end in a slope kick.
func is_downhill() -> bool:
	return _downhill


## Reads the ground under a skate and opens the slope kick's window as a
## downhill ends (`FlightRig.slope_kick_window`). One ray a tick, and only on
## a skate that rides slopes.
func _update_grade(horizontal: Vector3, delta: float) -> void:
	slope_kick_left = maxf(0.0, slope_kick_left - delta)
	if not flight.is_skating or flight.slope_speed <= 0.0 or not is_inside_tree():
		_grade = 0.0
		_downhill = false
		if not flight.is_skating:
			slope_kick_left = 0.0
		return
	if velocity.y <= maxf(0.0, _grade * horizontal.length()) + 1.0:
		_carrying = false  # Down off a slope kick, not still rising on it.
		_wall_kicked = Vector3.ZERO
	var speed := horizontal.length()
	var grade := 0.0
	if speed > 2.0:
		var from := global_position + Vector3(0.0, 0.1, 0.0)
		var down := Vector3(0.0, -flight.skate_reach - 0.1, 0.0)
		var hit := get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(from, from + down, LAYER_WORLD))
		if not hit.is_empty():
			var normal: Vector3 = hit["normal"]
			grade = clampf(-(normal.x * horizontal.x + normal.z * horizontal.z) / speed / maxf(normal.y, 0.3), -1.0, 1.0)
	_grade = lerpf(_grade, grade, 1.0 - exp(-grade_follow * delta))
	if _grade < -flight.slope_least:
		_downhill = true
		slope_kick_left = 0.0
	elif _downhill and _grade > -flight.slope_least * 0.5:
		_downhill = false
		if speed > flight.skate_speed:
			slope_kick_left = flight.slope_kick_window


## The slope kick (`FlightRig.slope_kick_window`): a kick off a skate as a
## downhill turns up, free and with a charge back, a little faster, its
## speed kept in the air. A
## matter of the command and the map only, so a client predicts it.
func _slope_kick() -> bool:
	if slope_kick_left <= 0.0 or not flight.is_skating or not flight.working():
		return false
	var up := minf(flight.burst_velocity, flight.lift_cap(gravity))
	if up < FlightRig.MIN_LIFT:
		return false
	slope_kick_left = 0.0
	_carrying = true
	_carry_speed = 0.0
	velocity.y = maxf(velocity.y, up)
	_slope_kicked = true
	_since_press = flight.rhythm_rest
	_add_pace(flight.slope_kick_push)
	flight.charges = mini(flight.charges + 1, flight.max_charges)
	flight.burst_fired.emit()
	flight.slope_kick_fired.emit()
	return true


## Speeds the body up by `more` m/s the way it goes, never past the rig's
## earned top speed.
func _add_pace(more: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if speed < 0.5:
		return
	flat *= (speed + clampf(flight.earned_top() - speed, 0.0, more)) / speed
	velocity.x = flat.x
	velocity.z = flat.z


## The boots' flip turn (`FlightRig.flip_keep`): the dash key with back
## held out of a cruise. Counts one down and starts the next; returns whether
## it took this tick's dash. The view never turns by itself, so the new
## heading holds for a moment while the player brings it round.
func _update_flip(wish: Vector3, yaw_basis: Basis, on_floor: bool, staggered: bool, delta: float) -> bool:
	# Last tick's cruise, before this tick's back key brakes out of it.
	_since_cruise = 0.0 if flight.is_skating or flight.is_boosting else _since_cruise + delta
	flip_left = maxf(0.0, flip_left - delta)
	_flip_hold_left = maxf(0.0, _flip_hold_left - delta)
	if on_floor and not _was_skating or staggered or not cmd.sprint or not flight.working() or flight.overheated:
		flip_left = 0.0
		_flip_hold_left = 0.0
	elif flip_left <= 0.0 and _flip_hold_left > 0.0 and cmd.move.y > -0.1 \
			and (yaw_basis * Vector3.FORWARD).angle_to(_flip_way) < flip_release:
		_flip_hold_left = 0.0
	var flat := _own_momentum()
	if not cmd.dash or flight.flip_keep <= 0.0 or on_floor or staggered or not cmd.sprint or cmd.move.y > -0.5 \
			or _since_cruise > flip_grace or flat.length() < flight.flip_least or flat.dot(wish) >= 0.0 \
			or flip_left > 0.0 or _air_dash_cd > 0.0 or air_dash_left > 0.0 or not flight.try_air_dash():
		return false
	_flip_from = flat
	_flip_way = -flat.normalized()
	flip_left = flight.flip_time
	_flip_hold_left = flight.flip_time + flight.flip_hold
	_air_dash_cd = flight.air_dash_time + flight.air_dash_cooldown
	graze_left = flight.graze_window
	flight.flip_fired.emit()
	return true


## The way a flip turn sends the body, level.
func flip_way() -> Vector3:
	return _flip_way


## The swing round: from the way it came to `flip_keep` of that speed back.
func _flip_velocity() -> Vector3:
	var done := 1.0 - flip_left / maxf(flight.flip_time, 0.01)
	return _flip_from.lerp(_flip_from * -flight.flip_keep, smoothstep(0.0, 1.0, done))


## Skating: the boots hold `skate_height` over whatever is below, rising and
## sinking with it; a kick still carries you up first.
func _simulate_skate(delta: float) -> void:
	var height := height_above_ground(flight.skate_reach)
	# Following a slope takes this much rise or drop by itself.
	var along := _grade * Vector2(velocity.x, velocity.z).length()
	if velocity.y > maxf(along, 0.0) and height > flight.skate_height:
		velocity.y -= gravity * delta
	else:
		var want := along + clampf((flight.skate_height - height) * 4.0, -flight.skate_lift, flight.skate_lift)
		velocity.y = move_toward(velocity.y, want, (gravity + 20.0) * delta)
	flight.tick(false, delta)


## Boots skimming: a kick rises as usual, then the boots hold your height
## (descend sinks), and the heat follows the height over what is below.
func _simulate_skim(delta: float) -> void:
	if velocity.y > 0.0 and not cmd.descend:
		velocity.y -= gravity * delta
	else:
		velocity.y = move_toward(velocity.y, -flight.descend_speed if cmd.descend else 0.0,
				flight.skim_hold_accel * delta)
	flight.skim(delta, height_above_ground(flight.skim_probe))


## Boots kick off a wall (Caleb's call, the style pass: free-running): jump
## pressed in the air with a wall beside you kicks you up (`wall_kick`, cut
## to top out on the ceiling) and away from it (`wall_kick_push`), keeping
## the speed you had along it, for no charge, once a time in the air, and
## again off every wall that faces another way than the last
## (`FlightRig.wall_chain_push`), each adding a little speed. A
## matter of the command and the map only, so a client predicts it.
func _wall_kick() -> bool:
	if flight.wall_kick <= 0.0 or (_wall_kicked != Vector3.ZERO and flight.wall_chain_push <= 0.0) or not flight.working() or flight.is_skating:
		return false
	var up := minf(flight.wall_kick, flight.lift_cap(gravity))
	if up < FlightRig.MIN_LIFT:
		return false
	var normal := wall_beside(BODY_RADIUS + WALL_KICK_REACH)
	if normal == Vector3.ZERO or (_wall_kicked != Vector3.ZERO and normal.dot(_wall_kicked) > WALL_CHAIN_FACING):
		return false
	var chained := _wall_kicked != Vector3.ZERO
	_wall_kicked = normal
	velocity.y = maxf(velocity.y, up)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	flat -= normal * minf(flat.dot(normal), 0.0)
	flat += normal * flight.wall_kick_push
	velocity.x = flat.x
	velocity.z = flat.z
	if flight.wall_chain_push > 0.0:
		if chained:
			# The speed it reached the wall with is given back, and a little more.
			_add_pace(maxf(0.0, _carry_speed - flat.length()) + flight.wall_chain_push)
			flight.wall_chain_fired.emit()
		_carrying = true
		_carry_speed = Vector2(velocity.x, velocity.z).length()
	flight.burst_fired.emit()
	return true


## True while jump would chain a kick off another wall (`_wall_kick`): only
## after a first one, in the same flight.
func wall_chain_open() -> bool:
	if _wall_kicked == Vector3.ZERO or flight.wall_chain_push <= 0.0 or flight.wall_kick <= 0.0 \
			or not flight.working() or flight.is_skating or is_on_floor():
		return false
	var normal := wall_beside(BODY_RADIUS + WALL_KICK_REACH)
	return normal != Vector3.ZERO and normal.dot(_wall_kicked) <= WALL_CHAIN_FACING


## The level way out of the nearest wall within `reach` of the body's
## middle (eight rays round it at waist height), or zero if there is none.
func wall_beside(reach: float) -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.9, 0.0)
	var best := INF
	var normal := Vector3.ZERO
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * reach, LAYER_WORLD)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		var level := Vector3(n.x, 0.0, n.z)
		var dist := from.distance_to(hit["position"])
		if level.length() > 0.7 and dist < best:
			best = dist
			normal = level.normalized()
	return normal


## Tells the flight rig how high it is over the world's ground, for its
## ceiling (`FlightRig.ceiling`). Only rigs with a ceiling ask, and only in
## the air.
## A world may have a rig count from the floor its wearer last stood on
## instead (`WorldDef.rig_ceiling_from_floor`).
func _measure_altitude(on_floor: bool) -> void:
	flight.altitude_known = false
	if on_floor:
		_floor_y = global_position.y
	if not flight.enabled or flight.ceiling <= 0.0 or on_floor:
		return
	var ground := ground_level()
	if is_nan(ground):
		return
	if not is_nan(_floor_y) and _floor_y > ground and _ceiling_from_floor():
		ground = _floor_y
	flight.altitude_known = true
	flight.altitude = global_position.y - ground


## Whether the world has this rig count its ceiling from the last floor,
## asked once per rig worn.
func _ceiling_from_floor() -> bool:
	if _floor_rule_rig != flight.item_id:
		var raid := Raid.of(self)
		_floor_rule_rig = flight.item_id
		_floor_rule = raid != null and raid.world != null and raid.world.rig_ceiling_from_floor(flight.item_id)
	return _floor_rule


## The height of the world's ground under the actor, ignoring roofs and
## anything else built on it: the map's `ground_height` where it has one,
## else the map's own origin (see the map contract in `WorldDef`). NAN
## outside a raid, where nothing says where the ground is.
func ground_level() -> float:
	var map := ground_map
	if map == null:
		var raid := Raid.of(self)
		map = raid.map if raid != null else null
	if map == null or not is_instance_valid(map) or not map.is_inside_tree():
		return NAN
	if map.has_method("ground_height"):
		return map.call("ground_height", global_position.x, global_position.z)
	return map.global_position.y


## How high the feet are over the world below, up to `reach` meters.
func height_above_ground(reach: float) -> float:
	if not is_inside_tree():
		return reach
	var from := global_position + Vector3(0.0, 0.1, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -reach - 0.1, 0.0), LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return reach if hit.is_empty() else maxf(0.0, global_position.y - (hit["position"] as Vector3).y)


## Tells the flight rig whether a roof is close overhead (`roof_reach`),
## for rigs that fly worse indoors. Only in the air, and only for a rig that
## cares (`FlightRig.indoor_mult` under 1).
func _measure_indoors(on_floor: bool) -> void:
	flight.indoors = false
	if on_floor or not flight.enabled or flight.indoor_mult >= 1.0 or not is_inside_tree():
		return
	var from := global_position + Vector3(0.0, BODY_HEIGHT, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, roof_reach, 0.0), LAYER_WORLD)
	flight.indoors = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## A hard landing in a world hurts, through `Combat.deal` like any damage
## (so a safe zone refuses it). A glide lands softly, and the rig scales the
## rest (`FlightRig.fall_damage_mult`).
func _hurt_by_fall(fall_speed: float, gliding: bool) -> void:
	var mult := flight.fall_damage_mult if flight.enabled else 1.0
	var amount := (fall_speed - fall_safe_speed) * fall_damage * mult
	# Only out in a world: the home base and other test rooms cost nothing.
	if amount <= 0.0 or gliding or vehicle != null or is_dead or Raid.of(self) == null:
		return
	var info := DamageInfo.new()
	info.amount = amount
	info.kind = "fall"
	info.position = global_position
	info.armor_pierce = 1.0
	Combat.deal(self, info)


## Jets lit: the move keys cruise you about. Slow, you go where you steer;
## at speed the heading only turns at `FlightRig.cruise_turn_rate`, and
## letting go of the keys (or pulling the other way) brakes to a stop.
func _cruise_velocity(horizontal: Vector3, wish: Vector3, delta: float) -> Vector3:
	var speed := horizontal.length()
	var fly_speed := flight.fly_speed * flight.hover_factor()
	# Handed more speed than it cruises at, the rig takes it down gently at first.
	var accel := flight.fly_accel * carry_accel * (_rig_bite() if speed > fly_speed else 1.0)
	if wish.length() < 0.1 or speed < fly_speed * 0.6:
		return horizontal.move_toward(wish * fly_speed, accel * delta)
	var heading := horizontal / speed
	var angle := heading.signed_angle_to(wish.normalized(), Vector3.UP)
	if absf(angle) > 2.0:
		return horizontal.move_toward(Vector3.ZERO, accel * delta)
	var step := flight.cruise_turn_rate * carry_accel * delta
	heading = heading.rotated(Vector3.UP, clampf(angle, -step, step))
	return heading * move_toward(speed, wish.length() * fly_speed, accel * delta)


## Whether the dash key (Alt) is the rig's air dash now, not the dodge: in
## the air on a working rig that dashes (Caleb's call: Alt for every quick
## move, Shift only for speed).
func _rig_dashes(on_floor: bool) -> bool:
	return not on_floor and flight.working() and flight.air_dash_speed > 0.0


## Every rig: the dash key (Alt) in the air dashes the way the move keys
## point, forward with none held, on the rig's charges or heat; Shift is
## only for speed (Caleb's call), so its press in a wing glide is the
## wings' boost, never a dash. The dash is a push (`_push`), so the rig's
## own flight (a glide, a cruise, a skim) carries on the same way after
## it; a wing boost is an impulse, returned to be added to the momentum.
func _air_dash(wish: Vector3, yaw_basis: Basis, on_floor: bool, staggered: bool, delta: float,
		flipped := false) -> Vector3:
	_air_dash_cd = maxf(0.0, _air_dash_cd - delta)
	var boost := _glide_boost_kind()
	flight.is_boosting_fuel = false
	if boost != 0 and flight.fuel_max > 0.0 and not on_floor and not staggered:
		return _fuel_boost(boost, yaw_basis, delta)
	var pressed := (cmd.sprint_pressed and boost != 0) or (cmd.dash and not flipped and boost == 0 and _rig_dashes(on_floor))
	if on_floor or staggered:
		air_dash_left = 0.0
	elif pressed and _air_dash_cd <= 0.0 and air_dash_left <= 0.0:
		if not flight.try_air_dash(flight.glide_boost_heat if boost != 0 else -1.0):
			return Vector3.ZERO
		_air_dash_cd = flight.air_dash_time + flight.air_dash_cooldown
		air_dash_side = 0.0
		if boost != 0:
			# What a boost buys may be climbed on: the high point a swoop
			# rises to goes up by the height its push is worth.
			var push := flight.glide_boost_climb if boost < 0 else flight.glide_boost
			var flat := Vector2(velocity.x, velocity.z).length()
			var worth := push * push / (2.0 * gravity) if boost < 0 \
					else ((flat + push) * (flat + push) - flat * flat) / (2.0 * maxf(flight.glide_climb_cost, 1.0))
			_glide_high = maxf(_glide_high, global_position.y) + worth
		if boost < 0:
			# Wings pulled up (back held): the boost climbs instead of going
			# backwards (Caleb's call), keeping the airspeed like a pulse.
			velocity.y = maxf(velocity.y, minf(flight.glide_boost_climb, flight.lift_cap(gravity)))
			return Vector3.ZERO
		if boost > 0:
			# A wing boost thrusts you the way you face (the way the wings
			# point, in free look), and the speed is kept: the glide carries
			# it and bleeds it off at `glide_drag`.
			var ahead := Vector3(velocity.x, 0.0, velocity.z)
			var thrust := ahead.normalized() if cmd.free_look and ahead.length() > 1.0 else yaw_basis * Vector3.FORWARD
			return thrust * flight.glide_boost
		_air_dash_dir = wish.normalized() if wish.length() > 0.1 else yaw_basis * Vector3.FORWARD
		air_dash_side = (yaw_basis.inverse() * _air_dash_dir).x
		air_dash_left = flight.air_dash_time
		_air_dash_share = flight.dash_share(_since_press)
		graze_left = flight.graze_window
	if air_dash_left <= 0.0:
		return Vector3.ZERO
	air_dash_left -= delta
	_push(_air_dash_dir * flight.air_dash_speed * _air_dash_share)
	return Vector3.ZERO


## The flight rig's special on its own key (`FlightRig.special`). The
## boots' lunge: a press crouches for `special_windup` (everyone sees it
## coming), then flies `special_distance` m in `special_time` the way the
## move keys point, or where you look with none held, through a dodge
## window (`evade_left`, `graze_left`). The first body it runs into is hit
## through `Combat.deal` for no damage, as a swing ("melee"), so a dodge
## lets it pass, a guard stops it and a parry staggers whoever lunged;
## otherwise they are shoved on along the line and staggered, and the lunge
## stops there. Its flat velocity is a push (`_push`); its rise or drop
## sets `velocity.y`.
func _rig_special(wish: Vector3, on_floor: bool, staggered: bool, delta: float) -> void:
	if staggered or knocked_left > 0.0 or not flight.working():
		special_windup_left = 0.0
		special_left = 0.0
		return
	if cmd.rig_special_pressed and special_windup_left <= 0.0 and special_left <= 0.0 \
			and (flight.special in ["lunge", "burn"] or (flight.special == "dive" and not on_floor)) \
			and flight.try_special():
		special_kind = flight.special
		special_windup_left = flight.special_windup
		_special_hit.clear()
		if special_kind == "dive":
			return
		# Fixed now, as the crouch shows it: where the keys point, or the aim
		# (a hard burn with no key held goes straight up).
		var aim := get_aim_dir()
		if special_kind == "burn" and wish.length() <= 0.1:
			aim = Vector3.UP
		var dir := wish.normalized() if wish.length() > 0.1 else aim
		if on_floor and dir.y < 0.0:
			dir.y = 0.0
		if dir.y > 0.0:
			# No higher than the rig may climb.
			dir.y *= flight.climb_room()
		if dir.length() < 0.1:
			dir = Vector3(aim.x, 0.0, aim.z)
		_special_vel = dir.normalized() * flight.special_distance / maxf(flight.special_time, 0.05)
		return
	if special_windup_left > 0.0:
		special_windup_left -= delta
		if special_windup_left > 0.0:
			return
		special_left = flight.special_time
		_special_before = Vector3(velocity.x, 0.0, velocity.z)
		if special_kind == "dive":
			# Folded: off down the line of the aim, from the speed in hand.
			_special_vel = _dive_line(get_aim_dir()) * maxf(velocity.length(), dive_entry_speed)
			_dive_top = global_position.y
		elif special_kind == "burn":
			if Combat.authoritative:
				_burn_blast()
		else:
			evade_left = maxf(evade_left, flight.special_time * evade_share)
			graze_left = maxf(graze_left, flight.special_time)
			if on_floor and _special_vel.y <= 0.0:
				# Off the ground in a low skim rather than along the dirt.
				_special_vel.y = 1.5
	if special_left <= 0.0:
		return
	special_left -= delta
	if special_kind == "dive":
		_dive_step(delta)
		return
	if Combat.authoritative and special_kind == "lunge":
		_special_contact()
	if special_left <= 0.0 and _special_vel.y > 0.0:
		# Spent: no zoom on upward, the rest is the rig's own flight.
		velocity.y = minf(_special_vel.y, special_carry_rise)
	_special_pushed = true
	_push(_special_vel)


## A jetpack's hard burn lights: whoever is right under the nozzles
## (`FlightRig.special_radius` across, `burn_reach` down) is knocked back
## out from under it and staggered through `Combat.deal`, for no damage. A
## dodge lets it pass. The authority's call.
func _burn_blast() -> void:
	if not is_inside_tree():
		return
	var seen := Combat.positions_seen_by(self)
	for node: Variant in get_tree().get_nodes_in_group("actors"):
		if not is_instance_valid(node):
			continue
		var other := node as Actor
		if other == null or other == self or other.is_dead or other.evade_left > 0.0:
			continue
		var at: Vector3 = seen.get(other, other.global_position)
		var below := global_position.y - at.y
		var flat := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
		if below < -0.5 or below > burn_reach or flat.length() > flight.special_radius:
			continue
		if not Combat.deal(other, DamageInfo.make(0.0, self, "slam", at)) or other.is_dead:
			continue
		var away := flat.normalized() if flat.length() > 0.2 else Vector3(_special_vel.x, 0.0, _special_vel.z).normalized() * -1.0
		if away.length() < 0.1:
			away = -global_basis.z
		other.shove(away * flight.special_shove, 0.4)
		other.stagger(flight.special_stagger)


## The wings' power dive: the line of the aim, but always well down.
func _dive_line(aim: Vector3) -> Vector3:
	var line := aim.normalized()
	if line.y > -dive_least_drop:
		var flat := Vector2(line.x, line.z).normalized() * sqrt(1.0 - dive_least_drop * dive_least_drop)
		line = Vector3(flat.x, -dive_least_drop, flat.y)
	return line.normalized()


## One tick of a power dive: speeding up to `FlightRig.special_speed`
## (`special_accel`) and turning after the aim (`dive_turn_rate`). It ends
## on the ground (`_dive_landed`), against a wall, or on Space held once
## under way: the wings open on the speed and the glide swoops up on it.
func _dive_step(delta: float) -> void:
	var speed := move_toward(_special_vel.length(), flight.special_speed, flight.special_accel * delta)
	var line := _special_vel.normalized()
	var want := _dive_line(get_aim_dir())
	var angle := line.angle_to(want)
	if angle > 0.001:
		line = line.slerp(want, minf(1.0, dive_turn_rate * delta / angle)).normalized()
	_special_vel = line * speed
	if is_on_wall() or (cmd.jump and flight.special_time - special_left > dive_pull_after):
		special_left = 0.0
		velocity = _special_vel
		# The wings open on the dive's speed: a swoop climbs back up to
		# where the dive began, never higher (as any glide's, `_glide_high`).
		_glide_high = _dive_top
		_glide_launch = false
		_begin_pull()


## A power dive struck the ground: everyone close round is knocked off
## their feet through `Combat.deal`, for no damage (a dodge lets it pass).
## The authority's call; the diver lands softly, as out of a glide.
func _dive_landed() -> void:
	special_left = 0.0
	special_landed.emit()
	if not Combat.authoritative or not is_inside_tree():
		return
	var seen := Combat.positions_seen_by(self)
	for node: Variant in get_tree().get_nodes_in_group("actors"):
		if not is_instance_valid(node):
			continue
		var other := node as Actor
		if other == null or other == self or other.is_dead:
			continue
		var at: Vector3 = seen.get(other, other.global_position)
		if at.distance_to(global_position) > flight.special_radius or other.evade_left > 0.0:
			continue
		if Combat.deal(other, DamageInfo.make(0.0, self, "slam", at)) and not other.is_dead:
			other.knock_down(flight.special_stagger)


## Whoever the lunge runs into this tick, as the server saw them
## (`Combat.positions_seen_by`). The authority's call.
func _special_contact() -> void:
	if not is_inside_tree():
		return
	var seen := Combat.positions_seen_by(self)
	var line := Vector3(_special_vel.x, 0.0, _special_vel.z).normalized()
	for node: Variant in get_tree().get_nodes_in_group("actors"):
		if not is_instance_valid(node):
			continue
		var other := node as Actor
		if other == null or other == self or other.is_dead or other in _special_hit:
			continue
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - global_position
		if absf(to.y) > stand_height or Vector2(to.x, to.z).length() > special_reach:
			continue
		_special_hit.append(other)
		if other.evade_left > 0.0:
			continue  # Dodged: the lunge passes them by.
		var info := DamageInfo.make(0.0, self, "melee", at)
		if not Combat.deal(other, info):
			continue
		# Stopped on them, whatever their guard made of it.
		special_left = 0.0
		if info.parried:
			return
		var away := line if line.length() > 0.1 else Vector3(to.x, 0.0, to.z).normalized()
		# A bigger body is heavier, as for a blow (`MeleeWeapon._react`).
		var push := flight.special_shove / pow(maxf(other.stand_height / BODY_HEIGHT, 1.0), 3.0)
		if info.blocked:
			other.shove(away * push * 0.5, 0.3)
			return
		other.shove(away * push, 0.4)
		other.stagger(flight.special_stagger)
		return


## Wings with a fuel tank: Shift held in a glide thrusts for as long as
## there is fuel (`FlightRig.burn_fuel`), the way you face, or, the nose
## pulled up, climbs. Returns the velocity to add this tick.
func _fuel_boost(boost: int, yaw_basis: Basis, delta: float) -> Vector3:
	if not cmd.sprint:
		return Vector3.ZERO
	var share := flight.burn_fuel(delta)
	if share <= 0.0:
		return Vector3.ZERO
	flight.is_boosting_fuel = true
	var thrust_speed := flight.fuel_thrust() * delta * share
	if boost < 0:
		velocity.y = maxf(velocity.y, minf(flight.glide_boost_climb, flight.lift_cap(gravity)))
		_glide_high = maxf(_glide_high, global_position.y) + flight.glide_boost_climb * flight.glide_boost_climb \
				/ (2.0 * gravity) * delta * share / maxf(flight.fuel_max, 0.01)
		return Vector3.ZERO
	var ahead := Vector3(velocity.x, 0.0, velocity.z)
	var thrust := ahead.normalized() if cmd.free_look and ahead.length() > 1.0 else yaw_basis * Vector3.FORWARD
	var flat := ahead.length()
	if stoop_held():
		# In a dive a boost buys speed alone: the bottom of the dive is where
		# height is settled (`_swoop_share`).
		return thrust * thrust_speed
	_glide_high = maxf(_glide_high, global_position.y) + ((flat + thrust_speed) * (flat + thrust_speed) - flat * flat) \
			/ (2.0 * maxf(flight.glide_climb_cost, 1.0))
	return thrust * thrust_speed


## What a boost press (Shift) does in a glide on a rig with a wing
## boost (`FlightRig.glide_boost`): -1 climbs (looking well up, the nose
## pulled up), 1 thrusts the way you face (wings never dash sideways), 0
## is the ordinary air dash (not gliding).
func _glide_boost_kind() -> int:
	if not flight.is_gliding or flight.glide_boost <= 0.0:
		return 0
	# The keys' intent, not the eased nose: Shift + S climbs at once.
	return -1 if _glide_trim_wanted() < -0.5 else 1


## Wings: touching down fast turns into a slide that keeps the speed.
func _slide_landing() -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if flight.slide_landing_speed <= 0.0 or speed < flight.slide_landing_speed or slide_left > 0.0:
		return
	_slide_dir = Vector3(velocity.x, 0.0, velocity.z) / speed
	_slide_from = speed
	slide_left = slide_time
	_slide_cd = slide_time + slide_cooldown


## How much the air spoils aim: none on the ground or riding, 1 in a
## plain fall, and the rig's `FlightRig.flight_aim` while it flies its own
## way: jets lit and not boosting (jetpack, a little), dashing or skimming
## low (boots, none) or gliding (wings, worse than a fall).
func air_aim() -> float:
	if vehicle != null or airborne_time < 0.15:
		return 0.0
	if flight.is_hovering and not flight.is_boosting:
		return flight.hover_aim if flight.hover_aim >= 0.0 else flight.flight_aim
	if flight.is_skating or (flight.is_skimming and flight.skim_band() == 0) \
			or (air_dash_left > 0.0 and flight.graze_window > 0.0):
		return flight.flight_aim
	if flight.is_gliding:
		return flight.flight_aim
	return 1.0


## Wings spread (or just folded) stop a main gun from firing.
func wings_block(weapon: Weapon) -> bool:
	return _wing_stow > 0.0 and weapon is Gun and not (weapon as Gun).is_sidearm


## The bank the wings roll toward, -1 to 1 (positive turns right). The
## wings fly where you look, like a bird (Caleb's call): they bank onto the
## view's heading, easing off as the heading comes round to it so they
## settle without swinging past. A strafe key held rolls them that way
## instead, for a harder turn. Holding free look (`ActorCommand.free_look`)
## the wings fly straight on and only the strafe keys turn them, so the view
## can look round and aim anywhere.
func glide_steer(heading: Vector3, yaw_basis: Basis) -> float:
	var strafe := clampf(cmd.move.x, -1.0, 1.0)
	if absf(strafe) > 0.1 or cmd.free_look:
		return strafe
	var off := heading.signed_angle_to(yaw_basis * Vector3.FORWARD, Vector3.UP)
	return -clampf(off / maxf(flight.glide_align_angle, 0.01), -1.0, 1.0)


## How far the glide is tipped: 1 a full dive, -1 a full pull up. W and S
## pitch the wings like a stick (Caleb's call, over the mouse's pitch): W
## held dives, S held pulls up, neither holds level. The mouse still turns
## them.
## The keys swing the nose over `glide_trim_time` seconds rather than in
## one tick, so a pull-up comes on smoothly (`_ease_glide_trim`).
func glide_trim() -> float:
	return _glide_trim


## Where W and S want the nose: 1 down, -1 up, 0 level.
func _glide_trim_wanted() -> float:
	return clampf(cmd.move.y, -1.0, 1.0)


## Steps the nose toward where the keys want it (level off the wings).
func _ease_glide_trim(delta: float) -> void:
	var wanted := _glide_trim_wanted() if flight.is_gliding else 0.0
	_glide_trim = move_toward(_glide_trim, wanted, delta / maxf(glide_trim_time, 0.01))


## Wings: seconds the nose takes to swing from level to a full pull-up or dive.
var glide_trim_time := 0.35
var _glide_trim := 0.0




## Wings: the airbrake (C held; W and S are the pitch).
func glide_braking() -> bool:
	return flight.is_gliding and cmd.descend


## A glide flies like a wing: it only ever goes the way it points, and its
## speed is momentum. The wings bank round onto where you look
## (`glide_steer`) and the heading turns with the bank, at up to
## `FlightRig.glide_turn_rate`; W dives for speed and S pulls up
## (`glide_trim`, Caleb's call; Shift is the boost and C the airbrake,
## `glide_braking`). Like an airplane:
## - a turn costs speed (`glide_turn_drag` at full bank), and pulling up in a
##   bank tightens the turn (`glide_pull_turn`) rather than climbing, so it
##   costs more;
## - a banked wing holds you up less, so you sink faster
##   (`glide_bank_sink`, see `_glide_sink`);
## - slow down past the stall speed and the wings stall: they barely turn,
##   you drop at `stall_sink` and pick speed back up only by falling.
## The launch is the one time the wings hand you speed: a glide that starts
## slower than the stall sets off the way you face and is carried up to it.
func _glide_velocity(horizontal: Vector3, _wish: Vector3, yaw_basis: Basis, delta: float) -> Vector3:
	var heading := horizontal.normalized() if horizontal.length() > 1.0 else yaw_basis * Vector3.FORWARD
	var air_speed := horizontal.length()
	var cruise := flight.glide_speed
	var stall := cruise * flight.glide_stall
	# The first spread after leaving the ground is carried all the way to
	# cruise, so the wings bite at once at every tier; a later spread, wings
	# folded and opened again in the air, only up to the stall speed.
	var carry := cruise if _first_spread else stall
	if air_speed >= carry - 0.01:
		_glide_launch = false
	var trim := glide_trim()
	var pull := maxf(0.0, -trim)
	if wingover_left > 0.0:
		return _wingover_velocity()
	var steer := glide_steer(heading, yaw_basis)
	if _wingover_hold_left > 0.0:
		# Out of a wingover: the new heading holds while the view comes round.
		steer = 0.0 if _wingover_key or absf(cmd.move.x) < 0.1 else steer
	_bank = move_toward(_bank, steer, flight.glide_bank_rate * delta)
	var drag := flight.glide_drag
	if flight.stoop_fall > 0.0 and air_speed > flight.stoop_speed:
		drag = flight.stoop_bend  # Nothing carries past the stoop's own speed.
	elif flight.is_hugging and _hug_left > 0.0 and trim <= 0.0:
		drag *= flight.hug_drag
		_hug_left -= delta
	# Under the stall speed the wings lose their bite fast.
	var authority := pow(clampf(air_speed / maxf(stall, 0.1), flight.stall_authority, 1.0), 2.0)
	heading = heading.rotated(Vector3.UP,
			-_bank * flight.glide_turn_rate * authority * (1.0 + flight.glide_pull_turn * pull) * delta)
	if _glide_launch:
		# The launch: the wings bite and carry you off.
		air_speed = move_toward(air_speed, carry, flight.glide_accel * cruise / FlightRig.GLIDE_REFERENCE * delta)
	elif trim > 0.0:
		var top := cruise * (1.0 + flight.glide_dive_gain * trim)
		if stoop > 0.0:
			# Tucked, the path bends down: the fall takes over from the speed
			# ahead, never past the stoop's speed along the line.
			var ahead := sqrt(maxf(0.0, flight.stoop_speed * flight.stoop_speed - velocity.y * velocity.y))
			if air_speed > ahead:
				air_speed = move_toward(air_speed, ahead, flight.stoop_bend * delta)
			top = minf(top, ahead)
		air_speed = move_toward(air_speed, top, (flight.glide_dive_accel * trim if air_speed < top else drag) * delta)
		if air_speed < cruise:
			air_speed = move_toward(air_speed, cruise, flight.glide_recover * delta)
	else:
		var under_high := global_position.y < _glide_high
		if velocity.y > 0.0:
			# Height is paid for in speed.
			air_speed -= flight.glide_climb_cost * velocity.y / maxf(air_speed, 1.0) * delta
		# Pulling up never gives speed back: held through a turn, it bleeds
		# away into a stall.
		var hold := cruise * lerpf(1.0, flight.glide_stall, pull)
		# A swoop (pulled up, climbing on a dive's speed past the glide's)
		# pays for its height in the climb's cost alone, not in drag on top
		# (Caleb's call, the style pass); at the glide's speed or under, a
		# pull-up bleeds speed as before.
		var swooping := pull > 0.0 and velocity.y > 0.0 and air_speed > cruise and not flight.is_soaring \
				and under_high
		if not swooping and velocity.y <= 0.0 and air_speed <= cruise + 0.5:
			# Gliding along at its own speed: the high point a later swoop
			# may climb back to is where it is now (a glide's slow sink is
			# never bought back).
			_glide_high = global_position.y
		if air_speed > hold and not swooping:
			air_speed = move_toward(air_speed, hold, drag * delta)
		elif pull <= 0.0:
			air_speed = move_toward(air_speed, hold, flight.glide_recover * delta)
		# Stalled, the nose drops and the fall gives speed back, but a wing
		# still pulled up stays stalled: it mushes down well under the stall.
		var floor_speed := stall * (0.6 if pull > 0.0 else 1.0)
		if air_speed < floor_speed:
			air_speed = move_toward(air_speed, floor_speed, flight.stall_recover * delta)
	if _pull_clock >= 0.0:
		# The wings open: the fall they catch becomes speed ahead.
		var whole := _pull_speed * _pull_share
		var ahead := sqrt(maxf(0.0, whole * whole - minf(velocity.y, 0.0) * minf(velocity.y, 0.0)))
		if ahead > air_speed:
			air_speed = move_toward(air_speed, ahead, flight.pull_bend * delta)
	if glide_braking() and not _glide_launch:
		# The airbrake: speed bled off, never under the stall.
		air_speed = move_toward(air_speed, minf(air_speed, stall), flight.glide_brake * delta)
	if not _glide_launch:
		# A turn costs speed, and a tight one, pulled in, costs more.
		air_speed -= flight.glide_turn_drag * absf(_bank) * (1.0 + pull) * delta
	if flight.is_soaring and air_speed < cruise:
		# Soaring: the thrust makes up what turns and climbs cost.
		air_speed = minf(cruise, air_speed + flight.soar_accel * delta)
	return heading * maxf(air_speed, 0.0)


## True while the wings are stalled: too slow to hold you up.
func glide_stalled() -> bool:
	return flight.is_gliding and not _glide_launch \
			and Vector2(velocity.x, velocity.z).length() < flight.glide_speed * flight.glide_stall - 0.5


## The fastest a glide sinks right now: faster in a dive and in a bank, and
## at `stall_sink` once stalled.
func _glide_sink() -> float:
	if flight.stall_sink > 0.0 and glide_stalled():
		return flight.stall_sink
	if wingover_left > 0.0:
		return flight.wingover_sink
	var trim := glide_trim()
	if flight.is_soaring and trim <= 0.0:
		# Soaring holds the wings level.
		return 0.0
	var sink := lerpf(flight.glide_fall_speed, flight.glide_dive_fall, trim) if trim > 0.0 else flight.glide_fall_speed
	if stoop > 0.0:
		sink = lerpf(sink, flight.stoop_fall, stoop)
	elif _hug_floor and trim <= 0.0:
		sink *= flight.hug_sink
	return sink * (1.0 + flight.glide_bank_sink * absf(_bank))


## The wings' deep stoop and pull-out (`FlightRig.stoop_fall`, `pull_from`):
## forward held deepens the dive, letting go opens the wings, and back
## pressed in the window after that is a clean pull-out.
func _update_pull(delta: float) -> void:
	if not flight.is_gliding or flight.stoop_fall <= 0.0:
		stoop = 0.0
		_stoop_held = 0.0
		_pull_clock = -1.0
		_hug_left = 0.0
		_swoop_owed = false
		_swoop_share = flight.swoop_keep
		return
	var wanted := _glide_trim_wanted()
	if wanted > 0.5 and not _glide_launch:
		_stoop_held += delta
		if _glide_high == -INF:
			# Diving before ever flying level: this is where the dive began,
			# and any speed past the glide's is worth height too.
			var over := maxf(Vector2(velocity.x, velocity.z).length_squared() - flight.glide_speed * flight.glide_speed, 0.0)
			_glide_high = global_position.y + over / (2.0 * maxf(flight.glide_climb_cost, 1.0))
		stoop = clampf((_stoop_held - flight.stoop_delay) / maxf(flight.stoop_time, 0.01), 0.0, 1.0)
		_pull_clock = -1.0
		return
	if _stoop_held > 0.0:
		_stoop_held = 0.0
		stoop = 0.0
		if -velocity.y >= flight.pull_least_fall:
			_begin_pull()
	if _pull_clock < 0.0:
		return
	if wanted < -0.5 and not _pull_tried:
		_pull_tried = true
		if _pull_clock >= flight.pull_from and _pull_clock <= flight.pull_until:
			_pull_share = flight.pull_clean_keep
			_swoop_share = flight.swoop_clean_keep
			flight.clean_pull_fired.emit()
	_pull_clock += delta
	if _pull_clock > flight.pull_until + 0.05 and velocity.y >= -flight.glide_fall_speed * 2.0:
		_pull_clock = -1.0


## True while forward is held to dive a glide on wings that can stoop.
func stoop_held() -> bool:
	return _stoop_held > 0.0


## A dive let go of: the wings start to open on its speed.
func _begin_pull() -> void:
	_pull_clock = 0.0
	_pull_speed = minf(velocity.length(), flight.stoop_speed)
	_pull_share = flight.pull_keep
	_pull_tried = false
	_swoop_share = flight.swoop_keep
	_hug_left = flight.hug_time


## True while pulling back now would be a clean pull-out: the tell for
## the visor and the tone.
func pull_open() -> bool:
	return _pull_clock >= flight.pull_from and _pull_clock <= flight.pull_until and not _pull_tried


## The seconds from now until a clean pull-out's window opens and closes
## (the first below 0 once it is open), or zeros with none on its way.
func pull_window() -> Vector2:
	if _pull_clock < 0.0 or _pull_tried or _pull_clock > flight.pull_until:
		return Vector2.ZERO
	return Vector2(flight.pull_from, flight.pull_until) - Vector2.ONE * _pull_clock


## Skimming (`FlightRig.hug_reach`): whether the ground, a roof or a wall is
## close by, one ray down and one to each side, only in a fast glide.
func _update_hug(horizontal: Vector3) -> void:
	flight.is_hugging = false
	_hug_floor = false
	flight.is_swooping = flight.is_gliding and flight.stoop_fall > 0.0 and not flight.in_updraft \
			and (_glide_trim_wanted() > 0.5 or (_glide_trim_wanted() < -0.5 and not flight.is_soaring))
	if not flight.is_gliding or flight.hug_reach <= 0.0 or not is_inside_tree() \
			or horizontal.length() < flight.glide_speed * flight.hug_least:
		return
	_hug_floor = height_above_ground(flight.hug_reach) < flight.hug_reach
	flight.is_hugging = _hug_floor
	var from := global_position + Vector3(0.0, BODY_HEIGHT * 0.5, 0.0)
	var side := horizontal.normalized().cross(Vector3.UP) * (flight.hug_reach + BODY_RADIUS)
	var space := get_world_3d().direct_space_state
	for way: Vector3 in [side, -side]:
		if flight.is_hugging:
			break
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, LAYER_WORLD)).is_empty():
			flight.is_hugging = true
	flight.is_swooping = flight.is_swooping and not flight.is_hugging


## True while a tap of a strafe key would swing a wingover: pulled up,
## and at the top of its climb or nearly out of speed.
func wingover_open() -> bool:
	return flight.wingover_time > 0.0 and flight.is_gliding and not _glide_launch and wingover_left <= 0.0 \
			and _climb_time >= flight.wingover_climb and _glide_trim_wanted() < -0.5 \
			and ((_top_time > 0.0 and _top_time <= flight.wingover_top)
			or Vector2(velocity.x, velocity.z).length() <= flight.glide_speed * flight.wingover_most)


## True while a pulled-up climb is on its way to a wingover at its top.
func wingover_due() -> bool:
	return flight.wingover_time > 0.0 and flight.is_gliding and not _glide_launch and wingover_left <= 0.0 \
			and _climb_time > 0.0 and _glide_trim_wanted() < -0.5


## The seconds an open wingover stays open at the top of its climb.
func wingover_left_open() -> float:
	return maxf(flight.wingover_top - _top_time, 0.0)


## The wings' wingover (`FlightRig.wingover_time`): counts one down and
## starts the next. The view never turns by itself, so the new heading holds
## for a moment while the player brings it round.
func _update_wingover(horizontal: Vector3, delta: float) -> void:
	wingover_left = maxf(0.0, wingover_left - delta)
	_wingover_hold_left = maxf(0.0, _wingover_hold_left - delta)
	var strafe := cmd.move.x
	var pressed := absf(strafe) > 0.5 and absf(_strafe_was) <= 0.5
	_strafe_was = strafe
	if absf(strafe) < 0.1:
		_wingover_key = false
	if not flight.is_gliding:
		wingover_left = 0.0
		_wingover_hold_left = 0.0
		_climb_time = 0.0
		return
	if wingover_left <= 0.0 and _wingover_hold_left > 0.0 \
			and (Basis(Vector3.UP, cmd.yaw) * Vector3.FORWARD).angle_to(-_wingover_from) < flip_release:
		_wingover_hold_left = 0.0
	if velocity.y > climb_top and _glide_trim_wanted() < -0.5:
		_climb_time += delta
		_top_time = 0.0
	elif velocity.y < -1.0 or _glide_trim_wanted() >= 0.0:
		_climb_time = 0.0
		_top_time = 0.0
	elif _climb_time > 0.0:
		_top_time += delta
	if not pressed or not wingover_open() or horizontal.length() < 1.0:
		return
	_wingover_from = horizontal
	_wingover_side = signf(strafe)
	_wingover_key = true
	wingover_left = flight.wingover_time
	_wingover_hold_left = flight.wingover_time + flight.wingover_hold
	_climb_time = 0.0
	_top_time = 0.0
	flight.wingover_fired.emit()


## The swing round: half a turn toward the key, out at the exit speed.
func _wingover_velocity() -> Vector3:
	var done := smoothstep(0.0, 1.0, 1.0 - wingover_left / maxf(flight.wingover_time, 0.01))
	var speed := _wingover_from.length()
	speed = lerpf(speed, maxf(speed * flight.wingover_keep, flight.glide_speed * flight.wingover_exit), done)
	return _wingover_from.normalized().rotated(Vector3.UP, -_wingover_side * PI * done) * speed


## Starts, carries on, or ends a slide, and returns the ground velocity.
func _simulate_slide(horizontal: Vector3, on_floor: bool, staggered: bool, delta: float) -> Vector3:
	_slide_cd = maxf(0.0, _slide_cd - delta)
	if cmd.slide and on_floor and slide_left <= 0.0 and _slide_cd <= 0.0 and _dash_left <= 0.0 \
			and not staggered and horizontal.length() >= slide_min_speed and spend_stamina(slide_stamina):
		_slide_dir = horizontal.normalized()
		_slide_from = maxf(horizontal.length(), slide_speed * carry_speed * (flight.ground_speed_mult if flight.enabled else 1.0))
		slide_left = slide_time
		_slide_cd = slide_time + slide_cooldown
	if slide_left > 0.0:
		# Jumping, falling off an edge or being staggered ends it; the
		# speed carries on into whatever comes next.
		if cmd.jump_pressed or not on_floor or staggered:
			slide_left = 0.0
		else:
			slide_left = maxf(0.0, slide_left - delta)
			var done := 1.0 - slide_left / slide_time
			horizontal = _slide_dir * lerpf(_slide_from, slide_end_speed, done)
	slide_low = move_toward(slide_low, 1.0 if slide_left > 0.0 else 0.0, crouch_rate * delta)
	return horizontal


func is_sliding() -> bool:
	return slide_left > 0.0


## Crouches or stands from the command, staying down while there is no room
## to stand, and sets the body's height to match.
func _simulate_crouch(delta: float) -> void:
	if special_windup_left > 0.0 and not crouched:
		# The lunge's tell: a crouch, gathered before it springs.
		crouch = move_toward(crouch, special_crouch, crouch_rate * delta)
		_fit_body()
		return
	var want := cmd.crouch and slide_left <= 0.0
	if want:
		if not crouched and slide_low > crouch:
			# Out of a slide into the crouch: no pop up in between.
			crouch = slide_low
		crouched = true
	elif crouched or (slide_left <= 0.0 and slide_low > 0.0):
		if room_to_stand():
			crouched = false
		elif not crouched:
			# A slide that ends under something low ends crouched.
			crouched = true
			crouch = maxf(crouch, slide_low)
	crouch = move_toward(crouch, 1.0 if crouched else 0.0, crouch_rate * delta)
	_fit_body()


## How tall the body stands now: `BODY_HEIGHT` up, `CROUCH_HEIGHT` crouched
## or down in a slide. Hit tests (`Combat.trace`) use the same height.
func body_height() -> float:
	return lerpf(stand_height, CROUCH_HEIGHT, maxf(crouch, slide_low))


## Makes the body `height` tall standing, eyes `eye_drop` under the top.
func set_stand_height(height: float, eye_drop := 0.2) -> void:
	stand_height = height
	eye_height = height - eye_drop
	_fit_body()
	fit_hit_area()


## Sizes the ball shots find this body by (`HitBody.HitArea`) for its look
## and height as they are now.
func fit_hit_area() -> void:
	if _hit_area != null and is_instance_valid(_hit_area):
		_hit_area.fit()


## The ball shots find this body by, or null before it enters the tree.
func hit_area() -> Area3D:
	return _hit_area


## Makes the body `radius` wide (and at least twice that tall).
func set_body_radius(radius: float) -> void:
	body_radius = radius
	if stand_height < radius * 2.0:
		set_stand_height(radius * 2.0)
	if _body_shape != null:
		_body_shape.radius = radius
	_fit_body()
	fit_hit_area()


## Whether the full standing body fits where the actor is: nothing of the
## world in the way overhead.
func room_to_stand() -> bool:
	if not is_inside_tree():
		return true
	var lift := 0.05
	var shape := CapsuleShape3D.new()
	shape.radius = BODY_RADIUS * 0.9
	shape.height = BODY_HEIGHT - lift
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (lift + shape.height * 0.5))
	query.collision_mask = LAYER_WORLD
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Steadier aim while crouched on the ground: guns spread this many times
## as wide (`Gun.current_spread_deg`).
func aim_steadiness() -> float:
	if not crouched or not is_on_floor():
		return 1.0
	return lerpf(1.0, crouch_spread_mult, crouch)


## Keeps the collision capsule as tall as `body_height`, feet on the ground.
func _fit_body() -> void:
	if _body_shape == null:
		return
	var height := body_height()
	height = maxf(height, body_radius * 2.0)
	if is_equal_approx(_body_shape.height, height):
		return
	_body_shape.height = height
	_body_col.position.y = height * 0.5


func _simulate_weapons(delta: float) -> void:
	sprint_recover = maxf(0.0, sprint_recover - delta)
	_reload_ask = reload_buffer if cmd.reload_pressed else maxf(0.0, _reload_ask - delta)
	for w in weapons:
		w.tick(delta)
	if fists != null:
		fists.tick(delta)
	if flight.glide_sidearm_only and flight.is_gliding:
		_wing_stow = flight.glide_stow_time
	else:
		_wing_stow = maxf(0.0, _wing_stow - delta)
	_tick_store(delta)
	var drew_on_pull := false
	var switch_to := cmd.switch_weapon
	if switch_to == ActorCommand.HOLSTER:
		switch_to = -1 if active_weapon_index != -1 else -2
	# Weapons come out only where they are free (Caleb's call): while locked
	# (a safe zone, a gate outpost, the base off the range) a weapon in hand
	# is put away and nothing can be drawn.
	if weapons_locked or crate != null:
		if active_weapon_index != -1 and _storing == null:
			_draw_weapon(-1)
		switch_to = -2
	elif cmd.primary and cmd.switch_weapon == -1 and active_weapon_index == -1 and _storing == null \
			and toy_in_hand == "":
		if last_drawn >= 0 and last_drawn < weapons.size() and not slot_order().is_empty():
			# Empty hands and a pull of the trigger: the weapon last held
			# comes out. That pull only draws it.
			_draw_weapon(last_drawn)
			drew_on_pull = true
		elif slot_order().is_empty() and fists != null:
			# Nothing left to draw (lost, stored or spent): the fists come
			# up and that pull punches, so a life never ends with nothing to
			# fight with (DESIGN.md "Unarmed").
			_draw_weapon(FISTS)
	if guns_locked and switch_to >= 0 and switch_to < weapons.size() and weapons[switch_to] is Gun:
		switch_to = -2
	if cmd.switch_weapon != -1 and (switch_to >= -1 or (switch_to == FISTS and fists != null)) \
			and switch_to < weapons.size() and switch_to != active_weapon_index and _storing == null:
		_draw_weapon(switch_to)
	if guns_locked and get_active_weapon() is Gun and _storing == null:
		_draw_weapon(blade_index())
	_swap_primary_and_heavy()
	materialize_left = maxf(0.0, materialize_left - delta)
	var weapon := get_active_weapon()
	# An attack pressed as the body comes up out of a roll waits for the weapon.
	_roll_press = roll_press_keep if dodging() and cmd.primary_pressed else maxf(0.0, _roll_press - delta)
	if weapon and heal_time_left <= 0.0 and stagger_left <= 0.0 and not weapons_locked and not drew_on_pull \
			and not visor.is_zoomed() and materialize_left <= 0.0 and _storing == null and not dodging() \
			and vault_left <= 0.0:
		# A gun run dry stays in hand (the visor prompts a reload,
		# `Hud.reload_prompt`); only the player switches weapons. A reload press made while the gun
		# could not take it (drawing, healing, staggered) is kept a moment.
		var gun := weapon as Gun
		if gun and _reload_ask > 0.0:
			gun.start_reload()
			_reload_ask = 0.0
		if gun != null and vehicle != null and vehicle.has_method("gun_stopped") and vehicle.call("gun_stopped", self):
			# A mounted gun at the end of its arc.
			weapon.drop_aim()
			if cmd.primary_pressed:
				notice.emit("The gun does not turn that far")
		elif not wings_block(weapon):
			if fire_safe:
				_handle_input_safe(weapon, delta)
			else:
				var pressed := cmd.primary_pressed
				cmd.primary_pressed = pressed or _roll_press > 0.0
				weapon.handle_input(cmd, delta)
				cmd.primary_pressed = pressed
		else:
			weapon.drop_aim()
		_roll_press = 0.0
		# A power weapon with nothing left is thrown away. The authority
		# decides; a client hears it through `power_changed`.
		if gun and gun.is_power() and gun.is_spent() and Combat.authoritative:
			notice.emit("%s spent" % gun.display_name)
			Loadout.set_power(self, "")
	elif weapon:
		weapon.drop_aim()


## The weapon's input with the safety on (`fire_safe`): the attack buttons
## are taken off the command for this call and put back, so aim, block and
## reload still work. A fresh pull of the trigger clicks instead.
func _handle_input_safe(weapon: Weapon, delta: float) -> void:
	_safety_left = maxf(0.0, _safety_left - delta)
	if cmd.primary_pressed and _safety_left <= 0.0:
		_safety_left = 0.35
		safety_click()
	var held := [cmd.primary, cmd.primary_pressed, cmd.tertiary_pressed, cmd.kick_pressed,
			cmd.weapon_ability_pressed]
	cmd.primary = false
	cmd.primary_pressed = false
	cmd.tertiary_pressed = false
	cmd.kick_pressed = false
	cmd.weapon_ability_pressed = false
	weapon.handle_input(cmd, delta)
	cmd.primary = held[0]
	cmd.primary_pressed = held[1]
	cmd.tertiary_pressed = held[2]
	cmd.kick_pressed = held[3]
	cmd.weapon_ability_pressed = held[4]


## The cue for a pull with the safety on: the weapon's dry click, in the
## world, and a short line on the visor. Silent on a headless server.
func safety_click() -> void:
	var gun := get_active_weapon() as Gun
	if gun != null:
		gun._reload_sound("dry_fire")
	notice.emit("Safety on: fire on the range")


## See `primary_in_watch`.
func _swap_primary_and_heavy() -> void:
	var held := get_active_weapon() as Gun
	if held == null:
		return
	if held.is_power():
		primary_in_watch = true
	elif primary_in_watch and not held.is_sidearm:
		primary_in_watch = false
		materialize_time = Loadout.summon_time(held.item_id)
		materialize_left = materialize_time


## Index of the melee weapon worn, or -1.
func blade_index() -> int:
	for i in weapons.size():
		if weapons[i] is MeleeWeapon:
			return i
	return -1


## Takes out the weapon at `index`, or puts the one in hand away with -1.
## The weapon dematerializing back into the pack (the watch's store), or null.
func storing_weapon() -> Weapon:
	return _storing if _storing != null and is_instance_valid(_storing) else null


## Starts weapon `weapon` dematerializing out of the hand over `time`
## seconds (`Loadout.store_weapon`). Once it has, it is taken away and the
## hands are empty.
func begin_store(weapon: Weapon, time: float) -> void:
	_storing = weapon
	dematerialize_time = maxf(time, 0.01)
	dematerialize_left = dematerialize_time


func _tick_store(delta: float) -> void:
	if _storing == null:
		return
	if not is_instance_valid(_storing):
		_storing = null
		dematerialize_left = 0.0
		return
	dematerialize_left = maxf(0.0, dematerialize_left - delta)
	if dematerialize_left > 0.0:
		return
	var index := weapons.find(_storing)
	var was_held := index >= 0 and index == active_weapon_index
	_storing = null
	if index < 0:
		return
	remove_weapon(index)
	if was_held:
		# Put away, not swapped: the hands are empty, and the holster key
		# draws the first weapon still worn.
		var order := slot_order()
		active_weapon_index = -1
		last_drawn = order[0] if not order.is_empty() else 0
		_refresh_weapon_visuals()


func _draw_weapon(index: int) -> void:
	var old := get_active_weapon()
	if old:
		old.on_holster()
		# The holster key draws a weapon again, never the bare hands.
		if active_weapon_index >= 0:
			last_drawn = active_weapon_index
	active_weapon_index = index
	# What was still materializing stays behind with its hand: the weapon
	# drawn instead is ready at once, unless it materializes itself below.
	if get_active_weapon() != old:
		materialize_left = 0.0
	# A heavy weapon drawn out of the watch's chamber materializes first, the
	# same on every machine, since it follows the switch in the command.
	var heavy := get_active_weapon()
	if heavy != null and heavy != old and heavy.item_id != "" and ItemDB.has_tag(heavy.item_id, "power"):
		materialize_time = Loadout.summon_time(heavy.item_id)
		materialize_left = materialize_time
	_refresh_weapon_visuals()


func _simulate_heal(delta: float) -> void:
	if cmd.heal_pressed and heal_time_left <= 0.0 and health.health < health.max_health:
		var item := inventory.first_with_tag("heal")
		if item != "":
			_healing_with = item
			heal_time_left = Boosts.use_time(item, heal_duration)
			use_walk_only = bool(ItemDB.item_stats(item).get("walk_only", false))
			notice.emit("Using %s..." % ItemDB.item_name(item))
	if heal_time_left > 0.0:
		heal_time_left -= delta
		if heal_time_left <= 0.0 and inventory.remove_item(_healing_with):
			var stats := ItemDB.item_stats(_healing_with)
			if ItemDB.has_tag(_healing_with, "heal"):
				health.heal(stats.get("heal", heal_amount))
			# A boost (a warmer, a warming drink, a stim, or a heal with
			# warmth in it) starts only where results are decided; the
			# owner's game is sent it (`NetSession._boosts`).
			var boosted := Combat.authoritative and boosts.take(_healing_with, self)
			notice.emit("Healed" if ItemDB.has_tag(_healing_with, "heal") else
					("%s used" % ItemDB.item_name(_healing_with) if boosted else "Used"))
		if heal_time_left <= 0.0:
			use_walk_only = false


## Starts using a boost out of the pack (the watch's pack list,
## `Raid.use_item`): it takes the item's "use_time", the hands busy and no
## weapon ready, a walk if it says "walk_only", and a hit cuts it off with
## the item kept, as a heal. The item goes and the boost starts when it ends
## (`_simulate_heal`). Authority only; the owner's game is sent the use with
## the boosts (`NetSession._boosts`). Returns "" or why not.
func begin_use(id: String) -> String:
	if is_dead:
		return "not now"
	if not inventory.has_item(id):
		return "That is not in your pack"
	if heal_time_left > 0.0:
		return "Already using something"
	if stagger_left > 0.0:
		return "Not while staggered"
	if vehicle != null:
		return "Not while riding"
	_healing_with = id
	heal_time_left = Boosts.use_time(id, heal_duration)
	use_walk_only = bool(ItemDB.item_stats(id).get("walk_only", false))
	boosts.serial += 1
	notice.emit("Using %s..." % ItemDB.item_name(id))
	return ""


## What is being used now ("" for nothing, or on a machine that only
## follows the use, `NetSession._boosts`).
func using_item() -> String:
	return _healing_with if heal_time_left > 0.0 else ""


## The owner's game follows a use the server started (`NetSession._boosts`):
## the hands and the walk only, never the item or the boost, which the
## server sends when it ends.
func follow_use(left: float, walk_only: bool) -> void:
	if left > 0.0 and heal_time_left <= 0.0:
		_healing_with = ""
	heal_time_left = maxf(left, 0.0)
	use_walk_only = walk_only and left > 0.0


func get_eye_position() -> Vector3:
	return global_position + Vector3(0.0, eye_height - maxf(slide_eye_drop * slide_low, crouch_eye_drop * crouch), 0.0)


func get_aim_dir() -> Vector3:
	if cmd.aim_dir.length_squared() > 0.0001:
		return cmd.aim_dir.normalized()
	return Basis.from_euler(Vector3(cmd.pitch, cmd.yaw, 0.0)) * Vector3.FORWARD


## Weapon indices in key order: primary (1), sidearm (2), melee (3), then any
## special weapon. The number keys and the mouse wheel both use this, so the
## order never depends on how the loadout was equipped. A heavy (power)
## weapon is not in it: it waits in the watch's heavy chamber and is drawn
## only from the watch (Caleb's call, DESIGN.md section 6).
func slot_order() -> Array[int]:
	var order: Array[int] = []
	for rank in 3:
		for i in weapons.size():
			if _slot_rank(weapons[i]) == rank:
				order.append(i)
	return order


## The weapon index on number key `key` (1 to 4), or -1 if that slot is empty.
func weapon_for_key(key: int) -> int:
	var order := slot_order()
	return order[key - 1] if key >= 1 and key <= order.size() else -1


## The next (step 1) or previous (step -1) weapon index in key order, wrapping.
func cycle_weapon_index(step: int) -> int:
	var order := slot_order()
	if order.size() < 2:
		return active_weapon_index
	# Holstered: step from the weapon last drawn.
	var at := order.find(active_weapon_index if get_active_weapon() else last_drawn)
	return order[posmod(maxi(at, 0) + step, order.size())]


static func _slot_rank(w: Weapon) -> int:
	# Power weapons are guns too, but they wait in the watch's chamber.
	if w.item_id != "" and ItemDB.has_tag(w.item_id, "power"):
		return 3
	if w is Gun:
		return 1 if w.is_sidearm else 0
	if w is MeleeWeapon:
		return 2
	return 3


func get_active_weapon() -> Weapon:
	if active_weapon_index >= 0 and active_weapon_index < weapons.size():
		return weapons[active_weapon_index]
	if active_weapon_index == FISTS:
		return fists
	return null


## The melee weapon whose kick is under way, or null: the blade in hand,
## or with anything else in hand the body's own `fists`, which kick for a
## gun (`Gun._kick`). What views and bots read a kick from.
func kicking_weapon() -> MeleeWeapon:
	var held := get_active_weapon() as MeleeWeapon
	if held != null:
		return held if held.is_kicking() else null
	if fists != null and fists.is_kicking():
		return fists
	return null


## True while the bare hands are up (`fists`).
func fists_up() -> bool:
	return active_weapon_index == FISTS and fists != null


func equip_weapon(weapon: Weapon) -> void:
	weapon.actor = self
	weapons.append(weapon)
	_watch_attacks(weapon)
	add_child(weapon)
	weapon.visual = weapon.build_visual()
	if weapon.visual:
		hand.add_child(weapon.visual)
	_refresh_weapon_visuals()
	mark_carry()


## Shots and swings break a cloak (`Artifact.on_attack`).
func _watch_attacks(weapon: Weapon) -> void:
	var gun := weapon as Gun
	if gun:
		gun.fired.connect(func(_from: Vector3, _to: Vector3) -> void: artifact.on_attack())
	var blade := weapon as MeleeWeapon
	if blade:
		blade.swung.connect(func(_kind: String) -> void: artifact.on_attack())


## True while an artifact's Phase Cloak hides this actor.
func is_cloaked() -> bool:
	return artifact.is_cloaked()


## Puts `weapon` where the weapon at `index` was, freeing the old one. Used
## when a power weapon is swapped in or out mid-raid. Weapon indices keep
## their meaning, so switching weapons still picks the same slots.
func replace_weapon(index: int, weapon: Weapon) -> void:
	if index < 0 or index >= weapons.size():
		equip_weapon(weapon)
		return
	var old := weapons[index]
	if index == active_weapon_index:
		old.on_holster()
	if old.visual and is_instance_valid(old.visual):
		old.visual.queue_free()
	old.queue_free()
	weapon.actor = self
	weapons[index] = weapon
	_watch_attacks(weapon)
	add_child(weapon)
	weapon.visual = weapon.build_visual()
	if weapon.visual:
		hand.add_child(weapon.visual)
	_refresh_weapon_visuals()
	mark_carry()


## Takes out the weapon at `index` (the power slot uses this when a power
## weapon is picked up).
func draw_weapon(index: int) -> void:
	if index != active_weapon_index:
		_draw_weapon(index)


## Takes the weapon at `index` away for good (a spent power weapon). The
## active and last-drawn indices are kept pointing at the same weapons; if
## the weapon was in hand, the first weapon is drawn instead.
func remove_weapon(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	var old := weapons[index]
	if index == active_weapon_index:
		old.on_holster()
		active_weapon_index = 0 if weapons.size() > 1 else -1
	elif active_weapon_index > index:
		active_weapon_index -= 1
	if last_drawn == index:
		last_drawn = 0
	elif last_drawn > index:
		last_drawn -= 1
	weapons.remove_at(index)
	if old.visual and is_instance_valid(old.visual):
		old.visual.queue_free()
	old.queue_free()
	_refresh_weapon_visuals()
	mark_carry()


func _refresh_weapon_visuals() -> void:
	for i in weapons.size():
		if weapons[i].visual:
			weapons[i].visual.visible = i == active_weapon_index
	if fists != null and fists.visual != null:
		fists.visual.visible = active_weapon_index == FISTS


func add_impulse(impulse: Vector3) -> void:
	var known := velocity == _moved_vel
	velocity += impulse
	if known:
		# An impulse goes into the body's own momentum (`_own_momentum`).
		_moved_vel = velocity


## Returns the interactable the actor is looking at, or null.
func find_interactable() -> Interactable:
	if not is_inside_tree():
		return null
	var from := get_eye_position()
	var to := from + get_aim_dir() * interact_range
	var query := PhysicsRayQueryParameters3D.create(from, to, LAYER_WORLD | LAYER_INTERACT)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return hit.collider as Interactable


## Shows or removes the airborne sign-out column. The mesh is marked so a
## Phase Cloak leaves it solid (`ActorSkin._update_cloak`).
func set_sign_out_beacon(on: bool) -> void:
	if sign_out_beacon == on:
		return
	sign_out_beacon = on
	var column := get_node_or_null("SignOutBeacon")
	if not on:
		if column != null:
			# Drop it now. queue_free would leave the column up for the rest
			# of the frame, which is long enough to still be "there".
			column.free()
		return
	_beacon_hum = 0.0
	column = Node3D.new()
	column.name = "SignOutBeacon"
	_add_beacon_beam(column, 0.45, 0.28, Color(1.0, 0.55, 0.12, 0.55), Color(1.0, 0.48, 0.08), 2.0)
	_add_beacon_beam(column, 0.08, 0.08, Color(1.0, 0.95, 0.8, 0.9), Color(1.0, 0.92, 0.7), 3.0)
	add_child(column)


func _add_beacon_beam(column: Node3D, bottom: float, top: float, color: Color, emission: Color, energy: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = 80.0
	mesh.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = mat
	var beam := MeshInstance3D.new()
	beam.mesh = mesh
	beam.position.y = 40.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.set_meta("uncloaked", true)
	if column.get_child_count() == 0:
		column.set_meta("beam_mat", mat)
	column.add_child(beam)


## Pulses the column and plays its tone. Headless play is silent.
func _pulse_sign_out_beacon(delta: float) -> void:
	if not sign_out_beacon:
		return
	var column := get_node_or_null("SignOutBeacon") as Node3D
	if column != null and column.has_meta("beam_mat"):
		var mat: StandardMaterial3D = column.get_meta("beam_mat")
		mat.albedo_color.a = 0.4 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.006))
	_beacon_hum -= delta
	if _beacon_hum > 0.0:
		return
	_beacon_hum = 1.6
	var stream := Sfx.get_stream("beacon")
	if stream == null:
		return
	var tone := AudioStreamPlayer3D.new()
	tone.stream = stream
	tone.unit_size = 28.0
	tone.max_distance = 160.0
	tone.volume_db = 2.0
	add_child(tone)
	tone.finished.connect(tone.queue_free)
	tone.play()


## What this body carries, in kg (`CarryLoad`), up to date.
func carry_kg() -> float:
	refresh_carry()
	return _carry_kg


## What it carries changed (gear worn or taken off, the pack), so the load is
## worked out again before it next moves.
func mark_carry() -> void:
	_carry_dirty = true


## Works the load and what it does out again if what is carried changed.
## The flight rig's heat follows too (`FlightRig.load_heat`).
func refresh_carry() -> void:
	if not _carry_dirty:
		return
	_carry_dirty = false
	var kg := carry_sent if carry_sent >= 0.0 else CarryLoad.of_actor(self)
	carry_speed = CarryLoad.speed_mult(kg)
	carry_accel = CarryLoad.accel_mult(kg)
	carry_jump = CarryLoad.jump_mult(kg)
	flight.load_heat = CarryLoad.heat_mult(kg, flight.heavy_lift)
	if _carry_known and kg == _carry_kg:
		return
	_carry_known = true
	_carry_kg = kg
	carry_changed.emit(kg)


## Everything this actor would drop on death.
func get_drop_items() -> Array[String]:
	var out: Array[String] = []
	out.append_array(gear_items)
	out.append_array(inventory.items)
	out.append_array(Ammo.loose_stacks(self))
	return out


func kill(kind: String, source: Node = null) -> void:
	# Nothing keeps an actor alive through this, not even an arena's yield rule.
	health.min_health = 0.0
	var info := DamageInfo.new()
	info.amount = 999999.0
	info.kind = kind
	info.source = source
	health.apply_damage(info)


func _on_health_damaged(info: DamageInfo) -> void:
	_flash()
	# A hit with no place (the cold, a storm) or one a guard took moves
	# nobody. A client only hears of its own hits, with no place: the
	# server's mark comes in the state.
	if Combat.authoritative and not info.blocked and not info.parried and info.position != Vector3.ZERO:
		take_hit_mark(_mark_hit(info))
	if heal_time_left > 0.0:
		heal_time_left = 0.0
		use_walk_only = false
		# A boost being used is cut off the same; its owner is told
		# (`NetSession._boosts`).
		if _healing_with != "" and not ItemDB.has_tag(_healing_with, "heal"):
			boosts.serial += 1
			notice.emit("Interrupted")
		else:
			notice.emit("Heal interrupted")


## A new hit mark (`hit_mark`), on the authority as it lands and on a
## client as the state brings it: a placed hit that leaves no armor slows
## for `hit_slow_time`. The same rule on every machine.
func take_hit_mark(mark: int) -> void:
	var fresh := mark >> 10 != hit_mark >> 10
	hit_mark = mark
	if fresh and hit_zone(mark) != HIT_NONE and health.armor <= 0.0 and not is_dead:
		hit_slow_left = hit_slow_time


## `hit_mark` for `info`: bits 0-4 the way it came from (32 steps round,
## 0 straight ahead, counted toward the right), 5-7 where it landed, 8-9
## how hard (a share of full health: under 10%, 20%, 35%, or more), and
## the count above.
func _mark_hit(info: DamageInfo) -> int:
	var to_local := global_basis.orthonormalized().inverse()
	var at := to_local * (info.position - global_position)
	var source := info.source as Node3D
	var from := to_local * ((source.global_position if source != null and is_instance_valid(source) \
			else info.position) - global_position)
	if info.kind == "melee" and info.direction >= 0:
		# A blow's place is only where its foe stands, at the feet: where on
		# the body it lands is told by the side it is swung from, and it rocks
		# the body away from there. (Every blow doubled the foe over at the
		# stomach.)
		var side := Vector3.UP.cross(Vector3(from.x, 0.0, from.z).normalized())
		if info.direction == MeleeWeapon.Dir.OVERHEAD:
			side = Vector3.ZERO
			at = Vector3.UP * eye_height
		else:
			side *= 1.0 if info.direction == MeleeWeapon.Dir.RIGHT else -1.0
			at = Vector3.UP * eye_height * BLOW_SHARE + side * HIT_SHOULDER_SIDE * 2.0
		from += side * from.length() * BLOW_ASIDE
	var zone := HIT_CHEST
	var share := at.y / maxf(eye_height, 0.5)
	if info.headshot or info.kind == "melee" and info.direction == MeleeWeapon.Dir.OVERHEAD:
		zone = HIT_HEAD
	elif share < HIT_STOMACH_SHARE:
		zone = HIT_STOMACH
	elif share > HIT_SHOULDER_SHARE and absf(at.x) > HIT_SHOULDER_SIDE:
		zone = HIT_LEFT if at.x < 0.0 else HIT_RIGHT
	var way := 0
	if Vector2(from.x, from.z).length_squared() > 0.0001:
		way = posmod(roundi(atan2(from.x, -from.z) / TAU * 32.0), 32)
	var hard := info.amount / maxf(health.max_health, 1.0)
	var strength := 0 if hard < 0.1 else (1 if hard < 0.2 else (2 if hard < 0.35 else 3))
	if info.kind == "melee":
		# A blade lands with the body behind it: it rocks a step harder
		# than a round of the same damage (the reactive melee pass).
		strength = mini(strength + 1, 3)
	return (((hit_mark >> 10) + 1) % 1024 << 10) | strength << 8 | zone << 5 | way


## The parts of `hit_mark`: where, which way (radians, 0 ahead, toward the
## right) and how hard (0 to 3).
static func hit_zone(mark: int) -> int:
	return (mark >> 5) & 7


static func hit_way(mark: int) -> float:
	return float(mark & 31) / 32.0 * TAU


static func hit_strength(mark: int) -> int:
	return (mark >> 8) & 3


## A brief white flash so every hit is visible.
func _flash() -> void:
	if body_mesh == null or DisplayServer.get_name() == "headless":
		return
	if _flash_left <= 0.0:
		_base_material = body_mesh.material_override
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1)
	body_mesh.material_override = mat
	_flash_left = 0.07


func _on_health_died(info: DamageInfo) -> void:
	# The killing hit's mark stays as the body's last (`_on_health_damaged`
	# marked it just now), so every view drops it the way that hit pushed
	# it. A death with no place marks so instead of leaving an older hit.
	if Combat.authoritative and (info.blocked or info.parried or info.position == Vector3.ZERO):
		hit_mark = (((hit_mark >> 10) + 1) % 1024 << 10) | HIT_NONE << 5
	is_dead = true
	set_sign_out_beacon(false)
	if _flash_left > 0.0 and body_mesh:
		body_mesh.material_override = _base_material
	collision_layer = 0
	velocity = Vector3.ZERO
	hand.visible = false
	if body_mesh:
		body_mesh.rotation.x = -PI / 2.0
		body_mesh.position.y = 0.4
	died.emit(self, info)


## Tells everyone near that this actor's attack lands in `seconds`, and
## what answers it, by eye and by ear: `TELL_LIGHT` (parry it now),
## `TELL_HEAVY` (parry it later) or `TELL_UNBLOCKABLE` (no guard stops it:
## move). Any attack may call it (`MeleeWeapon` does for a light's tell,
## every heavy, the kick and the hook). Each kind has its own voice and its
## own shape on the attacker's weapon or foot (`StrikeTell`, hung by the
## `ActorSkin`). View only: no-ops headless.
func telegraph(seconds: float, kind := TELL_HEAVY) -> void:
	telegraphed.emit(seconds, kind)
	if not is_inside_tree():
		return
	var voice: Array = TELL_VOICES[kind]
	var fit := clampf(float(voice[2]) / maxf(seconds, 0.05), 0.6, 1.8) if float(voice[2]) > 0.0 else 1.0
	Sfx.play(voice[0], hand.global_position, voice[1], 30.0, Sfx.UNIT_SIZE, fit)
