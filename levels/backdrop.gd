extends Node2D
## Everything behind the playfield: sky and mountains with parallax, the back wall (or
## ruins), light shafts, banners, chains, fog and drifting dust. Visual only: built from
## BackdropArt stamps for a LevelTheme, never read by the simulation.
##
## Set `size` and `theme_name` before adding it to the tree; set `camera` for parallax.

const THEME := preload("res://levels/level_theme.gd")
const ART := preload("res://levels/backdrop_art.gd")
const SWAY_SHADER: Shader = preload("res://fx/sway.gdshader")
const FOG_SHADER: Shader = preload("res://fx/fog.gdshader")
const VIGNETTE_SHADER: Shader = preload("res://fx/vignette.gdshader")
## Big surfaces are split into sprites of at most this size: Godot lights each canvas item
## with a limited number of lights, so one level-sized sprite would drop some of them.
const CHUNK: Vector2i = Vector2i(160, 120)
## How far the void color extends around the level.
const VOID_MARGIN: Vector2 = Vector2(1300, 800)

## Dust specks per 640x360 screen.
@export var motes_per_screen: float = 45.0
@export var cloud_speed: float = 2.5

var size: Vector2 = Vector2(640, 360)
var theme_name: String = "keep"
var seed_value: int = 7
var camera: Camera2D

var _theme: THEME
var _time: float = 0.0
## Repeating sky layers with how much each follows the camera (1 = infinitely far away)
## and its own drift in px/s.
var _layers: Array[Node2D] = []
var _follow: Array[float] = []
var _drift: Array[float] = []
var _shafts: Array[Sprite2D] = []
var _dust: Node2D
var _mote_at: PackedVector2Array = []
var _mote_speed: PackedVector2Array = []

## Baked textures, kept so rematches and restarts don't bake again.
static var _baked: Dictionary = {}


func _ready() -> void:
	z_index = -10
	# Moved per rendered frame, not per physics tick.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_theme = THEME.named(theme_name) as THEME
	var void_rect := ColorRect.new()
	void_rect.color = _theme.wall[0].darkened(0.6)
	void_rect.position = -VOID_MARGIN
	void_rect.size = size + VOID_MARGIN * 2.0
	void_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(void_rect)
	_build_sky()
	if _theme.open_air:
		_build_ruins()
	else:
		_build_wall()
	_build_fog()
	_build_dust()
	_process(0.0)


## Splits `tex` into CHUNK-sized sprites under `parent`, top left corner at `at`.
static func add_chunks(parent: Node, tex: Texture2D, at: Vector2) -> void:
	var full := Vector2i(tex.get_size())
	for y: int in range(0, full.y, CHUNK.y):
		for x: int in range(0, full.x, CHUNK.x):
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.region_enabled = true
			s.region_rect = Rect2(x, y, mini(CHUNK.x, full.x - x), mini(CHUNK.y, full.y - y))
			s.position = at + Vector2(x, y)
			parent.add_child(s)


## Full-screen corner darkening; add it between the PixelView and the HUD.
static func make_vignette(screen: Vector2) -> ColorRect:
	var v := ColorRect.new()
	v.size = screen
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE  # mouse aim must reach the PixelView
	var mat := ShaderMaterial.new()
	mat.shader = VIGNETTE_SHADER
	v.material = mat
	return v


func _bake(what: String, make: Callable) -> Texture2D:
	var key: String = "%s|%s|%s|%d" % [what, theme_name, str(size), seed_value]
	if not _baked.has(key):
		var img: Image = make.call()
		_baked[key] = ImageTexture.create_from_image(img)
	return _baked[key]


func _build_sky() -> void:
	var clip := Control.new()  # keeps the sliding layers inside the level
	clip.clip_contents = true
	clip.size = size
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	var h: int = int(size.y)
	_add_layer(clip, _bake("sky", func() -> Image: return ART.sky(h, _theme, seed_value)), 0.92, 0.0)
	_add_layer(clip, _bake("clouds", func() -> Image: return ART.clouds(h, _theme, seed_value + 1)), 0.85, cloud_speed)
	_add_layer(clip, _bake("far", func() -> Image: return ART.ridge(h, _theme, false, seed_value + 2)), 0.75, 0.0)
	_add_layer(clip, _bake("near", func() -> Image: return ART.ridge(h, _theme, true, seed_value + 3)), 0.55, 0.0)


func _add_layer(parent: Node, tex: Texture2D, follow: float, drift: float) -> void:
	var layer := Node2D.new()
	for i: int in ceili(size.x / ART.SKY_W) + 1:
		var s := Sprite2D.new()
		s.texture = tex
		s.centered = false
		s.position.x = (i - 1) * ART.SKY_W  # one spare copy on the left to slide in
		s.material = FxResources.unshaded_material()
		layer.add_child(s)
	parent.add_child(layer)
	_layers.append(layer)
	_follow.append(follow)
	_drift.append(drift)


