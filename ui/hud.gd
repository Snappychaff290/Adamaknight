class_name Hud
extends CanvasLayer
## Health bars + scores. Reads world state each frame; never writes it.

const BAR_SIZE: Vector2 = Vector2(80, 4)
const MARGIN: float = 12.0

var world: GameWorld
var _labels: Array[Label] = []
var _fills: Array[ColorRect] = []
var _bar_x: Array[float] = []
var _banner: Label
var _weapon_labels: Array[Label] = []
var _arrows: Control
## The world's PixelView (to place off-screen arrows); null = world drawn directly.
var pixel_view: PixelView


func setup(game_world: GameWorld) -> void:
	world = game_world


func _ready() -> void:
	var view: Vector2 = Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	# One column per player across the top of the screen.
	var count: int = maxi(world.players.size(), 1)
	var column: float = (view.x - MARGIN * 2.0) / count
	var bar_w: float = minf(BAR_SIZE.x, column - 12.0)
	for p: Player in world.players:
		var x: float = MARGIN + p.player_id * column
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 8)
		label.add_theme_color_override("font_color", p.color)
		label.position = Vector2(x, 12)
		label.size = Vector2(column - 4.0, 10)
		add_child(label)
		_labels.append(label)
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.6)
		bg.position = Vector2(x, 26)
		bg.size = Vector2(bar_w, BAR_SIZE.y)
		add_child(bg)
		var fill := ColorRect.new()
		fill.color = p.color
		fill.position = bg.position
		fill.size = bg.size
		add_child(fill)
		_fills.append(fill)
		_bar_x.append(bar_w)
		var weapons := Label.new()
		weapons.add_theme_font_size_override("font_size", 8)
		weapons.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
		weapons.position = Vector2(x, 32)
		weapons.size = Vector2(column - 4.0, 10)
		add_child(weapons)
		_weapon_labels.append(weapons)

	# Edge arrows pointing at players who are off screen (wide levels).
	_arrows = Control.new()
	_arrows.size = view
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrows.draw.connect(_draw_offscreen_arrows)
	add_child(_arrows)

	_banner = Label.new()
	_banner.add_theme_font_size_override("font_size", 24)
	_banner.position = Vector2(0, view.y * 0.3)
	_banner.size = Vector2(view.x, 30)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	add_child(_banner)

	var hint := Label.new()
	hint.add_theme_font_size_override("font_size", 8)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	hint.text = "Esc / Start: pause"
	hint.position = Vector2(0, view.y - 12)
	hint.size = Vector2(view.x, 10)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)


func _process(_delta: float) -> void:
	_arrows.queue_redraw()
	_banner.visible = world.match_winner >= 0
	if _banner.visible:
		_banner.text = "%s WINS" % Palette.player_label(world.match_winner)
		_banner.add_theme_color_override("font_color", Palette.player_color(world.match_winner))
	for i: int in _labels.size():
		var p: Player = world.players[i]
		var status: String = "" if p.alive else "  (respawning)"
		var goal: String = "/%d" % world.kills_to_win if world.kills_to_win > 0 else ""
		var who: String = " AI" if world.is_bot(p.player_id) else ""
		_labels[i].text = "%s%s  %d%s%s" % [Palette.player_label(p.player_id), who, world.scores[i], goal, status]
		_weapon_labels[i].text = _weapons_text(p)
		var ratio: float = clampf(float(p.health) / float(p.tuning.max_health), 0.0, 1.0)
		_fills[i].size.x = roundf(_bar_x[i] * ratio)


## Inventory line: ">LASER 3/2  PELLET 20/2" (> = equipped, rounds/spare clips).
func _weapons_text(p: Player) -> String:
	if p.weapon_ids.is_empty():
		return "FISTS" if p.alive else ""
	var parts: PackedStringArray = []
	for slot: int in p.weapon_ids.size():
		var def: WeaponDef = Weapons.get_def(p.weapon_ids[slot])
		var current: bool = slot == p.weapon_index
		var ammo: String = "%d/%d" % [p.weapon_ammo[slot], p.weapon_clips[slot]]
		if current and p.reload_left > 0:
			ammo = "RELOAD"
		elif p.weapon_ammo[slot] <= 0 and p.weapon_clips[slot] <= 0:
			ammo = "EMPTY"
		parts.append("%s%s %s" % [">" if current else "", def.display_name, ammo])
	return "  ".join(parts)


## For every living player outside the screen, a triangle at the nearest screen edge
## pointing toward them, in their color.
func _draw_offscreen_arrows() -> void:
	var view: Vector2 = _arrows.size
	var margin: float = 8.0
	for p: Player in world.players:
		if not p.alive or p.sprite == null:
			continue
		var at: Vector2 = p.sprite.get_global_transform_with_canvas().origin
		if pixel_view != null:
			at = pixel_view.to_layout(at)
		if Rect2(Vector2.ZERO, view).grow(-2.0).has_point(at):
			continue
		var center: Vector2 = view * 0.5
		var dir: Vector2 = (at - center).normalized()
		var edge: Vector2 = Vector2(clampf(at.x, margin, view.x - margin), clampf(at.y, margin + 30.0, view.y - margin - 12.0))
		var side := Vector2(-dir.y, dir.x)
		var tip: Vector2 = edge + dir * 4.0
		_arrows.draw_colored_polygon(PackedVector2Array([tip, edge - dir * 4.0 + side * 4.0, edge - dir * 4.0 - side * 4.0]), p.color)
