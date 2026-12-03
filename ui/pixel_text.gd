class_name PixelText
extends Control
## Text drawn with a built-in 3x5 pixel font, one font pixel = one layout pixel, so it
## sits on the same chunky pixel grid as the game art (the UI is otherwise drawn at full
## screen resolution). Upper-case only (lower case is shown as upper case); unknown
## characters show as "?". Has a 1 px drop shadow so it reads over anything.

## 3x5 glyphs, rows top to bottom ("1" = pixel on).
const GLYPHS := {
	"A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
	"C": ["011", "100", "100", "100", "011"], "D": ["110", "101", "101", "101", "110"],
	"E": ["111", "100", "110", "100", "111"], "F": ["111", "100", "110", "100", "100"],
	"G": ["011", "100", "101", "101", "011"], "H": ["101", "101", "111", "101", "101"],
	"I": ["111", "010", "010", "010", "111"], "J": ["001", "001", "001", "101", "010"],
	"K": ["101", "101", "110", "101", "101"], "L": ["100", "100", "100", "100", "111"],
	"M": ["101", "111", "111", "101", "101"], "N": ["110", "101", "101", "101", "101"],
	"O": ["010", "101", "101", "101", "010"], "P": ["110", "101", "110", "100", "100"],
	"Q": ["010", "101", "101", "110", "011"], "R": ["110", "101", "110", "101", "101"],
	"S": ["011", "100", "010", "001", "110"], "T": ["111", "010", "010", "010", "010"],
	"U": ["101", "101", "101", "101", "111"], "V": ["101", "101", "101", "101", "010"],
	"W": ["101", "101", "111", "111", "101"], "X": ["101", "101", "010", "101", "101"],
	"Y": ["101", "101", "010", "010", "010"], "Z": ["111", "001", "010", "100", "111"],
	"0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
	"2": ["110", "001", "010", "100", "111"], "3": ["110", "001", "010", "001", "110"],
	"4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "110", "001", "110"],
	"6": ["011", "100", "110", "101", "010"], "7": ["111", "001", "010", "010", "010"],
	"8": ["010", "101", "010", "101", "010"], "9": ["010", "101", "011", "001", "110"],
	" ": ["000", "000", "000", "000", "000"], ":": ["000", "010", "000", "010", "000"],
	"/": ["001", "001", "010", "100", "100"], ">": ["100", "010", "001", "010", "100"],
	"<": ["001", "010", "100", "010", "001"], "+": ["000", "010", "111", "010", "000"],
	"-": ["000", "000", "111", "000", "000"], ".": ["000", "000", "000", "000", "010"],
	"(": ["010", "100", "100", "100", "010"], ")": ["010", "001", "001", "001", "010"],
	"!": ["010", "010", "010", "000", "010"], "?": ["110", "001", "010", "000", "010"],
	"%": ["101", "001", "010", "100", "101"], "'": ["010", "010", "000", "000", "000"],
	"_": ["000", "000", "000", "000", "111"], "=": ["000", "111", "000", "111", "000"],
}
const GLYPH_W: int = 3
const GLYPH_H: int = 5
## Advance per character (glyph + 1 px gap).
const ADVANCE: int = 4

var text: String = "":
	set(value):
		if value != text:
			text = value
			queue_redraw()
var color: Color = Color.WHITE:
	set(value):
		if value != color:
			color = value
			queue_redraw()
## Font pixel size in layout pixels (1 = smallest, crispest).
var pixel: int = 1:
	set(value):
		pixel = maxi(value, 1)
		queue_redraw()
var shadow: bool = true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func text_width(t: String, px: int = 1) -> int:
	return maxi(t.length() * ADVANCE - 1, 0) * px


## Draws pixel-font text on any canvas item (with the same drop shadow).
static func draw_on(canvas: CanvasItem, at: Vector2, t: String, col: Color, px: int = 1) -> void:
	_draw_glyphs(canvas, at + Vector2(px, px), t, Color(0, 0, 0, 0.75 * col.a), px)
	_draw_glyphs(canvas, at, t, col, px)


static func _draw_glyphs(canvas: CanvasItem, at: Vector2, t: String, col: Color, px: int) -> void:
	var x: int = 0
	for ch: String in t.to_upper():
		var glyph: Array = GLYPHS.get(ch, GLYPHS["?"])
		for row: int in GLYPH_H:
			var bits: String = glyph[row]
			for c: int in GLYPH_W:
				if bits[c] == "1":
					canvas.draw_rect(Rect2(at + Vector2((x + c) * px, row * px), Vector2(px, px)), col)
		x += ADVANCE


func _draw() -> void:
	if shadow:
		_draw_text(Vector2(pixel, pixel), Color(0, 0, 0, 0.75 * color.a))
	_draw_text(Vector2.ZERO, color)


func _draw_text(offset: Vector2, col: Color) -> void:
	var x: int = 0
	for ch: String in text.to_upper():
		var glyph: Array = GLYPHS.get(ch, GLYPHS["?"])
		for row: int in GLYPH_H:
			var bits: String = glyph[row]
			for c: int in GLYPH_W:
				if bits[c] == "1":
					draw_rect(Rect2(offset + Vector2((x + c) * pixel, row * pixel), Vector2(pixel, pixel)), col)
		x += ADVANCE
