extends Node
## Autoload "Net": online play. One player hosts a lobby, others join it by its id
## (a Steam lobby id, or an IP for LAN). Then the host starts a match for everyone.
##
## Netcode: delay-based LOCKSTEP through the host. Every machine runs the same
## deterministic GameWorld. Each tick ("frame") of input is:
##   1. sampled on its own machine INPUT_DELAY frames ahead and sent to the host,
##   2. collected by the host, which steps frame f only when it has everyone's input
##      for f, and broadcasts the whole frame (all inputs + the time scale it used),
##   3. stepped by every client in order as frames arrive.
## The host also sends its time scale (slow motion is computed in real time on the host),
## so the roll's slow-mo resistance plays out identically everywhere. Every
## CHECKSUM_EVERY frames clients send a state hash; a mismatch shows "DESYNC".
##
## Simulation never reads this; it only feeds GameWorld.step().

signal status_changed(text: String)
## Lobby players changed (for the online menu).
signal roster_changed
## We're in a lobby (as host or client); `code` is what others type to join.
signal lobby_ready(code: String)
signal desync_detected(frame: int)

enum Backend { STEAM, LAN }
enum State { OFFLINE, CONNECTING, LOBBY, IN_MATCH }

const INPUT_DELAY: int = 3
const CHECKSUM_EVERY: int = 120
## Clients step up to this many buffered frames per physics frame to catch up.
const MAX_CATCH_UP: int = 3

var state: State = State.OFFLINE
var is_host: bool = false
var lobby_code: String = ""
var last_error: String = ""
## Lobby players: [{"peer": int, "name": String, "color": int, "helmet": String,
## "ready": bool}], host first.
## During a match, player i of the GameWorld is roster[i].
var roster: Array[Dictionary] = []
## The match settings the host sent (applied before loading the arena).
var match_settings: Dictionary = {}
## Index of this machine's player in the match.
var local_index: int = 0

var _transport: NetTransport
var _host_peer: int = 0

# --- Lockstep state (per match) ---
## Next frame to simulate.
var _frame: int = 0
## Next frame this machine will produce local input for.
var _next_input_frame: int = 0
## Host: per player index, frame -> input array.
var _inputs: Array[Dictionary] = []
## Client: frame -> frame message, waiting to be stepped.
var _frames: Dictionary = {}
## Local presses accumulated between produced inputs (so quick taps aren't lost).
var _pending := PlayerInput.new()
## Host: frame -> own checksum (to compare with clients').
var _sums: Dictionary = {}


func _process(_delta: float) -> void:
	# Outside a match the transport is pumped here (in a match: by drive()).
	if state != State.IN_MATCH:
		_pump()


func is_online() -> bool:
	return state == State.IN_MATCH


func in_lobby() -> bool:
	return state == State.LOBBY or state == State.CONNECTING


# ------------------------------------------------------------------ lobby

func host_lobby(backend: Backend) -> void:
	leave()
	_transport = SteamTransport.new() if backend == Backend.STEAM else EnetTransport.new()
	is_host = true
	state = State.CONNECTING
	_set_status("Creating lobby...")
	_transport.host()


func join_lobby(code: String) -> void:
	leave()
	var lan: bool = code.contains(".") or code.to_lower() == "localhost"
	if code.to_lower() == "localhost":
		code = "127.0.0.1"
	_transport = EnetTransport.new() if lan else SteamTransport.new()
	is_host = false
	state = State.CONNECTING
	_set_status("Joining %s..." % code)
	_transport.join(code)


func leave() -> void:
	if _transport != null:
		if is_host:
			_broadcast({"t": "closed"})
		elif _host_peer != 0:
			_send(_host_peer, {"t": "bye"})
		_transport.poll()
		_transport.close()
	_transport = null
	state = State.OFFLINE
	is_host = false
	lobby_code = ""
	roster.clear()
	_host_peer = 0
	roster_changed.emit()


