class_name ProjectileManager
extends Node2D
## Owns all projectiles and advances them once per tick: movement, wall sweeps (ray
## queries against the `world` layer), and swept overlap tests against grab
## hitboxes, roll shields and player hurtboxes. Per player: grab first (catchable shots
## only), then whichever of the spinning back shield (only up while rolling) / body the path
## touches first. Every shot is reflected by a shield; thrown weapons explode instead.

## Radius of a projectile spawned without a weapon (tests, debug).
@export var projectile_radius: float = 3.0
## Hard speed cap so reflect chains stay readable.
@export var max_speed: float = 700.0
## Gameplay freeze on a normal hit. Hitstop scales with importance: a normal hit is
## short, a kill (kill_hitstop_ticks) and a shield reflect (PlayerTuning) are long.
## Normal-hit freezes are rate-limited (GameWorld.minor_hitstop_cooldown_ticks).
@export var hit_hitstop_ticks: int = 3
## Hits weaker than light_hit_damage (pellets) only freeze for light_hit_hitstop_ticks.
@export var light_hit_damage: int = 15
@export var light_hit_hitstop_ticks: int = 1
## Gameplay freeze on a killing hit.
@export var kill_hitstop_ticks: int = 10
## Reflect chain: damage multiplier applied each time a shield reflects a projectile
## (speed also goes up by PlayerTuning.shield_reflect_speed_mult). The chain length is
## shown on the bullet.
@export var deflect_damage_mult: float = 1.25

@export_group("Reflect chains")
## After this many reflects in a row a shot is "hot": new look, and its hit gets a big
## freeze (chain_hit_hitstop_ticks) and a big impact.
@export var chain_payoff_reflects: int = 3
@export var chain_hit_hitstop_ticks: int = 8
## Getting hit by your OWN shot after it was reflected staggers you: hitstun x this.
@export var stagger_hitstun_mult: float = 2.5

@export_group("Physical shots")
## Fraction of the deflector's velocity added to a physical shot when it is reflected by a
## shield or punched.
@export var deflector_inherit_velocity: float = 0.35
## A punched physical shot flies along the punch at max(its speed x this, punch_min_speed).
@export var punch_reflect_speed_mult: float = 1.25
@export var punch_min_speed: float = 240.0
## Gameplay freeze when a punch sends a shot back.
@export var punch_reflect_hitstop_ticks: int = 2
## Inherited velocity can't slow a shot below this fraction of its own speed.
@export var inherit_min_speed_mult: float = 0.5
## Physical damage scales with speed: damage x (speed / normal firing speed), clamped to
## this range. A pellet sped up by a running shooter, reflects or punches hits harder.
@export var physical_damage_min_mult: float = 0.5
@export var physical_damage_max_mult: float = 3.0

@export_group("Reflected beam")
## A beam that hits a roll shield is thrown back out perpendicular to the shield for this
## many ticks (or until the roll ends), sweeping as the player turns.
@export var beam_sweep_ticks: int = 14
## The sweep does this fraction of the beam's damage (partial damage).
@export var beam_sweep_damage_mult: float = 0.4

