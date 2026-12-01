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
  builds one `PlayerInput` per player per tick, and the player only sees that. This is what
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

## Mechanics (current)
- Momentum-based run and jump (coyote time, jump buffer, variable height). **No dash**: speed
  and height come from tools. The main one is gun recoil.
- **Weapons** (`weapons/`): each type is a `WeaponDef` resource (`weapons/*.tres`), referred
  to by integer id (`Weapons.PELLET/LASER/BEAM`). Every shot can be reflected by a roll shield.
  - **Pellet gun:** auto-fire, small catchable pellets with slight gravity, low recoil.
    Pellets don't glow (`glow = false`: no light, no halo, lit only by the scene).
  - **Laser gun:** every shot must be charged (hold, release when full). Not catchable.
  - **Beam gun:** one beam per clip, then a reload. The beam is **hitscan**
    (`ProjectileManager.fire_beam`): it hits everything along its whole path the instant it
    fires and stops at walls. An active roll shield stops it and throws it back out as a
    **sweep** (`ProjectileManager.sweeps`): a ray perpendicular to the shield
    (`Player.shield_normal()`) fired every tick for `beam_sweep_ticks` or until the roll
    ends, turning with the roll, doing `beam_sweep_damage_mult` of the damage once per victim. There is no
    projectile, only a `beam_fired` signal that `BeamFlash` draws. Big recoil.
- **Bullet classes** (`WeaponDef.shot_class`) decide how a shot is reflected:
  - **PHYSICAL** (pellets): a roll shield mirrors it around the shield's face
    (`Player.shield_normal()`). It can also be **punched** back along the punch
    (`ProjectileManager.punch_reflect`). It inherits the shooter's velocity when fired
    (`inherit_velocity`) and the deflector's velocity on every reflect or punch
    (`deflector_inherit_velocity`). Only the component **along the shot's direction** is
    inherited (`inherited_speed`), so it changes the speed and never the path. Damage scales
    with speed / normal firing speed (`damage_of`, clamped by `physical_damage_*_mult`).
  - **ENERGY** (laser): a shield sends it straight back toward whoever fired it.
  - **BEAM** (beam gun): hitscan; a shield throws it back out as a sweep.
- **Inventory & ammo:** one gun at a time (`Player.MAX_WEAPONS` = 1; pickups are only
  taken while unarmed, so throw your gun to swap). Stored in parallel arrays
  (`weapon_ids`, `weapon_ammo`, `weapon_clips`). A gun has `clips` clips of `clip_size`
  rounds and reloads automatically (`reload_ticks`). When all are spent it is empty. Players
  (re)spawn with `GameWorld.start_weapons`. `PickupManager` spawns random guns at fixed points.
- **Throwing a gun** (full or empty): throw velocity = aim x `weapon_throw_speed` + the
  thrower's own velocity. During a dodge roll the throw speed is halved in the first half
  and doubled in the second half. It arcs and explodes on anything it touches (walls,
  players, a roll shield). It can't be reflected or caught. The explosion hits everyone but
  the thrower in `explosion_radius`, rolling or not. Thrown guns trigger slow motion at
  `weapon_slowmo_factor` (half) strength.
- **Punch:** with an empty hand the shoot button punches along the aim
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
  still work during it. The body rotates in 45-degree steps (`Player.roll_angle()`), and the
  back shield rotates with it. The shield only works during the roll, and only the shield
  piece blocks: a projectile touching it is reflected toward whoever fired it and the roller
  becomes its owner. A projectile touching the body still hits. There are no i-frames, so
  the roll has to be timed so the shield turns into the shot. The sprite and the collision
  share `roll_angle()`, so what's drawn is exactly what blocks.
- **Grab**: an instantaneous single-tick catch check (`grab_active_ticks` = 1) with no whiff
  lockout. A projectile in range becomes HELD at the hand. Releasing grab or pressing shoot
  throws it with new ownership, with no cooldown: you can roll or shoot the same tick.
  Otherwise it is auto-thrown toward the aim at `grab_max_hold_ticks`. Time slows while
  holding. Grabbing never slows movement. A missed grab can't act (shoot/roll/grab) during
  its recovery.
- **Aim assist** (slight): aim bends toward an opponent it points within a few degrees of
  (`aim_assist_*` in PlayerTuning). It runs in the simulation, so it is deterministic.
