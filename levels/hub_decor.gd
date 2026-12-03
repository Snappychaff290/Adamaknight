class_name HubDecor
extends Node2D
## Hub scenery: the doors (frame, lintel in the door's color, a light, a pixel-font sign)
## and the wardrobe cabinet. Visual only.

var doors: Array = []
var door_size: Vector2 = Vector2(26, 40)
var floor_y: float = 340.0
## Door the knight is standing at (-1 = none): its sign brightens and shows `prompt`.
var highlight: int = -1
var prompt: String = "E"
var _signs: Node2D
var _time: float = 0.0


func _ready() -> void:
	z_index = -1
	_signs = Node2D.new()
	_signs.material = FxResources.unshaded_material()  # signs readable in the dark
	_signs.z_index = 1
	_signs.draw.connect(_draw_signs)
	add_child(_signs)
	for d: Array in doors:
		var light := PointLight2D.new()
		light.texture = FxResources.light_texture()
		light.color = d[3]
		light.energy = 0.8 if d[2] != "" else 0.25
		light.texture_scale = 1.3
		light.position = Vector2(float(d[1]), floor_y - door_size.y - 6.0)
		add_child(light)


func _process(delta: float) -> void:
	_time += delta
	_signs.queue_redraw()


func _draw() -> void:
	for d: Array in doors:
		var x: float = float(d[1])
		var col: Color = d[3]
		var rect := Rect2(Vector2(x - door_size.x * 0.5, floor_y - door_size.y), door_size)
		if d[2] == "wardrobe":
			_draw_wardrobe(rect, col)
			continue
		draw_rect(rect.grow(3), Color(0.18, 0.13, 0.11))                     # frame
		draw_rect(rect, Color(0.05, 0.04, 0.07))                              # doorway
		draw_rect(Rect2(rect.position - Vector2(3, 5), Vector2(rect.size.x + 6, 3)), col.darkened(0.2))  # lintel
		if d[2] == "":
			# Boarded up: more to come.
			for i: int in 3:
				var y: float = rect.position.y + 8.0 + i * 11.0
				draw_rect(Rect2(Vector2(rect.position.x - 2, y), Vector2(rect.size.x + 4, 4)), Color(0.4, 0.28, 0.18))
		else:
			draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(rect.size.x - 4, 2)), Color(col, 0.35))  # glow inside


func _draw_wardrobe(rect: Rect2, col: Color) -> void:
	var body := Rect2(rect.position - Vector2(4, 6), rect.size + Vector2(8, 6))
	draw_rect(body, Color(0.32, 0.2, 0.14))
	draw_rect(body.grow(-2), Color(0.45, 0.3, 0.2))
	var mid: float = body.get_center().x
	draw_line(Vector2(mid, body.position.y + 3), Vector2(mid, body.end.y - 3), Color(0.25, 0.15, 0.1), 1.0)
	draw_rect(Rect2(Vector2(mid - 3, body.get_center().y), Vector2(2, 2)), col)  # knobs
	draw_rect(Rect2(Vector2(mid + 1, body.get_center().y), Vector2(2, 2)), col)
	draw_rect(Rect2(body.position + Vector2(-2, -3), Vector2(body.size.x + 4, 3)), Color(0.25, 0.15, 0.1))


func _draw_signs() -> void:
	for i: int in doors.size():
		var d: Array = doors[i]
		var text: String = d[0]
		var w: float = float(PixelText.text_width(text))
		var at := Vector2(float(d[1]) - w * 0.5, floor_y - door_size.y - 16.0).round()
		var col: Color = d[3]
		var lit: bool = i == highlight
		PixelText.draw_on(_signs, at, text, col.lerp(Color.WHITE, 0.4) if lit else (col if d[2] != "" else Color(col, 0.6)))
		if lit:
			# Interact prompt, bobbing above the sign: "[E]" / "[UP]".
			var label: String = "[%s]" % prompt if d[2] != "" else "LOCKED"
			var pw: float = float(PixelText.text_width(label))
			var bob: float = roundf(sin(_time * 6.0))
			PixelText.draw_on(_signs, Vector2(float(d[1]) - pw * 0.5, at.y - 9.0 + bob).round(), label, Color(1, 1, 1, 0.9))
