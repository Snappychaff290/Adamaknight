# adamantium

2D pixel-art PvP action platformer built around projectile mechanics: shooting, grabbing and
throwing projectiles back, and dodge-rolling to spin a back-mounted shield into shots, which
reflects them to their shooter. Local 2-player for now; the code is structured so rollback netcode can be added later.

## Engine & language
- Godot **4.7** (4.x only), GDScript 2.0.
- **Always use typed GDScript**: static types on every var, param, return, and loop variable
  (`for p: Player in players`). `debug/gdscript/warnings/untyped_declaration` is set to
  **Error**, so untyped code does not compile.
- Never use Godot 3 APIs (`KinematicBody2D`, `yield`, `export var`, `onready var`,
  `instance()`, `PoolStringArray`, etc.). Use `CharacterBody2D`, `await`, `@export`, `@onready`,
  `instantiate()`, `Image.create_empty()`.

## Architecture rules
- **Code-first.** Prefer building and wiring nodes in scripts over editor-only setup. Keep
  scenes tiny (most `.tscn` files are a single root node plus a script).
- **Tunables** live in `@export` vars with a `##` doc comment, or in `.tres` resources
  (`player/default_player_tuning.tres` → `PlayerTuning`).
- **Fixed 60 Hz simulation.** All gameplay logic runs from `GameWorld.step(inputs)`, which
  `GameWorld._physics_process` calls once per tick. Durations are in ticks; speeds are px/s
  integrated with `Tick.DT`. Players and projectiles have no `_physics_process` of their own.
- **Simulation and visuals are separate.** `GameWorld` emits signals (`projectile_fired`,
  `projectile_blocked`, `player_hit`, ...). Visual-only listeners (`FxDirector`, `Hud`,
  `_process` in Player/Projectile) may read state but must never write it. Tweens, timers,
  particles, screen shake and audio never affect gameplay. Hitstop changes gameplay timing, so
  it is simulation state (`GameWorld.hitstop_ticks`), not an FX.
- **Players never read `Input`.** `InputSampler` (the only gameplay code touching `Input`)
  builds one `PlayerInput` per player per tick, and the player only sees that. InputMap
  actions belong to input **devices** (`InputActions`: keyboard+mouse, keyboard arrows,
  gamepads 1-4, actions named `d<device>_<action>`). `GameWorld.set_device()` maps each
  human player to a device; AI players use `set_bot()`. Player colors and P-numbers follow
  their setup slot (`Palette.set_player_slots`). This is what
  enables local multiplayer, AI, replays and rollback.
- **No `RigidBody2D`** for players or projectiles. Players are `CharacterBody2D`s with custom
  velocity code. Projectiles are plain `Node2D`s moved by `ProjectileManager`, which sweeps
  them against walls (ray queries on the `world` layer) and against hitboxes (math in
  `core/collide.gd`).
- **Only seeded RNG in gameplay** (`GameWorld.rng`, seeded from `rng_seed`). The global
  `randf()`/`randi()` are only allowed in visual-only code.
- **Rollback readiness:** all simulation state lives in the fields marked "Simulation state"
  in `Player`, `Projectile`, `ProjectileManager` and `GameWorld`. Snapshot/restore would save
  exactly those. Refer to things by id (`player_id`, projectile `id`), not by node reference.
  Keep new state in those places and keep `step()` a function of state + inputs only.

## Scale
Players are 20x32 art pixels (`Player.BODY_SIZE`; hurtbox 12x24, collision 14x32) on a
640x360 screen. A full held jump peaks at about 2.7x player height (~86 px). Level platforms
should sit at most ~80 px above what they're reached from (higher needs wall jumps, kicks
or recoil). Reach values (grab, punch, kick, shield, hand/muzzle) are sized for this body.

## Art
- Player animations are hand-drawn in Pixelorama: one folder per animation under
  `assets/sprites/player/` with one PNG per frame (20x32, facing right), played in file-name
  order (`Player.load_frames`). One Pixelorama project with a tag per animation, exported
  with a folder per tag. Used so far (`Player.ANIM_FPS`, `_update_animation`): `idle`,
  `run` (speed follows running speed, reversed when running backward), `air` (airborne and
  not rolling), `short` (crouch / slide; drawn 3 px shorter at the feet and 1 px at the
  top, `Player.ANIM_FEET_LIFT` / `ANIM_HEAD_DROP`), `dive` (start of a
  ground roll, `roll_dive_ticks`; frames and a 90-degree forward tip are eased, fast then
  slow, and the first 2 frames are stretched slightly upward) and `roll` (squashed ~15% vertically in screen space via
  `ROLL_SQUASH` on a feet-pivot parent of the sprite; spun by
  code). Without `idle/` the code-drawn placeholder is used.
- **Armor colors:** pixels drawn as `#00ffX0` (X = hex 1..f) are replaced by shades of
  the player's chosen color, baked into copies of the frames on the CPU
  (`Player.tinted`, cached per frame + color; `Player.armor_shade`): `#00ff10` lightest,
  `#00ff80` the chosen color itself, `#00fff0` darkest (`ARMOR_LIGHT` / `ARMOR_DARK` set
  the range). `#00ff00` is NOT armor: it's the joint marker. Match setup shows a live
  idle preview of each slot's knight in its color (`ui/knight_preview.gd`).
- **Level art / materials** (`levels/tile_art.gd`, `LevelGeometry`): every solid has a
  MATERIAL (`LevelGeometry.materials` per solid, else automatic: solids starting at the
  ceiling and tall narrow pillars = stone, the rest = grass). Each solid is baked once into
  a texture: `grass` = a 64x12 turf strip on top (`assets/sprites/tiles/grass/`, file order:
  top, top-right end, top-left end; any size, transparent below the blades) over dirt;
  `stone` = the stone tile
  (`tiles/stone/`) repeated with random flips, then carved into beveled masonry blocks;
  `dirt` = a seamless 128x64 soil tile (`tiles/dirt/`), darker with depth. Masonry and dirt use LEVEL coordinates so touching solids line
  up; only edges facing open air get a rim. Without tile art the old placeholder blocks
  are drawn. `levels/foliage.gd` adds swaying grass / flowers / roots to grass solids
  (z -1, behind players).
  `LevelGeometry.material_at(pos)` drives surface effects: slide sparks only on
  `SlideSparks.SPARK_MATERIALS` (stone, metal); other ground kicks up dust.
