class_name ComicText
extends Node2D
## Chunky comic-book impact word ("BONK!", "CLANG!", "KABOOM!") that pops in big, wobbles,
## drifts up and fades. Visual only.

var text: String = ""
var color: Color = Color(1, 0.9, 0.3)
var font_size: int = 12
var duration: float = 0.75
var _t: float = 0.0
var _tilt: float = 0.0


static func spawn(parent: Node, pos: Vector2, word: String, word_color: Color = Color(1, 0.9, 0.3),
		size: int = 12, seconds: float = 0.75) -> void:
	var n := ComicText.new()
	n.position = pos.round() + Vector2(randf_range(-4.0, 4.0), -8.0)
	n.text = word
	n.color = word_color
	n.font_size = size
	n.duration = seconds
	n._tilt = deg_to_rad(randf_range(-14.0, 14.0))  # visual-only randomness
	n.material = FxResources.unshaded_material()
	n.z_index = 30
	parent.add_child(n)


func _process(delta: float) -> void:
	_t += delta / duration
	if _t >= 1.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	# Pop: overshoots to 1.35x, settles to 1x; then wobbles a little and fades at the end.
	var pop: float = minf(_t / 0.12, 1.0)
	var s: float = lerpf(0.2, 1.35, pop) if _t < 0.12 else lerpf(1.35, 1.0, minf((_t - 0.12) / 0.12, 1.0))
	var wobble: float = sin(_t * 40.0) * 0.08 * (1.0 - _t)
	var rise: float = -10.0 * _t
	var alpha: float = 1.0 if _t < 0.7 else (1.0 - _t) / 0.3
	draw_set_transform(Vector2(0, rise).round(), _tilt + wobble, Vector2(s, s))
	var font: Font = ThemeDB.fallback_font
	var width: float = 120.0
	var at := Vector2(-width * 0.5, font_size * 0.35)
	# Thick dark outline (2 px), then a drop shadow, then the word.
	for o: Vector2 in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2),
			Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
		draw_string(font, at + o, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, Color(0.08, 0.05, 0.1, alpha))
	draw_string(font, at + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, Color(color.darkened(0.45), alpha))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, Color(color, alpha))
	draw_set_transform(Vector2.ZERO)
