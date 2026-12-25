extends Node
## Dual-transport multiplayer manager: Steam Lobby/P2P + ENet LAN/Localhost with UDP discovery.
## Supports 2-8 players and modular Scheme C cosmetics. Autoload script (no class_name).

const DEFAULT_PORT: int = 27680
const LAN_DISCOVERY_PORT: int = 27489
const MAX_PACKET_BYTES: int = 65536
const MAX_PLAYERS: int = 8
const MIN_PLAYERS: int = 2
const DISCOVERY_PING: String = "TRAP_TOY_DASH_PING"
const DISCOVERY_PONG_PREFIX: String = "TRAP_TOY_DASH_PONG:"

const TRANSPORT_NONE: String = "NONE"
const TRANSPORT_ENET: String = "ENET"
const TRANSPORT_STEAM: String = "STEAM"

const DEFAULT_ROOM_SETTINGS: Dictionary = {
	"player_count": 4,
	"fill_ai": true,
	"course_id": "sky_dash",
	"heats_count": 3,
	"twists_enabled": true,
}

const PALETTE_HEX: Array[String] = [
	"#FF4F87", "#18A0FB", "#22C55E", "#FF7A1A",
	"#7C3AED", "#FACC15", "#EC4899", "#263B59",
]
const ZODIAC_HEADS: Array[String] = [
	"dragon", "tiger", "rabbit", "ox", "rooster", "pig",
]
const BACK_ACCESSORIES: Array[String] = [
	"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
	"rooster_wings", "pig_tail", "windup_key",
]
const AI_NAMES: Array[String] = [
	"小龍", "小虎", "兔寶", "牛頓", "金雞", "粉豬", "發條", "方塊",
]

signal room_state_changed()
signal peer_joined(peer_key: String, info: Dictionary)
signal peer_left(peer_key: String)
signal message_received(sender_key: String, msg: Dictionary)
signal lan_rooms_updated(rooms: Array)
signal steam_rooms_updated(rooms: Array)
signal connection_failed(reason: String)
signal disconnected(reason: String)

var transport: String = TRANSPORT_NONE
var is_host: bool = false
var in_room: bool = false
var room_name: String = ""
var room_port: int = DEFAULT_PORT
var steam_lobby_id: int = 0
var local_peer_key: String = ""
var host_peer_key: String = ""
var connected_peers: Dictionary = {}
var room_roster: Array[Dictionary] = []
var room_settings: Dictionary = {}
var local_profile: Dictionary = {
	"name": "玩具跑者",
	"head": "dragon",
	"back": "windup_key",
	"color_idx": 0,
}

var _enet_peer: ENetMultiplayerPeer = null
var _enet_connected: bool = false
var _enet_connect_timeout: float = 0.0
var _udp_host_socket: PacketPeerUDP = null
var _udp_discover_socket: PacketPeerUDP = null
var _discovering: bool = false
var _discover_timer: float = 0.0
var _discovered_lan_rooms: Dictionary = {}
var _steam_rooms_cache: Array = []
var _pending_steam_room_name: String = ""
var _pending_steam_join_hello: bool = false
var _next_player_seq: int = 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	room_settings = DEFAULT_ROOM_SETTINGS.duplicate(true)
	_sync_profile_from_settings()

	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm != null:
		if sm.has_signal("lobby_created"):
			sm.connect("lobby_created", Callable(self, "_on_steam_lobby_created"))
		if sm.has_signal("lobby_joined"):
			sm.connect("lobby_joined", Callable(self, "_on_steam_lobby_joined"))
		if sm.has_signal("lobby_list_received"):
			sm.connect("lobby_list_received", Callable(self, "_on_steam_lobby_list"))
		if sm.has_signal("lobby_members_updated"):
			sm.connect("lobby_members_updated", Callable(self, "_on_steam_lobby_members_updated"))
		if sm.has_signal("p2p_packet_received"):
			sm.connect("p2p_packet_received", Callable(self, "_on_steam_p2p_packet"))

	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null and setm.has_signal("settings_changed"):
		setm.connect("settings_changed", Callable(self, "_on_settings_changed"))


func _exit_tree() -> void:
	stop_room_discovery()
	leave_room(true)


func _loc(key: String, args: Dictionary = {}) -> String:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("t"):
		return str(loc_node.call("t", key, args))
	return key


func _on_settings_changed(_s: Dictionary) -> void:
	_sync_profile_from_settings()