- **Backdrops** (`levels/backdrop.gd`, visual only, z -10): `LevelDef.theme` picks a
  `levels/level_theme.gd` look: `keep`, `hall` (the hub), `cellar` (back wall with windows),
  `sunset`, `night` (open air, ruined pillars). It sets the palettes AND the ambient light
  (`CanvasModulate`; `ambient_brightness` in arena/hub scales it). The pixel art is baked
  from code by `levels/backdrop_art.gd` with native Image blits (avoid per-pixel loops over
  a whole level). Sky layers are unshaded and scroll with parallax; walls are lit. Big
  surfaces are split with `Backdrop.add_chunks` because Godot limits the lights per canvas
  item. Shaders: `fx/sway.gdshader`, `fx/fog.gdshader`, `fx/vignette.gdshader`. Torches:
  `levels/torch.gd`. Keep backdrops darker and duller than players and platforms.
- **Door art** (`assets/sprites/doors/<name>/`, first PNG used for every door): `#00ff00`
  pixels are the doorway, cut out and replaced by a spinning pixel spiral in the door's
  color (`fx/portal.gdshader`, unshaded). Drawn by `levels/hub_decor.gd`; the boarded-up door
  gets planks over it. Lever and wardrobe are still drawn in code.
- **Shield sprites:** `assets/sprites/player/shield/inside/` and `outside/` (one PNG
  each, armor colors apply; the `shield` folder isn't an animation). Normally the INSIDE
  view is drawn behind the body, nudged toward the back (`Player.SHIELD_BACK_OFFSET`); both views are stretched
  vertically by `SHIELD_STRETCH`.
  During a roll the OUTSIDE face is drawn over the back (`SHIELD_FRONT_OFFSET`, a bit
  inside the collision's `SHIELD_OFFSET`),
  squished horizontally (`SHIELD_FRONT_SQUISH`), spinning with the body and brightened
  while it's blocking (`_update_shield_sprites`). The drawn shield is ~15x15; the blocking
  box is still `SHIELD_SIZE` (5x26 + padding), generous on purpose.
- **Gun sprites:** `assets/sprites/guns/<name>/` (first PNG; `Weapons.GUN_SPRITES` by
  weapon id: pellet = PELLET, revolver = LASER, beam = BEAM, plasma = ORB), drawn pointing
  right with the grip at the bottom-left pixel. `Weapons.draw_gun` rotates the sprite about
  the grip toward the aim (mirrored vertically when aiming left so the grip stays below);
  `visual_length` (grip to the art's right edge) places the muzzle glow, pickups and
  thrown guns, and `visual_muzzle` is the barrel's end (charge glow). A gun without a sprite folder falls back to the code-drawn shape.
- **Grenade sprites:** `assets/sprites/grenades/frag/` and `stick/` (`Throwables.SPRITES`;
  frag upright, stick head to the right). `Throwables.PIVOTS` / `LAMPS` are the art's center
  and blinking fuse pixel: update them if the art changes size. `Throwables.draw` sets the
  canvas transform itself, so pass it `scale`.
- **Helmets:** body frames have no head; each helmet is its own folder,
  `assets/sprites/player/helmets/<name>/` holding one PNG (first PNG in the folder is
  used; the `helmets` folder is not an animation). `Player.helmet_names()` lists them
  (`DEFAULT_HELMET` = `mando` first). Picked per slot in match setup (HELM button,
  `GameSession.slot_helmets` -> `Palette.player_helmet`), shown in the preview. No joint
  pixel: its top-left sits at `Player.HELMET_OFFSET` in body-frame pixels (top of helmet =
  top of the frame), mirrored with the body, armor-tinted, drawn under the arm.
  It tilts with the aim up to `HELMET_MAX_TILT_DEGREES` (30) up or down, pivoting at the
  helmet's bottom center (`_update_helmet`).
- **Arm:** `assets/sprites/arm/arm.png` is a separate sprite drawn pointing DOWN. A
  `#00ff00` pixel marks the shoulder joint in the arm and in each body frame; on load
  (`_padded`) it is recorded (`Player.joint_of`) and recolored `#56515d`. The arm is pinned
  joint-to-joint, flipped with the body and rotated toward `aim` (`_update_arm`). The arm is
  three region sprites (shoulder part, one stretch row, fist = last `ARM_FIST_ROWS` rows): a
  punch stretches that row so the fist shoots out to about `punch_reach`. Body
  frames without a joint pixel hide the arm (only `idle` has joints so far).
- Hand-drawn art is shown as drawn (not tinted, no outline). Each player is identified by
  their armor color (the `#00ffX0` pixels, below) plus the P-tag. The color is picked per
  slot in match setup (COLOR button, `Palette.COLOR_CHOICES`, stored in
  `GameSession.slot_colors`); it also colors the HUD, P-tag and effects. Frames are padded
  by 1 px on load (`_padded`); the shader's `outline_color` is unused (alpha 0).

## Mechanics (current)
- Momentum-based run and jump (coyote time, jump buffer, variable height). **No dash**: speed
  and height come from tools. The main one is gun recoil.
- **Weapons** (`weapons/`): each type is a `WeaponDef` resource (`weapons/*.tres`), referred
  to by integer id (`Weapons.PELLET/LASER/BEAM`). Every shot can be reflected by a roll shield.
  - **Pellet gun:** semi-auto (one shot per press, `cooldown_ticks` 12), 10-round clips,
    small catchable pellets with slight gravity, low recoil.
    Pellets don't glow (`glow = false`: no light, no halo, lit only by the scene).
  - **Laser gun:** every shot must be charged (hold, release when full). Not catchable.
    Rolling doesn't cancel a charge; a full charge released during roll recovery fires as
    soon as the player can act.
  - **Orb gun:** slow heavy ENERGY orb: big, not catchable or punchable, huge knockback,
    3 shots/clip. A roll shield sends it straight back to the shooter.
  - **Beam gun:** one beam per clip, then a reload. The beam is **hitscan**
    (`ProjectileManager.fire_beam`): it hits everything along its whole path the instant it
    fires and stops at walls. An active roll shield stops it and throws it back out as a
    **sweep** (`ProjectileManager.sweeps`): a ray perpendicular to the shield
    (`Player.shield_normal()`) fired every tick for `beam_sweep_ticks` or until the roll
    ends, turning with the roll, doing `beam_sweep_damage_mult` of the damage once per victim. There is no
    projectile, only a `beam_fired` signal that `BeamFlash` draws. Big recoil.
- **Bullet classes** (`WeaponDef.shot_class`) decide how a shot is reflected:
  - **PHYSICAL** (pellets): a roll shield sends it back toward whoever fired it (like
    energy, plus the deflector's velocity). It can also be **punched** back along the punch
    (`ProjectileManager.punch_reflect`). It inherits the shooter's velocity when fired
    (`inherit_velocity`) and the deflector's velocity on every reflect or punch
    (`deflector_inherit_velocity`). Only the component **along the shot's direction** is
    inherited (`inherited_speed`), so it changes the speed and never the path. Damage scales
    with speed / normal firing speed (`damage_of`, clamped by `physical_damage_*_mult`).
  - **ENERGY** (laser): a shield sends it straight back toward whoever fired it (no
    velocity inheritance).
  - **BEAM** (beam gun): hitscan; a shield throws it back out as a sweep.
- **Inventory & ammo:** one gun at a time (`Player.MAX_WEAPONS` = 1). Pickups: grenades
  are automatic (up to 3); a gun is automatic with empty hands; holding a gun, press
  **INTERACT** (`PlayerInput.INTERACT`: E / arrows N / d-pad up or down) on a gun to SWAP:
  yours drops there as a loose pickup keeping its ammo (`PickupManager._swap`;
  `Player.interact_pressed` is set in simulate and read the same tick). A "SWAP" hint
  shows over guns you can swap for. The d-pad no longer moves up/down (it's interact). Stored in parallel arrays
  (`weapon_ids`, `weapon_ammo`, `weapon_clips`). A gun has `clips` clips of `clip_size`
  rounds and reloads automatically (`reload_ticks`). When all are spent it is empty. Players
  (re)spawn with `GameWorld.start_weapons` and `start_throwables`. `PickupManager` spawns
  random guns and grenades at fixed points (item id `Weapons.COUNT + n` = throwable n).
- **Equip (fists / gun / throwables):** `Player.equipped` (`Equip.FISTS/GUN/THROWABLE`)
  decides what the shoot button does: punch, fire the gun, or throw a grenade. Buttons
  (`PlayerInput.EQUIP_*`): keyboard+mouse 1 / 2 / 3, arrows keyboard 8 / 9 / 0, gamepad
  X / Y / B. Equipping something you don't carry is ignored. Pressing equip-grenades again while
  grenades are out cycles the grenade TYPE (`Player._cycle_throwable`: the next different
  type moves to the front of `throwables`). Whenever the equipped slot or grenade type
  changes, a small faded inventory row pops up above the head for
  `INVENTORY_SHOW_SECONDS` (`_draw_inventory`, visual only): melee up-left (fists), gun in
  the middle, grenades up-right (an icon + count per type, next type first;
  `Player.throwable_counts()`, also used by the HUD line "FRAG 2 STICK 1"); the equipped one is brighter with a
  bracket under it. Picking up a gun with fists
  out equips it; losing the gun falls back to fists; throwing the last grenade falls back
  to the gun, else fists (`_validate_equip`). `current_weapon()` is the gun IN HAND (null
  when holstered); `has_gun()` = carried at all. A holstered gun doesn't reload, can still
  be thrown (R2 / F), and isn't knocked away by explosions.
- **Throwables (grenades)** (`weapons/throwables.gd`, ids `Throwables.FRAG/STICK`): a
  player carries up to `Player.MAX_THROWABLES` (3, any mix, `Player.throwables`, thrown
  first to last). A thrown grenade is a `Projectile` of `Kind.GRENADE`
  (`ProjectileManager.spawn_grenade`, `_tick_grenade`): throw velocity = aim x
  `grenade_throw_speed` (tiny: practically a drop; holding shoot winds it up over
  `throwable_charge_ticks` toward `grenade_charged_throw_speed`, a little further, released
  to throw) + the thrower's velocity, or aim x
  `grenade_roll_throw_speed` when thrown during a dodge roll (roll to throw far); it arcs, bounces off surfaces
  (`grenade_bounce_*`) and comes to rest on floors (`resting`). The fuse
  (`fuse_left`, 2.5 s = 150 ticks, `Throwables.FUSE_TICKS`) starts at the throw and keeps
  running while caught. **Frag:** explodes only when the fuse runs out. It hits players'
  bodies (`_body_rect`, the movement box) and bounces off them (`_grenade_bump`: a
  soft thud, `grenade_body_restitution` / `_friction` / `_carry`), pushing them by `grenade_body_push_mult` of the impact; a
  resting one gets kicked along by whoever walks into it; your own bounces off you after
  `grenade_owner_bump_delay_ticks`. **Stick:** also explodes on touching any player but its owner (even lying on the
  floor). The blast (`grenade_explosion_*`) hits everyone in range INCLUDING the owner and
  disarms. Grenades can be caught and thrown back (grab), batted back at the thrower by a
  roll shield (`_grenade_bat`) and punched away (anyone's; the batter/puncher becomes the
  owner). They never trigger proximity slow motion.
- **Throwing a gun** (full or empty): throw velocity = aim x `weapon_throw_speed` + the
  thrower's own velocity. During a dodge roll the throw speed is halved in the first half
  and doubled in the second half. It arcs and explodes on any player or roll shield it touches.
  On walls/floors/ceilings it only explodes on a direct hit (within
  `weapon_explode_max_angle_degrees` of head-on). A glancing hit bounces it off
  (`weapon_bounce_restitution` / `weapon_bounce_friction`, counted in `Projectile.bounces`).
  It explodes anyway after `weapon_max_bounces` bounces or when a bounce leaves it slower
  than `weapon_bounce_min_speed`. It can't be reflected or caught. The explosion hits everyone but
  the thrower in `explosion_radius`, rolling or not, and **disarms** them: their gun flies
  off as a loose pickup that keeps its ammo (`PickupManager.disarm`, `loose`). Thrown guns trigger slow motion at
  `weapon_slowmo_factor` (half) strength.
- **Air kick:** pressing jump in the air (with no ground/wall jump available) does one mini
  kick per airtime (`air_kicks`): it adds `air_kick_boost` along the body's own up
  direction (`Player.body_angle()`, so mid-roll it can push forward or sideways; upright
  it's a boost while rising / brake while falling) and a circular kick hitbox at the feet
  (`kick_center()`, `air_kick_radius`) for `air_kick_active_ticks` that damages each player once. It is refilled on landing, wall sliding and wall jumping, and by
  landing the kick on another player (so hits can be chained in the air). It is
  skipped when the floor is close enough below that the
  buffered press will become a ground jump.
- **Punch:** with fists equipped the shoot button punches along the aim
  (`GameWorld.punch`): it damages players in reach (shields don't block fists), pushes the
  puncher off any surface it strikes (`punch_surface_boost`; punch the ground to pop up), or
  gives a slight lunge (`punch_lunge`) when it hits no surface.
- **Recoil:** each shot adds the weapon's `recoil` opposite to the shot (shoot down to fly
  up). Sideways recoil is reduced the faster the player already moves sideways
  (`recoil_lateral_halving_speed`); vertical recoil is never reduced. Shooting works mid-roll.
- **Reflect chain:** each shield reflect multiplies speed (`shield_reflect_speed_mult`) and
  damage (`deflect_damage_mult`), and the bullet shows the chain count ("x2", "x3", ...).
- **Jump**: holding jump lowers gravity for the first `jump_hold_ticks` of the rise (higher
  jump). Releasing early cuts the jump short.
- **Dodge roll**: doesn't move the player by itself. On the ground it adds a small forward
  boost (`roll_ground_boost`); in the air the body just spins. Normal movement and jumping
  still work during it. **Roll, grab and gun throw are independent** (`Player.roll_phase`
  is separate from the hand `action`): none of them blocks or cancels another, and the gun
  can be thrown at any time. A ground roll opens with a dive that tips the body forward by
  `roll_dive_turn_degrees` (eased by `roll_dive_ease_power`); the spin continues from
  there. A rolling body on the ground sits `roll_drop_px` lower (`Player.roll_drop()`,
  eased in at the end of the dive and out at the end of the roll); the sprite, the shield
  collision and the beam sweep all use it. The body rotates in 45-degree steps (`Player.roll_angle()`), and the
  back shield rotates with it. The shield only works during the roll, and only the shield
  piece blocks: a projectile touching it is reflected toward whoever fired it and the roller
  becomes its owner. A projectile touching the body still hits. There are no i-frames, so
  the roll has to be timed so the shield turns into the shot. The sprite and the collision
  share `roll_angle()`, so what's drawn is exactly what blocks. Holding roll in mid-air keeps
  flipping loop after loop (`roll_hold_chain`). Air rolls are unlimited (`air_rolls` = -1): roll,
  stop and roll again without landing. Rolling never changes gravity.
- **Grab**: an instantaneous single-tick catch check (`grab_active_ticks` = 1) with no whiff
  lockout. A projectile in range becomes HELD at the hand. Releasing grab or pressing shoot
  throws it with new ownership, with no cooldown: you can roll or shoot the same tick.
  Otherwise it is auto-thrown toward the aim at `grab_max_hold_ticks`. Time slows while
  holding. Grabbing never slows movement. Grab works mid-roll and you can roll while
  holding a catch.
- **Aim assist** (slight): aim bends toward an opponent it points within a few degrees of
  (`aim_assist_*` in PlayerTuning). It runs in the simulation, so it is deterministic.
- **Slow motion** (computed in the sim: `GameWorld._update_time_scale`; `fx/slow_motion.gd` is visuals): the closer any projectile is to a player it can hit
  (whatever its direction), the slower time runs, down to nearly a standstill (`slow_min_scale`)
  inside `full_slow_radius`. Each projectile only has a chance to slow time, rolled once
  at spawn with the seeded RNG: its damage / 100 (50 damage = 50%, 100+ = always; thrown
  guns use their explosion damage; `ProjectileManager.slowmo_chance`). Grenades and
  beams never trigger it. A grab attempt never triggers it. A successful catch slows time to
  `slow_catch_scale` while the player holds the shot (aim window). At `grab_max_hold_ticks` the
  shot is auto-thrown toward the aim and time returns to normal. A safety valve (`slow_max_heavy_seconds`) stops a hovering projectile
  from stalling the game. It sets `GameWorld.time_scale`, which only paces how often `step()`
  runs in real time, so the sim stays deterministic. **Do not use `Engine.time_scale` for
  gameplay slow-mo:** Godot keeps running 60 physics ticks per second and only scales
  `delta`, which a fixed-step sim ignores (and `move_and_slide` would be double-scaled).
- **Wall slide / wall jump:** holding into a wall while airborne and falling caps the
  fall at `wall_slide_max_speed`. Jumping while on (or within `wall_coyote_ticks` of) a wall
  launches at 45 degrees up and away at `wall_jump_speed`, and input can't push for
  `wall_jump_lock_ticks`. Wall jumping within `wall_bounce_window_ticks` of hitting a wall is a
  perfect bounce. It launches (still at 45 degrees) with the full speed the player hit the
  wall with, if that's more than `wall_jump_speed`, and shows a shockwave.
- **Crouch / slide:** holding down on the ground crouches at any speed, including standing
  still (`Player.sliding`). Input stops pushing and friction drops to `slide_friction`, so
  if you're moving it's a slide that keeps almost all momentum. It ends when down is
  released or you leave the ground. Visually (only): crouching and sliding use the
  `short` animation (torso leans over; its art is shorter, so `ANIM_FEET_LIFT` /
  `ANIM_HEAD_DROP` shift the sprite down and the helmet lower). Crouching still (|vx| <
  `SLIDE_POSE_SPEED`) is the lowest profile: `crouch_still_hurtbox_size` (sim) and the
  sprite compressed a bit more (`CROUCH_STILL_SQUASH`). A fast slide (|vx| >=
  `Player.SLIDE_POSE_SPEED`) also sits the knight IN the shield: its outside face lies
  flat under them, drawn over the legs (`SLIDE_SHIELD_POS`, `SLIDE_SHIELD_SCALE`).
  Sliding faster than full sprint
  speed (`max_run_speed x (1 + run_speed_bonus)`) throws sparks off the shield with a
  flickering light (`fx/slide_sparks.gd`, visual only; more/hotter the faster); slower
  slides only kick up dust. `SlideSparks.surface_sparks()` is the hook for per-material sparks later; if
  sparks ever ignite flammable things, that logic must move into the simulation.  Rolling during a slide rolls along it and adds `roll_ground_boost`.
- **Run build-up:** running one way on the ground raises the top run speed by up to
  `run_speed_bonus` over `run_build_ticks` (reset by stopping, reversing or being blocked;
  held in the air). The sprite leans into the direction of travel (`run_max_lean_degrees`).
- **Momentum physics:** horizontal velocity only changes through forces. Player input
  pushes up to `max_run_speed` (or brakes against the motion) but never clamps faster
  motion down. Ground friction (`ground_friction`, constant) bleeds off the rest. There is
  **no air drag**: airborne momentum is kept. Don't add speed caps, air drag or
  snap-back-to-run-speed logic.
- **Roll vs slow-mo:** the roll only partly slows down (`roll_slowmo_resistance`, 0.5 means
  halfway: roll speed = lerp(time_scale, 1, 0.5)). Roll progress is a float in roll ticks
  that can advance more than one per sim tick, and the shield collision sweeps every
  45-degree step passed during the tick. Because of this, `GameWorld.time_scale` affects simulation
  results, which is why it's computed in the sim (`_update_time_scale`).
- **Game feel (all visual/audio only, in `fx/`):** `FxDirector` reacts to world signals with
  hit flash (full white ~2 frames), squash & stretch (`Player.visual_squash`), gun kick,
  oversized muzzle flash, bullet trails, `RingPop` impact pops, directional camera kicks and
  zoom punch (`ShakeCamera`), dust on jump/land/turn/roll, `Debris` (scorch marks, shell
  casings) and placeholder synthesized sounds (`Sfx`; replace with real audio later).
- **F3 debug overlay** (`DebugOverlay`): FPS, frame/physics ms, frame spikes, draw calls,
  node/particle counts, time scale and hitstop (with a FREEZE tag). Use it to tell real
  lag from intentional freezes.
- **Ordinary-hit freezes are rate-limited** (`GameWorld.minor_hitstop_cooldown_ticks`), and
  light hits (pellets) freeze only 1 tick, so rapid fire doesn't stutter.
- **Particle materials are cached** in `Sparks` (shared by spread/speed; direction from node
  rotation, color from modulate), so bursts don't trigger shader compiles mid-fight.
- **Hitstop tiers:** normal hit `hit_hitstop_ticks` (3), kill `kill_hitstop_ticks` (10),
  shield reflect `shield_hitstop_ticks` (2). Hitstop always runs in real time; slow motion
  never stretches it.
- **Match flow:** `begin_countdown()` gives a "3, 2, 1, GO" (`countdown_ticks`, players
  can't act), shown by `ui/countdown_slam.gd`: huge pixel-font numbers that drop in from 3x,
  slam with a squash-wobble, white flash, shake, impact streaks and a camera jolt. First to `kills_to_win` wins (`match_won`). The winning blow gets 20% speed
  (`GameWorld.killcam_*`), then after `results_delay_ticks` the world freezes and
  `match_finished` opens `ResultsScreen` (kills, deaths, damage, best reflect chain;
  Rematch / Change level / Main menu). Stats live in `GameWorld.stat_*` and never affect
  gameplay.
- **Game speed:** the game runs at `GameWorld.normal_time_scale` (0.8) by default. All slow
  motion, the roll's slow-mo resistance and sound pitch are relative to it.
- **HUD extras:** damage numbers (`DamageNumber`), a kill feed, and a P1-P4 marker above
  every player.
- **Reflect-chain payoff:** after `chain_payoff_reflects` (3) reflects a shot is "hot" (gold
  rings). Its hit gets `chain_hit_hitstop_ticks` and a big impact (`chain_hit`).
- **Stagger:** being hit by your own shot after it was reflected (or your own reflected
  beam) gives `stagger_hitstun_mult` x hitstun (`player_staggered`, dizzy stars).
- **Controller jump-aim window:** for `jump_stick_aim_ticks` after a jump, the gamepad left
  stick (`PlayerInput.pad_move`, raw stick from the player's pad) aims instead of moving
  and doesn't change velocity. This is because A (jump) and the right stick (aim) share the
  right thumb. Keyboard movement is unaffected.
- **Fairness:** the damage hurtbox (`hurtbox_size` 6x12, `crouch_hurtbox_size` 6x7 at the
  feet while crouching/sliding) is smaller than the 10x16 sprite. Helpful hitboxes (grab
  radius, shield padding) are generous. Roll, grab and shoot presses are buffered for
  `action_buffer_ticks`. After a hit, the player is invulnerable for `hit_invuln_ticks` and
  flickers. Aim assist is stronger for stick aim (`PlayerInput.aim_is_stick`) than for mouse.
- **Platforming forgiveness (sim, in `Player`):** coyote time, jump buffer, variable jump
  height, corner correction (`corner_correction_px`), ledge forgiveness
  (`ledge_forgiveness_px`), step up (`step_up_px`: running into a step up to 8 px tall
  lifts you onto it with no speed loss, `Player._step_up`), extra gravity at the jump apex (`jump_apex_gravity_mult`).
- **Render interpolation:** Players and projectiles keep their visuals under a `_visual`
  child that is offset each frame between `render_prev` (the previous tick's position) and
  the current position, using `GameWorld.render_alpha()`. After teleporting something, set
  its `render_prev` to the new position so it doesn't smear.
- Hits cause damage, knockback, hitstun and a global hitstop (`hit_hitstop_ticks`). Death
  awards a point and the player respawns after `respawn_ticks`.

## Online play
- Main menu > ONLINE (`ui/online_page.gd`). A player hosts a lobby, others join by its id.
  **Steam**: `SteamTransport` (GodotSteam add-on in `addons/godotsteam`, reached via
  `Engine.get_singleton("Steam")`; Valve's test app id 480 until the game has its own;
  numeric lobby id; Steam relays, no port forwarding; everyone needs Steam running).
  **LAN / IP**: `EnetTransport` (port 24567; join "ip" or "ip:port"; 127.0.0.1 runs two
  copies on one PC). Both implement `NetTransport` (`net/`).
- **Steam-installed Godot conflict:** the Steam build of Godot ships an OLDER
  `steam_api64.dll` next to its exe, which Windows loads before the add-on's, so GodotSteam
  fails with "Error 127: The specified procedure could not be found". Fix: copy
  `addons/godotsteam/win64/steam_api64.dll` over the one in the Godot install folder (keep a
  backup), or use the standalone Godot from godotengine.org. Exported games are unaffected.
- **Online rosters are per PLAYER:** each machine brings its whole party (entries
  `{peer, local, ...}`; `Net._party_payload`, "hello"/"party" messages, `update_party()` on
  any party/look change), and the host can ADD / REMOVE AI (`{ai: true, local: -1}`, owned
  by the host). In a match a machine OWNS its players (`Net._owned`): it samples each human
  on their device (`local_device_of`) and, on the host, runs a `BotController` per AI and
  sends the AI's input like a player's (so rollback stays deterministic). Messages go to
  each other machine once (`_remote_peers`).
- Autoload `Net` (`autoload/net.gd`): lobby roster (host first), host's match settings
  ("start" message: seed, level, mode, goal, items), and **rollback netcode**:
  - Each machine paces the world like offline play and samples only its own player (P1's
    device). Its input applies after `INPUT_DELAY` (2) frames and is sent to everyone
    (clients -> host, host relays to the other clients).
  - Missing remote inputs are predicted (last input, presses not repeated). When a real
    input differs from what was used, the world is restored to the snapshot before that
    frame (`GameWorld.save_state()` / `load_state()`) and re-simulated with
    `set_block_signals(true)` (so effects/sounds don't repeat).
  - Never more than `MAX_ROLLBACK` frames past the confirmed inputs; a machine that's
    ahead pauses a frame now and then (time sync, uses ping).
  - Every `CHECKSUM_EVERY` frames each machine hashes a fully confirmed snapshot; the host
    compares; a mismatch shows DESYNC. HUD shows PING and ROLLBACK frames.
  - While `GameWorld.net` is set, `GameWorld._physics_process` calls `Net.drive()`.
- **Rollback rules for simulation code:** every piece of sim state must be in a
  save/load: `Player.SAVED_FIELDS`, `Projectile.SAVED_FIELDS`, `ProjectileManager` /
  `PickupManager` / `TurretManager.save_state()`, `GameWorld.save_state()` (tick, hitstop,
  rng state, time scale + slow-mo state, scores, lives, kill stats, carried presses). **Add
  new sim fields there.** The sim must not depend on signal handlers (they're blocked
  during re-simulation) or on hidden engine state: players cache their floor/wall contacts
  (`_floor`, `_wall`, `_wall_normal`) and use no floor snapping.
- Slow motion (`time_scale`) is simulation state now (`GameWorld._update_time_scale`,
  "Slow motion" exports); `SlowMotion` only mirrors it for visuals. Steam messages are sent
  reliable + no-Nagle.
- **Lobby screen:** a card per player (live `KnightPreview` in their color + helmet, ready
  tag). YOUR KNIGHT: COLOR / HELM change P1's look and send it to everyone
  (`Net.update_look`, "look" message). READY UP toggles `roster[i]["ready"]`
  (`Net.set_ready`, "ready" message); the host's START (2+ players, `Net.can_start`) starts the
  20 s launch countdown; everyone being ready skips the rest of it. Returning to the lobby after a match clears ready; a rematch
  doesn't need it.
- Online: the pause menu doesn't pause; only the host can restart / rematch / go back to
  the lobby; anyone leaving ends the match (back to the ONLINE page with a message).
- Keep the simulation deterministic for this to work: seeded RNG only, no real-time
  values in `step()`, same results on every machine.

## Folder layout
```
res://
  autoload/      singletons: InputSetup (registers InputMap actions in code), GameSession
                 (menu choices + switching between menu and match scenes)
  core/          GameWorld (simulation), PlayerInput, InputSampler, InputActions, Tick, Layers, Collide, Palette
  player/        Player, PlayerTuning (+ default_player_tuning.tres)
  projectiles/   Projectile, ProjectileManager
  levels/        arena.tscn/arena.gd (the match scene), LevelDef, LevelLibrary (all levels,
                 defined in code), LevelGeometry
  fx/            FxDirector, ShakeCamera, SlowMotion, Sparks, RingPop, Debris, Sfx, FxResources,
                 hit_flash.gdshader
  ai/            BotController (debug AI: produces PlayerInput, toggled with F1 in the arena)
  weapons/       WeaponDef (+ pellet/laser/beam .tres), Weapons (registry), PickupManager
  ui/            main_menu.tscn/main_menu.gd (main scene: title, match setup, level select,
                 controls), PauseMenu, ResultsScreen, LevelPreview, MenuStyle, Hud
  assets/        sprites/, audio/
  tests/         headless gameplay tests
  tools/         check.sh (headless verification)
```
Physics layers: 1 `world`, 2 `players`, 3 `projectiles`, 4 `hitboxes` (see `core/layers.gd`).

## Menus and levels
- **The main scene is the HUB** (`levels/hub.tscn` / `hub.gd`): the menu is a level.
  The player's knight runs around a hall (real GameWorld + Player, camera follow, FX) and
  stands at a door and presses INTERACT (`DOORS`: name, x, action, color; drawn by
  `levels/hub_decor.gd`, which shows a keycap / d-pad icon prompt over the door you're at):
  CONTROLS, the LOBBY lever, PVP, TRAINING, WARDROBE, and a boarded-up "SOON" door for
  future options. **PVP** = a couch match (match setup prefilled with the local party,
  `GameSession.prefill_couch_setup`; alone you get an AI opponent) when the lever is OFF,
  or the online lobby screen when it's ON. Match setup also has JOIN ONLINE BY ID.
- **Local party:** pressing Start on a controller nobody in the party uses JOINS that
  person (`GameSession.join_party`, `party_count`; slots 0..party_count-1 are HUMAN on their
  devices) with their own knight in the hub; any party member can use doors with their
  interact button; the wardrobe dresses whoever opened it (guests aren't saved). Pause >
  DROP GUEST PLAYERS removes them. With 2+ in the party, P1 no longer auto-switches device. A door opens the old menu pages as an overlay
  (`ui/main_menu.gd` with `hub_mode = true`: no title page, `open(page)`, "back to main"
  closes it); while open the hub world pauses (`auto_sample_input = false`). Whatever device you touch drives the hub knight (P1).
  Coming back from a match (`GameSession.menu_start_page` "levels" / "online") reopens
  that page. New scripts in the hub are preloaded by path (no class-name dependency).
- **Online hub:** the LOBBY lever (`_toggle_lobby`) opens/closes a public Steam lobby.
  Members (joined via PVP door > JOIN) run around each other's hubs: every machine
  runs its own hub and shares its knight ~20x/s (`Net.send_presence`, "pres" messages,
  host relays); others are shown as puppet `Player`s added to the stage but NOT to the
  world (never simulated), with name tags. Looks sync via the roster (wardrobe works for
  everyone). The host's START (PVP door > lobby screen) begins a `Net.LAUNCH_SECONDS`
  (20 s) launch countdown shown at the top for everyone ("cd" messages); the match starts
  when it runs out or as soon as everyone has readied up (`Net._process`). Cancelable.
  The lobby screen's "BACK TO HUB (STAY IN LOBBY)" / Esc returns to the hall without
  leaving. Door prompts are icons: a keycap ("E"/"N") or a d-pad with UP lit.
- **Wardrobe** (`ui/wardrobe.gd`): big live preview + COLOR / HELM for YOUR knight (P1's
  look), re-dressing the hub knight live (`Player.apply_look`).
- **Profile:** `GameSession.load_profile()` / `save_profile()` keep P1's color + helmet in
  `user://profiles/<steam id>.cfg` (or `local.cfg` without Steam), so your knight follows
  your Steam account; any change to P1's look (wardrobe, setup, online lobby) saves it.
- **Options** (pause menu > OPTIONS, saved in `user://settings.cfg`): fullscreen, rumble,
  volume, plus the controls list. `PauseMenu.hub` = hub flavour (Quit Game instead of
  Restart / Back to hub).
- The menu pages (`ui/main_menu.gd`): **match setup** (Smash-style: 4 slots, each HUMAN
  with an input device, AI, or OFF, plus color + helmet; mode, goal, items) -> level
  select; controls; items; online. Choices live in `GameSession`;
  `GameSession.start_match()` loads `levels/arena.tscn`. The old standalone title menu
  (`ui/main_menu.tscn`) still works but isn't the main scene.
- `arena.gd` builds whatever `GameSession.current_level()` returns. Levels are `LevelDef`s
  created in `LevelLibrary` (one 640x360 screen each: solids, spawn points, pickup points,
  torches). To add a level, write a `_make_*()` function there and add it to `all()`; the
  level select picks it up automatically.
- Levels can be bigger than one screen (`LevelDef.size`, e.g. SPEEDWAY is 2560x360). Then
  `ShakeCamera` follows the players (`follow_world`, `bounds`) and zooms out down to
  `min_zoom` to keep them in view: only the HUMAN players on this machine
  (`follow_ids`; AI and online opponents don't get screen space); players still
  off-screen get edge arrows on the HUD.
- The game starts fullscreen (`display/window/size/mode=3`); F11 / Alt+Enter toggles it
  (`GameSession`). Layout is 640x360 (all positions, the HUD, menus) scaled by whole numbers
  (3x on 1080p, 4x on 1440p; leftover space is black bars). Stretch mode is
  **`canvas_items`** (UI is drawn at full resolution). The game world is rendered inside a
  `PixelView` (SubViewportContainer): one viewport pixel = one art pixel, always. Camera zoom
  is never applied to Camera2D; `PixelView` resizes the viewport to `640x360 / view_zoom()`
  and scales it to fill the layout, so sprites, lines and particles all stay on the same
  chunky pixel grid at every zoom, drawn as crisp as the screen allows. Smoothness: the
  zoom scale is continuous, the upscale uses a "sharp bilinear" shader (pixels stay crisp
  blocks, only their edges blend over one screen pixel, so nothing shimmers at
  non-whole zooms), and the follow camera keeps a sub-pixel focus: the Camera2D sits on
  whole art pixels and `ShakeCamera.subpixel()` is applied by PixelView as a smooth
  screen-space shift. In a match, world
  nodes go under `view.viewport`; HUD and menus stay outside it.
- **Match modes** (`GameSession.mode`, MODE button in setup; applied in
  `arena.gd._apply_mode`): KILLS (first to N), STOCK (`GameWorld.stock_lives` /
  `lives`; out of lives = `Player.eliminated`, never respawns; last one left wins),
  REFLECT (shields reflect perpendicular to the shield, `GameWorld.reflect_perpendicular`,
  so you aim reflects with the roll; no guns, grenades or items; `TurretManager` turrets fire at everyone; level
  `turret_points` or `LevelDef.reflect_turrets()` defaults), GRENADES (start with 3
  grenades, only grenade pickups, faster respawn).
- **Items page** (ITEMS... in setup): each gun/grenade on or off
  (`GameSession.item_enabled`, indexed by pickup item id) and SPAWN RATE OFF / LOW /
  NORMAL / HIGH (`FREQUENCY_MULTS` scales `PickupManager.respawn_ticks`; OFF = no
  pickups). `PickupManager.allowed_items` holds what may spawn.
- **Turrets** (`projectiles/turret_manager.gd`, sim state in `GameWorld.turrets`):
  SHOOTER fires energy shots, LOBBER lobs frags, at a random living player, telegraphed by
  a glowing eye and arc. Their shots have owner -1 and `Projectile.source_pos`, so a roll
  shield sends them back at the turret. A player's shot hitting a turret stuns it
  (`turret_hit`).
- **Training room** (main menu TRAINING, `GameSession.start_training`,
  `LevelLibrary.training()`, not in the level select): P1 alone vs 2 shooter turrets and a
  lobber, endless, with practice counters and rotating tips (`ui/training_panel.gd`).
  `GameSession.restart()` restarts a match or the training room.
- Levels: CROSSFIRE, THE SHAFT, RUNWAY, SPEEDWAY (wide), THE TOWER (640x1080, camera
  follows vertically), THE GAP (no floor in the middle: falling = death), THE BOX (tight).
- **Rumble** (`fx/rumble.gd`, hooked up in `FxDirector.setup`): human gamepad players
  feel hits (scaled by damage), reflects, catches, nearby explosions, kills/deaths, heavy
  gun shots and wall bounces. `Rumble.strength` = 0 turns it off.
- **HUD top bar** (`Hud`): per player a portrait (`ui/portrait.gd`: their idle frame's
  shoulders + helmet in their armor color, framed in their color), then name/score,
  health bar and inventory in a built-in 3x5 pixel font (`ui/pixel_text.gd`, one font
  pixel = one layout pixel, so it matches the art). While a player is dead a big tilted
  pixelated red X pops in over their portrait; the killer's name pops (double size,
  white flash).
- **Cartoon charm FX** (visual only; backlog of further ideas in `docs/charm_ideas.md`):
  - Death pop-apart (`fx/body_parts.gd`, from `Player.visual_parts()`): torso, two legs,
    helmet (pops highest and rolls away), arm and gun fly in the killing blow's direction,
    bounce, settle and stay for the round. `launch_chance` (25%): instead the whole knight
    flies off spinning and vanishes with a twinkle.
  - Comic impact words (`fx/comic_text.gd`), only SOMETIMES: hits roll
    `word_base_chance + word_chance_per_damage x damage` (capped at `word_max_chance`),
    with words, size and color by damage tier (light BONK!/TAP!, medium POW!/SMACK!, big
    KAPOW!/WALLOP!; `medium_hit_damage`, `big_hit_damage`); explosions roll
    `explosion_word_chance` for KABOOM!/KA-BLAM!/...; reflects always say CLANG!/TING!.
  - Dizzy stars after big hits (`Player.visual_dizzy`), helmet follow-through spring
    (`_update_helmet_lag`), gun wobble on pickup (`visual_gun_wobble`), jelly spawn bounce
    on pickups (`PickupManager._spawn_scale`).
- **Debris persists** for the whole round (`Debris`): bullet marks, blast scorches,
  shell casings and stone rubble chunks (from explosions and wall hits) bounce, settle on
  floors and stay (`mark_lifetime` / `casing_lifetime` 0 = forever, capped by `max_*`).
- `PauseMenu` (Esc / Start) pauses the tree and offers Resume / Restart / Main Menu.
- Menus are built in code with `MenuStyle` widgets and use Godot's built-in `ui_*` actions
  for keyboard/gamepad navigation (this is UI input, not gameplay input).
  `InputSetup._menu_pad_controls` adds any gamepad's A (accept), B (back), d-pad and left
  stick to those actions.

## Verifying changes
The engine is the Windows Steam build, called from WSL:
```
GODOT="/mnt/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"
PROJ="$(wslpath -w .)"
```
Run all of this after every change:
```
tools/check.sh
```
It runs the following, and fails on any `ERROR`, `WARNING`, `FAIL` or non-zero exit:
1. `"$GODOT" --headless --path "$PROJ" --import` imports assets and compiles every script.
2. `"$GODOT" --headless --path "$PROJ" --quit-after 120` runs the main menu, and
   `... res://levels/arena.tscn --quit-after 300` runs a match for 300 frames.
3. `"$GODOT" --headless --path "$PROJ" res://tests/test_projectiles.tscn` runs the gameplay
   tests (roll-shield reflect, roll with shield turned away still hit, unshielded hit + hitstop,
   grab/throw, grab whiff, laser not catchable, thrown gun explodes through a roll, clips
   and reloads). It exits
   0 when all pass and 1 otherwise.

New gameplay tests: drive `GameWorld.step()` with scripted `PlayerInput`s, with
`auto_sample_input = false` (see `tests/test_projectiles.gd`).
