class_name Player
extends CharacterBody2D
## Code-built player. Simulation state only advances in simulate(), which GameWorld calls
## once per fixed tick with a PlayerInput. Never reads the Input singleton.
## Everything under "Simulation state" is what a rollback snapshot would need to save.

## Hand actions (grab / hold). The dodge roll is a separate state (RollPhase), so rolling,
## grabbing and throwing never cancel or block each other.
enum Action { NONE, GRAB_ACTIVE, GRAB_WHIFF, HOLDING }
enum RollPhase { NONE, ROLLING, RECOVERY }
## What is in hand: the shoot button punches (FISTS), fires the gun (GUN) or throws a
## grenade (THROWABLE). Chosen with the three equip buttons.
enum Equip { FISTS, GUN, THROWABLE }

const BODY_SIZE: Vector2 = Vector2(20, 32)
## Hand-drawn animations: one folder per animation, one PNG per frame (as Pixelorama
## exports them), frames of BODY_SIZE facing right, played in file-name order. The art is
## shown as drawn; each player gets a 1 px outline in their color. If the folder is empty
## or missing, the code-drawn placeholder body is used instead.
const ANIM_DIR: String = "res://assets/sprites/player"
## Separate arm sprite (drawn pointing DOWN). Its #00ff00 pixel is the shoulder joint; it is
## pinned to the #00ff00 pixel of the current body frame and rotated toward the aim.
## Frames without a joint pixel hide the arm. Joint pixels are recolored to JOINT_COLOR.
const ARM_PATH: String = "res://assets/sprites/arm/arm.png"
const JOINT_MARKER: Color = Color8(0, 255, 0)
const JOINT_COLOR: Color = Color8(0x56, 0x51, 0x5d)
## Armor: pixels drawn as #00ffX0 (X = hex 1..f) become shades of the player's color,
## X = 1 lightest, X = 8 the color itself, X = f darkest (baked in by `tinted`).
## The lightest shade goes this far toward white, the darkest this far toward black.
const ARMOR_LIGHT: float = 0.55
const ARMOR_DARK: float = 0.7
## Helmets: separate sprites, one folder per helmet under HELMET_DIR
## (helmets/<name>/<one png>), picked per slot in match setup. The body frames have no
## head; the helmet is placed with its top-left at HELMET_OFFSET (in body-frame pixels,
## facing right), i.e. its top lines up with the top of the body frame.
const HELMET_DIR: String = "res://assets/sprites/player/helmets"
const DEFAULT_HELMET: String = "mando"
const HELMET_OFFSET: Vector2i = Vector2i(4, 0)
## The head tilts up/down with the aim, at most this much, pivoting at the bottom
## center of the helmet (the neck).
const HELMET_MAX_TILT_DEGREES: float = 30.0
## Bottom rows of the arm drawing that form the fist (kept unstretched when punching).
const ARM_FIST_ROWS: int = 5
## Animations the player uses (a sub-folder each) and their playback speed (frames/s).
## run speeds up / slows down with running speed; dive and roll are driven by the roll.
const ANIM_FPS := {"idle": 6.0, "run": 12.0, "dive": 0.0, "roll": 0.0, "air": 8.0, "short": 6.0}
const COLLISION_SIZE: Vector2 = Vector2(14, 32)
const SHIELD_SIZE: Vector2 = Vector2(5, 26)
## Distance from the player center to the shield center (on the back side).
const SHIELD_OFFSET: float = 12.0
## Ground speed above which reversing direction counts as a skid turn.
const TURN_SKID_SPEED: float = 70.0
## Hand-drawn shield art: inside / outside views (one PNG each, armor colors apply).
const SHIELD_DIR: String = "res://assets/sprites/player/shield"
## Inside view: how far toward the back it sits (px from the body center) and up/down.
const SHIELD_BACK_OFFSET: Vector2 = Vector2(2, 1)
## Outside view during a roll: how far toward the back it's drawn (the blocking box itself
## stays at SHIELD_OFFSET) and its horizontal squish (seen edge-on-ish over the back).
const SHIELD_FRONT_OFFSET: float = 9.0
const SHIELD_FRONT_SQUISH: float = 0.6
## Both views are stretched vertically by this much (taller shield).
const SHIELD_STRETCH: float = 1.3
## Crouching uses the "short" animation (torso leaning over). Sliding (crouched and moving
## at least this fast) also sits the knight IN the shield: the shield's outside face is
## drawn flat under them, in front of the legs, like a sled. Visual only.
const SLIDE_POSE_SPEED: float = 40.0
## Sled shield: center in the body sprite's local space (x toward the back, y below the
## hips), and its scale
## before it's turned flat (x = thickness, y = length along the floor).
const SLIDE_SHIELD_POS: Vector2 = Vector2(1, 10)
const SLIDE_SHIELD_SCALE: Vector2 = Vector2(0.5, 1.6)
## Animations whose art doesn't fill the 20x32 frame: how far the feet are ABOVE the frame
## bottom (the sprite is shifted down by this so the feet touch the floor) and how much
## lower the top of the body is (the helmet moves down by feet lift + this).
const ANIM_FEET_LIFT := {"short": 3}
const ANIM_HEAD_DROP := {"short": 1}
## Inventory slots: one gun at a time. Throw it to be able to pick up another.
const MAX_WEAPONS: int = 1
## Grenades carried at once (any mix of types), next to the one gun.
const MAX_THROWABLES: int = 3
## Crouched still (slower than SLIDE_POSE_SPEED): the "short" frame is compressed a little
## more, matching the smaller crouch_still_hurtbox_size (visual only).
const CROUCH_STILL_SQUASH: Vector2 = Vector2(1.05, 0.88)
## Squash pose held while crouching/sliding when there's no "short" animation (visual only).
const SLIDE_POSE: Vector2 = Vector2(1.25, 0.65)
## Slight vertical stretch on the first DIVE_STRETCH_FRAMES frames of a dive (visual only).
const DIVE_STRETCH: Vector2 = Vector2(0.94, 1.12)
const DIVE_STRETCH_FRAMES: int = 2
## Screen-space squash while rolling: slightly wider, compressed vertically (visual only).
const ROLL_SQUASH: Vector2 = Vector2(1.05, 0.85)
const HIT_FLASH_SHADER: Shader = preload("res://fx/hit_flash.gdshader")

@export var tuning: PlayerTuning

var player_id: int = 0
var color: Color = Color.WHITE
var spawn_position: Vector2 = Vector2.ZERO

# --- Simulation state ---
var health: int = 0
var alive: bool = true
## Stock mode: out of lives, never respawns.
var eliminated: bool = false
var facing: int = 1
var aim: Vector2 = Vector2.RIGHT
var action: Action = Action.NONE
var roll_phase: RollPhase = RollPhase.NONE
## Remaining ticks of the current action phase (elapsed ticks while HOLDING).
var action_ticks: int = 0
var roll_dir: int = 1
## The current roll began on the ground (opens with a dive before spinning).
var roll_started_grounded: bool = false
## Roll progress in "roll ticks" (float: it can run faster than sim ticks in slow-mo).
var roll_progress: float = 0.0
## roll_progress at the start of the current sim tick (for the swept shield test).
var roll_progress_prev: float = 0.0
var roll_recovery_left: float = 0.0
var roll_cooldown_left: int = 0
var air_rolls_left: int = 0
var held_projectile_id: int = -1
var coyote_left: int = 0
var jump_buffer_left: int = 0
var jump_cut_armed: bool = false
var jump_hold_left: int = 0
## Ticks left in which the gamepad left stick aims instead of moving (after a jump).
var stick_aim_left: int = 0
var shoot_cooldown_left: int = 0
var hitstun_left: int = 0
var invuln_left: int = 0
var respawn_left: int = 0
var last_attacker_id: int = -1
## Staggered by their own reflected shot (long hitstun); cleared when hitstun ends.
var staggered: bool = false
## Input buffers (ticks left) so early presses come out as soon as possible.
var roll_buffer_left: int = 0
var grab_buffer_left: int = 0
var shoot_buffer_left: int = 0
## Run build-up: ticks spent running continuously in run_dir (raises top run speed).
var run_build: int = 0
var run_dir: int = 0
## Mid-air mini kicks left this airtime; ticks the kick hitbox stays active; who it hit.
var air_kicks_left: int = 0
var kick_active_left: int = 0
var kick_hit_ids: Array[int] = []
## Inventory: parallel arrays, one entry per carried weapon.
var weapon_ids: Array[int] = []
## Carried grenades (Throwables ids), thrown first to last. At most MAX_THROWABLES.
var throwables: Array[int] = []
var equipped: Equip = Equip.FISTS
## INTERACT was pressed this tick (set in simulate, used by PickupManager the same tick).
var interact_pressed: bool = false
## Rounds left in each weapon's current clip.
var weapon_ammo: Array[int] = []
## Spare clips left for each weapon.
var weapon_clips: Array[int] = []
var weapon_index: int = 0
## Ticks left on the current weapon's reload (0 = not reloading).
var reload_left: int = 0
## Charge built up on a charge weapon (ticks).
var charge: int = 0
var was_on_floor: bool = false
## Crouching / sliding on the ground (low friction, no running input). Any speed.
var sliding: bool = false
## Direction toward the wall last touched in the air (-1 left, 1 right, 0 none).
var wall_dir: int = 0
## Touching a wall in the air right now (from the last move).
var on_wall_air: bool = false
## Ticks a wall jump is still allowed after leaving the wall.
var wall_coyote_left: int = 0
## Ticks in which input can't push after a wall jump.
var wall_jump_lock_left: int = 0
## Currently sliding down a wall (visual/FX + fall-speed cap).
var wall_sliding: bool = false
## Speed the player hit the wall with, and ticks left to cash it in with a wall jump.
var wall_impact_speed: float = 0.0
var wall_bounce_left: int = 0
## True while braking against ground motion (so the turn event fires once per turn).
var skidding: bool = false
## Contacts from the last move_and_slide (cached for rollback; see simulate()).
var _floor: bool = false
var _wall: bool = false
var _wall_normal: Vector2 = Vector2.ZERO

# --- Visual only ---
var sprite: Sprite2D
var _overlay: Node2D
## Parent of all visuals; offset each frame to interpolate between sim ticks.
var _visual: Node2D
## Position at the previous sim tick (render interpolation only).
var render_prev: Vector2 = Vector2.ZERO
var _render_alpha: float = 1.0
## Squash & stretch scale, springing back to (1, 1).
var _squash: Vector2 = Vector2.ONE
## Pixels the gun is currently kicked back along the aim.
var _gun_kick: float = 0.0
## Visual only: dizzy stars after a big hit (seconds left).
var _dizzy_left: float = 0.0
## Visual only: the gun wobbles after a pickup (0..1, decays).
var _gun_wobble: float = 0.0
## Visual only: inventory popup above the head after swapping items (seconds left) and
## what was equipped last frame (to notice swaps).
var _inv_show: float = 0.0
var _inv_last: Vector2i = Vector2i(-1, -1)
const INVENTORY_SHOW_SECONDS: float = 1.4
var _wobble_time: float = 0.0
## Visual only: helmet follow-through (a damped spring that lags behind the body).
var _helmet_lag: Vector2 = Vector2.ZERO
var _helmet_lag_vel: Vector2 = Vector2.ZERO
var _prev_velocity: Vector2 = Vector2.ZERO
## 1 right after a punch, decaying to 0 (drives the fist animation).
var _punch_anim: float = 0.0
## Current visual lean (radians).
var _lean: float = 0.0
var _roll_squash_root: Node2D
var _arm: Node2D
var _helmet: Sprite2D
var _arm_texture: Texture2D
var _arm_joint: Vector2i = Vector2i(-1, -1)
## The arm in three pieces (so a punch can stretch it): shoulder part, one stretchable
## row, and the fist (the last ARM_FIST_ROWS rows of the drawing).
var _arm_upper: Sprite2D
var _arm_stretch: Sprite2D
var _arm_fist: Sprite2D
## 0..1: how much of ROLL_SQUASH is applied (eases in/out with the roll).
var _roll_squash_amount: float = 0.0
## Loaded animations: name -> Array[Texture2D] (empty = placeholder body).
var _anims: Dictionary = {}
var _anim_name: String = ""
var _anim_frame: int = 0
var _anim_time: float = 0.0
## Game speed seen at the last tick (animations follow slow motion).
var _anim_speed: float = 1.0
var _shield_visual: Node2D
## Hand-drawn shield (assets/sprites/player/shield/inside + outside), if present:
## the inside strapped on the back (behind the body) normally, the outside face over the
## back (squished) during a roll.
var _shield_back: Sprite2D
var _shield_front: Sprite2D
## Visual only: 0..1 blend into the sled pose, and the slide direction it uses.
var _slide_blend: float = 0.0
var _slide_dir: float = 1.0
var _light: PointLight2D


