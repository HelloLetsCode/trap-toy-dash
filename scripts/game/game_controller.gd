class_name GameController
extends Node3D
## Authoritative 3D gameplay orchestrator for Trap Toy Dash (機關玩具跑).
## Manages CourseSkyDash, ToyRacer3D roster, SurfaceTrap3D OMD surface snapping,
## 3-Heat persistent cup flow, ENet/Steam sync, HUD bridge, and 14 QA capture poses.

const COURSE_SCRIPT_PATH: String = "res://scripts/game/course_sky_dash.gd"
const RACER_SCRIPT_PATH: String = "res://scripts/game/toy_racer_3d.gd"
const TRAP_SCRIPT_PATH: String = "res://scripts/game/surface_trap_3d.gd"
const BOT_AI_SCRIPT_PATH: String = "res://scripts/game/bot_racer_ai.gd"
const HUD_SCRIPT_PATH: String = "res://scripts/game/game_hud.gd"

const PREP_DURATION_SEC: float = 18.0
const RACE_DURATION_SEC: float = 90.0
const POST_FIRST_FINISH_SEC: float = 25.0
const RAYCAST_RANGE_M: float = 18.0
const NET_STATE_HZ: float = 15.0
const CAM_RACE_BASE_FOV: float = 62.0
const CAM_RACE_BOOST_FOV: float = 72.0
const CAM_PREP_FOV: float = 58.0
const HITSTOP_DURATION_SEC: float = 0.040

const DEFAULT_SOLO_COUNT: int = 4
const TITLE_SHOWCASE_RACERS: Array[Dictionary] = [
	{"id": "demo-0", "name": "小龍", "color_hex": "#FF4F87", "color_idx": 0, "head": "dragon", "back": "dragon_wings"},
	{"id": "demo-1", "name": "小虎", "color_hex": "#18A0FB", "color_idx": 1, "head": "tiger", "back": "tiger_tail"},
	{"id": "demo-2", "name": "兔寶", "color_hex": "#22C55E", "color_idx": 2, "head": "rabbit", "back": "rabbit_tail"},
	{"id": "demo-3", "name": "牛頓", "color_hex": "#FF7A1A", "color_idx": 3, "head": "ox", "back": "ox_tail"},
	{"id": "demo-4", "name": "金雞", "color_hex": "#7C3AED", "color_idx": 4, "head": "rooster", "back": "rooster_wings"},
	{"id": "demo-5", "name": "粉豬", "color_hex": "#FACC15", "color_idx": 5, "head": "pig", "back": "windup_key"},
]

const ALL_TRAP_IDS: Array[String] = [
	"spring_flipper", "ice_slip", "turbo_boost",
	"boxing_wall", "wind_turbine", "pendulum_mallet",
]

var _course: CourseSkyDash = null
var _camera: Camera3D = null
var _hud_layer: CanvasLayer = null
var _hud: Node = null

var _racers_root: Node3D = null
var _traps_root: Node3D = null
var _capture_root: Node3D = null

var _racers: Array[ToyRacer3D] = []
var _racer_by_id: Dictionary = {}
var _bot_ais: Dictionary = {}
var _placed_traps: Array[SurfaceTrap3D] = []
var _trap_by_instance_id: Dictionary = {}

var _blueprint_trap: SurfaceTrap3D = null
var _hovered_socket_id: String = ""
var _hovered_valid: bool = false
var _hovered_error_key: String = ""
var _selected_trap_idx: int = 0
var _trap_rot_steps: int = 0
var _active_sector_idx: int = 0

var _local_player_id: String = "p-1"
var _phase_timer: float = 0.0
var _race_elapsed: float = 0.0
var _net_sync_accum: float = 0.0
var _last_tick_sec: int = -1
var _first_finish_timer_started: bool = false
var _bot_prep_queue: Array[Dictionary] = []

var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.34
var _cam_dist: float = 7.8
var _cam_shake: float = 0.0
var _cam_vel: Vector3 = Vector3.ZERO
var _cam_land_dip: float = 0.0
var _cam_land_dip_vel: float = 0.0
var _hitstop_timer: float = 0.0
var _bump_sfx_cd: float = 0.0
var _title_anim_time: float = 0.0
var _podium_anim_time: float = 0.0
var _is_capture_mode: bool = false
var _is_paused: bool = false
var _place_cooldown: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_scene_roots()
	_build_camera()
	_build_course()
	_load_and_connect_hud()
	_connect_autoloads()
	_enter_title_showcase()


func _exit_tree() -> void:
	_release_mouse_capture()


func _build_scene_roots() -> void:
	_racers_root = Node3D.new()
	_racers_root.name = "RacersRoot"
	_racers_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_racers_root)

	_traps_root = Node3D.new()
	_traps_root.name = "TrapsRoot"
	_traps_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_traps_root)

	_capture_root = Node3D.new()
	_capture_root.name = "CaptureExtrasRoot"
	add_child(_capture_root)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 54.0
	_camera.near = 0.1
	_camera.far = 260.0
	_camera.current = true
	add_child(_camera)


func _build_course() -> void:
	if _course != null:
		_course.queue_free()
		_course = null
	var course_res: GDScript = load(COURSE_SCRIPT_PATH) as GDScript
	if course_res != null:
		_course = course_res.new() as CourseSkyDash
	else:
		_course = CourseSkyDash.new()
	_course.name = "CourseSkyDash"
	_course.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_course)


func _load_and_connect_hud() -> void:
	if not ResourceLoader.exists(HUD_SCRIPT_PATH):
		return
	var hud_script: Script = load(HUD_SCRIPT_PATH) as Script
	if hud_script == null:
		return

	var inst: Object = hud_script.new()
	if inst is CanvasLayer:
		_hud = inst as Node
		_hud.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_hud)
	elif inst is Control:
		_hud_layer = CanvasLayer.new()
		_hud_layer.name = "HudLayer"
		_hud_layer.layer = 10
		_hud_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_hud_layer)
		_hud = inst as Node
		_hud.process_mode = Node.PROCESS_MODE_ALWAYS
		_hud_layer.add_child(_hud)
	elif inst is Node:
		_hud = inst as Node
		_hud.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_hud)

	if _hud == null:
		return

	_safe_connect(_hud, "solo_start_requested", Callable(self, "_on_hud_solo_start"))
	_safe_connect(_hud, "room_start_requested", Callable(self, "_on_hud_room_start"))
	_safe_connect(_hud, "workshop_selected", Callable(self, "_on_hud_workshop_selected"))
	_safe_connect(_hud, "trap_slot_selected", Callable(self, "_on_hud_trap_slot_selected"))
	_safe_connect(_hud, "cosmetic_changed", Callable(self, "_on_hud_cosmetic_changed"))
	_safe_connect(_hud, "continue_heat_requested", Callable(self, "_on_hud_continue_heat"))
	_safe_connect(_hud, "rematch_requested", Callable(self, "_on_hud_rematch"))
	_safe_connect(_hud, "restart_cup_requested", Callable(self, "_on_hud_restart_cup"))
	_safe_connect(_hud, "return_to_title_requested", Callable(self, "_on_hud_return_to_title"))
	_safe_connect(_hud, "pause_toggled", Callable(self, "_on_hud_pause_toggled"))

	if _hud.has_method("setup"):
		_hud.call("setup", self)


func _connect_autoloads() -> void:
	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null and setm.has_signal("settings_changed"):
		setm.connect("settings_changed", Callable(self, "_on_settings_changed"))

	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null:
		if net.has_signal("message_received"):
			net.connect("message_received", Callable(self, "_on_network_message"))
		if net.has_signal("disconnected"):
			net.connect("disconnected", Callable(self, "_on_network_disconnected"))

	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		if ms.has_signal("takedown_scored"):
			ms.connect("takedown_scored", Callable(self, "_on_takedown_scored"))


func _safe_connect(obj: Node, sig_name: String, cb: Callable) -> void:
	if obj != null and obj.has_signal(sig_name) and not obj.is_connected(sig_name, cb):
		obj.connect(sig_name, cb)


func _on_settings_changed(settings: Dictionary) -> void:
	if _course != null:
		_course.apply_shadow_quality(int(settings.get("shadow_quality", 1)))


func _on_network_disconnected(reason: String) -> void:
	_show_toast(reason)
	_enter_title_showcase()


func _on_takedown_scored(ev: Dictionary) -> void:
	var text: String = str(ev.get("text", ""))
	var ev_type: String = str(ev.get("type", "direct"))
	var involves_local: bool = (
		str(ev.get("attacker_id", "")) == _local_player_id
		or str(ev.get("finisher_id", "")) == _local_player_id
		or str(ev.get("victim_id", "")) == _local_player_id
	)
	var accent: Color = Color("#00C2B8")
	if ev_type == "combo":
		accent = Color("#FF4F87")
		_play_sfx("play_combo_fanfare", 1.8)
		_add_screen_shake(0.32)
		if involves_local:
			_trigger_hitstop(HITSTOP_DURATION_SEC)
	elif ev_type == "self_trap":
		accent = Color("#FF7A1A")
		_play_sfx("play_self_trap_bonk")
		_add_screen_shake(0.22)
		if involves_local:
			_trigger_hitstop(HITSTOP_DURATION_SEC)
	elif ev_type == "direct":
		accent = Color("#00C2B8")
		_play_sfx("play_takedown_ding")
		_add_screen_shake(0.24)
		if involves_local:
			_trigger_hitstop(HITSTOP_DURATION_SEC)
	elif ev_type == "assist":
		accent = Color("#7C3AED")
		_play_sfx("play_takedown_ding")
	if _hud != null and _hud.has_method("push_takedown_feed") and not text.is_empty():
		_hud.call("push_takedown_feed", text, accent)


