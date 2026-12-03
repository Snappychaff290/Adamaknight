extends Node
## Autoload "Net": online play. One player hosts a lobby, others join it by its id
## (a Steam lobby id, or an IP for LAN). Then the host starts a match for everyone.
##
## Netcode: ROLLBACK. Every machine runs the same deterministic GameWorld and paces it
## like offline play. Each frame:
##   - your own input is applied almost immediately (INPUT_DELAY frames, small) and sent
##     to everyone (clients send to the host, which relays it to the other clients);
##   - inputs that haven't arrived yet are PREDICTED (the player keeps doing what they
##     last did; presses aren't repeated);
##   - when a real input arrives that differs from the prediction, the world is restored
##     to the snapshot before that frame (GameWorld.save_state / load_state) and the
##     frames since are re-simulated with the real input, with world signals blocked so
##     effects don't repeat.
## A machine never runs more than MAX_ROLLBACK frames past the inputs it has, and one
## that is ahead of the others waits a frame now and then (time sync). Every
## CHECKSUM_EVERY frames each machine hashes a fully confirmed snapshot; a mismatch with
## the host shows "DESYNC".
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

## Frames between pressing a button and it taking effect (everywhere). Small: rollback
## hides the rest of the latency.
const INPUT_DELAY: int = 2
## Furthest a machine may run ahead of the inputs it has (frames it may have to redo).
const MAX_ROLLBACK: int = 10
const CHECKSUM_EVERY: int = 120
const PING_EVERY_MS: int = 1000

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

## Round-trip time in ms (client: to the host; host: worst client). For the HUD.
var ping_ms: int = 0
## Frames re-simulated by the last rollback (for the HUD).
var rollback_frames: int = 0

# --- Rollback state (per match) ---
## Next frame to simulate.
var _frame: int = 0
## Per player index: frame -> confirmed input array (PlayerInput.to_array()).
var _inputs: Array[Dictionary] = []
## Per player index: newest frame whose input is confirmed (inputs arrive in order).
var _confirmed: Array[int] = []
## frame -> the input arrays actually used to simulate it (predicted or real).
var _used: Dictionary = {}
## frame -> world snapshot taken just BEFORE simulating it.
var _snapshots: Dictionary = {}
## Earliest frame that was simulated with a wrong prediction (-1 = none).
var _rollback_to: int = -1
## Local presses accumulated between produced inputs (so quick taps aren't lost).
var _pending := PlayerInput.new()
## Checksums by frame: our own, and (host) the ones clients sent.
var _sums_local: Dictionary = {}
var _sums_remote: Dictionary = {}
var _next_sum: int = CHECKSUM_EVERY
var _last_ping_ms: int = 0
## Host: peer -> last round trip.
var _peer_ping: Dictionary = {}
## Time sync: frames to wait before another catch-up pause is allowed.
var _sync_cooldown: int = 0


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
			if state != State.IN_MATCH:
				return
			var who: int = int(msg["p"])
			if is_host:
				# Relay to the other clients (not back to the sender).
				var data: PackedByteArray = var_to_bytes(msg)
				for r: Dictionary in roster:
					var peer: int = int(r["peer"])
					if peer != from and peer != _transport.my_id():
						_transport.send(peer, data)
			_receive_input(who, int(msg["f"]), msg["i"])
		"ping":
			_send(from, {"t": "pong", "ms": msg["ms"]})
		"pong":
			var rtt: int = Time.get_ticks_msec() - int(msg["ms"])
			if is_host:
				_peer_ping[from] = rtt
				ping_ms = 0
				for v: Variant in _peer_ping.values():
					ping_ms = maxi(ping_ms, int(v))
			else:
				ping_ms = rtt
		"sum":
			if is_host:
				_sums_remote[int(msg["f"])] = int(msg["h"])
				_compare_sums()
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
	# Rollback reset. The first INPUT_DELAY frames have no input from anyone.
	_frame = 0
	_used.clear()
	_snapshots.clear()
	_rollback_to = -1
	_sums_local.clear()
	_sums_remote.clear()
	_next_sum = CHECKSUM_EVERY
	_pending = PlayerInput.new()
	_inputs.clear()
	_confirmed.clear()
	for i: int in roster.size():
		var buffer: Dictionary = {}
		for f: int in INPUT_DELAY:
			buffer[f] = PlayerInput.new().to_array()
		_inputs.append(buffer)
		_confirmed.append(INPUT_DELAY - 1)
	rollback_frames = 0
	_sync_cooldown = 0
	state = State.IN_MATCH
	GameSession.start_online_match()


## Called by GameWorld._physics_process every physics frame during an online match.
func drive(world: GameWorld) -> void:
	_pump()
	if state != State.IN_MATCH:
		return
	_sample_local(world)
	_ping()
	# Pace exactly like offline play: hitstop steps every frame, otherwise the time-scale
	# accumulator decides (time_scale is simulation state, so everyone paces alike).
	var due: bool = world.hitstop_ticks > 0
	if not due:
		world._pace_accum += clampf(world.time_scale, 0.0, 1.0)
		due = world._pace_accum >= 1.0
	if not due:
		return
	var slowest: int = _slowest_remote()
	if _frame - slowest > MAX_ROLLBACK:
		world._pace_accum = minf(world._pace_accum, 1.0)
		return  # too far ahead of what we know about the others: wait for their inputs
	# Time sync: if we're clearly ahead of the slowest machine, sit out a frame now and
	# then so both run at the same frame (otherwise we'd rollback more and more).
	if _sync_cooldown > 0:
		_sync_cooldown -= 1
	var remote_now: float = float(slowest - INPUT_DELAY) + float(ping_ms) * 0.5 / (1000.0 / 60.0)
	if float(_frame) - remote_now > 2.0 and _sync_cooldown == 0:
		_sync_cooldown = 3
		world._pace_accum = minf(world._pace_accum, 1.0)
		return
	if world.hitstop_ticks == 0:
		world._pace_accum = minf(world._pace_accum - 1.0, 1.0)
	_produce_local_input()
	_do_rollback(world)
	_simulate(world, _frame)
	_frame += 1
	_check_sum()
	_prune(slowest)


