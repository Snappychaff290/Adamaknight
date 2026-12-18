class_name PlayerTuning
extends Resource
## Every player game-feel value in one place. Edit player/default_player_tuning.tres in
## the inspector (or change the defaults here). Speeds are px/s, durations are ticks (60/s).

@export_group("Run")
## Movement is momentum-based: velocity only changes through forces. Your own push
## (input), ground friction and gravity. There is no air drag: airborne momentum is kept. Nothing clamps you back to run speed.
## Speed you can reach under your own power. Faster speeds (gun recoil, knockback, roll
## boosts) are never cut off; they only bleed off through friction/drag. Running is slow
## on purpose: speed and height come from using your tools.
@export var max_run_speed: float = 150.0
## Running keeps building speed: holding one direction on the ground raises the top run
## speed by up to this fraction (0.6 = 60% faster)...
@export var run_speed_bonus: float = 0.6
## ...reached after this many ticks of continuous running. Stopping, turning around or
## being blocked resets it; it holds (doesn't build) in the air.
@export var run_build_ticks: int = 90
## Visual: max forward lean (degrees) at full built-up speed.
@export var run_max_lean_degrees: float = 12.0
## How hard the player can push (px/s^2) on the ground: speeds up toward max_run_speed and
## also brakes/turns when pushing against the current motion.
@export var ground_accel: float = 1400.0
## Ground friction (px/s^2, constant like sliding friction) whenever the player isn't
## actively running: no input, or moving faster than max_run_speed.
@export var ground_friction: float = 700.0
## How hard the player can push in the air.
@export var air_accel: float = 900.0

@export_group("Jump")
## Initial upward velocity of a jump.
@export var jump_velocity: float = 340.0
## Gravity while rising.
@export var gravity: float = 900.0
## Gravity multiplier while falling (snappier arcs).
@export var fall_gravity_mult: float = 1.6
## Terminal falling speed.
@export var max_fall_speed: float = 420.0
## Holding jump lowers gravity for up to this many ticks of the rise (higher jump).
@export var jump_hold_ticks: int = 10
## Gravity multiplier while the jump is held during jump_hold_ticks.
@export var jump_hold_gravity_mult: float = 0.55
## Extra gravity near the top of a jump (|vertical speed| below jump_apex_threshold), so
## jumps turn around crisply instead of floating. 1 = off.
@export var jump_apex_gravity_mult: float = 1.3
@export var jump_apex_threshold: float = 40.0
## Corner correction: if a rising player clips a ceiling corner by up to this many
## pixels, they are nudged sideways around it instead of stopping. 0 = off.
@export var corner_correction_px: int = 5
## Ledge forgiveness: if a falling player pushes into a ledge whose top is at most this
## many pixels above their feet, they are lifted onto it. 0 = off.
@export var ledge_forgiveness_px: int = 7
## Step up: running (or flying) into a ledge whose top is at most this many pixels above
## the feet lifts the player onto it without losing any speed. 0 = off.
@export var step_up_px: int = 8
## Controller help: for this many ticks after a jump, the gamepad LEFT stick aims instead
## of moving (it doesn't change velocity), since the right thumb is busy on the jump button.
## Lets pads do jump -> aim down -> shoot for a recoil boost. Keyboard is unaffected. 0 = off.
@export var jump_stick_aim_ticks: int = 15
## Left-stick magnitude needed to aim during that window.
@export var jump_stick_aim_threshold: float = 0.5
## Vertical velocity multiplier when jump is released early (variable jump height).
@export var jump_cut_mult: float = 0.45
## Ticks after leaving a ledge during which a jump still works.
@export var coyote_ticks: int = 6
## Ticks a jump press is remembered before landing.
@export var jump_buffer_ticks: int = 6

@export_group("Wall")
## Hold toward a wall while airborne and falling to slide down it at most this fast.
@export var wall_slide_max_speed: float = 60.0
## How far the stick must push into the wall to wall-slide.
@export var wall_slide_input_threshold: float = 0.3
## Jumping while on a wall launches at 45 degrees up and away from it at this speed.
@export var wall_jump_speed: float = 420.0
## Ticks after a wall jump during which input can't push (so holding into the wall
## doesn't brake the launch).
@export var wall_jump_lock_ticks: int = 10
## A wall jump still works this many ticks after leaving the wall.
@export var wall_coyote_ticks: int = 5
## Perfect wall bounce: wall jumping within this many ticks of hitting the wall launches
## you (still at 45 degrees) with ALL the speed you hit it with, plus a shockwave.
## Jump buffering counts, so pressing jump just before impact works too.
@export var wall_bounce_window_ticks: int = 8

