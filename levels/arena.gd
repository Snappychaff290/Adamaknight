extends Node2D
## The match scene. Builds the level chosen in GameSession, plus the GameWorld, players,
## camera, lighting, FX, HUD and pause menu, all in code. Running this scene directly
## (F6) uses GameSession's defaults.

const ARENA_SIZE: Vector2 = Vector2(640, 360)

@export var player_tuning: PlayerTuning = preload("res://player/default_player_tuning.tres")
## CanvasModulate tint: lower = darker scene, so lights carry more of the look.
@export var ambient_color: Color = Color(0.3, 0.28, 0.4)
@export var background_color: Color = Color(0.09, 0.08, 0.13)

var world: GameWorld
## The world is rendered inside this (fixed art-pixel grid at any zoom).
var view: PixelView


func _ready() -> void:
	var training: bool = GameSession.training
	var level_def: LevelDef = LevelLibrary.training() if training else GameSession.current_level()
	view = PixelView.new()
	view.name = "PixelView"
	add_child(view)
	var stage: SubViewport = view.viewport

	var bg := ColorRect.new()
	bg.color = background_color
	bg.position = -ARENA_SIZE
	bg.size = level_def.size + ARENA_SIZE * 2.0
	bg.z_index = -10
	stage.add_child(bg)

	var ambient := CanvasModulate.new()
	ambient.color = ambient_color
	stage.add_child(ambient)

	world = GameWorld.new()
	world.name = "World"
	world.kills_to_win = GameSession.kills_to_win
	world.kill_y = level_def.size.y + 200.0
	var online: bool = Net.is_online()
	if online:
		world.rng_seed = int(Net.match_settings["seed"])
	_apply_mode(level_def, training)
	stage.add_child(world)

	var level := LevelGeometry.new()
	level.name = "Level"
	level.solids = level_def.solids
	world.add_child(level)
	_add_torches(stage, level_def.torches)

	var pickup_points: Array[Vector2] = []
	if _items_on(training):
		pickup_points = level_def.pickup_points
	world.pickups.set_points(pickup_points)
	world.spawn_points = level_def.spawn_points
	# One player per active setup slot (Smash-style: HUMAN with a device, or AI).
	# Training: P1's slot only, always human.
	var slots: Array[int] = GameSession.active_slots()
	if training:
		slots = [0] as Array[int]
	if online:
		# Online: one player per lobby member, in roster order, with their own look.
		slots = [] as Array[int]
		var colors: Array[int] = []
		var helmets: PackedStringArray = []
		for i: int in Net.roster.size():
			slots.append(i)
			colors.append(int(Net.roster[i]["color"]))
			helmets.append(str(Net.roster[i]["helmet"]))
		Palette.set_slot_colors(colors)
		Palette.set_slot_helmets(helmets)
	Palette.set_player_slots(slots)
	for i: int in slots.size():
		var slot: int = slots[i]
		var p := Player.new()
		p.setup(i, Palette.slot_color(slot), world.spawn_points[i % world.spawn_points.size()], player_tuning)
		world.add_player(p)
		if online:
			var device: int = Net.local_device_of(i)
			if device >= 0:
				world.set_device(i, device)
		elif GameSession.slot_kinds[slot] == GameSession.SlotKind.AI and not training:
			world.set_bot(i, true)
		else:
			world.set_device(i, GameSession.slot_devices[slot])
	if online:
		world.net = Net  # lockstep: Net steps the world

	var camera := ShakeCamera.new()
	camera.position = ARENA_SIZE * 0.5
	camera.bounds = Rect2(Vector2.ZERO, level_def.size)
	if level_def.size.x > ARENA_SIZE.x or level_def.size.y > ARENA_SIZE.y:
		camera.follow_world = world  # wide level: follow the players
		# ...but only the ones played on THIS machine (not AI, not online opponents).
		for p: Player in world.players:
			var human_here: bool = Net.local_device_of(p.player_id) >= 0 if online \
				else not world.is_bot(p.player_id)
			if human_here:
				camera.follow_ids.append(p.player_id)
		var sum := Vector2.ZERO
		var count: int = 0
		for p: Player in world.players:
			if camera.follow_ids.is_empty() or camera.follow_ids.has(p.player_id):
				sum += p.global_position
				count += 1
		camera.position = sum / maxf(count, 1.0)
	stage.add_child(camera)
	view.camera = camera
	camera.make_current()

	var fx := FxDirector.new()
	fx.name = "Fx"
	fx.setup(world, camera)
	stage.add_child(fx)

	var slowmo := SlowMotion.new()
	slowmo.world = world
	add_child(slowmo)

	var hud := Hud.new()
	hud.setup(world)
	hud.pixel_view = view
	add_child(hud)

	var results := ResultsScreen.new()
	results.setup(world)
	add_child(results)

	add_child(PauseMenu.new())

	var debug := DebugOverlay.new()
	debug.setup(world)
	add_child(debug)
	if training:
		var panel := TrainingPanel.new()
		panel.setup(world)
		add_child(panel)
	world.begin_countdown()


