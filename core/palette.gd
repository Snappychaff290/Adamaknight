class_name Palette
extends RefCounted
## Shared placeholder colors.

const PLAYER_COLORS := [Color(1.0, 0.55, 0.2), Color(0.3, 0.8, 1.0), Color(0.6, 1.0, 0.4), Color(1.0, 0.4, 0.8)]
const NEUTRAL := Color(0.9, 0.9, 0.9)


static func player_color(player_id: int) -> Color:
	if player_id < 0 or player_id >= PLAYER_COLORS.size():
		return NEUTRAL
	return PLAYER_COLORS[player_id]
