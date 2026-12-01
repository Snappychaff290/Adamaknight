extends Node2D
## Test arena. Everything is built in code: level geometry, GameWorld, players, camera,
## lighting, FX and HUD.

const ARENA_SIZE: Vector2 = Vector2(640, 360)

@export var player_tuning: PlayerTuning = preload("res://player/default_player_tuning.tres")
## CanvasModulate tint: lower = darker scene, so lights carry more of the look.
@export var ambient_color: Color = Color(0.3, 0.28, 0.4)
@export var background_color: Color = Color(0.09, 0.08, 0.13)

var world: GameWorld


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = background_color
	bg.size = ARENA_SIZE
	bg.z_index = -10
	add_child(bg)

	var ambient := CanvasModulate.new()
	ambient.color = ambient_color
	add_child(ambient)

	world = GameWorld.new()
	world.name = "World"
	add_child(world)

	var level := LevelGeometry.new()
	level.name = "Level"
	level.solids = _solids()
	world.add_child(level)
	_add_torches()

	var pickup_points: Array[Vector2] = [Vector2(135, 261), Vector2(505, 261), Vector2(320, 201),
		Vector2(80, 151), Vector2(560, 151)]
	world.pickups.set_points(pickup_points)
	world.spawn_points = [Vector2(100, 320), Vector2(540, 320), Vector2(320, 180), Vector2(85, 140), Vector2(555, 140)]
	for i: int in 2:
		var p := Player.new()
		p.setup(i, Palette.player_color(i), world.spawn_points[i], player_tuning)
		world.add_player(p)

	var camera := ShakeCamera.new()
	camera.position = ARENA_SIZE * 0.5
	add_child(camera)
	camera.make_current()

	var fx := FxDirector.new()
	fx.name = "Fx"
	fx.setup(world, camera)
	add_child(fx)

	var slowmo := SlowMotion.new()
	slowmo.world = world
	add_child(slowmo)

	var hud := Hud.new()
	hud.setup(world)
	add_child(hud)


## Debug keys. F1: toggle an AI opponent on P2.
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F1:
		world.set_bot(1, not world.is_bot(1))


static func _solids() -> Array[Rect2]:
	return [
		Rect2(0, 340, 640, 20),   # floor
		Rect2(0, 0, 640, 10),     # ceiling
		Rect2(0, 0, 10, 360),     # left wall
		Rect2(630, 0, 10, 360),   # right wall
		Rect2(300, 300, 40, 40),  # center cover block
		Rect2(80, 270, 110, 8),
		Rect2(450, 270, 110, 8),
		Rect2(250, 210, 140, 8),
		Rect2(30, 160, 100, 8),
		Rect2(510, 160, 100, 8),
		Rect2(160, 110, 60, 8),
		Rect2(420, 110, 60, 8),
	]


func _add_torches() -> void:
	for pos: Vector2 in [Vector2(40, 330), Vector2(600, 330), Vector2(320, 200)]:
		var flame := ColorRect.new()
		flame.color = Color(1.0, 0.65, 0.25)
		flame.size = Vector2(2, 3)
		flame.position = pos - Vector2(1, 3)
		flame.material = FxResources.unshaded_material()
		add_child(flame)
		var light := PointLight2D.new()
		light.texture = FxResources.light_texture()
		light.color = Color(1.0, 0.6, 0.3)
		light.energy = 0.7
		light.texture_scale = 1.6
		light.position = pos
		add_child(light)
