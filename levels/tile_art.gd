class_name TileArt
extends RefCounted
## Level surface art: hand-drawn 8x8 tiles mixed with procedural fills, baked into one
## texture per solid rectangle at load (cached per rect + material).
##
## Materials (one per solid, see LevelGeometry):
##   grass - a row of grass tiles on top (assets/sprites/tiles/grass: frames in file order =
##           top, top-right end, top-left end), procedural DIRT underneath.
##   stone - the stone tile (assets/sprites/tiles/stone), repeated, randomly flipped per tile
##           so the repetition doesn't show.
##   dirt  - procedural: value noise quantized to a palette taken from the grass tiles'
##           dirt pixels (so it always matches the art), plus pebbles.
## Exposed edges of stone / dirt get a 1 px darker rim so blocks read clearly.
## Anything without art falls back to the procedural look.

const TILE: int = 8
const TILE_DIR: String = "res://assets/sprites/tiles"

static var _images: Dictionary = {}  # material -> Array[Image] (raw tile images)
static var _dirt_palette: Array[Color] = []
static var _cache: Dictionary = {}


static func has_art() -> bool:
	return not _tiles("grass").is_empty() or not _tiles("stone").is_empty()


## The baked texture for `rect` in `material` (whole pixels; cached).
static func texture_for(material: String, rect: Rect2) -> ImageTexture:
	var key: String = "%s|%s" % [material, str(rect)]
	if _cache.has(key):
		return _cache[key]
	var w: int = maxi(int(rect.size.x), 1)
	var h: int = maxi(int(rect.size.y), 1)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var seed_value: int = hash(rect)
	match material:
		"grass":
			_fill_dirt(img, seed_value)
			_grass_top(img)
			_rim(img, false)
		"stone":
			if _tiles("stone").is_empty():
				_fill_noise(img, seed_value, [Color(0.22, 0.21, 0.26), Color(0.3, 0.28, 0.36), Color(0.38, 0.36, 0.44)])
			else:
				_fill_tiles(img, _tiles("stone")[0], seed_value)
			_rim(img, true)
		_:
			_fill_dirt(img, seed_value)
			_rim(img, true)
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


## Grass strip: middle tiles, then the end caps over the first / last tile.
static func _grass_top(img: Image) -> void:
	var tiles: Array = _tiles("grass")
	if tiles.is_empty():
		for x: int in img.get_width():  # procedural fallback: a 2 px grass line
			img.set_pixel(x, 0, Color(0.45, 0.75, 0.3))
			img.set_pixel(x, 1, Color(0.3, 0.55, 0.22) if (x * 7) % 3 != 0 else Color(0.45, 0.75, 0.3))
		return
	var top: Image = tiles[0]
	var right_cap: Image = tiles[1] if tiles.size() > 1 else top
	var left_cap: Image = tiles[2] if tiles.size() > 2 else top
	var w: int = img.get_width()
	var rows: int = mini(TILE, img.get_height())
	var src := Rect2i(0, 0, TILE, rows)
	for x: int in range(0, w, TILE):
		img.blit_rect(top, src, Vector2i(x, 0))
	if w >= TILE * 2:
		img.blit_rect(left_cap, src, Vector2i(0, 0))
		img.blit_rect(right_cap, src, Vector2i(w - TILE, 0))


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


static func _fill_dirt(img: Image, seed_value: int) -> void:
	_fill_noise(img, seed_value, _dirt_colors())
	# Pebbles: a few lighter / darker specks.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var palette: Array[Color] = _dirt_colors()
	var count: int = int(float(img.get_width() * img.get_height()) / 40.0)
	for i: int in count:
		var x: int = rng.randi_range(0, img.get_width() - 1)
		var y: int = rng.randi_range(0, img.get_height() - 1)
		img.set_pixel(x, y, palette[0] if rng.randf() < 0.5 else palette[palette.size() - 1].lightened(0.12))


## Value noise quantized to `palette` (dark -> light), on the pixel grid.
static func _fill_noise(img: Image, seed_value: int, palette: Array[Color]) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_VALUE
	noise.frequency = 0.22
	noise.fractal_octaves = 2
	for y: int in img.get_height():
		for x: int in img.get_width():
			var n: float = clampf((noise.get_noise_2d(x, y) + 1.0) * 0.5, 0.0, 0.999)
			img.set_pixel(x, y, palette[int(n * palette.size())])


## Dirt colors taken from the grass tile's lower (dirt) rows, sorted dark -> light; a
## built-in brown palette without art.
static func _dirt_colors() -> Array[Color]:
	if not _dirt_palette.is_empty():
		return _dirt_palette
	var tiles: Array = _tiles("grass")
	var found: Dictionary = {}
	if not tiles.is_empty():
		var top: Image = tiles[0]
		for y: int in range(4, top.get_height()):
			for x: int in top.get_width():
				var c: Color = top.get_pixel(x, y)
				if c.a > 0.5 and not (c.g > c.r + 0.1 and c.g > c.b + 0.1):  # not grass green
					found[c.to_html()] = c
	var colors: Array[Color] = []
	for c: Variant in found.values():
		colors.append(c)
	if colors.size() < 2:
		colors.assign([Color(0.24, 0.16, 0.12), Color(0.33, 0.22, 0.15), Color(0.42, 0.29, 0.19)])
	colors.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
	_dirt_palette = colors
	return _dirt_palette


## Darkens the outer pixel ring (sides + bottom; and the top too when `top`).
static func _rim(img: Image, top: bool) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	for x: int in w:
		_darken(img, x, h - 1)
		if top and h > 1:
			_darken(img, x, 0)
	for y: int in range(0 if top else 1, h - 1):
		_darken(img, 0, y)
		if w > 1:
			_darken(img, w - 1, y)


static func _darken(img: Image, x: int, y: int) -> void:
	img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.35))
