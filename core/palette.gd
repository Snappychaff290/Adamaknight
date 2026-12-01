class_name Palette
extends RefCounted
## Shared placeholder colors. Each player keeps the color of their setup slot
## (P1 orange, P2 blue, P3 green, P4 pink) even when some slots are off.

const PLAYER_COLORS := [Color(1.0, 0.55, 0.2), Color(0.3, 0.8, 1.0), Color(0.6, 1.0, 0.4), Color(1.0, 0.4, 0.8)]
const NEUTRAL := Color(0.9, 0.9, 0.9)

## player_id -> setup slot (empty = identity).
static var _slot_of: Array[int] = []


static func set_player_slots(slots: Array[int]) -> void:
	_slot_of = slots.duplicate()


static func slot_of(player_id: int) -> int:
	if player_id >= 0 and player_id < _slot_of.size():
		return _slot_of[player_id]
	return player_id


static func player_color(player_id: int) -> Color:
	return slot_color(slot_of(player_id))


static func slot_color(slot: int) -> Color:
	if slot < 0 or slot >= PLAYER_COLORS.size():
		return NEUTRAL
	return PLAYER_COLORS[slot]


## "P1".."P4" label for a player (by their setup slot).
static func player_label(player_id: int) -> String:
	return "P%d" % (slot_of(player_id) + 1)