func setup(id: int, body_color: Color, spawn: Vector2, player_tuning: PlayerTuning) -> void:
	player_id = id
	color = body_color
	spawn_position = spawn
	position = spawn
	render_prev = spawn
	tuning = player_tuning if player_tuning != null else PlayerTuning.new()
	health = tuning.max_health
	facing = 1 if id % 2 == 0 else -1
	aim = Vector2(facing, 0)
	name = "Player%d" % (id + 1)


func _ready() -> void:
	if tuning == null:
		tuning = PlayerTuning.new()
		health = tuning.max_health
	collision_layer = Layers.PLAYERS
	collision_mask = Layers.WORLD
	# No floor snapping / slope stopping: move_and_slide then doesn't depend on hidden
	# state from the previous call, so restoring a snapshot (rollback) is exact. Levels
	# are flat rectangles, so this changes nothing in play.
	floor_snap_length = 0.0
	floor_stop_on_slope = false
	var shape := RectangleShape2D.new()
	shape.size = COLLISION_SIZE
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)
	_build_visuals()


# ---------------------------------------------------------------- simulation

## Called by GameWorld at the start of every step (including hitstop ticks).
## Every simulation field, for rollback snapshots (save_state / load_state). Keep this
## in sync with the "Simulation state" block above.
const SAVED_FIELDS: Array[StringName] = [
	&"position", &"velocity", &"health", &"alive", &"eliminated", &"facing", &"aim", &"action",
	&"roll_phase", &"action_ticks", &"roll_dir", &"roll_started_grounded", &"roll_progress",
	&"roll_progress_prev", &"roll_recovery_left", &"roll_cooldown_left", &"air_rolls_left",
	&"held_projectile_id", &"coyote_left", &"jump_buffer_left", &"jump_cut_armed",
	&"jump_hold_left", &"stick_aim_left", &"shoot_cooldown_left", &"hitstun_left",
	&"invuln_left", &"respawn_left", &"last_attacker_id", &"staggered", &"roll_buffer_left",
	&"grab_buffer_left", &"shoot_buffer_left", &"run_build", &"run_dir", &"air_kicks_left",
	&"kick_active_left", &"kick_hit_ids", &"weapon_ids", &"throwables", &"equipped",
	&"weapon_ammo", &"weapon_clips", &"weapon_index", &"reload_left", &"charge",
	&"was_on_floor", &"sliding", &"wall_dir", &"on_wall_air", &"wall_coyote_left",
	&"wall_jump_lock_left", &"wall_sliding", &"wall_impact_speed", &"wall_bounce_left",
	&"skidding", &"_floor", &"_wall", &"_wall_normal", &"interact_pressed",
]


func save_state() -> Array:
	var out: Array = []
	for field: StringName in SAVED_FIELDS:
		var value: Variant = get(field)
		out.append(value.duplicate() if value is Array else value)
	return out


func load_state(data: Array) -> void:
	for i: int in SAVED_FIELDS.size():
		var value: Variant = data[i]
		set(SAVED_FIELDS[i], value.duplicate() if value is Array else value)


func begin_tick() -> void:
	render_prev = global_position
	roll_progress_prev = roll_progress


func simulate(input: PlayerInput, world: GameWorld) -> void:
	_anim_speed = world.time_scale / maxf(world.normal_time_scale, 0.01)
	if not alive:
		if eliminated:
			return
		respawn_left -= 1
		if respawn_left <= 0:
			world.respawn_player(self)
		return
	_tick_timers()
	if stick_aim_left > 0:
		stick_aim_left -= 1
	var raw_aim: Vector2 = input.aim
	if _left_stick_aims(input) and input.pad_move.length() >= tuning.jump_stick_aim_threshold:
		raw_aim = input.pad_move
	if raw_aim.length_squared() > 0.0001:
		aim = _assisted_aim(raw_aim.normalized(), world, input.aim_is_stick or _left_stick_aims(input))
	if absf(aim.x) > 0.01:
		facing = 1 if aim.x > 0.0 else -1
	var can_control: bool = hitstun_left == 0
	# Read by PickupManager this tick (gun swaps); consumed by a swap.
	interact_pressed = can_control and input.interact_pressed
	_update_movement(input, can_control, world)
	_update_action(input, world, can_control)
	_corner_correct()
	_step_up()
	var fall_speed: float = velocity.y
	var pre_move_velocity: Vector2 = velocity
	move_and_slide()
	# Cache the contacts: the rest of the sim reads these (not _floor), so a rollback
	# restore brings them back exactly.
	_floor = is_on_floor()
	_wall = is_on_wall()
	_wall_normal = get_wall_normal() if _wall else Vector2.ZERO
	_ledge_forgive(input)
	_update_wall_contact(pre_move_velocity)
	_update_kick(world)
	var on_floor_now: bool = _floor
	if on_floor_now and not was_on_floor:
		world.player_landed.emit(player_id, feet_position(), fall_speed)
	was_on_floor = on_floor_now


## Visual: in the sled pose (fast slide lying on the shield) right now?
func is_sledding() -> bool:
	return alive and was_on_floor and _slide_blend > 0.5 and roll_phase != RollPhase.ROLLING


## Visual: direction of the current / last slide (+1 right, -1 left).
func slide_direction() -> float:
	return _slide_dir


func feet_position() -> Vector2:
	return global_position + Vector2(0, BODY_SIZE.y * 0.5)


## Remember wall contact in the air (for wall slide and wall-jump coyote time).
func _update_wall_contact(pre_move_velocity: Vector2) -> void:
	var was_on_wall: bool = on_wall_air
	on_wall_air = _wall and not _floor
	if wall_bounce_left > 0:
		wall_bounce_left -= 1
	if on_wall_air:
		var nx: float = _wall_normal.x
		if absf(nx) > 0.5:
			wall_dir = -1 if nx > 0.0 else 1
			wall_coyote_left = tuning.wall_coyote_ticks
			# Fresh impact while moving into the wall: open the perfect-bounce window.
			if not was_on_wall and pre_move_velocity.x * wall_dir > 0.0:
				wall_impact_speed = pre_move_velocity.length()
				wall_bounce_left = tuning.wall_bounce_window_ticks
	elif wall_coyote_left > 0:
		wall_coyote_left -= 1
	if _floor:
		wall_coyote_left = 0


## True if the floor is close enough below that a buffered jump will land as a ground
## jump; the air kick is skipped then so it doesn't eat that jump.
func _ground_near() -> bool:
	var fall: float = maxf(velocity.y, 0.0) * Tick.DT * tuning.jump_buffer_ticks + 2.0
	return test_move(global_transform, Vector2(0, fall))


## Body rotation (smooth; 0 when upright). Mid-roll the body spins with the roll.
func body_angle() -> float:
	if roll_phase != RollPhase.ROLLING:
		return 0.0
	return roll_dir * _spin_progress(roll_progress) / float(maxi(tuning.roll_ticks, 1)) * TAU


## Center of the kick hitbox: at the feet, wherever the body's feet point right now.
func kick_center() -> Vector2:
	return global_position + Vector2.DOWN.rotated(body_angle()) * tuning.air_kick_reach


## While the kick is active, damage each player it touches once.
func _update_kick(world: GameWorld) -> void:
	if kick_active_left <= 0:
		return
	kick_active_left -= 1
	var center: Vector2 = kick_center()
	for other: Player in world.players:
		if other == self or not other.alive or other.is_invulnerable() or kick_hit_ids.has(other.player_id):
			continue
		var box: Rect2 = other.hurtbox()
		if center.clamp(box.position, box.end).distance_to(center) > tuning.air_kick_radius:
			continue
		kick_hit_ids.append(other.player_id)
		# Landing a kick on someone refunds it: you can kick again (chain kicks in the air).
		air_kicks_left = maxi(air_kicks_left, tuning.air_kicks)
		var dir: Vector2 = (other.global_position - global_position).normalized()
		if dir.length_squared() < 0.0001:
			dir = Vector2(facing, 0)
		var lethal: bool = other.take_hit(tuning.air_kick_damage, dir, player_id, tuning.air_kick_knockback_mult)
		if lethal:
			world.add_hitstop(world.projectiles.kill_hitstop_ticks)
		else:
			world.add_hitstop(world.projectiles.hit_hitstop_ticks, true)
		world.player_hit.emit(other.player_id, other.global_position, dir, tuning.air_kick_damage)
		if lethal:
			world.kill_player(other)


## Corner correction: rising into a ceiling corner by a few pixels nudges the player
## sideways around it instead of killing the jump.
func _corner_correct() -> void:
	if velocity.y >= 0.0 or tuning.corner_correction_px <= 0:
		return
	var up := Vector2(0, velocity.y * Tick.DT)
	if not test_move(global_transform, up):
		return
	for dx: int in range(1, tuning.corner_correction_px + 1):
		for side: int in [-1, 1]:
			var shift := Vector2(dx * side, 0)
			if not test_move(global_transform, shift) and not test_move(global_transform.translated(shift), up):
				position.x += shift.x
				return


## Step up: if this tick's horizontal motion runs into a low step (top at most step_up_px
## above the feet), lift the player onto it before moving, so the step doesn't stop them
## and velocity is kept.
func _step_up() -> void:
	if tuning.step_up_px <= 0 or not alive:
		return
	var forward := Vector2(velocity.x * Tick.DT, 0)
	if absf(forward.x) < 0.01:
		return
	# Only a real wall-like hit counts (not grazing the floor we're standing on).
	var hit: KinematicCollision2D = move_and_collide(forward, true)
	if hit == null or absf(hit.get_normal().x) < 0.7:
		return
	for k: int in range(1, tuning.step_up_px + 1):
		var lift := Vector2(0, -k)
		if test_move(global_transform, lift):
			return  # ceiling in the way
		if not test_move(global_transform.translated(lift), forward):
			position.y -= k
			return


## Ledge forgiveness: falling just short of a ledge while pushing toward it lifts the
## player onto it.
func _ledge_forgive(input: PlayerInput) -> void:
	if tuning.ledge_forgiveness_px <= 0 or _floor or not _wall:
		return
	if velocity.y < -60.0 or hitstun_left > 0:
		return
	var dir: float = -signf(_wall_normal.x)
	if is_zero_approx(dir) or absf(input.move.x) < 0.3 or signf(input.move.x) != dir:
		return
	var forward := Vector2(dir * 2.0, 0)
	for k: int in range(1, tuning.ledge_forgiveness_px + 1):
		var lift := Vector2(0, -k)
		if test_move(global_transform, lift):
			return  # Ceiling in the way.
		if not test_move(global_transform.translated(lift), forward):
			position += lift + forward
			velocity.y = minf(velocity.y, 0.0)
			return


