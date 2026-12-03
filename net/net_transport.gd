class_name NetTransport
extends RefCounted
## How machines talk: reliable, ordered byte messages between peers, identified by an
## integer peer id. Implementations: SteamTransport (Steam lobbies + Steam relays, join by
## lobby id) and EnetTransport (direct IP, for LAN / local testing).
##
## poll() returns events as Dictionaries:
##   {"type": "hosted", "code": String}        lobby is up; `code` is what others type to join
##   {"type": "joined", "host": int}           we joined; `host` is the host's peer id
##   {"type": "message", "from": int, "data": PackedByteArray}
##   {"type": "left", "peer": int}             a peer disconnected / left
##   {"type": "error", "text": String}

func host() -> void:
	pass


func join(_code: String) -> void:
	pass


func send(_peer: int, _data: PackedByteArray) -> void:
	pass


func poll() -> Array[Dictionary]:
	return []


func my_id() -> int:
	return 0


func display_name(peer: int) -> String:
	return "Player %d" % peer


func close() -> void:
	pass
