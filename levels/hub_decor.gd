class_name HubDecor
extends Node2D
## Hub scenery: the doors, the wardrobe cabinet and the lobby lever, each with a light and
## a pixel-font sign. Visual only.
##
## Door art: the first PNG found under DOOR_DIR (e.g. doors/stone_arch/). Its #00ff00
## pixels are the doorway: they're cut out of the normal sprite and drawn by a second
## sprite with fx/portal.gdshader (a spinning pixel spiral in the door's color, unshaded so
## it glows in the dark). Without art the doors are drawn in code.

var doors: Array = []
var door_size: Vector2 = Vector2(26, 40)
var floor_y: float = 340.0
## Door the knight is standing at (-1 = none): its sign brightens and shows `prompt`.
var highlight: int = -1
## "E" / "N" = a keycap with that letter, "PAD" = a d-pad icon with UP pressed.
var prompt: String = "E"
## The lobby lever's position (thrown = lobby open).
var lever_on: bool = false
var _signs: Node2D
var _lever_light: PointLight2D
const DOOR_DIR: String = "res://assets/sprites/doors"
const PORTAL_SHADER: Shader = preload("res://fx/portal.gdshader")
## Hand-drawn door (null = draw doors in code) and its height (signs sit above it).
var _door_art: Texture2D
var _door_height: float = 0.0
## Drawn above the door sprites (boards on the boarded-up door).
var _over: Node2D
var _time: float = 0.0


func _ready() -> void:
	z_index = -1
	_door_art = _find_door_art(DOOR_DIR)
	_over = Node2D.new()
	_over.z_index = 1
	_over.draw.connect(_draw_over)
	add_child(_over)
	if _door_art != null:
		_door_height = _door_art.get_size().y
		for d: Array in doors:
			if d[2] != "wardrobe" and d[2] != "lever":
				_add_door_sprites(float(d[1]), d[3], d[2] != "")
	_over.queue_redraw()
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
		light.position = Vector2(float(d[1]), floor_y - maxf(door_size.y, _door_height) - 6.0)
		add_child(light)
		if d[2] == "lever":
			light.position.y = floor_y - 20.0
			_lever_light = light


func _process(delta: float) -> void:
	_time += delta
	if _lever_light != null:
		_lever_light.color = Color(0.4, 1.0, 0.45) if lever_on else Color(1.0, 0.4, 0.3)
		_lever_light.energy = 0.9 if lever_on else 0.4
	queue_redraw()
	_signs.queue_redraw()


func _draw() -> void:
	for d: Array in doors:
		var x: float = float(d[1])
		var col: Color = d[3]
		var rect := Rect2(Vector2(x - door_size.x * 0.5, floor_y - door_size.y), door_size)
		if d[2] == "wardrobe":
			_draw_wardrobe(rect, col)
			continue
		if d[2] == "lever":
			_draw_lever(x)
			continue
		if _door_art != null:
			continue  # door sprites (boards for the boarded-up one: _draw_over)
		draw_rect(rect.grow(3), Color(0.18, 0.13, 0.11))                     # frame
		draw_rect(rect, Color(0.05, 0.04, 0.07))                              # doorway
		draw_rect(Rect2(rect.position - Vector2(3, 5), Vector2(rect.size.x + 6, 3)), col.darkened(0.2))  # lintel
		if d[2] == "":
			_draw_boards(rect)  # boarded up: more to come
		else:
			draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(rect.size.x - 4, 2)), Color(col, 0.35))  # glow inside


func _draw_boards(rect: Rect2, canvas: CanvasItem = null) -> void:
	var c: CanvasItem = canvas if canvas != null else self
	for i: int in 3:
		var y: float = rect.position.y + 8.0 + i * 11.0
		c.draw_rect(Rect2(Vector2(rect.position.x - 2, y), Vector2(rect.size.x + 4, 4)), Color(0.4, 0.28, 0.18))
		c.draw_rect(Rect2(Vector2(rect.position.x - 2, y + 3), Vector2(rect.size.x + 4, 1)), Color(0.25, 0.17, 0.1))


## Above the door sprites: boards across the boarded-up door's arch.
func _draw_over() -> void:
	if _door_art == null:
		return
	for d: Array in doors:
		if d[2] == "":
			var rect := Rect2(Vector2(float(d[1]) - door_size.x * 0.5, floor_y - door_size.y), door_size)
			_draw_boards(rect, _over)


## The door art (normal sprite, doorway cut out) + its portal sprite, centered on `x` and
## standing on the floor. `open` = false: a dim, slow portal (the boarded-up door).
func _add_door_sprites(x: float, col: Color, open: bool) -> void:
	var size: Vector2 = _door_art.get_size()
	var at := Vector2(roundf(x - size.x * 0.5), floor_y - size.y)
	var img: Image = _door_art.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i(-1, -1)
	var frame_img: Image = img.duplicate()
	for py: int in img.get_height():
		for px: int in img.get_width():
			var c: Color = img.get_pixel(px, py)
			if c.a > 0.5 and c.r8 == 0 and c.g8 == 255 and c.b8 == 0:
				frame_img.set_pixel(px, py, Color(0, 0, 0, 0))  # the doorway: portal goes here
				lo = Vector2i(mini(lo.x, px), mini(lo.y, py))
				hi = Vector2i(maxi(hi.x, px), maxi(hi.y, py))
	var frame := Sprite2D.new()
	frame.texture = ImageTexture.create_from_image(frame_img)
	frame.centered = false
	frame.position = at
	add_child(frame)
	if hi.x < 0:
		return  # no doorway pixels
	var portal := Sprite2D.new()
	portal.texture = _door_art
	portal.centered = false
	portal.position = at
	var mat := ShaderMaterial.new()
	mat.shader = PORTAL_SHADER
	mat.set_shader_parameter("portal_color", col if open else col.darkened(0.5))
	mat.set_shader_parameter("center_px", (Vector2(lo) + Vector2(hi) + Vector2.ONE) * 0.5)
	mat.set_shader_parameter("size_px", size)
	mat.set_shader_parameter("spin_speed", 3.0 if open else 0.6)
	portal.material = mat
	portal.show_behind_parent = false
	add_child(portal)
	move_child(portal, frame.get_index())  # behind the frame (the arch overlaps it)


