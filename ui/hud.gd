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
var _countdown: Label
var _go_time: float = 0.0
var _was_counting: bool = false
## Kill feed: newest last. Each entry fades out after KILL_FEED_SECONDS.
var _feed: VBoxContainer
var _feed_age: Array[float] = []
const KILL_FEED_SECONDS: float = 5.0
const KILL_FEED_MAX: int = 4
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

	_countdown = Label.new()
	_countdown.add_theme_font_size_override("font_size", 40)
	_countdown.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	_countdown.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_countdown.add_theme_constant_override("outline_size", 6)
	_countdown.position = Vector2(0, view.y * 0.32)
	_countdown.size = Vector2(view.x, 50)
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.visible = false
	add_child(_countdown)

	_feed = VBoxContainer.new()
	_feed.position = Vector2(view.x - MARGIN - 200.0, 46)
	_feed.size = Vector2(200, 60)
	_feed.add_theme_constant_override("separation", 0)
	add_child(_feed)
	world.player_killed.connect(_on_player_killed)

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


func _process(delta: float) -> void:
	_arrows.queue_redraw()
	_update_countdown(delta)
	_update_feed(delta)
	_banner.visible = world.match_winner >= 0 and not world.frozen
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


## Inventory line: "LASER 3/2  >G:FSF" (> = equipped; gun rounds/spare clips; G: = carried
## grenades by initial, in throw order; ">FISTS" is shown only while fists are equipped).
func _weapons_text(p: Player) -> String:
	if not p.alive:
		return ""
	var parts: PackedStringArray = []
	if p.equipped == Player.Equip.FISTS:
		parts.append(">FISTS")
	for slot: int in p.weapon_ids.size():
		var def: WeaponDef = Weapons.get_def(p.weapon_ids[slot])
		var current: bool = slot == p.weapon_index and p.equipped == Player.Equip.GUN
		var ammo: String = "%d/%d" % [p.weapon_ammo[slot], p.weapon_clips[slot]]
		if p.reload_left > 0:
			ammo = "RELOAD"
		elif p.weapon_ammo[slot] <= 0 and p.weapon_clips[slot] <= 0:
			ammo = "EMPTY"
		parts.append("%s%s %s" % [">" if current else "", def.display_name, ammo])
	if not p.throwables.is_empty():
		var initials: String = ""
		for throwable_id: int in p.throwables:
			initials += Throwables.name_of(throwable_id).left(1)
		parts.append("%sG:%s" % [">" if p.equipped == Player.Equip.THROWABLE else "", initials])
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


## "3", "2", "1" during the start countdown, then "GO!" for a moment.
func _update_countdown(delta: float) -> void:
	var counting: bool = world.countdown_left > 0
	if counting:
		var seconds_left: int = ceili(float(world.countdown_left) / float(maxi(world.countdown_ticks, 1)) * 3.0)
		_countdown.text = str(clampi(seconds_left, 1, 3))
		_countdown.visible = true
	elif _was_counting:
		_go_time = 0.7
	_was_counting = counting
	if not counting:
		_go_time -= delta
		_countdown.text = "GO!"
		_countdown.visible = _go_time > 0.0


func _on_player_killed(victim_id: int, killer_id: int) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 4)
	if killer_id >= 0:
		row.add_child(_feed_label(Palette.player_label(killer_id), Palette.player_color(killer_id)))
		row.add_child(_feed_label(">", Color(1, 1, 1, 0.8)))
		row.add_child(_feed_label(Palette.player_label(victim_id), Palette.player_color(victim_id)))
	else:
		row.add_child(_feed_label(Palette.player_label(victim_id), Palette.player_color(victim_id)))
		row.add_child(_feed_label("fell", Color(1, 1, 1, 0.8)))
	row.custom_minimum_size = Vector2(200, 10)
	_feed.add_child(row)
	_feed_age.append(0.0)
	while _feed.get_child_count() > KILL_FEED_MAX:
		var oldest: Node = _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()
		_feed_age.remove_at(0)


func _feed_label(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", color)
	return l


func _update_feed(delta: float) -> void:
	for i: int in range(_feed_age.size() - 1, -1, -1):
		_feed_age[i] += delta
		var row := _feed.get_child(i) as Control
		row.modulate.a = clampf((KILL_FEED_SECONDS - _feed_age[i]) / 1.0, 0.0, 1.0)
		if _feed_age[i] >= KILL_FEED_SECONDS:
			_feed.remove_child(row)
			row.queue_free()
			_feed_age.remove_at(i)
