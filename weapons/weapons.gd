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


## Hand-drawn gun sprites: one folder per gun under GUN_SPRITE_DIR (first PNG used),
## drawn pointing RIGHT with the grip at the BOTTOM-LEFT pixel. Missing = code-drawn gun.
const GUN_SPRITE_DIR: String = "res://assets/sprites/guns"
const GUN_SPRITES := ["pellet", "revolver", "beam", "plasma"]  # by weapon id

## weapon id -> [padded texture, grip pivot, barrel length, barrel height above the grip] (or [] when there's no sprite).
static var _sprite_cache: Dictionary = {}


## [texture, grip, length, barrel height] for a gun's sprite, or [] if it has none.
static func _sprite(weapon_id: int) -> Array:
	if _sprite_cache.has(weapon_id):
		return _sprite_cache[weapon_id]
	var entry: Array = []
	if weapon_id >= 0 and weapon_id < GUN_SPRITES.size():
		var frames: Array[Texture2D] = Player.load_frames(GUN_SPRITE_DIR.path_join(GUN_SPRITES[weapon_id]))
		if not frames.is_empty():
			var tex: Texture2D = frames[0]
			# Frames are padded by 1 px: the bottom-left art pixel is at (1, h - 2).
			var grip := Vector2(1.0, tex.get_height() - 2.0)
			# Barrel length: from the grip to the right edge of the art.
			var img: Image = tex.get_image()
			var right: int = 1
			for x: int in img.get_width():
				for y: int in img.get_height():
					if img.get_pixel(x, y).a > 0.5:
						right = maxi(right, x)
			# Barrel height: the middle of the art's rightmost column.
			var first: int = img.get_height()
			var last: int = 0
			for y: int in img.get_height():
				if img.get_pixel(right, y).a > 0.5:
					first = mini(first, y)
					last = maxi(last, y)
			entry = [tex, grip, float(right), grip.y - (first + last) * 0.5]
	_sprite_cache[weapon_id] = entry
	return entry


## How far the gun reaches from the grip (the muzzle), in pixels.
static func visual_length(weapon_id: int) -> float:
	var sprite: Array = _sprite(weapon_id)
	if not sprite.is_empty():
		return sprite[2]
	var def: WeaponDef = get_def(weapon_id)
	return def.gun_length if def != null else 6.0


## The end of the barrel relative to the grip, for a gun pointing along `dir` (visual only;
## shots come from PlayerTuning.muzzle_distance).
static func visual_muzzle(weapon_id: int, dir: Vector2) -> Vector2:
	var sprite: Array = _sprite(weapon_id)
	var height: float = sprite[3] if not sprite.is_empty() else 0.0
	var up: Vector2 = dir.orthogonal() if dir.x >= 0.0 else -dir.orthogonal()
	return dir * visual_length(weapon_id) + up * height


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
static func draw_gun(canvas: CanvasItem, weapon_id: int, from: Vector2, dir: Vector2, alpha: float = 1.0,
		scale: Vector2 = Vector2.ONE) -> void:
	var def: WeaponDef = get_def(weapon_id)
	if def == null:
		return
	var sprite: Array = _sprite(weapon_id)
	if not sprite.is_empty():
		# Rotate about the grip to point along `dir`; mirrored vertically when pointing
		# left so the grip stays underneath.
		var flip: float = -1.0 if dir.x < 0.0 else 1.0
		canvas.draw_set_transform(from.round(), dir.angle(), Vector2(scale.x, scale.y * flip))
		canvas.draw_texture(sprite[0], -sprite[1], Color(1, 1, 1, alpha))
		canvas.draw_set_transform(Vector2.ZERO)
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
