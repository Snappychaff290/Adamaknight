class_name LevelLibrary
extends RefCounted
## All playable levels, defined in code. To add a level: write a _make_*() function and
## add it to all(). Each level is one 640x360 screen. Floor top is usually y=340, so
## spawn/pickup points sit at about (platform top - 9).

const SIZE: Vector2 = Vector2(640, 360)

static var _levels: Array[LevelDef] = []


static func all() -> Array[LevelDef]:
	if _levels.is_empty():
		_levels = [_make_crossfire(), _make_shaft(), _make_runway(), _make_speedway(),
			_make_tower(), _make_gap(), _make_box()]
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


## The training room (not in the level select): walls for wall-bounce practice, platforms
## to practice on, two turrets that shoot and one that lobs grenades.
static func training() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "TRAINING"
	l.theme = "cellar"
	l.description = "Practice reflects, catches and wall bounces against turrets."
	l.solids = _shell()
	var extra: Array[Rect2] = [
		Rect2(10, 180, 40, 8),
		Rect2(590, 180, 40, 8),
		Rect2(250, 260, 140, 8),
		Rect2(140, 200, 60, 8),
		Rect2(440, 200, 60, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(320, 320)]
	l.pickup_points = [Vector2(320, 251), Vector2(170, 191), Vector2(470, 191)]
	l.torches = [Vector2(40, 330), Vector2(600, 330)]
	l.turret_points = [Vector2(60, 60), Vector2(580, 60), Vector2(320, 26)]
	l.turret_kinds = [TurretManager.Kind.SHOOTER, TurretManager.Kind.SHOOTER, TurretManager.Kind.LOBBER]
	return l


## Three screens tall: climb with wall jumps, kicks and recoil. The camera follows.
static func _make_tower() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "THE TOWER"
	l.description = "Three screens tall. Climb with wall jumps, kicks and recoil."
	l.size = Vector2(640, 1080)
	l.solids = _shell(l.size)
	var extra: Array[Rect2] = [
		Rect2(80, 980, 140, 8), Rect2(420, 980, 140, 8),
		Rect2(250, 900, 140, 8),
		Rect2(40, 820, 120, 8), Rect2(480, 820, 120, 8),
		Rect2(200, 740, 60, 8), Rect2(380, 740, 60, 8),
		Rect2(300, 620, 14, 120),   # central pillar to bounce off
		Rect2(60, 660, 100, 8), Rect2(480, 660, 100, 8),
		Rect2(220, 560, 200, 8),
		Rect2(40, 480, 90, 8), Rect2(510, 480, 90, 8),
		Rect2(250, 400, 140, 8),
		Rect2(110, 320, 80, 8), Rect2(450, 320, 80, 8),
		Rect2(280, 230, 80, 8),
		Rect2(60, 160, 100, 8), Rect2(480, 160, 100, 8),
		Rect2(250, 90, 140, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(100, 1040), Vector2(540, 1040), Vector2(320, 880), Vector2(320, 540), Vector2(320, 380)]
	l.pickup_points = [Vector2(320, 891), Vector2(110, 651), Vector2(530, 651), Vector2(320, 551),
		Vector2(320, 391), Vector2(320, 221), Vector2(320, 81)]
	l.torches = [Vector2(40, 1050), Vector2(600, 1050), Vector2(320, 560), Vector2(320, 90)]
	return l


## No floor in the middle: fall and you're out. Floating stepping stones over the gap.
static func _make_gap() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "THE GAP"
	l.theme = "sunset"
	l.description = "No floor in the middle. Fall in and you're out. Recoil and kicks save you."
	var w: float = SIZE.x
	var h: float = SIZE.y
	l.solids = [
		Rect2(0, h - 20, 200, 20),      # left floor
		Rect2(w - 200, h - 20, 200, 20),  # right floor
		Rect2(0, 0, w, 10),
		Rect2(0, 0, 10, h),
		Rect2(w - 10, 0, 10, h),
	]
	var extra: Array[Rect2] = [
		Rect2(255, 290, 40, 8), Rect2(345, 290, 40, 8),
		Rect2(290, 210, 60, 8),
		Rect2(60, 240, 80, 8), Rect2(500, 240, 80, 8),
		Rect2(160, 160, 60, 8), Rect2(420, 160, 60, 8),
		Rect2(300, 110, 40, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(80, 320), Vector2(560, 320), Vector2(100, 220), Vector2(540, 220)]
	l.pickup_points = [Vector2(320, 201), Vector2(100, 231), Vector2(540, 231), Vector2(320, 101)]
	l.torches = [Vector2(30, 330), Vector2(610, 330), Vector2(320, 210)]
	return l


## A small closed box: no room to run, made for punches and point-blank reflects.
static func _make_box() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "THE BOX"
	l.theme = "cellar"
	l.description = "Tight quarters. Fists, point-blank reflects and grenade panic."
	var w: float = SIZE.x
	var h: float = SIZE.y
	l.solids = [
		Rect2(0, h - 70, w, 70),       # thick floor
		Rect2(0, 0, w, 80),           # thick ceiling
		Rect2(0, 0, 150, h),          # thick walls
		Rect2(w - 150, 0, 150, h),
		Rect2(270, 220, 100, 8),      # one platform in the middle
		Rect2(150, 180, 30, 8), Rect2(w - 180, 180, 30, 8),  # wall ledges
	]
	l.spawn_points = [Vector2(190, 270), Vector2(450, 270), Vector2(320, 200), Vector2(320, 270)]
	l.pickup_points = [Vector2(320, 211), Vector2(200, 281), Vector2(440, 281)]
	l.torches = [Vector2(160, 280), Vector2(480, 280)]
	return l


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
	l.theme = "cellar"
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
	l.theme = "night"
	l.description = "A long open floor. Build speed, slide, and launch off the bumps."
	l.solids = _shell()
	var extra: Array[Rect2] = [
		Rect2(150, 326, 30, 14),   # floor bumps
		Rect2(460, 326, 30, 14),
		Rect2(220, 260, 200, 8),   # low bridge
		Rect2(60, 190, 70, 8),
		Rect2(510, 190, 70, 8),
		Rect2(290, 150, 60, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(60, 320), Vector2(580, 320), Vector2(320, 240), Vector2(95, 170), Vector2(545, 170)]
	l.pickup_points = [Vector2(320, 251), Vector2(95, 181), Vector2(545, 181), Vector2(320, 141), Vector2(320, 331)]
	l.torches = [Vector2(30, 330), Vector2(610, 330), Vector2(320, 240)]
	return l


## Ultra-wide (4 screens) speed test track: a long floor to build run speed on, small
## bumps to hop, a hanging pillar in the middle to wall-bounce off (run under it or bounce
## off it), and end walls for perfect wall bounces back the other way.
static func _make_speedway() -> LevelDef:
	var l := LevelDef.new()
	l.display_name = "SPEEDWAY"
	l.theme = "sunset"
	l.description = "Ultra-wide speed test track. Build speed, bounce off the end walls."
	l.size = Vector2(2560, 360)
	l.solids = _shell(l.size)
	var extra: Array[Rect2] = [
		Rect2(500, 326, 40, 14),    # bumps
		Rect2(1000, 326, 40, 14),
		Rect2(1520, 326, 40, 14),
		Rect2(2020, 326, 40, 14),
		Rect2(1270, 10, 20, 200),   # hanging center pillar (run under, or bounce off it)
		Rect2(300, 250, 120, 8),    # platforms
		Rect2(820, 215, 140, 8),
		Rect2(1600, 215, 140, 8),
		Rect2(2140, 250, 120, 8),
		Rect2(10, 200, 60, 8),      # ledges by the end walls
		Rect2(2490, 200, 60, 8),
	]
	l.solids.append_array(extra)
	l.spawn_points = [Vector2(900, 320), Vector2(1660, 320), Vector2(120, 320), Vector2(2440, 320), Vector2(890, 195), Vector2(1670, 195)]
	l.pickup_points = [Vector2(360, 241), Vector2(890, 206), Vector2(1670, 206), Vector2(2200, 241), Vector2(1280, 331)]
	l.torches = [Vector2(200, 330), Vector2(760, 330), Vector2(1280, 330), Vector2(1800, 330), Vector2(2360, 330)]
	return l