# --- HUD Signal Handlers ---

func _on_hud_solo_start(player_count: int) -> void:
	_is_capture_mode = false
	get_tree().paused = false
	_is_paused = false
	var count: int = clampi(player_count, 2, 8)
	var net: Node = get_node_or_null("/root/NetworkManager")
	var course_id: String = "sky_dash"
	var pdefs: Array[Dictionary] = []
	if net != null:
		net.call("leave_room", true)
		var rs: Dictionary = net.get("room_settings") as Dictionary
		rs["player_count"] = count
		rs["fill_ai"] = true
		net.call("update_room_settings", rs)
		course_id = str(rs.get("course_id", "sky_dash"))
		pdefs = _build_solo_players(count, net)
	else:
		pdefs = _build_solo_players(count, null)
	_start_new_cup(pdefs, course_id, 3, true)


func _on_hud_room_start() -> void:
	_is_capture_mode = false
	get_tree().paused = false
	_is_paused = false
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net == null or not bool(net.call("is_authority")):
		return
	var rs: Dictionary = net.get("room_settings") as Dictionary
	var pdefs_raw: Array = net.call("build_match_players_array") as Array
	var pdefs: Array[Dictionary] = []
	for pv: Variant in pdefs_raw:
		if typeof(pv) == TYPE_DICTIONARY:
			pdefs.append(pv as Dictionary)
	var course_id: String = str(rs.get("course_id", "sky_dash"))
	var heats: int = clampi(int(rs.get("heats_count", 3)), 1, 5)
	var twists: bool = bool(rs.get("twists_enabled", true))
	net.call("broadcast", {
		"type": "CUP_INIT",
		"players": pdefs,
		"course_id": course_id,
		"heats_count": heats,
		"twists_enabled": twists,
	}, true)
	_start_new_cup(pdefs, course_id, heats, twists)


func _on_hud_workshop_selected(course_id: String) -> void:
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_authority")):
		net.call("update_room_settings", {"course_id": course_id})
	_show_toast(_loc("workshop.selected") + ": " + course_id)


func _on_hud_trap_slot_selected(slot_idx: int) -> void:
	_selected_trap_idx = clampi(slot_idx, 0, ALL_TRAP_IDS.size() - 1)
	_trap_rot_steps = 0
	_rebuild_blueprint_trap()
	_refresh_prep_highlights()
	_play_sfx("play_ui_click")


func _on_hud_cosmetic_changed(head_id: String, back_id: String, color_idx: int) -> void:
	var net: Node = get_node_or_null("/root/NetworkManager")
	var palette: Array[String] = [
		"#FF4F87", "#18A0FB", "#22C55E", "#FF7A1A",
		"#7C3AED", "#FACC15", "#EC4899", "#263B59",
	]
	var col: Color = Color.from_string(palette[clampi(color_idx, 0, palette.size() - 1)], Color("#FF4F87"))
	if net != null:
		net.call("update_local_cosmetic", head_id, back_id, color_idx)
	var local_racer: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if local_racer != null:
		local_racer.apply_cosmetics(head_id, back_id, col)
	if not _racers.is_empty() and _get_phase() == MatchState.Phase.TITLE:
		_racers[0].apply_cosmetics(head_id, back_id, col)


func _on_hud_continue_heat() -> void:
	_play_sfx("play_ui_click")
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	var next_phase: int = int(ms.call("advance_to_next_heat_or_end"))
	if next_phase == MatchState.Phase.PREP:
		_enter_prep_phase()
	elif next_phase == MatchState.Phase.CUP_END:
		_enter_cup_end_phase()


func _on_hud_rematch() -> void:
	_play_sfx("play_ui_click")
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	var old_players: Array = ms.get("players") as Array
	var pdefs: Array[Dictionary] = []
	for pv: Variant in old_players:
		if typeof(pv) == TYPE_DICTIONARY:
			pdefs.append((pv as Dictionary).duplicate(true))
	var cid: String = str(ms.get("course_id"))
	var hcnt: int = int(ms.get("heats_count"))
	var tw_en: bool = bool(ms.get("twists_enabled"))
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online")) and bool(net.call("is_authority")):
		net.call("broadcast", {
			"type": "CUP_INIT",
			"players": pdefs,
			"course_id": cid,
			"heats_count": hcnt,
			"twists_enabled": tw_en,
		}, true)
	_start_new_cup(pdefs, cid, hcnt, tw_en)


func _on_hud_restart_cup() -> void:
	_on_hud_rematch()


func _on_hud_return_to_title() -> void:
	_play_sfx("play_ui_click")
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online")):
		net.call("leave_room", false)
	get_tree().paused = false
	_is_paused = false
	_enter_title_showcase()


func _on_hud_pause_toggled(paused: bool) -> void:
	_is_paused = paused
	var net: Node = get_node_or_null("/root/NetworkManager")
	var is_online: bool = net != null and bool(net.call("is_online"))
	if not is_online:
		get_tree().paused = paused
	if paused:
		_release_mouse_capture()
	else:
		_sync_mouse_capture()


# --- Cup & Phase Management ---

func _build_solo_players(count: int, net: Node) -> Array[Dictionary]:
	var palette: Array[String] = [
		"#FF4F87", "#18A0FB", "#22C55E", "#FF7A1A",
		"#7C3AED", "#FACC15", "#EC4899", "#263B59",
	]
	var heads: Array[String] = ["dragon", "tiger", "rabbit", "ox", "rooster", "pig"]
	var backs: Array[String] = [
		"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
		"rooster_wings", "pig_tail", "windup_key",
	]
	var ai_names: Array[String] = ["小虎", "兔寶", "牛頓", "金雞", "粉豬", "發條", "方塊", "星雲"]

	var p_name: String = _loc("common.default_nick")
	var p_head: String = "dragon"
	var p_back: String = "windup_key"
	var p_cidx: int = 0
	if net != null:
		var lp: Dictionary = net.get("local_profile") as Dictionary
		p_name = str(lp.get("name", p_name))
		p_head = str(lp.get("head", p_head))
		p_back = str(lp.get("back", p_back))
		p_cidx = clampi(int(lp.get("color_idx", 0)), 0, palette.size() - 1)

	var out: Array[Dictionary] = []
	var used_colors: Dictionary = {p_cidx: true}
	out.append({
		"id": "p-1",
		"name": p_name,
		"color_hex": palette[p_cidx],
		"color_idx": p_cidx,
		"is_human": true,
		"head": p_head,
		"back": p_back,
		"cosmetics": {
			"head": p_head,
			"face": "cheerful",
			"torso_color": palette[p_cidx],
			"back": p_back,
			"ko_fx": "toy_burst",
			"emote": "wave",
		},
	})

	var color_cursor: int = 0
	for i: int in range(1, count):
		while used_colors.has(color_cursor) and used_colors.size() < palette.size():
			color_cursor = (color_cursor + 1) % palette.size()
		used_colors[color_cursor] = true
		var h_id: String = heads[i % heads.size()]
		var b_id: String = backs[i % backs.size()]
		out.append({
			"id": "ai-%d" % i,
			"name": ai_names[(i - 1) % ai_names.size()],
			"color_hex": palette[color_cursor],
			"color_idx": color_cursor,
			"is_human": false,
			"head": h_id,
			"back": b_id,
			"cosmetics": {
				"head": h_id,
				"face": "cheerful",
				"torso_color": palette[color_cursor],
				"back": b_id,
				"ko_fx": "toy_burst",
				"emote": "wave",
			},
		})
	return out


func _start_new_cup(pdefs: Array[Dictionary], course_id: String, heats: int, twists: bool) -> void:
	_clear_capture_extras()
	_course.clear_capture_lock()
	_course.configure_lane_width(pdefs.size())

	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		ms.call("start_cup", pdefs, course_id, heats, twists)

	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online")):
		var net_lid: String = str(net.call("get_local_player_id"))
		_local_player_id = net_lid if not net_lid.is_empty() else str(pdefs[0].get("id", "p-1"))
	else:
		_local_player_id = str(pdefs[0].get("id", "p-1"))

	_spawn_racers_from_match_state(true)
	_sync_persistent_traps_to_world()
	_enter_prep_phase()


func _enter_title_showcase() -> void:
	_is_capture_mode = false
	get_tree().paused = false
	_is_paused = false
	_clear_capture_extras()
	_clear_traps()
	_destroy_blueprint_trap()
	_release_mouse_capture()

	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		ms.call("set_phase", MatchState.Phase.TITLE)

	_course.clear_capture_lock()
	_course.configure_lane_width(6)
	_course.set_prep_highlights_visible(false)
	_course.set_podium_confetti_active(false)
	_hitstop_timer = 0.0
	_cam_vel = Vector3.ZERO
	_cam_land_dip = 0.0
	_cam_land_dip_vel = 0.0
	_clear_racers()

	for i: int in range(TITLE_SHOWCASE_RACERS.size()):
		var spec: Dictionary = TITLE_SHOWCASE_RACERS[i]
		var r: ToyRacer3D = _instantiate_racer(spec)
		r.set_badge_visible(false)
		r.is_controlled_externally = true
		_racers_root.add_child(r)
		_racers.append(r)
		_racer_by_id[r.player_id] = r

	_pose_title_diorama(0.0)
	_set_hud_phase("title")