func _sync_profile_from_settings() -> void:
	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null:
		if setm.has_method("get_effective_nickname"):
			local_profile["name"] = str(setm.call("get_effective_nickname"))
		if setm.has_method("get_cosmetic_loadout"):
			var loadout_v: Variant = setm.call("get_cosmetic_loadout")
			if typeof(loadout_v) == TYPE_DICTIONARY:
				var loadout: Dictionary = loadout_v as Dictionary
				var h: String = str(loadout.get("head", "dragon"))
				var b: String = str(loadout.get("back", "windup_key"))
				var c: int = clampi(int(loadout.get("color_idx", 0)), 0, PALETTE_HEX.size() - 1)
				local_profile["head"] = h if ZODIAC_HEADS.has(h) else "dragon"
				local_profile["back"] = b if BACK_ACCESSORIES.has(b) else "windup_key"
				local_profile["color_idx"] = c
		return
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm != null and sm.has_method("get_persona_name"):
		local_profile["name"] = str(sm.call("get_persona_name"))
	else:
		local_profile["name"] = _loc("common.default_nick")


func is_online() -> bool:
	return in_room and transport != TRANSPORT_NONE


func is_authority() -> bool:
	return not is_online() or is_host


func get_local_player_id() -> String:
	for entry: Dictionary in room_roster:
		if str(entry.get("peer_key", "")) == local_peer_key:
			return str(entry.get("id", ""))
	return ""


func get_local_connect_string() -> String:
	if transport == TRANSPORT_STEAM and steam_lobby_id > 0:
		return _loc("lobby.steam_room_fmt", {"id": steam_lobby_id})
	if transport == TRANSPORT_ENET:
		return "%s:%d" % [_pick_lan_ipv4(), room_port]
	return ""


func _pick_lan_ipv4() -> String:
	var addrs: PackedStringArray = IP.get_local_addresses()
	for a: String in addrs:
		if a.find(":") >= 0 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
	return "127.0.0.1"


func host_enet_room(room_title: String = "", port: int = DEFAULT_PORT) -> Dictionary:
	leave_room(true)
	_sync_profile_from_settings()

	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var bound_port: int = -1
	for attempt: int in range(9):
		var cand: int = port + attempt
		if peer.create_server(cand, MAX_PLAYERS) == OK:
			bound_port = cand
			break
	if bound_port < 0:
		var msg: String = _loc("lobby.err_bind_port", {"start": port, "end": port + 8})
		connection_failed.emit(msg)
		return {"ok": false, "error": msg}

	_enet_peer = peer
	_enet_peer.peer_connected.connect(_on_enet_peer_connected)
	_enet_peer.peer_disconnected.connect(_on_enet_peer_disconnected)
	_enet_connected = true

	transport = TRANSPORT_ENET
	is_host = true
	in_room = true
	room_port = bound_port
	var default_nick: String = str(local_profile.get("name", _loc("common.default_nick")))
	var trimmed_title: String = room_title.strip_edges()
	room_name = trimmed_title if not trimmed_title.is_empty() else _loc("lobby.default_room_fmt", {"name": default_nick})
	local_peer_key = "enet-1"
	host_peer_key = local_peer_key
	connected_peers.clear()
	room_roster.clear()
	_next_player_seq = 1
	room_settings = DEFAULT_ROOM_SETTINGS.duplicate(true)

	_add_roster_member(local_peer_key, local_profile, true)
	_start_udp_host_responder()
	stop_room_discovery()
	room_state_changed.emit()
	return {"ok": true, "port": bound_port, "address": get_local_connect_string()}


func join_enet_room(address: String, port: int = DEFAULT_PORT) -> Dictionary:
	leave_room(true)
	_sync_profile_from_settings()

	var clean_addr: String = address.strip_edges()
	var target_port: int = port
	if clean_addr.find(":") > 0:
		var parts: PackedStringArray = clean_addr.split(":", false)
		clean_addr = parts[0].strip_edges()
		if parts.size() >= 2 and parts[1].is_valid_int():
			target_port = parts[1].to_int()
	if clean_addr.is_empty():
		clean_addr = "127.0.0.1"
	target_port = clampi(target_port, 1024, 65535)

	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(clean_addr, target_port)
	if err != OK:
		var emsg: String = _loc("lobby.err_connect", {"addr": clean_addr, "port": target_port})
		connection_failed.emit(emsg)
		return {"ok": false, "error": emsg}

	_enet_peer = peer
	_enet_peer.peer_connected.connect(_on_enet_peer_connected)
	_enet_peer.peer_disconnected.connect(_on_enet_peer_disconnected)
	_enet_connected = false
	_enet_connect_timeout = 8.0

	transport = TRANSPORT_ENET
	is_host = false
	in_room = true
	room_port = target_port
	room_name = _loc("lobby.connecting_fmt", {"addr": clean_addr, "port": target_port})
	local_peer_key = "enet-%d" % _enet_peer.get_unique_id()
	host_peer_key = "enet-1"
	connected_peers.clear()
	room_roster.clear()
	stop_room_discovery()
	room_state_changed.emit()
	return {"ok": true, "address": "%s:%d" % [clean_addr, target_port]}


