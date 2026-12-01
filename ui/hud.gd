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


func setup(game_world: GameWorld) -> void:
	world = game_world


func _ready() -> void:
	var view: Vector2 = Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	for p: Player in world.players:
		var right_side: bool = p.player_id % 2 == 1
		var x: float = view.x - MARGIN - BAR_SIZE.x if right_side else MARGIN
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 8)
		label.add_theme_color_override("font_color", p.color)
		label.position = Vector2(x, 12)
		label.size = Vector2(BAR_SIZE.x, 10)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right_side else HORIZONTAL_ALIGNMENT_LEFT
		add_child(label)
		_labels.append(label)
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.6)
		bg.position = Vector2(x, 26)
		bg.size = BAR_SIZE
		add_child(bg)
		var fill := ColorRect.new()
		fill.color = p.color
		fill.position = bg.position
		fill.size = BAR_SIZE
		add_child(fill)
		_fills.append(fill)
		_bar_x.append(x)
		var weapons := Label.new()
		weapons.add_theme_font_size_override("font_size", 8)
		weapons.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
		weapons.position = Vector2(view.x - MARGIN - 200.0 if right_side else MARGIN, 32)
		weapons.size = Vector2(200, 10)
		weapons.horizontal_alignment = label.horizontal_alignment
		add_child(weapons)
		_weapon_labels.append(weapons)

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
	hint.text = "P1: WASD, mouse, LMB shoot, RMB roll, E grab, F throw gun  |  Pad: R1 shoot, L1 roll, L2 grab, R2 throw gun  |  F1: AI"
	hint.position = Vector2(0, view.y - 12)
	hint.size = Vector2(view.x, 10)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)


func _process(_delta: float) -> void:
	_banner.visible = world.match_winner >= 0
	if _banner.visible:
		_banner.text = "P%d WINS" % (world.match_winner + 1)
		_banner.add_theme_color_override("font_color", Palette.player_color(world.match_winner))
	for i: int in _labels.size():
		var p: Player = world.players[i]
		var status: String = "" if p.alive else "  (respawning)"
		var goal: String = "/%d" % world.kills_to_win if world.kills_to_win > 0 else ""
		var who: String = " (AI)" if world.is_bot(p.player_id) else ""
		_labels[i].text = "P%d%s  score %d%s%s" % [p.player_id + 1, who, world.scores[i], goal, status]
		_weapon_labels[i].text = _weapons_text(p)
		var ratio: float = clampf(float(p.health) / float(p.tuning.max_health), 0.0, 1.0)
		var w: float = roundf(BAR_SIZE.x * ratio)
		_fills[i].size = Vector2(w, BAR_SIZE.y)
		if p.player_id % 2 == 1:
			_fills[i].position.x = _bar_x[i] + BAR_SIZE.x - w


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
