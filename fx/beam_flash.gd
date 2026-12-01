class_name BeamFlash
extends Node2D
## The visible trace of an instant (hitscan) beam: drawn along its whole path at once,
## then it thins out and fades. Visual only. Frees itself when done.

var to_point: Vector2 = Vector2.ZERO
var color: Color = Color.WHITE
var width: float = 4.0
var duration: float = 0.18
var _t: float = 0.0


static func spawn(parent: Node, from: Vector2, to: Vector2, beam_color: Color, beam_width: float, seconds: float) -> void:
	var b := BeamFlash.new()
	b.position = from
	b.to_point = to - from
	b.color = beam_color
	b.width = beam_width
	b.duration = maxf(seconds, 0.01)
	b.material = FxResources.unshaded_material()
	parent.add_child(b)


func _process(delta: float) -> void:
	_t += delta / duration
	if _t >= 1.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade: float = 1.0 - _t
	draw_line(Vector2.ZERO, to_point, Color(color, 0.35 * fade), width * 2.5 * fade + 1.0)
	draw_line(Vector2.ZERO, to_point, Color(color, fade), width * fade + 1.0)
	draw_line(Vector2.ZERO, to_point, Color(1, 1, 1, fade), maxf(width * 0.4 * fade, 1.0))
