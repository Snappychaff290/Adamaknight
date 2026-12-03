class_name SteamTransport
extends NetTransport
## Steam lobbies + Steam Networking Messages (via the GodotSteam add-on). The host creates
## a lobby; its numeric lobby id is the join code. Traffic goes through Steam's relays, so
## nobody needs to port-forward. Uses Valve's test app id 480 until the game has its own.
## Everyone needs Steam running and logged in.
##
## GodotSteam is reached through Engine.get_singleton("Steam") so the game still runs
## (offline / LAN) when the add-on or Steam is missing.

const APP_ID: int = 480
const CHANNEL: int = 0
## Tag on our lobbies (app 480 is shared by every developer testing with it).
const LOBBY_TAG: String = "adamantium"

static var _initialized: bool = false
static var _init_error: String = ""

var _steam: Object
var _lobby_id: int = 0
var _host_id: int = 0
var _events: Array[Dictionary] = []


## Starts Steam once. Returns "" when ready, else a reason it isn't available.
static func ensure_steam() -> String:
	if _initialized:
		return _init_error
	_initialized = true
	if not Engine.has_singleton("Steam"):
		_init_error = "GodotSteam add-on not loaded."
		return _init_error
	OS.set_environment("SteamAppId", str(APP_ID))
	OS.set_environment("SteamGameId", str(APP_ID))
	var steam: Object = Engine.get_singleton("Steam")
	var result: Variant = steam.call("steamInitEx", APP_ID, false)
	var status: int = -1
	if result is Dictionary:
		status = int((result as Dictionary).get("status", -1))
	elif result is bool:
		status = 0 if result else 1
	if status != 0:
		_init_error = "Steam didn't start (is Steam running and logged in?)"
		if result is Dictionary:
			_init_error += " %s" % str((result as Dictionary).get("verbal", ""))
	return _init_error


static func available() -> bool:
	return ensure_steam() == ""


func _init() -> void:
	if not available():
		return
	_steam = Engine.get_singleton("Steam")
	_steam.connect("lobby_created", _on_lobby_created)
	_steam.connect("lobby_joined", _on_lobby_joined)
	_steam.connect("lobby_chat_update", _on_lobby_chat_update)
	_steam.connect("network_messages_session_request", _on_session_request)
	if _steam.has_signal("network_messages_session_failed"):
		_steam.connect("network_messages_session_failed", _on_session_failed)


func host() -> void:
	if _steam == null:
		_events.append({"type": "error", "text": ensure_steam()})
		return
	_steam.call("createLobby", _const("LOBBY_TYPE_PUBLIC", 2), 4)


func join(code: String) -> void:
	if _steam == null:
		_events.append({"type": "error", "text": ensure_steam()})
		return
	var digits: String = code.strip_edges()
	if not digits.is_valid_int():
		_events.append({"type": "error", "text": "A Steam lobby id is a number."})
		return
	_steam.call("joinLobby", digits.to_int())


func send(peer: int, data: PackedByteArray) -> void:
	if _steam == null:
		return
	# Reliable (inputs must all arrive, in order) and NO_NAGLE: send right away instead of
	# batching small messages for a few ms (that batching was pure added input delay).
	var flags: int = _const("NETWORKING_SEND_RELIABLE_NO_NAGLE", 9) | _const("NETWORKING_SEND_AUTORESTART_BROKEN_SESSION", 32)
	_steam.call("sendMessageToUser", peer, data, flags, CHANNEL)


func poll() -> Array[Dictionary]:
	if _steam != null:
		_steam.call("run_callbacks")
		var messages: Variant = _steam.call("receiveMessagesOnChannel", CHANNEL, 128)
		if messages is Array:
			for m: Variant in messages:
				if not (m is Dictionary):
					continue
				var msg: Dictionary = m
				var data: Variant = msg.get("payload", msg.get("data", PackedByteArray()))
				if data is String:
					data = (data as String).to_utf8_buffer()
				_events.append({"type": "message", "from": _sender_id(msg), "data": data})
	var out: Array[Dictionary] = _events.duplicate()
	_events.clear()
	return out


func my_id() -> int:
	return int(_steam.call("getSteamID")) if _steam != null else 0


func display_name(peer: int) -> String:
	if _steam == null:
		return super.display_name(peer)
	if peer == my_id():
		return str(_steam.call("getPersonaName"))
	return str(_steam.call("getFriendPersonaName", peer))


func close() -> void:
	if _steam != null and _lobby_id != 0:
		_steam.call("leaveLobby", _lobby_id)
	_lobby_id = 0


# ---------------------------------------------------------------- Steam callbacks
# Variadic so a different argument count in another GodotSteam version doesn't break them.

func _on_lobby_created(...args: Array) -> void:
	var ok: bool = args.size() >= 2 and int(args[0]) == 1
	if not ok:
		_events.append({"type": "error", "text": "Steam couldn't create the lobby (%s)." % str(args)})
		return
	_lobby_id = int(args[1])
	_host_id = my_id()
	_steam.call("setLobbyData", _lobby_id, "game", LOBBY_TAG)
	_steam.call("setLobbyJoinable", _lobby_id, true)
	_events.append({"type": "hosted", "code": str(_lobby_id)})


func _on_lobby_joined(...args: Array) -> void:
	if args.is_empty():
		return
	var lobby: int = int(args[0])
	var response: int = int(args[args.size() - 1])
	if response != _const("CHAT_ROOM_ENTER_RESPONSE_SUCCESS", 1):
		_events.append({"type": "error", "text": "Couldn't join that lobby (response %d)." % response})
		return
	_lobby_id = lobby
	var owner: int = int(_steam.call("getLobbyOwner", lobby))
	if owner == my_id():
		return  # our own lobby (the host also gets this callback)
	var tag: String = str(_steam.call("getLobbyData", lobby, "game"))
	if tag != LOBBY_TAG:
		_events.append({"type": "error", "text": "That lobby isn't an adamantium lobby."})
		_steam.call("leaveLobby", lobby)
		_lobby_id = 0
		return
	_host_id = owner
	_events.append({"type": "joined", "host": owner})


func _on_lobby_chat_update(...args: Array) -> void:
	if args.size() < 4:
		return
	var changed: int = int(args[1])
	var state: int = int(args[3])
	if state != _const("CHAT_MEMBER_STATE_CHANGE_ENTERED", 1):
		_events.append({"type": "left", "peer": changed})


func _on_session_request(...args: Array) -> void:
	if args.is_empty():
		return
	_steam.call("acceptSessionWithUser", _to_id(args[0]))


func _on_session_failed(...args: Array) -> void:
	push_warning("Steam networking session failed: %s" % str(args))


# ---------------------------------------------------------------- helpers

func _sender_id(msg: Dictionary) -> int:
	for key: String in ["identity", "remote_steam_id", "steam_id", "sender"]:
		if msg.has(key):
			return _to_id(msg[key])
	return 0


## Steam ids come as ints, or as identity strings like "steam:7656..." in some versions.
static func _to_id(value: Variant) -> int:
	if value is int:
		return value
	var text: String = str(value)
	if text.contains(":"):
		text = text.get_slice(":", text.get_slice_count(":") - 1)
	return text.to_int()


static func _const(constant: String, fallback: int) -> int:
	if ClassDB.class_has_integer_constant("Steam", constant):
		return ClassDB.class_get_integer_constant("Steam", constant)
	return fallback
