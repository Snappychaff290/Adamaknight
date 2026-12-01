class_name Projectile
extends Node2D
## A lightweight projectile: plain state + drawing. No physics body; all movement and
## overlap checks are done by ProjectileManager.

enum State { FLYING, HELD, DEFLECTED }

## Slow-mo circle radius at maximum slowdown, as a multiple of the bullet radius.
const SLOWMO_CIRCLE_MAX_MULT: float = 5.0

# --- Simulation state ---
var id: int = 0
var owner_id: int = -1
var velocity: Vector2 = Vector2.ZERO
var damage: int = 0
var radius: float = 3.0
var state: State = State.FLYING
var holder_id: int = -1
## Speed the projectile had when caught (throw speed is derived from it).
var caught_speed: float = 0.0
var age_ticks: int = 0
var deflect_count: int = 0
var alive: bool = true

# --- Visual only ---
## Position at the previous sim tick (render interpolation only).
var render_prev: Vector2 = Vector2.ZERO
var _visual: Node2D
## 0..1: how slowed time is. Drives the translucent radius circle.
var _slowmo_amount: float = 0.0
var _light: PointLight2D


func _ready() -> void:
	_visual = Node2D.new()
	_visual.material = FxResources.unshaded_material()
	_visual.draw.connect(_draw_visual)
	add_child(_visual)
	_light = PointLight2D.new()
	_light.texture = FxResources.light_texture()
	_light.texture_scale = 0.6
	_light.energy = 1.1
	_visual.add_child(_light)
	refresh_visual()


func refresh_visual() -> void:
	if _light != null:
		_light.color = Palette.player_color(owner_id)
	if _visual != null:
		_visual.queue_redraw()


func apply_render_interpolation(alpha: float) -> void:
	if _visual != null:
		_visual.position = (render_prev - position) * (1.0 - alpha)


## Visual only. The circle grows from 1x to SLOWMO_CIRCLE_MAX_MULT x the bullet radius as time slows.
func set_slowmo_amount(amount: float) -> void:
	if absf(amount - _slowmo_amount) > 0.001 and _visual != null:
		_visual.queue_redraw()
	_slowmo_amount = amount


func _draw_visual() -> void:
	var c: Color = Palette.player_color(owner_id)
	if _slowmo_amount > 0.001:
		var r: float = radius * lerpf(1.0, SLOWMO_CIRCLE_MAX_MULT, _slowmo_amount)
		_visual.draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(c, 0.5), 1.0)
	# Short trail behind the bullet; brighter and longer once reflected.
	var speed: float = velocity.length()
	if state != State.HELD and speed > 1.0:
		var back: Vector2 = -velocity / speed
		var deflected: bool = state == State.DEFLECTED
		var trail: float = clampf(speed * 0.035, 5.0, 16.0) * (1.6 if deflected else 1.0)
		_visual.draw_line(Vector2.ZERO, back * trail, Color(c, 0.75 if deflected else 0.45), 3.0)
		_visual.draw_line(Vector2.ZERO, back * trail * 0.6, Color(1, 1, 1, 0.9 if deflected else 0.55), 1.0)
	_visual.draw_circle(Vector2.ZERO, radius + 1.0, Color(c, 0.4))
	_visual.draw_circle(Vector2.ZERO, radius, c)
	_visual.draw_circle(Vector2.ZERO, maxf(radius - 1.5, 1.0), Color(1, 1, 0.95)) 