func host_lan_room(room_title: String = "", port: int = DEFAULT_PORT) -> Dictionary:
	return host_enet_room(room_title, port)


func join_lan_room(address: String, port: int = DEFAULT_PORT) -> Dictionary:
	return join_enet_room(address, port)


func host_steam_room(room_title: String = "", max_players: int = 4, lobby_type: int = 1) -> Dictionary:
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm == null or not bool(sm.call("is_steam_active")):
		var msg: String = _loc("lobby.err_steam_offline")
		connection_failed.emit(msg)
		return {"ok": false, "error": msg}

	leave_room(true)
	_sync_profile_from_settings()
	var default_nick: String = str(local_profile.get("name", _loc("common.default_nick")))
	var trimmed_title: String = room_title.strip_edges()
	_pending_steam_room_name = trimmed_title if not trimmed_title.is_empty() else _loc("lobby.default_room_fmt", {"name": default_nick})
	transport = TRANSPORT_STEAM
	is_host = true
	in_room = true
	room_name = _pending_steam_room_name
	room_settings = DEFAULT_ROOM_SETTINGS.duplicate(true)
	var clamped_max: int = clampi(max_players, MIN_PLAYERS, MAX_PLAYERS)
	room_settings["player_count"] = clamped_max
	local_peer_key = "steam-%d" % int(sm.call("get_steam_id"))
	host_peer_key = local_peer_key
	connected_peers.clear()
	room_roster.clear()
	_next_player_seq = 1
	_add_roster_member(local_peer_key, local_profile, true)
	sm.call("create_lobby", clamped_max, lobby_type, _pending_steam_room_name)
	stop_room_discovery()
	room_state_changed.emit()
	return {"ok": true}


func join_steam_room(lobby_id: int) -> Dictionary:
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm == null or not bool(sm.call("is_steam_active")):
		var msg: String = _loc("lobby.err_steam_offline")
		connection_failed.emit(msg)
		return {"ok": false, "error": msg}
	if lobby_id <= 0:
		return {"ok": false, "error": _loc("lobby.err_invalid_lobby")}

	leave_room(true)
	_sync_profile_from_settings()
	transport = TRANSPORT_STEAM
	is_host = false
	in_room = true
	steam_lobby_id = lobby_id
	local_peer_key = "steam-%d" % int(sm.call("get_steam_id"))
	connected_peers.clear()
	room_roster.clear()
	_pending_steam_join_hello = true
	sm.call("join_lobby", lobby_id)
	stop_room_discovery()
	room_state_changed.emit()
	return {"ok": true}


func leave_room(silent: bool = false) -> void:
	if in_room and not silent:
		if is_host:
			broadcast({"type": "ROOM_CLOSED", "reason": _loc("lobby.room_closed")})
		else:
			send_to_host({"type": "LEAVE"})

	_close_udp_host()
	if _enet_peer != null:
		_enet_peer.close()
		_enet_peer = null
	_enet_connected = false
	_enet_connect_timeout = 0.0

	if transport == TRANSPORT_STEAM and steam_lobby_id > 0:
		var sm: Node = get_node_or_null("/root/SteamManager")
		if sm != null and sm.has_method("leave_lobby"):
			sm.call("leave_lobby")

	transport = TRANSPORT_NONE
	is_host = false
	in_room = false
	room_name = ""
	steam_lobby_id = 0
	local_peer_key = ""
	host_peer_key = ""
	_pending_steam_join_hello = false
	connected_peers.clear()
	room_roster.clear()

	if not silent:
		room_state_changed.emit()


func start_room_discovery() -> void:
	_discovering = true
	_discover_timer = 0.0
	_discovered_lan_rooms.clear()
	if _udp_discover_socket == null:
		_udp_discover_socket = PacketPeerUDP.new()
		_udp_discover_socket.set_broadcast_enabled(true)
		_udp_discover_socket.bind(0)
	_send_discovery_ping()
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm != null and bool(sm.call("is_steam_active")):
		sm.call("request_lobby_list")


func stop_room_discovery() -> void:
	_discovering = false
	if _udp_discover_socket != null:
		_udp_discover_socket.close()
		_udp_discover_socket = null


func refresh_room_discovery() -> void:
	_discovered_lan_rooms.clear()
	lan_rooms_updated.emit([])
	if _udp_discover_socket == null:
		start_room_discovery()
		return
	_send_discovery_ping()
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm != null and bool(sm.call("is_steam_active")):
		sm.call("request_lobby_list")