## Match rules from the setup (mode, items) or the training room. Must run before the
## world is added to the tree / players are added (start loadouts, lives).
func _apply_mode(level_def: LevelDef, training: bool) -> void:
	var mode: int = GameSession.mode
	if training:
		world.kills_to_win = 0
		world.turrets.set_turrets(level_def.turret_points, level_def.turret_kinds)
		var training_grenades: Array[int] = [Throwables.FRAG]
		world.start_throwables = training_grenades
		return
	var allowed: Array[int] = []
	for item: int in GameSession.item_enabled.size():
		if GameSession.item_enabled[item]:
			allowed.append(item)
	var mult: float = GameSession.FREQUENCY_MULTS[GameSession.item_frequency]
	world.pickups.respawn_ticks = roundi(world.pickups.respawn_ticks * maxf(mult, 0.1))
	match mode:
		GameSession.MatchMode.STOCK:
			world.kills_to_win = 0
			world.stock_lives = GameSession.stock_lives
		GameSession.MatchMode.REFLECT:
			var none: Array[int] = []
			world.start_weapons = none
			world.start_throwables = none
			allowed.clear()
			world.reflect_perpendicular = true
			var layout: Array = level_def.reflect_turrets()
			world.turrets.set_turrets(layout[0], layout[1])
		GameSession.MatchMode.GRENADES:
			var none: Array[int] = []
			var grenades: Array[int] = [Throwables.FRAG, Throwables.STICK, Throwables.FRAG]
			world.start_weapons = none
			world.start_throwables = grenades
			var only_grenades: Array[int] = []
			for item: int in allowed:
				if PickupManager.is_throwable(item):
					only_grenades.append(item)
			if only_grenades.is_empty():
				only_grenades.append(Weapons.COUNT + Throwables.FRAG)
				only_grenades.append(Weapons.COUNT + Throwables.STICK)
			allowed = only_grenades
			world.pickups.respawn_ticks = mini(world.pickups.respawn_ticks, 200)
	world.pickups.allowed_items = allowed


func _items_on(training: bool) -> bool:
	return training or GameSession.FREQUENCY_MULTS[GameSession.item_frequency] > 0.0 \
		or GameSession.mode == GameSession.MatchMode.GRENADES


## Debug keys. F1: toggle AI control of the second player.
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_F1 and world.players.size() > 1 \
			and not Net.is_online():
		world.set_bot(1, not world.is_bot(1))


func _add_torches(stage: Node, positions: Array[Vector2]) -> void:
	for pos: Vector2 in positions:
		var flame := ColorRect.new()
		flame.color = Color(1.0, 0.65, 0.25)
		flame.size = Vector2(2, 3)
		flame.position = pos - Vector2(1, 3)
		flame.material = FxResources.unshaded_material()
		stage.add_child(flame)
		var light := PointLight2D.new()
		light.texture = FxResources.light_texture()
		light.color = Color(1.0, 0.6, 0.3)
		light.energy = 0.7
		light.texture_scale = 1.6
		light.position = pos
		stage.add_child(light)
