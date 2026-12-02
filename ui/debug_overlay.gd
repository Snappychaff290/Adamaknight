class_name DebugOverlay
extends CanvasLayer
## F3: performance overlay, to tell real lag apart from intentional freezes.
## Shows FPS, frame / physics time, draw calls, node and particle counts, the game's own
## freeze (hitstop) and time scale, and counts frame spikes (> 25 ms = real lag).
## A "FREEZE" tag lights up during hitstop, so you can see when a pause is on purpose.

var world: GameWorld
var _label: Label
var _freeze: Label
var _spikes: int = 0
var _worst_ms: float = 0.0


func setup(game_world: GameWorld) -> void:
	world = game_world


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.position = Vector2(4, 48)
	bg.size = Vector2(170, 100)
	add_child(bg)
	_label = MenuStyle.label("", 8)
	_label.position = Vector2(8, 50)
	add_child(_label)
	_freeze = MenuStyle.label("FREEZE", 8, Color(1, 0.4, 0.3))
	_freeze.position = Vector2(120, 50)
	add_child(_freeze)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F3:
		visible = not visible
		_spikes = 0
		_worst_ms = 0.0


func _process(delta: float) -> void:
	var frame_ms: float = delta * 1000.0
	if frame_ms > 25.0:
		_spikes += 1  # a real hitch: the frame took longer than ~1.5 frames at 60 fps
	_worst_ms = maxf(_worst_ms, frame_ms)
	if not visible:
		return
	var particles: int = get_tree().get_nodes_in_group(&"fx_particles").size()
	_label.text = "FPS %d   frame %.1f ms\\nworst %.1f ms   spikes %d\\nprocess %.1f  physics %.1f ms\\ndraw calls %d   nodes %d\\nparticles %d   projectiles %d\\ntime x%.2f   hitstop %d" % [
		Engine.get_frames_per_second(), frame_ms, _worst_ms, _spikes,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		particles, world.projectiles.projectiles.size(), world.time_scale, world.hitstop_ticks]
	_freeze.visible = world.hitstop_ticks > 0
