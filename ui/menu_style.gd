class_name MenuStyle
extends RefCounted
## Shared look for menu widgets (placeholder pixel-art UI built from flat boxes).

const TEXT := Color(0.92, 0.9, 0.98)
const DIM := Color(0.62, 0.6, 0.72)
const ACCENT := Color(1.0, 0.55, 0.2)
const PANEL := Color(0.13, 0.12, 0.18, 0.92)
const PANEL_HOVER := Color(0.22, 0.2, 0.3, 0.95)


static func label(text: String, font_size: int = 8, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## A flat button that highlights when focused (keyboard / gamepad) or hovered (mouse).
static func button(text: String, min_width: float = 150.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 18)
	b.add_theme_font_size_override("font_size", 8)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", ACCENT)
	b.add_theme_stylebox_override("normal", _box(PANEL, Color(0.3, 0.28, 0.4)))
	b.add_theme_stylebox_override("hover", _box(PANEL_HOVER, Color(0.6, 0.56, 0.75)))
	b.add_theme_stylebox_override("pressed", _box(PANEL_HOVER, ACCENT))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), ACCENT, false))
	# Hovering with the mouse moves the focus too, so there is only ever one highlight.
	b.mouse_entered.connect(b.grab_focus)
	return b


static func _box(fill: Color, border: Color, draw_center: bool = true) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.draw_center = draw_center
	box.border_color = border
	box.set_border_width_all(1)
	box.set_content_margin_all(3)
	return box