func _pose_title_diorama(anim_t: float) -> void:
	var slots: Array[Dictionary] = [
		{"pos": Vector3(-1.8, 0.0, -11.5), "mode": "run", "yaw": 0.06},
		{"pos": Vector3(1.6, 0.0, -13.2), "mode": "run", "yaw": -0.08},
		{"pos": Vector3(-0.3, 0.92, -16.8), "mode": "jump", "yaw": 0.02},
		{"pos": Vector3(2.4, 0.0, -20.0), "mode": "dive", "yaw": -0.10},
		{"pos": Vector3(-2.6, 0.0, -22.2), "mode": "run", "yaw": 0.14},
		{"pos": Vector3(0.4, 0.0, -24.8), "mode": "run", "yaw": -0.04},
	]
	for i: int in range(mini(_racers.size(), slots.size())):
		var sl: Dictionary = slots[i]
		var base_p: Vector3 = sl.get("pos", Vector3.ZERO) as Vector3
		var drift_z: float = sin(anim_t * 0.45 + float(i) * 0.9) * 0.65
		var bob_y: float = (absf(sin(anim_t * 3.0 + float(i))) * 0.45) if str(sl.get("mode", "")) == "jump" else 0.0
		_racers[i].set_pose_override(
			base_p + Vector3(0.0, bob_y, drift_z),
			float(sl.get("yaw", 0.0)),
			str(sl.get("mode", "run")),
			anim_t + float(i) * 0.7
		)

	# Upper-left sky completely clear and airy for floating 3D Logo & chunky buttons!
	var cam_pos: Vector3 = Vector3(-13.8, 7.9, -4.8)
	var look_at_pt: Vector3 = Vector3(0.4, 2.05, -22.5)
	_camera.fov = 52.0
	_camera.global_position = cam_pos
	_camera.look_at(look_at_pt, Vector3.UP)


func _enter_prep_phase() -> void:
	_clear_capture_extras()
	_course.clear_capture_lock()
	_course.set_podium_confetti_active(false)
	_hitstop_timer = 0.0
	_cam_vel = Vector3.ZERO
	_cam_land_dip = 0.0
	_cam_land_dip_vel = 0.0
	_phase_timer = PREP_DURATION_SEC
	_last_tick_sec = -1
	_active_sector_idx = 0
	_selected_trap_idx = 0
	_trap_rot_steps = 0
	_hovered_socket_id = ""
	_hovered_valid = false
	_hovered_error_key = ""

	_sync_persistent_traps_to_world()
	_reset_racers_to_start()

	var local_racer: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if local_racer != null:
		local_racer.global_position = _course.get_sector_anchor(0)
		local_racer.set_facing_yaw(0.0)
	_cam_yaw = 0.0
	_cam_pitch = -0.34
	_cam_dist = 7.4
	if _camera != null:
		_camera.fov = CAM_PREP_FOV

	_rebuild_blueprint_trap()
	_refresh_prep_highlights()
	_schedule_bot_prep_placements()

	_set_hud_phase("prep")
	_sync_mouse_capture()
	_push_prep_hud_update()


func _enter_race_phase() -> void:
	_destroy_blueprint_trap()
	_course.set_prep_highlights_visible(false)
	_course.set_podium_confetti_active(false)
	_hitstop_timer = 0.0
	_cam_vel = Vector3.ZERO
	_cam_land_dip = 0.0
	_cam_land_dip_vel = 0.0
	_auto_fill_remaining_local_traps()
	_bot_prep_queue.clear()

	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		ms.call("begin_race")

	_phase_timer = RACE_DURATION_SEC
	_race_elapsed = 0.0
	_first_finish_timer_started = false
	_last_tick_sec = -1
	_reset_racers_to_start()

	for r: ToyRacer3D in _racers:
		r.is_controlled_externally = false
		r.set_badge_visible(not r.is_local_player)

	_cam_yaw = 0.0
	_cam_pitch = -0.24
	_cam_dist = 7.4
	if _camera != null:
		_camera.fov = CAM_RACE_BASE_FOV
	_set_hud_phase("race")
	_sync_mouse_capture()
	_show_toast(_loc("ui.race.go"), 1.6)
	_play_sfx("play_checkpoint_chime")


func _enter_heat_results_phase() -> void:
	_destroy_blueprint_trap()
	_course.set_prep_highlights_visible(false)
	_release_mouse_capture()
	_hitstop_timer = 0.0
	_podium_anim_time = 0.0
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if lr != null:
		lr.jump_held = false
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		ms.call("finalize_heat")
	_activate_victory_podium(0.0)
	_set_hud_phase("heat_results")
	_play_sfx("play_finish_fanfare")


func _enter_cup_end_phase() -> void:
	_destroy_blueprint_trap()
	_course.set_prep_highlights_visible(false)
	_release_mouse_capture()
	_hitstop_timer = 0.0
	_podium_anim_time = 0.0
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if lr != null:
		lr.jump_held = false
	_activate_victory_podium(0.0)
	_set_hud_phase("cup_end")
	_play_sfx("play_finish_fanfare")


func _activate_victory_podium(anim_t: float) -> void:
	if _course == null or _camera == null:
		return
	var spots: Array[Vector3] = _course.get_podium_spots()
	var ordered: Array[ToyRacer3D] = _get_podium_ordered_racers()
	var podium_modes: Array[String] = ["podium_1", "podium_2", "podium_3"]
	var podium_yaws: Array[float] = [PI, PI + 0.16, PI - 0.16]
	for i: int in range(ordered.size()):
		var r: ToyRacer3D = ordered[i]
		if r == null:
			continue
		if i < 3 and i < spots.size():
			r.visible = true
			r.set_badge_visible(true)
			r.set_pose_override(spots[i], podium_yaws[i], podium_modes[i], anim_t + float(i) * 0.25)
		else:
			r.visible = false
			r.set_badge_visible(false)
	_course.set_podium_confetti_active(true)
	var cam_pose: Dictionary = _course.get_podium_camera_pose()
	_camera.fov = float(cam_pose.get("fov", 44.0))
	_camera.global_position = cam_pose.get("pos", _camera.global_position) as Vector3
	_camera.look_at(cam_pose.get("look_at", Vector3(0.0, 6.65, -172.0)) as Vector3, Vector3.UP)


func _get_podium_ordered_racers() -> Array[ToyRacer3D]:
	var out: Array[ToyRacer3D] = []
	var used: Dictionary = {}
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("get_standings"):
		var st: Array = ms.call("get_standings") as Array
		for entry_v: Variant in st:
			if typeof(entry_v) == TYPE_DICTIONARY:
				var pid: String = str((entry_v as Dictionary).get("id", ""))
				var r: ToyRacer3D = _racer_by_id.get(pid) as ToyRacer3D
				if r != null and not used.has(pid):
					out.append(r)
					used[pid] = true
	for r: ToyRacer3D in _racers:
		if r != null and not used.has(r.player_id):
			out.append(r)
	return out


func _spawn_racers_from_match_state(show_badges: bool) -> void:
	_clear_racers()
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	var players_arr: Array = ms.get("players") as Array
	var spawns: Array[Vector3] = _course.get_spawn_positions(players_arr.size())
	for i: int in range(players_arr.size()):
		var pinfo: Dictionary = players_arr[i] as Dictionary
		var r: ToyRacer3D = _instantiate_racer(pinfo)
		r.is_local_player = (r.player_id == _local_player_id)
		r.set_badge_visible(show_badges and not r.is_local_player)
		r.shove_requested.connect(_on_racer_shove_requested)
		r.dive_performed.connect(_on_racer_dive_performed)
		r.jumped.connect(_on_racer_jumped)
		r.landed.connect(_on_racer_landed)
		r.heavy_hit_received.connect(_on_racer_heavy_hit_received)
		r.fell_into_void.connect(_on_racer_fell_into_void)
		_racers_root.add_child(r)
		_racers.append(r)
		_racer_by_id[r.player_id] = r
		r.reset_for_heat(spawns[i % spawns.size()], 0.0)
		if not bool(pinfo.get("is_human", false)):
			var ai_script: GDScript = load(BOT_AI_SCRIPT_PATH) as GDScript
			var ai: BotRacerAI = ai_script.new(i + 1) as BotRacerAI if ai_script != null else BotRacerAI.new(i + 1)
			_bot_ais[r.player_id] = ai


func _reset_racers_to_start() -> void:
	var spawns: Array[Vector3] = _course.get_spawn_positions(_racers.size())
	for i: int in range(_racers.size()):
		_racers[i].reset_for_heat(spawns[i % spawns.size()], 0.0)


func _instantiate_racer(info: Dictionary) -> ToyRacer3D:
	var r_script: GDScript = load(RACER_SCRIPT_PATH) as GDScript
	var r: ToyRacer3D = r_script.new() as ToyRacer3D if r_script != null else ToyRacer3D.new()
	r.configure_player(info)
	return r


func _clear_racers() -> void:
	for r: ToyRacer3D in _racers:
		if is_instance_valid(r):
			r.queue_free()
	_racers.clear()
	_racer_by_id.clear()
	_bot_ais.clear()


func _clear_traps() -> void:
	for t: SurfaceTrap3D in _placed_traps:
		if is_instance_valid(t):
			t.queue_free()
	_placed_traps.clear()
	_trap_by_instance_id.clear()
	if _course != null:
		_course.clear_all_socket_occupancy()


func _clear_capture_extras() -> void:
	if _capture_root == null:
		return
	for ch: Node in _capture_root.get_children():
		ch.queue_free()


