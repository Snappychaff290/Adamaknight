class_name InputSampler
extends RefCounted
## Builds one PlayerInput per player per tick from local devices. This is the ONLY place
## gameplay input touches the Input singleton.

## Right-stick magnitude needed before the stick takes over aiming.
const STICK_AIM_DEADZONE: float = 0.4
## Without a stick/mouse aim, aim follows the move direction past this magnitude.
const MOVE_AIM_THRESHOLD: float = 0.5
## Raw left-stick values below this count as "not touching the stick".
const PAD_DEADZONE: float = 0.25
const BUTTON_BITS := [PlayerInput.JUMP, PlayerInput.SHOOT, PlayerInput.ROLL, PlayerInput.GRAB, PlayerInput.SWITCH, PlayerInput.THROW]
const BUTTON_NAMES := ["jump", "shoot", "roll", "grab", "switch_weapon", "throw_weapon"]

var _prev_held: Array[int] = []
var _last_aim: Array[Vector2] = []
## Player 1 aims with the mouse until a right stick is used; moving the mouse switches back.
var _p1_mouse_aim: bool = true
var _last_mouse_screen: Vector2 = Vector2.INF


func _init(player_count: int = InputActions.PLAYER_COUNT) -> void:
	for i: int in player_count:
		_prev_held.append(0)
		_last_aim.append(Vector2.RIGHT if i % 2 == 0 else Vector2.LEFT)


## `aim_origin` is the player's world position (for mouse aim); `mouse_space` is any
## CanvasItem in the gameplay canvas, used to convert the mouse into world space.
func sample(player_index: int, aim_origin: Vector2, mouse_space: CanvasItem) -> PlayerInput:
	var inp := PlayerInput.new()
	var device: int = InputActions.pad_device(player_index)
	var pad := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
	inp.pad_move = pad if pad.length() >= PAD_DEADZONE else Vector2.ZERO
	inp.move = Input.get_vector(_a(player_index, "move_left"), _a(player_index, "move_right"),
		_a(player_index, "move_up"), _a(player_index, "move_down"))

	var aim: Vector2 = _last_aim[player_index]
	inp.aim_is_stick = not (player_index == 0 and _p1_mouse_aim)
	var stick: Vector2 = Input.get_vector(_a(player_index, "aim_left"), _a(player_index, "aim_right"),
		_a(player_index, "aim_up"), _a(player_index, "aim_down"))
	if stick.length() >= STICK_AIM_DEADZONE:
		aim = stick.normalized()
		inp.aim_is_stick = true
		if player_index == 0:
			_p1_mouse_aim = false
	elif player_index == 0 and mouse_space != null and _update_mouse_mode(mouse_space):
		var to_mouse: Vector2 = mouse_space.get_global_mouse_position() - aim_origin
		if to_mouse.length() > 2.0:
			aim = to_mouse.normalized()
		inp.aim_is_stick = false
	elif inp.move.length() >= MOVE_AIM_THRESHOLD:
		aim = inp.move.normalized()
	_last_aim[player_index] = aim
	inp.aim = aim

	var held: int = 0
	var just: int = 0
	for i: int in BUTTON_BITS.size():
		var bit: int = BUTTON_BITS[i]
		var action: StringName = _a(player_index, BUTTON_NAMES[i])
		if Input.is_action_pressed(action):
			held |= bit
		if Input.is_action_just_pressed(action):
			just |= bit
	# Edge-detect from held state (deterministic from the held stream), plus engine
	# just-pressed to catch taps shorter than one tick.
	var pressed: int = (held & ~_prev_held[player_index]) | just
	_prev_held[player_index] = held
	inp.set_buttons(held, pressed)
	return inp


func _update_mouse_mode(mouse_space: CanvasItem) -> bool:
	var screen: Vector2 = mouse_space.get_viewport().get_mouse_position()
	if _last_mouse_screen != Vector2.INF and screen.distance_squared_to(_last_mouse_screen) > 1.0:
		_p1_mouse_aim = true
	_last_mouse_screen = screen
	return _p1_mouse_aim


func _a(player_index: int, base: String) -> StringName:
	return InputActions.name_for(player_index, base)
