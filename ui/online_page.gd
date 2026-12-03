class_name OnlinePage
extends Control
## Main-menu ONLINE page: host a lobby (Steam, or LAN/IP), join one by its id, see who's
## in (live knight previews), customize your knight (color + helmet, shared with
## everyone), ready up, and (host) pick the rules and level and start once everyone is
## ready. Your look is P1's in MATCH SETUP (changing it here changes that too); you play
## with P1's input device.

signal back_requested

const VIEW: Vector2 = Vector2(640, 360)

var _status: Label
var _join_box: Control
var _code_edit: LineEdit
var _host_steam: Button
var _lobby_box: Control
var _lobby_id: Label
var _players: HBoxContainer
var _color: Button
var _helmet: Button
var _ready_button: Button
var _mode: Button
var _goal: Button
var _level: Button
var _start: Button
var _add_ai: Button
var _remove_ai: Button
var _leave: Button
var _back: Button


func _ready() -> void:
	size = VIEW
	var heading := MenuStyle.label("ONLINE", 16, MenuStyle.ACCENT)
	heading.position = Vector2(40, 24)
	add_child(heading)
	_status = MenuStyle.label("", 8, MenuStyle.DIM)
	_status.position = Vector2(40, 46)
	_status.size = Vector2(560, 20)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)

	# --- Not in a lobby: host or join.
	_join_box = VBoxContainer.new()
	_join_box.position = Vector2(40, 72)
	_join_box.add_theme_constant_override("separation", 5)
	add_child(_join_box)
	_host_steam = MenuStyle.button("HOST STEAM LOBBY", 220.0)
	_host_steam.pressed.connect(func() -> void: Net.host_lobby(Net.Backend.STEAM))
	_join_box.add_child(_host_steam)
	var host_lan := MenuStyle.button("HOST LAN / IP", 220.0)
	host_lan.pressed.connect(func() -> void: Net.host_lobby(Net.Backend.LAN))
	_join_box.add_child(host_lan)
	_join_box.add_child(MenuStyle.label("", 4))
	_join_box.add_child(MenuStyle.label("JOIN: Steam lobby id, or an IP (127.0.0.1 = this PC)", 8, MenuStyle.DIM))
	_code_edit = LineEdit.new()
	_code_edit.custom_minimum_size = Vector2(220, 18)
	_code_edit.add_theme_font_size_override("font_size", 8)
	_code_edit.placeholder_text = "paste lobby id here (Ctrl+V)"
	_code_edit.text_submitted.connect(func(_t: String) -> void: _join())
	_join_box.add_child(_code_edit)
	var join := MenuStyle.button("JOIN", 220.0)
	join.pressed.connect(_join)
	_join_box.add_child(join)
	_join_box.add_child(MenuStyle.label("", 4))
	_back = MenuStyle.button("BACK", 220.0)
	_back.pressed.connect(func() -> void:
		Net.leave()
		back_requested.emit())
	_join_box.add_child(_back)

	# --- In a lobby.
	_lobby_box = Control.new()
	_lobby_box.size = VIEW
	_lobby_box.visible = false
	add_child(_lobby_box)
	var id_row := HBoxContainer.new()
	id_row.position = Vector2(40, 72)
	id_row.add_theme_constant_override("separation", 6)
	_lobby_box.add_child(id_row)
	_lobby_id = MenuStyle.label("", 8)
	_lobby_id.custom_minimum_size = Vector2(250, 18)
	id_row.add_child(_lobby_id)
	var copy := MenuStyle.button("COPY ID", 80.0)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(Net.lobby_code)
		_status.text = "Lobby id copied. Send it to your friends!")
	id_row.add_child(copy)

	_players = HBoxContainer.new()
	_players.position = Vector2(40, 94)
	_players.add_theme_constant_override("separation", 4)
	_lobby_box.add_child(_players)

	# Your knight + ready.
	var mine := VBoxContainer.new()
	mine.position = Vector2(40, 214)
	mine.add_theme_constant_override("separation", 4)
	_lobby_box.add_child(mine)
	mine.add_child(MenuStyle.label("YOUR KNIGHT", 8, MenuStyle.DIM))
	_color = MenuStyle.button("", 220.0)
	_color.pressed.connect(func() -> void:
		GameSession.cycle_slot_color(0)
		Net.update_look()
		_refresh())
	mine.add_child(_color)
	_helmet = MenuStyle.button("", 220.0)
	_helmet.pressed.connect(func() -> void:
		GameSession.cycle_slot_helmet(0)
		Net.update_look()
		_refresh())
	mine.add_child(_helmet)
	_ready_button = MenuStyle.button("", 220.0)
	_ready_button.pressed.connect(func() -> void: Net.set_ready(not Net.is_ready(Net.my_index())))
	mine.add_child(_ready_button)

	var rules := VBoxContainer.new()
	rules.position = Vector2(330, 98)
	rules.add_theme_constant_override("separation", 4)
	_lobby_box.add_child(rules)
	_mode = MenuStyle.button("", 230.0)
	_mode.pressed.connect(func() -> void:
		GameSession.mode = (GameSession.mode + 1) % GameSession.MODE_NAMES.size()
		_refresh())
	rules.add_child(_mode)
	_goal = MenuStyle.button("", 230.0)
	_goal.pressed.connect(_cycle_goal)
	rules.add_child(_goal)
	_level = MenuStyle.button("", 230.0)
	_level.pressed.connect(func() -> void:
		GameSession.level_index = (GameSession.level_index + 1) % LevelLibrary.count()
		_refresh())
	rules.add_child(_level)
	var ai_row := HBoxContainer.new()
	ai_row.add_theme_constant_override("separation", 4)
	rules.add_child(ai_row)
	_add_ai = MenuStyle.button("+ ADD AI", 113.0)
	_add_ai.pressed.connect(func() -> void: Net.add_ai())
	ai_row.add_child(_add_ai)
	_remove_ai = MenuStyle.button("- REMOVE AI", 113.0)
	_remove_ai.pressed.connect(func() -> void: Net.remove_ai())
	ai_row.add_child(_remove_ai)
	_start = MenuStyle.button("START MATCH", 230.0)
	_start.pressed.connect(func() -> void:
		if Net.countdown_left() >= 0.0:
			Net.cancel_countdown()
		else:
			Net.start_countdown()
		_refresh())
	rules.add_child(_start)
	_leave = MenuStyle.button("LEAVE LOBBY", 230.0)
	_leave.pressed.connect(func() -> void:
		Net.leave()
		_refresh())
	rules.add_child(_leave)
	# Close this screen but stay in the lobby: run around the hub together until the host
	# launches (or customize in the wardrobe).
	var to_hub := MenuStyle.button("BACK TO HUB (STAY IN LOBBY)", 230.0)
	to_hub.pressed.connect(func() -> void: back_requested.emit())
	rules.add_child(to_hub)

	var note := MenuStyle.label("You play with P1's color, helmet and input from MATCH SETUP.", 8, MenuStyle.DIM)
	note.position = Vector2(40, 334)
	add_child(note)

	Net.status_changed.connect(func(text: String) -> void:
		_status.text = text
		_refresh())
	Net.roster_changed.connect(_refresh)
	Net.lobby_ready.connect(func(_code: String) -> void: _refresh())
	if Net.last_error != "":
		_status.text = Net.last_error
		Net.last_error = ""
	elif not SteamTransport.available():
		_status.text = "Steam: %s LAN / IP still works." % SteamTransport.ensure_steam()
	_refresh()


