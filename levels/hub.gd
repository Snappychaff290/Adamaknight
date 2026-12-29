extends Node2D
## The HUB: the game's main menu is a level. Your knight (your saved profile) runs around a
## hall; standing at a door and pressing INTERACT (E / D-pad up) opens that part of the
## game: PVP, TRAINING, CONTROLS. The WARDROBE customizes your knight. Esc / Start opens
## the pause menu (options, quit).
##
## PARTY: more people on this PC join by pressing Start on a free controller: they get a
## knight in the hub too (GameSession.join_party). PVP with the LOBBY lever OFF is a couch
## match with the party (match setup, prefilled); with the lever ON it's the online lobby
## (everyone's parties + AI the host adds). Add a door: append to DOORS (and handle its action in
## _activate). Built in code like the arena; the doors themselves are visual/menu logic
## (not simulation).
##
## ONLINE HUB: throwing the LOBBY lever opens a public Steam lobby; friends who join (ONLINE
## door > JOIN) show up running around in your hub and vice versa (each machine runs its own
## hub and shares its knight's state: `Net.send_presence` -> puppet knights here; not
## rollback, just puppets). Anyone can use the wardrobe (looks sync). The host starts the
## match at the PVP door: a 20 s launch countdown shows at the top for everyone, then the
## match starts (or as soon as everyone readies up).

const VIEW: Vector2 = Vector2(640, 360)
const SIZE: Vector2 = Vector2(1280, 360)
const FLOOR_Y: float = 340.0
const DOOR_SIZE: Vector2 = Vector2(26, 40)
## name, x center, action, color.
const DOORS := [
	["CONTROLS", 90.0, "controls", Color(0.6, 0.6, 0.75)],
	["LOBBY", 165.0, "lever", Color(1.0, 0.85, 0.35)],
	["PVP", 320.0, "pvp", Color(1.0, 0.55, 0.3)],
	["WARDROBE", 860.0, "wardrobe", Color(0.85, 0.6, 1.0)],
	["TRAINING", 1060.0, "training", Color(0.55, 1.0, 0.5)],
	["SOON", 1210.0, "", Color(0.45, 0.42, 0.4)],
]
# Loaded by path so brand-new scripts work before Godot registers their class names.
const MAIN_MENU := preload("res://ui/main_menu.gd")
const WARDROBE := preload("res://ui/wardrobe.gd")
const HUB_DECOR := preload("res://levels/hub_decor.gd")
const LEVEL_THEME := preload("res://levels/level_theme.gd")
const BACKDROP := preload("res://levels/backdrop.gd")
const TORCH := preload("res://levels/torch.gd")
## Backdrop look (levels/level_theme.gd) and the hall's torches, between the doors.
const THEME_NAME: String = "hall"
const TORCH_X: Array[float] = [235.0, 430.0, 640.0, 960.0, 1145.0]

@export var player_tuning: PlayerTuning = preload("res://player/default_player_tuning.tres")
## Multiplies the theme's ambient light: lower = darker hall.
@export var ambient_brightness: float = 1.0

var world: GameWorld
var view: PixelView
var player: Player
## Every local party member's knight (index = their slot); player = knights[0].
var knights: Array[Player] = []
## Which party slot opened the current door (the wardrobe dresses them).
var _actor: int = 0
var _hello: PixelText
var _menu: MAIN_MENU
var _wardrobe: WARDROBE
var _pause: PauseMenu
var _busy: bool = false
var _decor: Node2D
var _stage: SubViewport
## Online hub: peer id -> puppet Player (other lobby members' knights), their latest
## presence, and the look they were last dressed in.
var _puppets: Dictionary = {}
var _puppet_target: Dictionary = {}
var _puppet_look: Dictionary = {}
var _names: Node2D
var _presence_tick: int = 0
## Screen UI.
var _lobby_label: PixelText
var _countdown_label: PixelText
var _toast: PixelText
var _toast_time: float = 0.0