func _sync_persistent_traps_to_world() -> void:
	_clear_traps()
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	var saved_list: Array = ms.call("get_persistent_traps") as Array
	for td_v: Variant in saved_list:
		if typeof(td_v) == TYPE_DICTIONARY:
			_spawn_trap_node_from_data(td_v as Dictionary)


func _spawn_trap_node_from_data(td: Dictionary) -> SurfaceTrap3D:
	var inst_id: String = str(td.get("instance_id", ""))
	if not inst_id.is_empty() and _trap_by_instance_id.has(inst_id):
		return _trap_by_instance_id[inst_id] as SurfaceTrap3D

	var tid: String = str(td.get("trap_id", "spring_flipper"))
	var owner_id: String = str(td.get("owner_id", ""))
	var surf: String = str(td.get("surface", "floor"))
	var sector_idx: int = int(td.get("sector", 0))
	var sid: String = str(td.get("socket_id", ""))
	var rot_steps: int = int(td.get("rot_steps", int(round(float(td.get("rotation_deg", 0.0)) / 90.0))))

	var sock_pos: Vector3 = Vector3.ZERO
	var sock_norm: Vector3 = Vector3.UP if surf == "floor" else (Vector3.DOWN if surf == "overhead" else Vector3.RIGHT)
	if td.has("position") and typeof(td.get("position")) == TYPE_ARRAY:
		var pa: Array = td.get("position") as Array
		if pa.size() >= 3:
			sock_pos = Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	elif td.has("position") and td.get("position") is Vector3:
		sock_pos = td.get("position") as Vector3

	var sock: Dictionary = _course.get_socket(sid) if not sid.is_empty() else {}
	if sock.is_empty():
		sock = _course.find_nearest_socket_for_pos(sock_pos, surf, 3.0)
	if not sock.is_empty():
		sid = str(sock.get("id", sid))
		sock_pos = sock.get("position", sock_pos) as Vector3
		sock_norm = sock.get("normal", sock_norm) as Vector3
		sector_idx = int(sock.get("sector", sector_idx))

	var owner_col: Color = Color("#FF7A1A")
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and not owner_id.is_empty() and owner_id != "workshop":
		var pinfo: Dictionary = ms.call("get_player", owner_id) as Dictionary
		if not pinfo.is_empty():
			owner_col = Color.from_string(str(pinfo.get("color_hex", "#FF4F87")), Color("#FF4F87"))

	var t_script: GDScript = load(TRAP_SCRIPT_PATH) as GDScript
	var trap_node: SurfaceTrap3D = t_script.new() as SurfaceTrap3D if t_script != null else SurfaceTrap3D.new()
	trap_node.setup(tid, surf, sock_norm, rot_steps, owner_id, owner_col, inst_id, sid, sector_idx)
	trap_node.position = sock_pos
	_traps_root.add_child(trap_node)
	_placed_traps.append(trap_node)
	if not inst_id.is_empty():
		_trap_by_instance_id[inst_id] = trap_node
	if not sid.is_empty():
		_course.mark_socket_occupied(sid, inst_id)
	return trap_node


# --- PREP OMD Blueprint & Placement ---

func _get_selected_trap_id() -> String:
	return ALL_TRAP_IDS[clampi(_selected_trap_idx, 0, ALL_TRAP_IDS.size() - 1)]


func _get_trap_surface(tid: String) -> String:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("get_trap_def"):
		var def_v: Variant = ms.call("get_trap_def", tid)
		if typeof(def_v) == TYPE_DICTIONARY:
			return str((def_v as Dictionary).get("surface", "floor"))
	if tid == "boxing_wall" or tid == "wind_turbine":
		return "wall"
	if tid == "pendulum_mallet":
		return "overhead"
	return "floor"


func _rebuild_blueprint_trap() -> void:
	_destroy_blueprint_trap()
	var tid: String = _get_selected_trap_id()
	var surf: String = _get_trap_surface(tid)
	var t_script: GDScript = load(TRAP_SCRIPT_PATH) as GDScript
	_blueprint_trap = t_script.new() as SurfaceTrap3D if t_script != null else SurfaceTrap3D.new()
	var default_norm: Vector3 = Vector3.UP if surf == "floor" else (Vector3.DOWN if surf == "overhead" else Vector3.RIGHT)
	_blueprint_trap.setup(tid, surf, default_norm, _trap_rot_steps, _local_player_id, Color("#00F0FF"))
	_blueprint_trap.set_blueprint_mode(true, true)
	_blueprint_trap.visible = false
	_traps_root.add_child(_blueprint_trap)


func _destroy_blueprint_trap() -> void:
	if _blueprint_trap != null and is_instance_valid(_blueprint_trap):
		_blueprint_trap.queue_free()
	_blueprint_trap = null


func _refresh_prep_highlights() -> void:
	if _course == null:
		return
	var surf: String = _get_trap_surface(_get_selected_trap_id())
	_course.set_prep_highlights_visible(true, surf)


func _update_blueprint_raycast() -> void:
	if _blueprint_trap == null or _camera == null or _course == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var aim_pt: Vector2 = vp_size * 0.5
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		aim_pt = get_viewport().get_mouse_position()
	var ray_from: Vector3 = _camera.project_ray_origin(aim_pt)
	var ray_dir: Vector3 = _camera.project_ray_normal(aim_pt)
	var ray_to: Vector3 = ray_from + ray_dir * RAYCAST_RANGE_M

	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_from, ray_to, CourseSkyDash.TRAP_SOCKET_MASK)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space.intersect_ray(query)

	if hit.is_empty():
		_blueprint_trap.visible = false
		_hovered_socket_id = ""
		_hovered_valid = false
		_hovered_error_key = "ui.trap.err_out_of_zone"
		return

	var collider: Object = hit.get("collider") as Object
	var sid: String = ""
	if collider is Node and (collider as Node).has_meta("socket_id"):
		sid = str((collider as Node).get_meta("socket_id"))
	var sock: Dictionary = _course.get_socket(sid)
	if sock.is_empty():
		_blueprint_trap.visible = false
		_hovered_socket_id = ""
		_hovered_valid = false
		_hovered_error_key = "ui.trap.err_out_of_zone"
		return

	var tid: String = _get_selected_trap_id()
	var vres: Dictionary = _course.validate_socket_placement(sid, tid)
	var is_ok: bool = bool(vres.get("ok", false))
	var err_key: String = str(vres.get("error_key", ""))
	var surf: String = str(sock.get("surface", "floor"))
	var sock_pos: Vector3 = sock.get("position", Vector3.ZERO) as Vector3
	var sock_norm: Vector3 = sock.get("normal", Vector3.UP) as Vector3

	_hovered_socket_id = sid
	_hovered_valid = is_ok
	_hovered_error_key = err_key

	if _blueprint_trap.surface != surf:
		_blueprint_trap.setup(tid, surf, sock_norm, _trap_rot_steps, _local_player_id, Color("#00F0FF"))
	else:
		_blueprint_trap.set_rotation_steps(_trap_rot_steps)
	_blueprint_trap.position = sock_pos
	_blueprint_trap.set_blueprint_mode(true, is_ok)
	_blueprint_trap.visible = true


func _try_place_hovered_trap() -> void:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null or _place_cooldown > 0.0:
		return
	var rem: int = int(ms.call("get_traps_remaining", _local_player_id))
	if rem <= 0:
		_show_toast(_loc("ui.trap.err_no_budget"))
		_play_sfx("play_trap_invalid")
		return
	if _hovered_socket_id.is_empty() or not _hovered_valid:
		_show_toast(_loc(_hovered_error_key if not _hovered_error_key.is_empty() else "ui.trap.err_out_of_zone"))
		_play_sfx("play_trap_invalid")
		return

	var tid: String = _get_selected_trap_id()
	var sock: Dictionary = _course.get_socket(_hovered_socket_id)
	var pos: Vector3 = sock.get("position", Vector3.ZERO) as Vector3
	var data: Dictionary = {
		"trap_id": tid,
		"owner_id": _local_player_id,
		"socket_id": _hovered_socket_id,
		"sector": int(sock.get("sector", 0)),
		"surface": str(sock.get("surface", "floor")),
		"position": [pos.x, pos.y, pos.z],
		"rot_steps": _trap_rot_steps,
		"rotation_deg": float(_trap_rot_steps * 90),
	}
	var saved: Dictionary = ms.call("record_placed_trap", data) as Dictionary
	_spawn_trap_node_from_data(saved)
	_place_cooldown = 0.16
	_play_sfx("play_trap_place")
	_show_toast(_loc("ui.trap.placed_toast", {"trap": _loc("trap.%s.name" % tid)}), 1.8)

	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online")):
		net.call("send_game_message", {"type": "TRAP_PLACED", "trap": saved}, true)

	_refresh_prep_highlights()
	_update_blueprint_raycast()
	_push_prep_hud_update()


func _schedule_bot_prep_placements() -> void:
	_bot_prep_queue.clear()
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	var players_arr: Array = ms.get("players") as Array
	var net: Node = get_node_or_null("/root/NetworkManager")
	var is_auth: bool = net == null or bool(net.call("is_authority"))
	if not is_auth:
		return

	for pv: Variant in players_arr:
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_human", false)):
			continue
		var pid: String = str(p.get("id", ""))
		var rem: int = int(ms.call("get_traps_remaining", pid))
		for k: int in range(rem):
			var delay_at: float = randf_range(3.0, PREP_DURATION_SEC - 3.0)
			_bot_prep_queue.append({"pid": pid, "at_time_left": delay_at})


