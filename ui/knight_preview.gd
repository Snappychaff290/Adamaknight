class_name KnightPreview
extends Control
## Live preview of a player's knight for match setup: the idle animation with the arm,
## armor in the slot's chosen color (same baked tint as in a match). Dimmed when the
## slot is OFF. Menu-only, visual only.

## Art pixels -> menu pixels (whole numbers keep the pixels even).
var zoom: float = 2.0

var _color: Color = Color(-1, -1, -1)
var _helmet_name: String = ""
var _frames: Array[Texture2D] = []
var _arm: Texture2D
var _helmet: Texture2D
var _time: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(0, Player.BODY_SIZE.y * zoom + 4.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows the knight in `col` wearing `helmet_name`; `active` false dims it (slot OFF).
func set_knight(col: Color, helmet_name: String, active: bool) -> void:
	modulate = Color(1, 1, 1, 1.0 if active else 0.3)
	if col == _color and helmet_name == _helmet_name:
		return
	_color = col
	_helmet_name = helmet_name
	_frames.clear()
	for frame: Texture2D in Player.load_frames(Player.ANIM_DIR.path_join("idle")):
		_frames.append(Player.tinted(frame, col))
	if _frames.is_empty():
		_frames.append(Player._make_body_texture(col))
	var arm: Texture2D = Player.arm_texture()
	_arm = Player.tinted(arm, col) if arm != null else null
	var helmet: Texture2D = Player.helmet_texture(helmet_name)
	_helmet = Player.tinted(helmet, col) if helmet != null else null
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _frames.is_empty():
		return
	var tex: Texture2D = _frames[int(_time * float(Player.ANIM_FPS["idle"])) % _frames.size()]
	var tex_size: Vector2 = tex.get_size()
	# Centered, feet near the bottom, whole art pixels.
	var origin := Vector2(roundf(size.x * 0.5), size.y - 2.0 - tex_size.y * zoom * 0.5 + 1.0 * zoom)
	draw_set_transform(origin, 0.0, Vector2(zoom, zoom))
	var body_at: Vector2 = (-tex_size * 0.5).round()
	draw_texture(tex, body_at)
	if _helmet != null:
		draw_texture(_helmet, Player.helmet_position(tex_size, _helmet.get_size(), false).round())
	if _arm == null:
		return
	var body_joint: Vector2i = Player.joint_of(tex)
	var arm_joint: Vector2i = Player.joint_of(_arm)
	if body_joint.x < 0 or arm_joint.x < 0:
		return
	# Arm hangs straight down (as drawn), joint on joint.
	draw_texture(_arm, body_at + Vector2(body_joint - arm_joint))