func _process(_delta: float) -> void:
	if visible and _lobby_box != null and _lobby_box.visible and Net.is_host:
		var left: float = Net.countdown_left()
		if left >= 0.0:
			_start.text = "CANCEL LAUNCH  (%d)" % ceili(left)  # live countdown on the button


func focus_first() -> void:
	_refresh()
	if _lobby_box.visible:
		_ready_button.grab_focus()
	else:
		_host_steam.grab_focus()


## One lobby player: name, a live knight preview in their color + helmet, ready tag.
func _player_card(index: int, r: Dictionary) -> Control:
	var col: Color = Palette.COLOR_CHOICES[posmod(int(r["color"]), Palette.COLOR_CHOICES.size())]
	var is_in: bool = Net.is_ready(index)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuStyle._box(MenuStyle.PANEL, col if is_in else Color(0.3, 0.28, 0.4)))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	card.add_child(box)
	var tag_text: String = " (host)" if index == 0 else ""
	if bool(r.get("ai", false)):
		tag_text = " AI"
	var name_label := MenuStyle.label("P%d%s" % [index + 1, tag_text], 8, col)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_label)
	var who := MenuStyle.label(str(r["name"]).left(10), 8, MenuStyle.TEXT)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.custom_minimum_size = Vector2(60, 0)
	box.add_child(who)
	var preview := KnightPreview.new()
	preview.custom_minimum_size = Vector2(60, Player.BODY_SIZE.y * 2.0 + 4.0)
	preview.set_knight(col, str(r["helmet"]), true)
	box.add_child(preview)
	var tag := MenuStyle.label("READY" if is_in else "NOT READY", 8, Color(0.5, 1.0, 0.5) if is_in else MenuStyle.DIM)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tag)
	return card


