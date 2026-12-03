extends Node
## Registers every InputMap action in code at startup (nothing is set up in the editor).
## Actions belong to input devices (see InputActions); players are assigned a device by the
## match setup.

const DEADZONE: float = 0.25


func _ready() -> void:
	register_actions()


static func register_actions() -> void:
	for device: int in InputActions.DEVICE_COUNT:
		for base: String in InputActions.BASE_ACTIONS:
			var action: StringName = InputActions.name_for(device, base)
			if InputMap.has_action(action):
				InputMap.action_erase_events(action)
			else:
				InputMap.add_action(action, DEADZONE)

	# --- Keyboard + mouse ---
	var km: int = InputActions.KEYBOARD_MOUSE
	_key(km, "move_left", KEY_A)
	_key(km, "move_right", KEY_D)
	_key(km, "move_up", KEY_W)
	_key(km, "move_down", KEY_S)
	_key(km, "jump", KEY_SPACE)
	_key(km, "jump", KEY_W)
	_mouse(km, "shoot", MOUSE_BUTTON_LEFT)
	_mouse(km, "roll", MOUSE_BUTTON_RIGHT)
	_key(km, "grab", KEY_E)
	_key(km, "interact", KEY_E)  # shares E with grab for now
	_key(km, "equip_fists", KEY_1)
	_key(km, "equip_gun", KEY_2)
	_key(km, "equip_throwable", KEY_3)
	_key(km, "throw_weapon", KEY_F)

	# --- Keyboard (arrows): arrows move/aim ---
	var ka: int = InputActions.KEYBOARD_ARROWS
	_key(ka, "move_left", KEY_LEFT)
	_key(ka, "move_right", KEY_RIGHT)
	_key(ka, "move_up", KEY_UP)
	_key(ka, "move_down", KEY_DOWN)
	_key(ka, "jump", KEY_PERIOD)
	_key(ka, "shoot", KEY_SLASH)
	_key(ka, "roll", KEY_COMMA)
	_key(ka, "grab", KEY_M)
	_key(ka, "interact", KEY_N)
	_key(ka, "equip_fists", KEY_8)
	_key(ka, "equip_gun", KEY_9)
	_key(ka, "equip_throwable", KEY_0)
	_key(ka, "throw_weapon", KEY_B)

	# --- Gamepads ---
	for n: int in InputActions.PAD_COUNT:
		_pad(InputActions.FIRST_PAD + n, n)

	_menu_pad_controls()


## Menus use Godot's built-in ui_* actions. Make sure any gamepad works there too:
## A confirms, B goes back, d-pad and left stick navigate.
static func _menu_pad_controls() -> void:
	_ui_button(&"ui_accept", JOY_BUTTON_A)
	_ui_button(&"ui_select", JOY_BUTTON_A)
	_ui_button(&"ui_cancel", JOY_BUTTON_B)
	_ui_button(&"ui_up", JOY_BUTTON_DPAD_UP)
	_ui_button(&"ui_down", JOY_BUTTON_DPAD_DOWN)
	_ui_button(&"ui_left", JOY_BUTTON_DPAD_LEFT)
	_ui_button(&"ui_right", JOY_BUTTON_DPAD_RIGHT)
	_ui_axis(&"ui_up", JOY_AXIS_LEFT_Y, -1.0)
	_ui_axis(&"ui_down", JOY_AXIS_LEFT_Y, 1.0)
	_ui_axis(&"ui_left", JOY_AXIS_LEFT_X, -1.0)
	_ui_axis(&"ui_right", JOY_AXIS_LEFT_X, 1.0)


## Adds a gamepad button (any pad) to a ui_* action unless it's already there.
static func _ui_button(action: StringName, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev: InputEvent in InputMap.action_get_events(action):
		var jb := ev as InputEventJoypadButton
		if jb != null and jb.button_index == button:
			return
	var new_ev := InputEventJoypadButton.new()
	new_ev.button_index = button
	new_ev.device = -1  # all devices
	InputMap.action_add_event(action, new_ev)


static func _ui_axis(action: StringName, axis: JoyAxis, value: float) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev: InputEvent in InputMap.action_get_events(action):
		var jm := ev as InputEventJoypadMotion
		if jm != null and jm.axis == axis and signf(jm.axis_value) == signf(value):
			return
	var new_ev := InputEventJoypadMotion.new()
	new_ev.axis = axis
	new_ev.axis_value = value
	new_ev.device = -1
	InputMap.action_add_event(action, new_ev)


## Standard twin-stick layout. Left stick/D-pad move, right stick aim, A jump,
## RB (R1) shoot / punch / throw grenade, LT (L2) grab, LB (L1) roll, RT (R2) throw gun,
## X equip fists, Y equip gun, B equip throwables.
static func _pad(device: int, joypad: int) -> void:
	_axis(device, "move_left", joypad, JOY_AXIS_LEFT_X, -1.0)
	_axis(device, "move_right", joypad, JOY_AXIS_LEFT_X, 1.0)
	_axis(device, "move_up", joypad, JOY_AXIS_LEFT_Y, -1.0)
	_axis(device, "move_down", joypad, JOY_AXIS_LEFT_Y, 1.0)
	_button(device, "move_left", joypad, JOY_BUTTON_DPAD_LEFT)
	_button(device, "move_right", joypad, JOY_BUTTON_DPAD_RIGHT)
	_axis(device, "aim_left", joypad, JOY_AXIS_RIGHT_X, -1.0)
	_axis(device, "aim_right", joypad, JOY_AXIS_RIGHT_X, 1.0)
	_axis(device, "aim_up", joypad, JOY_AXIS_RIGHT_Y, -1.0)
	_axis(device, "aim_down", joypad, JOY_AXIS_RIGHT_Y, 1.0)
	_button(device, "jump", joypad, JOY_BUTTON_A)
	_button(device, "shoot", joypad, JOY_BUTTON_RIGHT_SHOULDER)
	_axis(device, "grab", joypad, JOY_AXIS_TRIGGER_LEFT, 1.0)
	# D-pad up / down = interact (doors, weapon swaps). The d-pad no longer moves up/down.
	_button(device, "interact", joypad, JOY_BUTTON_DPAD_UP)
	_button(device, "interact", joypad, JOY_BUTTON_DPAD_DOWN)
	_button(device, "equip_fists", joypad, JOY_BUTTON_X)
	_button(device, "equip_gun", joypad, JOY_BUTTON_Y)
	_button(device, "equip_throwable", joypad, JOY_BUTTON_B)
	_axis(device, "throw_weapon", joypad, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_button(device, "roll", joypad, JOY_BUTTON_LEFT_SHOULDER)


static func _key(device: int, base: String, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	ev.device = -1
	InputMap.action_add_event(InputActions.name_for(device, base), ev)


static func _mouse(device: int, base: String, button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.device = -1
	InputMap.action_add_event(InputActions.name_for(device, base), ev)


static func _button(device: int, base: String, joypad: int, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.device = joypad
	InputMap.action_add_event(InputActions.name_for(device, base), ev)


static func _axis(device: int, base: String, joypad: int, axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	ev.device = joypad
	InputMap.action_add_event(InputActions.name_for(device, base), ev)
