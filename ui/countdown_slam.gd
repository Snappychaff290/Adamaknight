class_name CountdownSlam
extends Control
## The "3, 2, 1, GO!" countdown: huge pixel-font numbers that SLAM onto the screen. Each
## one drops in from 3x size, hits with a squash-and-wobble, a white flash, a shake,
## impact streaks and a camera jolt, then hangs there until the next one. Visual only.

## Font pixel size in layout pixels (one glyph = 3x5 of these).
const PIXEL: int = 8
## Seconds the number takes to fall in, before the impact.
const DROP_TIME: float = 0.1

## Shaken on impact (optional).
var camera: ShakeCamera
var _text: String = ""
var _color: Color = Color.WHITE
var _t: float = 10.0
var _rng := RandomNumberGenerator.new()  # visual-only randomness


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Slams `text` in (restarts the animation).
func slam(text: String, color: Color) -> void:
	_text = text
	_color = color
	_t = 0.0
	visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	var before: float = _t
	_t += delta
	if before < DROP_TIME and _t >= DROP_TIME and camera != null:
		camera.add_trauma(0.35 if _text == "GO!" else 0.22)
		camera.add_kick(Vector2.DOWN, 4.0)
	queue_redraw()


func _draw() -> void:
	if _text == "":
		return
	var center: Vector2 = size * 0.5 + Vector2(0, -20)
	var w: float = float(PixelText.text_width(_text, PIXEL))
	var h: float = float(PixelText.GLYPH_H * PIXEL)
	var scale_xy := Vector2.ONE
	var shake := Vector2.ZERO
	var flash: float = 0.0
	var alpha: float = 1.0
	if _t < DROP_TIME:
		# Falling in: huge and see-through, accelerating toward the screen.
		var k: float = _t / DROP_TIME
		scale_xy = Vector2.ONE * lerpf(3.2, 1.0, k * k)
		alpha = lerpf(0.3, 1.0, k)
	else:
		var since: float = _t - DROP_TIME
		# Impact: squash wide, then wobble back to shape.
		var wobble: float = exp(-since * 16.0) * cos(since * 42.0)
		scale_xy = Vector2(1.0 + 0.28 * wobble, 1.0 - 0.22 * wobble)
		var amp: float = 5.0 * exp(-since * 12.0)
		shake = Vector2(_rng.randf_range(-amp, amp), _rng.randf_range(-amp, amp)).round()
		flash = clampf(1.0 - since / 0.12, 0.0, 1.0)
		_draw_impact(center, w, h, since)
	# Squash around the BOTTOM of the text (it lands), centered horizontally.
	var base: Vector2 = (center + Vector2(0, h * 0.5) + shake).round()
	draw_set_transform(base, 0.0, scale_xy)
	var at := Vector2(-w * 0.5, -h).round()
	var dark := Color(0.08, 0.04, 0.08, alpha)
	# Chunky outline (one font pixel all around), a deep drop shadow, then the face.
	for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1),
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		PixelText._draw_glyphs(self, at + o * PIXEL, _text, dark, PIXEL)
	PixelText._draw_glyphs(self, at + Vector2(PIXEL, PIXEL) * 1.5, _text, Color(0, 0, 0, 0.5 * alpha), PIXEL)
	PixelText._draw_glyphs(self, at + Vector2(0, PIXEL * 0.5), _text, Color(_color.darkened(0.45), alpha), PIXEL)
	PixelText._draw_glyphs(self, at, _text, Color(_color.lerp(Color.WHITE, flash), alpha), PIXEL)
	draw_set_transform(Vector2.ZERO)


## Impact streaks bursting out from the landing, plus a quick screen flash.
func _draw_impact(center: Vector2, w: float, h: float, since: float) -> void:
	if since > 0.3:
		return
	var k: float = since / 0.3
	if since < 0.06:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.12 * (1.0 - since / 0.06)))
	var count: int = 12
	for i: int in count:
		var angle: float = TAU * float(i) / float(count) + 0.2
		var dir := Vector2.RIGHT.rotated(angle)
		var start: float = maxf(w, h) * 0.55 + 60.0 * k
		var length: float = 26.0 * (1.0 - k)
		var col := Color(1, 1, 0.85, 1.0 - k)
		# Pixel streak: a run of 3x3 blocks.
		for step: int in int(length / 3.0):
			var p: Vector2 = (center + dir * (start + step * 3.0)).round()
			draw_rect(Rect2(p, Vector2(3, 3)), col)