func update_local_cosmetic(head_id: String, back_id: String, color_idx: int) -> void:
	var valid_head: String = head_id if ZODIAC_HEADS.has(head_id) else str(local_profile.get("head", "dragon"))
	var valid_back: String = back_id if BACK_ACCESSORIES.has(back_id) else str(local_profile.get("back", "windup_key"))
	var clamped_color: int = clampi(color_idx, 0, PALETTE_HEX.size() - 1)

	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null and setm.has_method("apply_partial"):
		setm.call("apply_partial", {
			"cosmetic_head": valid_head,
			"cosmetic_back": valid_back,
			"cosmetic_color_idx": clamped_color,
		}, true)

	update_local_profile({
		"head": valid_head,
		"back": valid_back,
		"color_idx": clamped_color,
	})


func update_local_profile(partial: Dictionary) -> void:
	for k: String in ["name", "head", "back", "color_idx"]:
		if partial.has(k):
			local_profile[k] = partial.get(k)
	if partial.has("name"):
		var clean_name: String = str(partial.get("name", _loc("common.default_nick"))).strip_edges().substr(0, 18)
		local_profile["name"] = clean_name if not clean_name.is_empty() else _loc("common.default_nick")
	if partial.has("head"):
		var h: String = str(partial.get("head", "dragon"))
		local_profile["head"] = h if ZODIAC_HEADS.has(h) else "dragon"
	if partial.has("back"):
		var b: String = str(partial.get("back", "windup_key"))
		local_profile["back"] = b if BACK_ACCESSORIES.has(b) else "windup_key"
	if partial.has("color_idx"):
		local_profile["color_idx"] = clampi(int(partial.get("color_idx", 0)), 0, PALETTE_HEX.size() - 1)

	if not in_room:
		return
	if is_host:
		for entry: Dictionary in room_roster:
			if str(entry.get("peer_key", "")) == local_peer_key:
				entry["name"] = str(local_profile.get("name", _loc("common.default_nick")))
				entry["head"] = str(local_profile.get("head", "dragon"))
				entry["back"] = str(local_profile.get("back", "windup_key"))
				entry["color_idx"] = clampi(int(local_profile.get("color_idx", 0)), 0, PALETTE_HEX.size() - 1)
				break
		_broadcast_roster_sync()
	else:
		send_to_host({"type": "PROFILE_UPDATE", "profile": local_profile.duplicate(true)})


func toggle_local_ready() -> void:
	if not in_room:
		return
	if is_host:
		for entry: Dictionary in room_roster:
			if str(entry.get("peer_key", "")) == local_peer_key:
				entry["ready"] = not bool(entry.get("ready", true))
				break
		_broadcast_roster_sync()
	else:
		send_to_host({"type": "TOGGLE_READY"})


func update_room_settings(partial: Dictionary) -> void:
	if not is_authority():
		return
	for k_var: Variant in partial.keys():
		var k: String = str(k_var)
		room_settings[k] = partial.get(k_var)
	room_settings["player_count"] = clampi(int(room_settings.get("player_count", 4)), MIN_PLAYERS, MAX_PLAYERS)
	room_settings["heats_count"] = clampi(int(room_settings.get("heats_count", 3)), 1, 5)
	room_settings["fill_ai"] = bool(room_settings.get("fill_ai", true))
	room_settings["twists_enabled"] = bool(room_settings.get("twists_enabled", true))
	if str(room_settings.get("course_id", "")).strip_edges().is_empty():
		room_settings["course_id"] = "sky_dash"
	if in_room and is_host:
		_broadcast_roster_sync()
	else:
		room_state_changed.emit()


