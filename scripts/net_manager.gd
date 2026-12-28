extends Node

signal status_changed(message: String, is_error: bool)
signal peer_joined(peer_id: int, nickname: String)
signal peer_left(peer_id: int, nickname: String)
signal player_state_received(peer_id: int, state: Dictionary)
signal zombie_batch_received(states: Array)
signal zombie_hit_requested(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool)
signal world_action_received(action: String, index: int)
signal tracer_received(start_pos: Vector3, end_pos: Vector3)
signal shout_received(peer_id: int, origin: Vector3, nickname: String)
signal weather_changed_net(weather_mode: int)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8

var is_online: bool = false
var is_host: bool = false
var local_name: String = "Sobrevivente"
var active_port: int = DEFAULT_PORT
var last_ip: String = "127.0.0.1"
var peer_names: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func get_local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for addr in IP.get_local_addresses():
		if addr.contains(".") and not addr.begins_with("127.") and not addr.begins_with("169.254."):
			out.append(addr)
	if out.is_empty():
		out.append("127.0.0.1")
	return out


func get_connection_summary() -> String:
	if not is_online:
		return "OFFLINE (Single-Player)"
	var count := peer_names.size() + 1
	if is_host:
		return "HOST (%d jog.) • %s:%d" % [count, get_local_ips()[0], active_port]
	return "CLIENTE (%d jog.) • %s:%d" % [count, last_ip, active_port]


func host_game(port: int = DEFAULT_PORT, nickname: String = "Host") -> Error:
	leave_game()
	local_name = nickname.strip_edges()
	if local_name.is_empty():
		local_name = "Host"
	active_port = port

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		status_changed.emit("Falha ao criar sala na porta %d (erro %d)" % [port, err], true)
		return err

	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = true
	peer_names.clear()
	var ip_str := get_local_ips()[0]
	status_changed.emit("Sala criada! Compartilhe o IP: %s:%d" % [ip_str, port], false)
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT, nickname: String = "Sobrevivente") -> Error:
	leave_game()
	local_name = nickname.strip_edges()
	if local_name.is_empty():
		local_name = "Sobrevivente"
	var clean_ip := ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"
	last_ip = clean_ip
	active_port = port

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, port)
	if err != OK:
		status_changed.emit("Falha ao conectar em %s:%d (erro %d)" % [clean_ip, port, err], true)
		return err

	multiplayer.multiplayer_peer = peer
	is_online = true
	is_host = false
	peer_names.clear()
	status_changed.emit("Conectando em %s:%d..." % [clean_ip, port], false)
	return OK


func leave_game() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_online = false
	is_host = false
	peer_names.clear()


func send_player_state(state: Dictionary) -> void:
	if not is_online:
		return
	rpc("_rpc_player_state", state)


func send_zombie_batch(states: Array) -> void:
	if not is_online or not is_host:
		return
	rpc("_rpc_zombie_batch", states)


func send_zombie_hit(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool) -> void:
	if not is_online or is_host:
		return
	rpc_id(1, "_rpc_request_zombie_hit", z_idx, dmg, knock_dir, knock_down, is_crit)


func send_world_action(action: String, index: int = 0) -> void:
	if not is_online:
		return
	rpc("_rpc_world_action", action, index)


func send_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	if not is_online:
		return
	rpc("_rpc_tracer", start_pos, end_pos)


func send_shout(origin: Vector3) -> void:
	if not is_online:
		return
	rpc("_rpc_shout", origin, local_name)


func send_weather_change(mode: int) -> void:
	if not is_online or not is_host:
		return
	rpc("_rpc_weather", mode)


func _on_peer_connected(id: int) -> void:
	rpc_id(id, "_rpc_register_name", local_name)
	status_changed.emit("Novo jogador conectando (#%d)..." % id, false)


func _on_peer_disconnected(id: int) -> void:
	var n: String = str(peer_names.get(id, "Jogador %d" % id))
	peer_names.erase(id)
	peer_left.emit(id, n)
	status_changed.emit("%s saiu da sala." % n, false)


func _on_connected_to_server() -> void:
	status_changed.emit("Conectado à sala %s:%d!" % [last_ip, active_port], false)
	rpc("_rpc_register_name", local_name)


func _on_connection_failed() -> void:
	leave_game()
	status_changed.emit("Não foi possível conectar. Confira o IP e o Wi-Fi!", true)


func _on_server_disconnected() -> void:
	leave_game()
	status_changed.emit("O Host encerrou a sala.", true)


@rpc("any_peer", "reliable")
func _rpc_register_name(nickname: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	var is_new := not peer_names.has(sender)
	peer_names[sender] = nickname
	if is_new:
		peer_joined.emit(sender, nickname)
		status_changed.emit("%s entrou na sobrevivência!" % nickname, false)


@rpc("any_peer", "unreliable_ordered")
func _rpc_player_state(state: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	player_state_received.emit(sender, state)


@rpc("authority", "unreliable_ordered")
func _rpc_zombie_batch(states: Array) -> void:
	if is_host:
		return
	zombie_batch_received.emit(states)


@rpc("any_peer", "reliable")
func _rpc_request_zombie_hit(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool) -> void:
	if not is_host:
		return
	zombie_hit_requested.emit(z_idx, dmg, knock_dir, knock_down, is_crit)


@rpc("any_peer", "reliable")
func _rpc_world_action(action: String, index: int) -> void:
	world_action_received.emit(action, index)


@rpc("any_peer", "unreliable")
func _rpc_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	tracer_received.emit(start_pos, end_pos)


@rpc("any_peer", "reliable")
func _rpc_shout(origin: Vector3, nickname: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	shout_received.emit(sender, origin, nickname)


@rpc("authority", "reliable")
func _rpc_weather(mode: int) -> void:
	if is_host:
		return
	weather_changed_net.emit(mode)
