extends Node
## GodotSteam GDExtension wrapper with safe offline fallback when Steam is absent.
## Autoload script (no class_name).

const DEV_APP_ID: int = 480
const FULL_APP_ID: int = 0
const FULL_DLC_ID: int = 0
const GAME_LOBBY_TAG: String = "trap_toy_dash"
const GAME_VERSION: String = "0.2.0"

const PREFS_PATH: String = "user://trap_toy_prefs.cfg"
const PREFS_SECTION: String = "entitlement"
const PREFS_KEY_SIM_FULL: String = "simulated_full"

const LOBBY_TYPE_FRIENDS_ONLY: int = 1
const LOBBY_TYPE_PUBLIC: int = 2
const WORKSHOP_FILE_TYPE_COMMUNITY: int = 0
const MAX_PACK_BYTES: int = 524288

signal lobby_created(lobby_id: int)
signal lobby_joined(lobby_id: int)
signal lobby_list_received(lobbies: Array)
signal lobby_members_updated(lobby_id: int)
signal join_invite_requested(lobby_id: int)
signal p2p_packet_received(sender_id: int, data: PackedByteArray)
signal voice_packet_received(sender_id: int, pcm: PackedByteArray)
signal entitlement_changed(unlocked: bool)
signal workshop_publish_finished(ok: bool, file_id: int, message: String)

var simulated_full: bool = false
var current_lobby_id: int = 0

var _steam: Object = null
var _steam_active: bool = false
var _last_full_status: bool = false
var _voice_recording: bool = false
var _pending_publish: Dictionary = {}
var _pending_lobby_name: String = ""


func _ready() -> void:
	_load_prefs()
	if OS.get_cmdline_args().has("--simulate-full"):
		simulated_full = true
	_init_steam()
	_last_full_status = is_full_version()


func _process(_delta: float) -> void:
	if not _steam_active or _steam == null:
		return
	if _steam.has_method("run_callbacks"):
		_steam.call("run_callbacks")
	_poll_p2p_packets()
	if _voice_recording:
		_poll_voice_packets()


func _exit_tree() -> void:
	if _voice_recording:
		stop_voice_recording()
	if current_lobby_id != 0:
		leave_lobby()


func _loc(key: String, args: Dictionary = {}) -> String:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("t"):
		return str(loc_node.call("t", key, args))
	return key


func _load_prefs() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(PREFS_PATH) == OK:
		simulated_full = bool(cfg.get_value(PREFS_SECTION, PREFS_KEY_SIM_FULL, false))


func _save_prefs() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(PREFS_PATH)
	cfg.set_value(PREFS_SECTION, PREFS_KEY_SIM_FULL, simulated_full)
	cfg.save(PREFS_PATH)


func get_active_app_id() -> int:
	var env_app_id: String = OS.get_environment("STEAM_APP_ID").strip_edges()
	if env_app_id.is_valid_int() and env_app_id.to_int() > 0:
		return env_app_id.to_int()
	return FULL_APP_ID if FULL_APP_ID > 0 else DEV_APP_ID


func _init_steam() -> void:
	if not Engine.has_singleton("Steam"):
		_steam_active = false
		return

	_steam = Engine.get_singleton("Steam")
	if _steam == null:
		_steam_active = false
		return

	var app_id: int = get_active_app_id()
	var init_ok: bool = false
	if _steam.has_method("steamInitEx"):
		var res_var: Variant = _steam.call("steamInitEx", app_id, true)
		if typeof(res_var) == TYPE_DICTIONARY:
			var res: Dictionary = res_var as Dictionary
			init_ok = int(res.get("status", 1)) == 0
		else:
			init_ok = bool(res_var)
	elif _steam.has_method("steamInit"):
		var res_var2: Variant = _steam.call("steamInit", true)
		if typeof(res_var2) == TYPE_DICTIONARY:
			var res2: Dictionary = res_var2 as Dictionary
			init_ok = int(res2.get("status", 1)) == 0
		else:
			init_ok = bool(res_var2)

	_steam_active = init_ok
	if _steam_active:
		_connect_steam_signals()