@export_group("Slide")
## Hold down (S / down arrow / stick or d-pad down) on the ground to crouch, at any speed
## including standing still. Crouching while moving is a slide that keeps almost all
## momentum. Rolling during a slide adds the roll boost. Ends when down is released or
## you leave the ground.
## Crouching faster than this counts as starting a slide (dust + sound).
@export var slide_min_speed: float = 80.0
## Ground friction while sliding (px/s^2). Very low = momentum is almost fully kept.
@export var slide_friction: float = 40.0
## How far down the stick must be held to slide.
@export var slide_input_threshold: float = 0.5

@export_group("Input buffer")
## Roll, grab and shoot presses are remembered this many ticks, so a press slightly
## early (during recovery, cooldown or a grab) comes out as soon as it can.
@export var action_buffer_ticks: int = 8

@export_group("Health")
@export var max_health: int = 100
## Ticks dead before respawning.
@export var respawn_ticks: int = 120
## Invulnerability after respawning.
@export var spawn_invuln_ticks: int = 90
## Ticks without control after getting hit.
@export var hitstun_ticks: int = 14
## Invulnerability after taking a hit (the player flickers), so one mistake can't
## chain into death from a stream of bullets.
@export var hit_invuln_ticks: int = 40
## Damage hurtbox. Smaller than the 20x32 sprite on purpose (Gungeon-style fairness).
@export var hurtbox_size: Vector2 = Vector2(12, 24)
## Hurtbox while crouching/sliding: shorter, anchored at the feet.
@export var crouch_hurtbox_size: Vector2 = Vector2(12, 14)
## Crouching (nearly) STILL is the lowest profile: an even shorter hurtbox (the sprite is
## compressed a little to match). Below Player.SLIDE_POSE_SPEED counts as still.
@export var crouch_still_hurtbox_size: Vector2 = Vector2(12, 11)
## Knockback speed along the projectile's direction.
@export var knockback_speed: float = 220.0
## Extra upward pop on hit.
@export var knockback_lift: float = 120.0

@export_group("Aim assist")
## Mouse: aim bends partway toward an opponent it points within this many degrees of.
@export var aim_assist_angle_degrees: float = 6.0
## Mouse: 0 = off, 1 = full snap onto the opponent.
@export var aim_assist_strength: float = 0.6
## Gamepad (stick aim) gets a wider, stronger pull since sticks are less precise.
@export var aim_assist_gamepad_angle_degrees: float = 14.0
@export var aim_assist_gamepad_strength: float = 0.7
## Opponents farther than this get no assist.
@export var aim_assist_range: float = 400.0

@export_group("Shoot")
## Fire rate, damage, recoil, ammo etc. are per weapon: see weapons/*.tres (WeaponDef).
## The faster you're already moving sideways, the less recoil changes your sideways speed
## (vertical recoil is never reduced). Sideways recoil is scaled by
## 1 / (1 + |horizontal speed| / this), so at this speed it's halved, at twice it's a third.
## Lets players keep hard-earned momentum while shooting. 0 = off.
@export var recoil_lateral_halving_speed: float = 200.0
## Spawn distance from the player center.
@export var muzzle_distance: float = 16.0

@export_group("Air kick")
## Pressing jump in the air does a mini kick: a push along the player's OWN up direction
## (body rotation included, so kicking with your feet behind you mid-roll launches you
## forward; upright it's a boost while rising / a brake while falling) and a short kick
## hitbox at the feet. Not a full double jump.
## Kicks per airtime (refilled on landing, wall sliding and wall jumping).
@export var air_kicks: int = 1
## Velocity added along the body's up direction (px/s).
@export var air_kick_boost: float = 240.0
@export var air_kick_damage: int = 12
## Ticks the kick hitbox stays active.
@export var air_kick_active_ticks: int = 8
## Kick hitbox: a circle of this radius at the feet (follows the body's rotation).
@export var air_kick_radius: float = 18.0
## Distance from the body center to the center of the kick hitbox.
@export var air_kick_reach: float = 18.0
@export var air_kick_knockback_mult: float = 1.0

@export_group("Punch")
## With an empty hand, the shoot button punches along the aim.
@export var punch_damage: int = 15
## How far the fist reaches from the player's center.
@export var punch_reach: float = 28.0
## Thickness of the punch (generous: it helps the attacker).
@export var punch_radius: float = 7.0
@export var punch_cooldown_ticks: int = 20
## Ticks between grenade throws.
@export var throwable_cooldown_ticks: int = 24
## Holding shoot with a grenade winds the throw up over this many ticks (full = a little
## further: ProjectileManager.grenade_charged_throw_speed).
@export var throwable_charge_ticks: int = 30
@export var punch_knockback_mult: float = 1.3
## Punching a surface (ground, wall, ceiling) pushes you away from it at this speed.
## Punch the ground to pop upward.
@export var punch_surface_boost: float = 280.0
## A punch that hits no surface nudges you in the punch direction by this much.
@export var punch_lunge: float = 70.0

