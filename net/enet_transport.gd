class_name EnetTransport
extends NetTransport
## Direct IP connection (Godot's ENet). Host listens on PORT; join with "ip" or "ip:port".
## Works on LAN and for testing two copies of the game on one PC (join 127.0.0.1). Over the
## internet the host must forward UDP PORT.

const PORT: int = 24567

var _peer: ENetMultiplayerPeer
var _events: Array[Dictionary] = []
var _joined: bool = false


func host() -> void:
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_server(PORT, 4)
	if err != OK:
		_events.append({"type": "error", "text": "Could not host on port %d (%s)." % [PORT, error_string(err)]})
		_peer = null
		return
	_connect_signals()
	_events.append({"type": "hosted", "code": "%s:%d" % [_local_ip(), PORT]})


func join(code: String) -> void:
	var ip: String = code.strip_edges()
	var port: int = PORT
	if ip.count(":") == 1:
		port = ip.get_slice(":", 1).to_int()
		ip = ip.get_slice(":", 0)
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_client(ip, port)
	if err != OK:
		_events.append({"type": "error", "text": "Could not connect to %s:%d (%s)." % [ip, port, error_string(err)]})
		_peer = null
		return
	_connect_signals()


func _connect_signals() -> void:
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.peer_connected.connect(func(id: int) -> void:
		if _peer.get_unique_id() != 1 and id == 1 and not _joined:
			_joined = true
			_events.append({"type": "joined", "host": 1}))
	_peer.peer_disconnected.connect(func(id: int) -> void:
		_events.append({"type": "left", "peer": id}))


func send(peer: int, data: PackedByteArray) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(peer)
	_peer.put_packet(data)


func poll() -> Array[Dictionary]:
	if _peer != null:
		_peer.poll()
		while _peer != null and _peer.get_available_packet_count() > 0:
			var from: int = _peer.get_packet_peer()
			var data: PackedByteArray = _peer.get_packet()
			_events.append({"type": "message", "from": from, "data": data})
		if _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and not _joined \
				and _peer.get_unique_id() != 1:
			_events.append({"type": "error", "text": "Could not reach the host."})
			_peer = null
	var out: Array[Dictionary] = _events.duplicate()
	_events.clear()
	return out


func my_id() -> int:
	return _peer.get_unique_id() if _peer != null else 0


func close() -> void:
	if _peer != null:
		_peer.close()
	_peer = null


static func _local_ip() -> String:
	for address: String in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			return address
	return "127.0.0.1"