func _join() -> void:
	var code: String = _code_edit.text.strip_edges()
	if code == "":
		_status.text = "Type or paste a lobby id first."
		return
	Net.join_lobby(code)


func _cycle_goal() -> void:
	if GameSession.mode == GameSession.MatchMode.STOCK:
		var lives: Array = GameSession.STOCK_CHOICES
		GameSession.stock_lives = lives[(lives.find(GameSession.stock_lives) + 1) % lives.size()]
	else:
		var goals: Array = GameSession.KILL_GOALS
		GameSession.kills_to_win = goals[(goals.find(GameSession.kills_to_win) + 1) % goals.size()]
	_refresh()


func _refresh() -> void:
	if _lobby_box == null:
		return
	var in_lobby: bool = Net.state == Net.State.LOBBY
	_lobby_box.visible = in_lobby
	_join_box.visible = not in_lobby
	if not in_lobby:
		return
	_lobby_id.text = "LOBBY ID:  %s" % Net.lobby_code if Net.is_host else "CONNECTED TO THE HOST'S LOBBY"
	for child: Node in _players.get_children():
		child.queue_free()
	for i: int in Net.roster.size():
		_players.add_child(_player_card(i, Net.roster[i]))
	# Your knight.
	var choice: int = GameSession.slot_colors[0]
	var my_color: Color = Palette.COLOR_CHOICES[choice]
	_color.text = "COLOR:  %s" % Palette.COLOR_NAMES[choice]
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_color.add_theme_color_override(state, my_color)
	var helmet: String = GameSession.helmet_for_slot(0)
	_helmet.text = "HELM:  %s" % (helmet.to_upper() if helmet != "" else "-")
	_helmet.disabled = Player.helmet_names().size() < 2
	var me_ready: bool = Net.is_ready(Net.my_index())
	_ready_button.text = "READY!  (press to cancel)" if me_ready else "READY UP  (skips the wait)"
	var ready_col: Color = Color(0.5, 1.0, 0.5) if me_ready else MenuStyle.TEXT
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_ready_button.add_theme_color_override(state, ready_col)
	var host: bool = Net.is_host
	for b: Button in [_mode, _goal, _level, _start, _add_ai, _remove_ai]:
		b.visible = host
	_add_ai.disabled = Net.roster.size() >= GameSession.MAX_PLAYERS
	_remove_ai.disabled = Net.ai_count() == 0
	if host:
		_mode.text = "MODE:  %s" % GameSession.MODE_NAMES[GameSession.mode]
		if GameSession.mode == GameSession.MatchMode.STOCK:
			_goal.text = "LIVES:  %d" % GameSession.stock_lives
		else:
			var goal: int = GameSession.kills_to_win
			_goal.text = "FIRST TO:  %s" % ("ENDLESS" if goal <= 0 else "%d KILLS" % goal)
		_level.text = "LEVEL:  %s" % LevelLibrary.get_level(GameSession.level_index).display_name
		_start.disabled = not Net.can_start()
		var left: float = Net.countdown_left()
		if Net.roster.size() < 2:
			_start.text = "WAITING FOR PLAYERS..."
		elif left >= 0.0:
			_start.text = "CANCEL LAUNCH  (%d)" % ceili(left)
		else:
			_start.text = "START  (%ds COUNTDOWN)" % Net.LAUNCH_SECONDS