func _process_bot_prep_queue() -> void:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	for i: int in range(_bot_prep_queue.size() - 1, -1, -1):
		var item: Dictionary = _bot_prep_queue[i]
		if _phase_timer <= float(item.get("at_time_left", 0.0)):
			_bot_prep_queue.remove_at(i)
			var pid: String = str(item.get("pid", ""))
			_place_auto_trap_for_player(pid)


func _auto_fill_remaining_local_traps() -> void:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null:
		return
	var net: Node = get_node_or_null("/root/NetworkManager")
	var is_auth: bool = net == null or bool(net.call("is_authority"))
	var rem_local: int = int(ms.call("get_traps_remaining", _local_player_id))
	for k: int in range(rem_local):
		_place_auto_trap_for_player(_local_player_id)
	if is_auth:
		for pv: Variant in (ms.get("players") as Array):
			var p: Dictionary = pv as Dictionary
			if not bool(p.get("is_human", false)):
				var pid: String = str(p.get("id", ""))
				var rem: int = int(ms.call("get_traps_remaining", pid))
				for k: int in range(rem):
					_place_auto_trap_for_player(pid)


func _place_auto_trap_for_player(pid: String) -> void:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms == null or int(ms.call("get_traps_remaining", pid)) <= 0:
		return
	var ai: BotRacerAI = _bot_ais.get(pid) as BotRacerAI
	if ai == null:
		ai = BotRacerAI.new(pid.hash())
	var pick: Dictionary = ai.pick_trap_placement(_course)
	if pick.is_empty():
		return
	var sid: String = str(pick.get("socket_id", ""))
	var sock: Dictionary = _course.get_socket(sid)
	if sock.is_empty():
		return
	var pos: Vector3 = sock.get("position", Vector3.ZERO) as Vector3
	var tid: String = str(pick.get("trap_id", "spring_flipper"))
	var rsteps: int = int(pick.get("rot_steps", 0))
	var saved: Dictionary = ms.call("record_placed_trap", {
		"trap_id": tid,
		"owner_id": pid,
		"socket_id": sid,
		"sector": int(sock.get("sector", 0)),
		"surface": str(sock.get("surface", "floor")),
		"position": [pos.x, pos.y, pos.z],
		"rot_steps": rsteps,
		"rotation_deg": float(rsteps * 90),
	}) as Dictionary
	_spawn_trap_node_from_data(saved)
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online")):
		net.call("send_game_message", {"type": "TRAP_PLACED", "trap": saved}, true)


# --- Input & Process ---

func _unhandled_input(event: InputEvent) -> void:
	if _is_capture_mode or _is_paused or _is_modal_blocking():
		return
	var phase: int = _get_phase()
	if phase != MatchState.Phase.PREP and phase != MatchState.Phase.RACE:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var sens: float = 1.0
		var inv_y: bool = false
		var setm: Node = get_node_or_null("/root/SettingsManager")
		if setm != null:
			sens = clampf(float(setm.get("mouse_sensitivity")), 0.5, 2.5)
			inv_y = bool(setm.get("invert_y"))
		_cam_yaw -= mm.relative.x * 0.0042 * sens
		var y_sign: float = 1.0 if inv_y else -1.0
		_cam_pitch = clampf(_cam_pitch + mm.relative.y * 0.0036 * sens * y_sign, -0.95, 0.25)

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if phase == MatchState.Phase.PREP:
				if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
					_trap_rot_steps = posmod(_trap_rot_steps + 1, 4)
					_play_sfx("play_trap_rotate")
				elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					_trap_rot_steps = posmod(_trap_rot_steps - 1, 4)
					_play_sfx("play_trap_rotate")
				elif mb.button_index == MOUSE_BUTTON_LEFT:
					_try_place_hovered_trap()
			elif phase == MatchState.Phase.RACE:
				if mb.button_index == MOUSE_BUTTON_RIGHT:
					var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
					if lr != null:
						lr.dive_just_pressed = true

	elif event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		if phase == MatchState.Phase.PREP:
			if kev.keycode == KEY_R:
				_trap_rot_steps = posmod(_trap_rot_steps + 1, 4)
				_play_sfx("play_trap_rotate")
			elif kev.keycode == KEY_Q or kev.keycode == KEY_TAB:
				_selected_trap_idx = (_selected_trap_idx + 1) % ALL_TRAP_IDS.size()
				_trap_rot_steps = 0
				_rebuild_blueprint_trap()
				_refresh_prep_highlights()
				_play_sfx("play_trap_rotate")
			elif kev.keycode == KEY_1:
				_teleport_to_sector(0)
			elif kev.keycode == KEY_2:
				_teleport_to_sector(1)
			elif kev.keycode == KEY_3:
				_teleport_to_sector(2)


func _teleport_to_sector(idx: int) -> void:
	_active_sector_idx = clampi(idx, 0, 2)
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if lr != null:
		lr.global_position = _course.get_sector_anchor(_active_sector_idx)
		lr.velocity = Vector3.ZERO
	_play_sfx("play_ui_click")


func _process(delta: float) -> void:
	if _place_cooldown > 0.0:
		_place_cooldown = maxf(0.0, _place_cooldown - delta)
	if _bump_sfx_cd > 0.0:
		_bump_sfx_cd = maxf(0.0, _bump_sfx_cd - delta)
	if _hitstop_timer > 0.0:
		_hitstop_timer = maxf(0.0, _hitstop_timer - delta)
	if _is_capture_mode:
		return
	var phase: int = _get_phase()
	if phase == MatchState.Phase.TITLE or phase == MatchState.Phase.ROOM_LOBBY:
		_title_anim_time += delta
		_pose_title_diorama(_title_anim_time)
		return
	if phase == MatchState.Phase.HEAT_RESULTS or phase == MatchState.Phase.CUP_END:
		_podium_anim_time += delta
		_activate_victory_podium(_podium_anim_time)
		return
	var net: Node = get_node_or_null("/root/NetworkManager")
	var is_online: bool = net != null and bool(net.call("is_online"))
	if _is_paused and not is_online:
		return

	if phase == MatchState.Phase.PREP:
		_phase_timer = maxf(0.0, _phase_timer - delta)
		_handle_countdown_tick()
		if not _is_paused:
			_update_blueprint_raycast()
		_process_bot_prep_queue()
		_push_prep_hud_update()
		if _phase_timer <= 0.0:
			_enter_race_phase()
	elif phase == MatchState.Phase.RACE:
		if _hitstop_timer <= 0.0:
			_phase_timer = maxf(0.0, _phase_timer - delta)
			_race_elapsed += delta
		_handle_countdown_tick()
		_push_race_hud_update()
		_poll_network_state_sync(delta)
		if _phase_timer <= 0.0:
			_enter_heat_results_phase()

	_update_follow_camera(delta)


func _physics_process(delta: float) -> void:
	if _is_capture_mode:
		return
	var net: Node = get_node_or_null("/root/NetworkManager")
	var is_online: bool = net != null and bool(net.call("is_online"))
	if _is_paused and not is_online:
		var paused_lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
		if paused_lr != null:
			paused_lr.jump_held = false
		return
	var phase: int = _get_phase()
	if phase != MatchState.Phase.PREP and phase != MatchState.Phase.RACE:
		return
	if _hitstop_timer > 0.0 and not is_online:
		return

	_drive_local_player_input()
	if phase == MatchState.Phase.RACE:
		for r: ToyRacer3D in _racers:
			if not r.is_local_player and _bot_ais.has(r.player_id):
				var ai: BotRacerAI = _bot_ais[r.player_id] as BotRacerAI
				ai.update_racer(r, delta, _racers)
		_course.tick_obstacles(delta, _racers, true)
		for t: SurfaceTrap3D in _placed_traps:
			t.tick_live_racers(delta, _racers, _race_elapsed, true)
		_resolve_racer_soft_bumps(delta)
		_check_checkpoints_and_finish()
	else:
		for r: ToyRacer3D in _racers:
			if not r.is_local_player:
				r.move_wish = Vector3.ZERO


func _drive_local_player_input() -> void:
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if lr == null:
		return
	if _is_modal_blocking():
		lr.move_wish = Vector3.ZERO
		lr.jump_held = false
		return
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis_y: Basis = Basis(Vector3.UP, _cam_yaw)
	var fwd: Vector3 = -(basis_y * Vector3.BACK)
	var right: Vector3 = basis_y * Vector3.RIGHT
	fwd.y = 0.0
	right.y = 0.0
	var wish: Vector3 = (right * input_vec.x + fwd * (-input_vec.y))
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	lr.move_wish = wish

	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("get_effective_friction_mult"):
		lr.global_friction_mult = float(ms.call("get_effective_friction_mult"))

	lr.jump_held = Input.is_action_pressed("jump")
	if Input.is_action_just_pressed("jump"):
		lr.jump_just_pressed = true
	if Input.is_action_just_pressed("dive"):
		lr.dive_just_pressed = true
	if Input.is_action_just_pressed("grab_shove"):
		lr.shove_just_pressed = true


