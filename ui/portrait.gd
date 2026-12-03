class_name Portrait
extends Control
## HUD profile picture: the player's helmet and shoulders (their idle frame + helmet, in
## their armor color) in a small framed box, drawn 1:1 on the pixel grid. While the player
## is dead a big tilted pixelated red X pops in over it (stays while eliminated).

const SIZE: Vector2 = Vector2(22, 22)

var player: Player
var _body: Texture2D
var _helmet: Texture2D
var _x_time: float = 0.0
var _was_alive: bool = true


func setup(p: Player) -> void:
	player = p
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frames: Array[Texture2D] = Player.load_frames(Player.ANIM_DIR.path_join("idle"))
	if not frames.is_empty():
		_body = Player.tinted(frames[0], p.color)
	else:
		_body = Player._make_body_texture(p.color)
	var helmet: Texture2D = Player.helmet_texture(Palette.player_helmet(p.player_id))
	if helmet != null:
		_helmet = Player.tinted(helmet, p.color)


func _process(delta: float) -> void:
	if player == null:
		return
	if not player.alive and _was_alive:
		_x_time = 0.0  # just died: pop the X in
	_was_alive = player.alive
	_x_time += delta
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var c: Color = player.color
	draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.06, 0.05, 0.09))
	var dim := Color(1, 1, 1, 1) if player.alive else Color(0.45, 0.45, 0.5, 1)
	# Body: the top 20x20 of the (padded) frame, shown inside the 1 px border.
	if _body != null:
		draw_texture_rect_region(_body, Rect2(Vector2.ONE, SIZE - Vector2(2, 2)),
			Rect2(Vector2(1, 1), SIZE - Vector2(2, 2)), dim)
	if _helmet != null:
		# Helmet art pixel (0,0) sits at body-frame pixel HELMET_OFFSET (both padded by 1).
		var at := Vector2.ONE + Vector2(Player.HELMET_OFFSET) - Vector2.ONE
		var src := Rect2(Vector2.ZERO, _helmet.get_size())
		var dst := Rect2(at, src.size)
		var clip := Rect2(Vector2.ONE, SIZE - Vector2(2, 2))
		var shown := dst.intersection(clip)
		if shown.size.x > 0.0 and shown.size.y > 0.0:
			draw_texture_rect_region(_helmet, shown, Rect2(shown.position - at, shown.size), dim)
	draw_rect(Rect2(Vector2.ZERO, SIZE), c if player.alive else c.darkened(0.5), false, 1.0)
	if not player.alive:
		_draw_x()


## Big tilted pixel-art X, shaded like the sprites: drop shadow, dark outline, a dark-red
## underside, red body and a light highlight along the top-left edge of each stroke (light
## from the top-left). Pops in (overshoots) when the player dies.
func _draw_x() -> void:
	var pop: float = clampf(_x_time / 0.15, 0.0, 1.0)
	var grow: float = lerpf(1.8, 1.0, pop * pop)
	var half: float = 16.0 * grow
	var tilt: float = deg_to_rad(-12.0)
	var center: Vector2 = SIZE * 0.5
	var points: Array[Vector2] = []
	for diag: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		var dir: Vector2 = diag.normalized().rotated(tilt)
		for step: int in int(half * 2.0) + 1:
			var p: Vector2 = (center + dir * (float(step) - half)).round()
			if not points.has(p):
				points.append(p)
	var shadow := Color(0, 0, 0, 0.45)
	var outline := Color(0.14, 0.02, 0.04)
	var dark := Color(0.5, 0.04, 0.07)
	var body := Color(0.88, 0.13, 0.13)
	var light := Color(1.0, 0.55, 0.45)
	# Each pass covers every point before the next, so strokes merge cleanly at the cross.
	for p: Vector2 in points:
		draw_rect(Rect2(p + Vector2(-2, -1), Vector2(7, 7)), shadow)  # drop shadow (down-right)
	for p: Vector2 in points:
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(7, 7)), outline)
	for p: Vector2 in points:
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), dark)  # shaded underside
	for p: Vector2 in points:
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), body)  # lit body (top-left 4x4)
	for p: Vector2 in points:
		draw_rect(Rect2(p - Vector2(2, 2), Vector2(2, 1)), light)  # highlight edge
	# A bright glint where the strokes cross.
	var c: Vector2 = center.round()
	draw_rect(Rect2(c - Vector2(2, 2), Vector2(3, 2)), Color(1, 0.85, 0.8))
