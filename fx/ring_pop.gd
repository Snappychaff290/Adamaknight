class_name RingPop
extends Node2D
## A quick expanding ring ("pop") for impacts. Frees itself when done.

var radius_from: float = 2.0
var radius_to: float = 10.0
var duration: float = 0.12
var color: Color = Color.WHITE
var _t: float = 0.0


static func spawn(parent: Node, pos: Vector2, ring_color: Color, from_radius: float,
		to_radius: float, seconds: float) -> void:
	var r := RingPop.new()
	r.position = pos
	r.color = ring_color
	r.radius_from = from_radius
	r.radius_to = to_radius
	r.duration = maxf(seconds, 0.01)
	r.material = FxResources.unshaded_material()
	parent.add_child(r)


func _process(delta: float) -> void:
	_t += delta / duration
	if _t >= 1.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var eased: float = 1.0 - (1.0 - _t) * (1.0 - _t)
	var radius: float = lerpf(radius_from, radius_to, eased)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(color, 1.0 - _t), 1.0)