## True while the post-jump window turns the gamepad left stick into an aim stick.
func _left_stick_aims(input: PlayerInput) -> bool:
	return stick_aim_left > 0 and input.pad_move != Vector2.ZERO


## Slight aim assist: if `raw` points within aim_assist_angle_degrees of an opponent,
## bend it partway toward them.
func _assisted_aim(raw: Vector2, world: GameWorld, gamepad: bool) -> Vector2:
	var strength: float = tuning.aim_assist_gamepad_strength if gamepad else tuning.aim_assist_strength
	if strength <= 0.0:
		return raw
	var best_angle: float = deg_to_rad(tuning.aim_assist_gamepad_angle_degrees if gamepad else tuning.aim_assist_angle_degrees)
	var target: Vector2 = Vector2.ZERO
	for other: Player in world.players:
		if other == self or not other.alive:
			continue
		var to_other: Vector2 = other.global_position - global_position
		var dist: float = to_other.length()
		if dist < 1.0 or dist > tuning.aim_assist_range:
			continue
		var angle: float = absf(raw.angle_to(to_other))
		if angle < best_angle:
			best_angle = angle
			target = to_other / dist
	if target == Vector2.ZERO:
		return raw
	return raw.slerp(target, strength).normalized()


func _tick_timers() -> void:
	wall_jump_lock_left = maxi(wall_jump_lock_left - 1, 0)
	shoot_cooldown_left = maxi(shoot_cooldown_left - 1, 0)
	roll_cooldown_left = maxi(roll_cooldown_left - 1, 0)
	hitstun_left = maxi(hitstun_left - 1, 0)
	if hitstun_left == 0:
		staggered = false
	invuln_left = maxi(invuln_left - 1, 0)


func _update_movement(input: PlayerInput, can_control: bool, world: GameWorld) -> void:
	var on_floor: bool = _floor
	if on_floor:
		coyote_left = tuning.coyote_ticks
		air_rolls_left = tuning.air_rolls
		air_kicks_left = tuning.air_kicks
	elif coyote_left > 0:
		coyote_left -= 1
	if input.jump_pressed:
		jump_buffer_left = tuning.jump_buffer_ticks
	elif jump_buffer_left > 0:
		jump_buffer_left -= 1

	# Turning around at speed on the ground (event for skid dust).
	var push_x: float = input.move.x if can_control else 0.0
	var opposing: bool = on_floor and absf(push_x) > 0.3 and push_x * velocity.x < 0.0 \
		and absf(velocity.x) > TURN_SKID_SPEED
	if opposing and not skidding:
		world.player_turned.emit(player_id, feet_position(), 1 if push_x > 0.0 else -1)
	skidding = opposing

	_update_slide(input, can_control, on_floor, world)
	_update_horizontal(input, can_control, on_floor)

	# Holding jump early in the rise lowers gravity, so held jumps go higher.
	var hold_mult: float = 1.0
	if jump_hold_left > 0:
		if input.jump_held and velocity.y < 0.0:
			hold_mult = tuning.jump_hold_gravity_mult
			jump_hold_left -= 1
		else:
			jump_hold_left = 0
	_apply_gravity(hold_mult)

	# Wall slide: holding into a wall while falling caps the fall speed.
	wall_sliding = can_control and not on_floor and on_wall_air and velocity.y > 0.0 \
		and input.move.x * wall_dir >= tuning.wall_slide_input_threshold
	if wall_sliding:
		velocity.y = minf(velocity.y, tuning.wall_slide_max_speed)
		air_kicks_left = tuning.air_kicks  # touching a wall refills the air kick

	# Jump (buffer + coyote) and variable height.
	if can_control and jump_buffer_left > 0 and coyote_left > 0:
		velocity.y = -tuning.jump_velocity
		jump_buffer_left = 0
		coyote_left = 0
		jump_cut_armed = true
		jump_hold_left = tuning.jump_hold_ticks
		stick_aim_left = tuning.jump_stick_aim_ticks
		world.player_jumped.emit(player_id, feet_position())
	elif can_control and jump_buffer_left > 0 and not on_floor and wall_coyote_left > 0 and wall_dir != 0:
		# Wall jump: 45 degrees up and away from the wall. Soon after impact it's a
		# perfect bounce that gives back all the speed the player hit the wall with.
		var speed: float = tuning.wall_jump_speed
		var perfect: bool = wall_bounce_left > 0 and wall_impact_speed > speed
		if perfect:
			speed = wall_impact_speed
		velocity = Vector2(-wall_dir, -1.0).normalized() * speed
		wall_bounce_left = 0
		if perfect:
			world.player_wall_bounced.emit(player_id, global_position + Vector2(wall_dir * BODY_SIZE.x * 0.5, 0), -wall_dir, speed)
		jump_buffer_left = 0
		wall_coyote_left = 0
		wall_jump_lock_left = tuning.wall_jump_lock_ticks
		air_kicks_left = tuning.air_kicks  # wall jumps refill the air kick
		jump_cut_armed = false
		jump_hold_left = 0
		stick_aim_left = tuning.jump_stick_aim_ticks
		wall_sliding = false
		world.player_wall_jumped.emit(player_id, global_position + Vector2(wall_dir * BODY_SIZE.x * 0.5, 0), -wall_dir)
	elif can_control and input.jump_pressed and not on_floor and air_kicks_left > 0 and not _ground_near():
		# Mini air kick: a small upward push and a kick hitbox at the feet.
		air_kicks_left -= 1
		velocity += Vector2.UP.rotated(body_angle()) * tuning.air_kick_boost
		jump_buffer_left = 0
		jump_cut_armed = false
		jump_hold_left = 0
		kick_active_left = tuning.air_kick_active_ticks
		kick_hit_ids.clear()
		world.player_air_kicked.emit(player_id, kick_center(), Vector2.UP.rotated(body_angle()))
	if jump_cut_armed and velocity.y < 0.0 and not input.jump_held:
		velocity.y *= tuning.jump_cut_mult
		jump_cut_armed = false
	if velocity.y >= 0.0:
		jump_cut_armed = false


## Momentum-based horizontal motion. The player's push is a force that can only add speed
## up to max_run_speed (or brake against the motion); it never clamps faster motion down.
## Everything else is friction on the ground or drag in the air.
## Crouch/slide: holding down on the ground crouches, at any speed (standing still too).
## While crouched, input doesn't push and friction is slide_friction, so if you were
## moving it's a slide that keeps almost all momentum.
func _update_slide(input: PlayerInput, can_control: bool, on_floor: bool, world: GameWorld) -> void:
	var wants: bool = can_control and on_floor and input.move.y >= tuning.slide_input_threshold \
		and not _left_stick_aims(input)
	if wants and not sliding and absf(velocity.x) >= tuning.slide_min_speed:
		world.player_slid.emit(player_id, feet_position(), 1 if velocity.x > 0.0 else -1)
	sliding = wants


## 0..1: how built-up the run speed is.
func run_build_ratio() -> float:
	return clampf(float(run_build) / float(maxi(tuning.run_build_ticks, 1)), 0.0, 1.0)


## Running the same way on the ground builds speed; stopping, reversing or being blocked
## resets it. In the air it holds.
func _update_run_build(push: float, on_floor: bool) -> void:
	var dir: int = 0
	if absf(push) > 0.01:
		dir = 1 if push > 0.0 else -1
	if dir != 0 and dir != run_dir:
		run_dir = dir
		run_build = 0
		return
	if not on_floor:
		return
	if dir == 0 or absf(velocity.x) < 20.0:
		run_build = 0
		return
	run_build = mini(run_build + 1, tuning.run_build_ticks)


func _update_horizontal(input: PlayerInput, can_control: bool, on_floor: bool) -> void:
	var push: float = input.move.x * _action_move_mult() if can_control else 0.0
	if _left_stick_aims(input) or sliding or wall_jump_lock_left > 0:
		push = 0.0  # stick is aiming / sliding: input doesn't push
	var running: bool = false  # actively pushing at or below run speed
	_update_run_build(push, on_floor)
	if absf(push) > 0.01:
		var dir: float = signf(push)
		var top: float = tuning.max_run_speed * absf(push) * (1.0 + tuning.run_speed_bonus * run_build_ratio())
		var along: float = velocity.x * dir  # speed in the push direction (negative = opposing)
		if along < top:
			var accel: float = tuning.ground_accel if on_floor else tuning.air_accel
			velocity.x = minf(along + accel * Tick.DT, top) * dir
			running = true

	if running:
		return
	if on_floor:
		var friction: float = tuning.ground_friction
		if roll_phase == RollPhase.ROLLING:
			friction = tuning.roll_ground_decel  # a rolling body slides more
		if sliding:
			friction = minf(friction, tuning.slide_friction)
		velocity.x = move_toward(velocity.x, 0.0, friction * Tick.DT)
	# No air drag: in the air, horizontal momentum is kept until something pushes on it.


func _apply_gravity(mult: float) -> void:
	var g: float = tuning.gravity * mult * (tuning.fall_gravity_mult if velocity.y > 0.0 else 1.0)
	if absf(velocity.y) < tuning.jump_apex_threshold:
		g *= tuning.jump_apex_gravity_mult  # snappier turnaround at the top of a jump
	velocity.y = minf(velocity.y + g * Tick.DT, tuning.max_fall_speed)


func _action_move_mult() -> float:
	var roll_mult: float = tuning.roll_recovery_move_mult if roll_phase == RollPhase.RECOVERY else 1.0
	return roll_mult * _hand_move_mult()


func _hand_move_mult() -> float:
	match action:
		Action.GRAB_WHIFF:
			return tuning.grab_whiff_move_mult
		Action.HOLDING:
			return tuning.holding_move_mult
	return 1.0


func _update_action(input: PlayerInput, world: GameWorld, can_control: bool) -> void:
	var threw_with_shoot: bool = false
	roll_buffer_left = _buffer(input.roll_pressed, roll_buffer_left)
	grab_buffer_left = _buffer(input.grab_pressed, grab_buffer_left)
	shoot_buffer_left = _buffer(input.shoot_pressed, shoot_buffer_left)
	match roll_phase:
		RollPhase.ROLLING:
			roll_progress_prev = roll_progress
			roll_progress += _roll_rate(world)
			if roll_progress >= tuning.roll_ticks:
				if tuning.roll_hold_chain and input.roll_held and not _floor:
					# Holding roll in mid-air: keep flipping into another loop.
					roll_progress -= tuning.roll_ticks
					roll_progress_prev -= tuning.roll_ticks
					roll_started_grounded = false  # later loops are pure flips (no dive)
				else:
					roll_phase = RollPhase.RECOVERY
					roll_recovery_left = float(tuning.roll_recovery_ticks)
		RollPhase.RECOVERY:
			roll_recovery_left -= _roll_rate(world)
			if roll_recovery_left <= 0.0:
				roll_phase = RollPhase.NONE
	match action:
		Action.GRAB_WHIFF:
			action_ticks -= 1
			if action_ticks <= 0:
				_set_action(Action.NONE, 0)
		Action.GRAB_ACTIVE:
			action_ticks -= 1
			if action_ticks <= 0:
				if tuning.grab_whiff_recovery_ticks > 0:
					_set_action(Action.GRAB_WHIFF, tuning.grab_whiff_recovery_ticks)
				else:
					_set_action(Action.NONE, 0)
		Action.HOLDING:
			action_ticks += 1
			var released: bool = action_ticks >= tuning.grab_min_hold_ticks and not input.grab_held
			if input.shoot_pressed or released or action_ticks >= tuning.grab_max_hold_ticks:
				world.projectiles.throw_held(self)
				held_projectile_id = -1
				_set_action(Action.NONE, 0)
				# No lockout: roll/shoot work this same tick (except the press that threw).
				threw_with_shoot = input.shoot_pressed
				if threw_with_shoot:
					shoot_buffer_left = 0
				grab_buffer_left = 0  # the release isn't a new grab

	if not can_control:
		return
	# Roll and grab are independent: either can start whatever the other is doing.
	if roll_phase == RollPhase.NONE and roll_buffer_left > 0 and _can_roll():
		roll_buffer_left = 0
		_start_roll(input, world)
	if action == Action.NONE and grab_buffer_left > 0:
		grab_buffer_left = 0
		_set_action(Action.GRAB_ACTIVE, tuning.grab_active_ticks)
	# Shooting works when idle and during a dodge roll (not while holding a catch, after a
	# missed grab or in roll recovery). Throwing the gun works at any time.
	var can_shoot: bool = (action == Action.NONE or action == Action.GRAB_ACTIVE) \
		and roll_phase != RollPhase.RECOVERY and not threw_with_shoot
	_update_weapon(input, world, can_shoot)


