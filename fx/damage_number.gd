class_name DamageNumber
extends Node2D
## A floating number (or short word) that pops up, drifts up and fades. Visual only.

var text: String = ""
var color: Color = Color.WHITE
var font_size: int = 8
var duration: float = 0.7
var _t: float = 0.0
var _drift: float = 0.0


static func spawn(parent: Node, pos: Vector2, label: String, label_color: Color,
		size: int = 8, seconds: float = 0.7) -> void:
	var n := DamageNumber.new()
	n.position = pos.round()
	n.text = label
	n.color = label_color
	n.font_size = size
	n.duration = seconds
	n._drift = randf_range(-6.0, 6.0)  # visual-only randomness
	n.material = FxResources.unshaded_material()
	n.z_index = 20
	parent.add_child(n)


func _process(delta: float) -> void:
	_t += delta / duration
	if _t >= 1.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var rise: float = 14.0 * (1.0 - (1.0 - _t) * (1.0 - _t))
	var at := Vector2(_drift * _t - 20.0, -6.0 - rise).round()
	var alpha: float = 1.0 if _t < 0.6 else (1.0 - _t) / 0.4
	# 1px dark outline so it reads over anything.
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, at + o, text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, font_size, Color(0, 0, 0, alpha))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 40.0, font_size, Color(color, alpha))
