class_name Debris
extends Node2D
## Leftover marks that make a fight leave traces: scorch marks / bullet holes where
## bullets hit walls, and shell casings that drop from guns and rest on the ground.
## Visual only: casings read the physics world (ray queries) but nothing reads them.

## Seconds a scorch mark stays before it has fully faded.
@export var mark_lifetime: float = 12.0
@export var max_marks: int = 80
## Seconds a casing stays after coming to rest.
@export var casing_lifetime: float = 8.0
@export var max_casings: int = 48
@export var casing_gravity: float = 600.0
@export var casing_color: Color = Color(0.95, 0.78, 0.3)

class Mark:
	var pos: Vector2
	var age: float = 0.0

class Casing:
	var pos: Vector2
	var vel: Vector2
	var resting: bool = false
	var bounces: int = 0
	var age: float = 0.0

var world: GameWorld
var _marks: Array[Mark] = []
var _casings: Array[Casing] = []


func add_mark(pos: Vector2) -> void:
	var m := Mark.new()
	m.pos = pos.round()
	_marks.append(m)
	if _marks.size() > max_marks:
		_marks.pop_front()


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
	for i: int in range(_marks.size() - 1, -1, -1):
		_marks[i].age += dt
		if _marks[i].age >= mark_lifetime:
			_marks.remove_at(i)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for i: int in range(_casings.size() - 1, -1, -1):
		var c: Casing = _casings[i]
		if c.resting:
			c.age += dt
			if c.age >= casing_lifetime:
				_casings.remove_at(i)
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
				if c.bounces > 2 or c.vel.length() < 60.0:
					c.resting = true
				else:
					c.vel = c.vel.bounce(normal) * 0.35
		c.pos = to
	queue_redraw()


func _draw() -> void:
	for m: Mark in _marks:
		var fade: float = clampf(1.0 - m.age / mark_lifetime, 0.0, 1.0)
		var alpha: float = minf(fade * 3.0, 1.0)  # stay solid, then fade at the end
		draw_rect(Rect2(m.pos - Vector2(2, 0), Vector2(5, 1)), Color(0.06, 0.05, 0.08, 0.55 * alpha))
		draw_rect(Rect2(m.pos - Vector2(0, 2), Vector2(1, 5)), Color(0.06, 0.05, 0.08, 0.55 * alpha))
		draw_rect(Rect2(m.pos - Vector2.ONE, Vector2(3, 3)), Color(0.03, 0.02, 0.04, 0.85 * alpha))
	for c: Casing in _casings:
		var alpha: float = 1.0
		if c.resting:
			alpha = clampf((casing_lifetime - c.age) / 1.5, 0.0, 1.0)
		draw_rect(Rect2(c.pos.round() - Vector2(1, 0), Vector2(2, 1)), Color(casing_color, alpha))
