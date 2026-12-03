extends Control
## Main menu: title page, level select (with match options) and a controls page.
## Built in code. Navigate with mouse, keyboard (arrows / Enter / Esc) or gamepad
## (d-pad or stick / A / B).

const VIEW: Vector2 = Vector2(640, 360)
const CONTROLS_TEXT: String = """Pick each player's input in MATCH SETUP.

KEYBOARD + MOUSE
  Move: A / D   Jump: W / Space   Crouch / slide: S   Aim: mouse
  Shoot / punch / throw grenade: left click   Roll: right click   Grab: E   Throw gun: F
  Equip fists: 1   Equip gun: 2   Equip / switch grenades: 3   Interact / swap gun: E

KEYBOARD (ARROWS)
  Move / aim: arrow keys   Jump: .   Shoot: /   Roll: ,   Grab: M   Throw gun: B
  Equip fists: 8   Equip gun: 9   Equip / switch grenades: 0   Interact / swap gun: N

GAMEPAD
  Move: left stick   Aim: right stick   Jump: A   Crouch / slide: stick down
  Shoot / punch / throw grenade: R1   Roll: L1   Grab: L2   Throw gun: R2
  Equip fists: X   Equip gun: Y   Equip / switch grenades: B   Interact / swap gun: d-pad up/down

IN A MATCH
  Pause: Esc or Start   Toggle AI on P2: F1   Fullscreen: F11 / Alt+Enter

TIPS
  Roll to spin your back shield into shots. Jump in mid-air for a kick.
  Throw a gun: it explodes and knocks guns out of hands. Grenades blow up after 2.5 s; roll to throw them far."""

var _backdrop: LevelPreview
var _page_main: Control
var _page_levels: Control
var _page_controls: Control
## Item toggles + spawn frequency.
var _page_items: Control
var _page_online: OnlinePage
var _mode_button: Button
var _items_button: Button
var _item_buttons: Array[Button] = []
var _frequency_button: Button
var _items_back: Button
var _preview: LevelPreview
var _level_name: Label
var _level_description: Label
var _page_setup: Control
var _goal_button: Button
var _setup_continue: Button
var _setup_warning: Label
## Per slot: the type button (HUMAN / AI / OFF) and the input device button.
var _kind_buttons: Array[Button] = []
var _device_buttons: Array[Button] = []
var _color_buttons: Array[Button] = []
var _helmet_buttons: Array[Button] = []
var _slot_cards: Array[PanelContainer] = []
var _slot_titles: Array[Label] = []
var _previews: Array[KnightPreview] = []
var _first_main_button: Button
var _first_level_button: Button
var _controls_back: Button
var _level_buttons: Array[Button] = []

## Hub mode: this menu is an overlay in the hub level. There's no title page: a door opens
## one page (open()), and going "back to the main page" closes the overlay instead.
var hub_mode: bool = false
signal closed


func _ready() -> void:
	size = VIEW
	if hub_mode:
		var dim := ColorRect.new()
		dim.color = Color(0.03, 0.02, 0.05, 0.82)
		dim.size = VIEW
		add_child(dim)
	_backdrop = LevelPreview.new()
	_backdrop.size = VIEW
	_backdrop.show_markers = false
	_backdrop.solid_color = Color(0.2, 0.18, 0.27)
	_backdrop.back_color = Color(0.06, 0.05, 0.09)
	_backdrop.set_level(GameSession.current_level())
	_backdrop.visible = not hub_mode
	add_child(_backdrop)

	_page_main = _build_main_page()
	_page_setup = _build_setup_page()
	_page_levels = _build_level_page()
	_page_controls = _build_controls_page()
	_page_items = _build_items_page()
	_page_online = OnlinePage.new()
	_page_online.back_requested.connect(func() -> void: _show_page(_page_main))
	add_child(_page_online)
	if hub_mode:
		_hide_all()
		visible = false
		return
	if GameSession.menu_start_page == "levels":
		_show_page(_page_levels)
	elif GameSession.menu_start_page == "online":
		_show_page(_page_online)
	else:
		_show_page(_page_main)
	GameSession.menu_start_page = ""


# ------------------------------------------------------------------ pages

