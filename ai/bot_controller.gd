class_name BotController
extends RefCounted
## Debug AI opponent. Every tick it looks at the world and produces a PlayerInput, the same
## way a human on a controller would. It never writes simulation state, so the rules apply
## to it exactly like to a player (and it stays compatible with replays/rollback).
##
## Behaviour: keeps a preferred distance and strafes, shoots in bursts when it has line of
## sight, jumps over walls and toward higher targets, recoil-climbs (shoots down) to reach
## targets above, reacts to incoming shots by rolling its back shield into them or grabbing
## them, and throws caught shots back.

enum Plan { NONE, IGNORE, REFLECT, GRAB }

## Ticks between noticing an incoming shot and reacting (higher = easier).
var reaction_ticks: int = 6
## Chance to try to defend against an incoming shot at all.
var defend_chance: float = 0.75
## When defending: chance to roll the shield into the shot (otherwise try to grab it).
var reflect_chance: float = 0.6
## Random aim error either side, in degrees.
var aim_error_degrees: float = 7.0
## Aim tracking lag: each tick the bot's idea of where the target is moves this fraction
## of the way to the real position, so fast-moving targets can out-run its aim.
var aim_tracking: float = 0.12
## Beam (hitscan) wind-up: after getting a clear shot, wait this many ticks before firing,
## plus extra aim error, so beam shots can be dodged and aren't frame-perfect.
var beam_windup_min: int = 22
var beam_windup_max: int = 48
var beam_extra_error_degrees: float = 6.0
## Punch reaction: after the target comes into reach, wait this many ticks before swinging,
## and sometimes hesitate.
var punch_reaction_min: int = 10
var punch_reaction_max: int = 26
var punch_hesitate_chance: float = 0.3
## Distance the bot tries to keep from its target.
var preferred_distance: float = 150.0
## Ticks of firing per burst, and the pause range between bursts.
var burst_ticks: int = 20
var burst_pause_min: int = 30
var burst_pause_max: int = 80
## Roll this many ticks before predicted impact (shield starts on the back).
var reflect_lead_ticks: float = 3.0

var _rng := RandomNumberGenerator.new()
var _prev_held: int = 0
var _aim_error: float = 0.0
var _aim_error_until: int = 0
var _strafe_dir: int = 1
var _strafe_until: int = 0
var _burst_until: int = 0
var _pause_until: int = 0
var _jump_hold_until: int = 0
var _plan: Plan = Plan.NONE
var _plan_projectile: int = -1
var _plan_tick: int = 0
var _threat_impact_ticks: float = INF
var _weapon_action_tick: int = -100
var _tracked_target: Vector2 = Vector2.INF
var _beam_ready_tick: int = -1
var _punch_ready_tick: int = -1


func _init(seed_value: int = 4242) -> void:
	_rng.seed = seed_value


