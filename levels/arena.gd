extends Node2D
## The match scene. Builds the level chosen in GameSession, plus the GameWorld, players,
## camera, lighting, FX, HUD and pause menu, all in code. Running this scene directly
## (F6) uses GameSession's defaults.

const ARENA_SIZE: Vector2 = Vector2(640, 360)

@export var player_tuning: PlayerTuning = preload("res://player/default_player_tuning.tres")
## CanvasModulate tint: lower = darker scene, so lights carry more of the look.
@export var ambient_color: Color = Color(0.3, 0.28, 0.4)
@export var background_color: Color = Color(0.09, 0.08, 0.13)

var world: GameWorld
## The world is rendered inside this (fixed art-pixel grid at any zoom).
var view: PixelView


func _ready() -> void:
	var level_def: LevelDef = GameSession.current_level()
	view = PixelView.new()
	view.name = "PixelView"
	add_child(view)
	var stage: SubViewport = view.viewport

	var bg := ColorRect.new()
	bg.color = background_color
	bg.position = -ARENA_SIZE
	bg.size = level_def.size + ARENA_SIZE * 2.0
	bg.z_index = -10
	stage.add_child(bg)

	var ambient := CanvasModulate.new()
	ambient.color = ambient_color
	stage.add_child(ambient)

	world = GameWorld.new()
	world.name = "World"
	world.kills_to_win = GameSession.kills_to_win
	world.kill_y = level_def.size.y + 200.0
	stage.add_child(world)

	var level := LevelGeometry.new()
	level.name = "Level"
	level.solids = level_def.solids
	world.add_child(level)
	_add_torches(stage, level_def.torches)

	world.pickups.set_points(level_def.pickup_points)
	world.spawn_points = level_def.spawn_points
	# One player per active setup slot (Smash-style: HUMAN with a device, or AI).
	var slots: Array[int] = GameSession.active_slots()
	Palette.set_player_slots(slots)
	for i: int in slots.size():
		var slot: int = slots[i]
		var p := Player.new()
		p.setup(i, Palette.slot_color(slot), world.spawn_points[i % world.spawn_points.size()], player_tuning)
		world.add_player(p)
		if GameSession.slot_kinds[slot] == GameSession.SlotKind.AI:
			world.set_bot(i, true)
		else:
			world.set_device(i, GameSession.slot_devices[slot])

	var camera := ShakeCamera.new()
	camera.position = ARENA_SIZE * 0.5
	camera.bounds = Rect2(Vector2.ZERO, level_def.size)
	if level_def.size.x > ARENA_SIZE.x or level_def.size.y > ARENA_SIZE.y:
		camera.follow_world = world  # wide level: follow the players
		var sum := Vector2.ZERO
		for p: Player in world.players:
			sum += p.global_position
		camera.position = sum / maxf(world.players.size(), 1.0)
	stage.add_child(camera)
	view.camera = camera
	camera.make_current()

	var fx := FxDirector.new()
	fx.name = "Fx"
	fx.setup(world, camera)
	stage.add_child(fx)

	var slowmo := SlowMotion.new()
	slowmo.world = world
	add_child(slowmo)

	var hud := Hud.new()
	hud.setup(world)
	hud.pixel_view = view
	add_child(hud)

	var results := ResultsScreen.new()
	results.setup(world)
	add_child(results)

	add_child(PauseMenu.new())

	var debug := DebugOverlay.new()
	debug.setup(world)
	add_child(debug)
	world.begin_countdown()


## Debug keys. F1: toggle AI control of the second player.
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F1 and world.players.size() > 1:
		world.set_bot(1, not world.is_bot(1))


func _add_torches(stage: Node, positions: Array[Vector2]) -> void:
	for pos: Vector2 in positions:
		var flame := ColorRect.new()
		flame.color = Color(1.0, 0.65, 0.25)
		flame.size = Vector2(2, 3)
		flame.position = pos - Vector2(1, 3)
		flame.material = FxResources.unshaded_material()
		stage.add_child(flame)
		var light := PointLight2D.new()
		light.texture = FxResources.light_texture()
		light.color = Color(1.0, 0.6, 0.3)
		light.energy = 0.7
		light.texture_scale = 1.6
		light.position = pos
		stage.add_child(light)