@export_group("Thrown weapons")
## Throw speed of a weapon (it then arcs under weapon_throw_gravity).
@export var weapon_throw_speed: float = 300.0
## How much of the thrower's own velocity is added to the throw (1 = all of it, so
## running or jumping into a throw sends it further).
@export var throw_inherit_velocity: float = 1.0
## Throw speed multiplier when thrown during the FIRST half of a dodge roll...
@export var roll_throw_early_mult: float = 0.5
## ...and during the SECOND half (the roll whips it out).
@export var roll_throw_late_mult: float = 2.0
@export var weapon_throw_gravity: float = 520.0
## A thrown weapon explodes on anything it touches (walls, players, even a roll shield;
## it can't be reflected or caught). Everyone but the thrower within this radius is hit.
@export var explosion_radius: float = 40.0
@export var explosion_damage: int = 25
@export var explosion_knockback_mult: float = 1.6
@export var explosion_hitstop_ticks: int = 5
## Thrown weapons trigger slow motion only this much compared to bullets.
@export var weapon_slowmo_factor: float = 0.5
@export_group("Grenades")
## Normal grenade throw: barely more than a drop just in front of the player (plus the
## thrower's own velocity). It arcs under grenade_gravity.
@export var grenade_throw_speed: float = 45.0
## Fully wound-up throw (hold shoot): only a little further; still short.
@export var grenade_charged_throw_speed: float = 110.0
## Thrown DURING a dodge roll: the roll puts real momentum into it.
@export var grenade_roll_throw_speed: float = 300.0
@export var grenade_inherit_velocity: float = 1.0
@export var grenade_gravity: float = 520.0
## Grenade blast: hits EVERYONE in range, including whoever threw it, and disarms.
@export var grenade_explosion_radius: float = 52.0
@export var grenade_explosion_damage: int = 40
@export var grenade_explosion_knockback_mult: float = 1.8
## Bounce: fraction of the speed INTO a surface that comes back out / ALONG it that is kept.
@export var grenade_bounce_restitution: float = 0.45
@export var grenade_bounce_friction: float = 0.75
## A bounce on a floor that leaves it slower than this puts it to rest.
@export var grenade_rest_speed: float = 40.0
## A roll shield bats a grenade back toward its thrower at speed x this (at least throw speed).
@export var grenade_bat_speed_mult: float = 1.2
## Bouncing off a player's body (a soft thud, not a wall bounce): fraction of the speed
## INTO the body that comes back out, fraction of the speed ALONG the body that's kept,
## how much of the player's own velocity it picks up, and how much of the impact pushes
## the player (momentum transfer).
@export var grenade_body_restitution: float = 0.2
@export var grenade_body_friction: float = 0.45
@export var grenade_body_carry: float = 0.6
@export var grenade_body_push_mult: float = 0.35
## Your own grenade only bounces off you after this many ticks (so it can leave your hand).
@export var grenade_owner_bump_delay_ticks: int = 20
@export_group("Thrown weapon bounces")
## A thrown weapon only explodes on a surface it hits nearly head-on: within this many
## degrees of straight into it. Shallower hits bounce off instead.
@export var weapon_explode_max_angle_degrees: float = 45.0
## Bounce: fraction of the speed INTO the surface that comes back out...
@export var weapon_bounce_restitution: float = 0.6
## ...and fraction of the speed ALONG the surface that is kept.
@export var weapon_bounce_friction: float = 0.85
## After this many bounces the next surface makes it explode whatever the angle.
@export var weapon_max_bounces: int = 3
## A bounce that leaves it slower than this makes it explode (it has come to rest).
@export var weapon_bounce_min_speed: float = 60.0
@export_group("")
@export var world_mask: int = Layers.WORLD

## A beam caught by a roll shield, being thrown back out as a sweeping ray.
class BeamSweep:
	var player_id: int = -1
	## Who fired the beam (hitting them with their own reflected beam staggers).
	var original_owner_id: int = -1
	var weapon_id: int = -1
	var damage: int = 0
	var ticks_left: int = 0
	## Players already hit by this sweep (each is hit once).
	var hit_ids: Array[int] = []

var world: GameWorld
## Active reflected-beam sweeps (simulation state).
var sweeps: Array[BeamSweep] = []
var projectiles: Array[Projectile] = []
var _next_id: int = 1


func spawn(owner_id: int, pos: Vector2, vel: Vector2, damage: int) -> Projectile:
	var p := Projectile.new()
	p.id = _next_id
	_next_id += 1
	p.owner_id = owner_id
	p.position = pos
	p.render_prev = pos
	p.velocity = vel.limit_length(max_speed)
	p.damage = damage
	p.radius = projectile_radius
	p.original_owner_id = owner_id
	_roll_slowmo(p, damage)
	projectiles.append(p)
	add_child(p)
	return p


## Spawns the shot of weapon `weapon_id` (stats from its WeaponDef).
func spawn_from_weapon(weapon_id: int, owner_id: int, pos: Vector2, dir: Vector2,
		shooter_velocity: Vector2 = Vector2.ZERO) -> Projectile:
	var def: WeaponDef = Weapons.get_def(weapon_id)
	var p := Projectile.new()
	p.id = _next_id
	_next_id += 1
	p.owner_id = owner_id
	p.weapon_id = weapon_id
	p.original_owner_id = owner_id
	p.position = pos
	p.render_prev = pos
	p.shot_class = def.shot_class
	p.base_speed = def.shot_speed
	p.velocity = dir * inherited_speed(def.shot_speed, dir, shooter_velocity, def.inherit_velocity)
	p.damage = def.shot_damage
	p.radius = def.shot_radius
	p.gravity = def.shot_gravity
	p.catchable = def.catchable
	p.piercing = def.piercing
	p.knockback_mult = def.knockback_mult
	p.lifetime_ticks = def.lifetime_ticks
	p.beam_length = def.beam_length
	p.glow = def.glow
	_roll_slowmo(p, def.shot_damage)
	projectiles.append(p)
	add_child(p)
	return p


## Spawns weapon `weapon_id` itself as a thrown object that explodes on impact.
func spawn_thrown_weapon(weapon_id: int, owner_id: int, pos: Vector2, throw_velocity: Vector2) -> Projectile:
	var p := Projectile.new()
	p.id = _next_id
	_next_id += 1
	p.owner_id = owner_id
	p.kind = Projectile.Kind.THROWN_WEAPON
	p.weapon_id = weapon_id
	p.position = pos
	p.render_prev = pos
	p.velocity = throw_velocity
	p.radius = 4.0
	p.gravity = weapon_throw_gravity
	p.catchable = false
	p.slowmo_factor = weapon_slowmo_factor
	_roll_slowmo(p, explosion_damage)
	projectiles.append(p)
	add_child(p)
	return p


