class_name Weapons
extends RefCounted
## Registry of weapon types. A weapon is referred to by its integer id everywhere in the
## simulation (inventory, projectiles, pickups), which keeps state plain and serializable.

const PELLET: int = 0
const LASER: int = 1
const BEAM: int = 2
## Heavy orb: slow, big, physical, catchable, huge knockback. Deadly when punched back.
const ORB: int = 3
const COUNT: int = 4

const DEFS := [
	preload("res://weapons/pellet_gun.tres"),
	preload("res://weapons/laser_gun.tres"),
	preload("res://weapons/beam_gun.tres"),
	preload("res://weapons/orb_gun.tres"),
]


static func get_def(weapon_id: int) -> WeaponDef:
	if weapon_id < 0 or weapon_id >= COUNT:
		return null
	return DEFS[weapon_id] as WeaponDef


## Draws the gun for `weapon_id` with its grip at `from`, pointing along `dir`. Each type
## has its own silhouette:
## - pellet gun: short and stubby with a drum magazine underneath;
## - laser gun: medium barrel with a bright emitter tip and a fin on top;
## - beam gun: long twin rails with a gap between them;
## - orb gun: short fat barrel with a wide round mouth.
static func draw_gun(canvas: CanvasItem, weapon_id: int, from: Vector2, dir: Vector2, alpha: float = 1.0) -> void:
	var def: WeaponDef = get_def(weapon_id)
	if def == null:
		return
	var body := Color(def.color, alpha)
	var dark := Color(def.color.darkened(0.5), alpha)
	var tip: Vector2 = from + dir * def.gun_length
	# "Down" relative to the barrel, kept pointing toward the ground.
	var down := Vector2(-dir.y, dir.x)
	if down.y < 0.0:
		down = -down
	match weapon_id:
		PELLET:
			canvas.draw_line(from, tip, dark, 4.0)
			canvas.draw_line(from, tip, body, 2.0)
			var drum: Vector2 = from + dir * (def.gun_length * 0.45) + down * 3.0
			canvas.draw_circle(drum, 2.5, dark)
			canvas.draw_circle(drum, 1.5, body)
		LASER:
			canvas.draw_line(from, tip, dark, 3.0)
			canvas.draw_line(from, tip, body, 1.0)
			canvas.draw_line(from + dir * 1.5 - down * 1.0, from + dir * 3.5 - down * 3.5, body, 1.0)  # fin
			canvas.draw_circle(tip, 2.0, body)
			canvas.draw_circle(tip, 1.0, Color(1, 1, 1, alpha))
		BEAM:
			var offset: Vector2 = down * 1.5
			canvas.draw_line(from, from + dir * 3.0, dark, 5.0)  # chunky receiver
			canvas.draw_line(from - offset, tip - offset, body, 1.0)
			canvas.draw_line(from + offset, tip + offset, body, 1.0)
			canvas.draw_line(tip - offset, tip + offset, Color(1, 1, 1, alpha), 1.0)
		ORB:
			# Short fat barrel ending in a wide round mouth.
			canvas.draw_line(from, tip, dark, 5.0)
			canvas.draw_line(from, tip, body, 3.0)
			canvas.draw_circle(tip, 3.5, dark)
			canvas.draw_circle(tip, 2.5, body)
			canvas.draw_circle(tip, 1.0, dark)
		_:
			canvas.draw_line(from, tip, body, 2.0)
