class_name Wardrobe
extends Control
## The hub's wardrobe: customize YOUR knight (color + helmet). It's your profile (P1's
## look), saved per account (your Steam id) by GameSession, so it follows you between
## sessions and into online lobbies. Big live preview; changes show on the hub knight too.

signal closed
## Emitted on every change (the hub re-dresses its knight).
signal look_changed

const VIEW: Vector2 = Vector2(640, 360)

var _preview: KnightPreview
var _color: Button
var _helmet: Button
var _done: Button
var _who: Label
## Whose knight: the party slot being dressed (0 = you, your saved profile).
var slot: int = 0


func _ready() -> void:
	size = VIEW
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.05, 0.85)
	dim.size = VIEW
	add_child(dim)
	var title := MenuStyle.label("WARDROBE", 16, MenuStyle.ACCENT)
	title.position = Vector2(40, 24)
	add_child(title)
	_who = MenuStyle.label("", 8, MenuStyle.DIM)
	_who.position = Vector2(40, 46)
	add_child(_who)

	var frame := PanelContainer.new()
	frame.position = Vector2(60, 70)
	frame.add_theme_stylebox_override("panel", MenuStyle._box(MenuStyle.PANEL, Color(0.3, 0.28, 0.4)))
	add_child(frame)
	_preview = KnightPreview.new()
	_preview.zoom = 5.0
	_preview.custom_minimum_size = Vector2(170, Player.BODY_SIZE.y * 5.0 + 12.0)
	frame.add_child(_preview)

	var column := VBoxContainer.new()
	column.position = Vector2(300, 110)
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	column.add_child(MenuStyle.label("Your knight is saved to your profile.", 8, MenuStyle.DIM))
	_color = MenuStyle.button("", 220.0)
	_color.pressed.connect(func() -> void:
		GameSession.cycle_slot_color(slot)
		_changed())
	column.add_child(_color)
	_helmet = MenuStyle.button("", 220.0)
	_helmet.pressed.connect(func() -> void:
		GameSession.cycle_slot_helmet(slot)
		_changed())
	column.add_child(_helmet)
	column.add_child(MenuStyle.label("", 6))
	_done = MenuStyle.button("DONE", 220.0)
	_done.pressed.connect(close)
	column.add_child(_done)


func open(for_slot: int = 0) -> void:
	slot = for_slot
	visible = true
	_refresh()
	_color.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _changed() -> void:
	_refresh()
	look_changed.emit()


func _refresh() -> void:
	var choice: int = GameSession.slot_colors[slot]
	var col: Color = Palette.COLOR_CHOICES[choice]
	var helmet: String = GameSession.helmet_for_slot(slot)
	if slot == 0:
		_who.text = "PROFILE:  %s%s" % [GameSession.profile_name,
			"" if GameSession.profile_id != "local" else "  (not signed in to Steam: saved on this PC)"]
	else:
		_who.text = "GUEST P%d  (guests aren't saved)" % (slot + 1)
	_preview.set_knight(col, helmet, true)
	_color.text = "COLOR:  %s" % Palette.COLOR_NAMES[choice]
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		_color.add_theme_color_override(state, col)
	_helmet.text = "HELM:  %s" % (helmet.to_upper() if helmet != "" else "-")
	_helmet.disabled = Player.helmet_names().size() < 2


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
