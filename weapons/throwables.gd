class_name Throwables
extends RefCounted
## Registry of THROWABLES (grenades). Like guns they are referred to by integer id in the
## simulation (Player.throwables, Projectile.weapon_id for Kind.GRENADE, pickups).
## A player carries up to Player.MAX_THROWABLES of them next to their one gun.

## Frag: bounces around and explodes when its fuse runs out.
const FRAG: int = 0
## Stick grenade: same fuse, but also explodes the moment it touches another player.
const STICK: int = 1
const COUNT: int = 2

const NAMES := ["FRAG", "STICK"]
const COLORS := [Color(0.45, 0.75, 0.4), Color(0.85, 0.7, 0.45)]
## Fuse in ticks, counted from the throw (2.5 seconds).
const FUSE_TICKS := [150, 150]
## Explodes on touching a player (other than whoever threw / last batted it).
const IMPACT := [false, true]
const RADIUS := [3.5, 3.5]


static func valid(id: int) -> bool:
	return id >= 0 and id < COUNT


static func name_of(id: int) -> String:
	return NAMES[id] if valid(id) else "?"


static func color_of(id: int) -> Color:
	return COLORS[id] if valid(id) else Color.WHITE


## Sprites: one folder per grenade (first PNG used), drawn at angle 0: the frag upright,
## the stick grenade with its head to the right.
const SPRITE_DIR: String = "res://assets/sprites/grenades"
const SPRITES := ["frag", "stick"]  # by throwable id
## Point of the art that sits on the grenade's position, and its fuse lamp pixel.
const PIVOTS := [Vector2(4.5, 8.0), Vector2(8.5, 4.0)]
const LAMPS := [Vector2(4, 7), Vector2(12, 3)]

static var _sprites: Dictionary = {}


static func _sprite(id: int) -> Texture2D:
	if not _sprites.has(id):
		var frames: Array[Texture2D] = Player.load_frames(SPRITE_DIR.path_join(SPRITES[id]))
		_sprites[id] = frames[0] if not frames.is_empty() else null
	return _sprites[id]


## Draws grenade `id` centered on `at`, rotated by `angle` (visual only). `blink` lights
## the fuse lamp. Resets the canvas transform: pass `scale` instead of setting one.
static func draw(canvas: CanvasItem, id: int, at: Vector2, angle: float = 0.0, blink: bool = false, alpha: float = 1.0,
		scale: Vector2 = Vector2.ONE) -> void:
	if not valid(id):
		return
	canvas.draw_set_transform(at, angle, scale)
	var tex: Texture2D = _sprite(id)
	var pivot: Vector2 = PIVOTS[id]
	if tex != null:
		canvas.draw_texture(tex, -pivot - Vector2.ONE, Color(1, 1, 1, alpha))  # frames are padded by 1 px
	else:
		canvas.draw_circle(Vector2.ZERO, 4.0, Color(color_of(id).darkened(0.55), alpha))
		canvas.draw_circle(Vector2.ZERO, 3.0, Color(color_of(id), alpha))
	var lamp: Vector2 = LAMPS[id] - pivot
	if blink:
		canvas.draw_rect(Rect2(lamp - Vector2.ONE, Vector2(3, 3)), Color(1.0, 0.3, 0.2, alpha * 0.6))
		canvas.draw_rect(Rect2(lamp, Vector2.ONE), Color(1.0, 0.9, 0.7, alpha))
	else:
		canvas.draw_rect(Rect2(lamp, Vector2.ONE), Color(0.4, 0.08, 0.1, alpha))
	canvas.draw_set_transform(Vector2.ZERO)