func _build_main_page() -> Control:
	var page := Control.new()
	page.size = VIEW
	add_child(page)

	var title := MenuStyle.label("ADAMANTIUM", 40, MenuStyle.ACCENT)
	title.position = Vector2(0, 60)
	title.size = Vector2(VIEW.x, 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)
	var tagline := MenuStyle.label("shoot  -  roll  -  reflect", 8, MenuStyle.DIM)
	tagline.position = Vector2(0, 112)
	tagline.size = Vector2(VIEW.x, 12)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(tagline)

	var box := VBoxContainer.new()
	box.position = Vector2(VIEW.x * 0.5 - 75.0, 170)
	box.add_theme_constant_override("separation", 6)
	page.add_child(box)
	_first_main_button = MenuStyle.button("PLAY")
	_first_main_button.pressed.connect(func() -> void: _show_page(_page_setup))
	box.add_child(_first_main_button)
	var online := MenuStyle.button("ONLINE")
	online.pressed.connect(func() -> void: _show_page(_page_online))
	box.add_child(online)
	var training := MenuStyle.button("TRAINING")
	training.pressed.connect(GameSession.start_training)
	box.add_child(training)
	var controls := MenuStyle.button("CONTROLS")
	controls.pressed.connect(func() -> void: _show_page(_page_controls))
	box.add_child(controls)
	var quit := MenuStyle.button("QUIT")
	quit.pressed.connect(GameSession.quit_game)
	box.add_child(quit)
	return page


func _build_level_page() -> Control:
	var page := Control.new()
	page.size = VIEW
	add_child(page)

	var heading := MenuStyle.label("SELECT LEVEL", 16, MenuStyle.ACCENT)
	heading.position = Vector2(40, 24)
	page.add_child(heading)

	# Left column: one button per level, then back.
	var column := VBoxContainer.new()
	column.position = Vector2(40, 64)
	column.add_theme_constant_override("separation", 5)
	page.add_child(column)

	column.add_child(MenuStyle.label("LEVEL  (press to start)", 8, MenuStyle.DIM))
	var levels: Array[LevelDef] = LevelLibrary.all()
	for i: int in levels.size():
		var b: Button = MenuStyle.button(levels[i].display_name, 170.0)
		b.focus_entered.connect(_preview_level.bind(i))
		b.pressed.connect(_start_level.bind(i))
		column.add_child(b)
		_level_buttons.append(b)
	_first_level_button = _level_buttons[clampi(GameSession.level_index, 0, _level_buttons.size() - 1)]

	column.add_child(MenuStyle.label("", 4))
	var back := MenuStyle.button("BACK", 170.0)
	back.pressed.connect(func() -> void: _show_page(_page_setup))
	column.add_child(back)

	# Right side: preview of the highlighted level.
	_preview = LevelPreview.new()
	_preview.position = Vector2(250, 64)
	_preview.size = Vector2(352, 198)
	page.add_child(_preview)
	_level_name = MenuStyle.label("", 16)
	_level_name.position = Vector2(250, 268)
	page.add_child(_level_name)
	_level_description = MenuStyle.label("", 8, MenuStyle.DIM)
	_level_description.position = Vector2(250, 292)
	_level_description.size = Vector2(352, 40)
	_level_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_level_description)
	_preview_level(GameSession.level_index)
	return page


