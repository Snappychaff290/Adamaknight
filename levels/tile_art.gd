class_name TileArt
extends RefCounted
## Level surface art: hand-drawn 8x8 tiles mixed with procedural fills, baked into one
## texture per solid rectangle at load (cached per level layout + rect + material).
##
## Materials (one per solid, see LevelGeometry):
##   grass - a strip of turf on top (assets/sprites/tiles/grass, frames in file order = top,
##           top-right end, top-left end; any size, transparent below the blades) over DIRT.
##   stone - the stone tile (assets/sprites/tiles/stone), repeated with random flips, then
##           carved into beveled masonry blocks of varying brightness.
##   dirt  - a big seamless soil tile (assets/sprites/tiles/dirt), darker with depth.
## The dirt and the masonry are laid out in level coordinates, so solids that touch or
## overlap line up. Only edges that face open air get a rim (light from above, dark below).
## Anything without art falls back to the procedural look.

const TILE: int = 8
const TILE_DIR: String = "res://assets/sprites/tiles"

## Masonry: course height, average block length and how far the joints wander.
const COURSE: int = 10
const BLOCK: int = 18
const BLOCK_JITTER: int = 3

static var _images: Dictionary = {}  # material -> Array[Image] (raw tile images)
static var _cache: Dictionary = {}


static func has_art() -> bool:
	return not _tiles("grass").is_empty() or not _tiles("stone").is_empty()


## The baked texture for solid `index` of a level in `material` (whole pixels; cached).
static func texture_for(material: String, solids: Array[Rect2], index: int) -> ImageTexture:
	var rect: Rect2 = solids[index]
	var key: String = "%s|%d|%d" % [material, index, hash(solids)]
	if _cache.has(key):
		return _cache[key]
	var w: int = maxi(int(rect.size.x), 1)
	var h: int = maxi(int(rect.size.y), 1)
	var at := Vector2i(rect.position)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	match material:
		"grass":
			_fill_dirt(img, at)
			_grass_top(img, solids, index)
		"stone":
			if _tiles("stone").is_empty():
				img.fill(Color(0.36, 0.36, 0.4))
			else:
				_fill_tiles(img, _tiles("stone")[0], hash(rect))
			_carve_blocks(img, at)
		_:
			_fill_dirt(img, at)
	_rim(img, solids, index, material != "grass")
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _tiles(material: String) -> Array:
	if _images.has(material):
		return _images[material]
	var out: Array = []
	var dir: String = TILE_DIR.path_join(material)
	var names: PackedStringArray = []
	for file: String in DirAccess.get_files_at(dir):
		var name_only: String = file.trim_suffix(".import").trim_suffix(".remap")
		if name_only.get_extension().to_lower() == "png" and not names.has(name_only):
			names.append(name_only)
	names.sort()
	for file: String in names:
		var tex: Texture2D = load(dir.path_join(file))
		if tex == null:
			continue
		var img: Image = tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		out.append(img)
	_images[material] = out
	return out


## Turf strip laid out in level coordinates, with end caps where the side is open.
static func _grass_top(img: Image, solids: Array[Rect2], index: int) -> void:
	var tiles: Array = _tiles("grass")
	var w: int = img.get_width()
	if tiles.is_empty():
		img.fill_rect(Rect2i(0, 0, w, 3), Color(0.3, 0.55, 0.22))  # no art: a plain green line
		return
	var r: Rect2 = solids[index]
	var top: Image = tiles[0]
	var step: int = top.get_width()
	for x: int in range(-posmod(int(r.position.x), step), w, step):
		img.blend_rect(top, Rect2i(Vector2i.ZERO, top.get_size()), Vector2i(x, 0))
	if tiles.size() < 3:
		return
	var right_cap: Image = tiles[1]
	var left_cap: Image = tiles[2]
	if w < left_cap.get_width() + right_cap.get_width():
		return
	var bounds: Rect2 = bounds_of(solids)
	if is_open(r.position + Vector2(-1, 0), solids, index, bounds):
		img.blend_rect(left_cap, Rect2i(Vector2i.ZERO, left_cap.get_size()), Vector2i.ZERO)
	if is_open(r.position + Vector2(w, 0), solids, index, bounds):
		img.blend_rect(right_cap, Rect2i(Vector2i.ZERO, right_cap.get_size()), Vector2i(w - right_cap.get_width(), 0))


## Repeats `tile`, flipping copies by a per-tile hash so the pattern doesn't line up.
static func _fill_tiles(img: Image, tile: Image, seed_value: int) -> void:
	var variants: Array[Image] = []
	for v: int in 4:
		var copy: Image = tile.duplicate()
		if v & 1:
			copy.flip_x()
		if v & 2:
			copy.flip_y()
		variants.append(copy)
	for y: int in range(0, img.get_height(), TILE):
		for x: int in range(0, img.get_width(), TILE):
			var pick: int = absi(hash(Vector3i(x, y, seed_value))) % 4
			img.blit_rect(variants[pick], Rect2i(0, 0, TILE, TILE), Vector2i(x, y))