## First PNG under `dir` (looks into sub-folders too), loaded as-is.
static func _find_door_art(dir: String) -> Texture2D:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(dir):
		var name_only: String = file.trim_suffix(".import").trim_suffix(".remap")
		if name_only.get_extension().to_lower() == "png" and not files.has(name_only):
			files.append(name_only)
	files.sort()
	if not files.is_empty():
		return load(dir.path_join(files[0]))
	var subdirs: PackedStringArray = DirAccess.get_directories_at(dir)
	subdirs.sort()
	for sub: String in subdirs:
		var found: Texture2D = _find_door_art(dir.path_join(sub))
		if found != null:
			return found
	return null


## The lobby lever: a base on the floor and a handle thrown left (closed) or right (open).
func _draw_lever(x: float) -> void:
	var base := Rect2(Vector2(x - 8, floor_y - 5), Vector2(16, 5))
	draw_rect(base, Color(0.2, 0.18, 0.22))
	draw_rect(base.grow(-1), Color(0.35, 0.33, 0.38))
	var pivot := Vector2(x, floor_y - 5)
	var tip: Vector2 = pivot + Vector2(7 if lever_on else -7, -14)
	draw_line(pivot, tip, Color(0.25, 0.2, 0.15), 3.0)
	draw_line(pivot, tip, Color(0.55, 0.45, 0.3), 1.0)
	draw_rect(Rect2(tip - Vector2(2, 2), Vector2(4, 4)), Color(0.4, 1.0, 0.45) if lever_on else Color(1.0, 0.35, 0.3))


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
		if d[2] == "lever":
			text = "LOBBY: OPEN" if lever_on else "OPEN LOBBY"
		var w: float = float(PixelText.text_width(text))
		var sign_y: float = floor_y - (30.0 if d[2] == "lever" else maxf(door_size.y, _door_height) + 12.0)
		var at := Vector2(float(d[1]) - w * 0.5, sign_y).round()
		var col: Color = d[3]
		var lit: bool = i == highlight
		PixelText.draw_on(_signs, at, text, col.lerp(Color.WHITE, 0.4) if lit else (col if d[2] != "" else Color(col, 0.6)))
		if lit:
			# Interact prompt, bobbing above the sign: a keycap or a d-pad icon.
			var bob: float = roundf(sin(_time * 6.0))
			var center := Vector2(float(d[1]), at.y - 9.0 + bob).round()
			if d[2] == "":
				var locked: String = "LOCKED"
				PixelText.draw_on(_signs, center - Vector2(PixelText.text_width(locked) * 0.5, 2), locked, Color(1, 1, 1, 0.8))
			elif prompt == "PAD":
				_draw_dpad_icon(center)
			else:
				_draw_key_icon(center, prompt)


## Keyboard prompt: a little keycap with the key's letter on it.
func _draw_key_icon(center: Vector2, key: String) -> void:
	var cap := Rect2(center - Vector2(5, 5), Vector2(11, 11))
	_signs.draw_rect(cap.grow(1), Color(0.05, 0.04, 0.07))           # outline
	_signs.draw_rect(cap, Color(0.55, 0.52, 0.6))                    # key side (shadow)
	_signs.draw_rect(Rect2(cap.position, Vector2(11, 9)), Color(0.9, 0.88, 0.95))  # key top
	var w: float = float(PixelText.text_width(key))
	PixelText._draw_glyphs(_signs, (cap.position + Vector2(5.5 - w * 0.5, 2)).round(), key, Color(0.1, 0.08, 0.12), 1)


## Gamepad prompt: a d-pad with the UP arm pressed (lit).
func _draw_dpad_icon(center: Vector2) -> void:
	var dark := Color(0.05, 0.04, 0.07)
	var arm := Color(0.45, 0.43, 0.5)
	var lit := Color(1.0, 1.0, 0.95)
	var c: Vector2 = center - Vector2(2, 2)
	# Outline: a plus shape one pixel bigger all round.
	_signs.draw_rect(Rect2(c + Vector2(-5, -1), Vector2(15, 7)), dark)
	_signs.draw_rect(Rect2(c + Vector2(-1, -5), Vector2(7, 15)), dark)
	# Arms (left, right, down, center), then UP lit.
	_signs.draw_rect(Rect2(c + Vector2(-4, 0), Vector2(4, 5)), arm)
	_signs.draw_rect(Rect2(c + Vector2(5, 0), Vector2(4, 5)), arm)
	_signs.draw_rect(Rect2(c + Vector2(0, 5), Vector2(5, 4)), arm)
	_signs.draw_rect(Rect2(c, Vector2(5, 5)), arm.darkened(0.2))
	_signs.draw_rect(Rect2(c + Vector2(0, -4), Vector2(5, 4)), lit)