## Smash-style match setup: four player slots, each HUMAN (with an input device), AI, or
## OFF; plus the kill goal.
func _build_setup_page() -> Control:
	var page := Control.new()
	page.size = VIEW
	add_child(page)

	var heading := MenuStyle.label("MATCH SETUP", 16, MenuStyle.ACCENT)
	heading.position = Vector2(40, 24)
	page.add_child(heading)

	var cards := HBoxContainer.new()
	cards.position = Vector2(40, 48)
	cards.add_theme_constant_override("separation", 8)
	page.add_child(cards)
	for slot: int in GameSession.MAX_PLAYERS:
		var card := PanelContainer.new()
		cards.add_child(card)
		_slot_cards.append(card)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		card.add_child(box)
		var title := MenuStyle.label("P%d" % (slot + 1), 16, Palette.slot_color(slot))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(title)
		_slot_titles.append(title)
		var preview := KnightPreview.new()
		box.add_child(preview)
		_previews.append(preview)
		var kind := MenuStyle.button("", 124.0)
		kind.pressed.connect(_cycle_kind.bind(slot))
		box.add_child(kind)
		_kind_buttons.append(kind)
		box.add_child(MenuStyle.label("INPUT", 8, MenuStyle.DIM))
		var device := MenuStyle.button("", 124.0)
		device.pressed.connect(_cycle_device.bind(slot))
		box.add_child(device)
		_device_buttons.append(device)
		var color_button := MenuStyle.button("", 124.0)
		color_button.pressed.connect(_cycle_color.bind(slot))
		box.add_child(color_button)
		_color_buttons.append(color_button)
		var helmet_button := MenuStyle.button("", 124.0)
		helmet_button.pressed.connect(_cycle_helmet.bind(slot))
		box.add_child(helmet_button)
		_helmet_buttons.append(helmet_button)

	# Match rules (left) and navigation (right).
	var column := VBoxContainer.new()
	column.position = Vector2(40, 264)
	column.add_theme_constant_override("separation", 4)
	page.add_child(column)
	_mode_button = MenuStyle.button("", 170.0)
	_mode_button.pressed.connect(_cycle_mode)
	column.add_child(_mode_button)
	_goal_button = MenuStyle.button("", 170.0)
	_goal_button.pressed.connect(_cycle_goal)
	column.add_child(_goal_button)
	_items_button = MenuStyle.button("ITEMS...", 170.0)
	_items_button.pressed.connect(func() -> void: _show_page(_page_items))
	column.add_child(_items_button)
	var nav := VBoxContainer.new()
	nav.position = Vector2(220, 264)
	nav.add_theme_constant_override("separation", 4)
	page.add_child(nav)
	_setup_continue = MenuStyle.button("CHOOSE LEVEL", 150.0)
	_setup_continue.pressed.connect(func() -> void: _show_page(_page_levels))
	nav.add_child(_setup_continue)
	var join_online := MenuStyle.button("JOIN ONLINE BY ID", 150.0)
	join_online.pressed.connect(func() -> void: _show_page(_page_online))
	nav.add_child(join_online)
	var back := MenuStyle.button("BACK", 150.0)
	back.pressed.connect(func() -> void: _show_page(_page_main))
	nav.add_child(back)

	_setup_warning = MenuStyle.label("", 8, MenuStyle.ACCENT)
	_setup_warning.position = Vector2(384, 264)
	_setup_warning.size = Vector2(216, 64)
	_setup_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_setup_warning)
	var help := MenuStyle.label("Type: HUMAN / AI / OFF. Input: device. COLOR / HELM: look. Two keyboards: KEYBOARD + MOUSE and KEYBOARD (ARROWS).", 8, MenuStyle.DIM)
	help.position = Vector2(40, 336)
	help.size = Vector2(560, 20)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(help)
	_refresh_setup()
	return page


## Which items can spawn, and how often.
func _build_items_page() -> Control:
	var page := Control.new()
	page.size = VIEW
	add_child(page)
	var heading := MenuStyle.label("ITEMS", 16, MenuStyle.ACCENT)
	heading.position = Vector2(40, 24)
	page.add_child(heading)
	var column := VBoxContainer.new()
	column.position = Vector2(40, 64)
	column.add_theme_constant_override("separation", 4)
	page.add_child(column)
	_frequency_button = MenuStyle.button("", 200.0)
	_frequency_button.pressed.connect(_cycle_frequency)
	column.add_child(_frequency_button)
	column.add_child(MenuStyle.label("Press an item to turn it on / off.", 8, MenuStyle.DIM))
	for item: int in GameSession.item_enabled.size():
		var b := MenuStyle.button("", 200.0)
		b.pressed.connect(_toggle_item.bind(item))
		column.add_child(b)
		_item_buttons.append(b)
	column.add_child(MenuStyle.label("", 4))
	_items_back = MenuStyle.button("BACK", 200.0)
	_items_back.pressed.connect(func() -> void: _show_page(_page_setup))
	column.add_child(_items_back)
	_refresh_items()
	return page


