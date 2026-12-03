extends Node2D
## The HUB: the game's main menu is a level. Your knight (your saved profile) runs around a
## hall; standing at a door and pressing INTERACT (E / D-pad up) opens that part of the game: LOCAL MATCH (match setup),
## ONLINE, TRAINING, CONTROLS. The WARDROBE customizes your knight. Esc / Start opens
## the pause menu (options, quit). Add a door: append to DOORS (and handle its action in
## _activate). Built in code like the arena; the doors themselves are visual/menu logic
## (not simulation).

const VIEW: Vector2 = Vector2(640, 360)
const SIZE: Vector2 = Vector2(1280, 360)
const FLOOR_Y: float = 340.0
const DOOR_SIZE: Vector2 = Vector2(26, 40)
## name, x center, action, color.
const DOORS := [
	["CONTROLS", 90.0, "controls", Color(0.6, 0.6, 0.75)],
	["LOCAL MATCH", 240.0, "setup", Color(1.0, 0.6, 0.25)],
	["ONLINE", 420.0, "online", Color(0.35, 0.8, 1.0)],
	["WARDROBE", 860.0, "wardrobe", Color(0.85, 0.6, 1.0)],
	["TRAINING", 1060.0, "training", Color(0.55, 1.0, 0.5)],
	["SOON", 1210.0, "", Color(0.45, 0.42, 0.4)],
]
# Loaded by path so brand-new scripts work before Godot registers their class names.
const MAIN_MENU := preload("res://ui/main_menu.gd")
const WARDROBE := preload("res://ui/wardrobe.gd")
const HUB_DECOR := preload("res://levels/hub_decor.gd")

@export var player_tuning: PlayerTuning = preload("res://player/default_player_tuning.tres")
@export var ambient_color: Color = Color(0.36, 0.33, 0.45)
@export var background_color: Color = Color(0.09, 0.08, 0.13)

var world: GameWorld
var view: PixelView
var player: Player
var _menu: MAIN_MENU
var _wardrobe: WARDROBE
var _pause: PauseMenu
var _busy: bool = false
var _decor: Node2D


func _ready() -> void:
	view = PixelView.new()
	add_child(view)
	var stage: SubViewport = view.viewport

	var bg := ColorRect.new()
	bg.color = background_color
	bg.position = -VIEW
	bg.size = SIZE + VIEW * 2.0
	bg.z_index = -10
	stage.add_child(bg)
	var ambient := CanvasModulate.new()
	ambient.color = ambient_color
	stage.add_child(ambient)

	var decor := HUB_DECOR.new()
	decor.doors = DOORS
	decor.door_size = DOOR_SIZE
	decor.floor_y = FLOOR_Y
	stage.add_child(decor)
	_decor = decor

	world = GameWorld.new()
	world.name = "World"
	world.kills_to_win = 0
	world.kill_y = SIZE.y + 200.0
	stage.add_child(world)
	var level := LevelGeometry.new()
	level.solids = _solids()
	world.add_child(level)
	var pickups: Array[Vector2] = [Vector2(640, 261), Vector2(330, 221), Vector2(950, 221)]
	world.pickups.set_points(pickups)
	var spawns: Array[Vector2] = [Vector2(640, 320)]
	world.spawn_points = spawns
	Palette.set_player_slots([0] as Array[int])
	player = Player.new()
	player.setup(0, Palette.slot_color(0), spawns[0], player_tuning)
	world.add_player(player)
	world.set_device(0, GameSession.slot_devices[0])

	var camera := ShakeCamera.new()
	camera.position = spawns[0]
	camera.bounds = Rect2(Vector2.ZERO, SIZE)
	camera.follow_world = world
	stage.add_child(camera)
	view.camera = camera
	camera.make_current()
	var fx := FxDirector.new()
	fx.setup(world, camera)
	stage.add_child(fx)
	var slowmo := SlowMotion.new()
	slowmo.world = world
	add_child(slowmo)

	# Screen-space UI.
	var ui := CanvasLayer.new()
	ui.layer = 5
	add_child(ui)
	var hello := PixelText.new()
	hello.text = "WELCOME, %s" % GameSession.profile_name.to_upper()
	hello.color = Palette.slot_color(0)
	hello.position = Vector2(12, 12)
	ui.add_child(hello)
	var hint := PixelText.new()
	hint.text = "INTERACT AT A DOOR     ESC / START: OPTIONS"
	hint.color = Color(1, 1, 1, 0.55)
	hint.position = Vector2(12, 22)
	ui.add_child(hint)

	var overlay := CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	_menu = MAIN_MENU.new()
	_menu.hub_mode = true
	_menu.closed.connect(_on_overlay_closed)
	overlay.add_child(_menu)
	_wardrobe = WARDROBE.new()
	_wardrobe.closed.connect(_on_overlay_closed)
	_wardrobe.look_changed.connect(func() -> void:
		player.apply_look(Palette.slot_color(0), GameSession.helmet_for_slot(0))
		hello.color = Palette.slot_color(0))
	overlay.add_child(_wardrobe)

	_pause = PauseMenu.new()
	_pause.hub = true
	add_child(_pause)

	# Coming back from a match to a specific page (level select, online lobby).
	var start_page: String = GameSession.menu_start_page
	GameSession.menu_start_page = ""
	if start_page == "levels" or start_page == "online":
		_open_menu(start_page)