## Spawns grenade `throwable_id` (Throwables). Its fuse starts now. Grenades never trigger
## proximity slow motion.
func spawn_grenade(throwable_id: int, owner_id: int, pos: Vector2, throw_velocity: Vector2) -> Projectile:
	var p := Projectile.new()
	p.id = _next_id
	_next_id += 1
	p.owner_id = owner_id
	p.original_owner_id = owner_id
	p.kind = Projectile.Kind.GRENADE
	p.weapon_id = throwable_id
	p.position = pos
	p.render_prev = pos
	p.velocity = throw_velocity
	p.radius = Throwables.RADIUS[throwable_id]
	p.gravity = grenade_gravity
	p.fuse_left = Throwables.FUSE_TICKS[throwable_id]
	p.catchable = true
	p.glow = false
	p.slowmo_factor = 0.0
	projectiles.append(p)
	add_child(p)
	return p


## Not every projectile slows time: each one gets a chance when it is created, equal to
## its damage / 100 (50 damage = 50%, 100+ = always). Thrown guns use their explosion
## damage. Uses the seeded RNG, so it is deterministic. A projectile that loses the roll
## never triggers slow motion.
func slowmo_chance(damage: int) -> float:
	return clampf(float(damage) / 100.0, 0.0, 1.0)


func _roll_slowmo(p: Projectile, damage: int) -> void:
	if world.rng.randf() >= slowmo_chance(damage):
		p.slowmo_factor = 0.0


## Rollback snapshot: id counter, beam sweeps and every projectile's fields.
func save_state() -> Array:
	var sweep_data: Array = []
	for sw: BeamSweep in sweeps:
		sweep_data.append([sw.player_id, sw.original_owner_id, sw.weapon_id, sw.damage, sw.ticks_left, sw.hit_ids.duplicate()])
	var shots: Array = []
	for p: Projectile in projectiles:
		shots.append(p.save_state())
	return [_next_id, sweep_data, shots]


## Restores a snapshot. Projectile nodes are matched by id: kept and updated, created when
## missing (e.g. one that had been removed), freed when they don't exist in the snapshot.
func load_state(data: Array) -> void:
	_next_id = data[0]
	sweeps.clear()
	for sd: Array in data[1]:
		var sw := BeamSweep.new()
		sw.player_id = sd[0]
		sw.original_owner_id = sd[1]
		sw.weapon_id = sd[2]
		sw.damage = sd[3]
		sw.ticks_left = sd[4]
		sw.hit_ids.assign(sd[5])
		sweeps.append(sw)
	var by_id: Dictionary = {}
	for p: Projectile in projectiles:
		by_id[p.id] = p
	var restored: Array[Projectile] = []
	var id_index: int = Projectile.SAVED_FIELDS.find(&"id")
	var pos_index: int = Projectile.SAVED_FIELDS.find(&"position")
	for shot: Array in data[2]:
		var id: int = shot[id_index]
		var p: Projectile = by_id.get(id, null)
		if p != null:
			by_id.erase(id)
			p.load_state(shot)
		else:
			p = Projectile.new()
			p.load_state(shot)
			add_child(p)
		p.render_prev = shot[pos_index]
		restored.append(p)
	for leftover: Projectile in by_id.values():
		leftover.queue_free()
	projectiles = restored


func store_render_prev() -> void:
	for p: Projectile in projectiles:
		p.render_prev = p.position


func apply_render_interpolation(alpha: float, slowmo_amount: float) -> void:
	for p: Projectile in projectiles:
		p.apply_render_interpolation(alpha)
		# Only projectiles that are causing the slow-down get the circle.
		p.set_slowmo_amount(minf(slowmo_amount, p.slowmo_cause))


func find(projectile_id: int) -> Projectile:
	for p: Projectile in projectiles:
		if p.id == projectile_id:
			return p
	return null


func tick(players: Array[Player]) -> void:
	_tick_sweeps(players)
	for p: Projectile in projectiles.duplicate():
		if p.alive:
			_tick_one(p, players)
	for i: int in range(projectiles.size() - 1, -1, -1):
		if not projectiles[i].alive:
			projectiles[i].queue_free()
			projectiles.remove_at(i)


