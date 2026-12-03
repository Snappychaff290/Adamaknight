extends Node
## Autoload "GameSession": what the menus chose (player slots, level, match length),
## scene switching between the menu and a match, and the fullscreen toggle
## (F11 / Alt+Enter). Holds no simulation state.

const MENU_SCENE: String = "res://ui/main_menu.tscn"
const MATCH_SCENE: String = "res://levels/arena.tscn"
## Choices offered for "first to N kills" (0 = endless).
const KILL_GOALS := [3, 5, 10, 0]
const MAX_PLAYERS: int = 4

enum SlotKind { HUMAN, AI, OFF }
## KILLS: first to N kills. STOCK: N lives each, last one standing wins. REFLECT: no
## guns or items, turrets fire at everyone: reflect their shots into each other. GRENADES:
## grenades only (start with 3, only grenade pickups).
enum MatchMode { KILLS, STOCK, REFLECT, GRENADES }
const MODE_NAMES := ["KILLS", "STOCK", "REFLECT", "GRENADES"]
const STOCK_CHOICES := [3, 5, 1]
## Item spawn frequency: name and respawn-time multiplier (0 = no items).
const FREQUENCY_NAMES := ["OFF", "LOW", "NORMAL", "HIGH"]
const FREQUENCY_MULTS := [0.0, 1.8, 1.0, 0.5]

var level_index: int = 0
## Page the main menu opens on next time ("" = title, "levels" = level select).
var menu_start_page: String = ""
var kills_to_win: int = 5
var mode: int = MatchMode.KILLS
var stock_lives: int = 3
## Per pickup item (PickupManager item ids: guns, then throwables): may it spawn?
var item_enabled: Array[bool] = []
var item_frequency: int = 2
## The next match is the training room (single player vs turrets).
var training: bool = false
## Per player slot (P1..P4): who controls it, and which input device a human uses.
var slot_kinds: Array[int] = [SlotKind.HUMAN, SlotKind.HUMAN, SlotKind.OFF, SlotKind.OFF]
var slot_devices: Array[int] = [InputActions.KEYBOARD_MOUSE, InputActions.FIRST_PAD,
	InputActions.FIRST_PAD + 1, InputActions.FIRST_PAD + 2]
## Per slot: chosen armor/player color (index into Palette.COLOR_CHOICES).
var slot_colors: Array[int] = [0, 1, 2, 3]


## Per slot: chosen helmet (folder name in Player.HELMET_DIR; "" = default).
var slot_helmets: PackedStringArray = ["", "", "", ""]


## Next helmet for a slot (wraps around), applied to Palette right away.
func cycle_slot_helmet(slot: int, step: int = 1) -> void:
	var names: PackedStringArray = Player.helmet_names()
	if names.is_empty():
		return
	var at: int = maxi(names.find(helmet_for_slot(slot)), 0)
	slot_helmets[slot] = names[posmod(at + step, names.size())]
	Palette.set_slot_helmets(slot_helmets)


## The helmet a slot actually wears (resolves "" to the default / first available).
func helmet_for_slot(slot: int) -> String:
	var names: PackedStringArray = Player.helmet_names()
	if names.has(slot_helmets[slot]):
		return slot_helmets[slot]
	return names[0] if not names.is_empty() else ""


## Next color for a slot (wraps around), applied to Palette right away.
func cycle_slot_color(slot: int, step: int = 1) -> void:
	slot_colors[slot] = posmod(slot_colors[slot] + step, Palette.COLOR_CHOICES.size())
	Palette.set_slot_colors(slot_colors)


func _ready() -> void:
	for i: int in Weapons.COUNT + Throwables.COUNT:
		item_enabled.append(true)
	Palette.set_slot_colors(slot_colors)
	Palette.set_slot_helmets(slot_helmets)
	# No gamepad connected: default P2 to an AI opponent.
	if Input.get_connected_joypads().is_empty():
		slot_kinds[1] = SlotKind.AI


func current_level() -> LevelDef:
	return LevelLibrary.get_level(level_index)


## Slot indices (0..3) that take part in the match, in order.
func active_slots() -> Array[int]:
	var slots: Array[int] = []
	for i: int in MAX_PLAYERS:
		if slot_kinds[i] != SlotKind.OFF:
			slots.append(i)
	return slots


func start_match() -> void:
	training = false
	get_tree().paused = false
	get_tree().change_scene_to_file(MATCH_SCENE)


## Online match (called by Net once the host's settings are applied).
func start_online_match() -> void:
	training = false
	get_tree().paused = false
	get_tree().change_scene_to_file(MATCH_SCENE)


## Restart whatever is running (a match or the training room). Online: only the host
## can, and it restarts for everyone.
func restart() -> void:
	if Net.is_online():
		if Net.is_host:
			Net.restart_match()
		return
	if training:
		start_training()
	else:
		start_match()


## The training room: P1's device alone against turrets.
func start_training() -> void:
	training = true
	get_tree().paused = false
	get_tree().change_scene_to_file(MATCH_SCENE)


func go_to_menu() -> void:
	if Net.is_online():
		Net.leave()  # leaving an online match from a menu button
	training = false
	get_tree().paused = false
	Palette.set_player_slots([] as Array[int])
	# Online matches use each player's own look; restore this machine's choices.
	Palette.set_slot_colors(slot_colors)
	Palette.set_slot_helmets(slot_helmets)
	get_tree().change_scene_to_file(MENU_SCENE)


## Back to the menu, straight to the level select (keeps the player setup).
func go_to_level_select() -> void:
	if Net.is_online():
		Net.back_to_lobby()  # host: everyone back to the lobby to pick a new level
		return
	menu_start_page = "levels"
	go_to_menu()


func quit_game() -> void:
	get_tree().quit()


## F11 or Alt+Enter toggles fullscreen anywhere (menus and matches).
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_F11 or (key.physical_keycode == KEY_ENTER and key.alt_pressed):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 720))
		var screen: Rect2i = DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(screen.position + (screen.size - Vector2i(1280, 720)) / 2)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
