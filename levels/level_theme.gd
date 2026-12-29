extends RefCounted
## Look of a level's backdrop: palettes, ambient light and which scenery is built.
## Visual only. Pick one per level with `LevelDef.theme`; add one in `_setup()`.

## Tint of everything that isn't lit (CanvasModulate): lower = darker, lights matter more.
var ambient: Color = Color(0.46, 0.44, 0.6)
## Back wall bricks, dark -> light. The darkest also colors the void outside the level.
var wall: Array[Color] = []
## Window frames, cornices, pillar capitals.
var trim: Color = Color.GRAY
## Sky from the top down to the horizon.
var sky: Array[Color] = []
var moon: Color = Color.WHITE
var brick: Vector2i = Vector2i(16, 8)
## Open air: free-standing ruined pillars in front of the sky instead of a back wall.
var open_air: bool = false
## Window opening in the back wall and the top of the first row of windows.
var window: Vector2i = Vector2i(34, 130)
var window_y: int = 74
var cornices: bool = false
## Cloth banners on every other pillar (alpha 0 = none).
var banner: Color = Color(0, 0, 0, 0)
var chains: bool = false
## Strength of the light falling in through the windows (0 = none).
var shafts: float = 0.0
var fog: Color = Color(0.6, 0.6, 0.8, 0.2)
## Height of the ground fog in pixels.
var fog_height: float = 50.0
var mote: Color = Color(0.8, 0.85, 1.0)

static var _themes: Dictionary = {}


static func named(theme_name: String) -> RefCounted:
	if not _themes.has(theme_name):
		var t: RefCounted = new()
		t.call("_setup", theme_name)
		_themes[theme_name] = t
	return _themes[theme_name]


static func _colors(hex: PackedStringArray) -> Array[Color]:
	var out: Array[Color] = []
	for h: String in hex:
		out.append(Color.html(h))
	return out


func _setup(theme_name: String) -> void:
	match theme_name:
		"cellar":  # low, damp and green; big rough blocks, small windows, chains
			ambient = Color(0.46, 0.5, 0.52)
			wall = _colors(["1c2224", "252d2e", "303a39", "3d4845"])
			trim = Color.html("56625a")
			sky = _colors(["0b1a20", "12303a", "1e5058", "2f7470"])
			moon = Color.html("c8f0e0")
			brick = Vector2i(24, 12)
			window = Vector2i(32, 34)
			window_y = 118
			chains = true
			shafts = 0.08
			fog = Color(0.5, 0.75, 0.65, 0.22)
			mote = Color(0.7, 1.0, 0.8)
		"sunset":  # ruined colonnade against a burning sky
			ambient = Color(0.54, 0.46, 0.53)
			wall = _colors(["2a2233", "382d42", "483a50", "5b4a5e"])
			trim = Color.html("76606c")
			sky = _colors(["1a1440", "43235c", "8a3a62", "d9705a"])
			moon = Color.html("ffe2b0")
			open_air = true
			fog = Color(0.95, 0.6, 0.65, 0.3)
			fog_height = 80.0
			mote = Color(1.0, 0.75, 0.45)
		"night":  # the same ruins under a cold moon
			ambient = Color(0.44, 0.48, 0.62)
			wall = _colors(["1d2535", "273145", "334058", "43526b"])
			trim = Color.html("5c6c86")
			sky = _colors(["080c22", "10204a", "1f4270", "4a86a0"])
			moon = Color.html("eef4ff")
			open_air = true
			fog = Color(0.6, 0.8, 1.0, 0.25)
			fog_height = 70.0
			mote = Color(0.75, 1.0, 0.6)  # fireflies
		"hall":  # the hub: a warmer, lived-in keep
			ambient = Color(0.5, 0.45, 0.55)
			wall = _colors(["29212b", "352a35", "433540", "54434b"])
			trim = Color.html("715b5c")
			sky = _colors(["0d1230", "1a2350", "33407a", "6a6ba8"])
			moon = Color.html("e8ecff")
			cornices = true
			banner = Color.html("8a2c38")
			shafts = 0.1
			fog = Color(0.8, 0.65, 0.7, 0.12)
			mote = Color(1.0, 0.85, 0.65)
		_:  # "keep": moonlit castle hall with tall windows
			wall = _colors(["1f1e2e", "28273a", "323147", "3e3c55"])
			trim = Color.html("565272")
			sky = _colors(["0d1230", "1a2350", "33407a", "6a6ba8"])
			moon = Color.html("e8ecff")
			cornices = true
			banner = Color.html("5a2a58")
			shafts = 0.12
