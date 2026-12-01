class_name ShakeCamera
extends Camera2D
## Screen shake (visual only, uses its own unseeded RNG). Three layers:
## - kick: a directional, springy punch along a given direction (hits, recoil);
## - trauma: a little random shake for big moments;
## - zoom punch: a brief zoom-in (reflects).
## Small and short beats big and long.

## Max random offset in pixels at full trauma.
@export var max_offset: Vector2 = Vector2(4, 3)
## Trauma lost per second.
@export var decay_per_second: float = 3.0
## Spring that pulls a directional kick back to center (higher = snappier).
@export var kick_stiffness: float = 900.0
## Damping of the kick spring (higher = fewer wobbles).
@export var kick_damping: float = 26.0
## Zoom punch lost per second.
@export var zoom_decay_per_second: float = 0.5

var trauma: float = 0.0
var _kick: Vector2 = Vector2.ZERO
var _kick_velocity: Vector2 = Vector2.ZERO
var _zoom_punch: float = 0.0
var _rng := RandomNumberGenerator.new()


func add_trauma(amount: float) -> void:
	trauma = minf(trauma + amount, 1.0)


## Punch the camera about `pixels` along `dir`, then spring back.
func add_kick(dir: Vector2, pixels: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	_kick_velocity += dir.normalized() * pixels * sqrt(kick_stiffness)


## Briefly zoom in by `amount` (0.05 = 5%).
func add_zoom_punch(amount: float) -> void:
	_zoom_punch = maxf(_zoom_punch, amount)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 1.0 / 30.0)
	trauma = maxf(trauma - decay_per_second * dt, 0.0)
	_kick_velocity += (-kick_stiffness * _kick - kick_damping * _kick_velocity) * dt
	_kick += _kick_velocity * dt
	_zoom_punch = maxf(_zoom_punch - zoom_decay_per_second * dt, 0.0)
	zoom = Vector2.ONE * (1.0 + _zoom_punch)
	var s: float = trauma * trauma
	var random_part := Vector2(_rng.randf_range(-1.0, 1.0) * max_offset.x * s,
		_rng.randf_range(-1.0, 1.0) * max_offset.y * s)
	offset = (random_part + _kick).round()