# ------------------------------------------------------------------ weapons

## The gun in HAND (null when unarmed or when fists / throwables are equipped).
func current_weapon() -> WeaponDef:
	if not gun_out():
		return null
	return Weapons.get_def(weapon_ids[weapon_index])


func current_weapon_id() -> int:
	return weapon_ids[weapon_index] if gun_out() else -1


## Carrying a gun at all (in hand or holstered).
func has_gun() -> bool:
	return not weapon_ids.is_empty()


## The gun is carried AND equipped.
func gun_out() -> bool:
	return equipped == Equip.GUN and not weapon_ids.is_empty()


## A grenade is in hand, ready to throw (-1 if not): the next one in `throwables`.
func throwable_in_hand() -> int:
	return throwables[0] if equipped == Equip.THROWABLE and not throwables.is_empty() else -1


## Carried grenades grouped by type: [Vector2i(type, count)], the type thrown next first,
## then the others in carry order.
func throwable_counts() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t: int in throwables:
		var found: bool = false
		for i: int in out.size():
			if out[i].x == t:
				out[i].y += 1
				found = true
				break
		if not found:
			out.append(Vector2i(t, 1))
	return out


## Adds a grenade. Returns false when already carrying MAX_THROWABLES.
func give_throwable(throwable_id: int) -> bool:
	if not Throwables.valid(throwable_id) or throwables.size() >= MAX_THROWABLES:
		return false
	throwables.append(throwable_id)
	return true


## Equips what a button asked for (ignored if there's nothing of that kind to equip).
func _equip(what: Equip) -> void:
	if what == equipped:
		if what == Equip.THROWABLE:
			_cycle_throwable()  # pressing it again switches grenade type
		return
	if (what == Equip.GUN and weapon_ids.is_empty()) or (what == Equip.THROWABLE and throwables.is_empty()):
		return
	equipped = what
	charge = 0
	shoot_buffer_left = 0


## A gun was just put in hand (picked up / swapped): hold it.
func equip_gun_now() -> void:
	if not weapon_ids.is_empty():
		equipped = Equip.GUN
		charge = 0


## Brings the next DIFFERENT grenade type to the front (the one thrown next), keeping the
## rest in order: [FRAG, FRAG, STICK] -> [STICK, FRAG, FRAG] -> [FRAG, FRAG, STICK].
func _cycle_throwable() -> void:
	if throwables.size() < 2:
		return
	var current: int = throwables[0]
	for i: int in throwables.size():
		throwables.push_back(throwables.pop_front())
		if throwables[0] != current:
			charge = 0
			return


## Falls back when the equipped thing is gone: no gun -> fists; out of grenades -> the
## gun if there is one, else fists.
func _validate_equip() -> void:
	if equipped == Equip.GUN and weapon_ids.is_empty():
		equipped = Equip.FISTS
	elif equipped == Equip.THROWABLE and throwables.is_empty():
		equipped = Equip.GUN if not weapon_ids.is_empty() else Equip.FISTS


## Adds a weapon to the inventory (full clips unless `ammo`/`clips` are given, e.g. for
## a dropped gun). Returns false if there is no free slot.
func give_weapon(weapon_id: int, ammo: int = -1, clips: int = -1) -> bool:
	var def: WeaponDef = Weapons.get_def(weapon_id)
	if def == null or weapon_ids.size() >= MAX_WEAPONS:
		return false
	weapon_ids.append(weapon_id)
	weapon_ammo.append(def.clip_size if ammo < 0 else ammo)
	weapon_clips.append(maxi(def.clips - 1, 0) if clips < 0 else clips)
	if weapon_ids.size() == 1:
		weapon_index = 0
	if equipped == Equip.FISTS:
		equipped = Equip.GUN  # a picked-up gun goes straight into empty hands
	return true


func reset_loadout(ids: Array[int], grenades: Array[int] = []) -> void:
	throwables.clear()
	for throwable_id: int in grenades:
		give_throwable(throwable_id)
	equipped = Equip.FISTS
	weapon_ids.clear()
	weapon_ammo.clear()
	weapon_clips.clear()
	weapon_index = 0
	reload_left = 0
	charge = 0
	for weapon_id: int in ids:
		give_weapon(weapon_id)
	# Spawn holding the gun; with no gun but grenades, a grenade.
	if weapon_ids.is_empty() and not throwables.is_empty():
		equipped = Equip.THROWABLE


## True when the gun in hand has no rounds and no clips left (only good for throwing).
func weapon_is_empty() -> bool:
	return gun_out() and weapon_ammo[weapon_index] <= 0 and weapon_clips[weapon_index] <= 0


func remove_current_weapon() -> void:
	weapon_ids.remove_at(weapon_index)
	weapon_ammo.remove_at(weapon_index)
	weapon_clips.remove_at(weapon_index)
	weapon_index = 0 if weapon_ids.is_empty() else weapon_index % weapon_ids.size()
	reload_left = 0
	charge = 0


## Switching, throwing, reloading, charging and firing the current weapon.
func _update_weapon(input: PlayerInput, world: GameWorld, can_act: bool) -> void:
	var before: Equip = equipped
	if input.equip_fists_pressed:
		_equip(Equip.FISTS)
	elif input.equip_gun_pressed:
		_equip(Equip.GUN)
	elif input.equip_throwable_pressed:
		_equip(Equip.THROWABLE)
	if input.throw_pressed and not weapon_ids.is_empty():
		# Throwing the gun is never blocked by rolling or grabbing, and works holstered too.
		world.throw_weapon(self, weapon_ids[weapon_index])
		remove_current_weapon()
	_validate_equip()
	if equipped != before:
		world.weapon_switched.emit(player_id)

	if equipped == Equip.FISTS:
		charge = 0
		# Fists: the shoot button punches.
		if can_act and shoot_cooldown_left == 0 and shoot_buffer_left > 0:
			shoot_buffer_left = 0
			shoot_cooldown_left = tuning.punch_cooldown_ticks
			world.punch(self)
		return
	if equipped == Equip.THROWABLE:
		# Grenade in hand: hold shoot to wind up (`charge`, up to throwable_charge_ticks),
		# release to throw (the fuse starts then). A tap throws uncharged.
		if not can_act or shoot_cooldown_left > 0:
			if not input.shoot_held:
				charge = 0
			return
		if input.shoot_held:
			charge = mini(charge + 1, tuning.throwable_charge_ticks)
			return
		if charge > 0 or shoot_buffer_left > 0:
			var wind_up: float = float(charge) / float(maxi(tuning.throwable_charge_ticks, 1))
			charge = 0
			shoot_buffer_left = 0
			shoot_cooldown_left = tuning.throwable_cooldown_ticks
			world.throw_grenade(self, throwables[0], wind_up)
			throwables.remove_at(0)
			_validate_equip()
		return

	var def: WeaponDef = current_weapon()
	# Empty clip: reload automatically if there is a spare clip.
	if weapon_ammo[weapon_index] <= 0:
		charge = 0
		if weapon_clips[weapon_index] > 0:
			if reload_left <= 0:
				reload_left = maxi(def.reload_ticks, 1)
				world.weapon_reload_started.emit(player_id)
			else:
				reload_left -= 1
				if reload_left <= 0:
					weapon_clips[weapon_index] -= 1
					weapon_ammo[weapon_index] = def.clip_size
		elif can_act and shoot_buffer_left > 0:
			shoot_buffer_left = 0
			world.weapon_dry_fired.emit(player_id)
		return

	if not can_act:
		# Busy (e.g. roll recovery, grabbing): a charge isn't cancelled. Holding keeps
		# charging; releasing a FULL charge fires it as soon as the player can act again;
		# releasing early cancels as usual. (Getting hit still cancels: see take_hit.)
		if def.charge_ticks > 0:
			if input.shoot_held:
				charge = mini(charge + 1, def.charge_ticks)
			elif charge < def.charge_ticks:
				charge = 0
		return
	if shoot_cooldown_left > 0:
		return
	if def.charge_ticks > 0:
		# Every shot must be charged: hold, then release once full.
		if input.shoot_held:
			charge = mini(charge + 1, def.charge_ticks)
			if def.fire_on_full_charge and charge >= def.charge_ticks:
				_fire(def, world)
		else:
			if charge >= def.charge_ticks:
				_fire(def, world)
			charge = 0
		shoot_buffer_left = 0
	elif shoot_buffer_left > 0 or (def.auto_fire and input.shoot_held):
		_fire(def, world)


func _fire(def: WeaponDef, world: GameWorld) -> void:
	var shot_dir: Vector2 = world.fire_weapon(self, weapon_ids[weapon_index])
	weapon_ammo[weapon_index] -= 1
	# Recoil: an impulse opposite to the shot (shoot down to fly up).
	var recoil: Vector2 = -shot_dir * def.recoil
	recoil.x *= _lateral_recoil_mult()
	velocity += recoil
	jump_cut_armed = false
	shoot_cooldown_left = def.cooldown_ticks
	shoot_buffer_left = 0
	charge = 0


## Sideways recoil shrinks the faster the player already moves sideways; vertical doesn't.
func _lateral_recoil_mult() -> float:
	if tuning.recoil_lateral_halving_speed <= 0.0:
		return 1.0
	return 1.0 / (1.0 + absf(velocity.x) / tuning.recoil_lateral_halving_speed)


## A press refills the buffer; otherwise it counts down.
func _buffer(pressed: bool, left: int) -> int:
	return tuning.action_buffer_ticks if pressed else maxi(left - 1, 0)


func _can_roll() -> bool:
	var air_ok: bool = tuning.air_rolls < 0 or air_rolls_left > 0  # < 0 = unlimited air rolls
	return roll_cooldown_left == 0 and (_floor or coyote_left > 0 or air_ok)


func _start_roll(input: PlayerInput, world: GameWorld) -> void:
	if sliding and absf(velocity.x) > 1.0:
		roll_dir = 1 if velocity.x > 0.0 else -1  # roll along the slide for extra speed
	elif absf(input.move.x) >= 0.3:
		roll_dir = 1 if input.move.x > 0.0 else -1
	else:
		roll_dir = facing
	var grounded: bool = _floor or coyote_left > 0
	roll_started_grounded = grounded
	if grounded:
		if signf(velocity.x) == roll_dir:
			velocity.x += roll_dir * tuning.roll_ground_boost
		else:
			velocity.x = roll_dir * tuning.roll_ground_boost
	else:
		air_rolls_left -= 1
	jump_cut_armed = false
	jump_hold_left = 0
	roll_cooldown_left = tuning.roll_cooldown_ticks
	roll_progress = 0.0
	roll_progress_prev = 0.0
	roll_phase = RollPhase.ROLLING
	world.player_rolled.emit(player_id, global_position, roll_dir)