func _update_follow_camera(delta: float) -> void:
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if lr == null or _camera == null:
		return

	# Spring-damped landing dip
	var dt_c: float = minf(delta, 0.04)
	var dip_accel: float = -_cam_land_dip * 90.0 - _cam_land_dip_vel * 13.0
	_cam_land_dip_vel += dip_accel * dt_c
	_cam_land_dip = clampf(_cam_land_dip + _cam_land_dip_vel * dt_c, -0.36, 0.12)

	var pivot: Vector3 = lr.global_position + Vector3(0.0, 1.55 + _cam_land_dip, 0.0)
	var rot_basis: Basis = Basis(Vector3.UP, _cam_yaw) * Basis(Vector3.RIGHT, _cam_pitch)
	var cam_offset: Vector3 = rot_basis * Vector3(0.0, 0.0, _cam_dist)
	var desired: Vector3 = pivot + cam_offset
	if desired.y < 1.0:
		desired.y = 1.0
	if _course != null:
		desired = _course.clamp_camera_clearance(desired)

	# Spring-damped chase follow (snap cleanly on large respawn jumps)
	var cur_pos: Vector3 = _camera.global_position
	if cur_pos.distance_to(desired) > 14.0:
		cur_pos = desired
		_cam_vel = Vector3.ZERO
	else:
		var spring_acc: Vector3 = (desired - cur_pos) * 78.0 - _cam_vel * 16.5
		_cam_vel += spring_acc * dt_c
		cur_pos += _cam_vel * dt_c

	var shake_off: Vector3 = Vector3.ZERO
	if _cam_shake > 0.0:
		_cam_shake = maxf(0.0, _cam_shake - delta * 1.65)
		shake_off = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _cam_shake * 0.28

	_camera.global_position = cur_pos + shake_off
	_camera.look_at(pivot + Vector3(0.0, 0.35, 0.0), Vector3.UP)

	# Dynamic FOV punch during Turbo Boost, Spring Launch, and Dive
	var target_fov: float = CAM_PREP_FOV
	if _get_phase() == MatchState.Phase.RACE:
		target_fov = CAM_RACE_BASE_FOV
		var h_spd: float = Vector2(lr.velocity.x, lr.velocity.z).length()
		if lr.is_turbo_active() or h_spd > 11.5 or lr.velocity.y > 7.5:
			target_fov = CAM_RACE_BOOST_FOV
		elif lr.is_diving():
			target_fov = CAM_RACE_BASE_FOV + 7.5
		elif h_spd > 6.5:
			target_fov = CAM_RACE_BASE_FOV + clampf((h_spd - 6.5) * 0.7, 0.0, 3.0)
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(delta * 6.5, 0.0, 1.0))


func _resolve_racer_soft_bumps(delta: float) -> void:
	var count: int = _racers.size()
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	for i: int in range(count):
		var a: ToyRacer3D = _racers[i]
		if a == null or a.is_respawning:
			continue
		for j: int in range(i + 1, count):
			var b: ToyRacer3D = _racers[j]
			if b == null or b.is_respawning:
				continue
			if a.resolve_racer_bump(b, delta):
				if _bump_sfx_cd <= 0.0:
					var involves_local: bool = a.is_local_player or b.is_local_player
					var near_local: bool = lr != null and (
						a.global_position.distance_to(lr.global_position) < 7.5
						or b.global_position.distance_to(lr.global_position) < 7.5
					)
					if involves_local or near_local:
						_bump_sfx_cd = 0.18
						_play_sfx("play_shove")
						if involves_local:
							_add_screen_shake(0.08)


func _check_checkpoints_and_finish() -> void:
	var ms: Node = get_node_or_null("/root/MatchState")
	var all_finished: bool = true
	for r: ToyRacer3D in _racers:
		if r.race_finished:
			continue
		all_finished = false
		if r.global_position.z <= CourseSkyDash.CHECKPOINT_1_Z and r.checkpoint_index < 1:
			r.update_checkpoint(1, _course.get_checkpoint_pos(1))
			if r.is_local_player:
				_play_sfx("play_checkpoint_chime")
				_show_toast(_loc("ui.race.checkpoint"), 1.6)
		if r.global_position.z <= CourseSkyDash.CHECKPOINT_2_Z and r.checkpoint_index < 2:
			r.update_checkpoint(2, _course.get_checkpoint_pos(2))
			if r.is_local_player:
				_play_sfx("play_checkpoint_chime")
				_show_toast(_loc("ui.race.checkpoint"), 1.6)
		if r.global_position.z <= CourseSkyDash.FINISH_Z and not r.race_finished:
			r.race_finished = true
			if ms != null:
				ms.call("resolve_finish", r.player_id)
				var pinfo: Dictionary = ms.call("get_player", r.player_id) as Dictionary
				r.finish_rank = int(pinfo.get("heat_finish_rank", 1))
			r.spawn_toy_burst(r.global_position + Vector3(0.0, 1.1, 0.0), 18)
			if r.is_local_player:
				_play_sfx("play_finish_fanfare")
				_show_toast(_loc("ui.race.finished"), 2.4)
			if not _first_finish_timer_started:
				_first_finish_timer_started = true
				_phase_timer = minf(_phase_timer, POST_FIRST_FINISH_SEC)
	if all_finished and _racers.size() > 0:
		_enter_heat_results_phase()


# --- Racer Signal Handlers ---

func _on_racer_jumped(racer: ToyRacer3D) -> void:
	if racer.is_local_player:
		_play_sfx("play_jump")


func _on_racer_landed(racer: ToyRacer3D, impact_speed: float) -> void:
	if racer.is_local_player and impact_speed > 2.2:
		_cam_land_dip_vel -= clampf(impact_speed * 0.16, 0.35, 1.85)


func _on_racer_heavy_hit_received(racer: ToyRacer3D, magnitude: float) -> void:
	if racer.is_local_player:
		_add_screen_shake(clampf(magnitude * 0.018, 0.16, 0.34))
		_trigger_hitstop(HITSTOP_DURATION_SEC)


func _on_racer_dive_performed(racer: ToyRacer3D) -> void:
	if racer.is_local_player:
		_play_sfx("play_dive")


func _on_racer_shove_requested(attacker: ToyRacer3D, origin: Vector3, forward_dir: Vector3) -> void:
	if attacker.is_local_player:
		_play_sfx("play_shove")
	var ms: Node = get_node_or_null("/root/MatchState")
	var kb_mult: float = float(ms.call("get_effective_knockback_mult")) if ms != null else 1.0
	var connected_local: bool = false
	for other: ToyRacer3D in _racers:
		if other == attacker or other.is_respawning or other.race_finished:
			continue
		var rel: Vector3 = (other.global_position + Vector3(0.0, 0.7, 0.0)) - origin
		if rel.length() <= ToyRacer3D.SHOVE_RANGE + 0.35 and rel.normalized().dot(forward_dir) >= 0.25:
			other.apply_knockback(forward_dir * (10.5 * kb_mult) + Vector3(0.0, 4.2, 0.0), 0.32, true)
			if attacker.is_local_player:
				connected_local = true
			if ms != null:
				ms.call("record_shove_assist", other.player_id, attacker.player_id, _race_elapsed)
	if connected_local:
		_add_screen_shake(0.14)
		_trigger_hitstop(HITSTOP_DURATION_SEC)


func _on_racer_fell_into_void(racer: ToyRacer3D) -> void:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		ms.call("resolve_takedown", racer.player_id, "", _race_elapsed)
	racer.trigger_ko_respawn(true)
	if racer.is_local_player:
		_play_sfx("play_ko_pop")
		_add_screen_shake(0.28)


# --- Network Sync ---

func _poll_network_state_sync(delta: float) -> void:
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net == null or not bool(net.call("is_online")):
		return
	_net_sync_accum += delta
	if _net_sync_accum < (1.0 / NET_STATE_HZ):
		return
	_net_sync_accum = 0.0
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	if lr == null:
		return
	net.call("send_game_message", {
		"type": "RACER_STATE",
		"player_id": lr.player_id,
		"pos": [lr.global_position.x, lr.global_position.y, lr.global_position.z],
		"yaw": lr.get_facing_yaw(),
		"vel": [lr.velocity.x, lr.velocity.y, lr.velocity.z],
	}, false)


func _on_network_message(sender_key: String, msg: Dictionary) -> void:
	var mtype: String = str(msg.get("type", ""))
	var net: Node = get_node_or_null("/root/NetworkManager")
	var relay_host: bool = net != null and bool(net.call("is_online")) and bool(net.get("is_host"))
	match mtype:
		"CUP_INIT":
			var pdefs_raw: Array = msg.get("players", []) as Array
			var pdefs: Array[Dictionary] = []
			for pv: Variant in pdefs_raw:
				if typeof(pv) == TYPE_DICTIONARY:
					pdefs.append(pv as Dictionary)
			_start_new_cup(
				pdefs,
				str(msg.get("course_id", "sky_dash")),
				int(msg.get("heats_count", 3)),
				bool(msg.get("twists_enabled", true))
			)
		"TRAP_PLACED":
			var td: Dictionary = msg.get("trap", {}) as Dictionary
			var ms: Node = get_node_or_null("/root/MatchState")
			if ms != null and not td.is_empty():
				var saved: Dictionary = ms.call("record_placed_trap", td) as Dictionary
				_spawn_trap_node_from_data(saved)
				if relay_host:
					net.call("broadcast", {"type": "TRAP_PLACED", "trap": saved}, true, sender_key)
		"RACER_STATE":
			var pid: String = str(msg.get("player_id", ""))
			if pid == _local_player_id:
				return
			var target: ToyRacer3D = _racer_by_id.get(pid) as ToyRacer3D
			if target != null:
				var pa: Array = msg.get("pos", []) as Array
				if pa.size() >= 3:
					target.global_position = target.global_position.lerp(Vector3(float(pa[0]), float(pa[1]), float(pa[2])), 0.45)
				target.set_facing_yaw(float(msg.get("yaw", target.get_facing_yaw())))
			if relay_host:
				net.call("broadcast", msg, false, sender_key)


# --- HUD Push Helpers ---