## This machine's character changed (color / helmet from P1's setup): tell everyone.
func update_look() -> void:
	if state != State.LOBBY:
		return
	var look: Dictionary = _local_look()
	if is_host:
		roster[0]["color"] = look["color"]
		roster[0]["helmet"] = look["helmet"]
		_share_roster()
	else:
		look["t"] = "look"
		_send(_host_peer, look)


## Ready up / un-ready this machine's player.
func set_ready(now_ready: bool) -> void:
	if state != State.LOBBY:
		return
	if is_host:
		roster[0]["ready"] = now_ready
		_share_roster()
	else:
		_send(_host_peer, {"t": "ready", "r": now_ready})


func is_ready(index: int) -> bool:
	return index >= 0 and index < roster.size() and bool(roster[index].get("ready", false))


func my_index() -> int:
	return _index_of(_transport.my_id()) if _transport != null else -1


func ready_count() -> int:
	var n: int = 0
	for i: int in roster.size():
		if is_ready(i):
			n += 1
	return n


## The host can start once there are 2+ players and everyone is ready.
func can_start() -> bool:
	return is_host and state == State.LOBBY and roster.size() >= 2 and ready_count() == roster.size()


## Host: send the roster to everyone and refresh our own menu.
func _share_roster() -> void:
	_broadcast({"t": "roster", "roster": roster})
	roster_changed.emit()


## Host: start a match for everyone in the lobby with the current setup choices.
func start_match() -> void:
	if not can_start():
		return
	var settings: Dictionary = {
		"t": "start",
		"seed": randi(),
		"level": GameSession.level_index,
		"mode": GameSession.mode,
		"kills": GameSession.kills_to_win,
		"stock": GameSession.stock_lives,
		"items": GameSession.item_enabled.duplicate(),
		"freq": GameSession.item_frequency,
		"roster": roster.duplicate(true),
	}
	_broadcast(settings)
	_begin_match(settings)


## Host: a fresh match with the same players and settings (rematch / restart).
func restart_match() -> void:
	if is_host and state == State.IN_MATCH:
		state = State.LOBBY
		for r: Dictionary in roster:
			r["ready"] = true  # a rematch doesn't need everyone to ready up again
		start_match()


## Host: everyone back to the lobby screen (after a match).
func back_to_lobby() -> void:
	if is_host and state == State.IN_MATCH:
		_broadcast({"t": "lobby"})
		_enter_lobby_screen()


func _enter_lobby_screen() -> void:
	state = State.LOBBY
	for r: Dictionary in roster:
		r["ready"] = false  # back in the lobby: everyone readies up again
	GameSession.menu_start_page = "online"
	GameSession.go_to_menu()


func _local_look() -> Dictionary:
	return {"color": GameSession.slot_colors[0], "helmet": GameSession.helmet_for_slot(0)}


func _pump() -> void:
	if _transport == null:
		return
	for ev: Dictionary in _transport.poll():
		match String(ev["type"]):
			"hosted":
				lobby_code = ev["code"]
				state = State.LOBBY
				var me: Dictionary = _local_look()
				me["peer"] = _transport.my_id()
				me["name"] = _transport.display_name(_transport.my_id())
				me["ready"] = false
				roster = [me]
				_set_status("Lobby open. Share the id: %s" % lobby_code)
				lobby_ready.emit(lobby_code)
				roster_changed.emit()
			"joined":
				_host_peer = ev["host"]
				var hello: Dictionary = _local_look()
				hello["t"] = "hello"
				hello["name"] = _transport.display_name(_transport.my_id())
				_send(_host_peer, hello)
				_set_status("Connected. Waiting for the host...")
			"message":
				var msg: Variant = bytes_to_var(ev["data"])
				if msg is Dictionary:
					_on_message(int(ev["from"]), msg)
			"left":
				_on_peer_left(int(ev["peer"]))
			"error":
				_fail(str(ev["text"]))


