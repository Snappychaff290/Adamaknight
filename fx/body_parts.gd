class_name BodyParts
extends Node2D
## Cartoon deaths: the knight pops apart into its pieces (torso, legs, helmet, arm, gun)
## that fly, tumble, bounce, roll along the floor and stay for the rest of the round with
## the other debris. Sometimes the whole knight is instead LAUNCHED: it flies off spinning
## and disappears with a twinkle. Visual only (reads the physics world with ray queries).

## Chance a death launches the knight off with a twinkle instead of popping apart.
@export_range(0.0, 1.0) var launch_chance: float = 0.25
@export var gravity: float = 600.0
@export var max_parts: int = 80

class Part:
	var tex: Texture2D
	var region: Rect2
	var pos: Vector2
	var vel: Vector2
	var angle: float = 0.0
	var spin: float = 0.0
	var flip: bool = false
	var resting: bool = false
	## Sliding/rolling along a floor (helmets roll away).
	var on_floor: bool = false
	var bounces: int = 0
	var rolls: bool = false
	## Launched pieces fly through everything and vanish with a twinkle.
	var launched: bool = false
	var age: float = 0.0

var world: GameWorld
var _parts: Array[Part] = []
## Twinkles: [position, age].
var _twinkles: Array[Array] = []


## Pops `p` apart. `dir` = direction of the killing blow (pieces fly mostly that way).
func pop(p: Player, dir: Vector2) -> void:
	var pieces: Array[Dictionary] = p.visual_parts()
	var gun: int = p.current_weapon_id()
	var push: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.UP
	if randf() < launch_chance:
		# Launched: everything flies off together, fast, spinning, then twinkles.
		var launch: Vector2 = (push + Vector2(0, -0.8)).normalized() * randf_range(420.0, 520.0)
		var spin: float = randf_range(14.0, 22.0) * (1.0 if push.x >= 0.0 else -1.0)
		for piece: Dictionary in pieces:
			var part: Part = _make(piece)
			part.vel = launch
			part.spin = spin
			part.launched = true
			_parts.append(part)
	else:
		for piece: Dictionary in pieces:
			var part: Part = _make(piece)
			var kind: String = piece["kind"]
			var speed: float = randf_range(120.0, 240.0)
			var up: float = randf_range(-260.0, -160.0)
			if kind == "helmet":
				up -= 80.0  # the helmet pops highest...
				part.rolls = true  # ...and rolls away along the floor
			part.vel = push * speed * 0.6 + Vector2(randf_range(-90.0, 90.0), up)
			part.spin = randf_range(-14.0, 14.0)
			_parts.append(part)
		if gun >= 0:
			var gun_part := Part.new()
			var sprite: Array = Weapons._sprite(gun)
			if not sprite.is_empty():
				gun_part.tex = sprite[0]
				gun_part.region = Rect2(Vector2.ZERO, (sprite[0] as Texture2D).get_size())
				gun_part.pos = p.global_position
				gun_part.vel = push * 160.0 + Vector2(randf_range(-60.0, 60.0), -220.0)
				gun_part.spin = randf_range(-18.0, 18.0)
				_parts.append(gun_part)
	while _parts.size() > max_parts:
		_parts.pop_front()


func _make(piece: Dictionary) -> Part:
	var part := Part.new()
	part.tex = piece["tex"]
	part.region = piece["region"]
	part.pos = piece["pos"]
	part.angle = piece["angle"]
	part.flip = piece["flip"]
	return part


func _physics_process(delta: float) -> void:
	var dt: float = delta * (world.time_scale if world != null else 1.0)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for i: int in range(_parts.size() - 1, -1, -1):
		var part: Part = _parts[i]
		part.age += dt
		if part.launched:
			part.pos += part.vel * dt
			part.angle += part.spin * dt
			if part.age > 0.7:
				_twinkles.append([part.pos, 0.0])
				_parts.remove_at(i)
			continue
		if part.resting:
			continue
		if part.pos.y > 5000.0:
			_parts.remove_at(i)
			continue
		if part.on_floor:
			# Rolling / sliding along the floor until friction stops it.
			part.vel.x = move_toward(part.vel.x, 0.0, (60.0 if part.rolls else 400.0) * dt)
			var step := Vector2(part.vel.x * dt, 0)
			var wall: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(part.pos, part.pos + step * 2.0, Layers.WORLD))
			if not wall.is_empty():
				part.vel.x = -part.vel.x * 0.5
			else:
				part.pos += step
			if part.rolls:
				part.angle += part.vel.x * dt / 6.0  # roll like a wheel
			var below: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(part.pos, part.pos + Vector2(0, 8), Layers.WORLD))
			if below.is_empty():
				part.on_floor = false  # rolled off an edge
			elif absf(part.vel.x) < 2.0:
				part.resting = true
			continue
		part.vel.y += gravity * dt
		part.angle += part.spin * dt
		var to: Vector2 = part.pos + part.vel * dt
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters2D.create(part.pos, to, Layers.WORLD))
		if hit.is_empty():
			part.pos = to
			continue
		var normal: Vector2 = hit["normal"]
		part.pos = (hit["position"] as Vector2) + normal * 3.0
		part.bounces += 1
		part.vel = part.vel.bounce(normal) * 0.45
		part.spin *= 0.6
		if normal.y < -0.5 and (absf(part.vel.y) < 70.0 or part.bounces > 3):
			part.vel.y = 0.0
			part.on_floor = true
			if not part.rolls:
				# Land flat: snap to the nearest quarter turn.
				part.angle = roundf(part.angle / (PI * 0.5)) * PI * 0.5
	for i: int in range(_twinkles.size() - 1, -1, -1):
		_twinkles[i][1] += delta
		if _twinkles[i][1] > 0.45:
			_twinkles.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for part: Part in _parts:
		var flip_x: float = -1.0 if part.flip else 1.0
		draw_set_transform(part.pos.round(), part.angle, Vector2(flip_x, 1.0))
		draw_texture_rect_region(part.tex, Rect2(-part.region.size * 0.5, part.region.size), part.region)
	draw_set_transform(Vector2.ZERO)
	# Twinkle: a four-point star that flashes and shrinks away.
	for tw: Array in _twinkles:
		var at: Vector2 = (tw[0] as Vector2).round()
		var k: float = 1.0 - float(tw[1]) / 0.45
		var r: float = 2.0 + 7.0 * sin(k * PI)
		var col := Color(1, 1, 0.85, k)
		draw_line(at - Vector2(r, 0), at + Vector2(r, 0), col, 1.0)
		draw_line(at - Vector2(0, r), at + Vector2(0, r), col, 1.0)
		draw_line(at - Vector2(r, r) * 0.4, at + Vector2(r, r) * 0.4, col, 1.0)
		draw_line(at - Vector2(r, -r) * 0.4, at + Vector2(r, -r) * 0.4, col, 1.0)
		draw_circle(at, 1.5, col)
