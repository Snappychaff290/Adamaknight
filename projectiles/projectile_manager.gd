class_name ProjectileManager
extends Node2D
## Owns all projectiles and advances them once per tick: movement, wall sweeps (ray
## queries against the `world` layer), and swept overlap tests against grab
## hitboxes, roll shields and player hurtboxes. Per player: grab first, then whichever of
## the spinning back shield (only up while rolling) / body the path touches first.

## Collision radius of every projectile.
@export var projectile_radius: float = 3.0
## Projectiles expire after this long (reset on deflect/throw).
@export var max_lifetime_ticks: int = 300
## Hard speed cap so deflect rallies stay readable.
@export var max_speed: float = 650.0
## Gameplay freeze on a normal hit. Hitstop scales with importance: a normal hit is
## short, a kill (kill_hitstop_ticks) and a shield reflect (PlayerTuning) are long.
@export var hit_hitstop_ticks: int = 3
## Gameplay freeze on a killing hit.
@export var kill_hitstop_ticks: int = 10
## Damage multiplier applied each time a projectile is reflected by a shield.
@export var deflect_damage_mult: float = 1.0
@export var world_mask: int = Layers.WORLD

var world: GameWorld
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
	projectiles.append(p)
	add_child(p)
	return p


func store_render_prev() -> void:
	for p: Projectile in projectiles:
		p.render_prev = p.position


func apply_render_interpolation(alpha: float, slowmo_amount: float) -> void:
	for p: Projectile in projectiles:
		p.apply_render_interpolation(alpha)
		p.set_slowmo_amount(slowmo_amount)


func find(projectile_id: int) -> Projectile:
	for p: Projectile in projectiles:
		if p.id == projectile_id:
			return p
	return null


func tick(players: Array[Player]) -> void:
	for p: Projectile in projectiles.duplicate():
		if p.alive:
			_tick_one(p, players)
	for i: int in range(projectiles.size() - 1, -1, -1):
		if not projectiles[i].alive:
			projectiles[i].queue_free()
			projectiles.remove_at(i)


func _tick_one(p: Projectile, players: Array[Player]) -> void:
	p.age_ticks += 1
	if p.state == Projectile.State.HELD:
		var holder: Player = world.get_player(p.holder_id)
		if holder == null or not holder.alive or holder.held_projectile_id != p.id:
			p.alive = false
		else:
			p.position = holder.hand_position()
		return
	if p.age_ticks > max_lifetime_ticks:
		p.alive = false
		return

	var from: Vector2 = p.position
	var to: Vector2 = from + p.velocity * Tick.DT
	var wall: Dictionary = raycast_world(from, to)
	if not wall.is_empty():
		to = wall["position"]

	for pl: Player in players:
		if not pl.alive or pl.player_id == p.owner_id:
			continue
		if pl.is_grab_active() and Collide.segment_circle(from, to, pl.grab_center(), pl.tuning.grab_radius + p.radius):
			_grab(p, pl)
			return
		var shield_t: float = -1.0
		if pl.is_shield_active():
			shield_t = pl.shield_segment_t(from, to, p.radius)
		var body_t: float = -1.0
		if not pl.is_invulnerable():
			body_t = Collide.segment_rect_t(from, to, pl.hurtbox().grow(p.radius))
		if shield_t >= 0.0 and (body_t < 0.0 or shield_t <= body_t):
			_shield_reflect(p, pl, from.lerp(to, shield_t))
			return
		if body_t >= 0.0:
			_hit(p, pl)
			return

	p.position = to
	if not wall.is_empty():
		var normal: Vector2 = wall["normal"]
		world.projectile_hit_wall.emit(to, normal)
		p.alive = false


## Bounces `p` off `pl`'s back shield toward whoever fired it; `pl` becomes the owner.
func _shield_reflect(p: Projectile, pl: Player, contact: Vector2) -> void:
	var shooter: Player = world.get_player(p.owner_id)
	var dir: Vector2
	if shooter != null and shooter.alive:
		dir = (shooter.global_position - contact).normalized()
	else:
		dir = -p.velocity.normalized()
	if dir.length_squared() < 0.0001:
		dir = Vector2(-pl.facing, 0)
	var speed: float = minf(p.velocity.length() * pl.tuning.shield_reflect_speed_mult, max_speed)
	p.velocity = dir * speed
	p.owner_id = pl.player_id
	p.state = Projectile.State.DEFLECTED
	p.deflect_count += 1
	p.damage = roundi(p.damage * deflect_damage_mult)
	p.age_ticks = 0
	p.position = contact
	p.refresh_visual()
	world.add_hitstop(pl.tuning.shield_hitstop_ticks)
	world.projectile_blocked.emit(contact, dir, pl.player_id)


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


func _hit(p: Projectile, pl: Player) -> void:
	var dir: Vector2 = p.velocity.normalized()
	var lethal: bool = pl.take_hit(p.damage, dir, p.owner_id)
	p.alive = false
	world.add_hitstop(kill_hitstop_ticks if lethal else hit_hitstop_ticks)
	world.player_hit.emit(pl.player_id, p.position, dir, p.damage)
	if lethal:
		world.kill_player(pl)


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