func _ready() -> void:
	view = PixelView.new()
	add_child(view)
	var stage: SubViewport = view.viewport
	_stage = stage

	add_child(BACKDROP.make_vignette(VIEW))  # over the world, under the UI
	var backdrop := BACKDROP.new()
	backdrop.size = SIZE
	backdrop.theme_name = THEME_NAME
	stage.add_child(backdrop)
	var ambient := CanvasModulate.new()
	var theme: LEVEL_THEME = LEVEL_THEME.named(THEME_NAME) as LEVEL_THEME
	ambient.color = Color(theme.ambient * ambient_brightness, 1.0)
	stage.add_child(ambient)
	for x: float in TORCH_X:
		var torch := TORCH.new()
		torch.position = Vector2(x, FLOOR_Y - 14.0)
		torch.solids = _solids()
		stage.add_child(torch)

	var decor := HUB_DECOR.new()
	decor.doors = DOORS
	decor.door_size = DOOR_SIZE
	decor.floor_y = FLOOR_Y
	stage.add_child(decor)
	_decor = decor

	world = GameWorld.new()
	world.name = "World"
	world.kills_to_win = 0
	world.kill_y = SIZE.y + 200.0
	stage.add_child(world)
	var level := LevelGeometry.new()
	level.solids = _solids()
	world.add_child(level)
	var pickups: Array[Vector2] = [Vector2(640, 261), Vector2(330, 221), Vector2(950, 221)]
	world.pickups.set_points(pickups)
	var spawns: Array[Vector2] = [Vector2(640, 320)]
	world.spawn_points = spawns
	for slot: int in GameSession.party_count:
		_add_party_knight(slot)
	player = knights[0]

	var camera := ShakeCamera.new()
	camera.position = spawns[0]
	camera.bounds = Rect2(Vector2.ZERO, SIZE)
	camera.follow_world = world
	stage.add_child(camera)
	view.camera = camera
	backdrop.camera = camera
	camera.make_current()
	var fx := FxDirector.new()
	fx.setup(world, camera)
	stage.add_child(fx)
	var slowmo := SlowMotion.new()
	slowmo.world = world
	add_child(slowmo)

	# Screen-space UI.
	var ui := CanvasLayer.new()
	ui.layer = 5
	add_child(ui)
	var hello := PixelText.new()
	_hello = hello
	hello.text = "WELCOME, %s" % GameSession.profile_name.to_upper()
	hello.color = Palette.slot_color(0)
	hello.position = Vector2(12, 12)
	ui.add_child(hello)
	var hint := PixelText.new()
	hint.text = "INTERACT AT A DOOR     ESC / START: OPTIONS     FRIENDS: PRESS START ON A CONTROLLER TO JOIN"
	hint.color = Color(1, 1, 1, 0.55)
	hint.position = Vector2(12, 22)
	ui.add_child(hint)

	_lobby_label = PixelText.new()
	_lobby_label.position = Vector2(VIEW.x - 12, 12)
	ui.add_child(_lobby_label)
	_countdown_label = PixelText.new()
	_countdown_label.pixel = 2
	_countdown_label.color = Color(1.0, 0.85, 0.35)
	ui.add_child(_countdown_label)
	_toast = PixelText.new()
	_toast.position = Vector2(12, 34)
	_toast.color = Color(1, 0.85, 0.6)
	ui.add_child(_toast)
	Net.status_changed.connect(func(text: String) -> void:
		_toast.text = text.to_upper()
		_toast_time = 4.0)

	# Other lobby members' knights + name tags (online hub).
	_names = Node2D.new()
	_names.material = FxResources.unshaded_material()
	_names.z_index = 5
	_names.draw.connect(_draw_names)
	stage.add_child(_names)
	Net.roster_changed.connect(_sync_puppets)
	Net.presence.connect(_on_presence)
	_sync_puppets()

	var overlay := CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	_menu = MAIN_MENU.new()
	_menu.hub_mode = true
	_menu.closed.connect(_on_overlay_closed)
	overlay.add_child(_menu)
	_wardrobe = WARDROBE.new()
	_wardrobe.closed.connect(_on_overlay_closed)
	_wardrobe.look_changed.connect(func() -> void:
		var slot: int = _actor
		if slot < knights.size():
			knights[slot].apply_look(Palette.slot_color(slot), GameSession.helmet_for_slot(slot))
		hello.color = Palette.slot_color(0)
		Net.update_party())
	overlay.add_child(_wardrobe)

	_pause = PauseMenu.new()
	_pause.hub = true
	add_child(_pause)

	# Coming back from a match to a specific page (level select, online lobby).
	var start_page: String = GameSession.menu_start_page
	GameSession.menu_start_page = ""
	if start_page == "levels" or start_page == "online":
		_open_menu(start_page)