func think(world: GameWorld, me: Player) -> PlayerInput:
	var t: int = world.tick
	var target: Player = _target(world, me)
	if not me.alive or target == null:
		return _finish(Vector2(me.facing, 0), 0.0, 0)
	var me_pos: Vector2 = me.global_position
	var to_target: Vector2 = target.global_position - me_pos
	var dist: float = to_target.length()
	var held: int = 0

	# --- Aim at the target, with a little wobble.
	if t >= _aim_error_until:
		_aim_error = deg_to_rad(_rng.randf_range(-aim_error_degrees, aim_error_degrees))
		_aim_error_until = t + _rng.randi_range(15, 40)
	# Aim at where the bot THINKS the target is (lags behind a moving target).
	if _tracked_target == Vector2.INF:
		_tracked_target = target.global_position
	_tracked_target = _tracked_target.lerp(target.global_position, aim_tracking)
	var to_tracked: Vector2 = _tracked_target - me_pos
	var aim: Vector2 = to_tracked.normalized().rotated(_aim_error) if to_tracked.length() > 1.0 else Vector2(me.facing, 0)

	# --- Movement: keep the preferred distance, strafe in between.
	var side: float = signf(to_target.x) if absf(to_target.x) > 1.0 else 1.0
	var move_x: float
	if dist > preferred_distance + 50.0:
		move_x = side
	elif dist < preferred_distance - 50.0:
		move_x = -side
	else:
		if t >= _strafe_until:
			if _rng.randf() < 0.6:
				_strafe_dir = -_strafe_dir
			_strafe_until = t + _rng.randi_range(30, 90)
		move_x = _strafe_dir

	# --- Jumping: over walls, toward targets above, and the odd random hop.
	var on_floor: bool = me.is_on_floor()
	var want_jump: bool = false
	if on_floor and me.is_on_wall():
		want_jump = true
	elif on_floor and to_target.y < -40.0 and _rng.randf() < 0.05:
		want_jump = true
	elif on_floor and _rng.randf() < 0.008:
		want_jump = true
	if want_jump and t >= _jump_hold_until:
		_jump_hold_until = t + _rng.randi_range(6, 16)
	if t < _jump_hold_until:
		held |= PlayerInput.JUMP

	# --- Holding a caught shot: let go of grab (throws it) while aiming at the target.
	if me.action == Player.Action.HOLDING:
		return _finish(to_target, move_x, held)

	# --- Incoming shots: reflect with the roll shield, or grab.
	var threat: Projectile = _find_threat(world, me)
	if threat == null:
		_plan_projectile = -1
		_plan = Plan.NONE
	else:
		if threat.id != _plan_projectile:
			_plan_projectile = threat.id
			_plan_tick = t
			if _rng.randf() >= defend_chance:
				_plan = Plan.IGNORE
			elif _rng.randf() < reflect_chance:
				_plan = Plan.REFLECT
			else:
				_plan = Plan.GRAB
		if t - _plan_tick >= reaction_ticks and _plan != Plan.IGNORE:
			var away_from_shot: Vector2 = (me_pos - threat.position).normalized()
			if _plan == Plan.REFLECT:
				# Face away so the back shield points at the shot, then roll into it.
				if _threat_impact_ticks <= reflect_lead_ticks and me.roll_phase == Player.RollPhase.NONE:
					held |= PlayerInput.ROLL
				return _finish(away_from_shot, 0.0, held)
			# Grab is a single-tick check: press when the shot will be in reach next tick.
			var reach: float = me.tuning.grab_radius + threat.radius + threat.velocity.length() * Tick.DT
			var grab_center: Vector2 = me_pos - away_from_shot * me.tuning.grab_offset
			if me.action == Player.Action.NONE and threat.position.distance_to(grab_center) <= reach:
				held |= PlayerInput.GRAB
			return _finish(-away_from_shot, move_x, held)

	# --- Weapons: fetch one if unarmed; switch away from or throw empty guns.
	var def: WeaponDef = me.current_weapon()
	if def == null:
		if me.has_gun():
			# Gun is holstered: get it back out.
			return _finish(aim, move_x, held | PlayerInput.EQUIP_GUN)
		var close: bool = dist < me.tuning.punch_reach + 8.0
		if not me.throwables.is_empty() and not close:
			# No gun but grenades: equip them and lob one when the target is in range.
			if me.equipped != Player.Equip.THROWABLE:
				held |= PlayerInput.EQUIP_THROWABLE
			elif dist > 60.0 and dist < 190.0 and t - _weapon_action_tick > 50 \
					and me.roll_phase == Player.RollPhase.NONE:
				# Grenades only go far when thrown mid-roll: roll and throw on the same tick.
				_weapon_action_tick = t
				aim = (to_target + Vector2(0, -dist * 0.35)).normalized()
				held |= PlayerInput.SHOOT | PlayerInput.ROLL
		elif close and me.equipped != Player.Equip.FISTS:
			held |= PlayerInput.EQUIP_FISTS  # too close for grenades: fists
		# Unarmed: punch if the target is in reach (after a human-ish reaction delay),
		# otherwise go fetch a gun.
		if close and me.equipped == Player.Equip.FISTS:
			if _punch_ready_tick < 0:
				_punch_ready_tick = t + _rng.randi_range(punch_reaction_min, punch_reaction_max)
			elif t >= _punch_ready_tick:
				if _rng.randf() >= punch_hesitate_chance:
					held |= PlayerInput.SHOOT
				_punch_ready_tick = t + _rng.randi_range(punch_reaction_min, punch_reaction_max)
		else:
			_punch_ready_tick = -1
		var pickup: Vector2 = world.pickups.nearest_available(me_pos)
		if pickup != Vector2.INF:
			move_x = signf(pickup.x - me_pos.x) if absf(pickup.x - me_pos.x) > 4.0 else 0.0
			if on_floor and pickup.y < me_pos.y - 20.0 and t >= _jump_hold_until:
				_jump_hold_until = t + 14
				held |= PlayerInput.JUMP
		return _finish(aim, move_x, held)
	if me.weapon_is_empty():
		if t - _weapon_action_tick > 20:
			_weapon_action_tick = t
			# Lob the empty gun at the target (aim a bit high for the arc).
			aim = (to_target + Vector2(0, -dist * 0.3)).normalized()
			held |= PlayerInput.THROW
		return _finish(aim, move_x, held)
	var has_los: bool = world.projectiles.raycast_world(me_pos, target.global_position).is_empty()
	if def.charge_ticks > 0:
		# Charge weapon: hold until full, then release once there is a clear shot.
		if me.charge < def.charge_ticks or not has_los:
			held |= PlayerInput.SHOOT
		return _finish(aim, move_x, held)

	# --- Recoil climb: shoot straight down to reach targets well above.
	var climbing: bool = not on_floor and to_target.y < -70.0 and me.velocity.y > -150.0
	if climbing:
		return _finish(Vector2.DOWN, move_x, held | PlayerInput.SHOOT)

	# --- Beam (instant hit): wind up after getting a clear shot, then fire once, with
	# extra aim error, so it's dodgeable.
	if def.hitscan:
		if not has_los:
			_beam_ready_tick = -1
		elif _beam_ready_tick < 0:
			_beam_ready_tick = t + _rng.randi_range(beam_windup_min, beam_windup_max)
		elif t >= _beam_ready_tick:
			var extra: float = deg_to_rad(_rng.randf_range(-beam_extra_error_degrees, beam_extra_error_degrees))
			aim = aim.rotated(extra)
			held |= PlayerInput.SHOOT
			_beam_ready_tick = -1
		return _finish(aim, move_x, held)

	# --- Shoot in bursts when there is line of sight.
	if dist < 420.0 and has_los:
		if t < _burst_until:
			held |= PlayerInput.SHOOT
		elif t >= _pause_until:
			_burst_until = t + burst_ticks
			_pause_until = _burst_until + _rng.randi_range(burst_pause_min, burst_pause_max)
			held |= PlayerInput.SHOOT
	return _finish(aim, move_x, held)


