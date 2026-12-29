extends Node2D
## A standing torch: an iron pole, a pixel flame, rising embers and a flickering light.
## Visual only. Position it at the flame; `solids` is used to find the ground below it.

## Light at rest; it flickers around this.
@export var light_energy: float = 1.0
@export var light_scale: float = 2.2
## How far the flame sits above the ground at least.
const MIN_HEIGHT: float = 12.0
## Further than this from the ground the torch hangs on the wall instead.
const MAX_POLE: float = 40.0
## Half-width of the flame per row, bottom to top.
const SHAPE: Array[int] = [1, 2, 2, 2, 1, 1, 1, 0, 0]
const FLAME_FPS: float = 14.0

var solids: Array[Rect2] = []
var _pole: float = 8.0
var _on_wall: bool = true
var _flame: Node2D
var _light: PointLight2D
var _time: float = 0.0


func _ready() -> void:
	z_index = -2
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ground: float = INF
	for r: Rect2 in solids:
		if position.x >= r.position.x and position.x < r.end.x and r.position.y >= position.y - 1.0:
			ground = minf(ground, r.position.y)
	if ground - position.y <= MAX_POLE:
		position.y = minf(position.y, ground - MIN_HEIGHT)
		_pole = ground - position.y
		_on_wall = false
	_time = position.x * 0.37  # torches don't flicker in step
	_flame = Node2D.new()
	_flame.material = FxResources.unshaded_material()
	_flame.draw.connect(_draw_flame)
	add_child(_flame)
	_light = PointLight2D.new()
	_light.texture = FxResources.light_texture()
	_light.color = Color(1.0, 0.6, 0.3)
	_light.texture_scale = light_scale
	_light.position = Vector2(0, -3)
	add_child(_light)


func _process(delta: float) -> void:
	_time += delta
	_light.energy = light_energy * (0.92 + 0.06 * sin(_time * 9.0) + 0.05 * sin(_time * 23.0 + 1.0))
	_flame.queue_redraw()


func _draw() -> void:
	var iron := Color(0.3, 0.28, 0.33)
	draw_rect(Rect2(-1, 1, 2, _pole - 1.0), iron.darkened(0.25))
	draw_rect(Rect2(-1, 1, 1, _pole - 1.0), iron.lightened(0.15))
	draw_rect(Rect2(-3, 0, 6, 1), iron.lightened(0.25))  # bowl
	draw_rect(Rect2(-2, 1, 4, 2), iron)
	if _on_wall:
		draw_rect(Rect2(-2, _pole - 3.0, 4, 4), iron.darkened(0.4))
	else:
		draw_rect(Rect2(-3, _pole - 1.0, 6, 1), iron.darkened(0.1))


func _draw_flame() -> void:
	var step: float = floorf(_time * FLAME_FPS)
	_flame_layer(SHAPE.size(), 1, step, Color(0.93, 0.33, 0.12))
	_flame_layer(6, 0, step, Color(1.0, 0.65, 0.2))
	_flame_layer(3, -1, step, Color(1.0, 0.95, 0.7))
	for i: int in 3:  # embers
		var life: float = fposmod(_time * 0.55 + i / 3.0, 1.0)
		var at := Vector2(sin(_time * 2.0 + i * 2.1) * 4.0 * life, -8.0 - life * 22.0).round()
		_flame.draw_rect(Rect2(at, Vector2.ONE), Color(1.0, 0.6, 0.25, 1.0 - life))


## One color of the flame: rows from the bowl up, wobbling more toward the tip.
func _flame_layer(rows: int, grow: int, step: float, color: Color) -> void:
	for y: int in rows:
		var half: int = SHAPE[y] + grow - (1 if y >= 6 else 0)
		if half < 0:
			continue
		var bend: float = roundf(sin(step * 0.9 + y * 0.8) * y * 0.2)
		_flame.draw_rect(Rect2(bend - half, -y - 1, half * 2 + 1, 1), color)