func _tick_one(p: Projectile, players: Array[Player]) -> void:
	if p.kind == Projectile.Kind.GRENADE:
		_tick_grenade(p, players)
		return
	p.age_ticks += 1
	if p.state == Projectile.State.HELD:
		var holder: Player = world.get_player(p.holder_id)
		if holder == null or not holder.alive or holder.held_projectile_id != p.id:
			p.alive = false
		else:
			p.position = holder.hand_position()
		return
	if p.age_ticks > p.lifetime_ticks:
		p.alive = false
		return

	p.velocity.y += p.gravity * Tick.DT
	var thrown: bool = p.kind == Projectile.Kind.THROWN_WEAPON
	var from: Vector2 = p.position
	var to: Vector2 = from + p.velocity * Tick.DT
	var wall: Dictionary = raycast_world(from, to)
	if not wall.is_empty():
		to = wall["position"]

	for pl: Player in players:
		if not pl.alive or pl.player_id == p.owner_id or p.hit_ids.has(pl.player_id):
			continue
		if p.catchable and pl.is_grab_active() \
				and Collide.segment_circle(from, to, pl.grab_center(), pl.tuning.grab_radius + p.radius):
			_grab(p, pl)
			return
		var shield_t: float = -1.0
		if pl.is_shield_active():
			shield_t = pl.shield_segment_t(from, to, p.radius)
		var body_t: float = -1.0
		if not pl.is_invulnerable():
			body_t = Collide.segment_rect_t(from, to, pl.hurtbox().grow(p.radius))
		if shield_t >= 0.0 and (body_t < 0.0 or shield_t <= body_t):
			if thrown:
				_explode(p, from.lerp(to, shield_t), players)  # shields don't stop explosions
			else:
				_shield_reflect(p, pl, from.lerp(to, shield_t))
			return
		if body_t >= 0.0:
			if thrown:
				_explode(p, from.lerp(to, body_t), players)
				return
			_hit(p, pl)
			if not p.alive:
				return

	# Player-owned shots can hit turrets.
	if not thrown and p.owner_id >= 0 and world.turrets != null:
		var turret: int = world.turrets.hit_index(from, to, p.radius)
		if turret >= 0:
			p.alive = false
			p.position = to
			world.turrets.on_hit(turret, p.owner_id)
			return
	p.position = to
	if not wall.is_empty():
		if thrown:
			_thrown_hit_surface(p, to, wall["normal"], players)
		else:
			var normal: Vector2 = wall["normal"]
			world.projectile_hit_wall.emit(to, normal)
			p.alive = false


## Grenades: the fuse counts down (also while held); they bounce off surfaces and come to
## rest on floors; a grab catches them, a roll shield bats them back at the thrower, and
## impact types (stick) explode on touching a player. Frags pass through players.
func _tick_grenade(p: Projectile, players: Array[Player]) -> void:
	p.age_ticks += 1
	p.fuse_left -= 1
	if p.state == Projectile.State.HELD:
		var holder: Player = world.get_player(p.holder_id)
		if holder == null or not holder.alive or holder.held_projectile_id != p.id:
			# Dropped (holder died): falls where it was.
			p.state = Projectile.State.FLYING
			p.holder_id = -1
			p.velocity = Vector2.ZERO
		else:
			p.position = holder.hand_position()
	if p.fuse_left <= 0:
		_explode(p, p.position, players, true)
		return
	if p.state == Projectile.State.HELD:
		return
	if p.state == Projectile.State.FLYING and p.resting and p.velocity != Vector2.ZERO:
		p.resting = false  # something threw / batted it

	var from: Vector2 = p.position
	var to: Vector2 = from
	var wall: Dictionary = {}
	if not p.resting:
		p.velocity.y += p.gravity * Tick.DT
		to = from + p.velocity * Tick.DT
		wall = raycast_world(from, to)
		if not wall.is_empty():
			to = wall["position"]

	var impact: bool = Throwables.IMPACT[p.weapon_id]
	if p.bump_cooldown > 0:
		p.bump_cooldown -= 1
	for pl: Player in players:
		if not pl.alive:
			continue
		if pl.player_id == p.owner_id:
			# Your own grenade never explodes on you or gets caught by you here, but once
			# it's had time to leave your hand it bounces off you like off anyone.
			if p.bump_cooldown == 0 and p.age_ticks > grenade_owner_bump_delay_ticks:
				var own_t: float = Collide.segment_rect_t(from, to, _body_rect(pl, p.radius))
				if own_t >= 0.0 and _grenade_bump(p, pl, from.lerp(to, own_t)):
					return
			continue
		if pl.is_grab_active() \
				and Collide.segment_circle(from, to, pl.grab_center(), pl.tuning.grab_radius + p.radius):
			p.resting = false
			_grab(p, pl)
			return
		var shield_t: float = -1.0
		if pl.is_shield_active() and not p.resting:
			shield_t = pl.shield_segment_t(from, to, p.radius)
		var body_t: float = -1.0
		if impact and not pl.is_invulnerable():
			body_t = Collide.segment_rect_t(from, to, pl.hurtbox().grow(p.radius))
		if shield_t >= 0.0 and (body_t < 0.0 or shield_t <= body_t):
			_grenade_bat(p, pl, from.lerp(to, shield_t))
			return
		if body_t >= 0.0:
			_explode(p, from.lerp(to, body_t), players, true)
			return
		# Non-impact grenades (frags) hit the body and bounce off it, pushing the player.
		if not impact and p.bump_cooldown == 0:
			var bump_t: float = Collide.segment_rect_t(from, to, _body_rect(pl, p.radius))
			if bump_t >= 0.0 and _grenade_bump(p, pl, from.lerp(to, bump_t)):
				return

	p.position = to
	if wall.is_empty():
		return
	var normal: Vector2 = wall["normal"]
	var into: Vector2 = normal * p.velocity.dot(normal)
	var along: Vector2 = p.velocity - into
	var impact_speed: float = into.length()
	p.velocity = along * grenade_bounce_friction - into * grenade_bounce_restitution
	p.position = to + normal * 0.5  # step off the surface so the next ray starts clear
	if normal.y < -0.5 and p.velocity.length() < grenade_rest_speed:
		p.velocity = Vector2.ZERO
		p.resting = true
	if impact_speed > 60.0:
		world.grenade_bounced.emit(to, normal)