func build_match_players_array() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var used_colors: Dictionary = {}
	var used_names: Dictionary = {}

	for i: int in range(room_roster.size()):
		var entry: Dictionary = room_roster[i]
		var c_idx: int = clampi(int(entry.get("color_idx", i)), 0, PALETTE_HEX.size() - 1)
		while used_colors.has(c_idx) and used_colors.size() < PALETTE_HEX.size():
			c_idx = (c_idx + 1) % PALETTE_HEX.size()
		used_colors[c_idx] = true
		var pname: String = str(entry.get("name", _loc("common.default_nick")))
		used_names[pname] = true
		var hex: String = PALETTE_HEX[c_idx]
		var head_id: String = str(entry.get("head", ZODIAC_HEADS[i % ZODIAC_HEADS.size()]))
		if not ZODIAC_HEADS.has(head_id):
			head_id = ZODIAC_HEADS[i % ZODIAC_HEADS.size()]
		var back_id: String = str(entry.get("back", "windup_key"))
		if not BACK_ACCESSORIES.has(back_id):
			back_id = "windup_key"
		out.append({
			"id": str(entry.get("id", "p-%d" % (i + 1))),
			"peer_key": str(entry.get("peer_key", "")),
			"name": pname,
			"color": Color.from_string(hex, Color("#FF4F87")),
			"color_hex": hex,
			"color_idx": c_idx,
			"is_human": true,
			"head": head_id,
			"back": back_id,
			"cosmetics": {
				"head": head_id,
				"face": "cheerful",
				"torso_color": hex,
				"back": back_id,
				"ko_fx": "toy_burst",
				"emote": "wave",
			},
			"score": 0,
		})

	var target_total: int = clampi(int(room_settings.get("player_count", 4)), MIN_PLAYERS, MAX_PLAYERS)
	var fill_ai: bool = bool(room_settings.get("fill_ai", true))
	if fill_ai or out.size() < MIN_PLAYERS:
		var ai_idx: int = 0
		var color_cursor: int = 0
		while out.size() < maxi(MIN_PLAYERS, target_total) and ai_idx < AI_NAMES.size():
			var ai_name: String = AI_NAMES[ai_idx]
			ai_idx += 1
			if used_names.has(ai_name):
				ai_name = "%s%d" % [ai_name, ai_idx]
			while used_colors.has(color_cursor) and used_colors.size() < PALETTE_HEX.size():
				color_cursor = (color_cursor + 1) % PALETTE_HEX.size()
			used_colors[color_cursor] = true
			var hex2: String = PALETTE_HEX[color_cursor]
			var seq: int = out.size()
			var ai_head: String = ZODIAC_HEADS[seq % ZODIAC_HEADS.size()]
			var ai_back: String = BACK_ACCESSORIES[seq % BACK_ACCESSORIES.size()]
			out.append({
				"id": "ai-%d" % ai_idx,
				"peer_key": "",
				"name": ai_name,
				"color": Color.from_string(hex2, Color("#18A0FB")),
				"color_hex": hex2,
				"color_idx": color_cursor,
				"is_human": false,
				"head": ai_head,
				"back": ai_back,
				"cosmetics": {
					"head": ai_head,
					"face": "cheerful",
					"torso_color": hex2,
					"back": ai_back,
					"ko_fx": "toy_burst",
					"emote": "wave",
				},
				"score": 0,
			})
	return out


func send_game_message(msg: Dictionary, reliable: bool = true) -> void:
	if not in_room:
		return
	if is_host:
		broadcast(msg, reliable)
	else:
		send_to_host(msg, reliable)


func send_to_host(msg: Dictionary, reliable: bool = true) -> void:
	if not in_room or is_host or host_peer_key.is_empty():
		return
	send_to_peer(host_peer_key, msg, reliable)


func send_to_peer(peer_key: String, msg: Dictionary, reliable: bool = true) -> void:
	if not in_room or peer_key.is_empty():
		return
	var payload: PackedByteArray = JSON.stringify(msg).to_utf8_buffer()
	if payload.is_empty() or payload.size() > MAX_PACKET_BYTES:
		return

	if transport == TRANSPORT_ENET and _enet_peer != null:
		var numeric_id: int = _parse_enet_id(peer_key)
		if numeric_id <= 0:
			return
		_enet_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		_enet_peer.set_target_peer(numeric_id)
		_enet_peer.put_packet(payload)
	elif transport == TRANSPORT_STEAM:
		var steam_id: int = _parse_steam_id(peer_key)
		if steam_id <= 0:
			return
		var sm: Node = get_node_or_null("/root/SteamManager")
		if sm != null and sm.has_method("send_p2p_packet"):
			sm.call("send_p2p_packet", steam_id, payload, 2 if reliable else 1)


func broadcast(msg: Dictionary, reliable: bool = true, exclude_peer_key: String = "") -> void:
	if not in_room:
		return
	for pk_var: Variant in connected_peers.keys():
		var pk: String = str(pk_var)
		if pk == exclude_peer_key or pk == local_peer_key:
			continue
		send_to_peer(pk, msg, reliable)


func _process(delta: float) -> void:
	_poll_enet(delta)
	_poll_udp_host()
	_poll_udp_discovery(delta)


