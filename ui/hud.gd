class_name Hud
extends CanvasLayer
## Health bars + scores. Reads world state each frame; never writes it.

const BAR_SIZE: Vector2 = Vector2(80, 4)
const MARGIN: float = 12.0

var world: GameWorld
var _labels: Array[PixelText] = []
var _fills: Array[ColorRect] = []
var _bar_x: Array[float] = []
var _banner: Label
var _weapon_labels: Array[PixelText] = []
var _arrows: Control
## Loaded by path (not by class name) so it works even before Godot has registered the
## CountdownSlam class.
const COUNTDOWN_SLAM := preload("res://ui/countdown_slam.gd")
var _countdown: COUNTDOWN_SLAM
var _countdown_text: String = ""
var _go_time: float = 0.0
var _was_counting: bool = false
## Kill feed: newest last. Each entry fades out after KILL_FEED_SECONDS.
var _feed: VBoxContainer
var _feed_age: Array[float] = []
const KILL_FEED_SECONDS: float = 5.0
const KILL_FEED_MAX: int = 4
## The world's PixelView (to place off-screen arrows); null = world drawn directly.
var pixel_view: PixelView
## Per-player label pop (killer's name punches up), seconds left.
var _pop: Array[float] = []
## Online: ping + rollback readout.
var _net_label: Label
var _rollback_peak: int = 0
var _rollback_peak_time: float = 0.0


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
		var x: float = roundf(MARGIN + p.player_id * column)
		# Profile picture (helmet + shoulders); a red X covers it while they're dead.
		var portrait := Portrait.new()
		portrait.setup(p)
		portrait.position = Vector2(x, 8)
		add_child(portrait)
		var text_x: float = x + Portrait.SIZE.x + 4.0
		bar_w = minf(BAR_SIZE.x, column - Portrait.SIZE.x - 10.0)
		# Name / score line, all in the pixel font.
		var label := PixelText.new()
		label.color = p.color
		label.position = Vector2(text_x, 9)
		label.size = Vector2(column - Portrait.SIZE.x - 6.0, 6)
		add_child(label)
		_labels.append(label)
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.6)
		bg.position = Vector2(text_x, 17)
		bg.size = Vector2(bar_w, BAR_SIZE.y)
		add_child(bg)
		var fill := ColorRect.new()
		fill.color = p.color
		fill.position = bg.position
		fill.size = bg.size
		add_child(fill)
		_fills.append(fill)
		_bar_x.append(bar_w)
		var weapons := PixelText.new()
		weapons.color = Color(1, 1, 1, 0.85)
		weapons.position = Vector2(text_x, 24)
		weapons.size = Vector2(column - Portrait.SIZE.x - 6.0, 6)
		add_child(weapons)
		_weapon_labels.append(weapons)
		_pop.append(0.0)

	# Edge arrows pointing at players who are off screen (wide levels).
	_arrows = Control.new()
	_arrows.size = view
	_arrows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrows.draw.connect(_draw_offscreen_arrows)
	add_child(_arrows)

	_countdown = COUNTDOWN_SLAM.new()
	_countdown.size = view
	_countdown.visible = false
	add_child(_countdown)

	_feed = VBoxContainer.new()
	_feed.position = Vector2(view.x - MARGIN - 200.0, 46)
	_feed.size = Vector2(200, 60)
	_feed.add_theme_constant_override("separation", 0)
	add_child(_feed)
	world.player_killed.connect(_on_player_killed)
	if Net.is_online():
		var desync := Label.new()
		desync.add_theme_font_size_override("font_size", 8)
		desync.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
		desync.position = Vector2(MARGIN, view.y - 24)
		add_child(desync)
		Net.desync_detected.connect(func(frame: int) -> void:
			desync.text = "DESYNC at frame %d: the games no longer match. Please report this." % frame)
		_net_label = Label.new()
		_net_label.add_theme_font_size_override("font_size", 8)
		_net_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
		_net_label.position = Vector2(view.x - MARGIN - 140.0, view.y - 12)
		_net_label.size = Vector2(140, 10)
		_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(_net_label)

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
	if _net_label != null:
		# Show the biggest rollback of the last second (one frame's value flickers).
		_rollback_peak_time += delta
		if Net.rollback_frames > _rollback_peak or _rollback_peak_time > 1.0:
			_rollback_peak = Net.rollback_frames if _rollback_peak_time <= 1.0 else maxi(Net.rollback_frames, 0)
			if _rollback_peak_time > 1.0:
				_rollback_peak_time = 0.0
		_net_label.text = "PING %d ms   ROLLBACK %d" % [Net.ping_ms, _rollback_peak]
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
		if world.stock_lives > 0:
			var lives: int = world.lives[i]
			var out: String = "  OUT" if p.eliminated else ("  (respawning)" if not p.alive else "")
			_labels[i].text = "%s%s  LIVES %d%s" % [Palette.player_label(p.player_id), who, lives, out]
			_labels[i].modulate.a = 0.4 if p.eliminated else 1.0
		# Killer pop: the name doubles in (pixel) size and flashes white, then settles.
		_pop[i] = maxf(_pop[i] - delta, 0.0)
		var k: float = _pop[i] / 0.5
		_labels[i].pixel = 2 if k > 0.4 else 1
		_labels[i].color = p.color.lerp(Color.WHITE, k)
		_weapon_labels[i].text = _weapons_text(p)
		var ratio: float = clampf(float(p.health) / float(p.tuning.max_health), 0.0, 1.0)
		_fills[i].size.x = roundf(_bar_x[i] * ratio)


## Inventory line: "LASER 3/2  >FRAG 2 STICK 1" (> = equipped; gun rounds/spare clips;
## grenades counted per type, next-to-throw type first; ">FISTS" only while fists are out).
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
		# Per type: "FRAG 2 STICK 1" (the next-to-throw type first).
		var groups: PackedStringArray = []
		for entry: Vector2i in p.throwable_counts():
			groups.append("%s %d" % [Throwables.name_of(entry.x), entry.y])
		parts.append("%s%s" % [">" if p.equipped == Player.Equip.THROWABLE else "", " ".join(groups)])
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
	if _countdown.camera == null and pixel_view != null:
		_countdown.camera = pixel_view.camera
	var counting: bool = world.countdown_left > 0
	if counting:
		var seconds_left: int = ceili(float(world.countdown_left) / float(maxi(world.countdown_ticks, 1)) * 3.0)
		var text: String = str(clampi(seconds_left, 1, 3))
		if text != _countdown_text:
			_countdown_text = text
			_countdown.slam(text, Color(1.0, 0.82, 0.3))  # each number slams in
	elif _was_counting:
		_go_time = 0.8
		_countdown_text = "GO!"
		_countdown.slam("GO!", Color(0.45, 1.0, 0.45))
	_was_counting = counting
	if not counting:
		_go_time -= delta
		_countdown.visible = _go_time > 0.0


func _on_player_killed(victim_id: int, killer_id: int) -> void:
	if killer_id >= 0 and killer_id < _pop.size():
		_pop[killer_id] = 0.5  # the killer's name pops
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
