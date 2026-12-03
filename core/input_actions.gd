class_name InputActions
extends RefCounted
## Input DEVICES and the names of their InputMap actions, e.g. "d0_jump", "d2_aim_left".
## Controls belong to a device; the match setup assigns a device to each human player.

## Keyboard + mouse (WASD, mouse aim).
const KEYBOARD_MOUSE: int = 0
## Second keyboard player (arrow keys), for two people on one keyboard.
const KEYBOARD_ARROWS: int = 1
## Gamepads: device FIRST_PAD + n is gamepad n (n = 0..PAD_COUNT-1).
const FIRST_PAD: int = 2
const PAD_COUNT: int = 4
const DEVICE_COUNT: int = FIRST_PAD + PAD_COUNT

const BASE_ACTIONS := [
	"move_left", "move_right", "move_up", "move_down",
	"aim_left", "aim_right", "aim_up", "aim_down",
	"jump", "shoot", "roll", "grab", "throw_weapon",
	"equip_fists", "equip_gun", "equip_throwable", "interact",
]


static func name_for(device: int, base: String) -> StringName:
	return StringName("d%d_%s" % [device, base])


static func is_pad(device: int) -> bool:
	return device >= FIRST_PAD and device < DEVICE_COUNT


## Godot joypad index for a pad device (-1 for keyboards).
static func joypad_index(device: int) -> int:
	return device - FIRST_PAD if is_pad(device) else -1


static func device_name(device: int) -> String:
	match device:
		KEYBOARD_MOUSE:
			return "KEYBOARD + MOUSE"
		KEYBOARD_ARROWS:
			return "KEYBOARD (ARROWS)"
	return "GAMEPAD %d" % (joypad_index(device) + 1)


static func device_connected(device: int) -> bool:
	if not is_pad(device):
		return true
	return Input.get_connected_joypads().has(joypad_index(device))
