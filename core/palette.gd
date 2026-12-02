class_name Palette
extends RefCounted
## Player colors. Each player keeps the color of their setup slot even when some slots
## are off. The color is chosen per slot in match setup (COLOR_CHOICES); by default
## P1 orange, P2 blue, P3 green, P4 pink. It colors the armor (#00ffX0 pixels), the
## P-tag, HUD and effects.

## Colors a player can pick in match setup, with their names.
const COLOR_CHOICES := [
	Color(1.0, 0.55, 0.2), Color(0.3, 0.8, 1.0), Color(0.6, 1.0, 0.4), Color(1.0, 0.4, 0.8),
	Color(0.95, 0.25, 0.25), Color(1.0, 0.85, 0.25), Color(0.65, 0.45, 1.0), Color(0.25, 0.95, 0.85),
	Color(0.92, 0.92, 0.95), Color(0.45, 0.45, 0.5), Color(0.6, 0.4, 0.25), Color(0.2, 0.45, 0.95),
]
const COLOR_NAMES := ["ORANGE", "SKY", "LIME", "PINK", "RED", "GOLD", "VIOLET", "TEAL",
	"WHITE", "STEEL", "BRONZE", "COBALT"]
## Default COLOR_CHOICES index per slot.
const DEFAULT_SLOT_COLORS := [0, 1, 2, 3]
const NEUTRAL := Color(0.9, 0.9, 0.9)

## player_id -> setup slot (empty = identity).
static var _slot_of: Array[int] = []
## Chosen COLOR_CHOICES index per slot (set from GameSession).
static var _slot_choice: Array[int] = [0, 1, 2, 3]


static func set_slot_colors(choices: Array[int]) -> void:
	_slot_choice = choices.duplicate()


## Chosen helmet (folder name under Player.HELMET_DIR) per slot (set from GameSession).
static var _slot_helmet: PackedStringArray = []


static func set_slot_helmets(helmets: PackedStringArray) -> void:
	_slot_helmet = helmets.duplicate()


## Helmet a player wears ("" = the default helmet).
static func player_helmet(player_id: int) -> String:
	var slot: int = slot_of(player_id)
	if slot >= 0 and slot < _slot_helmet.size():
		return _slot_helmet[slot]
	return ""


static func set_player_slots(slots: Array[int]) -> void:
	_slot_of = slots.duplicate()


static func slot_of(player_id: int) -> int:
	if player_id >= 0 and player_id < _slot_of.size():
		return _slot_of[player_id]
	return player_id


static func player_color(player_id: int) -> Color:
	return slot_color(slot_of(player_id))


static func slot_color(slot: int) -> Color:
	if slot < 0 or slot >= _slot_choice.size():
		return NEUTRAL
	return COLOR_CHOICES[posmod(_slot_choice[slot], COLOR_CHOICES.size())]


## "P1".."P4" label for a player (by their setup slot).
static func player_label(player_id: int) -> String:
	return "P%d" % (slot_of(player_id) + 1)
