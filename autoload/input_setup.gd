extends Node
## Registers every InputMap action in code at startup (nothing is set up in the editor).
##
## P1: keyboard + mouse, and also gamepad device 1 if a second pad is connected.
## P2: gamepad device 0, plus a keyboard fallback (arrows etc.) for solo testing.

const DEADZONE: float = 0.25


func _ready() -> void:
	register_actions()


static func register_actions() -> void:
	for p: int in InputActions.PLAYER_COUNT:
		for base: String in InputActions.BASE_ACTIONS:
			var action: StringName = InputActions.name_for(p, base)
			if InputMap.has_action(action):
				InputMap.action_erase_events(action)
			else:
				InputMap.add_action(action, DEADZONE)

	# --- P1 keyboard + mouse ---
	_key(0, "move_left", KEY_A)
	_key(0, "move_right", KEY_D)
	_key(0, "move_up", KEY_W)
	_key(0, "move_down", KEY_S)
	_key(0, "jump", KEY_SPACE)
	_key(0, "jump", KEY_W)
	_mouse(0, "shoot", MOUSE_BUTTON_LEFT)
	_mouse(0, "roll", MOUSE_BUTTON_RIGHT)
	_key(0, "grab", KEY_E)
	_key(0, "switch_weapon", KEY_Q)
	_key(0, "throw_weapon", KEY_F)
	_pad(0, InputActions.pad_device(0))

	# --- P2 gamepad 0 ---
	_pad(1, InputActions.pad_device(1))

	# --- P2 keyboard fallback (arrows move/aim) ---
	_key(1, "move_left", KEY_LEFT)
	_key(1, "move_right", KEY_RIGHT)
	_key(1, "move_up", KEY_UP)
	_key(1, "move_down", KEY_DOWN)
	_key(1, "jump", KEY_PERIOD)
	_key(1, "shoot", KEY_SLASH)
	_key(1, "roll", KEY_COMMA)
	_key(1, "grab", KEY_M)
	_key(1, "switch_weapon", KEY_N)
	_key(1, "throw_weapon", KEY_B)


## Standard twin-stick layout. Left stick/D-pad move, right stick aim, A jump,
## RB (R1) shoot, LT (L2) grab, LB (L1) roll, Y switch weapon, RT (R2) throw weapon.
static func _pad(player: int, device: int) -> void:
	_axis(player, "move_left", device, JOY_AXIS_LEFT_X, -1.0)
	_axis(player, "move_right", device, JOY_AXIS_LEFT_X, 1.0)
	_axis(player, "move_up", device, JOY_AXIS_LEFT_Y, -1.0)
	_axis(player, "move_down", device, JOY_AXIS_LEFT_Y, 1.0)
	_button(player, "move_left", device, JOY_BUTTON_DPAD_LEFT)
	_button(player, "move_right", device, JOY_BUTTON_DPAD_RIGHT)
	_button(player, "move_up", device, JOY_BUTTON_DPAD_UP)
	_button(player, "move_down", device, JOY_BUTTON_DPAD_DOWN)
	_axis(player, "aim_left", device, JOY_AXIS_RIGHT_X, -1.0)
	_axis(player, "aim_right", device, JOY_AXIS_RIGHT_X, 1.0)
	_axis(player, "aim_up", device, JOY_AXIS_RIGHT_Y, -1.0)
	_axis(player, "aim_down", device, JOY_AXIS_RIGHT_Y, 1.0)
	_button(player, "jump", device, JOY_BUTTON_A)
	_button(player, "shoot", device, JOY_BUTTON_RIGHT_SHOULDER)
	_axis(player, "grab", device, JOY_AXIS_TRIGGER_LEFT, 1.0)
	_button(player, "switch_weapon", device, JOY_BUTTON_Y)
	_axis(player, "throw_weapon", device, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_button(player, "roll", device, JOY_BUTTON_LEFT_SHOULDER)


static func _key(player: int, base: String, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	ev.device = -1
	InputMap.action_add_event(InputActions.name_for(player, base), ev)


static func _mouse(player: int, base: String, button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.device = -1
	InputMap.action_add_event(InputActions.name_for(player, base), ev)


static func _button(player: int, base: String, device: int, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.device = device
	InputMap.action_add_event(InputActions.name_for(player, base), ev)


static func _axis(player: int, base: String, device: int, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	ev.device = device
	InputMap.action_add_event(InputActions.name_for(player, base), ev)