func _set_action(new_action: Action, ticks: int) -> void:
	action = new_action
	action_ticks = ticks


# ------------------------------------------------- queries / events (from sim)

## Roll ticks advanced per sim tick. In slow motion the roll only partly slows:
## its real-time speed is lerp(time_scale, 1, roll_slowmo_resistance).
func _roll_rate(world: GameWorld) -> float:
	# Relative to normal speed, so the default 0.9x pace doesn't count as slow motion.
	var s: float = clampf(world.time_scale / maxf(world.normal_time_scale, 0.01), 0.01, 1.0)
	return lerpf(s, 1.0, tuning.roll_slowmo_resistance) / s


func is_invulnerable() -> bool:
	return invuln_left > 0


## The back shield only protects DURING a dodge roll (inside the roll_shield window).
func is_shield_active() -> bool:
	if not alive or roll_phase != RollPhase.ROLLING:
		return false
	return roll_progress >= tuning.roll_shield_from and roll_progress_prev < tuning.roll_shield_to


## Body rotation during a roll, in 45-degree steps. Used by BOTH the sprite and the
## shield collision, so what you see is exactly what blocks.
func roll_angle() -> float:
	return _angle_for_progress(roll_progress) if roll_phase == RollPhase.ROLLING else 0.0


func _angle_step(progress: float) -> int:
	return roundi(_spin_progress(progress) / float(maxi(tuning.roll_ticks, 1)) * 8.0)


## Ground roll: how far the spinning body (sprite AND shield collision) sits below its
## standing position (pixels, down). Simulation state only, so drawing and blocking match.
func roll_drop() -> float:
	if roll_phase != RollPhase.ROLLING or not was_on_floor:
		return 0.0
	var total: float = float(maxi(tuning.roll_ticks, 1))
	var amount: float = 1.0
	var lead: float = _dive_ticks()
	if lead > 0.0 and roll_progress < lead:
		amount = smoothstep(0.4, 1.0, roll_progress / lead)  # sinks over the end of the dive
	var out_start: float = total * (1.0 - clampf(tuning.roll_drop_out_fraction, 0.0, 1.0))
	if roll_progress > out_start:
		amount *= 1.0 - clampf((roll_progress - out_start) / maxf(total - out_start, 0.001), 0.0, 1.0)
	return tuning.roll_drop_px * amount


## Length of the dive that opens a ground roll (0 for air rolls).
func _dive_ticks() -> float:
	return float(tuning.roll_dive_ticks) if roll_started_grounded else 0.0


## How far the body has turned, in roll ticks (total = one full turn). Ground rolls tip
## forward by roll_dive_turn_degrees during the dive (eased: fast, then slowing), then spin
## the rest of the turn evenly.
func _spin_progress(progress: float) -> float:
	var lead: float = _dive_ticks()
	if lead <= 0.0:
		return progress
	var total: float = float(maxi(tuning.roll_ticks, 1))
	var dive_turn: float = clampf(tuning.roll_dive_turn_degrees / 360.0, 0.0, 1.0)
	if progress < lead:
		return dive_turn * _dive_ease(progress / lead) * total
	var rest: float = clampf((progress - lead) / maxf(total - lead, 1.0), 0.0, 1.0)
	return (dive_turn + (1.0 - dive_turn) * rest) * total


## Ease-out for the dive: starts fast, ends slow.
func _dive_ease(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), maxf(tuning.roll_dive_ease_power, 0.01))


func _angle_for_progress(progress: float) -> float:
	return roll_dir * _angle_step(progress) * (TAU / 8.0)


## Direction the shield faces (outward from the body), turning smoothly with the roll.
## A beam reflected by the shield leaves along this.
func shield_normal() -> Vector2:
	return Vector2(-facing, 0).rotated(body_angle())


## Shield rect in the player's unrotated local frame (on the back, opposite `facing`).
func shield_local_rect() -> Rect2:
	var center := Vector2(-facing * SHIELD_OFFSET, 0)
	return Rect2(center - SHIELD_SIZE * 0.5, SHIELD_SIZE).grow(tuning.shield_padding)


## Entry fraction [0, 1] where segment a->b (a projectile of `radius`) touches the
## rotated shield, or -1.0 if it misses.
## The shield is swept through every 45-degree step it passed during this tick, so a roll
## spinning fast (relative to the sim, in slow-mo) can't skip over a projectile.
func shield_segment_t(a: Vector2, b: Vector2, radius: float) -> float:
	var pivot: Vector2 = global_position + Vector2(0, roll_drop())
	var la: Vector2 = a - pivot
	var lb: Vector2 = b - pivot
	var rect: Rect2 = shield_local_rect().grow(radius)
	var best: float = -1.0
	for k: int in range(_angle_step(roll_progress_prev), _angle_step(roll_progress) + 1):
		var angle: float = roll_dir * k * (TAU / 8.0)
		var t: float = Collide.segment_rect_t(la.rotated(-angle), lb.rotated(-angle), rect)
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best


func is_grab_active() -> bool:
	return alive and action == Action.GRAB_ACTIVE and held_projectile_id == -1


func grab_center() -> Vector2:
	return global_position + aim * tuning.grab_offset


func hand_position() -> Vector2:
	return global_position + aim * tuning.hold_distance


## Damage hurtbox: smaller than the sprite, and shorter (anchored at the feet) while
## crouching/sliding.
func hurtbox() -> Rect2:
	var size: Vector2 = tuning.crouch_hurtbox_size if sliding else tuning.hurtbox_size
	if sliding and absf(velocity.x) < SLIDE_POSE_SPEED:
		size = tuning.crouch_still_hurtbox_size  # crouched still: smallest target
	if sliding:
		return Rect2(feet_position() - Vector2(size.x * 0.5, size.y), size)
	return Rect2(global_position - size * 0.5, size)


func on_grab_success(projectile_id: int) -> void:
	held_projectile_id = projectile_id
	_set_action(Action.HOLDING, 0)


## Applies damage + knockback. Returns true if this hit was lethal.
func take_hit(damage: int, dir: Vector2, attacker_id: int, knockback_mult: float = 1.0) -> bool:
	if not alive or is_invulnerable():
		return false
	health = maxi(health - damage, 0)
	last_attacker_id = attacker_id
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(-facing, 0)
	velocity = Vector2(d.x * tuning.knockback_speed, d.y * tuning.knockback_speed * 0.5 - tuning.knockback_lift) * knockback_mult
	hitstun_left = tuning.hitstun_ticks
	charge = 0
	invuln_left = maxi(invuln_left, tuning.hit_invuln_ticks)
	staggered = false
	kick_active_left = 0
	run_build = 0
	roll_buffer_left = 0
	grab_buffer_left = 0
	shoot_buffer_left = 0
	sliding = false
	wall_sliding = false
	wall_coyote_left = 0
	jump_cut_armed = false
	jump_hold_left = 0
	held_projectile_id = -1
	_set_action(Action.NONE, 0)
	roll_phase = RollPhase.NONE
	return health <= 0


func die() -> void:
	alive = false
	velocity = Vector2.ZERO
	respawn_left = tuning.respawn_ticks
	held_projectile_id = -1
	_set_action(Action.NONE, 0)
	roll_phase = RollPhase.NONE


func respawn(at: Vector2) -> void:
	position = at
	render_prev = at
	velocity = Vector2.ZERO
	health = tuning.max_health
	alive = true
	invuln_left = tuning.spawn_invuln_ticks
	hitstun_left = 0
	roll_cooldown_left = 0
	shoot_cooldown_left = 0
	jump_buffer_left = 0
	coyote_left = 0
	jump_cut_armed = false
	jump_hold_left = 0
	stick_aim_left = 0
	last_attacker_id = -1
	held_projectile_id = -1
	was_on_floor = false
	skidding = false
	sliding = false
	wall_sliding = false
	on_wall_air = false
	wall_coyote_left = 0
	wall_jump_lock_left = 0
	wall_bounce_left = 0
	air_kicks_left = 0
	kick_active_left = 0
	staggered = false
	run_build = 0
	roll_buffer_left = 0
	grab_buffer_left = 0
	shoot_buffer_left = 0
	_set_action(Action.NONE, 0)
	roll_phase = RollPhase.NONE


# ---------------------------------------------------------------- visuals only

func _build_visuals() -> void:
	_visual = Node2D.new()
	_visual.name = "Visual"
	add_child(_visual)

	sprite = Sprite2D.new()
	for anim: String in ANIM_FPS.keys():
		var frames: Array[Texture2D] = load_frames(ANIM_DIR.path_join(anim))
		if not frames.is_empty():
			_anims[anim] = frames
	var mat := ShaderMaterial.new()
	mat.shader = HIT_FLASH_SHADER
	if not _anims.has("idle"):
		_anims.clear()
		sprite.texture = _make_body_texture(color)
	else:
		# Hand-drawn art, shown as drawn; the player color goes on the armor (#00ffX0).
		for anim: String in _anims.keys():
			var tinted_frames: Array[Texture2D] = []
			for frame: Texture2D in _anims[anim]:
				tinted_frames.append(tinted(frame, color))
			_anims[anim] = tinted_frames
		sprite.texture = (_anims["idle"] as Array[Texture2D])[0]
	sprite.material = mat
	# Screen-space squash for the roll: scaled on this parent (pivot at the feet), so it
	# compresses vertically on screen whatever angle the sprite is rotated to.
	_roll_squash_root = Node2D.new()
	_roll_squash_root.position = Vector2(0, BODY_SIZE.y * 0.5)
	_visual.add_child(_roll_squash_root)
	sprite.position = Vector2(0, -BODY_SIZE.y * 0.5)
	_roll_squash_root.add_child(sprite)

	_shield_visual = Node2D.new()
	_shield_visual.material = FxResources.unshaded_material()
	_shield_visual.draw.connect(_draw_shield)
	sprite.add_child(_shield_visual)
	if not _anims.is_empty():
		var inside: Array[Texture2D] = load_frames(SHIELD_DIR.path_join("inside"))
		var outside: Array[Texture2D] = load_frames(SHIELD_DIR.path_join("outside"))
		if not inside.is_empty():
			_shield_back = Sprite2D.new()
			_shield_back.texture = tinted(inside[0], color)
			_shield_back.show_behind_parent = true  # strapped on the back: behind the body
			_shield_back.use_parent_material = true
			sprite.add_child(_shield_back)
		if not outside.is_empty():
			_shield_front = Sprite2D.new()
			_shield_front.texture = tinted(outside[0], color)
			_shield_front.use_parent_material = true
			_shield_front.visible = false
			sprite.add_child(_shield_front)

	var helmet: Texture2D = helmet_texture(Palette.player_helmet(player_id)) if not _anims.is_empty() else null
	if helmet != null:
		_helmet = Sprite2D.new()
		_helmet.texture = tinted(helmet, color)
		_helmet.centered = false
		_helmet.use_parent_material = true  # same hit flash as the body
		sprite.add_child(_helmet)

	if not _anims.is_empty() and ResourceLoader.exists(ARM_PATH):
		_arm_texture = tinted(arm_texture(), color)
		_arm_joint = joint_of(_arm_texture)
		_arm = Node2D.new()  # pivot at the shoulder joint
		_arm.use_parent_material = true
		_arm.visible = false
		sprite.add_child(_arm)
		_arm_upper = _arm_piece()
		_arm_stretch = _arm_piece()
		_arm_fist = _arm_piece()

	_overlay = Node2D.new()
	_overlay.material = FxResources.unshaded_material()
	_overlay.draw.connect(_draw_overlay)
	_visual.add_child(_overlay)

	_light = PointLight2D.new()
	_light.texture = FxResources.light_texture()
	_light.texture_scale = 1.3
	_light.energy = 0.55
	_light.color = color.lerp(Color.WHITE, 0.5)
	_visual.add_child(_light)