func _on_message(from: int, msg: Dictionary) -> void:
	match String(msg.get("t", "")):
		# --- lobby (host side)
		"hello":
			if not is_host:
				return
			if state == State.IN_MATCH:
				_send(from, {"t": "busy"})
				return
			for r: Dictionary in roster:
				if int(r["peer"]) == from:
					return
			if roster.size() >= GameSession.MAX_PLAYERS:
				_send(from, {"t": "full"})
				return
			roster.append({"peer": from, "name": str(msg.get("name", "Player")),
				"color": int(msg.get("color", roster.size())), "helmet": str(msg.get("helmet", "")),
				"ready": false})
			_broadcast({"t": "roster", "roster": roster})
			roster_changed.emit()
		"look":
			if is_host:
				var who: int = _index_of(from)
				if who >= 0:
					roster[who]["color"] = int(msg.get("color", 0))
					roster[who]["helmet"] = str(msg.get("helmet", ""))
					_share_roster()
		"ready":
			if is_host:
				var who: int = _index_of(from)
				if who >= 0:
					roster[who]["ready"] = bool(msg.get("r", false))
					_share_roster()
		"bye":
			_on_peer_left(from)
		# --- lobby (client side)
		"roster":
			roster.assign(msg["roster"])
			if state == State.CONNECTING:
				state = State.LOBBY
				lobby_code = "joined"
				lobby_ready.emit(lobby_code)
				_set_status("In the lobby. Waiting for the host to start.")
			roster_changed.emit()
		"full":
			_fail("That lobby is full.")
		"busy":
			_fail("That lobby is in a match. Try again after it.")
		"closed":
			_fail("The host closed the lobby.")
		"start":
			_begin_match(msg)
		"lobby":
			_enter_lobby_screen()
		# --- match
		"in":
			if is_host:
				var index: int = _index_of(from)
				if index >= 0:
					_inputs[index][int(msg["f"])] = msg["i"]
		"fr":
			if not is_host:
				_frames[int(msg["f"])] = msg
		"sum":
			if is_host:
				var f: int = int(msg["f"])
				if _sums.has(f) and int(_sums[f]) != int(msg["h"]):
					_broadcast({"t": "desync", "f": f})
					desync_detected.emit(f)
		"desync":
			desync_detected.emit(int(msg["f"]))


func _on_peer_left(peer: int) -> void:
	if not is_host and peer == _host_peer:
		_fail("Lost connection to the host.")
		return
	var index: int = _index_of(peer)
	if index < 0:
		return
	if state == State.IN_MATCH:
		_fail("%s left the match." % str(roster[index]["name"]))
		return
	roster.remove_at(index)
	_broadcast({"t": "roster", "roster": roster})
	roster_changed.emit()


func _fail(text: String) -> void:
	last_error = text
	var was_in_match: bool = state == State.IN_MATCH
	leave()
	_set_status(text)
	if was_in_match:
		GameSession.menu_start_page = "online"
		GameSession.go_to_menu()


func _index_of(peer: int) -> int:
	for i: int in roster.size():
		if int(roster[i]["peer"]) == peer:
			return i
	return -1


func _set_status(text: String) -> void:
	status_changed.emit(text)


func _send(peer: int, msg: Dictionary) -> void:
	if _transport != null:
		_transport.send(peer, var_to_bytes(msg))


func _broadcast(msg: Dictionary) -> void:
	if _transport == null:
		return
	var data: PackedByteArray = var_to_bytes(msg)
	var me: int = _transport.my_id()
	for r: Dictionary in roster:
		if int(r["peer"]) != me:
			_transport.send(int(r["peer"]), data)


# ------------------------------------------------------------------ match

