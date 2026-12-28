extends Node

# NetManager v12 — Multiplayer Co-op ENet (LAN Wi-Fi / IP / Radmin / ZeroTier)
# Inclui descoberta automática de salas na LAN via UDP Broadcast (porta 7778),
# chat sincronizado, callouts de rádio, sincronia de veículos, props 3D, snapshot de entrada e ping!

signal status_changed(message: String, is_error: bool)
signal peer_joined(peer_id: int, nickname: String)
signal peer_left(peer_id: int, nickname: String)
signal player_state_received(peer_id: int, state: Dictionary)
signal zombie_batch_received(states: Array)
signal vehicle_batch_received(states: Array)
signal zombie_hit_requested(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool)
signal world_action_received(action: String, index: int)
signal prop_built_received(kind: String, pos: Vector3, extra: int, sender_name: String)
signal world_snapshot_received(snap: Dictionary)
signal tracer_received(start_pos: Vector3, end_pos: Vector3)
signal shout_received(peer_id: int, origin: Vector3, nickname: String)
signal chat_received(peer_id: int, nickname: String, mode: String, message: String, origin: Vector3)
signal weather_changed_net(weather_mode: int)
signal lan_rooms_updated(rooms: Array)

const DEFAULT_PORT: int = 7777
const DISCOVERY_PORT: int = 7778
const MAX_CLIENTS: int = 8

var is_online: bool = false
var is_host: bool = false
var local_name: String = "Sobrevivente"
var active_port: int = DEFAULT_PORT
var last_ip: String = "127.0.0.1"
var peer_names: Dictionary = {}
var peer_stats: Dictionary = {}   # peer_id -> {"hp", "pos", "driving", "bleeding", "ping"}
var pvp_enabled: bool = false
var share_safehouse: bool = true
var last_ping_ms: int = 0

var _udp_broadcaster: PacketPeerUDP = null
var _udp_listener: PacketPeerUDP = null
var _discovered_rooms: Dictionary = {}   # "ip:port" -> {"ip", "port", "host", "players", "ts"}
var _beacon_timer: float = 0.0
var _ping_timer: float = 0.0
var _ping_sent_msec: int = 0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _process(delta: float) -> void:
	# Beacon UDP do Host para amigos acharem a sala na rede Wi-Fi automaticamente!
	if is_online and is_host:
		_beacon_timer += delta
		if _beacon_timer >= 1.5:
			_beacon_timer = 0.0
			_send_lan_beacon()

	# Listener UDP para descobrir salas no menu
	if _udp_listener != null:
		var changed := false
		while _udp_listener.get_available_packet_count() > 0:
			var pkt := _udp_listener.get_packet().get_string_from_utf8()
			var src_ip := _udp_listener.get_packet_ip()
			if pkt.begins_with("MEUCOSIO_ROOM|"):
				var parts := pkt.split("|")
				if parts.size() >= 4:
					var rport := int(parts[1])
					var hname := parts[2]
					var pcnt := int(parts[3])
					var rkey := "%s:%d" % [src_ip, rport]
					_discovered_rooms[rkey] = {
						"ip": src_ip,
						"port": rport,
						"host": hname,
						"players": pcnt,
						"ts": Time.get_ticks_msec(),
					}
					changed = true
		var now := Time.get_ticks_msec()
		for k in _discovered_rooms.keys():
			if now - int(_discovered_rooms[k]["ts"]) > 6500:
				_discovered_rooms.erase(k)
				changed = true
		if changed:
			lan_rooms_updated.emit(_discovered_rooms.values())

	# Ping periódico cliente <-> host
	if is_online and not is_host:
		_ping_timer += delta
		if _ping_timer >= 2.0:
			_ping_timer = 0.0
			_ping_sent_msec = Time.get_ticks_msec()
			rpc_id(1, "_rpc_ping", _ping_sent_msec)


func start_lan_discovery() -> void:
	stop_lan_discovery()
	_discovered_rooms.clear()
	_udp_listener = PacketPeerUDP.new()
	var err := _udp_listener.bind(DISCOVERY_PORT)
	if err != OK:
		_udp_listener = null


func stop_lan_discovery() -> void:
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null


func _send_lan_beacon() -> void:
	if _udp_broadcaster == null:
		_udp_broadcaster = PacketPeerUDP.new()
		_udp_broadcaster.set_broadcast_enabled(true)
	_udp_broadcaster.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	var payload := "MEUCOSIO_ROOM|%d|%s|%d" % [active_port, local_name, peer_names.size() + 1]
	_udp_broadcaster.put_packet(payload.to_utf8_buffer())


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
	var p_txt := " • %dms" % last_ping_ms if last_ping_ms > 0 else ""
	return "CO-OP (%d jog.) • %s:%d%s" % [count, last_ip, active_port, p_txt]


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
	peer_stats.clear()
	var ip_str := get_local_ips()[0]
	status_changed.emit("Sala criada! Compartilhe o IP: %s:%d (ou busca LAN automática)" % [ip_str, port], false)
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
	peer_stats.clear()
	last_ping_ms = 0
	status_changed.emit("Conectando em %s:%d..." % [clean_ip, port], false)
	return OK