## The player's body box (the movement collision, bigger than the hurtbox), grown by `r`.
func _body_rect(pl: Player, r: float) -> Rect2:
	var size: Vector2 = Player.COLLISION_SIZE
	return Rect2(pl.global_position - size * 0.5, size).grow(r)


## A grenade hits `pl`'s body at `contact`: it bounces off the face it hit, and the
## impact (relative velocity into the body) pushes the player a little. A grenade lying
## still gets kicked along by whoever walks into it. Returns true if it bounced.
func _grenade_bump(p: Projectile, pl: Player, contact: Vector2) -> bool:
	var rect: Rect2 = _body_rect(pl, p.radius)
	# Face normal: the side of the box the contact is closest to.
	var d_left: float = absf(contact.x - rect.position.x)
	var d_right: float = absf(rect.end.x - contact.x)
	var d_top: float = absf(contact.y - rect.position.y)
	var d_bottom: float = absf(rect.end.y - contact.y)
	var normal := Vector2.LEFT
	var best: float = d_left
	if d_right < best:
		best = d_right
		normal = Vector2.RIGHT
	if d_top < best:
		best = d_top
		normal = Vector2.UP
	if d_bottom < best:
		normal = Vector2.DOWN
	var rel: Vector2 = p.velocity - pl.velocity
	var into_speed: float = rel.dot(normal)
	if into_speed >= 0.0:
		if not p.resting:
			return false  # already moving away from the body
		into_speed = -absf(pl.velocity.x) * 0.5 - 20.0  # walked into a resting grenade
	var rel_into: Vector2 = normal * into_speed
	var rel_along: Vector2 = rel - rel_into
	p.velocity = pl.velocity * grenade_body_carry + rel_along * grenade_body_friction - rel_into * grenade_body_restitution
	if p.resting:
		p.velocity.y = minf(p.velocity.y, -60.0)  # kicked: pops up a little
	p.resting = false
	p.position = contact + normal * 1.0
	p.bump_cooldown = 6
	# Momentum transfer: the impact shoves the player away from the grenade.
	pl.velocity += rel_into * grenade_body_push_mult
	world.grenade_bounced.emit(contact, normal)
	return true


## A roll shield bats a grenade back toward whoever threw it (with a little lift);
## the roller becomes its owner. The fuse keeps running.
func _grenade_bat(p: Projectile, pl: Player, contact: Vector2) -> void:
	var thrower: Player = world.get_player(p.owner_id)
	var dir: Vector2 = -p.velocity.normalized()
	if world.reflect_perpendicular:
		dir = pl.shield_normal()
	elif thrower != null and thrower.alive:
		dir = (thrower.global_position - contact).normalized()
	elif p.source_pos != Vector2.INF:
		dir = (p.source_pos - contact).normalized()
	var speed: float = maxf(p.velocity.length() * grenade_bat_speed_mult, grenade_roll_throw_speed)
	p.velocity = dir * speed + Vector2(0, -60.0)
	p.position = contact
	p.owner_id = pl.player_id
	p.resting = false
	p.refresh_visual()
	world.add_hitstop(pl.tuning.shield_hitstop_ticks)
	world.projectile_blocked.emit(contact, dir, pl.player_id)


## A thrown weapon touched a wall/floor/ceiling: it explodes on a direct hit (close to
## head-on) and bounces off a glancing one.
func _thrown_hit_surface(p: Projectile, pos: Vector2, normal: Vector2, players: Array[Player]) -> void:
	var speed: float = p.velocity.length()
	var head_on: float = 1.0 if speed < 0.001 else (-p.velocity / speed).dot(normal)
	if head_on >= cos(deg_to_rad(weapon_explode_max_angle_degrees)) or p.bounces >= weapon_max_bounces:
		_explode(p, pos, players)
		return
	var into: Vector2 = normal * p.velocity.dot(normal)
	var along: Vector2 = p.velocity - into
	p.velocity = along * weapon_bounce_friction - into * weapon_bounce_restitution
	p.bounces += 1
	if p.velocity.length() < weapon_bounce_min_speed:
		_explode(p, pos, players)
		return
	p.position = pos + normal * 0.5  # step off the surface so the next ray starts clear
	world.projectile_hit_wall.emit(pos, normal)