func _solids() -> Array[Rect2]:
	var s: Array[Rect2] = [
		Rect2(0, FLOOR_Y, SIZE.x, SIZE.y - FLOOR_Y),  # floor
		Rect2(0, 0, SIZE.x, 10),                     # ceiling
		Rect2(0, 0, 10, SIZE.y),
		Rect2(SIZE.x - 10, 0, 10, SIZE.y),
		Rect2(560, 270, 160, 8),                     # center platform
		Rect2(290, 230, 80, 8),
		Rect2(910, 230, 80, 8),
		Rect2(500, 326, 24, 14),                     # bumps to hop / step up
		Rect2(756, 326, 24, 14),
		Rect2(140, 180, 50, 8),
		Rect2(1090, 180, 50, 8),
	]
	return s


func _physics_process(_delta: float) -> void:
	_share_presence()
	_decor.set("lever_on", Net.is_host and Net.state != Net.State.OFFLINE)
	if _busy:
		_decor.set("highlight", -1)
		return
	# Any party member can use a door with their own interact button; the prompt shows the
	# device of whoever is standing there (P1 first).
	var shown: int = -1
	for slot: int in knights.size():
		var k: Player = knights[slot]
		if not k.alive:
			continue
		var here: int = _door_at(k.global_position)
		if here < 0:
			continue
		if shown < 0:
			shown = here
			_decor.set("prompt", _interact_key_name(GameSession.slot_devices[slot]))
		if Input.is_action_just_pressed(InputActions.name_for(GameSession.slot_devices[slot], "interact")):
			_actor = slot
			var action: String = DOORS[here][2]
			_activate(action if action != "" else "soon")
			break
	_decor.set("highlight", shown)


func _door_at(at: Vector2) -> int:
	for i: int in DOORS.size():
		var rect := Rect2(Vector2(float(DOORS[i][1]) - DOOR_SIZE.x * 0.5, FLOOR_Y - DOOR_SIZE.y), DOOR_SIZE)
		if rect.grow(4.0).has_point(at):
			return i
	return -1


## A party member's knight in the hub (on their device, in their look).
func _add_party_knight(slot: int) -> void:
	var slots: Array[int] = []
	for i: int in GameSession.party_count:
		slots.append(i)
	Palette.set_player_slots(slots)
	var k := Player.new()
	k.setup(slot, Palette.slot_color(slot), world.spawn_points[0] + Vector2(slot * 24 - 36, 0), player_tuning)
	world.add_player(k)
	world.set_device(slot, GameSession.slot_devices[slot])
	knights.append(k)


## What to show on the door prompt for a device.
func _interact_key_name(device: int) -> String:
	match device:
		InputActions.KEYBOARD_MOUSE:
			return "E"
		InputActions.KEYBOARD_ARROWS:
			return "N"
	return "PAD"


func _activate(action: String) -> void:
	match action:
		"training":
			GameSession.start_training()
		"wardrobe":
			_set_busy(true)
			_wardrobe.open(_actor)
		"pvp":
			if Net.state != Net.State.OFFLINE:
				_open_menu("online")  # lever ON: the online lobby
			else:
				GameSession.prefill_couch_setup()  # lever OFF: a couch match with the party
				_open_menu("setup")
		"soon":
			pass  # boarded up: more doors later
		"lever":
			_toggle_lobby()
		_:
			_open_menu(action)


## The lobby lever: open a public Steam lobby (anyone with the id can join your hub), or
## close it again. Only the host can close it; members leave via the PVP door.
func _toggle_lobby() -> void:
	if Net.state == Net.State.OFFLINE:
		if not SteamTransport.available():
			_toast.text = ("STEAM: %s" % SteamTransport.ensure_steam()).to_upper()
			_toast_time = 4.0
			return
		Net.host_lobby(Net.Backend.STEAM)
	elif Net.is_host:
		Net.leave()
		_toast.text = "LOBBY CLOSED"
		_toast_time = 3.0
	else:
		_toast.text = "ONLY THE HOST CAN CLOSE THE LOBBY. LEAVE AT THE PVP DOOR."
		_toast_time = 4.0