func _poll_enet(delta: float) -> void:
	if transport != TRANSPORT_ENET or _enet_peer == null:
		return
	_enet_peer.poll()

	var status: MultiplayerPeer.ConnectionStatus = _enet_peer.get_connection_status()
	if not is_host and not _enet_connected:
		if status == MultiplayerPeer.CONNECTION_CONNECTED:
			_enet_connected = true
			local_peer_key = "enet-%d" % _enet_peer.get_unique_id()
			connected_peers[host_peer_key] = {"peer_id": 1}
			send_to_host({"type": "HELLO", "profile": local_profile.duplicate(true)})
		elif status == MultiplayerPeer.CONNECTION_DISCONNECTED:
			leave_room(true)
			connection_failed.emit(_loc("lobby.err_connect_host"))
			room_state_changed.emit()
			return
		else:
			_enet_connect_timeout -= delta
			if _enet_connect_timeout <= 0.0:
				leave_room(true)
				connection_failed.emit(_loc("lobby.err_timeout"))
				room_state_changed.emit()
				return
	elif not is_host and _enet_connected and status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		leave_room(true)
		disconnected.emit(_loc("lobby.err_disconnected"))
		room_state_changed.emit()
		return

	var guard: int = 0
	while _enet_peer != null and _enet_peer.get_available_packet_count() > 0 and guard < 64:
		guard += 1
		var sender_id: int = _enet_peer.get_packet_peer()
		var data: PackedByteArray = _enet_peer.get_packet()
		if data.is_empty():
			continue
		_handle_incoming_packet("enet-%d" % sender_id, data)


func _on_enet_peer_connected(peer_id: int) -> void:
	var pk: String = "enet-%d" % peer_id
	connected_peers[pk] = {"peer_id": peer_id}
	if is_host:
		peer_joined.emit(pk, connected_peers[pk] as Dictionary)


func _on_enet_peer_disconnected(peer_id: int) -> void:
	var pk: String = "enet-%d" % peer_id
	connected_peers.erase(pk)
	if is_host:
		_remove_roster_member(pk)
		_broadcast_roster_sync()
		peer_left.emit(pk)
	elif pk == host_peer_key:
		leave_room(true)
		disconnected.emit(_loc("lobby.err_host_left"))
		room_state_changed.emit()


func _on_steam_lobby_created(lobby_id: int) -> void:
	if transport != TRANSPORT_STEAM or not is_host:
		return
	if lobby_id <= 0:
		leave_room(true)
		connection_failed.emit(_loc("lobby.err_steam_create"))
		room_state_changed.emit()
		return
	steam_lobby_id = lobby_id
	room_name = _pending_steam_room_name
	room_state_changed.emit()


func _on_steam_lobby_joined(lobby_id: int) -> void:
	if transport != TRANSPORT_STEAM:
		return
	if lobby_id <= 0:
		leave_room(true)
		connection_failed.emit(_loc("lobby.err_steam_join"))
		room_state_changed.emit()
		return
	steam_lobby_id = lobby_id
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm != null and not is_host:
		var owner_id: int = int(sm.call("get_lobby_owner", lobby_id))
		if owner_id > 0:
			host_peer_key = "steam-%d" % owner_id
			connected_peers[host_peer_key] = {"steam_id": owner_id}
			if _pending_steam_join_hello:
				_pending_steam_join_hello = false
				send_to_host({"type": "HELLO", "profile": local_profile.duplicate(true)})
	room_state_changed.emit()


func _on_steam_lobby_list(lobbies: Array) -> void:
	_steam_rooms_cache = lobbies.duplicate(true)
	steam_rooms_updated.emit(_steam_rooms_cache)


func _on_steam_lobby_members_updated(lobby_id: int) -> void:
	if transport != TRANSPORT_STEAM or lobby_id != steam_lobby_id or not is_host:
		return
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm == null:
		return
	var members_var: Variant = sm.call("get_lobby_members", lobby_id)
	if typeof(members_var) != TYPE_ARRAY:
		return
	var members: Array = members_var as Array
	var alive_keys: Dictionary = {}
	for m_var: Variant in members:
		if typeof(m_var) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = m_var as Dictionary
		var sid: int = int(m.get("steam_id", 0))
		if sid <= 0:
			continue
		var pk: String = "steam-%d" % sid
		alive_keys[pk] = true
		if pk != local_peer_key and not connected_peers.has(pk):
			connected_peers[pk] = {"steam_id": sid, "name": str(m.get("name", ""))}
	for existing_pk: Variant in connected_peers.keys():
		var epk: String = str(existing_pk)
		if not alive_keys.has(epk):
			connected_peers.erase(epk)
			_remove_roster_member(epk)
			_broadcast_roster_sync()
			peer_left.emit(epk)


func _on_steam_p2p_packet(sender_id: int, data: PackedByteArray) -> void:
	if transport != TRANSPORT_STEAM or sender_id <= 0:
		return
	var pk: String = "steam-%d" % sender_id
	if not connected_peers.has(pk):
		connected_peers[pk] = {"steam_id": sender_id}
	_handle_incoming_packet(pk, data)


