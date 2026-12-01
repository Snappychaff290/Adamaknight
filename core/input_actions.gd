class_name InputActions
extends RefCounted
## Names of per-player InputMap actions, e.g. "p1_jump", "p2_aim_left".

const PLAYER_COUNT: int = 2
const BASE_ACTIONS := [
	"move_left", "move_right", "move_up", "move_down",
	"aim_left", "aim_right", "aim_up", "aim_down",
	"jump", "shoot", "roll", "grab", "switch_weapon", "throw_weapon",
]


## Gamepad device for each player: P1 uses pad 1 (pad 0 is P2's), P2 uses pad 0.
static func pad_device(player_index: int) -> int:
	return 1 if player_index == 0 else 0


static func name_for(player_index: int, base: String) -> StringName:
	return StringName("p%d_%s" % [player_index + 1, base])