## Instant beam from `from` along `dir`: hits every body on its path at once, stops at a
## wall, and is stopped + reflected (toward the shooter) by an active roll shield.
func fire_beam(weapon_id: int, owner_id: int, from: Vector2, dir: Vector2, players: Array[Player]) -> void:
	var def: WeaponDef = Weapons.get_def(weapon_id)
	var damage: int = def.shot_damage
	var to: Vector2 = from + dir * def.beam_range
	var wall: Dictionary = raycast_world(from, to)
	if not wall.is_empty():
		to = wall["position"]

	# The nearest shield that the beam reaches before that player's body.
	var reflector: Player = null
	var stop_t: float = 2.0
	for pl: Player in players:
		if not pl.alive or pl.player_id == owner_id or not pl.is_shield_active():
			continue
		var shield_t: float = pl.shield_segment_t(from, to, def.shot_radius)
		if shield_t < 0.0 or shield_t >= stop_t:
			continue
		var body_t: float = -1.0
		if not pl.is_invulnerable():
			body_t = Collide.segment_rect_t(from, to, pl.hurtbox().grow(def.shot_radius))
		if body_t < 0.0 or shield_t <= body_t:
			stop_t = shield_t
			reflector = pl
	var end: Vector2 = from.lerp(to, stop_t) if reflector != null else to

	# Everything the beam passes through before it stops is hit, all in the same tick.
	for pl: Player in players:
		if not pl.alive or pl.player_id == owner_id or pl == reflector or pl.is_invulnerable():
			continue
		var hit_t: float = Collide.segment_rect_t(from, end, pl.hurtbox().grow(def.shot_radius))
		if hit_t < 0.0:
			continue
		var lethal: bool = pl.take_hit(damage, dir, owner_id, def.knockback_mult)
		_hit_freeze(lethal, damage)
		world.player_hit.emit(pl.player_id, from.lerp(end, hit_t), dir, damage)
		if lethal:
			world.kill_player(pl)
	world.beam_fired.emit(from, end, owner_id)

	if reflector != null:
		# The shield catches the beam and throws it back out perpendicular to its face,
		# sweeping as the roll turns (see _tick_sweeps). Partial damage.
		var sweep := BeamSweep.new()
		sweep.player_id = reflector.player_id
		sweep.weapon_id = weapon_id
		sweep.damage = maxi(roundi(damage * beam_sweep_damage_mult), 1)
		sweep.ticks_left = beam_sweep_ticks
		sweep.original_owner_id = owner_id
		sweeps.append(sweep)
		world.add_hitstop(reflector.tuning.shield_hitstop_ticks)
		world.projectile_blocked.emit(end, reflector.shield_normal(), reflector.player_id)
	elif not wall.is_empty():
		var normal: Vector2 = wall["normal"]
		world.projectile_hit_wall.emit(end, normal)


## Reflected beams: each sweep fires an instant ray straight out of its player's shield
## every tick, so it sweeps across the screen as the roll turns. Each victim is hit once.
func _tick_sweeps(players: Array[Player]) -> void:
	for i: int in range(sweeps.size() - 1, -1, -1):
		var sweep: BeamSweep = sweeps[i]
		var pl: Player = world.get_player(sweep.player_id)
		if pl == null or not pl.is_shield_active() or sweep.ticks_left <= 0:
			sweeps.remove_at(i)
			continue
		sweep.ticks_left -= 1
		var def: WeaponDef = Weapons.get_def(sweep.weapon_id)
		var dir: Vector2 = pl.shield_normal()
		var from: Vector2 = pl.global_position + Vector2(0, pl.roll_drop()) + dir * (Player.SHIELD_OFFSET + 2.0)
		if not raycast_world(pl.global_position, from).is_empty():
			from = pl.global_position  # shield is down in the floor: fire from the body
		var to: Vector2 = from + dir * def.beam_range
		var wall: Dictionary = raycast_world(from, to)
		if not wall.is_empty():
			to = wall["position"]
		for other: Player in players:
			if not other.alive or other == pl or other.is_invulnerable() or sweep.hit_ids.has(other.player_id):
				continue
			var hit_t: float = Collide.segment_rect_t(from, to, other.hurtbox().grow(def.shot_radius))
			if hit_t < 0.0:
				continue
			sweep.hit_ids.append(other.player_id)
			var lethal: bool = other.take_hit(sweep.damage, dir, pl.player_id, def.knockback_mult * 0.5)
			_hit_freeze(lethal, sweep.damage)
			world.player_hit.emit(other.player_id, from.lerp(to, hit_t), dir, sweep.damage)
			if not lethal and other.player_id == sweep.original_owner_id:
				_stagger(other, from.lerp(to, hit_t))
			if lethal:
				world.kill_player(other)
		world.beam_swept.emit(from, to, pl.player_id)


