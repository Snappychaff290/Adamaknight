class_name InputSampler
extends RefCounted
## Builds a PlayerInput for an input DEVICE each tick. This is the ONLY place gameplay
## input touches the Input singleton. Players are mapped to devices by GameWorld.

## Right-stick magnitude needed before the stick takes over aiming.
const STICK_AIM_DEADZONE: float = 0.4
## Without a stick/mouse aim, aim follows the move direction past this magnitude.
const MOVE_AIM_THRESHOLD: float = 0.5
## Raw left-stick values below this count as "not touching the stick".
const PAD_DEADZONE: float = 0.25
const BUTTON_BITS := [PlayerInput.JUMP, PlayerInput.SHOOT, PlayerInput.ROLL, PlayerInput.GRAB, PlayerInput.THROW,
	PlayerInput.EQUIP_FISTS, PlayerInput.EQUIP_GUN, PlayerInput.EQUIP_THROWABLE, PlayerInput.INTERACT]
const BUTTON_NAMES := ["jump", "shoot", "roll", "grab", "throw_weapon",
	"equip_fists", "equip_gun", "equip_throwable", "interact"]

## Per-device state.
var _prev_held: Array[int] = []
var _last_aim: Array[Vector2] = []
var _last_mouse_screen: Vector2 = Vector2.INF


func _init() -> void:
	for i: int in InputActions.DEVICE_COUNT:
		_prev_held.append(0)
		_last_aim.append(Vector2.RIGHT)


## Sets the aim a device starts with (e.g. facing toward the middle of the level).
func set_initial_aim(device: int, aim: Vector2) -> void:
	if device >= 0 and device < _last_aim.size():
		_last_aim[device] = aim


## `aim_origin` is the player's world position (for mouse aim); `mouse_space` is any
## CanvasItem in the gameplay canvas, used to convert the mouse into world space.
func sample(device: int, aim_origin: Vector2, mouse_space: CanvasItem) -> PlayerInput:
	var inp := PlayerInput.new()
	if device < 0 or device >= InputActions.DEVICE_COUNT:
		return inp
	var joypad: int = InputActions.joypad_index(device)
	if joypad >= 0:
		var pad := Vector2(Input.get_joy_axis(joypad, JOY_AXIS_LEFT_X), Input.get_joy_axis(joypad, JOY_AXIS_LEFT_Y))
		inp.pad_move = pad if pad.length() >= PAD_DEADZONE else Vector2.ZERO
	inp.move = Input.get_vector(_a(device, "move_left"), _a(device, "move_right"),
		_a(device, "move_up"), _a(device, "move_down"))

	var aim: Vector2 = _last_aim[device]
	inp.aim_is_stick = device != InputActions.KEYBOARD_MOUSE
	var stick: Vector2 = Input.get_vector(_a(device, "aim_left"), _a(device, "aim_right"),
		_a(device, "aim_up"), _a(device, "aim_down"))
	if stick.length() >= STICK_AIM_DEADZONE:
		aim = stick.normalized()
	elif device == InputActions.KEYBOARD_MOUSE and mouse_space != null:
		var to_mouse: Vector2 = mouse_space.get_global_mouse_position() - aim_origin
		if to_mouse.length() > 2.0:
			aim = to_mouse.normalized()
	elif inp.move.length() >= MOVE_AIM_THRESHOLD:
		aim = inp.move.normalized()
	_last_aim[device] = aim
	inp.aim = aim

	var held: int = 0
	var just: int = 0
	for i: int in BUTTON_BITS.size():
		var bit: int = BUTTON_BITS[i]
		var action: StringName = _a(device, BUTTON_NAMES[i])
		if Input.is_action_pressed(action):
			held |= bit
		if Input.is_action_just_pressed(action):
			just |= bit
	# Edge-detect from held state (deterministic from the held stream), plus engine
	# just-pressed to catch taps shorter than one tick.
	var pressed: int = (held & ~_prev_held[device]) | just
	_prev_held[device] = held
	inp.set_buttons(held, pressed)
	return inp


func _a(device: int, base: String) -> StringName:
	return InputActions.name_for(device, base)