func _process(delta: float) -> void:
	# Lobby status (top right), launch countdown (top center), status toasts.
	var status: String = ""
	if Net.state == Net.State.LOBBY:
		if Net.is_host:
			status = "LOBBY OPEN  %d/%d   ID %s" % [Net.roster.size(), GameSession.MAX_PLAYERS, Net.lobby_code]
		else:
			status = "IN LOBBY  %d/%d" % [Net.roster.size(), GameSession.MAX_PLAYERS]
	elif Net.state == Net.State.CONNECTING:
		status = "CONNECTING..."
	_lobby_label.text = status
	_lobby_label.position.x = VIEW.x - 12.0 - float(PixelText.text_width(status))
	var left: float = Net.countdown_left()
	if left >= 0.0:
		var text: String = "LAUNCH IN %d" % ceili(left)
		_countdown_label.text = text
		_countdown_label.position = Vector2(roundf((VIEW.x - PixelText.text_width(text, 2)) * 0.5), 40)
		_countdown_label.visible = true
	else:
		_countdown_label.visible = false
	_toast_time = maxf(_toast_time - delta, 0.0)
	_toast.visible = _toast_time > 0.0
	# Puppets glide toward their latest reported positions.
	var k: float = 1.0 - exp(-18.0 * delta)
	for peer: Variant in _puppets.keys():
		var puppet: Player = _puppets[peer]
		if _puppet_target.has(peer):
			var target: Vector2 = _puppet_target[peer]
			puppet.global_position = target if puppet.global_position.distance_to(target) > 120.0 \
				else puppet.global_position.lerp(target, k)
	_names.queue_redraw()


# ------------------------------------------------------------------ online hub

## Every few physics frames, share our knight with the lobby.
func _share_presence() -> void:
	_presence_tick += 1
	if _presence_tick % 3 != 0 or Net.state != Net.State.LOBBY or knights.is_empty():
		return
	var list: Array = []
	for k: Player in knights:
		list.append({
			"x": k.global_position.x, "y": k.global_position.y,
			"vx": k.velocity.x, "vy": k.velocity.y,
			"f": k.facing, "ax": k.aim.x, "ay": k.aim.y,
			"fl": k.was_on_floor, "sl": k.sliding, "rp": k.roll_phase,
			"pr": k.roll_progress, "rd": k.roll_dir, "rg": k.roll_started_grounded,
			"eq": k.equipped, "w": k.weapon_ids.duplicate(), "al": k.alive,
		})
	Net.send_presence({"k": list})


## Puppet key for a remote party member: "peer:local".
func _puppet_key(peer: int, local: int) -> String:
	return "%d:%d" % [peer, local]


## Make the puppets match the lobby roster (other machines' human players): add, remove,
## re-dress.
func _sync_puppets() -> void:
	var me: int = Net.my_peer()
	var wanted: Dictionary = {}
	if Net.state == Net.State.LOBBY:
		for i: int in Net.roster.size():
			var r: Dictionary = Net.roster[i]
			if int(r["peer"]) != me and not bool(r.get("ai", false)):
				wanted[_puppet_key(int(r["peer"]), int(r.get("local", 0)))] = i
	for peer: Variant in _puppets.keys():
		if not wanted.has(peer):
			(_puppets[peer] as Player).queue_free()
			_puppets.erase(peer)
			_puppet_target.erase(peer)
			_puppet_look.erase(peer)
	for peer: Variant in wanted.keys():
		var index: int = wanted[peer]
		var r: Dictionary = Net.roster[index]
		var col: Color = Palette.COLOR_CHOICES[posmod(int(r["color"]), Palette.COLOR_CHOICES.size())]
		var helmet: String = str(r["helmet"])
		if not _puppets.has(peer):
			var puppet := Player.new()
			puppet.setup(index, col, world.spawn_points[0], player_tuning)
			_stage.add_child(puppet)  # NOT in the world: never simulated, just shown
			_puppets[peer] = puppet
		var look: String = "%s|%s" % [col.to_html(), helmet]
		if _puppet_look.get(peer, "") != look:
			(_puppets[peer] as Player).apply_look(col, helmet)
			_puppet_look[peer] = look