func _set_hud_phase(phase_name: String) -> void:
	if _hud != null and _hud.has_method("set_phase_view"):
		_hud.call("set_phase_view", phase_name)


func _push_prep_hud_update() -> void:
	if _hud == null or not _hud.has_method("update_prep_hud"):
		return
	var ms: Node = get_node_or_null("/root/MatchState")
	var heat_num: int = int(ms.get("current_heat")) if ms != null else 1
	var traps_left: int = int(ms.call("get_traps_remaining", _local_player_id)) if ms != null else 1
	var tid: String = _get_selected_trap_id()
	var surf_label: String = _loc("trap.surface.%s" % _get_trap_surface(tid))
	var hint: String = "%s · %s" % [surf_label, _loc("ui.prep.place")] if (_hovered_valid or _hovered_socket_id.is_empty()) else _loc(_hovered_error_key)
	_hud.call(
		"update_prep_hud",
		_phase_timer,
		heat_num,
		traps_left,
		ALL_TRAP_IDS,
		_selected_trap_idx,
		_hovered_valid,
		hint
	)


func _push_race_hud_update() -> void:
	if _hud == null or not _hud.has_method("update_race_hud"):
		return
	var ms: Node = get_node_or_null("/root/MatchState")
	var heat_num: int = int(ms.get("current_heat")) if ms != null else 1
	var total_heats: int = int(ms.get("heats_count")) if ms != null else 3
	var twist_id: String = str(ms.get("active_twist_id")) if ms != null else ""
	var lr: ToyRacer3D = _racer_by_id.get(_local_player_id) as ToyRacer3D
	var my_rank: int = _compute_live_rank(_local_player_id)
	_hud.call(
		"update_race_hud",
		heat_num,
		total_heats,
		_phase_timer,
		my_rank,
		maxi(1, _racers.size()),
		twist_id,
		lr.get_dive_cooldown() if lr != null else 0.0,
		lr.get_shove_cooldown() if lr != null else 0.0,
		lr.is_respawning if lr != null else false,
		lr.get_respawn_time_left() if lr != null else 0.0
	)


func _compute_live_rank(pid: String) -> int:
	var ordered: Array[ToyRacer3D] = _racers.duplicate()
	ordered.sort_custom(func(a: ToyRacer3D, b: ToyRacer3D) -> bool:
		if a.race_finished != b.race_finished:
			return a.race_finished
		if a.race_finished and b.race_finished:
			return a.finish_rank < b.finish_rank
		return a.global_position.z < b.global_position.z
	)
	for i: int in range(ordered.size()):
		if ordered[i].player_id == pid:
			return i + 1
	return 1


func _handle_countdown_tick() -> void:
	var sec: int = ceili(_phase_timer)
	if sec <= 5 and sec >= 1 and sec != _last_tick_sec:
		_last_tick_sec = sec
		_play_sfx("play_tick", sec <= 3)


func _show_toast(msg: String, duration: float = 2.4) -> void:
	if _hud != null and _hud.has_method("show_toast"):
		_hud.call("show_toast", msg, duration)


func _add_screen_shake(amt: float) -> void:
	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null and not bool(setm.get("screen_shake")):
		return
	_cam_shake = minf(0.8, _cam_shake + amt)


func _trigger_hitstop(duration_sec: float = HITSTOP_DURATION_SEC) -> void:
	if _is_capture_mode or _is_paused:
		return
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online")):
		return
	_hitstop_timer = maxf(_hitstop_timer, duration_sec)


func _is_modal_blocking() -> bool:
	if _hud != null and _hud.has_method("is_modal_blocking_input"):
		return bool(_hud.call("is_modal_blocking_input"))
	return false


func _get_phase() -> int:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		return int(ms.get("phase"))
	return MatchState.Phase.TITLE


func _sync_mouse_capture() -> void:
	if _is_capture_mode or _is_paused or _is_script_or_headless() or _is_modal_blocking():
		_release_mouse_capture()
		return
	var phase: int = _get_phase()
	if phase == MatchState.Phase.PREP or phase == MatchState.Phase.RACE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_release_mouse_capture()


func _release_mouse_capture() -> void:
	if not _is_script_or_headless():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _is_script_or_headless() -> bool:
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		return true
	for arg: String in OS.get_cmdline_args():
		if arg == "--script" or arg == "-s":
			return true
	return false


func _play_sfx(method_name: String, arg_val: Variant = null) -> void:
	var af: Node = get_node_or_null("/root/AudioFoley")
	if af == null or not af.has_method(method_name):
		return
	if arg_val != null:
		af.call(method_name, arg_val)
	else:
		af.call(method_name)


func _loc(key: String, args: Dictionary = {}) -> String:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("t"):
		return str(loc_node.call("t", key, args))
	return key


# --- Deterministic 14-Shot Visual QA Framing ---