func _connect_steam_signals() -> void:
	if _steam == null:
		return
	var pairs: Array[PackedStringArray] = [
		PackedStringArray(["lobby_created", "_on_steam_lobby_created"]),
		PackedStringArray(["lobby_joined", "_on_steam_lobby_joined"]),
		PackedStringArray(["lobby_match_list", "_on_steam_lobby_match_list"]),
		PackedStringArray(["lobby_chat_update", "_on_steam_lobby_chat_update"]),
		PackedStringArray(["join_requested", "_on_steam_join_requested"]),
		PackedStringArray(["p2p_session_request", "_on_steam_p2p_session_request"]),
		PackedStringArray(["item_created", "_on_steam_item_created"]),
		PackedStringArray(["submit_item_update_result", "_on_steam_submit_item_update_result"]),
	]
	for p: PackedStringArray in pairs:
		var sig_name: String = p[0]
		var cb_name: String = p[1]
		if _steam.has_signal(sig_name) and not _steam.is_connected(sig_name, Callable(self, cb_name)):
			_steam.connect(sig_name, Callable(self, cb_name))


func is_steam_active() -> bool:
	return _steam_active and _steam != null


func get_steam_id() -> int:
	if is_steam_active() and _steam.has_method("getSteamID"):
		return int(_steam.call("getSteamID"))
	return 0


func get_persona_name() -> String:
	if is_steam_active() and _steam.has_method("getPersonaName"):
		var steam_name: String = str(_steam.call("getPersonaName")).strip_edges()
		if not steam_name.is_empty():
			return steam_name
	return _loc("common.default_nick")


func is_full_version() -> bool:
	if is_steam_active():
		if FULL_DLC_ID > 0 and _steam.has_method("isDLCInstalled"):
			return bool(_steam.call("isDLCInstalled", FULL_DLC_ID))
		if FULL_APP_ID > 0 and _steam.has_method("isSubscribedApp"):
			return bool(_steam.call("isSubscribedApp", FULL_APP_ID))
		if simulated_full:
			return true
		if _steam.has_method("isSubscribedApp"):
			return bool(_steam.call("isSubscribedApp", DEV_APP_ID))
	return simulated_full


func set_simulated_full(unlocked: bool) -> void:
	simulated_full = unlocked
	_save_prefs()
	var effective: bool = is_full_version()
	if effective != _last_full_status:
		_last_full_status = effective
	entitlement_changed.emit(effective)


func create_lobby(max_players: int = 8, lobby_type: int = LOBBY_TYPE_FRIENDS_ONLY, room_name: String = "") -> void:
	var clamped_max: int = clampi(max_players, 2, 8)
	_pending_lobby_name = room_name.strip_edges()
	if is_steam_active() and _steam.has_method("createLobby"):
		_steam.call("createLobby", lobby_type, clamped_max)
		return
	current_lobby_id = 0
	lobby_created.emit(0)


func join_lobby(lobby_id: int) -> void:
	if is_steam_active() and lobby_id > 0 and _steam.has_method("joinLobby"):
		_steam.call("joinLobby", lobby_id)
		return
	current_lobby_id = lobby_id
	lobby_joined.emit(lobby_id)


func leave_lobby() -> void:
	if is_steam_active() and current_lobby_id != 0 and _steam.has_method("leaveLobby"):
		_steam.call("leaveLobby", current_lobby_id)
	current_lobby_id = 0


func request_lobby_list() -> void:
	if not is_steam_active() or not _steam.has_method("requestLobbyList"):
		lobby_list_received.emit([])
		return
	if _steam.has_method("addRequestLobbyListStringFilter"):
		_steam.call("addRequestLobbyListStringFilter", "game", GAME_LOBBY_TAG, 0)
	_steam.call("requestLobbyList")


func get_lobby_owner(lobby_id: int) -> int:
	if is_steam_active() and lobby_id > 0 and _steam.has_method("getLobbyOwner"):
		return int(_steam.call("getLobbyOwner", lobby_id))
	return 0