## Draw between the previous and current sim positions (alpha 0..1), so motion stays
## smooth at full speed and in slow motion. Visual only.
func apply_render_interpolation(alpha: float) -> void:
	_render_alpha = alpha
	if _visual != null:
		_visual.position = (render_prev - global_position) * (1.0 - alpha)
		# Charge cue: the whole body trembles harder as the charge builds.
		var def: WeaponDef = current_weapon()
		if alive and def != null and def.charge_ticks > 0 and charge > 0:
			var shake: float = float(charge) / float(def.charge_ticks)
			_visual.position += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake


## Picks and advances the hand-drawn animation for the current state (visual only).
##   roll: "dive" frames during a ground roll's dive, then the "roll" frame (spun by code)
##   run:  on the ground and moving; speed follows running speed, reversed when running
##         against the facing direction (aiming backward)
##   air:  airborne and not rolling (jumping, falling, kicks, wall slides)
##   idle: everything else (holds frame 1 when not standing still)
func _update_animation(delta: float) -> void:
	var anim: String = "idle"
	var frame: int = 0
	var dt: float = delta * _anim_speed
	if roll_phase == RollPhase.ROLLING and (_anims.has("dive") or _anims.has("roll")):
		var dive: float = _dive_ticks()
		if dive > 0.0 and roll_progress < dive and _anims.has("dive"):
			anim = "dive"
			frame = int(_dive_ease(roll_progress / dive) * _frame_count("dive"))
		elif _anims.has("roll"):
			anim = "roll"
			frame = int(roll_progress) % _frame_count("roll")
	elif alive and was_on_floor and sliding and _anims.has("short"):
		# Crouching / sliding: torso leans over (shorter frame; see ANIM_FEET_LIFT).
		anim = "short"
		_anim_time += dt * float(ANIM_FPS["short"])
		frame = int(_anim_time) % _frame_count("short")
	elif alive and not was_on_floor and _anims.has("air"):
		anim = "air"
		_anim_time += dt * float(ANIM_FPS["air"])
		frame = int(_anim_time) % _frame_count("air")
	elif alive and was_on_floor and not sliding and absf(velocity.x) >= 15.0 and _anims.has("run"):
		anim = "run"
		var speed_ratio: float = clampf(absf(velocity.x) / tuning.max_run_speed, 0.5, 1.8)
		_anim_time += dt * float(ANIM_FPS["run"]) * speed_ratio
		frame = int(_anim_time) % _frame_count("run")
		if signf(velocity.x) != float(facing):
			frame = _frame_count("run") - 1 - frame  # running backward
	elif alive and was_on_floor and not sliding and action == Action.NONE:
		_anim_time += dt * float(ANIM_FPS["idle"])
		frame = int(_anim_time) % _frame_count("idle")
	if anim != _anim_name:
		_anim_name = anim
		_anim_time = 0.0
	var frames: Array[Texture2D] = _anims[anim]
	_anim_frame = clampi(frame, 0, frames.size() - 1)
	sprite.texture = frames[_anim_frame]


## Keeps the helmet on top of the body frame, mirrored with it (visual only).
## Helmet follow-through: a damped spring pushed by the body's change in velocity, so
## the helmet lags behind on landings, jumps and sudden stops, then settles (visual only).
func _update_helmet_lag(delta: float) -> void:
	var dt: float = clampf(delta, 0.001, 1.0 / 30.0)
	var accel: Vector2 = (velocity - _prev_velocity) / dt
	_prev_velocity = velocity
	var force: Vector2 = -_helmet_lag * 420.0 - _helmet_lag_vel * 16.0 - accel * 0.12
	_helmet_lag_vel += force * dt
	_helmet_lag += _helmet_lag_vel * dt
	_helmet_lag = _helmet_lag.clamp(Vector2(-2, -3), Vector2(2, 3))
	if not alive:
		_helmet_lag = Vector2.ZERO
		_helmet_lag_vel = Vector2.ZERO


func _update_helmet() -> void:
	if _helmet == null:
		return
	_helmet.flip_h = sprite.flip_h
	var helmet_size: Vector2 = _helmet.texture.get_size()
	var at: Vector2 = helmet_position(sprite.texture.get_size(), helmet_size, sprite.flip_h)
	at.y += float(ANIM_HEAD_DROP.get(_anim_name, 0))  # shorter frames: the head sits lower
	# Pivot at the neck: bottom center of the helmet art (inside the 1 px padding).
	var neck := Vector2(helmet_size.x * 0.5, helmet_size.y - 1.0)
	_helmet.offset = -neck
	_helmet.position = at + neck
	if roll_phase != RollPhase.ROLLING:
		_helmet.position += _helmet_lag.round()  # follow-through: the head bobs behind the body
	# Look along the aim: its angle above/below horizontal, clamped, mirrored when facing left.
	var limit: float = deg_to_rad(HELMET_MAX_TILT_DEGREES)
	var pitch: float = clampf(atan2(aim.y, absf(aim.x)), -limit, limit)
	_helmet.rotation = pitch if not sprite.flip_h else -pitch


## Top-left of a (padded) helmet texture in the centered body sprite's local space.
static func helmet_position(body_size: Vector2, helmet_size: Vector2, flipped: bool) -> Vector2:
	# Both textures are padded by 1 px, so the paddings line up as-is.
	var left: float = float(HELMET_OFFSET.x) - body_size.x * 0.5
	if flipped:
		left = -left - helmet_size.x
	return Vector2(left, float(HELMET_OFFSET.y) - body_size.y * 0.5)


## Pins the arm's joint to the body frame's joint and points it at the aim (visual only).
## When punching, the arm telescopes: its last row above the fist stretches and the fist
## shoots out along the aim to the punch reach, then pulls back.
func _update_arm() -> void:
	if _arm == null:
		return
	var body_joint: Vector2i = joint_of(sprite.texture)
	_arm.visible = alive and body_joint.x >= 0 and _arm_joint.x >= 0
	if not _arm.visible:
		return
	var tex_size: Vector2 = sprite.texture.get_size()
	var at := Vector2(body_joint) + Vector2(0.5, 0.5) - tex_size * 0.5  # sprite is centered
	if sprite.flip_h:
		at.x = -at.x
	_arm.position = at
	# Drawn pointing down (+y), so subtract 90 degrees; cancel the body's own rotation.
	_arm.rotation = aim.angle() - PI * 0.5 - sprite.rotation

	var flip: bool = sprite.flip_h
	var arm_w: int = _arm_texture.get_width()
	var arm_h: int = _arm_texture.get_height()
	var jx: float = float(arm_w - 1 - _arm_joint.x) if flip else float(_arm_joint.x)
	var left: float = -jx - 0.5
	var top: float = -float(_arm_joint.y) - 0.5
	var fist_start: int = clampi(arm_h - 1 - ARM_FIST_ROWS, 1, arm_h - 1)
	# Punch: stretch so the fist reaches about punch_reach from the body center.
	var extra: float = 0.0
	if _punch_anim > 0.0 and current_weapon() == null:
		var arm_len: float = float(arm_h - 1) - float(_arm_joint.y) - 0.5
		var shoulder_along: float = at.rotated(sprite.rotation).dot(aim)  # shoulder's head start
		extra = roundf(maxf(tuning.punch_reach - arm_len - shoulder_along, 0.0) * _punch_anim)
	for piece: Sprite2D in [_arm_upper, _arm_stretch, _arm_fist]:
		piece.flip_h = flip
	_arm_upper.region_rect = Rect2(0, 0, arm_w, fist_start)
	_arm_upper.position = Vector2(left, top)
	# The row just above the fist fills the gap while the arm is extended.
	_arm_stretch.region_rect = Rect2(0, fist_start - 1, arm_w, 1)
	_arm_stretch.position = Vector2(left, top + fist_start - 1)
	_arm_stretch.scale = Vector2(1, 1.0 + extra)
	_arm_stretch.visible = extra > 0.0
	_arm_fist.region_rect = Rect2(0, fist_start, arm_w, arm_h - fist_start)
	_arm_fist.position = Vector2(left, top + fist_start + extra)


func _frame_count(anim: String) -> int:
	return maxi((_anims[anim] as Array[Texture2D]).size(), 1)


## Visual only: squash/stretch the sprite (e.g. (1.25, 0.75) = squashed flat).
func visual_squash(scale_xy: Vector2) -> void:
	_squash = scale_xy


## Visual only: play the punch animation.
func visual_punch() -> void:
	_punch_anim = 1.0


## Visual only: kick the gun back along the aim by `pixels`.
func visual_gun_kick(pixels: float) -> void:
	_gun_kick = pixels


## Visual only: dizzy stars circle the head for `seconds`.
func visual_dizzy(seconds: float) -> void:
	_dizzy_left = maxf(_dizzy_left, seconds)


## Visual only: the gun wobbles in the hand (just picked up).
func visual_gun_wobble() -> void:
	_gun_wobble = 1.0
	_wobble_time = 0.0


## Visual only: what the body looks like right now, as separate pieces for the death
## pop-apart. Each entry: {"tex", "region" (Rect2 in tex), "pos" (world center),
## "angle", "flip", "kind"}. Body frame split into torso + two legs, plus helmet and arm.
func visual_parts() -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	if sprite == null or sprite.texture == null:
		return parts
	var flip: bool = sprite.flip_h
	var xf: Transform2D = sprite.global_transform
	var tex: Texture2D = sprite.texture
	var size: Vector2 = tex.get_size()
	var split_y: float = roundf(size.y * 0.62)
	var regions: Array[Rect2] = [
		Rect2(0, 0, size.x, split_y),                                   # torso
		Rect2(0, split_y, roundf(size.x * 0.5), size.y - split_y),       # leg
		Rect2(roundf(size.x * 0.5), split_y, size.x - roundf(size.x * 0.5), size.y - split_y),
	]
	for r: Rect2 in regions:
		var local: Vector2 = r.get_center() - size * 0.5
		if flip:
			local.x = -local.x
		parts.append({"tex": tex, "region": r, "pos": xf * local, "angle": sprite.global_rotation, "flip": flip, "kind": "body"})
	if _helmet != null and _helmet.visible:
		var h_tex: Texture2D = _helmet.texture
		var h_center: Vector2 = _helmet.global_transform * (_helmet.offset + h_tex.get_size() * 0.5)
		parts.append({"tex": h_tex, "region": Rect2(Vector2.ZERO, h_tex.get_size()), "pos": h_center,
			"angle": _helmet.global_rotation, "flip": _helmet.flip_h, "kind": "helmet"})
	if _arm != null and _arm.visible and _arm_texture != null:
		var a_size: Vector2 = _arm_texture.get_size()
		var a_center: Vector2 = _arm.global_transform * Vector2(0, a_size.y * 0.5 - float(_arm_joint.y))
		parts.append({"tex": _arm_texture, "region": Rect2(Vector2.ZERO, a_size), "pos": a_center,
			"angle": _arm.global_rotation, "flip": sprite.flip_h, "kind": "arm"})
	return parts


