class_name ResultsScreen
extends CanvasLayer
## End-of-match results: winner, per-player stats (kills, deaths, damage dealt, longest
## reflect chain) and Rematch / Change level / Main menu. Shown when the world emits
## match_finished (after the winning-blow slow motion).

const VIEW: Vector2 = Vector2(640, 360)

var world: GameWorld
var _root: Control
var _rematch: Button


func setup(game_world: GameWorld) -> void:
	world = game_world


func _ready() -> void:
	layer = 15
	_root = Control.new()
	_root.size = VIEW
	_root.visible = false
	add_child(_root)
	world.match_finished.connect(_show)


## Fallback: online, the match can end inside a rollback re-simulation (signals are
## blocked then), so also open when the world is frozen with a winner.
func _process(_delta: float) -> void:
	if not _root.visible and world.frozen and world.match_winner >= 0:
		_show(world.match_winner)


func _show(winner_id: int) -> void:
	for child: Node in _root.get_children():
		child.queue_free()
	_root.visible = true

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.size = VIEW
	_root.add_child(dim)

	var title := MenuStyle.label("%s WINS!" % Palette.player_label(winner_id), 32, Palette.player_color(winner_id))
	title.position = Vector2(0, 40)
	title.size = Vector2(VIEW.x, 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4)
	grid.position = Vector2(150, 100)
	_root.add_child(grid)
	for header: String in ["", "KILLS", "DEATHS", "DAMAGE", "BEST CHAIN"]:
		grid.add_child(MenuStyle.label(header, 8, MenuStyle.DIM))
	for p: Player in world.players:
		var i: int = p.player_id
		var who: String = Palette.player_label(i) + (" (AI)" if world.is_bot(i) else "")
		grid.add_child(MenuStyle.label(who, 8, p.color))
		grid.add_child(MenuStyle.label(str(world.stat_kills[i]), 8))
		grid.add_child(MenuStyle.label(str(world.stat_deaths[i]), 8))
		grid.add_child(MenuStyle.label(str(world.stat_damage[i]), 8))
		var chain: int = world.stat_best_chain[i]
		grid.add_child(MenuStyle.label("x%d" % chain if chain > 1 else "-", 8))

	var box := VBoxContainer.new()
	box.position = Vector2(VIEW.x * 0.5 - 75.0, 220)
	box.add_theme_constant_override("separation", 6)
	_root.add_child(box)
	_rematch = MenuStyle.button("REMATCH")
	_rematch.pressed.connect(GameSession.restart)
	box.add_child(_rematch)
	var level := MenuStyle.button("BACK TO LOBBY" if Net.is_online() else "CHANGE LEVEL")
	level.pressed.connect(GameSession.go_to_level_select)
	box.add_child(level)
	if Net.is_online() and not Net.is_host:
		_rematch.text = "WAITING FOR HOST"
		_rematch.disabled = true
		level.disabled = true
	var menu := MenuStyle.button("MAIN MENU")
	menu.pressed.connect(GameSession.go_to_menu)
	box.add_child(menu)
	if _rematch.disabled:
		menu.grab_focus()
	else:
		_rematch.grab_focus()