func _solids() -> Array[Rect2]:
	var s: Array[Rect2] = [
		Rect2(0, FLOOR_Y, SIZE.x, SIZE.y - FLOOR_Y),  # floor
		Rect2(0, 0, SIZE.x, 10),                     # ceiling
		Rect2(0, 0, 10, SIZE.y),
		Rect2(SIZE.x - 10, 0, 10, SIZE.y),
		Rect2(560, 270, 160, 8),                     # center platform
		Rect2(290, 230, 80, 8),
		Rect2(910, 230, 80, 8),
		Rect2(500, 326, 24, 14),                     # bumps to hop / step up
		Rect2(756, 326, 24, 14),
		Rect2(140, 180, 50, 8),
		Rect2(1090, 180, 50, 8),
	]
	return s


func _physics_process(_delta: float) -> void:
	if _busy or player == null or not player.alive:
		_decor.set("highlight", -1)
		return
	var here: int = -1
	var at: Vector2 = player.global_position
	for i: int in DOORS.size():
		var rect := Rect2(Vector2(float(DOORS[i][1]) - DOOR_SIZE.x * 0.5, FLOOR_Y - DOOR_SIZE.y), DOOR_SIZE)
		if rect.grow(4.0).has_point(at):
			here = i
	_decor.set("highlight", here)
	_decor.set("prompt", _interact_key_name())
	var interact: StringName = InputActions.name_for(GameSession.slot_devices[0], "interact")
	if here >= 0 and Input.is_action_just_pressed(interact):
		var action: String = DOORS[here][2]
		_activate(action if action != "" else "soon")


## What to show on the door prompt for the device driving the knight.
func _interact_key_name() -> String:
	match GameSession.slot_devices[0]:
		InputActions.KEYBOARD_MOUSE:
			return "E"
		InputActions.KEYBOARD_ARROWS:
			return "N"
	return "UP"


func _activate(action: String) -> void:
	match action:
		"training":
			GameSession.start_training()
		"wardrobe":
			_set_busy(true)
			_wardrobe.open()
		"soon":
			pass  # boarded up: more doors later
		_:
			_open_menu(action)


func _open_menu(page: String) -> void:
	_set_busy(true)
	_menu.open(page)


func _on_overlay_closed() -> void:
	_set_busy(false)


## While a door's menu / the wardrobe is open the hub stops (the knight freezes) and the
## pause menu stays out of the way.
func _set_busy(on: bool) -> void:
	_busy = on
	world.auto_sample_input = not on
	_pause.enabled = not on


## Whatever you touch drives the knight: a gamepad button / stick switches P1 to that pad,
## the keyboard or mouse switches back.
func _input(event: InputEvent) -> void:
	if _busy:
		return
	var device: int = -1
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		device = InputActions.FIRST_PAD + event.device
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
		device = InputActions.FIRST_PAD + event.device
	elif event is InputEventKey or event is InputEventMouseButton:
		device = InputActions.KEYBOARD_MOUSE
	if device < 0 or device >= InputActions.DEVICE_COUNT or device == GameSession.slot_devices[0]:
		return
	GameSession.slot_devices[0] = device
	world.set_device(0, device)