@export_group("Roll")
## Duration of the dodge roll (a flip when started in the air).
@export var roll_ticks: int = 36
## The roll itself doesn't carry you. On the ground it gives this forward boost
## (px/s); in the air the body just spins.
@export var roll_ground_boost: float = 90.0
## Ground friction while rolling (lower = the roll slides further).
@export var roll_ground_decel: float = 350.0
## The back shield protects from this roll tick (inclusive)...
@export var roll_shield_from: int = 0
## ...until this roll tick (exclusive).
@export var roll_shield_to: int = 36
## Ticks after the roll before you can act again (punish window).
@export var roll_recovery_ticks: int = 8
## Movement multiplier during roll recovery.
@export var roll_recovery_move_mult: float = 0.4
## Minimum ticks between roll starts.
@export var roll_cooldown_ticks: int = 30
## A roll started on the GROUND opens with a dive (the "dive" frames) lasting this many
## roll ticks. During the dive the body (and its back shield) tips forward by
## roll_dive_turn_degrees, fast at first and slowing down (roll_dive_ease_power); the
## spin then carries on from there and still finishes the full turn by the end of the
## roll. Air rolls/flips spin right away.
@export var roll_dive_ticks: int = 9
@export var roll_dive_turn_degrees: float = 90.0
## Ease-out of the dive (frames and rotation): 1 = linear, higher = faster start, slower end.
@export var roll_dive_ease_power: float = 2.0
## While rolling on the ground the body (and its shield) sits this many px lower, so it
## rolls along the floor instead of spinning in place at standing height. It eases in over
## the end of the dive and back out over the last roll_drop_out_fraction of the roll.
@export var roll_drop_px: float = 6.0
@export var roll_drop_out_fraction: float = 0.12
## How much the roll (spin, shield window and recovery) ignores slow motion.
## 0 = slows like everything else, 1 = always full speed, 0.5 = halfway:
## roll speed = lerp(time_scale, 1, this), e.g. time 0.1 -> roll at 0.55.
@export_range(0.0, 1.0) var roll_slowmo_resistance: float = 0.5
## Holding roll in mid-air keeps flipping loop after loop (no recovery between loops).
@export var roll_hold_chain: bool = true
## Rolls (flips) available in the air before touching ground again; -1 = unlimited (roll,
## stop, roll again as often as you like mid-air; roll_cooldown_ticks still applies).
@export var air_rolls: int = -1

@export_group("Back shield")
## The shield on the player's back only works DURING a dodge roll (roll_shield_from/to).
## It spins with the body, so only a projectile that touches the shield itself is
## reflected (toward whoever shot it; the roller becomes the owner). A hit on the body
## still hurts, so the roll has to be timed so the shield turns into the shot.
## Extra forgiveness around the shield's 3x14 px hitbox.
@export var shield_padding: float = 2.0
## Reflected speed multiplier.
@export var shield_reflect_speed_mult: float = 1.25
## Gameplay freeze when the shield reflects a projectile.
@export var shield_hitstop_ticks: int = 2

@export_group("Grab")
## Ticks the catch check stays active after pressing grab (1 = instantaneous).
@export var grab_active_ticks: int = 1
## Lockout after catching nothing (0 = none: shoot/roll/grab again right away).
@export var grab_whiff_recovery_ticks: int = 0
## Movement multiplier during whiff recovery.
@export var grab_whiff_move_mult: float = 1.0
@export var grab_radius: float = 26.0
@export var grab_offset: float = 14.0
## Releasing grab before this many ticks of holding throws at this tick instead
## (0 = the throw happens the moment grab is released).
@export var grab_min_hold_ticks: int = 0
## Catch window: while holding, time slows (SlowMotion.catch_scale) so you can aim. Release
## grab or press shoot to throw early; otherwise the shot is auto-thrown toward your aim
## after this many game ticks and time returns to normal (15 ticks at 0.2 speed = ~1.25 s).
@export var grab_max_hold_ticks: int = 15
## Distance of the held projectile from the player center.
@export var hold_distance: float = 16.0
## Movement multiplier while holding a projectile.
@export var holding_move_mult: float = 1.0
## Thrown speed = max(caught speed * throw_speed_mult, throw_min_speed).
@export var throw_speed_mult: float = 1.4
@export var throw_min_speed: float = 300.0
## Gameplay freeze on a successful catch.
@export var grab_hitstop_ticks: int = 2