func _handle_incoming_packet(sender_key: String, data: PackedByteArray) -> void:
	var txt: String = data.get_string_from_utf8()
	var parsed: JSON = JSON.new()
	if parsed.parse(txt) != OK or typeof(parsed.data) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed.data as Dictionary
	var mtype: String = str(msg.get("type", ""))

	match mtype:
		"HELLO":
			if is_host:
				var prof_v: Variant = msg.get("profile", {})
				var prof: Dictionary = prof_v as Dictionary if typeof(prof_v) == TYPE_DICTIONARY else {}
				_add_roster_member(sender_key, prof, false)
				_broadcast_roster_sync()
				peer_joined.emit(sender_key, prof)
				return
		"PROFILE_UPDATE":
			if is_host:
				var prof2_v: Variant = msg.get("profile", {})
				var prof2: Dictionary = prof2_v as Dictionary if typeof(prof2_v) == TYPE_DICTIONARY else {}
				for entry: Dictionary in room_roster:
					if str(entry.get("peer_key", "")) == sender_key:
						if prof2.has("name"):
							var nm: String = str(prof2.get("name", "")).strip_edges().substr(0, 18)
							if not nm.is_empty():
								entry["name"] = nm
						if prof2.has("head"):
							var h2: String = str(prof2.get("head", "dragon"))
							if ZODIAC_HEADS.has(h2):
								entry["head"] = h2
						if prof2.has("back"):
							var b2: String = str(prof2.get("back", "windup_key"))
							if BACK_ACCESSORIES.has(b2):
								entry["back"] = b2
						if prof2.has("color_idx"):
							entry["color_idx"] = clampi(int(prof2.get("color_idx", 0)), 0, PALETTE_HEX.size() - 1)
						break
				_broadcast_roster_sync()
				return
		"TOGGLE_READY":
			if is_host:
				for entry: Dictionary in room_roster:
					if str(entry.get("peer_key", "")) == sender_key:
						entry["ready"] = not bool(entry.get("ready", false))
						break
				_broadcast_roster_sync()
				return
		"LEAVE":
			if is_host:
				connected_peers.erase(sender_key)
				_remove_roster_member(sender_key)
				_broadcast_roster_sync()
				peer_left.emit(sender_key)
				return
		"ROOM_CLOSED":
			if not is_host:
				var reason: String = str(msg.get("reason", _loc("lobby.room_closed")))
				leave_room(true)
				disconnected.emit(reason)
				room_state_changed.emit()
				return
		"ROSTER_SYNC":
			if not is_host:
				room_name = str(msg.get("room_name", room_name))
				var raw_roster_v: Variant = msg.get("roster", [])
				room_roster.clear()
				if typeof(raw_roster_v) == TYPE_ARRAY:
					var raw_roster: Array = raw_roster_v as Array
					for item_v: Variant in raw_roster:
						if typeof(item_v) == TYPE_DICTIONARY:
							room_roster.append((item_v as Dictionary).duplicate(true))
				var rcfg: Variant = msg.get("settings", {})
				if typeof(rcfg) == TYPE_DICTIONARY:
					room_settings = (rcfg as Dictionary).duplicate(true)
				room_state_changed.emit()
				return

	message_received.emit(sender_key, msg)


func _add_roster_member(peer_key: String, profile: Dictionary, is_member_host: bool) -> void:
	for entry: Dictionary in room_roster:
		if str(entry.get("peer_key", "")) == peer_key:
			return
	var idx: int = room_roster.size()
	var pid: String = "p-%d" % _next_player_seq
	_next_player_seq += 1
	var used_colors: Dictionary = {}
	for e: Dictionary in room_roster:
		used_colors[int(e.get("color_idx", 0))] = true
	var c_idx: int = clampi(int(profile.get("color_idx", idx)), 0, PALETTE_HEX.size() - 1)
	while used_colors.has(c_idx) and used_colors.size() < PALETTE_HEX.size():
		c_idx = (c_idx + 1) % PALETTE_HEX.size()
	var nm: String = str(profile.get("name", _loc("common.default_nick"))).strip_edges().substr(0, 18)
	if nm.is_empty():
		nm = _loc("common.default_nick")
	var head_id: String = str(profile.get("head", ZODIAC_HEADS[idx % ZODIAC_HEADS.size()]))
	if not ZODIAC_HEADS.has(head_id):
		head_id = ZODIAC_HEADS[idx % ZODIAC_HEADS.size()]
	var back_id: String = str(profile.get("back", "windup_key"))
	if not BACK_ACCESSORIES.has(back_id):
		back_id = "windup_key"
	room_roster.append({
		"id": pid,
		"peer_key": peer_key,
		"name": nm,
		"head": head_id,
		"back": back_id,
		"color_idx": c_idx,
		"ready": is_member_host,
		"is_host": is_member_host,
	})