func get_lobby_members(lobby_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_steam_active() or lobby_id <= 0 or not _steam.has_method("getNumLobbyMembers"):
		return out
	var owner_id: int = get_lobby_owner(lobby_id)
	var count: int = int(_steam.call("getNumLobbyMembers", lobby_id))
	for i: int in range(count):
		var sid: int = int(_steam.call("getLobbyMemberByIndex", lobby_id, i))
		var nm: String = str(sid)
		if _steam.has_method("getFriendPersonaName"):
			nm = str(_steam.call("getFriendPersonaName", sid))
		out.append({"steam_id": sid, "name": nm, "is_owner": sid == owner_id})
	return out


func check_cmdline_lobby_invite() -> int:
	var args: PackedStringArray = OS.get_cmdline_args()
	for i: int in range(args.size() - 1):
		if args[i] == "+connect_lobby":
			var val: String = args[i + 1].strip_edges()
			if val.is_valid_int():
				return val.to_int()
	return 0


func open_invite_overlay() -> void:
	if is_steam_active() and current_lobby_id != 0 and _steam.has_method("activateGameOverlayInviteDialog"):
		_steam.call("activateGameOverlayInviteDialog", current_lobby_id)


func open_workshop_overlay() -> bool:
	if is_steam_active() and _steam.has_method("activateGameOverlayToWebPage"):
		var url: String = "https://steamcommunity.com/app/%d/workshop/" % get_active_app_id()
		_steam.call("activateGameOverlayToWebPage", url)
		return true
	return false


func send_p2p_packet(peer_id: int, data: PackedByteArray, send_type: int = 2) -> bool:
	if not is_steam_active() or peer_id <= 0 or data.is_empty():
		return false
	if _steam.has_method("sendP2PPacket"):
		return bool(_steam.call("sendP2PPacket", peer_id, data, send_type, 0))
	return false


func start_voice_recording() -> void:
	_voice_recording = true
	if is_steam_active() and _steam.has_method("startVoiceRecording"):
		_steam.call("startVoiceRecording")


func stop_voice_recording() -> void:
	_voice_recording = false
	if is_steam_active() and _steam.has_method("stopVoiceRecording"):
		_steam.call("stopVoiceRecording")


func is_voice_recording() -> bool:
	return _voice_recording


func get_subscribed_pack_paths() -> Array[String]:
	var paths: Array[String] = []
	if not is_steam_active():
		return paths
	if not _steam.has_method("getSubscribedItems") or not _steam.has_method("getItemInstallInfo"):
		return paths

	var items_var: Variant = _steam.call("getSubscribedItems")
	if typeof(items_var) != TYPE_ARRAY:
		return paths
	var items: Array = items_var as Array
	for item_id_var: Variant in items:
		var item_id: int = int(item_id_var)
		var info_var: Variant = _steam.call("getItemInstallInfo", item_id)
		if typeof(info_var) != TYPE_DICTIONARY:
			continue
		var info: Dictionary = info_var as Dictionary
		if bool(info.get("ret", false)):
			var folder: String = str(info.get("folder", "")).strip_edges()
			if not folder.is_empty():
				paths.append(folder)
	return paths


func publish_pack_folder(folder_path: String, title: String, desc: String) -> Dictionary:
	var clean_folder: String = folder_path.strip_edges()
	var clean_title: String = title.strip_edges()
	var clean_desc: String = desc.strip_edges()

	if clean_folder.is_empty():
		return {"ok": false, "offline": not is_steam_active(), "error": _loc("workshop.err_folder_empty"), "file_id": 0}
	if clean_title.is_empty():
		return {"ok": false, "offline": not is_steam_active(), "error": _loc("workshop.err_title_empty"), "file_id": 0}

	var abs_folder: String = ProjectSettings.globalize_path(clean_folder)
	var pack_file_path: String = abs_folder.path_join("course.json")
	if not FileAccess.file_exists(pack_file_path):
		pack_file_path = abs_folder.path_join("track.json")
	if not FileAccess.file_exists(pack_file_path):
		pack_file_path = abs_folder.path_join("pack.json")
	if not FileAccess.file_exists(pack_file_path):
		return {"ok": false, "offline": not is_steam_active(), "error": _loc("workshop.err_file_missing"), "file_id": 0}

	var file_size: int = _get_file_size(pack_file_path)
	if file_size <= 0 or file_size > MAX_PACK_BYTES:
		return {"ok": false, "offline": not is_steam_active(), "error": _loc("workshop.err_file_size"), "file_id": 0}

	if not is_steam_active():
		return {
			"ok": false,
			"offline": true,
			"error": _loc("workshop.err_steam_offline"),
			"file_id": 0,
		}

	if not _steam.has_method("createItem"):
		return {"ok": false, "offline": false, "error": _loc("workshop.err_no_api"), "file_id": 0}

	var app_id: int = get_active_app_id()
	_pending_publish = {
		"folder": abs_folder,
		"title": clean_title,
		"desc": clean_desc,
		"app_id": app_id,
		"file_id": 0,
	}
	_steam.call("createItem", app_id, WORKSHOP_FILE_TYPE_COMMUNITY)
	return {"ok": true, "offline": false, "status": "SUBMITTED", "error": "", "file_id": 0}


func set_rich_presence(status: String) -> void:
	if not is_steam_active() or not _steam.has_method("setRichPresence"):
		return
	_steam.call("setRichPresence", "status", status)


func _poll_p2p_packets() -> void:
	if not _steam.has_method("getAvailableP2PPacketSize") or not _steam.has_method("readP2PPacket"):
		return
	var guard: int = 0
	while guard < 32:
		guard += 1
		var avail: int = int(_steam.call("getAvailableP2PPacketSize", 0))
		if avail <= 0:
			break
		var pkt_var: Variant = _steam.call("readP2PPacket", avail, 0)
		if typeof(pkt_var) != TYPE_DICTIONARY:
			break
		var pkt: Dictionary = pkt_var as Dictionary
		var data_var: Variant = pkt.get("data", PackedByteArray())
		if typeof(data_var) != TYPE_PACKED_BYTE_ARRAY:
			continue
		var data: PackedByteArray = data_var as PackedByteArray
		var fallback_sender: int = int(pkt.get("steam_id_remote", 0))
		var sender_id: int = int(pkt.get("remote_steam_id", fallback_sender))
		if not data.is_empty():
			p2p_packet_received.emit(sender_id, data)


func _poll_voice_packets() -> void:
	if not _steam.has_method("getAvailableVoice") or not _steam.has_method("getVoice"):
		return
	var avail_var: Variant = _steam.call("getAvailableVoice")
	var has_voice: bool = false
	if typeof(avail_var) == TYPE_DICTIONARY:
		var avail_dict: Dictionary = avail_var as Dictionary
		has_voice = int(avail_dict.get("buffer", 0)) > 0
	else:
		has_voice = int(avail_var) > 0
	if not has_voice:
		return

	var voice_var: Variant = _steam.call("getVoice")
	if typeof(voice_var) != TYPE_DICTIONARY:
		return
	var voice_dict: Dictionary = voice_var as Dictionary
	var buf_var: Variant = voice_dict.get("buffer", PackedByteArray())
	if typeof(buf_var) == TYPE_PACKED_BYTE_ARRAY:
		var buf: PackedByteArray = buf_var as PackedByteArray
		if not buf.is_empty():
			voice_packet_received.emit(0, buf)


func _get_file_size(path: String) -> int:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var length: int = int(f.get_length())
	f.close()
	return length


func _on_steam_lobby_created(result_code: int, steam_lobby_id: int) -> void:
	if result_code == 1 and steam_lobby_id > 0:
		current_lobby_id = steam_lobby_id
		if is_steam_active() and _steam.has_method("setLobbyData"):
			_steam.call("setLobbyData", steam_lobby_id, "game", GAME_LOBBY_TAG)
			var lobby_label: String = _pending_lobby_name if not _pending_lobby_name.is_empty() else _loc("lobby.default_room_fmt", {"name": get_persona_name()})
			_steam.call("setLobbyData", steam_lobby_id, "name", lobby_label)
			_steam.call("setLobbyData", steam_lobby_id, "host", get_persona_name())
			_steam.call("setLobbyData", steam_lobby_id, "version", GAME_VERSION)
		lobby_created.emit(steam_lobby_id)
	else:
		current_lobby_id = 0
		lobby_created.emit(0)


func _on_steam_lobby_joined(steam_lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response == 1:
		current_lobby_id = steam_lobby_id
		lobby_joined.emit(steam_lobby_id)
	else:
		lobby_joined.emit(0)


func _on_steam_lobby_match_list(lobby_ids: Array) -> void:
	var rooms: Array[Dictionary] = []
	for lid_var: Variant in lobby_ids:
		var lid: int = int(lid_var)
		if lid <= 0:
			continue
		var rname: String = _loc("lobby.steam_room_fmt", {"id": lid})
		var host_name: String = ""
		var cur_cnt: int = 1
		var max_cnt: int = 8
		if _steam.has_method("getLobbyData"):
			var dn: String = str(_steam.call("getLobbyData", lid, "name")).strip_edges()
			if not dn.is_empty():
				rname = dn
			host_name = str(_steam.call("getLobbyData", lid, "host")).strip_edges()
		if _steam.has_method("getNumLobbyMembers"):
			cur_cnt = int(_steam.call("getNumLobbyMembers", lid))
		if _steam.has_method("getLobbyMemberLimit"):
			max_cnt = maxi(2, int(_steam.call("getLobbyMemberLimit", lid)))
		rooms.append({
			"lobby_id": lid,
			"name": rname,
			"host": host_name,
			"players": cur_cnt,
			"max": max_cnt,
			"transport": "STEAM",
		})
	lobby_list_received.emit(rooms)


func _on_steam_lobby_chat_update(steam_lobby_id: int, _changed_id: int, _making_change_id: int, _chat_state: int) -> void:
	lobby_members_updated.emit(steam_lobby_id)


func _on_steam_join_requested(steam_lobby_id: int, _friend_id: int) -> void:
	if steam_lobby_id > 0:
		join_invite_requested.emit(steam_lobby_id)


func _on_steam_p2p_session_request(remote_id: int) -> void:
	if is_steam_active() and _steam.has_method("acceptP2PSessionWithUser"):
		_steam.call("acceptP2PSessionWithUser", remote_id)


func _on_steam_item_created(result_code: int, file_id: int, accept_tos: bool) -> void:
	if result_code != 1 or file_id <= 0:
		_pending_publish.clear()
		workshop_publish_finished.emit(false, 0, _loc("workshop.err_create_item", {"code": result_code}))
		return
	if _pending_publish.is_empty() or not is_steam_active():
		return
	if accept_tos and _steam.has_method("activateGameOverlayToWebPage"):
		_steam.call("activateGameOverlayToWebPage", "steam://url/CommunityFilePage/%d" % file_id)
	if not _steam.has_method("startItemUpdate") or not _steam.has_method("submitItemUpdate"):
		_pending_publish.clear()
		workshop_publish_finished.emit(false, file_id, _loc("workshop.err_update_api"))
		return

	_pending_publish["file_id"] = file_id
	var app_id: int = int(_pending_publish.get("app_id", DEV_APP_ID))
	var handle: int = int(_steam.call("startItemUpdate", app_id, file_id))
	if _steam.has_method("setItemTitle"):
		_steam.call("setItemTitle", handle, str(_pending_publish.get("title", "")))
	if _steam.has_method("setItemDescription"):
		_steam.call("setItemDescription", handle, str(_pending_publish.get("desc", "")))
	if _steam.has_method("setItemContent"):
		_steam.call("setItemContent", handle, str(_pending_publish.get("folder", "")))
	_steam.call("submitItemUpdate", handle, "Workshop course upload")


func _on_steam_submit_item_update_result(result_code: int, accept_tos: bool) -> void:
	var file_id: int = int(_pending_publish.get("file_id", 0))
	_pending_publish.clear()
	if result_code == 1:
		var msg: String = _loc("workshop.publish_ok", {"id": file_id})
		if accept_tos:
			msg += " " + _loc("workshop.publish_tos")
		workshop_publish_finished.emit(true, file_id, msg)
	else:
		workshop_publish_finished.emit(false, file_id, _loc("workshop.err_submit", {"code": result_code}))