func _begin_match(settings: Dictionary) -> void:
	match_settings = settings
	roster.assign(settings["roster"])
	local_index = maxi(_index_of(_transport.my_id()), 0)
	GameSession.level_index = int(settings["level"])
	GameSession.mode = int(settings["mode"])
	GameSession.kills_to_win = int(settings["kills"])
	GameSession.stock_lives = int(settings["stock"])
	GameSession.item_enabled.assign(settings["items"])
	GameSession.item_frequency = int(settings["freq"])
	# Lockstep reset. The first INPUT_DELAY frames have no input from anyone.
	_frame = 0
	_next_input_frame = INPUT_DELAY
	_frames.clear()
	_sums.clear()
	_pending = PlayerInput.new()
	_inputs.clear()
	for i: int in roster.size():
		var buffer: Dictionary = {}
		for f: int in INPUT_DELAY:
			buffer[f] = PlayerInput.new().to_array()
		_inputs.append(buffer)
	state = State.IN_MATCH
	GameSession.start_online_match()


## Called by GameWorld._physics_process every physics frame during an online match.
func drive(world: GameWorld) -> void:
	_pump()
	if state != State.IN_MATCH:
		return
	_produce_local_input(world)
	if is_host:
		_host_step(world)
	else:
		_client_step(world)


func _produce_local_input(world: GameWorld) -> void:
	var me: Player = world.get_player(local_index)
	if me == null:
		return
	var device: int = GameSession.slot_devices[0]
	var sampled: PlayerInput = world.sampler.sample(device, me.global_position, world)
	sampled.merge_presses_from(_pending)
	_pending = sampled
	# One new input per physics frame, at most INPUT_DELAY frames ahead of the simulation.
	if _next_input_frame > _frame + INPUT_DELAY:
		return
	var data: Array = _pending.to_array()
	_pending.clear_presses()
	if is_host:
		_inputs[local_index][_next_input_frame] = data
	else:
		_send(_host_peer, {"t": "in", "f": _next_input_frame, "i": data})
	_next_input_frame += 1


## Host: pace like offline play (time scale accumulator; hitstop steps every frame), but
## only step when every player's input for the frame has arrived.
func _host_step(world: GameWorld) -> void:
	var due: bool = world.hitstop_ticks > 0
	if not due:
		world._pace_accum += clampf(world.time_scale, 0.0, 1.0)
		due = world._pace_accum >= 1.0
	if not due:
		return
	for buffer: Dictionary in _inputs:
		if not buffer.has(_frame):
			world._pace_accum = minf(world._pace_accum, 1.0)
			return  # still waiting for someone's input: stall
	if world.hitstop_ticks == 0:
		world._pace_accum = minf(world._pace_accum - 1.0, 1.0)
	var all: Array = []
	for buffer: Dictionary in _inputs:
		all.append(buffer[_frame])
		buffer.erase(_frame)
	var frame: Dictionary = {"t": "fr", "f": _frame, "ts": world.time_scale, "i": all}
	_broadcast(frame)
	_apply_frame(world, frame)


## Client: step frames in order as they arrive (a few at once when behind).
func _client_step(world: GameWorld) -> void:
	var steps: int = 1 if _frames.size() <= INPUT_DELAY else MAX_CATCH_UP
	for k: int in steps:
		if not _frames.has(_frame):
			return
		var frame: Dictionary = _frames[_frame]
		_frames.erase(_frame)
		_apply_frame(world, frame)


func _apply_frame(world: GameWorld, frame: Dictionary) -> void:
	world.time_scale = float(frame["ts"])
	var inputs: Array[PlayerInput] = []
	for data: Variant in frame["i"]:
		inputs.append(PlayerInput.from_array(data))
	world.step(inputs)
	_frame += 1
	if _frame % CHECKSUM_EVERY == 0:
		var h: int = world.state_checksum()
		if is_host:
			_sums[_frame] = h
			for f: Variant in _sums.keys():
				if int(f) < _frame - CHECKSUM_EVERY * 10:
					_sums.erase(f)
		else:
			_send(_host_peer, {"t": "sum", "f": _frame, "h": h})