func _process(delta: float) -> void:
	if sprite == null:
		return
	var settle: float = 1.0 - exp(-16.0 * delta)
	# Fast slide = sitting in the shield (sled). Crouch / slide use the "short" frames; the
	# old squash pose is only a fallback when there are none.
	var sledding: bool = alive and sliding and roll_phase != RollPhase.ROLLING \
		and absf(velocity.x) >= SLIDE_POSE_SPEED
	if sledding:
		_slide_dir = signf(velocity.x)
	_slide_blend = 1.0 if sledding else 0.0
	var crouch_squash: bool = alive and sliding and not _anims.has("short")
	var still_crouch: bool = alive and sliding and not sledding and _anims.has("short")
	var pose_target: Vector2 = Vector2.ONE
	if crouch_squash:
		pose_target = SLIDE_POSE
	elif still_crouch:
		pose_target = CROUCH_STILL_SQUASH  # hunkered down: a smaller target
	_squash = _squash.lerp(pose_target, settle)
	_gun_kick = lerpf(_gun_kick, 0.0, settle)
	_punch_anim = maxf(_punch_anim - delta * 7.0, 0.0)
	_dizzy_left = maxf(_dizzy_left - delta, 0.0)
	# Inventory popup: show it whenever the equipped slot or grenade type changes.
	var now_equipped := Vector2i(equipped, throwables[0] if not throwables.is_empty() else -1)
	if now_equipped != _inv_last:
		if _inv_last.x >= 0 and alive:
			_inv_show = INVENTORY_SHOW_SECONDS
		_inv_last = now_equipped
	_inv_show = maxf(_inv_show - delta, 0.0)
	_gun_wobble = maxf(_gun_wobble - delta * 2.2, 0.0)
	_wobble_time += delta
	_update_helmet_lag(delta)
	sprite.flip_h = facing < 0
	if not _anims.is_empty():
		_update_animation(delta)
	var pose: Vector2 = _squash
	if roll_phase == RollPhase.ROLLING and _anim_name == "dive" and _anim_frame < DIVE_STRETCH_FRAMES:
		pose *= DIVE_STRETCH  # spring up into the dive
	sprite.scale = pose
	# Keep the feet planted while squashed/stretched.
	sprite.position = Vector2(0, (1.0 - pose.y) * BODY_SIZE.y * 0.5 + roll_drop() - BODY_SIZE.y * 0.5
		+ float(ANIM_FEET_LIFT.get(_anim_name, 0)))  # frames drawn shorter: feet on the floor
	# Squashed a little vertically while rolling (after the dive's stretch frames).
	var squash_target: float = 0.0
	if alive and roll_phase == RollPhase.ROLLING and not (_anim_name == "dive" and _anim_frame < DIVE_STRETCH_FRAMES):
		squash_target = 1.0
	_roll_squash_amount = lerpf(_roll_squash_amount, squash_target, 1.0 - exp(-20.0 * delta))
	_roll_squash_root.scale = Vector2.ONE.lerp(ROLL_SQUASH, _roll_squash_amount)
	# Spin interpolated between ticks, still in 45-degree steps.
	if roll_phase == RollPhase.ROLLING:
		sprite.rotation = _angle_for_progress(lerpf(roll_progress_prev, roll_progress, _render_alpha))
		_lean = 0.0
	else:
		# Lean into the direction of travel: slight at run speed, more as speed builds.
		var full_speed: float = tuning.max_run_speed * (1.0 + tuning.run_speed_bonus)
		var target: float = clampf(velocity.x / maxf(full_speed, 1.0), -1.0, 1.0) \
			* deg_to_rad(tuning.run_max_lean_degrees)
		if not was_on_floor:
			target *= 0.5
		_lean = lerpf(_lean, target, 1.0 - exp(-12.0 * delta))
		sprite.rotation = _lean
	_update_helmet()
	_update_arm()
	var blink: bool = invuln_left > 0 and Engine.get_process_frames() % 8 < 4
	sprite.visible = alive and not blink
	_overlay.visible = alive
	_shield_visual.position = Vector2(-facing * SHIELD_OFFSET, 0)
	_shield_visual.queue_redraw()
	_update_shield_sprites()
	_light.visible = alive
	# Charge cue: the player's light swells with the charge.
	var charge_def: WeaponDef = current_weapon()
	var charge_ratio: float = 0.0
	if charge_def != null and charge_def.charge_ticks > 0:
		charge_ratio = float(charge) / float(charge_def.charge_ticks)
	_light.energy = 0.55 + 1.2 * charge_ratio
	_overlay.queue_redraw()


func _draw_overlay() -> void:
	if _inv_show > 0.0 and alive:
		_draw_inventory()
	# Player marker above the head: a small triangle + "P1".."P4" in the player's color.
	var marker := Vector2(0, -BODY_SIZE.y * 0.5 - 5.0)
	_overlay.draw_colored_polygon(PackedVector2Array([marker + Vector2(0, 2), marker + Vector2(-2, -1), marker + Vector2(2, -1)]), color)
	_overlay.draw_string(ThemeDB.fallback_font, marker + Vector2(-7, -3), Palette.player_label(player_id),
		HORIZONTAL_ALIGNMENT_CENTER, 14.0, 7, color)
	if staggered or _dizzy_left > 0.0:
		# Dizzy stars circling the head.
		var spin: float = Engine.get_process_frames() * 0.15
		for k: int in 3:
			var star: Vector2 = Vector2(0, -BODY_SIZE.y * 0.5 - 2.0) + Vector2(7, 0).rotated(spin + k * TAU / 3.0) * Vector2(1, 0.4)
			_overlay.draw_rect(Rect2(star.round() - Vector2.ONE, Vector2(2, 2)), Color(1, 0.9, 0.3))
	if kick_active_left > 0:
		# Kicking leg, pointing wherever the feet point (rotates with a roll).
		var foot: Vector2 = kick_center() - global_position
		_overlay.draw_line(foot * 0.3, foot, color.lerp(Color.WHITE, 0.5), 3.0)
		_overlay.draw_arc(foot, tuning.air_kick_radius, 0.0, TAU, 16, Color(1, 1, 1, 0.25), 1.0)
	var def: WeaponDef = current_weapon()
	var grenade: int = throwable_in_hand()
	if grenade >= 0:
		# Grenade in hand, held out along the aim; pulled back while winding up.
		var wind_up: float = float(charge) / float(maxi(tuning.throwable_charge_ticks, 1))
		# The stick points along the aim; the round frag stays upright.
		var grenade_angle: float = aim.angle() if grenade == Throwables.STICK else 0.0
		Throwables.draw(_overlay, grenade, (aim * lerpf(9.0, 4.0, wind_up)).round(), grenade_angle)
		if charge > 0:
			_overlay.draw_arc(Vector2.ZERO, 12.0, aim.angle() - PI * 0.5 * wind_up, aim.angle() + PI * 0.5 * wind_up,
				10, Color(1, 1, 1, 0.5 + 0.4 * wind_up), 1.0)
	elif def == null and (_arm == null or not _arm.visible):
		# Empty hand without a drawn arm: a fist that shoots out along the aim when punching.
		var fist: Vector2 = (aim * lerpf(6.0, tuning.punch_reach, _punch_anim)).round()
		if _punch_anim > 0.0:
			_overlay.draw_line(aim * 5.0, fist, Color(color, 0.6), 2.0)
		_overlay.draw_rect(Rect2(fist - Vector2(2, 2), Vector2(4, 4)), color.lerp(Color.WHITE, 0.4 + 0.6 * _punch_anim))
	if def != null:
		var gun_from: Vector2 = aim * (5.0 - _gun_kick)
		# Just picked up: the gun wobbles in the hand and settles.
		var gun_dir: Vector2 = aim.rotated(sin(_wobble_time * 28.0) * 0.5 * _gun_wobble * _gun_wobble)
		Weapons.draw_gun(_overlay, current_weapon_id(), gun_from, gun_dir, 0.35 if weapon_is_empty() else 1.0,
			Vector2.ONE * (1.0 + 0.35 * _gun_wobble * _gun_wobble))
		var tip: Vector2 = gun_from + Weapons.visual_muzzle(current_weapon_id(), aim)
		if def.charge_ticks > 0 and charge > 0:
			# Charge cue: a glow at the muzzle that grows, then snaps white when ready.
			var ratio: float = float(charge) / float(def.charge_ticks)
			var is_full: bool = charge >= def.charge_ticks
			# The glow grows to exactly the size of the ball it is about to fire.
			_overlay.draw_circle(tip, lerpf(1.0, def.shot_radius, ratio), Color(1, 1, 1, 0.95) if is_full else Color(def.color, 0.4 + 0.5 * ratio))
			if is_full:
				_overlay.draw_arc(tip, def.shot_radius + 2.0, 0.0, TAU, 16, Color(1, 1, 1, 0.8), 1.0)
		if reload_left > 0 and def.reload_ticks > 0:
			# Reload cue: an arc above the head that fills up.
			var done: float = 1.0 - float(reload_left) / float(def.reload_ticks)
			_overlay.draw_arc(Vector2(0, -14), 3.0, -PI * 0.5, -PI * 0.5 + TAU * done, 12, Color(1, 1, 1, 0.8), 1.0)
	_overlay.draw_rect(Rect2((aim * 40.0).round() - Vector2.ONE, Vector2(2, 2)), color)
	match action:
		Action.GRAB_ACTIVE:
			_overlay.draw_arc(aim * tuning.grab_offset, tuning.grab_radius, 0.0, TAU, 20, Color(1, 0.9, 0.3, 0.9), 1.0)
		Action.GRAB_WHIFF:
			_overlay.draw_arc(aim * tuning.grab_offset, tuning.grab_radius, 0.0, TAU, 20, Color(1, 0.25, 0.2, 0.4), 1.0)


## Inventory popup above the head (after a swap), small and faded: melee up-left (fists for
## now), the gun in the middle, grenades up-right (next one + how many). The equipped slot
## is brighter, with a little bracket under it. Fades out at the end.
func _draw_inventory() -> void:
	var fade: float = clampf(_inv_show / 0.35, 0.0, 1.0)
	var base := Vector2(0, -BODY_SIZE.y * 0.5 - 18.0)
	var slots: Array[Vector2] = [base + Vector2(-17, -3), base, base + Vector2(17, -3)]
	var selected: int = [Equip.FISTS, Equip.GUN, Equip.THROWABLE].find(equipped)
	for i: int in 3:
		var at: Vector2 = slots[i].round()
		var on: bool = i == selected
		var a: float = fade * (0.9 if on else 0.35)
		match i:
			0:  # melee: a fist
				_overlay.draw_rect(Rect2(at - Vector2(3, 3), Vector2(6, 6)), Color(0.08, 0.06, 0.1, a))
				_overlay.draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), Color(color.lerp(Color.WHITE, 0.4), a))
				_overlay.draw_rect(Rect2(at + Vector2(-2, -2), Vector2(4, 1)), Color(1, 1, 1, a * 0.7))
			1:  # gun
				if weapon_ids.is_empty():
					_overlay.draw_rect(Rect2(at - Vector2(3, 0), Vector2(6, 1)), Color(1, 1, 1, a))  # empty slot
				else:
					var gun: int = weapon_ids[weapon_index]
					var length: float = Weapons.visual_length(gun) * 0.75
					Weapons.draw_gun(_overlay, gun, at + Vector2(-length * 0.5, 3), Vector2.RIGHT, a, Vector2(0.75, 0.75))
			2:  # grenades
				if throwables.is_empty():
					_overlay.draw_rect(Rect2(at - Vector2(3, 0), Vector2(6, 1)), Color(1, 1, 1, a))
				else:
					# One icon + count per grenade TYPE, the next-to-throw type first (and
					# brightest), the others to its right, fainter.
					var x: float = 0.0
					for entry: Vector2i in throwable_counts():
						var ta: float = a if entry.x == throwables[0] else a * 0.6
						Throwables.draw(_overlay, entry.x, at + Vector2(x, 0), 0.0, false, ta, Vector2(0.75, 0.75))
						PixelText.draw_on(_overlay, at + Vector2(x + 7, 1), "%d" % entry.y, Color(1, 1, 1, ta))
						x += 18.0
		if on:
			_overlay.draw_rect(Rect2(at + Vector2(-3, 6), Vector2(7, 1)), Color(color, fade))