## Deterministic 0..1 value for a pair of integers.
static func _hash01(a: int, b: int, salt: int) -> float:
	return float(absi(hash(Vector3i(a, b, salt))) % 1000) / 1000.0


## Turns a flat stone fill into masonry: running courses of blocks with their own shade,
## lit top-left edges and dark joints. `at` = the image's position in the level.
static func _carve_blocks(img: Image, at: Vector2i) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var shade_noise: FastNoiseLite = _value_noise(11, 0.03)
	var flat := Color(0.335, 0.335, 0.36)
	for row: int in range(floori(float(at.y) / COURSE), ceili(float(at.y + h) / COURSE)):
		var top: int = row * COURSE - at.y
		var offset: int = int(_hash01(row, 0, 3) * BLOCK)
		for column: int in range(floori(float(at.x) / BLOCK) - 2, ceili(float(at.x + w) / BLOCK) + 1):
			var left: int = _joint(row, column) + offset - at.x
			var right: int = _joint(row, column + 1) + offset - at.x
			if right <= 0 or left >= w:
				continue
			var shade: float = 1.0 + shade_noise.get_noise_2d(left + at.x, top + at.y) * 0.35 \
				+ (_hash01(row, column, 5) - 0.5) * 0.2
			for y: int in range(maxi(top, 0), mini(top + COURSE, h)):
				for x: int in range(maxi(left, 0), mini(right, w)):
					var k: float = shade
					if y == top + COURSE - 1 or x == right - 1:
						k *= 0.4
					elif y == top:
						k *= 1.28
					elif y == top + COURSE - 2:
						k *= 0.78
					elif x == left:
						k *= 1.12
					var c: Color = img.get_pixel(x, y).lerp(flat, 0.5)
					img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k))


## Level x of the joint left of block `column` in a masonry row.
static func _joint(row: int, column: int) -> int:
	return column * BLOCK + roundi((_hash01(row, column, 9) - 0.5) * 2.0 * BLOCK_JITTER)


static func _value_noise(seed_value: int, frequency: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.frequency = frequency
	return noise


## The soil tile repeated in level coordinates, darker the deeper it is.
static func _fill_dirt(img: Image, at: Vector2i) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var tiles: Array = _tiles("dirt")
	if tiles.is_empty():
		img.fill(Color(0.34, 0.21, 0.16))
	else:
		var tile: Image = tiles[0]
		var full := Rect2i(Vector2i.ZERO, tile.get_size())
		for y: int in range(-posmod(at.y, full.size.y), h, full.size.y):
			for x: int in range(-posmod(at.x, full.size.x), w, full.size.x):
				img.blit_rect(tile, full, Vector2i(x, y))
	for y: int in range(12, h):
		var dark: float = minf((y - 12) / 60.0, 1.0) * 0.4
		for x: int in w:
			_darken(img, x, y, dark)


## Is the level pixel at `p` open air (inside the level, not covered by another solid)?
static func is_open(p: Vector2, solids: Array[Rect2], index: int, bounds: Rect2) -> bool:
	if not bounds.has_point(p):
		return false
	for i: int in solids.size():
		if i != index and solids[i].has_point(p):
			return false
	return true


## The rectangle around all solids.
static func bounds_of(solids: Array[Rect2]) -> Rect2:
	var out: Rect2 = solids[0]
	for r: Rect2 in solids:
		out = out.merge(r)
	return out


## Edges facing open air: a lit top (when `top`), dark sides and a shaded underside.
static func _rim(img: Image, solids: Array[Rect2], index: int, top: bool) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var r: Rect2 = solids[index]
	var bounds: Rect2 = bounds_of(solids)
	for x: int in w:
		if is_open(r.position + Vector2(x, h), solids, index, bounds):
			_darken(img, x, h - 1, 0.5)
			if h > 2:
				_darken(img, x, h - 2, 0.2)
		if top and is_open(r.position + Vector2(x, -1), solids, index, bounds):
			img.set_pixel(x, 0, img.get_pixel(x, 0).lightened(0.12))
	for y: int in h:
		if is_open(r.position + Vector2(-1, y), solids, index, bounds):
			_darken(img, 0, y, 0.35)
		if is_open(r.position + Vector2(w, y), solids, index, bounds):
			_darken(img, w - 1, y, 0.4)


static func _darken(img: Image, x: int, y: int, amount: float) -> void:
	img.set_pixel(x, y, img.get_pixel(x, y).darkened(amount))
