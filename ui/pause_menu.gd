class_name PauseMenu
extends CanvasLayer
## In-match pause menu: Esc or the gamepad Start button toggles it. Pauses the whole
## scene tree (this node keeps running) and offers Resume / Restart / Main Menu.

const VIEW: Vector2 = Vector2(640, 360)

var _root: Control
var _resume: Button


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.size = VIEW
	_root.visible = false
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.size = VIEW
	_root.add_child(dim)

	var title := MenuStyle.label("PAUSED", 24, MenuStyle.ACCENT)
	title.position = Vector2(0, 90)
	title.size = Vector2(VIEW.x, 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(title)

	var box := VBoxContainer.new()
	box.position = Vector2(VIEW.x * 0.5 - 75.0, 150)
	box.add_theme_constant_override("separation", 6)
	_root.add_child(box)
	_resume = MenuStyle.button("RESUME")
	_resume.pressed.connect(close)
	box.add_child(_resume)
	var restart := MenuStyle.button("RESTART MATCH")
	restart.pressed.connect(GameSession.restart)
	restart.visible = not Net.is_online() or Net.is_host  # online: only the host restarts
	box.add_child(restart)
	var menu := MenuStyle.button("LEAVE MATCH" if Net.is_online() else "MAIN MENU")
	menu.pressed.connect(GameSession.go_to_menu)
	box.add_child(menu)


func _unhandled_input(event: InputEvent) -> void:
	# Esc or gamepad Start toggles. (Not ui_cancel while playing: that includes the
	# gamepad B button, which would pause by accident.) B also closes an open menu.
	var toggle: bool = false
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		toggle = true
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START:
		toggle = true
	if _root.visible and event.is_action_pressed("ui_cancel"):
		toggle = true
	if not toggle:
		return
	get_viewport().set_input_as_handled()
	if _root.visible:
		close()
	else:
		open()


func open() -> void:
	_root.visible = true
	# Online the game can't pause (everyone else keeps playing); this is just a menu.
	get_tree().paused = not Net.is_online()
	_resume.grab_focus()


func close() -> void:
	_root.visible = false
	get_tree().paused = false
