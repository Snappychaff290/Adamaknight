class_name LevelLibrary
extends RefCounted
## All playable levels, defined in code. To add a level: write a _make_*() function and
## add it to all(). Each level is one 640x360 screen. Floor top is usually y=340, so
## spawn/pickup points sit at about (platform top - 9).

const SIZE: Vector2 = Vector2(640, 360)

static var _levels: Array[LevelDef] = []


static func all() -> Array[LevelDef]:
	if _levels.is_empty():
		_levels = [_make_crossfire(), _make_shaft(), _make_runway(), _make_speedway()]
	return _levels


static func count() -> int:
	return all().size()


static func get_level(index: int) -> LevelDef:
	var levels: Array[LevelDef] = all()
	return levels[clampi(index, 0, levels.size() - 1)]


## Outer shell shared by every level: floor, ceiling and both walls.
static func _shell(level_size: Vector2 = SIZE) -> Array[Rect2]:
	var w: float = level_size.x
	var h: float = level_size.y
	return [
		Rect2(0, h - 20, w, 20),
		Rect2(0, 0, w, 10),
		Rect2(0, 0, 10, h),
		Rect2(w - 10, 0, 10, h),
	]


## The original arena: symmetric platforms around a center cover block.
static func _make_crossfire() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "CROSSFIRE"
	l.description = "The classic. Layered platforms around a center cover block."
	l.solids = _shell()
	var extra: Array[Rect2] = [
		Rect2(300, 300, 40, 40),
		Rect2(80, 270, 110, 8),
		Rect2(450, 270, 110, 8),
		Rect2(250, 210, 140, 8),
		Rect2(30, 160, 100, 8),
		Rect2(510, 160, 100, 8),
		Rect2(160, 110, 60, 8),
		Rect2(420, 110, 60, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(100, 320), Vector2(540, 320), Vector2(320, 180), Vector2(85, 140), Vector2(555, 140)]
	l.pickup_points = [Vector2(135, 261), Vector2(505, 261), Vector2(320, 201), Vector2(80, 151), Vector2(560, 151)]
	l.torches = [Vector2(40, 330), Vector2(600, 330), Vector2(320, 200)]
	return l


## Two hanging pillars split the room into three shafts: built for wall slides, wall
## jumps and perfect wall bounces.
static func _make_shaft() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "THE SHAFT"
	l.description = "Hanging pillars and tall walls. Wall jump and bounce your way up."
	l.solids = _shell()
	var extra: Array[Rect2] = [
		Rect2(190, 90, 14, 170),   # left pillar (gap underneath)
		Rect2(436, 90, 14, 170),   # right pillar
		Rect2(270, 250, 100, 8),
		Rect2(250, 170, 140, 8),
		Rect2(285, 100, 70, 8),
		Rect2(10, 230, 60, 8),
		Rect2(570, 230, 60, 8),
		Rect2(10, 140, 50, 8),
		Rect2(580, 140, 50, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(60, 320), Vector2(580, 320), Vector2(320, 230), Vector2(320, 150)]
	l.pickup_points = [Vector2(320, 241), Vector2(320, 161), Vector2(40, 221), Vector2(600, 221), Vector2(320, 91)]
	l.torches = [Vector2(100, 330), Vector2(540, 330), Vector2(320, 160)]
	return l


## A long open floor with small bumps and a low bridge: built for run build-up, slides
## and recoil launches.
static func _make_runway() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "RUNWAY"
	l.description = "A long open floor. Build speed, slide, and launch off the bumps."
	l.solids = _shell()
	var extra: Array[Rect2] = [
		Rect2(150, 326, 30, 14),   # floor bumps
		Rect2(460, 326, 30, 14),
		Rect2(220, 250, 200, 8),   # low bridge
		Rect2(60, 190, 70, 8),
		Rect2(510, 190, 70, 8),
		Rect2(290, 150, 60, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(60, 320), Vector2(580, 320), Vector2(320, 230), Vector2(95, 170), Vector2(545, 170)]
	l.pickup_points = [Vector2(320, 241), Vector2(95, 181), Vector2(545, 181), Vector2(320, 141), Vector2(320, 331)]
	l.torches = [Vector2(30, 330), Vector2(610, 330), Vector2(320, 240)]
	return l


## Ultra-wide (4 screens) speed test track: a long floor to build run speed on, small
## bumps to hop, a hanging pillar in the middle to wall-bounce off (run under it or bounce
## off it), and end walls for perfect wall bounces back the other way.
static func _make_speedway() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "SPEEDWAY"
	l.description = "Ultra-wide speed test track. Build speed, bounce off the end walls."
	l.size = Vector2(2560, 360)
	l.solids = _shell(l.size)
	var extra: Array[Rect2] = [
		Rect2(500, 326, 40, 14),    # bumps
		Rect2(1000, 326, 40, 14),
		Rect2(1520, 326, 40, 14),
		Rect2(2020, 326, 40, 14),
		Rect2(1270, 10, 20, 200),   # hanging center pillar (run under, or bounce off it)
		Rect2(300, 230, 120, 8),    # platforms
		Rect2(820, 200, 140, 8),
		Rect2(1600, 200, 140, 8),
		Rect2(2140, 230, 120, 8),
		Rect2(10, 200, 60, 8),      # ledges by the end walls
		Rect2(2490, 200, 60, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(900, 320), Vector2(1660, 320), Vector2(120, 320), Vector2(2440, 320), Vector2(890, 180), Vector2(1670, 180)]
	l.pickup_points = [Vector2(360, 221), Vector2(890, 191), Vector2(1670, 191), Vector2(2200, 221), Vector2(1280, 331)]
	l.torches = [Vector2(200, 330), Vector2(760, 330), Vector2(1280, 330), Vector2(1800, 330), Vector2(2360, 330)]
	return l