func _finish(aim: Vector2, move_x: float, held: int) -> PlayerInput:
	var inp := PlayerInput.new()
	inp.aim = aim.normalized() if aim.length_squared() > 0.0001 else Vector2.RIGHT
	inp.move = Vector2(move_x, 0.0)
	inp.aim_is_stick = true
	inp.set_buttons(held, held & ~_prev_held)
	_prev_held = held
	return inp


func _target(world: GameWorld, me: Player) -> Player:
	var best: Player = null
	var best_d: float = INF
	for p: Player in world.players:
		if p == me or not p.alive:
			continue
		var d: float = p.global_position.distance_to(me.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


## The most urgent projectile on course to hit `me` within ~0.6 s (sets _threat_impact_ticks).
func _find_threat(world: GameWorld, me: Player) -> Projectile:
	var best: Projectile = null
	_threat_impact_ticks = INF
	for p: Projectile in world.projectiles.projectiles:
		if not p.alive or p.state == Projectile.State.HELD or p.owner_id == me.player_id:
			continue
		var speed2: float = p.velocity.length_squared()
		if speed2 < 1.0:
			continue
		var rel: Vector2 = me.global_position - p.position
		var along: float = rel.dot(p.velocity) / speed2  # seconds to closest approach
		if along <= 0.0 or along > 0.6:
			continue
		if (rel - p.velocity * along).length() > 22.0:
			continue  # will miss
		var impact: float = maxf(rel.length() - 16.0, 0.0) / sqrt(speed2) * Tick.RATE
		if impact < _threat_impact_ticks:
			_threat_impact_ticks = impact
			best = p
	return best
