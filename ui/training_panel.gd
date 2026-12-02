class_name TrainingPanel
extends CanvasLayer
## Training room HUD: practice counters and rotating tips. Reads world signals only.

const TIPS := [
	"Roll so your BACK faces the shot: the shield sends it back to the turret.",
	"Hit a turret with its own shot to stun it.",
	"Grab (E / L2) right as a shot reaches your hand, then throw it back.",
	"Grenades can be caught too. Throw them back before the fuse runs out!",
	"Hold into a wall while falling to slide. Jump right after hitting a wall: perfect bounce.",
	"Shoot down to fly up. Jump in mid-air for a kick.",
	"Hold shoot with a grenade to wind up. Roll while throwing to throw it far.",
]
const TIP_SECONDS: float = 7.0

var world: GameWorld
var _stats: Label
var _tip: Label
var _tip_time: float = 0.0
var _tip_index: int = 0
var _reflects: int = 0
var _catches: int = 0
var _turret_hits: int = 0
var _bounces: int = 0
var _deaths: int = 0


func setup(game_world: GameWorld) -> void:
	world = game_world


func _ready() -> void:
	layer = 5
	_stats = MenuStyle.label("", 8, Color(1, 1, 1, 0.9))
	_stats.position = Vector2(12, 46)
	add_child(_stats)
	_tip = MenuStyle.label("", 8, Color(1, 0.9, 0.6))
	_tip.position = Vector2(0, 334)
	_tip.size = Vector2(640, 12)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_tip)
	world.projectile_blocked.connect(func(_pos: Vector2, _dir: Vector2, id: int) -> void:
		if id == 0:
			_reflects += 1)
	world.projectile_grabbed.connect(func(_pos: Vector2, id: int) -> void:
		if id == 0:
			_catches += 1)
	world.turret_hit.connect(func(_index: int, _pos: Vector2, id: int) -> void:
		if id == 0:
			_turret_hits += 1)
	world.player_wall_bounced.connect(func(id: int, _pos: Vector2, _dir: int, _speed: float) -> void:
		if id == 0:
			_bounces += 1)
	world.player_died.connect(func(id: int, _pos: Vector2) -> void:
		if id == 0:
			_deaths += 1)
	_tip.text = TIPS[0]


func _process(delta: float) -> void:
	_stats.text = "TRAINING\nREFLECTS  %d\nCATCHES   %d\nTURRET HITS  %d\nWALL BOUNCES  %d\nDEATHS  %d" % [
		_reflects, _catches, _turret_hits, _bounces, _deaths]
	_tip_time += delta
	if _tip_time >= TIP_SECONDS:
		_tip_time = 0.0
		_tip_index = (_tip_index + 1) % TIPS.size()
		_tip.text = TIPS[_tip_index]