func _remove_roster_member(peer_key: String) -> void:
	for i: int in range(room_roster.size() - 1, -1, -1):
		if str(room_roster[i].get("peer_key", "")) == peer_key:
			room_roster.remove_at(i)


func _broadcast_roster_sync() -> void:
	room_state_changed.emit()
	if is_host and in_room:
		broadcast({
			"type": "ROSTER_SYNC",
			"room_name": room_name,
			"roster": room_roster.duplicate(true),
			"settings": room_settings.duplicate(true),
		}, true)


func _start_udp_host_responder() -> void:
	_close_udp_host()
	var udp: PacketPeerUDP = PacketPeerUDP.new()
	if udp.bind(LAN_DISCOVERY_PORT) == OK:
		_udp_host_socket = udp


func _close_udp_host() -> void:
	if _udp_host_socket != null:
		_udp_host_socket.close()
		_udp_host_socket = null


func _poll_udp_host() -> void:
	if _udp_host_socket == null or not is_host or transport != TRANSPORT_ENET:
		return
	var guard: int = 0
	while _udp_host_socket.get_available_packet_count() > 0 and guard < 16:
		guard += 1
		var pkt: PackedByteArray = _udp_host_socket.get_packet()
		var sender_ip: String = _udp_host_socket.get_packet_ip()
		var sender_port: int = _udp_host_socket.get_packet_port()
		if pkt.get_string_from_utf8() == DISCOVERY_PING:
			var info: Dictionary = {
				"name": room_name,
				"port": room_port,
				"players": room_roster.size(),
				"max": int(room_settings.get("player_count", 4)),
			}
			var reply: PackedByteArray = (DISCOVERY_PONG_PREFIX + JSON.stringify(info)).to_utf8_buffer()
			_udp_host_socket.set_dest_address(sender_ip, sender_port)
			_udp_host_socket.put_packet(reply)


func _send_discovery_ping() -> void:
	if _udp_discover_socket == null:
		return
	var ping: PackedByteArray = DISCOVERY_PING.to_utf8_buffer()
	_udp_discover_socket.set_dest_address("127.0.0.1", LAN_DISCOVERY_PORT)
	_udp_discover_socket.put_packet(ping)
	_udp_discover_socket.set_dest_address("255.255.255.255", LAN_DISCOVERY_PORT)
	_udp_discover_socket.put_packet(ping)


func _poll_udp_discovery(delta: float) -> void:
	if not _discovering or _udp_discover_socket == null:
		return
	_discover_timer += delta
	if _discover_timer >= 1.2:
		_discover_timer = 0.0
		_send_discovery_ping()

	var changed: bool = false
	var guard: int = 0
	while _udp_discover_socket.get_available_packet_count() > 0 and guard < 16:
		guard += 1
		var pkt: PackedByteArray = _udp_discover_socket.get_packet()
		var sender_ip: String = _udp_discover_socket.get_packet_ip()
		var text: String = pkt.get_string_from_utf8()
		if text.begins_with(DISCOVERY_PONG_PREFIX):
			var jstr: String = text.trim_prefix(DISCOVERY_PONG_PREFIX)
			var json: JSON = JSON.new()
			if json.parse(jstr) == OK and typeof(json.data) == TYPE_DICTIONARY:
				var d: Dictionary = json.data as Dictionary
				var port_num: int = int(d.get("port", DEFAULT_PORT))
				var key: String = "%s:%d" % [sender_ip, port_num]
				_discovered_lan_rooms[key] = {
					"address": sender_ip,
					"port": port_num,
					"name": str(d.get("name", _loc("lobby.lan_badge"))),
					"players": int(d.get("players", 1)),
					"max": int(d.get("max", 4)),
					"transport": TRANSPORT_ENET,
				}
				changed = true
	if changed:
		lan_rooms_updated.emit(_discovered_lan_rooms.values())


func _parse_enet_id(peer_key: String) -> int:
	if not peer_key.begins_with("enet-"):
		return 0
	var tail: String = peer_key.trim_prefix("enet-")
	return tail.to_int() if tail.is_valid_int() else 0


func _parse_steam_id(peer_key: String) -> int:
	if not peer_key.begins_with("steam-"):
		return 0
	var tail: String = peer_key.trim_prefix("steam-")
	return tail.to_int() if tail.is_valid_int() else 0
