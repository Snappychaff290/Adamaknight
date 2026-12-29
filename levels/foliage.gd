extends RefCounted
## Procedural plants on grass solids: blades, ferns and the odd flower or mushroom on top,
## roots and vines hanging underneath, all swaying in the wind (fx/sway.gdshader). Drawn
## behind the players and never solid. Colors match the grass tiles.

const TILE_ART := preload("res://levels/tile_art.gd")
const BACKDROP := preload("res://levels/backdrop.gd")
const TOP_H: int = 7
const ROOT_H: int = 13
## Each strip covers at most this much of a solid (see Backdrop.CHUNK about lights).
const STRIP_W: int = 160
const GREENS: Array[Color] = [Color(0.114, 0.302, 0.161), Color(0.184, 0.455, 0.2),
	Color(0.341, 0.627, 0.235), Color(0.627, 0.812, 0.337)]
const ROOT_BROWN: Color = Color(0.337, 0.212, 0.165)
const PETALS: Array[Color] = [Color(0.95, 0.85, 0.45), Color(0.8, 0.55, 0.95), Color(0.95, 0.95, 1.0)]

static var _cache: Dictionary = {}


## Adds the plants of grass solid `index` to `parent` (in level coordinates).
static func add_to(parent: Node, solids: Array[Rect2], index: int) -> void:
	var r: Rect2 = solids[index]
	for x: int in range(0, int(r.size.x), STRIP_W):
		var w: int = mini(STRIP_W, int(r.size.x) - x)
		for on_top: bool in [true, false]:
			var key: String = "%d|%d|%d|%s" % [hash(solids), index, x, str(on_top)]
			if not _cache.has(key):
				_cache[key] = ImageTexture.create_from_image(_strip(solids, index, x, w, on_top))
			var s := Sprite2D.new()
			s.texture = _cache[key]
			s.centered = false
			s.z_index = -1
			s.position = r.position + Vector2(x, -TOP_H if on_top else int(r.size.y))
			s.material = BACKDROP.sway_material(on_top, 1.4 if on_top else 1.8, 1.6 if on_top else 1.1)
			parent.add_child(s)


static func _strip(solids: Array[Rect2], index: int, from_x: int, w: int, on_top: bool) -> Image:
	var r: Rect2 = solids[index]
	var bounds: Rect2 = TILE_ART.bounds_of(solids)
	var h: int = TOP_H if on_top else ROOT_H
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(int(r.position.x) + from_x, int(r.position.y), int(on_top)))
	# Plants grow in clumps.
	var clumps := FastNoiseLite.new()
	clumps.seed = 5
	clumps.noise_type = FastNoiseLite.TYPE_VALUE
	clumps.fractal_type = FastNoiseLite.FRACTAL_NONE
	clumps.frequency = 0.07
	for x: int in w:
		var level_x: float = r.position.x + from_x + x
		var lush: float = clumps.get_noise_2d(level_x, r.position.y) * 0.5 + 0.5
		# Room for the whole plant? (not under another solid, not outside the level)
		if on_top:
			if TILE_ART.is_open(Vector2(level_x, r.position.y - 1.0), solids, index, bounds):
				_grow_top(img, x, lush, rng)
		elif TILE_ART.is_open(Vector2(level_x, r.end.y), solids, index, bounds):
			_grow_root(img, x, lush, rng)
	return img


static func _grow_top(img: Image, x: int, lush: float, rng: RandomNumberGenerator) -> void:
	var roll: float = rng.randf()
	if roll < 0.012:  # flower
		_column(img, x, TOP_H - 4, 4, GREENS[1])
		var petal: Color = PETALS[rng.randi_range(0, PETALS.size() - 1)]
		_dot(img, x - 1, TOP_H - 5, petal)
		_dot(img, x + 1, TOP_H - 5, petal)
		_dot(img, x, TOP_H - 6, petal)
		_dot(img, x, TOP_H - 5, Color(1.0, 0.7, 0.2))
	elif roll < 0.02:  # mushroom
		_column(img, x, TOP_H - 2, 2, Color(0.8, 0.74, 0.64))
		for dx: int in range(-1, 2):
			_dot(img, x + dx, TOP_H - 3, Color(0.65, 0.2, 0.16))
		_dot(img, x, TOP_H - 4, Color(0.8, 0.32, 0.24))
	elif roll < 0.15 + lush * 0.5:  # blade, tip bending over when tall
		var tall: int = rng.randi_range(1, 2 + int(lush * 3.5))
		var lean: int = 1 if rng.randf() < 0.5 else -1
		for i: int in tall:
			_dot(img, x + (lean if i >= 3 else 0), TOP_H - 1 - i, GREENS[mini(i + 1, 3)])


static func _grow_root(img: Image, x: int, lush: float, rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.12 + lush * 0.3:
		return
	var vine: bool = rng.randf() < 0.55
	var length: int = rng.randi_range(1, 3 + int(lush * 9.0))
	for i: int in length:
		_dot(img, x, i, GREENS[0] if vine else ROOT_BROWN.darkened(i * 0.04))
		if vine and i > 1 and i % 3 == 0:  # leaves
			_dot(img, x + (1 if (i + x) & 1 else -1), i, GREENS[2])


static func _column(img: Image, x: int, y: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, 1, h), c)


static func _dot(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)
