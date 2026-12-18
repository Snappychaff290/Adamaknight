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

@export_group("Follow (levels wider than one screen)")
## Pixels kept between the outermost players and the screen edge.
@export var follow_margin: Vector2 = Vector2(140, 90)
## How far the camera may zoom out to keep both players in view (1 = never zoom).
## The game renders at the screen's native resolution (stretch mode "canvas_items"), so
## zoomed-out characters stay crisp. Off-screen players still get HUD edge arrows.
@export var min_zoom: float = 0.34
## Follow / zoom responsiveness (per second).
@export var follow_speed: float = 6.0
@export var zoom_speed: float = 3.0
@export_group("")

var trauma: float = 0.0
## When set, the camera follows the living players of this world inside `bounds`.
var follow_world: GameWorld
## Player ids the camera keeps in view (empty = everyone). Set to this machine's humans:
## AI and online players don't need screen space (off-screen ones get HUD edge arrows).
var follow_ids: Array[int] = []
var bounds: Rect2 = Rect2(0, 0, 640, 360)
var _base_zoom: float = 1.0
## Smooth (sub-pixel) camera focus while following. The Camera2D itself sits on whole
## art pixels (so the pixel grid never wobbles); `subpixel()` is the leftover fraction,
## which PixelView applies as a smooth screen-space shift.
var _focus: Vector2 = Vector2.ZERO
var _focus_ready: bool = false

## The 640x360 layout the zoom is relative to.
const BASE_VIEW: Vector2 = Vector2(640, 360)
var _kick: Vector2 = Vector2.ZERO
var _kick_velocity: Vector2 = Vector2.ZERO
var _zoom_punch: float = 0.0
var _rng := RandomNumberGenerator.new()


## Sub-pixel part of the camera position (art pixels): where the smooth focus is
## relative to the whole-pixel Camera2D position.
func subpixel() -> Vector2:
	return (_focus - position) if _focus_ready else Vector2.ZERO


## Current zoom (follow zoom x zoom punch): < 1 shows more of the level.
func view_zoom() -> float:
	return _base_zoom * (1.0 + _zoom_punch)


func add_trauma(amount: float) -> void:
	trauma = minf(trauma + amount, 1.0)


## Punch the camera about `pixels` along `dir`, then spring back.
func add_kick(dir: Vector2, pixels: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	_kick_velocity += dir.normalized() * pixels * sqrt(kick_stiffness)


## Briefly zoom in by `amount` (0.05 = 5%).
func add_zoom_punch(amount: float) -> void:
	if amount <= 0.0:
		return
	_zoom_punch = maxf(_zoom_punch, amount)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 1.0 / 30.0)
	trauma = maxf(trauma - decay_per_second * dt, 0.0)
	_kick_velocity += (-kick_stiffness * _kick - kick_damping * _kick_velocity) * dt
	_kick += _kick_velocity * dt
	_zoom_punch = maxf(_zoom_punch - zoom_decay_per_second * dt, 0.0)
	if follow_world != null:
		_follow(dt)
	# The zoom is NOT applied here: PixelView resizes the art-pixel viewport instead, so
	# the pixel grid never changes. (Without a PixelView the camera simply doesn't zoom.)
	zoom = Vector2.ONE
	var s: float = trauma * trauma
	var random_part := Vector2(_rng.randf_range(-1.0, 1.0) * max_offset.x * s,
		_rng.randf_range(-1.0, 1.0) * max_offset.y * s)
	offset = (random_part + _kick).round()


## Center on the players (their drawn positions), zoom out just enough to keep them all
## in view, and never show outside the level bounds.
func _follow(dt: float) -> void:
	if not _focus_ready:
		_focus = position
		_focus_ready = true
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Player in follow_world.players:
		if not p.alive or p.sprite == null:
			continue
		if not follow_ids.is_empty() and not follow_ids.has(p.player_id):
			continue
		var at: Vector2 = p.sprite.global_position
		lo = lo.min(at)
		hi = hi.max(at)
	var view: Vector2 = BASE_VIEW
	if lo.x != INF:
		var need: Vector2 = (hi - lo) + follow_margin * 2.0
		var fit: float = minf(view.x / maxf(need.x, 1.0), view.y / maxf(need.y, 1.0))
		# Never zoom out further than needed to see the whole level.
		var whole_level: float = minf(view.x / bounds.size.x, view.y / bounds.size.y)
		var target_zoom: float = clampf(fit, maxf(min_zoom, whole_level), 1.0)
		_base_zoom = lerpf(_base_zoom, target_zoom, 1.0 - exp(-zoom_speed * dt))
		_focus = _focus.lerp((lo + hi) * 0.5, 1.0 - exp(-follow_speed * dt))
	# Clamp so the view stays inside the level.
	var half: Vector2 = view / (2.0 * _base_zoom)
	var min_pos: Vector2 = bounds.position + half
	var max_pos: Vector2 = bounds.end - half
	_focus.x = bounds.get_center().x if min_pos.x > max_pos.x else clampf(_focus.x, min_pos.x, max_pos.x)
	_focus.y = bounds.get_center().y if min_pos.y > max_pos.y else clampf(_focus.y, min_pos.y, max_pos.y)
	position = _focus.round()  # whole art pixels; the fraction is applied by PixelView