func leave_game() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null
	is_online = false
	is_host = false
	peer_names.clear()
	peer_stats.clear()
	last_ping_ms = 0


func send_player_state(state: Dictionary) -> void:
	if not is_online:
		return
	rpc("_rpc_player_state", state)


func send_zombie_batch(states: Array) -> void:
	if not is_online or not is_host:
		return
	rpc("_rpc_zombie_batch", states)


func send_vehicle_batch(states: Array) -> void:
	if not is_online:
		return
	rpc("_rpc_vehicle_batch", states)


func send_zombie_hit(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool) -> void:
	if not is_online or is_host:
		return
	rpc_id(1, "_rpc_request_zombie_hit", z_idx, dmg, knock_dir, knock_down, is_crit)


func send_world_action(action: String, index: int = 0) -> void:
	if not is_online:
		return
	rpc("_rpc_world_action", action, index)


func send_prop_built(kind: String, pos: Vector3, extra: int = 0) -> void:
	if not is_online:
		return
	rpc("_rpc_prop_built", kind, pos, extra, local_name)


func send_world_snapshot_to(peer_id: int, snap: Dictionary) -> void:
	if not is_online or not is_host:
		return
	rpc_id(peer_id, "_rpc_world_snapshot", snap)


func send_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	if not is_online:
		return
	rpc("_rpc_tracer", start_pos, end_pos)


func send_shout(origin: Vector3) -> void:
	if not is_online:
		return
	rpc("_rpc_shout", origin, local_name)


func send_chat(mode: String, message: String, origin: Vector3) -> void:
	if not is_online:
		return
	rpc("_rpc_chat", local_name, mode, message, origin)


func send_weather_change(mode: int) -> void:
	if not is_online or not is_host:
		return
	rpc("_rpc_weather", mode)


func _on_peer_connected(id: int) -> void:
	rpc_id(id, "_rpc_register_name", local_name)
	status_changed.emit("Novo sobrevivente conectando (#%d)..." % id, false)


func _on_peer_disconnected(id: int) -> void:
	var n: String = str(peer_names.get(id, "Jogador %d" % id))
	peer_names.erase(id)
	peer_stats.erase(id)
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
	peer_stats[sender] = {
		"name": str(state.get("name", peer_names.get(sender, "Amigo"))),
		"hp": float(state.get("hp", 100.0)),
		"pos": Vector3(float(state.get("x", 0.0)), float(state.get("y", 0.0)), float(state.get("z", 0.0))),
		"driving": bool(state.get("driving", false)),
		"bleeding": bool(state.get("bleeding", false)),
	}
	player_state_received.emit(sender, state)


@rpc("authority", "unreliable_ordered")
func _rpc_zombie_batch(states: Array) -> void:
	if is_host:
		return
	zombie_batch_received.emit(states)


@rpc("any_peer", "unreliable_ordered")
func _rpc_vehicle_batch(states: Array) -> void:
	vehicle_batch_received.emit(states)


@rpc("any_peer", "reliable")
func _rpc_request_zombie_hit(z_idx: int, dmg: float, knock_dir: Vector3, knock_down: bool, is_crit: bool) -> void:
	if not is_host:
		return
	zombie_hit_requested.emit(z_idx, dmg, knock_dir, knock_down, is_crit)


@rpc("any_peer", "reliable")
func _rpc_world_action(action: String, index: int) -> void:
	world_action_received.emit(action, index)


@rpc("any_peer", "reliable")
func _rpc_prop_built(kind: String, pos: Vector3, extra: int, sender_name: String) -> void:
	prop_built_received.emit(kind, pos, extra, sender_name)


@rpc("authority", "reliable")
func _rpc_world_snapshot(snap: Dictionary) -> void:
	if is_host:
		return
	world_snapshot_received.emit(snap)


@rpc("any_peer", "unreliable")
func _rpc_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	tracer_received.emit(start_pos, end_pos)


@rpc("any_peer", "reliable")
func _rpc_shout(origin: Vector3, nickname: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	shout_received.emit(sender, origin, nickname)


@rpc("any_peer", "reliable")
func _rpc_chat(nickname: String, mode: String, message: String, origin: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	chat_received.emit(sender, nickname, mode, message, origin)


@rpc("authority", "reliable")
func _rpc_weather(mode: int) -> void:
	if is_host:
		return
	weather_changed_net.emit(mode)


@rpc("any_peer", "unreliable")
func _rpc_ping(sent_msec: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	rpc_id(sender, "_rpc_pong", sent_msec)


@rpc("authority", "unreliable")
func _rpc_pong(sent_msec: int) -> void:
	last_ping_ms = maxi(1, Time.get_ticks_msec() - sent_msec)