- **Slow motion** (`fx/slow_motion.gd`): the closer any projectile is to a player it can hit
  (whatever its direction), the slower time runs, down to nearly a standstill (`min_scale`)
  inside `full_slow_radius`. A grab attempt never triggers it. A successful catch slows time to
  `catch_scale` while the player holds the shot (aim window). At `grab_max_hold_ticks` the
  shot is auto-thrown toward the aim and time returns to normal. A safety valve (`max_slow_seconds`) stops a hovering projectile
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
  released or you leave the ground. Rolling during a slide rolls along it and adds `roll_ground_boost`.
- **Momentum physics:** horizontal velocity only changes through forces. Player input
  pushes up to `max_run_speed` (or brakes against the motion) but never clamps faster
  motion down. Ground friction (`ground_friction`, constant) bleeds off the rest. There is
  **no air drag**: airborne momentum is kept. Don't add speed caps, air drag or
  snap-back-to-run-speed logic.
- **Roll vs slow-mo:** the roll only partly slows down (`roll_slowmo_resistance`, 0.5 means
  halfway: roll speed = lerp(time_scale, 1, 0.5)). Roll progress is a float in roll ticks
  that can advance more than one per sim tick, and the shield collision sweeps every
  45-degree step passed during the tick. Because of this, `GameWorld.time_scale` now affects
  simulation results. Before adding netcode, compute it deterministically from sim state
  (currently `SlowMotion` smooths it in real time).
- **Game feel (all visual/audio only, in `fx/`):** `FxDirector` reacts to world signals with
  hit flash (full white ~2 frames), squash & stretch (`Player.visual_squash`), gun kick,
  oversized muzzle flash, bullet trails, `RingPop` impact pops, directional camera kicks and
  zoom punch (`ShakeCamera`), dust on jump/land/turn/roll, `Debris` (scorch marks, shell
  casings) and placeholder synthesized sounds (`Sfx`; replace with real audio later).
- **Hitstop tiers:** normal hit `hit_hitstop_ticks` (3), kill `kill_hitstop_ticks` (10),
  shield reflect `shield_hitstop_ticks` (8). Hitstop always runs in real time; slow motion
  never stretches it.
- **Match:** first to `GameWorld.kills_to_win` wins (`match_won` signal). The winning blow
  gets 20% speed for 0.5 s (`SlowMotion.killcam_*`), then scores reset.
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
  (`ledge_forgiveness_px`), extra gravity at the jump apex (`jump_apex_gravity_mult`).
- **Render interpolation:** Players and projectiles keep their visuals under a `_visual`
  child that is offset each frame between `render_prev` (the previous tick's position) and
  the current position, using `GameWorld.render_alpha()`. After teleporting something, set
  its `render_prev` to the new position so it doesn't smear.
- Hits cause damage, knockback, hitstun and a global hitstop (`hit_hitstop_ticks`). Death
  awards a point and the player respawns after `respawn_ticks`.

## Folder layout
```
res://
  autoload/      singletons (InputSetup: registers InputMap actions in code)
  core/          GameWorld (simulation), PlayerInput, InputSampler, InputActions, Tick, Layers, Collide, Palette
  player/        Player, PlayerTuning (+ default_player_tuning.tres)
  projectiles/   Projectile, ProjectileManager
  levels/        arena.tscn/arena.gd (main scene), LevelGeometry
  fx/            FxDirector, ShakeCamera, SlowMotion, Sparks, RingPop, Debris, Sfx, FxResources,
                 hit_flash.gdshader
  ai/            BotController (debug AI: produces PlayerInput, toggled with F1 in the arena)
  weapons/       WeaponDef (+ pellet/laser/beam .tres), Weapons (registry), PickupManager
  ui/            Hud
  assets/        sprites/, audio/
  tests/         headless gameplay tests
  tools/         check.sh (headless verification)
```
Physics layers: 1 `world`, 2 `players`, 3 `projectiles`, 4 `hitboxes` (see `core/layers.gd`).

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
2. `"$GODOT" --headless --path "$PROJ" --quit-after 300` runs the main scene for 300 frames.
3. `"$GODOT" --headless --path "$PROJ" res://tests/test_projectiles.tscn` runs the gameplay
   tests (roll-shield reflect, roll with shield turned away still hit, unshielded hit + hitstop,
   grab/throw, grab whiff, laser not catchable, thrown gun explodes through a roll, clips
   and reloads). It exits
   0 when all pass and 1 otherwise.

New gameplay tests: drive `GameWorld.step()` with scripted `PlayerInput`s, with
`auto_sample_input = false` (see `tests/test_projectiles.gd`).