func _refresh_items() -> void:
	_frequency_button.text = "SPAWN RATE:  %s" % GameSession.FREQUENCY_NAMES[GameSession.item_frequency]
	for item: int in _item_buttons.size():
		var on: bool = GameSession.item_enabled[item]
		var kind: String = "GRENADE" if PickupManager.is_throwable(item) else "GUN"
		_item_buttons[item].text = "%s %s:  %s" % [PickupManager.item_name(item), kind, "ON" if on else "OFF"]
		_item_buttons[item].add_theme_color_override("font_color", PickupManager.item_color(item) if on else MenuStyle.DIM)


func _toggle_item(item: int) -> void:
	GameSession.item_enabled[item] = not GameSession.item_enabled[item]
	_refresh_items()


func _cycle_frequency() -> void:
	GameSession.item_frequency = (GameSession.item_frequency + 1) % GameSession.FREQUENCY_NAMES.size()
	_refresh_items()


func _cycle_mode() -> void:
	GameSession.mode = (GameSession.mode + 1) % GameSession.MODE_NAMES.size()
	_refresh_setup()


func _build_controls_page() -> Control:
	var page := Control.new()
	page.size = VIEW
	add_child(page)

	var heading := MenuStyle.label("CONTROLS", 16, MenuStyle.ACCENT)
	heading.position = Vector2(40, 24)
	page.add_child(heading)
	var text := MenuStyle.label(CONTROLS_TEXT, 8)
	text.position = Vector2(40, 56)
	text.size = Vector2(560, 250)
	page.add_child(text)
	_controls_back = MenuStyle.button("BACK")
	_controls_back.position = Vector2(40, 322)
	_controls_back.pressed.connect(func() -> void: _show_page(_page_main))
	page.add_child(_controls_back)
	return page


# ------------------------------------------------------------------ behaviour

## Hub mode: show one page ("setup", "levels", "online", "controls", "items").
func open(page_name: String) -> void:
	var pages: Dictionary = {"setup": _page_setup, "levels": _page_levels, "online": _page_online,
		"controls": _page_controls, "items": _page_items}
	visible = true
	_show_page(pages.get(page_name, _page_setup))


func _hide_all() -> void:
	for page: Control in [_page_main, _page_setup, _page_levels, _page_controls, _page_items, _page_online]:
		page.visible = false


func _show_page(page: Control) -> void:
	if hub_mode and page == _page_main:
		# No title page in the hub: "back to main" = close the overlay, back to running around.
		_hide_all()
		visible = false
		closed.emit()
		return
	_page_main.visible = page == _page_main
	_page_setup.visible = page == _page_setup
	_page_levels.visible = page == _page_levels
	_page_controls.visible = page == _page_controls
	_page_items.visible = page == _page_items
	_page_online.visible = page == _page_online
	if page == _page_main:
		_first_main_button.grab_focus()
	elif page == _page_setup:
		_refresh_setup()
		_kind_buttons[0].grab_focus()
	elif page == _page_levels:
		_first_level_button.grab_focus()
	elif page == _page_items:
		_refresh_items()
		_frequency_button.grab_focus()
	elif page == _page_online:
		_page_online.focus_first()
	else:
		_controls_back.grab_focus()


## Esc / B goes back one page.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") and _page_online.visible:
		if Net.state == Net.State.OFFLINE or hub_mode:
			# (In the hub, backing out keeps you in the lobby: you just return to the hall.)
			_show_page(_page_main)
			get_viewport().set_input_as_handled()
		return  # standalone menu in a lobby: use LEAVE LOBBY (B shouldn't drop you out)
	if event.is_action_pressed("ui_cancel") and not _page_main.visible:
		_show_page(_page_setup if (_page_levels.visible or _page_items.visible) else _page_main)
		get_viewport().set_input_as_handled()


func _preview_level(index: int) -> void:
	var level: LevelDef = LevelLibrary.get_level(index)
	_preview.set_level(level)
	_backdrop.set_level(level)
	_level_name.text = level.display_name
	_level_description.text = level.description
	_first_level_button = _level_buttons[index]


func _start_level(index: int) -> void:
	GameSession.level_index = index
	GameSession.start_match()


func _cycle_kind(slot: int) -> void:
	GameSession.slot_kinds[slot] = (GameSession.slot_kinds[slot] + 1) % 3
	_refresh_setup()