## A thrown weapon blows up: everyone but the thrower within explosion_radius is hit,
## rolling or not (only post-hit invulnerability protects), and disarmed.
## `grenade` = true: the bigger grenade blast, which also hits its owner.
func _explode(p: Projectile, pos: Vector2, players: Array[Player], grenade: bool = false) -> void:
	p.alive = false
	p.position = pos
	var radius: float = grenade_explosion_radius if grenade else explosion_radius
	var damage: int = grenade_explosion_damage if grenade else explosion_damage
	var knockback: float = grenade_explosion_knockback_mult if grenade else explosion_knockback_mult
	world.add_hitstop(explosion_hitstop_ticks)
	world.weapon_exploded.emit(pos, p.owner_id)
	for pl: Player in players:
		if not pl.alive or pl.is_invulnerable() or (pl.player_id == p.owner_id and not grenade):
			continue
		var offset: Vector2 = pl.global_position - pos
		if offset.length() > radius + 6.0:
			continue
		var dir: Vector2 = offset.normalized() if offset.length() > 0.5 else Vector2.UP
		var lethal: bool = pl.take_hit(damage, dir, p.owner_id, knockback)
		world.pickups.disarm(pl, dir)  # explosions knock the gun out of your hand
		world.player_hit.emit(pl.player_id, pl.global_position, dir, damage)
		if lethal:
			world.add_hitstop(kill_hitstop_ticks)
			world.kill_player(pl)


## Bounces `p` off `pl`'s back shield toward whoever fired it; `pl` becomes the owner.
## Every shot (physical or energy) is sent straight back toward whoever fired it.
## Physical shots also inherit the deflector's velocity along that direction.
func _shield_reflect(p: Projectile, pl: Player, contact: Vector2) -> void:
	var speed: float = p.velocity.length() * pl.tuning.shield_reflect_speed_mult
	var shooter: Player = world.get_player(p.owner_id)
	var dir: Vector2
	if world.reflect_perpendicular:
		dir = pl.shield_normal()  # REFLECT mode: straight out of the shield's face
	elif shooter != null and shooter.alive:
		dir = (shooter.global_position - contact).normalized()
	elif p.source_pos != Vector2.INF:
		dir = (p.source_pos - contact).normalized()  # back at the turret
	else:
		dir = -p.velocity.normalized()
	if dir.length_squared() < 0.0001:
		dir = Vector2(-pl.facing, 0)
	if p.shot_class == WeaponDef.ShotClass.PHYSICAL:
		p.velocity = dir * inherited_speed(speed, dir, pl.velocity, deflector_inherit_velocity)
	else:
		p.velocity = dir * minf(speed, max_speed)
	var dir_out: Vector2 = p.velocity.normalized()
	p.owner_id = pl.player_id
	p.state = Projectile.State.DEFLECTED
	p.deflect_count += 1
	_after_reflect(p, pl.player_id)
	p.damage = roundi(p.damage * deflect_damage_mult)
	p.age_ticks = 0
	p.hit_ids.clear()
	p.position = contact
	p.refresh_visual()
	world.add_hitstop(pl.tuning.shield_hitstop_ticks)
	world.projectile_blocked.emit(contact, dir_out, pl.player_id)


## Punch reflect: physical shots touched by `pl`'s fist (segment from -> to) fly back
## along the punch, plus the puncher's velocity. Returns how many were sent back.
func punch_reflect(pl: Player, from: Vector2, to: Vector2, dir: Vector2) -> int:
	var count: int = 0
	for p: Projectile in projectiles:
		if p.alive and p.kind == Projectile.Kind.GRENADE and p.state != Projectile.State.HELD \
				and Collide.segment_circle(from, to, p.position, pl.tuning.punch_radius + p.radius):
			# Grenades (anyone's, even your own) are simply batted along the punch.
			p.velocity = dir * maxf(p.velocity.length() * punch_reflect_speed_mult, punch_min_speed) + Vector2(0, -40.0)
			p.owner_id = pl.player_id
			p.resting = false
			p.refresh_visual()
			world.projectile_blocked.emit(p.position, dir, pl.player_id)
			count += 1
			continue
		if not p.alive or p.kind != Projectile.Kind.BULLET or p.state == Projectile.State.HELD:
			continue
		if p.shot_class != WeaponDef.ShotClass.PHYSICAL or p.owner_id == pl.player_id:
			continue
		if not Collide.segment_circle(from, to, p.position, pl.tuning.punch_radius + p.radius):
			continue
		var speed: float = maxf(p.velocity.length() * punch_reflect_speed_mult, punch_min_speed)
		p.velocity = dir * inherited_speed(speed, dir, pl.velocity, deflector_inherit_velocity)
		p.owner_id = pl.player_id
		p.state = Projectile.State.DEFLECTED
		p.deflect_count += 1
		_after_reflect(p, pl.player_id)
		p.damage = roundi(p.damage * deflect_damage_mult)
		p.age_ticks = 0
		p.hit_ids.clear()
		p.refresh_visual()
		world.projectile_blocked.emit(p.position, p.velocity.normalized(), pl.player_id)
		count += 1
	if count > 0:
		world.add_hitstop(punch_reflect_hitstop_ticks)
	return count