func _on_presence(peer: int, msg: Dictionary) -> void:
	var list: Array = msg.get("k", [])
	for local: int in list.size():
		_apply_presence(_puppet_key(peer, local), list[local])


func _apply_presence(key: String, d: Dictionary) -> void:
	if not _puppets.has(key):
		_sync_puppets()
		if not _puppets.has(key):
			return
	var puppet: Player = _puppets[key]
	_puppet_target[key] = Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	puppet.velocity = Vector2(float(d.get("vx", 0.0)), float(d.get("vy", 0.0)))
	puppet.facing = int(d.get("f", 1))
	puppet.aim = Vector2(float(d.get("ax", 1.0)), float(d.get("ay", 0.0)))
	puppet.was_on_floor = bool(d.get("fl", true))
	puppet.sliding = bool(d.get("sl", false))
	puppet.roll_phase = int(d.get("rp", 0)) as Player.RollPhase
	puppet.roll_progress_prev = puppet.roll_progress
	puppet.roll_progress = float(d.get("pr", 0.0))
	puppet.roll_dir = int(d.get("rd", 1))
	puppet.roll_started_grounded = bool(d.get("rg", false))
	puppet.equipped = int(d.get("eq", 0)) as Player.Equip
	puppet.weapon_ids.assign(d.get("w", []))
	puppet.weapon_index = 0
	# Display only: keep the ammo arrays the same length so gun drawing is happy.
	puppet.weapon_ammo.resize(puppet.weapon_ids.size())
	puppet.weapon_clips.resize(puppet.weapon_ids.size())
	puppet.weapon_ammo.fill(1)
	puppet.weapon_clips.fill(0)
	puppet.alive = bool(d.get("al", true))


## Name tags over the other players' knights.
func _draw_names() -> void:
	for key: Variant in _puppets.keys():
		var index: int = -1
		for i: int in Net.roster.size():
			var r: Dictionary = Net.roster[i]
			if _puppet_key(int(r["peer"]), int(r.get("local", 0))) == str(key) and not bool(r.get("ai", false)):
				index = i
		if index < 0:
			continue
		var puppet: Player = _puppets[key]
		var label: String = str(Net.roster[index]["name"]).to_upper().left(14)
		var w: float = float(PixelText.text_width(label))
		PixelText.draw_on(_names, (puppet.global_position + Vector2(-w * 0.5, -40)).round(), label, puppet.color)


func _open_menu(page: String) -> void:
	_set_busy(true)
	_menu.open(page)


func _on_overlay_closed() -> void:
	_set_busy(false)


## While a door's menu / the wardrobe is open the hub stops (the knight freezes) and the
## pause menu stays out of the way.
func _set_busy(on: bool) -> void:
	_busy = on
	world.auto_sample_input = not on
	_pause.enabled = not on


## Start on a controller nobody in the party uses = that person JOINS the party (gets a
## knight). Otherwise, while P1 plays alone, whatever they touch drives their knight: a
## gamepad switches P1 to that pad, the keyboard or mouse switches back.
func _input(event: InputEvent) -> void:
	if _busy:
		return
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START:
		var pad_device: int = InputActions.FIRST_PAD + pad.device
		if pad_device < InputActions.DEVICE_COUNT and not GameSession.party_has_device(pad_device):
			get_viewport().set_input_as_handled()  # joining, not pausing
			var slot: int = GameSession.join_party(pad_device)
			if slot < 0:
				_toast.text = "THE PARTY IS FULL"
			else:
				_add_party_knight(slot)
				Net.update_party()
				_toast.text = "P%d JOINED!" % (slot + 1)
			_toast_time = 3.0
			return
	if GameSession.party_count > 1:
		return  # everyone keeps their own controller
	var device: int = -1
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		device = InputActions.FIRST_PAD + event.device
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.6:
		device = InputActions.FIRST_PAD + event.device
	elif event is InputEventKey or event is InputEventMouseButton:
		device = InputActions.KEYBOARD_MOUSE
	if device < 0 or device >= InputActions.DEVICE_COUNT or device == GameSession.slot_devices[0]:
		return
	GameSession.slot_devices[0] = device
	world.set_device(0, device)
