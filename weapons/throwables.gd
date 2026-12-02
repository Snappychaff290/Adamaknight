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


## Draws grenade `id` centered on `at`, rotated by `angle` (visual only). `blink` lights
## the fuse lamp.
static func draw(canvas: CanvasItem, id: int, at: Vector2, angle: float = 0.0, blink: bool = false, alpha: float = 1.0) -> void:
	var body := Color(color_of(id), alpha)
	var dark := Color(color_of(id).darkened(0.55), alpha)
	var lamp := Color(1.0, 0.25, 0.2, alpha) if blink else Color(0.35, 0.1, 0.1, alpha)
	var along := Vector2.RIGHT.rotated(angle)
	match id:
		STICK:
			# A can on a wooden handle.
			canvas.draw_line(at - along * 5.0, at + along * 1.0, Color(Color(0.55, 0.4, 0.25), alpha), 2.0)
			canvas.draw_line(at + along * 0.5, at + along * 5.0, dark, 6.0)
			canvas.draw_line(at + along * 1.5, at + along * 4.0, body, 4.0)
			canvas.draw_circle(at + along * 2.75, 1.0, lamp)
		_:
			# A round frag with a cap.
			canvas.draw_circle(at, 4.0, dark)
			canvas.draw_circle(at, 3.0, body)
			canvas.draw_line(at - along * 1.0 + along.orthogonal() * 4.0, at + along * 1.0 + along.orthogonal() * 4.0, dark, 2.0)
			canvas.draw_circle(at, 1.0, lamp)
