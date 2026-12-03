class_name PauseMenu
extends CanvasLayer
## Pause menu: Esc or the gamepad Start button toggles it. In a match: Resume / Restart /
## Options / Main Menu (back to the hub). In the hub: Resume / Options / Quit Game.
## Offline it pauses the whole scene tree (this node keeps running); online it can't pause,
## it's just a menu. OPTIONS: fullscreen, controller rumble, volume (saved, see
## GameSession) and the controls list.

const VIEW: Vector2 = Vector2(640, 360)

## Hub flavour (no restart; quit the game instead of going to the menu).
var hub: bool = false
## Off while something else (a hub door's menu, the wardrobe) owns the screen.
var enabled: bool = true

var _root: Control
var _main: VBoxContainer
var _options: VBoxContainer
var _controls: Control
var _resume: Button
var _fullscreen: Button
var _rumble: Button
var _volume: Button
var _options_back: Button
var _controls_back: Button
var _drop_guests: Button


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.size = VIEW
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.size = VIEW
	_root.add_child(dim)

	var title := MenuStyle.label("PAUSED", 24, MenuStyle.ACCENT)
	title.position = Vector2(0, 70)
	title.size = Vector2(VIEW.x, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(title)

	# --- Main list.
	_main = _column()
	_resume = _add(_main, "RESUME", close)
	if not hub:
		var restart := _add(_main, "RESTART MATCH", GameSession.restart)
		restart.visible = not Net.is_online() or Net.is_host  # online: only the host restarts
	_add(_main, "OPTIONS", func() -> void: _show(_options))
	if hub:
		_drop_guests = _add(_main, "DROP GUEST PLAYERS", func() -> void:
			GameSession.drop_guests()
			Net.update_party()
			close()
			get_tree().reload_current_scene())
		_add(_main, "QUIT GAME", GameSession.quit_game)
	else:
		_add(_main, "LEAVE MATCH" if Net.is_online() else "BACK TO HUB", GameSession.go_to_menu)

	# --- Options.
	_options = _column()
	_fullscreen = _add(_options, "", func() -> void:
		GameSession.toggle_fullscreen()
		_refresh())
	_rumble = _add(_options, "", func() -> void:
		GameSession.opt_rumble = not GameSession.opt_rumble
		_changed())
	_volume = _add(_options, "", func() -> void:
		GameSession.opt_volume = (GameSession.opt_volume + 1) % (GameSession.VOLUME_STEPS + 1)
		_changed())
	_add(_options, "CONTROLS", func() -> void: _show(_controls))
	_options_back = _add(_options, "BACK", func() -> void: _show(_main))

	# --- Controls list.
	_controls = Control.new()
	_controls.size = VIEW
	_root.add_child(_controls)
	var text := MenuStyle.label(CONTROLS_TEXT, 8)
	text.position = Vector2(40, 100)
	text.size = Vector2(560, 210)
	_controls.add_child(text)
	_controls_back = MenuStyle.button("BACK")
	_controls_back.position = Vector2(VIEW.x * 0.5 - 75.0, 320)
	_controls_back.pressed.connect(func() -> void: _show(_options))
	_controls.add_child(_controls_back)
	_show(_main)


const CONTROLS_TEXT: String = """KEYBOARD + MOUSE   Move A/D  Jump W/Space  Crouch/slide S  Aim mouse
  Shoot/punch/throw grenade: left click   Roll: right click   Grab: E   Throw gun: F
  Fists 1   Gun 2   Grenades 3 (again: switch type)   Interact / swap gun: E

KEYBOARD (ARROWS)   Move/aim arrows  Jump .  Shoot /  Roll ,  Grab M  Throw gun B
  Fists 8   Gun 9   Grenades 0   Interact / swap gun: N

GAMEPAD   Move left stick / d-pad  Aim right stick  Jump A  Crouch/slide stick down
  Shoot/punch/throw grenade R1   Roll L1   Grab L2   Throw gun R2
  Fists X   Gun Y   Grenades B   Interact / swap gun: d-pad up or down

Pause / options: Esc or Start   Fullscreen: F11 / Alt+Enter"""


func _column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.position = Vector2(VIEW.x * 0.5 - 85.0, 130)
	box.add_theme_constant_override("separation", 6)
	_root.add_child(box)
	return box


func _add(box: VBoxContainer, text: String, action: Callable) -> Button:
	var b := MenuStyle.button(text, 170.0)
	b.pressed.connect(action)
	box.add_child(b)
	return b


func _show(page: Control) -> void:
	_main.visible = page == _main
	_options.visible = page == _options
	_controls.visible = page == _controls
	_refresh()
	if page == _main:
		_resume.grab_focus()
	elif page == _options:
		_fullscreen.grab_focus()
	else:
		_controls_back.grab_focus()


func _changed() -> void:
	GameSession.apply_settings()
	GameSession.save_settings()
	_refresh()


func _refresh() -> void:
	if _fullscreen == null:
		return
	var full: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_fullscreen.text = "FULLSCREEN:  %s" % ("ON" if full else "OFF")
	_rumble.text = "RUMBLE:  %s" % ("ON" if GameSession.opt_rumble else "OFF")
	var pct: int = roundi(100.0 * GameSession.opt_volume / GameSession.VOLUME_STEPS)
	_volume.text = "VOLUME:  %s" % ("MUTE" if pct == 0 else "%d%%" % pct)


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	# Esc or gamepad Start toggles. (Not ui_cancel while playing: that includes the
	# gamepad B button, which would pause by accident.) B goes back a page / closes.
	var toggle: bool = false
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		toggle = true
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START:
		toggle = true
	if _root.visible and event.is_action_pressed("ui_cancel") and not toggle:
		get_viewport().set_input_as_handled()
		if _controls.visible:
			_show(_options)
		elif _options.visible:
			_show(_main)
		else:
			close()
		return
	if not toggle:
		return
	get_viewport().set_input_as_handled()
	if _root.visible:
		close()
	else:
		open()


func open() -> void:
	_root.visible = true
	if _drop_guests != null:
		_drop_guests.visible = GameSession.party_count > 1
	_show(_main)
	# Online the game can't pause (everyone else keeps playing); this is just a menu.
	get_tree().paused = not Net.is_online()


func close() -> void:
	_root.visible = false
	get_tree().paused = false
