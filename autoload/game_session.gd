extends Node
## Autoload "GameSession": what the menus chose (player slots, level, match length),
## scene switching between the hub (the "menu") and a match, the player's saved PROFILE
## (their own knight's look, tied to their Steam account), saved OPTIONS, and the
## fullscreen toggle (F11 / Alt+Enter). Holds no simulation state.

## The hub level is the main menu: you run your knight into doors.
const MENU_SCENE: String = "res://levels/hub.tscn"
## Saved profile per account (Steam id, or "local" without Steam) and options.
const PROFILE_DIR: String = "user://profiles"
const SETTINGS_PATH: String = "user://settings.cfg"
const VOLUME_STEPS: int = 4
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

## The local PARTY: players on this PC who've joined the hub (slots 0..party_count-1, all
## HUMAN with their own device). P1 is always in it; guests join by pressing Start on a
## free controller in the hub. Couch matches start with the party; online lobbies take
## the whole party along.
var party_count: int = 1


## Adds a guest to the party on `device`. Returns their slot, or -1 when full.
func join_party(device: int) -> int:
	if party_count >= MAX_PLAYERS:
		return -1
	var slot: int = party_count
	party_count += 1
	slot_kinds[slot] = SlotKind.HUMAN
	slot_devices[slot] = device
	return slot


## Sends all guests home (P1 stays).
func drop_guests() -> void:
	for i: int in range(1, party_count):
		slot_kinds[i] = SlotKind.OFF
	party_count = 1


## True if `device` already drives someone in the party.
func party_has_device(device: int) -> bool:
	for i: int in party_count:
		if slot_devices[i] == device:
			return true
	return false


## Couch PvP setup starts from the party: its members are HUMAN on their devices, other
## slots that claimed to be HUMAN turn OFF (AI slots stay).
func prefill_couch_setup() -> void:
	for i: int in MAX_PLAYERS:
		if i < party_count:
			slot_kinds[i] = SlotKind.HUMAN
		elif slot_kinds[i] == SlotKind.HUMAN:
			slot_kinds[i] = SlotKind.OFF
	# Alone? Fill in an AI opponent so START works straight away.
	if active_slots().size() < 2 and party_count < MAX_PLAYERS:
		slot_kinds[party_count] = SlotKind.AI


## Profile: whose knight P1 is. `profile_id` is the Steam id (or "local").
var profile_id: String = "local"
var profile_name: String = "Knight"
## Options (saved): fullscreen, controller rumble, sound volume (0..VOLUME_STEPS).
var opt_fullscreen: bool = true
var opt_rumble: bool = true
var opt_volume: int = VOLUME_STEPS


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
	if slot == 0:
		save_profile()  # P1's look is the player's own knight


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
	if slot == 0:
		save_profile()


func _ready() -> void:
	for i: int in Weapons.COUNT + Throwables.COUNT:
		item_enabled.append(true)
	load_settings()
	load_profile()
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


# ------------------------------------------------------------------ profile

## Loads this account's knight (color + helmet) into P1. The account is the Steam user
## when Steam is running (so it follows them), else a local profile.
func load_profile() -> void:
	if SteamTransport.available():
		var steam: Object = Engine.get_singleton("Steam")
		profile_id = str(steam.call("getSteamID"))
		profile_name = str(steam.call("getPersonaName"))
	else:
		profile_id = "local"
		profile_name = "Knight"
	var cfg := ConfigFile.new()
	if cfg.load(_profile_path()) == OK:
		slot_colors[0] = posmod(int(cfg.get_value("look", "color", slot_colors[0])), Palette.COLOR_CHOICES.size())
		slot_helmets[0] = str(cfg.get_value("look", "helmet", slot_helmets[0]))
	Palette.set_slot_colors(slot_colors)
	Palette.set_slot_helmets(slot_helmets)


func save_profile() -> void:
	DirAccess.make_dir_recursive_absolute(PROFILE_DIR)
	var cfg := ConfigFile.new()
	cfg.set_value("look", "color", slot_colors[0])
	cfg.set_value("look", "helmet", helmet_for_slot(0))
	cfg.set_value("account", "name", profile_name)
	cfg.save(_profile_path())


func _profile_path() -> String:
	return PROFILE_DIR.path_join("%s.cfg" % profile_id.validate_filename())


# ------------------------------------------------------------------ options

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		opt_fullscreen = bool(cfg.get_value("display", "fullscreen", opt_fullscreen))
		opt_rumble = bool(cfg.get_value("input", "rumble", opt_rumble))
		opt_volume = clampi(int(cfg.get_value("audio", "volume", opt_volume)), 0, VOLUME_STEPS)
	apply_settings()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", opt_fullscreen)
	cfg.set_value("input", "rumble", opt_rumble)
	cfg.set_value("audio", "volume", opt_volume)
	cfg.save(SETTINGS_PATH)


func apply_settings() -> void:
	var is_full: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if is_full != opt_fullscreen:
		_set_fullscreen(opt_fullscreen)
	Rumble.strength = 1.0 if opt_rumble else 0.0
	var linear: float = float(opt_volume) / float(VOLUME_STEPS)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(0, opt_volume == 0)


func toggle_fullscreen() -> void:
	opt_fullscreen = DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN
	_set_fullscreen(opt_fullscreen)
	save_settings()


func _set_fullscreen(full: bool) -> void:
	if not full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 720))
		var screen: Rect2i = DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(screen.position + (screen.size - Vector2i(1280, 720)) / 2)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