func _build_wall() -> void:
	var px := Vector2i(size)
	add_chunks(self, _bake("wall", func() -> Image: return ART.wall(px, _theme, seed_value)), Vector2.ZERO)
	var bays: int = ceili(size.x / ART.BAY)
	if _theme.banner.a > 0.0:
		var cloth: Texture2D = _bake("banner", func() -> Image: return ART.banner(_theme.banner))
		for i: int in range(1, bays, 2):
			_hang(cloth, Vector2(i * ART.BAY - 10, 92), 1.6, 1.0)
	if _theme.chains:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for i: int in bays:
			var length: int = rng.randi_range(8, 28) * 6
			var links: Texture2D = _bake("chain%d" % length, func() -> Image: return ART.chain(length, _theme.trim))
			_hang(links, Vector2(i * ART.BAY + rng.randi_range(18, 34), 10), 2.0, 0.8)
	if _theme.shafts > 0.0:
		var glow := CanvasItemMaterial.new()
		glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		var length: int = _theme.window.y + 130
		var beam: Texture2D = _bake("shaft", func() -> Image:
			return ART.light_shaft(_theme.window.x, length, _theme.sky[3].lightened(0.25), _theme.shafts))
		for spot: Vector2i in ART.window_spots(px, _theme):
			var s := Sprite2D.new()
			s.texture = beam
			s.centered = false
			s.position = Vector2(spot.x - (beam.get_width() - _theme.window.x), spot.y + 4)
			s.material = glow
			add_child(s)
			_shafts.append(s)


func _hang(tex: Texture2D, at: Vector2, amount: float, speed: float) -> void:
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.position = at
	s.material = sway_material(false, amount, speed)
	add_child(s)


static func sway_material(from_bottom: bool, amount: float, speed: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SWAY_SHADER
	mat.set_shader_parameter("anchor_bottom", 1.0 if from_bottom else 0.0)
	mat.set_shader_parameter("amount", amount)
	mat.set_shader_parameter("speed", speed)
	return mat


## Free-standing pillars of different heights, most of them snapped.
func _build_ruins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var heights: Array[float] = [0.7, 0.83, 0.47, 0.83, 0.6]
	for i: int in ceili(size.x / 150.0) + 1:
		var kind: int = i % heights.size()
		var h: int = int(minf(size.y, 400.0) * heights[kind])
		var tex: Texture2D = _bake("ruin%d" % kind, func() -> Image:
			return ART.pillar(h, _theme, seed_value + kind, kind != 1 and kind != 3))
		add_chunks(self, tex, Vector2(i * 150 - 20 + rng.randi_range(-12, 12), size.y - h))


func _build_fog() -> void:
	var fog := ColorRect.new()
	fog.size = Vector2(size.x, _theme.fog_height)
	fog.position = Vector2(0, size.y - 20.0 - _theme.fog_height)
	if _theme.open_air:
		fog.size.y += 20.0  # down into the pits too
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = FOG_SHADER
	mat.set_shader_parameter("fog_color", _theme.fog)
	mat.set_shader_parameter("size_px", fog.size)
	fog.material = mat
	add_child(fog)


func _build_dust() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i: int in int(motes_per_screen * size.x * size.y / (640.0 * 360.0)):
		_mote_at.append(Vector2(rng.randf() * size.x, rng.randf() * size.y))
		_mote_speed.append(Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-4.0, 2.0)))
	_dust = Node2D.new()
	_dust.material = FxResources.unshaded_material()
	_dust.draw.connect(_draw_dust)
	add_child(_dust)


func _process(delta: float) -> void:
	_time += delta
	var scroll: float = 0.0
	if camera != null:
		scroll = camera.position.x - 320.0
	for i: int in _layers.size():
		_layers[i].position.x = roundf(fposmod(scroll * _follow[i] + _time * _drift[i], ART.SKY_W))
	for i: int in _shafts.size():
		_shafts[i].modulate.a = 0.8 + 0.2 * sin(_time * 0.5 + i * 1.7)  # clouds passing
	_dust.queue_redraw()


func _draw_dust() -> void:
	for i: int in _mote_at.size():
		var sway: float = sin(_time * 0.6 + i) * 6.0
		var at: Vector2 = _mote_at[i] + _mote_speed[i] * _time + Vector2(sway, 0)
		at = Vector2(fposmod(at.x, size.x), fposmod(at.y, size.y)).floor()
		var twinkle: float = 0.5 + 0.5 * sin(_time * 1.1 + i * 2.4)
		_dust.draw_rect(Rect2(at, Vector2.ONE), Color(_theme.mote, 0.08 + 0.3 * twinkle))