func _grab(p: Projectile, pl: Player) -> void:
	p.caught_speed = p.velocity.length()
	p.velocity = Vector2.ZERO
	p.state = Projectile.State.HELD
	p.holder_id = pl.player_id
	p.owner_id = pl.player_id
	p.position = pl.hand_position()
	p.refresh_visual()
	pl.on_grab_success(p.id)
	world.add_hitstop(pl.tuning.grab_hitstop_ticks)
	world.projectile_grabbed.emit(p.position, pl.player_id)


## Speed of a shot travelling along `dir` at `speed` after inheriting `mover_velocity`.
## Only the part of the mover's velocity ALONG the shot's direction counts, so inheriting
## changes how fast it goes, never where it goes (moving backward slows it down).
func inherited_speed(speed: float, dir: Vector2, mover_velocity: Vector2, factor: float) -> float:
	var along: float = mover_velocity.dot(dir) * factor
	return clampf(speed + along, speed * inherit_min_speed_mult, max_speed)


## Damage a shot deals right now: physical shots hit harder the faster they move.
func damage_of(p: Projectile) -> int:
	if p.shot_class != WeaponDef.ShotClass.PHYSICAL or p.base_speed <= 0.0:
		return p.damage
	var mult: float = clampf(p.velocity.length() / p.base_speed, physical_damage_min_mult, physical_damage_max_mult)
	return maxi(roundi(p.damage * mult), 1)


func _hit(p: Projectile, pl: Player) -> void:
	var dir: Vector2 = p.velocity.normalized()
	var damage: int = damage_of(p)
	var lethal: bool = pl.take_hit(damage, dir, p.owner_id, p.knockback_mult)
	if p.piercing:
		p.hit_ids.append(pl.player_id)  # keeps flying; each player is hit once
	else:
		p.alive = false
	if p.chain_hot:
		world.add_hitstop(maxi(chain_hit_hitstop_ticks, kill_hitstop_ticks if lethal else 0))
		world.chain_hit.emit(p.position, p.deflect_count + 1)
	else:
		_hit_freeze(lethal, damage)
	world.player_hit.emit(pl.player_id, p.position, dir, damage)
	if not lethal and p.deflect_count > 0 and p.original_owner_id == pl.player_id:
		_stagger(pl, p.position)  # hit by your own shot after it was reflected
	if lethal:
		world.kill_player(pl)


## Freeze for a hit: kills always freeze long; ordinary hits are short (light hits even
## shorter) and rate-limited so rapid fire doesn't stutter.
func _hit_freeze(lethal: bool, damage: int) -> void:
	if lethal:
		world.add_hitstop(kill_hitstop_ticks)
	elif damage < light_hit_damage:
		world.add_hitstop(light_hit_hitstop_ticks, true)
	else:
		world.add_hitstop(hit_hitstop_ticks, true)


## Long hitstun for being hit by your own reflected shot.
func _stagger(pl: Player, pos: Vector2) -> void:
	pl.hitstun_left = roundi(pl.tuning.hitstun_ticks * stagger_hitstun_mult)
	pl.staggered = true
	world.player_staggered.emit(pl.player_id, pos)


## Bookkeeping after any reflect: chain payoff flag + stats.
func _after_reflect(p: Projectile, reflector_id: int) -> void:
	if p.deflect_count >= chain_payoff_reflects:
		p.chain_hot = true
	world.record_chain(reflector_id, p.deflect_count + 1)


## Throws the projectile `pl` is holding toward its aim, with ownership set to `pl`.
func throw_held(pl: Player) -> void:
	var p: Projectile = find(pl.held_projectile_id)
	if p == null or not p.alive:
		return
	var hand: Vector2 = pl.hand_position()
	if not raycast_world(pl.global_position, hand).is_empty():
		p.alive = false  # Hand is inside a wall: the throw fizzles.
		world.projectile_hit_wall.emit(hand, -pl.aim)
		return
	var speed: float = minf(maxf(p.caught_speed * pl.tuning.throw_speed_mult, pl.tuning.throw_min_speed), max_speed)
	p.state = Projectile.State.FLYING
	p.holder_id = -1
	p.owner_id = pl.player_id
	p.velocity = pl.aim * speed
	p.position = hand
	p.age_ticks = 0
	p.refresh_visual()
	world.projectile_thrown.emit(hand, pl.aim, pl.player_id)


func raycast_world(from: Vector2, to: Vector2) -> Dictionary:
	if from.is_equal_approx(to):
		return {}
	var query := PhysicsRayQueryParameters2D.create(from, to, world_mask)
	return get_world_2d().direct_space_state.intersect_ray(query)