func setup_capture_pose(mode: String) -> void:
	_is_capture_mode = true
	get_tree().paused = false
	_is_paused = false
	_release_mouse_capture()
	_clear_capture_extras()
	_clear_traps()
	_destroy_blueprint_trap()
	_course.configure_lane_width(6)
	_course.set_podium_confetti_active(false)

	var ms: Node = get_node_or_null("/root/MatchState")
	var m: String = mode.strip_edges().to_lower()

	match m:
		"title", "settings_display", "settings_audio", "settings_controls", "multiplayer_modal", "room_lobby", "workshop_modal":
			_enter_title_showcase()
			_is_capture_mode = true
			_course.set_capture_obstacles(0.45, 0.20, 0.0, 0.6)
			_pose_title_diorama(0.6)

		"prep_floor_snap":
			if ms != null:
				ms.call("seed_qa_cup", "prep")
			_spawn_qa_showcase_racers(1, false)
			_course.set_prep_highlights_visible(true, "floor")
			_course.set_capture_obstacles(0.35, 0.0, 0.0, 0.3)
			# Existing placed ice_slip for contrast
			_spawn_trap_node_from_data({
				"instance_id": "qa_ice_1", "trap_id": "ice_slip", "owner_id": "ai-1",
				"surface": "floor", "socket_id": "f_-2_12", "rot_steps": 0,
			})
			# Glowing electric-cyan blueprint snapped onto sector 1 floor tile
			var bp: SurfaceTrap3D = _spawn_capture_blueprint("spring_flipper", "floor", "f_0_12", 0, true)
			if bp != null:
				bp.visible = true
			_racers[0].set_pose_override(Vector3(-3.2, 0.0, -8.2), 0.25, "idle", 0.2)
			_camera.fov = 54.0
			_camera.global_position = Vector3(-2.6, 4.10, -4.6)
			_camera.look_at(Vector3(0.2, 0.35, -13.0), Vector3.UP)

		"prep_wall_snap":
			if ms != null:
				ms.call("seed_qa_cup", "prep")
			_spawn_qa_showcase_racers(1, false)
			_course.set_prep_highlights_visible(true, "wall")
			_course.set_capture_obstacles(0.35, 0.0, 0.35, 0.5)
			var pen: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_pen_w", "trap_id": "pendulum_mallet", "owner_id": "ai-2",
				"surface": "overhead", "socket_id": "o_0_78", "rot_steps": 0,
			})
			if pen != null:
				pen.set_capture_anim(0.72)
			_spawn_trap_node_from_data({
				"instance_id": "qa_turbo_w", "trap_id": "turbo_boost", "owner_id": "ai-1",
				"surface": "floor", "socket_id": "f_2_72", "rot_steps": 0,
			})
			_spawn_capture_blueprint("boxing_wall", "wall", "w_L_72", 0, true)
			_racers[0].set_pose_override(Vector3(2.4, 0.0, -69.2), 0.65, "idle", 0.1)
			_camera.fov = 55.0
			_camera.global_position = Vector3(2.8, 3.60, -64.8)
			_camera.look_at(Vector3(-2.2, 1.55, -73.8), Vector3.UP)

		"race_sweeper_seesaw":
			if ms != null:
				ms.call("seed_qa_cup", "race")
			_spawn_qa_showcase_racers(6, true)
			_racers[0].set_badge_visible(false)
			_course.set_prep_highlights_visible(false)
			_course.set_capture_obstacles(0.18, 0.25, 0.0, 0.8)
			_racers[0].set_pose_override(Vector3(-0.9, 1.45, -27.2), 0.0, "jump", 0.4)
			_racers[0].spawn_dust_puff(Vector3(-0.9, 0.14, -27.2), 5, 1.05)
			_racers[1].set_pose_override(Vector3(1.8, 1.15, -28.4), -0.1, "jump", 0.9)
			_racers[1].spawn_impact_ring(Vector3(1.8, 0.65, -28.4), Color("#FFD43B"))
			_racers[2].set_pose_override(Vector3(-2.3, 0.0, -32.2), 0.08, "run", 1.2)
			_racers[2].spawn_dust_puff(Vector3(-2.3, 0.12, -31.7), 3, 0.72)
			_racers[3].set_pose_override(Vector3(1.4, 0.08, -34.0), -0.05, "dive", 0.3)
			_racers[3].spawn_dust_puff(Vector3(1.4, 0.14, -33.2), 6, 1.15)
			_racers[4].set_pose_override(Vector3(-2.3, 0.96, -42.4), 0.0, "run", 0.5)
			_racers[5].set_pose_override(Vector3(2.3, 1.05, -45.2), 0.05, "run", 1.7)
			# Placed cleanly past the Z=-22 overhead gantry beam so the sweeper + dual seesaws are 100% unobstructed!
			_camera.fov = 58.0
			_camera.global_position = Vector3(-1.4, 3.65, -23.6)
			_camera.look_at(Vector3(0.2, 1.0, -40.5), Vector3.UP)

		"race_trap_combo":
			if ms != null:
				ms.call("seed_qa_cup", "race")
			_spawn_qa_showcase_racers(5, true)
			_racers[0].set_badge_visible(false)
			_course.set_prep_highlights_visible(false)
			_course.set_capture_obstacles(0.4, 0.1, 1.1, 1.2)
			var spr: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_spr_c", "trap_id": "spring_flipper", "owner_id": "p-1",
				"surface": "floor", "socket_id": "f_0_76", "rot_steps": 0,
			})
			if spr != null:
				spr.set_capture_anim(0.95)
			var box_t: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_box_c", "trap_id": "boxing_wall", "owner_id": "ai-1",
				"surface": "wall", "socket_id": "w_R_76", "rot_steps": 0,
			})
			if box_t != null:
				box_t.set_capture_anim(1.0)
			var mal: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_mal_c", "trap_id": "pendulum_mallet", "owner_id": "ai-3",
				"surface": "overhead", "socket_id": "o_0_78", "rot_steps": 0,
			})
			if mal != null:
				mal.set_capture_anim(0.75)
			_spawn_trap_node_from_data({
				"instance_id": "qa_ice_c", "trap_id": "ice_slip", "owner_id": "ai-2",
				"surface": "floor", "socket_id": "f_-2_72", "rot_steps": 0,
			})
			_racers[0].set_pose_override(Vector3(-1.4, 0.0, -73.0), 0.18, "run", 0.6)
			_racers[0].spawn_dust_puff(Vector3(-1.4, 0.12, -72.5), 3, 0.72)
			_racers[1].set_pose_override(Vector3(0.4, 2.35, -76.6), -0.4, "launched", 0.8)
			_racers[1].spawn_toy_burst(Vector3(0.4, 2.2, -76.6), 16)
			_racers[1].spawn_impact_ring(Vector3(0.4, 2.1, -76.6), Color("#FFD43B"))
			_racers[1].spawn_dust_puff(Vector3(0.0, 0.25, -76.0), 6, 1.2)
			_racers[2].set_pose_override(Vector3(2.1, 0.9, -75.6), 0.6, "launched", 0.2)
			_racers[2].spawn_impact_ring(Vector3(2.3, 1.0, -75.8), Color("#FF4F87"))
			_racers[3].set_pose_override(Vector3(-2.1, 0.0, -79.2), 0.0, "run", 1.1)
			_racers[4].set_pose_override(Vector3(2.5, 0.08, -81.0), -0.1, "dive", 0.4)
			_racers[4].spawn_dust_puff(Vector3(2.5, 0.14, -80.2), 5, 1.05)
			_camera.fov = 54.0
			_camera.global_position = Vector3(-3.3, 3.65, -68.9)
			_camera.look_at(Vector3(0.85, 1.55, -77.6), Vector3.UP)

		"heat3_twist_banner":
			if ms != null:
				ms.call("seed_qa_cup", "heat3")
			_spawn_qa_showcase_racers(6, true)
			_racers[0].set_badge_visible(false)
			_course.set_prep_highlights_visible(false)
			_course.set_capture_obstacles(0.2, 0.1, 0.6, 1.8)
			var wnd: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_wnd_h3", "trap_id": "wind_turbine", "owner_id": "ai-2",
				"surface": "wall", "socket_id": "w_L_72", "rot_steps": 0,
			})
			if wnd != null:
				wnd.set_capture_anim(0.55)
			var box_h3: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_box_h3", "trap_id": "boxing_wall", "owner_id": "ai-1",
				"surface": "wall", "socket_id": "w_R_76", "rot_steps": 0,
			})
			if box_h3 != null:
				box_h3.set_capture_anim(0.85)
			var mal_h3: SurfaceTrap3D = _spawn_trap_node_from_data({
				"instance_id": "qa_mal_h3", "trap_id": "pendulum_mallet", "owner_id": "ai-3",
				"surface": "overhead", "socket_id": "o_0_78", "rot_steps": 0,
			})
			if mal_h3 != null:
				mal_h3.set_capture_anim(0.28)
			_spawn_trap_node_from_data({
				"instance_id": "qa_tur_h3", "trap_id": "turbo_boost", "owner_id": "p-1",
				"surface": "floor", "socket_id": "f_2_70", "rot_steps": 0,
			})
			_spawn_trap_node_from_data({
				"instance_id": "qa_spr_h3", "trap_id": "spring_flipper", "owner_id": "p-1",
				"surface": "floor", "socket_id": "f_0_76", "rot_steps": 0,
			})
			_racers[0].set_pose_override(Vector3(-0.2, 0.0, -70.6), 0.0, "run", 0.3)
			_racers[1].set_pose_override(Vector3(1.9, 0.0, -71.8), -0.05, "run", 0.8)
			_racers[2].set_pose_override(Vector3(-2.1, 0.85, -75.0), 0.25, "jump", 0.4)
			_racers[3].set_pose_override(Vector3(0.4, 0.0, -78.2), 0.0, "dive", 0.1)
			_racers[4].set_pose_override(Vector3(-2.6, 0.0, -80.4), 0.0, "run", 1.5)
			_racers[5].set_pose_override(Vector3(2.2, 0.0, -86.2), 0.0, "run", 1.9)
			_camera.fov = 56.0
			_camera.global_position = Vector3(0.55, 3.85, -65.5)
			_camera.look_at(Vector3(0.0, 1.55, -83.5), Vector3.UP)

		"heat_results_awards":
			if ms != null:
				ms.call("seed_qa_cup", "cup_end")
			_spawn_qa_showcase_racers(6, true)
			_course.set_prep_highlights_visible(false)
			_course.set_capture_obstacles(0.0, 0.0, 0.0, 0.55)
			var spots: Array[Vector3] = _course.get_podium_spots()
			var p_modes: Array[String] = ["podium_1", "podium_2", "podium_3"]
			var p_yaws: Array[float] = [PI, PI + 0.16, PI - 0.16]
			var p_times: Array[float] = [0.02, 0.04, 0.14]
			for i: int in range(_racers.size()):
				if i < 3 and i < spots.size():
					_racers[i].visible = true
					_racers[i].set_badge_visible(true)
					_racers[i].set_pose_override(spots[i], p_yaws[i], p_modes[i], p_times[i])
				else:
					_racers[i].visible = false
					_racers[i].set_badge_visible(false)
			_course.set_podium_confetti_active(true)
			var cam_pose: Dictionary = _course.get_podium_camera_pose()
			_camera.fov = float(cam_pose.get("fov", 46.0))
			_camera.global_position = cam_pose.get("pos", Vector3(0.35, 7.85, -159.4)) as Vector3
			_camera.look_at(cam_pose.get("look_at", Vector3(0.0, 6.72, -172.0)) as Vector3, Vector3.UP)

		"pause_menu":
			if ms != null:
				ms.call("seed_qa_cup", "race")
			_spawn_qa_showcase_racers(6, true)
			_course.set_prep_highlights_visible(false)
			_course.set_capture_obstacles(0.25, 0.2, 0.0, 0.3)
			_racers[0].set_pose_override(Vector3(-0.8, 0.0, -12.5), 0.0, "run", 0.3)
			_racers[1].set_pose_override(Vector3(1.5, 0.9, -15.6), 0.0, "jump", 0.7)
			_racers[2].set_pose_override(Vector3(-2.2, 0.0, -18.4), 0.1, "run", 1.1)
			_racers[3].set_pose_override(Vector3(2.1, 0.0, -21.2), -0.1, "dive", 0.2)
			_racers[4].set_pose_override(Vector3(-1.4, 0.0, -26.0), 0.0, "run", 1.4)
			_racers[5].set_pose_override(Vector3(0.9, 0.0, -28.6), 0.0, "run", 0.5)
			_camera.fov = 54.0
			_camera.global_position = Vector3(-2.4, 4.5, -7.2)
			_camera.look_at(Vector3(0.2, 1.1, -20.5), Vector3.UP)

		_:
			_enter_title_showcase()
			_is_capture_mode = true

	if _hud != null and _hud.has_method("show_qa_screen"):
		_hud.call("show_qa_screen", m)


func _spawn_qa_showcase_racers(count: int, show_badges: bool) -> void:
	_clear_racers()
	for i: int in range(mini(count, TITLE_SHOWCASE_RACERS.size())):
		var spec: Dictionary = TITLE_SHOWCASE_RACERS[i]
		var r: ToyRacer3D = _instantiate_racer(spec)
		r.is_controlled_externally = true
		r.set_badge_visible(show_badges)
		_racers_root.add_child(r)
		_racers.append(r)
		_racer_by_id[r.player_id] = r


func _spawn_capture_blueprint(tid: String, surf: String, socket_id: String, rot_steps: int, valid: bool) -> SurfaceTrap3D:
	var sock: Dictionary = _course.get_socket(socket_id)
	if sock.is_empty():
		return null
	var t_script: GDScript = load(TRAP_SCRIPT_PATH) as GDScript
	var bp: SurfaceTrap3D = t_script.new() as SurfaceTrap3D if t_script != null else SurfaceTrap3D.new()
	bp.setup(
		tid,
		surf,
		sock.get("normal", Vector3.UP) as Vector3,
		rot_steps,
		_local_player_id,
		Color("#00F0FF")
	)
	bp.position = sock.get("position", Vector3.ZERO) as Vector3
	bp.set_blueprint_mode(true, valid)
	_capture_root.add_child(bp)
	return bp
