class_name Debris
extends Node2D
## Leftover marks that make a fight leave traces that pile up over a round: scorch marks /
## bullet holes, blast scorches, shell casings and rubble chunks that bounce, settle on
## the ground and stay. Visual only: they read the physics world (ray queries) but
## nothing reads them.

## Seconds a mark stays before it has fully faded (0 = stays for the whole round).
@export var mark_lifetime: float = 0.0
@export var max_marks: int = 220
## Seconds a casing stays after coming to rest (0 = stays for the whole round).
@export var casing_lifetime: float = 0.0
@export var max_casings: int = 260
@export var max_chunks: int = 260
## Rubble chunk colors (stone).
@export var chunk_colors: Array[Color] = [Color(0.32, 0.3, 0.38), Color(0.24, 0.22, 0.29), Color(0.42, 0.38, 0.36)]
@export var casing_gravity: float = 600.0
@export var casing_color: Color = Color(0.95, 0.78, 0.3)

class Mark:
	var pos: Vector2
	var age: float = 0.0
	## Blast scorch radius (0 = small bullet mark).
	var radius: float = 0.0

class Casing:
	var pos: Vector2
	var vel: Vector2
	var resting: bool = false
	var bounces: int = 0
	var age: float = 0.0
	## Rubble chunk (instead of a brass casing): size and color.
	var chunk: bool = false
	var size: Vector2 = Vector2(2, 1)
	var color: Color = Color.WHITE

var world: GameWorld
var _marks: Array[Mark] = []
var _casings: Array[Casing] = []
var _chunks: Array[Casing] = []
var _rng := RandomNumberGenerator.new()


func add_mark(pos: Vector2) -> void:
	var m := Mark.new()
	m.pos = pos.round()
	_marks.append(m)
	if _marks.size() > max_marks:
		_marks.pop_front()


## A big scorch for explosions.
func add_blast_mark(pos: Vector2, radius: float) -> void:
	var m := Mark.new()
	m.pos = pos.round()
	m.radius = radius
	_marks.append(m)
	if _marks.size() > max_marks:
		_marks.pop_front()


## Rubble: `count` chunks flying out of `pos`, mostly along `dir` (spread in degrees).
func add_chunks(pos: Vector2, dir: Vector2, count: int, speed: float, spread_degrees: float = 70.0) -> void:
	for i: int in count:
		var c := Casing.new()
		c.chunk = true
		c.pos = pos
		var angle: float = deg_to_rad(_rng.randf_range(-spread_degrees, spread_degrees))
		c.vel = dir.normalized().rotated(angle) * speed * _rng.randf_range(0.4, 1.0)
		c.size = Vector2(_rng.randi_range(1, 3), _rng.randi_range(1, 2))
		c.color = chunk_colors[_rng.randi_range(0, chunk_colors.size() - 1)]
		_chunks.append(c)
	while _chunks.size() > max_chunks:
		_chunks.pop_front()


func add_casing(pos: Vector2, vel: Vector2) -> void:
	var c := Casing.new()
	c.pos = pos
	c.vel = vel
	_casings.append(c)
	if _casings.size() > max_casings:
		_casings.pop_front()


func _physics_process(delta: float) -> void:
	# Follow the game's time flow so casings slow down in slow motion too.
	var dt: float = delta * (world.time_scale if world != null else 1.0)
	if mark_lifetime > 0.0:
		for i: int in range(_marks.size() - 1, -1, -1):
			_marks[i].age += dt
			if _marks[i].age >= mark_lifetime:
				_marks.remove_at(i)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	_move_pieces(_chunks, space, dt)
	_move_pieces(_casings, space, dt)
	queue_redraw()


## Falls, bounces a couple of times, then rests (and stays, unless casing_lifetime > 0).
func _move_pieces(pieces: Array[Casing], space: PhysicsDirectSpaceState2D, dt: float) -> void:
	for i: int in range(pieces.size() - 1, -1, -1):
		var c: Casing = pieces[i]
		if c.resting:
			c.age += dt
			if casing_lifetime > 0.0 and not c.chunk and c.age >= casing_lifetime:
				pieces.remove_at(i)
			continue
		if c.pos.y > 5000.0:
			pieces.remove_at(i)  # fell out of the level
			continue
		c.vel.y += casing_gravity * dt
		var to: Vector2 = c.pos + c.vel * dt
		if not c.pos.is_equal_approx(to):
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(c.pos, to, Layers.WORLD))
			if not hit.is_empty():
				var normal: Vector2 = hit["normal"]
				var point: Vector2 = hit["position"]
				to = point + normal * 0.5
				c.bounces += 1
				if normal.y < -0.5 and (c.bounces > 2 or c.vel.length() < 60.0):
					c.resting = true  # settled on a floor
				elif c.bounces > 6:
					c.resting = true
				else:
					c.vel = c.vel.bounce(normal) * 0.35
		c.pos = to


func _draw() -> void:
	for m: Mark in _marks:
		var alpha: float = 1.0
		if mark_lifetime > 0.0:
			alpha = minf(clampf(1.0 - m.age / mark_lifetime, 0.0, 1.0) * 3.0, 1.0)  # solid, then fade
		if m.radius > 0.0:
			draw_circle(m.pos, m.radius, Color(0.04, 0.03, 0.05, 0.35 * alpha))
			draw_circle(m.pos, m.radius * 0.55, Color(0.03, 0.02, 0.04, 0.45 * alpha))
			continue
		draw_rect(Rect2(m.pos - Vector2(2, 0), Vector2(5, 1)), Color(0.06, 0.05, 0.08, 0.55 * alpha))
		draw_rect(Rect2(m.pos - Vector2(0, 2), Vector2(1, 5)), Color(0.06, 0.05, 0.08, 0.55 * alpha))
		draw_rect(Rect2(m.pos - Vector2.ONE, Vector2(3, 3)), Color(0.03, 0.02, 0.04, 0.85 * alpha))
	for c: Casing in _chunks:
		draw_rect(Rect2(c.pos.round() - Vector2(0, c.size.y - 1), c.size), c.color)
	for c: Casing in _casings:
		var alpha: float = 1.0
		if c.resting and casing_lifetime > 0.0:
			alpha = clampf((casing_lifetime - c.age) / 1.5, 0.0, 1.0)
		draw_rect(Rect2(c.pos.round() - Vector2(1, 0), Vector2(2, 1)), Color(casing_color, alpha))