## Every physics frame: sample this machine's player and keep its presses until used.
func _sample_local(world: GameWorld) -> void:
	var me: Player = world.get_player(local_index)
	if me == null:
		return
	var sampled: PlayerInput = world.sampler.sample(GameSession.slot_devices[0], me.global_position, world)
	sampled.merge_presses_from(_pending)
	_pending = sampled


## Our input for frame _frame + INPUT_DELAY: store it and send it to everyone.
func _produce_local_input() -> void:
	var f: int = _frame + INPUT_DELAY
	if f <= _confirmed[local_index]:
		return
	var data: Array = _pending.to_array()
	_pending.clear_presses()
	_inputs[local_index][f] = data
	_confirmed[local_index] = f
	var msg: Dictionary = {"t": "in", "p": local_index, "f": f, "i": data}
	if is_host:
		_broadcast(msg)
	else:
		_send(_host_peer, msg)


## A remote player's real input for frame f arrived.
func _receive_input(who: int, f: int, data: Array) -> void:
	if who < 0 or who >= _inputs.size() or who == local_index or f <= _confirmed[who]:
		return
	_inputs[who][f] = data
	_confirmed[who] = f
	if f < _frame and _used.has(f):
		var used: Array = _used[f]
		if used[who] != data:
			_rollback_to = f if _rollback_to < 0 else mini(_rollback_to, f)


## Re-simulate from the first mispredicted frame with the real inputs (no effects).
func _do_rollback(world: GameWorld) -> void:
	rollback_frames = 0
	if _rollback_to < 0:
		return
	var from: int = _rollback_to
	_rollback_to = -1
	if not _snapshots.has(from):
		push_warning("Rollback to frame %d impossible (no snapshot)" % from)
		return
	world.load_state(_snapshots[from])
	world.set_block_signals(true)
	for f: int in range(from, _frame):
		_simulate(world, f)
	world.set_block_signals(false)
	rollback_frames = _frame - from


## Snapshot, then step frame f with real inputs where known, predictions otherwise.
func _simulate(world: GameWorld, f: int) -> void:
	_snapshots[f] = world.save_state()
	var used: Array = []
	var inputs: Array[PlayerInput] = []
	for i: int in _inputs.size():
		var data: Array = _input_for(i, f)
		used.append(data)
		inputs.append(PlayerInput.from_array(data))
	_used[f] = used
	world.step(inputs)


## Real input if we have it; otherwise predict: keep holding what was held, same aim and
## movement, but don't repeat presses.
func _input_for(i: int, f: int) -> Array:
	var buffer: Dictionary = _inputs[i]
	if buffer.has(f):
		return buffer[f]
	var last: Array = (buffer.get(_confirmed[i], PlayerInput.new().to_array()) as Array).duplicate()
	if last.size() >= 9:
		last[8] = 0
	return last


## Newest frame for which EVERY remote player's input is confirmed.
func _slowest_remote() -> int:
	var slowest: int = 1 << 30
	for i: int in _confirmed.size():
		if i != local_index:
			slowest = mini(slowest, _confirmed[i])
	return slowest if slowest != 1 << 30 else _frame


## Desync check: once all inputs before frame _next_sum are confirmed (and no rollback is
## pending), the snapshot of that frame is final on every machine: hash and compare it.
func _check_sum() -> void:
	if _rollback_to >= 0 or _frame <= _next_sum or _slowest_remote() < _next_sum - 1:
		return
	if _snapshots.has(_next_sum):
		var h: int = hash(_snapshots[_next_sum])
		if is_host:
			_sums_local[_next_sum] = h
			_compare_sums()
		else:
			_send(_host_peer, {"t": "sum", "f": _next_sum, "h": h})
	_next_sum += CHECKSUM_EVERY


func _compare_sums() -> void:
	for f: Variant in _sums_remote.keys():
		if _sums_local.has(f):
			if int(_sums_local[f]) != int(_sums_remote[f]):
				_broadcast({"t": "desync", "f": int(f)})
				desync_detected.emit(int(f))
			_sums_remote.erase(f)


## Drop snapshots / used inputs that can't be rolled back to any more.
func _prune(slowest: int) -> void:
	var keep_from: int = mini(slowest + 1, _next_sum)
	for f: Variant in _snapshots.keys():
		if int(f) < keep_from:
			_snapshots.erase(f)
			_used.erase(f)
	for i: int in _inputs.size():
		var buffer: Dictionary = _inputs[i]
		for f: Variant in buffer.keys():
			if int(f) < mini(keep_from, _confirmed[i]) - 1:
				buffer.erase(f)
	for f: Variant in _sums_local.keys():
		if int(f) < _frame - CHECKSUM_EVERY * 10:
			_sums_local.erase(f)


func _ping() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_ping_ms < PING_EVERY_MS:
		return
	_last_ping_ms = now
	if is_host:
		_broadcast({"t": "ping", "ms": now})
	else:
		_send(_host_peer, {"t": "ping", "ms": now})
