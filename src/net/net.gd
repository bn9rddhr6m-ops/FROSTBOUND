extends Node
## Autoload "Net": thin wrapper over Godot's MultiplayerAPI.
## Owns only connection lifecycle. Gameplay code talks to `multiplayer` directly
## (RPCs, synchronizers), so swapping ENet for GodotSteam later touches this file only.

signal connection_succeeded
signal connection_failed(reason: String)
signal server_lost

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 3  # host + 3 = 4 players


func _ready() -> void:
	multiplayer.connected_to_server.connect(func() -> void: connection_succeeded.emit())
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host(port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func is_online() -> bool:
	return not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


func _on_connection_failed() -> void:
	leave()
	connection_failed.emit("Не вдалося підключитися до хоста")


func _on_server_disconnected() -> void:
	leave()
	server_lost.emit()
