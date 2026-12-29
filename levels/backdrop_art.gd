extends RefCounted
## Bakes the backdrop's pixel art (Backdrop puts it on screen): sky, distant ridges with
## castles, clouds, brick walls with windows, pillars, banners, chains, light shafts.
## Everything is assembled from small stamps with native Image blits, so even the widest
## level bakes quickly. Visual only; seeded, so a level always looks the same.

const THEME := preload("res://levels/level_theme.gd")
## Sky layers repeat horizontally every this many pixels.
const SKY_W: int = 640
## Distance between pillars (windows sit halfway).
const BAY: int = 128
const PILLAR_W: int = 20
const CLEAR: Color = Color(0, 0, 0, 0)
## 4x4 ordered dithering thresholds (0..15).
const BAYER: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


static func new_image(w: int, h: int) -> Image:
	return Image.create_empty(maxi(w, 1), maxi(h, 1), false, Image.FORMAT_RGBA8)


## Ordered-dither threshold (0..1) of a pixel.
static func dither(x: int, y: int) -> float:
	return (float(BAYER[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), c)


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _whole(img: Image) -> Rect2i:
	return Rect2i(Vector2i.ZERO, img.get_size())


static func _noise(seed_value: int, frequency: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_VALUE
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.frequency = frequency
	return n


static func _noise01(n: FastNoiseLite, x: float, y: float) -> float:
	return clampf(n.get_noise_2d(x, y) * 0.5 + 0.5, 0.0, 1.0)


# ------------------------------------------------------------------ sky

## Dithered gradient, stars and a cratered moon with a halo.
static func sky(h: int, theme: THEME, seed_value: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img: Image = new_image(SKY_W, h)
	var horizon: float = maxf(h - 60.0, 1.0)
	# In-between shades keep the dithering soft.
	var ramp: Array[Color] = []
	for i: int in 13:
		var stop: int = mini(i >> 2, 2)
		ramp.append(theme.sky[stop].lerp(theme.sky[stop + 1], (i - stop * 4) / 4.0))
	var column: Image = new_image(4, h)
	for y: int in h:
		var v: float = pow(minf(y / horizon, 1.0), 1.5) * 11.99
		var shade: int = int(v)
		for x: int in 4:
			column.set_pixel(x, y, ramp[shade + (1 if v - shade > dither(x, y) else 0)])
	for x: int in range(0, SKY_W, 4):
		img.blit_rect(column, _whole(column), Vector2i(x, 0))
	for i: int in int(SKY_W * h / 2600.0):
		var star_y: int = int(pow(rng.randf(), 1.6) * horizon * 0.75)
		var glow: float = [0.2, 0.4, 0.75][rng.randi_range(0, 2)]
		_px(img, rng.randi_range(0, SKY_W - 1), star_y, theme.sky[2].lightened(glow))
	# Indoors the moon sits in the middle of a window.
	var moon_x: int = 480 if theme.open_air else BAY * 3 + (BAY >> 1)
	_moon(img, Vector2i(moon_x, mini(int(h * 0.27), 110)), theme.moon)
	return img


static func _moon(img: Image, at: Vector2i, col: Color) -> void:
	var r: float = 15.0
	for y: int in range(-40, 41):
		for x: int in range(-40, 41):
			var d: float = Vector2(x, y).length()
			var p: Vector2i = at + Vector2i(x, y)
			if p.y < 0 or p.y >= img.get_height():
				continue
			if d <= r:
				img.set_pixelv(p, col if Vector2(x + 3, y + 3).length() < r - 1.5 else col.darkened(0.14))
			elif d < 40.0:
				var halo: float = 1.0 - (d - r) / 25.0
				if halo * 0.55 > dither(x, y):
					img.set_pixelv(p, img.get_pixelv(p).lightened(0.1))
	var craters: Array[Vector3i] = [Vector3i(-5, -3, 3), Vector3i(4, 3, 4), Vector3i(-2, 7, 2), Vector3i(6, -5, 2)]
	for c: Vector3i in craters:
		for y: int in range(-c.z, c.z + 1):
			for x: int in range(-c.z, c.z + 1):
				if x * x + y * y <= c.z * c.z:
					_px(img, at.x + c.x + x, at.y + c.y + y, col.darkened(0.12))


## A mountain ridge silhouette (tiles horizontally), optionally with castles whose windows
## are lit.
static func ridge(h: int, theme: THEME, near: bool, seed_value: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var col: Color = theme.sky[1].lerp(theme.sky[0], 0.35) if near else theme.sky[2].lerp(theme.sky[1], 0.4)
	var base: float = h - (55.0 if near else 95.0)
	var amp: float = 22.0 if near else 26.0
	var phases: Array[float] = []
	for i: int in 5:
		phases.append(rng.randf() * TAU)
	var img: Image = new_image(SKY_W, h)
	var tops: PackedInt32Array = []
	for x: int in SKY_W:
		var top: int = int(base - _ridge_height(x, phases) * amp)
		tops.append(top)
		_rect(img, x, top, 1, h - top, col)
		_px(img, x, top, col.lightened(0.1))
	if not near:
		for cx: int in range(60, SKY_W, 230):
			_castle(img, cx, tops[cx] + 8, col, rng)
	return img


static func _ridge_height(x: int, phases: Array[float]) -> float:
	var waves: Array[float] = [1.0, 2.0, 5.0, 11.0, 23.0]
	var weights: Array[float] = [0.5, 0.6, 0.35, 0.16, 0.07]
	var sum: float = 0.0
	for i: int in waves.size():
		sum += sin(float(x) / SKY_W * TAU * waves[i] + phases[i]) * weights[i]
	return sum


static func _castle(img: Image, cx: int, ground: int, col: Color, rng: RandomNumberGenerator) -> void:
	# x offset, width, height
	var towers: Array[Vector3i] = [Vector3i(-26, 9, 34), Vector3i(-14, 14, 24), Vector3i(2, 11, 52),
		Vector3i(15, 16, 28), Vector3i(33, 8, 40)]
	for t: Vector3i in towers:
		var left: int = cx + t.x
		var top: int = ground - t.z
		_rect(img, left, top, t.y, t.z + 60, col)  # deep enough for steep slopes
		if t.y < 12:  # pointed roof
			for k: int in int(t.y / 2.0) + 2:
				_rect(img, left - 1 + k, top - 2 - k * 2, t.y + 2 - k * 2, 2, col)
		else:  # battlements
			for k: int in range(0, t.y, 3):
				_rect(img, left + k, top - 2, 2, 2, col)
		for k: int in 2:
			if rng.randf() < 0.7:
				_rect(img, left + rng.randi_range(2, t.y - 3), top + rng.randi_range(5, 19), 1, 2, Color.html("ffd68a"))


## Flat-bottomed drifting clouds (tiles horizontally).
static func clouds(h: int, theme: THEME, seed_value: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img: Image = new_image(SKY_W, h)
	for i: int in 9:
		var length: int = rng.randi_range(50, 150)
		var left: int = rng.randi_range(0, SKY_W)
		var bottom: int = rng.randi_range(int(h * 0.12), int(h * 0.62))
		var puff: float = rng.randf_range(4.0, 9.0)
		var phase: float = rng.randf() * TAU
		var col: Color = Color(theme.sky[2].lightened(0.12), 0.45)
		for dx: int in length:
			var u: float = float(dx) / length
			var bumps: float = 0.65 + 0.35 * absf(sin(u * 9.0 + phase)) + 0.15 * sin(u * 31.0)
			var top: int = int(sin(u * PI) * puff * bumps)
			var x: int = (left + dx) % SKY_W
			if top < 1:
				continue
			_rect(img, x, bottom - top, 1, top, col)
			_px(img, x, bottom - top, Color(theme.sky[2].lightened(0.3), 0.6))
	return img


# ------------------------------------------------------------------ masonry

## The whole back wall with its windows cut out (the sky shows through).
static func wall(size: Vector2i, theme: THEME, seed_value: int) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img: Image = new_image(size.x, size.y)
	var broad: FastNoiseLite = _noise(seed_value, 0.013)
	var fine: FastNoiseLite = _noise(seed_value + 1, 0.05)
	var bricks: Array[Image] = _bricks(theme, rng)  # 4 tones x 4 variants
	var bw: int = theme.brick.x
	var bh: int = theme.brick.y
	var src := Rect2i(0, 0, bw, bh)
	for row: int in ceili(float(size.y) / bh):
		var offset: int = -(bw >> 1) if row & 1 else 0
		for column: int in ceili(float(size.x) / bw) + 1:
			var x: int = column * bw + offset
			var y: int = row * bh
			var v: float = _noise01(broad, x, y * 1.6) * 0.75 + _noise01(fine, x, y) * 0.25
			v += (0.5 - absf(float(y) / size.y - 0.45)) * 0.25 - 0.1 + rng.randf_range(-0.09, 0.09)
			var tone: int = clampi(int((v - 0.22) * 6.5), 0, 3)
			var variant: int = rng.randi_range(0, 3) if rng.randf() < 0.5 else 0
			img.blit_rect(bricks[tone * 4 + variant], src, Vector2i(x, y))
	if theme.cornices:
		for y: int in range(44, size.y - 40, 204):
			_rect(img, 0, y, size.x, 5, theme.trim.darkened(0.2))
			_rect(img, 0, y, size.x, 1, theme.trim)
			_rect(img, 0, y + 5, size.x, 2, theme.wall[0].darkened(0.4))
	_cut_windows(img, theme)
	# Pillars between the windows (two variants, alternating).
	var shafts: Array[Image] = [pillar(size.y - 30, theme, seed_value, false), pillar(size.y - 30, theme, seed_value + 1, false)]
	for i: int in ceili(float(size.x) / BAY) + 1:
		var p: Image = shafts[i & 1]
		img.blend_rect(p, _whole(p), Vector2i(i * BAY - (p.get_width() >> 1), 10))
	return img


## Top-left corner of every window opening on a wall of `size`.
static func window_spots(size: Vector2i, theme: THEME) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(theme.window_y, size.y - theme.window.y - 60, 204):
		for i: int in ceili(float(size.x) / BAY):
			var x: int = i * BAY + ((BAY - theme.window.x) >> 1)
			if x + theme.window.x < size.x:
				out.append(Vector2i(x, y))
	return out


static func _bricks(theme: THEME, rng: RandomNumberGenerator) -> Array[Image]:
	var w: int = theme.brick.x
	var h: int = theme.brick.y
	var mortar: Color = theme.wall[0].darkened(0.35)
	var out: Array[Image] = []
	for tone: int in 4:
		var c: Color = theme.wall[tone]
		for variant: int in 4:
			var b: Image = new_image(w, h)
			b.fill(c)
			_rect(b, 0, 0, w - 1, 1, c.lightened(0.07))
			_rect(b, 0, 0, 1, h - 1, c.lightened(0.04))
			_rect(b, 0, h - 2, w - 1, 1, c.darkened(0.13))
			for i: int in int(w * h / 14.0):
				_px(b, rng.randi_range(1, w - 2), rng.randi_range(1, h - 3),
					c.darkened(0.1) if rng.randf() < 0.6 else c.lightened(0.05))
			_rect(b, 0, h - 1, w, 1, mortar)
			_rect(b, w - 1, 0, 1, h, mortar)
			if variant == 1:  # chipped corners
				_px(b, 0, 0, mortar)
				_px(b, w - 2, 0, mortar)
			elif variant == 2:  # cracked
				var x: int = rng.randi_range(3, w - 5)
				for y: int in h - 2:
					_px(b, x, y, c.darkened(0.35))
					x += rng.randi_range(-1, 1)
			out.append(b)
	return out


## Is this pixel inside a pointed-round arch opening of size w x h (origin top left)?
static func _in_arch(x: int, y: int, w: int, h: int) -> bool:
	if x < 0 or x >= w or y < 0 or y >= h:
		return false
	var r: float = w * 0.5
	var above: float = r * 1.25 - y - 0.5
	return above <= 0.0 or pow((x + 0.5 - r) / r, 2.0) + pow(above / (r * 1.25), 2.0) <= 1.0


static func _cut_windows(img: Image, theme: THEME) -> void:
	const T: int = 4  # frame thickness
	var w: int = theme.window.x
	var h: int = theme.window.y
	var stamp: Image = new_image(w + T * 2, h + T)
	var mask: Image = new_image(w + T * 2, h + T)
	var bar: Color = theme.wall[0].darkened(0.45)
	for y: int in h + T:
		for x: int in w + T * 2:
			if not _in_arch(x, y, w + T * 2, h + T):
				continue
			mask.set_pixel(x, y, Color.WHITE)
			var ix: int = x - T
			var iy: int = y - T
			if _in_arch(ix, iy, w, h):
				var brace: float = absf(absf(ix + 0.5 - w * 0.5) - (iy - 2) * 0.62)
				if ix == w >> 1 or ix == (w >> 1) - 1 or iy % 18 == 14 or (iy < w * 0.62 and brace < 0.8):
					stamp.set_pixel(x, y, bar)
				continue
			var straight: bool = y > w * 0.6
			var block: int = int(y / 7.0) if straight else int(atan2(w * 0.6 + T - y, x - w * 0.5 - T) / PI * 9.0) + 50
			var c: Color = theme.trim.darkened(0.12 + 0.12 * (block & 1))
			if straight and y % 7 == 0:
				c = theme.trim.darkened(0.5)
			if ix == -1 or ix == w:
				c = theme.trim.darkened(0.45)
			elif x == 0 or not _in_arch(x, y - 1, w + T * 2, h + T):
				c = theme.trim.lightened(0.08)
			stamp.set_pixel(x, y, c)
	for at: Vector2i in window_spots(img.get_size(), theme):
		# Masked blit copies transparent pixels too: that's what cuts the opening.
		img.blit_rect_mask(stamp, mask, _whole(stamp), at - Vector2i(T, T))
		var sill := Vector2i(at.x - T - 2, at.y + h)
		_rect(img, sill.x, sill.y, w + T * 2 + 4, 3, theme.trim)
		_rect(img, sill.x, sill.y, w + T * 2 + 4, 1, theme.trim.lightened(0.15))
		_rect(img, sill.x, sill.y + 3, w + T * 2 + 4, 2, theme.wall[0].darkened(0.4))


## A round pillar with capital and base; `broken` = snapped off at the top.
static func pillar(h: int, theme: THEME, seed_value: int, broken: bool) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var worn: FastNoiseLite = _noise(seed_value, 0.12)
	var img: Image = new_image(PILLAR_W + 8, h)
	var shading: Array[int] = [0, 1, 2, 3, 3, 2, 2, 1, 1, 0, 0]  # wall tone across the shaft
	for y: int in h:
		for x: int in PILLAR_W:
			var u: float = float(x) / PILLAR_W * 10.99
			var tone: int = shading[int(u)]
			if u - floorf(u) > 0.5 and (x + y) & 1:
				tone = shading[mini(int(u) + 1, 10)]
			if _noise01(worn, x, y) < 0.27:
				tone = maxi(tone - 1, 0)
			var c: Color = theme.wall[tone]
			if y % 22 == 0:
				c = theme.wall[0].darkened(0.35)
			elif y % 22 == 1:
				c = c.lightened(0.06)
			img.set_pixel(x + 4, y, c)
	_pillar_cap(img, h - 8, theme.trim, true)
	if broken:
		var gone: int = 4
		for x: int in PILLAR_W + 8:
			gone = clampi(gone + rng.randi_range(-2, 2), 0, 9)
			_rect(img, x, 0, 1, gone, CLEAR)
	else:
		_pillar_cap(img, 0, theme.trim, false)
	return img


static func _pillar_cap(img: Image, y: int, trim: Color, base: bool) -> void:
	var steps: Array[Vector2i] = [Vector2i(0, 3), Vector2i(0, 2), Vector2i(2, 2), Vector2i(3, 1)]  # inset, height
	if base:
		steps.reverse()
	for i: int in steps.size():
		var inset: int = steps[i].x
		var c: Color = trim.darkened(0.1 + 0.08 * i)
		var w: int = img.get_width() - inset * 2
		_rect(img, inset, y, w, steps[i].y, c)
		_rect(img, inset, y, w, 1, c.lightened(0.12))
		_rect(img, inset + w - 2, y, 2, steps[i].y, c.darkened(0.3))
		y += steps[i].y


# ------------------------------------------------------------------ dressing

## A hanging swallow-tailed banner with a gold sword emblem (2 px margin for swaying).
static func banner(col: Color) -> Image:
	var img: Image = new_image(20, 52)
	var gold := Color(0.72, 0.56, 0.3)
	for x: int in 16:
		var tail: int = 42 + (7 - x if x < 8 else x - 8)  # notch in the middle, tips at the sides
		var fold: float = 0.16 * absf(sin(x * 0.62))
		for y: int in range(2, tail):
			var c: Color = col.darkened(fold + y * 0.004)
			if x == 1 or x == 14 or y == tail - 2:
				c = gold.darkened(0.25 + fold)
			img.set_pixel(x + 2, y, c)
	_rect(img, 0, 0, 20, 2, Color(0.3, 0.22, 0.18))       # rod
	_rect(img, 9, 12, 2, 18, gold)                        # blade
	_rect(img, 6, 25, 8, 2, gold)                         # guard
	_rect(img, 9, 30, 2, 2, gold.darkened(0.3))           # pommel
	return img


static func chain(length: int, col: Color) -> Image:
	var img: Image = new_image(7, length)
	for y: int in range(0, length, 6):
		_rect(img, 2, y, 3, 4, col)            # link seen from the front
		_rect(img, 3, y + 1, 1, 2, CLEAR)
		_rect(img, 3, y + 4, 1, 2, col.darkened(0.3))  # link seen from the side
		_px(img, 2, y, col.lightened(0.2))
	return img


## A slanted beam of light falling down-left from a window `w` wide (additive).
static func light_shaft(w: int, length: int, col: Color, strength: float) -> Image:
	var slant: float = 0.45
	var reach: int = int(length * slant)
	var img: Image = new_image(w + reach, length)
	for y: int in length:
		var a: float = strength * pow(1.0 - float(y) / length, 1.3)
		var x: int = reach - int(y * slant)
		_rect(img, x, y, w, 1, Color(col, a * 0.6))
		_rect(img, x + 4, y, w - 8, 1, Color(col, a))
	return img