## The shield strapped to the player's back (rotates with the sprite during a roll).
## Hand-drawn shield: inside on the back normally; during a roll the outside face, squished
## horizontally, over the back of the body (where the shield collision is), brightened
## while it's actually blocking. Children of the sprite, so they spin with the roll.
func _update_shield_sprites() -> void:
	var back_side: float = 1.0 if sprite.flip_h else -1.0  # facing right -> back is left
	var rolling: bool = roll_phase == RollPhase.ROLLING
	# Sliding: the shield's outside face lies flat under the knight, drawn in front of the
	# legs, so they sit in it like a sled.
	var sled: bool = _slide_blend > 0.5 and not rolling
	if _shield_back != null:
		_shield_back.visible = (not rolling and not sled) or _shield_front == null
		_shield_back.flip_h = sprite.flip_h
		_shield_back.position = Vector2(back_side * SHIELD_BACK_OFFSET.x, SHIELD_BACK_OFFSET.y)
		_shield_back.scale = Vector2(1.0, SHIELD_STRETCH)
	if _shield_front != null:
		_shield_front.visible = rolling or sled
		_shield_front.flip_h = sprite.flip_h
		if sled:
			_shield_front.position = Vector2(back_side * SLIDE_SHIELD_POS.x, SLIDE_SHIELD_POS.y)
			_shield_front.scale = SLIDE_SHIELD_SCALE
			_shield_front.rotation = PI * 0.5  # turned flat
		else:
			_shield_front.position = Vector2(back_side * SHIELD_FRONT_OFFSET, 0)
			_shield_front.scale = Vector2(SHIELD_FRONT_SQUISH, SHIELD_STRETCH)
			_shield_front.rotation = 0.0
		var glow: float = 1.35 if is_shield_active() else 1.0
		_shield_front.modulate = Color(glow, glow, glow)


func _draw_shield() -> void:
	if _shield_back != null or _shield_front != null:
		return  # hand-drawn shield in use
	var active: bool = is_shield_active()
	var r := Rect2(-SHIELD_SIZE * 0.5, SHIELD_SIZE)
	_shield_visual.draw_rect(r, Color(0.85, 0.92, 1.0) if active else Color(0.5, 0.53, 0.6))
	_shield_visual.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), Color(1, 1, 1) if active else Color(0.75, 0.78, 0.85))
	_shield_visual.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), Color(0.3, 0.32, 0.4))


## Loads every PNG in `dir` as animation frames, sorted by file name (e.g. Pixelorama's
## name_0001.png, name_0002.png, ...). Works in exported builds too (.import/.remap).
## Frames are cached per folder so all players share them.
static var _frame_cache: Dictionary = {}
## Padded texture -> joint pixel (Vector2i, in the padded texture), for frames that have one.
static var _joints: Dictionary = {}
## "frame id|color" -> armor-tinted copy (see `tinted`).
static var _tint_cache: Dictionary = {}

static func load_frames(dir: String) -> Array[Texture2D]:
	if _frame_cache.has(dir):
		return _frame_cache[dir]
	var frames: Array[Texture2D] = []
	var names: PackedStringArray = []
	for file: String in DirAccess.get_files_at(dir):
		var name_only: String = file.trim_suffix(".import").trim_suffix(".remap")
		if name_only.get_extension().to_lower() == "png" and not names.has(name_only):
			names.append(name_only)
	names.sort()
	for file: String in names:
		var tex: Texture2D = load(dir.path_join(file))
		if tex != null:
			frames.append(_padded(tex))
	_frame_cache[dir] = frames
	return frames


## Copy of `tex` with a 1 px transparent border, so the player-color outline has room
## even where the art touches the frame edge. (The sprite is centered, so this doesn't
## move the art.)
static func _padded(tex: Texture2D) -> Texture2D:
	var src: Image = tex.get_image()
	if src == null:
		return tex
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var out := Image.create_empty(src.get_width() + 2, src.get_height() + 2, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	out.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(1, 1))
	# The #00ff00 joint pixel: remember where it is, then paint it the joint color.
	var joint := Vector2i(-1, -1)
	for y: int in out.get_height():
		for x: int in out.get_width():
			var c: Color = out.get_pixel(x, y)
			if c.a > 0.5 and c.is_equal_approx(JOINT_MARKER):
				joint = Vector2i(x, y)
				out.set_pixel(x, y, JOINT_COLOR)
	var result: ImageTexture = ImageTexture.create_from_image(out)
	if joint.x >= 0:
		_joints[result] = joint
	return result


## Visual only: re-dress this knight in a new color / helmet without rebuilding it (the
## hub's wardrobe uses this so the change shows instantly).
func apply_look(new_color: Color, helmet_name: String) -> void:
	color = new_color
	if _light != null:
		_light.color = color.lerp(Color.WHITE, 0.5)
	if _anims.is_empty():
		if sprite != null:
			sprite.texture = _make_body_texture(color)
		return
	for anim: String in _anims.keys():
		var tinted_frames: Array[Texture2D] = []
		for frame: Texture2D in load_frames(ANIM_DIR.path_join(anim)):
			tinted_frames.append(tinted(frame, color))
		_anims[anim] = tinted_frames
	var frames: Array[Texture2D] = _anims.get(_anim_name, _anims["idle"])
	sprite.texture = frames[clampi(_anim_frame, 0, frames.size() - 1)]
	var inside: Array[Texture2D] = load_frames(SHIELD_DIR.path_join("inside"))
	var outside: Array[Texture2D] = load_frames(SHIELD_DIR.path_join("outside"))
	if _shield_back != null and not inside.is_empty():
		_shield_back.texture = tinted(inside[0], color)
	if _shield_front != null and not outside.is_empty():
		_shield_front.texture = tinted(outside[0], color)
	var helmet: Texture2D = helmet_texture(helmet_name)
	if _helmet != null and helmet != null:
		_helmet.texture = tinted(helmet, color)
	if _arm != null:
		_arm_texture = tinted(arm_texture(), color)
		for piece: Sprite2D in [_arm_upper, _arm_stretch, _arm_fist]:
			piece.texture = _arm_texture


func _arm_piece() -> Sprite2D:
	var piece := Sprite2D.new()
	piece.texture = _arm_texture
	piece.centered = false
	piece.region_enabled = true
	piece.use_parent_material = true  # same outline + hit flash as the body
	_arm.add_child(piece)
	return piece


## The arm drawing (padded, joint recorded), or null if there is none.
static func arm_texture() -> Texture2D:
	if not ResourceLoader.exists(ARM_PATH):
		return null
	if not _frame_cache.has(ARM_PATH):
		_frame_cache[ARM_PATH] = _padded(load(ARM_PATH) as Texture2D)
	return _frame_cache[ARM_PATH]


## Helmet drawing `helmet_name` (the first PNG in helmets/<name>/, padded). Falls back to
## DEFAULT_HELMET, then to any helmet; null if there are none.
static func helmet_texture(helmet_name: String) -> Texture2D:
	for candidate: String in [helmet_name, DEFAULT_HELMET]:
		var frames: Array[Texture2D] = load_frames(HELMET_DIR.path_join(candidate))
		if not frames.is_empty():
			return frames[0]
	var names: PackedStringArray = helmet_names()
	if names.is_empty():
		return null
	return load_frames(HELMET_DIR.path_join(names[0]))[0]


## Every helmet that can be picked: the sub-folders of HELMET_DIR that hold a PNG, sorted,
## DEFAULT_HELMET first.
static func helmet_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for dir_name: String in DirAccess.get_directories_at(HELMET_DIR):
		if not load_frames(HELMET_DIR.path_join(dir_name)).is_empty():
			names.append(dir_name)
	names.sort()
	var at: int = names.find(DEFAULT_HELMET)
	if at > 0:
		names.remove_at(at)
		names.insert(0, DEFAULT_HELMET)
	return names


## Copy of a loaded frame with its armor pixels (#00ffX0) in shades of `col`. Cached per
## frame + color; keeps the frame's joint.
static func tinted(tex: Texture2D, col: Color) -> Texture2D:
	var key: String = "%d|%s" % [tex.get_instance_id(), col.to_html()]
	if _tint_cache.has(key):
		return _tint_cache[key]
	var img: Image = tex.get_image()
	var result: Texture2D = tex
	if img != null:
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		var changed: bool = false
		for y: int in img.get_height():
			for x: int in img.get_width():
				var c: Color = img.get_pixel(x, y)
				if c.a < 0.5 or c.r8 != 0 or c.g8 != 255 or c.b8 == 0 or c.b8 % 16 != 0:
					continue
				var shade: Color = armor_shade(col, c.b8 >> 4)
				shade.a = c.a
				img.set_pixel(x, y, shade)
				changed = true
		if changed:
			result = ImageTexture.create_from_image(img)
			if _joints.has(tex):
				_joints[result] = _joints[tex]
	_tint_cache[key] = result
	return result


## Armor shade `level` (1 = lightest .. 15 = darkest; 8 = `base` itself).
static func armor_shade(base: Color, level: int) -> Color:
	var t: float = float(clampi(level, 1, 15) - 1) / 14.0
	if t < 0.5:
		return base.lerp(Color.WHITE, ARMOR_LIGHT).lerp(base, t * 2.0)
	return base.lerp(base.lerp(Color.BLACK, ARMOR_DARK), (t - 0.5) * 2.0)


## Joint pixel of a loaded frame (padded texture coords), or (-1, -1) if it has none.
static func joint_of(tex: Texture2D) -> Vector2i:
	return _joints.get(tex, Vector2i(-1, -1))


## 20x32 placeholder character, drawn pixel by pixel (faces right; flipped for left):
## dark outline, a head with a visor, a torso with a belt, and two legs.
static func _make_body_texture(c: Color) -> ImageTexture:
	var w: int = int(BODY_SIZE.x)
	var h: int = int(BODY_SIZE.y)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var dark: Color = c.darkened(0.55)
	var shade: Color = c.darkened(0.25)
	var light: Color = c.lightened(0.25)
	var visor := Color(0.85, 0.95, 1.0)
	var visor_dark := Color(0.15, 0.17, 0.25)
	# Head (rows 0-11), torso (12-23), legs (24-31).
	_fill(img, Rect2i(4, 0, 12, 12), c)
	_fill(img, Rect2i(3, 12, 14, 12), c)
	_fill(img, Rect2i(4, 24, 5, 8), shade)
	_fill(img, Rect2i(11, 24, 5, 8), shade)
	# Shading and details.
	_fill(img, Rect2i(5, 1, 10, 2), light)          # head highlight
	_fill(img, Rect2i(9, 4, 7, 4), visor_dark)      # visor frame
	_fill(img, Rect2i(10, 5, 6, 2), visor)          # visor glass
	_fill(img, Rect2i(4, 13, 3, 9), light)          # chest highlight
	_fill(img, Rect2i(3, 21, 14, 2), dark)          # belt
	_fill(img, Rect2i(9, 21, 2, 2), Color(0.95, 0.85, 0.4))  # buckle
	_fill(img, Rect2i(4, 30, 6, 2), dark)           # boots
	_fill(img, Rect2i(11, 30, 6, 2), dark)
	# 1 px dark outline around every filled pixel.
	var outline: Array[Vector2i] = []
	for y: int in h:
		for x: int in w:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = Vector2i(x, y) + o
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and img.get_pixelv(n).a > 0.0:
					outline.append(Vector2i(x, y))
					break
	for px: Vector2i in outline:
		img.set_pixelv(px, dark)
	return ImageTexture.create_from_image(img)


static func _fill(img: Image, r: Rect2i, col: Color) -> void:
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, col)