func _cycle_device(slot: int) -> void:
	if GameSession.slot_kinds[slot] != GameSession.SlotKind.HUMAN:
		return
	GameSession.slot_devices[slot] = (GameSession.slot_devices[slot] + 1) % InputActions.DEVICE_COUNT
	_refresh_setup()


func _cycle_color(slot: int) -> void:
	GameSession.cycle_slot_color(slot)
	_refresh_setup()


func _cycle_helmet(slot: int) -> void:
	GameSession.cycle_slot_helmet(slot)
	_refresh_setup()


func _cycle_goal() -> void:
	if GameSession.mode == GameSession.MatchMode.STOCK:
		var lives: Array = GameSession.STOCK_CHOICES
		GameSession.stock_lives = lives[(lives.find(GameSession.stock_lives) + 1) % lives.size()]
		_refresh_setup()
		return
	var goals: Array = GameSession.KILL_GOALS
	var at: int = goals.find(GameSession.kills_to_win)
	GameSession.kills_to_win = goals[(at + 1) % goals.size()]
	_refresh_setup()


func _refresh_setup() -> void:
	var kind_names := ["HUMAN", "AI", "OFF"]
	var warnings: PackedStringArray = []
	var used: Dictionary = {}
	var color_owner: Dictionary = {}
	for slot: int in GameSession.MAX_PLAYERS:
		var kind: int = GameSession.slot_kinds[slot]
		_kind_buttons[slot].text = kind_names[kind]
		var col: Color = Palette.slot_color(slot)
		var choice: int = GameSession.slot_colors[slot]
		_slot_cards[slot].add_theme_stylebox_override("panel", MenuStyle._box(MenuStyle.PANEL, col))
		_slot_titles[slot].add_theme_color_override("font_color", col)
		_previews[slot].set_knight(col, GameSession.helmet_for_slot(slot), kind != GameSession.SlotKind.OFF)
		_color_buttons[slot].text = "COLOR: %s" % Palette.COLOR_NAMES[choice]
		var helmet: String = GameSession.helmet_for_slot(slot)
		_helmet_buttons[slot].text = "HELM: %s" % (helmet.to_upper() if helmet != "" else "-")
		_helmet_buttons[slot].disabled = Player.helmet_names().size() < 2
		for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			_color_buttons[slot].add_theme_color_override(state, col)
		if kind != GameSession.SlotKind.OFF:
			if color_owner.has(choice):
				warnings.append("P%d and P%d are both %s." % [color_owner[choice] + 1, slot + 1, Palette.COLOR_NAMES[choice]])
			else:
				color_owner[choice] = slot
		var device: int = GameSession.slot_devices[slot]
		var human: bool = kind == GameSession.SlotKind.HUMAN
		_device_buttons[slot].disabled = not human
		if not human:
			_device_buttons[slot].text = "-"
			continue
		var device_text: String = InputActions.device_name(device)
		if not InputActions.device_connected(device):
			device_text += " ?"
			warnings.append("P%d: %s is not connected." % [slot + 1, InputActions.device_name(device)])
		_device_buttons[slot].text = device_text
		if used.has(device):
			warnings.append("P%d and P%d share %s." % [used[device] + 1, slot + 1, InputActions.device_name(device)])
		else:
			used[device] = slot
	var players: int = GameSession.active_slots().size()
	_setup_continue.disabled = players < 2
	if players < 2:
		warnings.append("Turn on at least 2 players.")
	_setup_warning.text = "\n".join(warnings)
	var goal: int = GameSession.kills_to_win
	_goal_button.text = "FIRST TO:  %s" % ("ENDLESS" if goal <= 0 else "%d KILLS" % goal)
	var mode: int = GameSession.mode
	_mode_button.text = "MODE:  %s" % GameSession.MODE_NAMES[mode]
	if mode == GameSession.MatchMode.STOCK:
		_goal_button.text = "LIVES:  %d" % GameSession.stock_lives
	_items_button.disabled = mode == GameSession.MatchMode.REFLECT
	_items_button.text = "ITEMS:  NONE (TURRETS)" if mode == GameSession.MatchMode.REFLECT else "ITEMS..."
