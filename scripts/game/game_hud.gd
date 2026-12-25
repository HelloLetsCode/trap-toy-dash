class_name GameHUD
extends CanvasLayer
## Playful, tactile Steam party-game HUD & modal suite for Trap Toy Dash.
## Enforces heavy rounded CJK typography, chunky 3D-extruded buttons, bright
## cloud-white modals, razor-straight 260px aligned control columns, vector
## geometric icons (zero emojis), and 100% Loc.t(...) localization.

signal solo_start_requested(player_count: int)
signal room_start_requested()
signal workshop_selected(course_id: String)
signal trap_slot_selected(slot_idx: int)
signal cosmetic_changed(head_id: String, back_id: String, color_idx: int)
signal continue_heat_requested()
signal rematch_requested()
signal restart_cup_requested()
signal return_to_title_requested()
signal pause_toggled(paused: bool)

const FONT_HEAVY_PATH: String = "res://assets/fonts/GenSenRounded2TW-H.otf"
const FONT_BOLD_PATH: String = "res://assets/fonts/GenSenRounded2TW-B.otf"

# Role color palette
const COL_NAVY_INK: Color = Color("#182B49")
const COL_BODY_INK: Color = Color("#1E293B")
const COL_MUTED_INK: Color = Color("#64748B")
const COL_CLOUD_WHITE: Color = Color("#FFFFFF")
const COL_CLOUD_SUB: Color = Color("#F8FAFC")
const COL_LIP_WHITE: Color = Color("#CBD5E1")
const COL_BORDER_SOFT: Color = Color("#E2E8F0")

const COL_CORAL: Color = Color("#FF4D4F")
const COL_CORAL_HOVER: Color = Color("#FF6668")
const COL_CORAL_PRESS: Color = Color("#E6393B")
const COL_CORAL_LIP: Color = Color("#C82333")

const COL_TEAL: Color = Color("#12B8D6")
const COL_TEAL_HOVER: Color = Color("#24C9E7")
const COL_TEAL_PRESS: Color = Color("#0F9FB9")
const COL_TEAL_LIP: Color = Color("#0B7C91")

const COL_YELLOW: Color = Color("#FFD43B")
const COL_YELLOW_HOVER: Color = Color("#FFE066")
const COL_YELLOW_PRESS: Color = Color("#EFC01E")
const COL_YELLOW_LIP: Color = Color("#CC9A06")

const COL_SLATE: Color = Color("#E2E8F0")
const COL_SLATE_HOVER: Color = Color("#CBD5E1")
const COL_SLATE_PRESS: Color = Color("#B5C2D1")
const COL_SLATE_LIP: Color = Color("#94A3B8")

const COL_SCRIM: Color = Color(0.094, 0.169, 0.286, 0.44)
const COL_VALID: Color = Color("#12B8D6")
const COL_INVALID: Color = Color("#FF4D4F")

const ALIGNED_COL_W: int = 260
const SLIDER_W: int = 196
const SLIDER_GAP: int = 8
const SLIDER_READOUT_W: int = 56

const ZODIAC_HEADS: Array[String] = ["dragon", "tiger", "rabbit", "ox", "rooster", "pig"]
const BACK_ITEMS: Array[String] = [
	"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
	"rooster_wings", "pig_tail", "windup_key",
]
const PALETTE_HEX: Array[String] = [
	"#FF4F87", "#18A0FB", "#22C55E", "#FF7A1A",
	"#7C3AED", "#FACC15", "#EC4899", "#263B59",
]
const RESOLUTIONS: Array[String] = ["1280x720", "1280x800", "1600x900", "1920x1080"]
const AWARD_ORDER: Array[String] = [
	"award.champion", "award.top_trapper", "award.combo_master", "award.self_trap",
]

var _font_heavy: Font = null
var _font_bold: Font = null
var _slider_grabber_tex: ImageTexture = null
var _slider_grabber_hl_tex: ImageTexture = null
var _dropdown_arrow_tex: ImageTexture = null

var _controller: Node = null
var _phase: String = "title"
var _paused: bool = false
var _selected_player_count: int = 4
var _selected_course_id: String = "sky_dash"
var _settings_tab: int = 0
var _reset_confirm_armed: bool = false
var _reset_confirm_timer: float = 0.0
var _toast_timer: float = 0.0
var _qa_lobby_demo: bool = false
var _qa_results_demo: bool = false

var _prep_traps: Array = ["spring_flipper", "ice_slip", "turbo_boost"]
var _prep_selected_idx: int = 0
var _prep_budget_total: int = 2
var _last_prep_time: float = 15.0
var _last_prep_heat: int = 1
var _last_prep_left: int = 2
var _last_prep_valid: bool = true
var _last_prep_hint: String = ""

var _last_race_heat: int = 1
var _last_race_total_heats: int = 3
var _last_race_time: float = 68.0
var _last_race_rank: int = 1
var _last_race_total_players: int = 4
var _last_race_twist: String = ""
var _last_dive_cd: float = 0.0
var _last_shove_cd: float = 0.0
var _last_respawning: bool = false
var _last_respawn_left: float = 0.0

var _feed_items: Array[Dictionary] = []
var _lan_rooms: Array = []
var _steam_rooms: Array = []
var _connected_signals: bool = false
var _syncing_ui: bool = false

# Root layer containers
var _root: Control = null
var _phase_title: Control = null
var _phase_prep: Control = null
var _phase_race: Control = null
var _phase_results: Control = null

var _scrim: ColorRect = null
var _modal_settings: Control = null
var _modal_multiplayer: Control = null
var _modal_lobby: Control = null
var _modal_workshop: Control = null
var _modal_pause: Control = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null

# Title refs
var _logo_sub_label: Label = null
var _title_pcount_label: Label = null
var _title_pcount_chips: Array[Button] = []
var _title_btn_play: Button = null
var _title_btn_mp: Button = null
var _title_btn_ws: Button = null
var _title_btn_settings: Button = null
var _title_btn_quit: Button = null

# Settings refs
var _settings_title_label: Label = null
var _settings_tab_btns: Array[Button] = []
var _settings_tab_pages: Array[Control] = []
var _settings_aligned_rows: Array[Control] = []
var _settings_reset_btn: Button = null
var _settings_close_btn: Button = null
var _opt_window_mode: OptionButton = null
var _opt_resolution: OptionButton = null
var _btn_vsync: Button = null
var _opt_shadow: OptionButton = null
var _sld_master: HSlider = null
var _lbl_master_val: Label = null
var _sld_sfx: HSlider = null
var _lbl_sfx_val: Label = null
var _btn_muted: Button = null
var _btn_test_sfx: Button = null
var _opt_language: OptionButton = null
var _edit_nickname: LineEdit = null
var _sld_sens: HSlider = null
var _lbl_sens_val: Label = null
var _btn_invert_y: Button = null
var _btn_shake: Button = null

# Multiplayer refs
var _mp_title_label: Label = null
var _mp_host_heading: Label = null
var _mp_join_heading: Label = null
var _mp_room_name_edit: LineEdit = null
var _mp_host_port_edit: LineEdit = null
var _mp_host_cap_opt: OptionButton = null
var _mp_btn_host_lan: Button = null
var _mp_btn_host_steam: Button = null
var _mp_error_label: Label = null
var _mp_btn_refresh: Button = null
var _mp_room_list_vbox: VBoxContainer = null
var _mp_join_addr_edit: LineEdit = null
var _mp_join_port_edit: LineEdit = null
var _mp_btn_direct_join: Button = null
var _mp_aligned_rows: Array[Control] = []

# Room Lobby refs
var _lobby_title_label: Label = null
var _lobby_addr_label: Label = null
var _lobby_copy_btn: Button = null
var _lobby_players_heading: Label = null
var _lobby_players_grid: GridContainer = null
var _lobby_cosmetic_heading: Label = null
var _lobby_head_label: Label = null
var _lobby_back_label: Label = null
var _lobby_color_label: Label = null
var _lobby_head_btns: Dictionary = {}
var _lobby_back_btns: Dictionary = {}
var _lobby_color_btns: Array[Button] = []
var _lobby_opt_pcount: OptionButton = null
var _lobby_btn_fill_ai: Button = null
var _lobby_btn_twists: Button = null
var _lobby_opt_course: OptionButton = null
var _lobby_opt_heats: OptionButton = null
var _lobby_status_label: Label = null
var _lobby_btn_start: Button = null
var _lobby_btn_ready: Button = null
var _lobby_btn_leave: Button = null
var _lobby_aligned_rows: Array[Control] = []

# Workshop refs
var _ws_title_label: Label = null
var _ws_list_vbox: VBoxContainer = null
var _ws_btn_reload: Button = null
var _ws_btn_export: Button = null
var _ws_btn_steam: Button = null
var _ws_btn_close: Button = null

# Prep HUD refs
var _prep_header_label: Label = null
var _prep_budget_label: Label = null
var _prep_heat_label: Label = null
var _prep_crosshair: _CrosshairDot = null
var _prep_hint_label: Label = null
var _prep_slot_panels: Array[PanelContainer] = []
var _prep_slot_glows: Array[Panel] = []
var _prep_slot_icons: Array[_TrapIcon] = []
var _prep_slot_names: Array[Label] = []
var _prep_slot_surfaces: Array[Label] = []
var _prep_slot_surf_bgs: Array[PanelContainer] = []
var _prep_key_rotate_lbl: Label = null
var _prep_key_place_cap: Label = null
var _prep_key_place_lbl: Label = null
var _prep_key_cycle_lbl: Label = null
var _prep_key_teleport_lbl: Label = null
var _prep_page_badge: Label = null

# Race HUD refs
var _race_rank_crown: _MiniCrown = null
var _race_rank_label: Label = null
var _race_timer_label: Label = null
var _race_heat_label: Label = null
var _race_twist_wrap: VBoxContainer = null
var _race_final_banner_lbl: Label = null
var _race_twist_banner_lbl: Label = null
var _race_feed_vbox: VBoxContainer = null
var _race_move_key_lbl: Label = null
var _race_jump_key_lbl: Label = null
var _race_dive_key_lbl: Label = null
var _race_shove_key_lbl: Label = null
var _race_dive_pill: PanelContainer = null
var _race_shove_pill: PanelContainer = null
var _race_respawn_label: Label = null

# Results & Awards refs
var _results_ribbon: PanelContainer = null
var _results_title_label: Label = null
var _results_sub_label: Label = null
var _results_standings_vbox: VBoxContainer = null
var _results_awards_hbox: HBoxContainer = null
var _results_next_twist_label: Label = null
var _results_btn_primary: Button = null
var _results_btn_title: Button = null

# Pause refs
var _pause_title_label: Label = null
var _pause_online_label: Label = null
var _pause_btn_resume: Button = null
var _pause_btn_settings: Button = null
var _pause_btn_restart: Button = null
var _pause_btn_title: Button = null

# Localization-tracked labels for dynamic rows
var _loc_label_refs: Array[Dictionary] = []


# --- Custom vector geometric icon controls (zero emojis, zero missing textures) ---

class _CrosshairDot extends Control:
	var dot_color: Color = Color("#12B8D6")

	func _init() -> void:
		custom_minimum_size = Vector2(14, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_valid(valid: bool) -> void:
		dot_color = Color("#12B8D6") if valid else Color("#FF4D4F")
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		draw_circle(c, 5.5, Color("#182B49"))
		draw_circle(c, 3.6, dot_color)
		draw_circle(c + Vector2(-1.0, -1.0), 1.1, Color(1, 1, 1, 0.85))


class _MiniCrown extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(28, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(w * 0.10, h * 0.86),
			Vector2(w * 0.06, h * 0.28),
			Vector2(w * 0.30, h * 0.54),
			Vector2(w * 0.50, h * 0.10),
			Vector2(w * 0.70, h * 0.54),
			Vector2(w * 0.94, h * 0.28),
			Vector2(w * 0.90, h * 0.86),
		])
		draw_colored_polygon(pts, Color("#FFD43B"))
		var outline: PackedVector2Array = pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color("#182B49"), 2.2, true)
		draw_circle(Vector2(w * 0.50, h * 0.62), 2.1, Color("#FF4D4F"))
		draw_circle(Vector2(w * 0.26, h * 0.68), 1.6, Color("#12B8D6"))
		draw_circle(Vector2(w * 0.74, h * 0.68), 1.6, Color("#12B8D6"))


class _VerifiedSeal extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r_out: float = minf(size.x, size.y) * 0.46
		var r_in: float = r_out * 0.78
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(16):
			var ang: float = float(i) * TAU / 16.0
			var r: float = r_out if (i % 2 == 0) else r_in
			pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(pts, Color("#12B8D6"))
		var outline: PackedVector2Array = pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color("#182B49"), 1.6, true)
		draw_line(c + Vector2(-4.0, 0.2), c + Vector2(-1.0, 3.4), Color.WHITE, 2.4, true)
		draw_line(c + Vector2(-1.0, 3.4), c + Vector2(4.6, -3.2), Color.WHITE, 2.4, true)


class _TrapIcon extends Control:
	var trap_id: String = "spring_flipper"

	func _init() -> void:
		custom_minimum_size = Vector2(46, 40)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_trap_id(id: String) -> void:
		trap_id = id
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var navy: Color = Color("#182B49")
		match trap_id:
			"spring_flipper":
				# Base plate
				draw_rect(Rect2(w * 0.14, h * 0.78, w * 0.72, h * 0.16), Color("#CBD5E1"), true)
				draw_rect(Rect2(w * 0.14, h * 0.78, w * 0.72, h * 0.16), navy, false, 2.0)
				# Zigzag spring coil
				var coil: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.30, h * 0.78),
					Vector2(w * 0.70, h * 0.66),
					Vector2(w * 0.30, h * 0.54),
					Vector2(w * 0.70, h * 0.42),
				])
				draw_polyline(coil, Color("#64748B"), 3.2, true)
				# Orange top pad
				draw_rect(Rect2(w * 0.12, h * 0.26, w * 0.76, h * 0.19), Color("#FF7A1A"), true)
				draw_rect(Rect2(w * 0.12, h * 0.26, w * 0.76, h * 0.19), navy, false, 2.2)
				# Up chevron
				var ch: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.36, h * 0.19),
					Vector2(w * 0.50, h * 0.06),
					Vector2(w * 0.64, h * 0.19),
				])
				draw_polyline(ch, Color("#FF4D4F"), 3.0, true)
			"ice_slip":
				var hex: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.12, h * 0.52),
					Vector2(w * 0.32, h * 0.18),
					Vector2(w * 0.76, h * 0.18),
					Vector2(w * 0.90, h * 0.52),
					Vector2(w * 0.70, h * 0.84),
					Vector2(w * 0.24, h * 0.84),
				])
				draw_colored_polygon(hex, Color("#38BDF8"))
				var ho: PackedVector2Array = hex.duplicate()
				ho.append(hex[0])
				draw_polyline(ho, navy, 2.2, true)
				draw_line(Vector2(w * 0.30, h * 0.66), Vector2(w * 0.46, h * 0.30), Color.WHITE, 3.0, true)
				draw_line(Vector2(w * 0.49, h * 0.70), Vector2(w * 0.62, h * 0.40), Color(1, 1, 1, 0.85), 2.4, true)
			"turbo_boost":
				draw_rect(Rect2(w * 0.08, h * 0.22, w * 0.84, h * 0.58), Color("#22C55E"), true)
				draw_rect(Rect2(w * 0.08, h * 0.22, w * 0.84, h * 0.58), navy, false, 2.2)
				var a1: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.22, h * 0.34),
					Vector2(w * 0.42, h * 0.51),
					Vector2(w * 0.22, h * 0.68),
				])
				var a2: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.52, h * 0.34),
					Vector2(w * 0.72, h * 0.51),
					Vector2(w * 0.52, h * 0.68),
				])
				draw_polyline(a1, Color("#FFD43B"), 4.2, true)
				draw_polyline(a2, Color.WHITE, 4.2, true)
			"boxing_wall":
				# Wall bracket
				draw_rect(Rect2(w * 0.06, h * 0.14, w * 0.16, h * 0.72), Color("#64748B"), true)
				draw_rect(Rect2(w * 0.06, h * 0.14, w * 0.16, h * 0.72), navy, false, 2.0)
				# Scissor/spring arm
				draw_line(Vector2(w * 0.22, h * 0.36), Vector2(w * 0.46, h * 0.62), Color("#94A3B8"), 3.0)
				draw_line(Vector2(w * 0.22, h * 0.62), Vector2(w * 0.46, h * 0.36), Color("#94A3B8"), 3.0)
				# Chunky red boxing glove
				draw_circle(Vector2(w * 0.68, h * 0.50), h * 0.30, navy)
				draw_circle(Vector2(w * 0.68, h * 0.50), h * 0.24, Color("#FF4D4F"))
				draw_circle(Vector2(w * 0.56, h * 0.70), h * 0.14, navy)
				draw_circle(Vector2(w * 0.56, h * 0.70), h * 0.09, Color("#FF4D4F"))
				draw_circle(Vector2(w * 0.74, h * 0.38), h * 0.07, Color(1, 1, 1, 0.75))
			"wind_turbine":
				var c: Vector2 = Vector2(w * 0.44, h * 0.50)
				draw_circle(c, h * 0.40, Color("#EDE9FE"))
				draw_arc(c, h * 0.40, 0.0, TAU, 24, navy, 2.0, true)
				for i: int in range(3):
					var a: float = float(i) * TAU / 3.0 - 0.3
					var p1: Vector2 = c + Vector2(cos(a - 0.28), sin(a - 0.28)) * (h * 0.34)
					var p2: Vector2 = c + Vector2(cos(a + 0.22), sin(a + 0.22)) * (h * 0.30)
					draw_colored_polygon(PackedVector2Array([c, p1, p2]), Color("#7C3AED"))
				draw_circle(c, 5.2, navy)
				draw_circle(c, 3.0, Color("#FFD43B"))
				draw_line(Vector2(w * 0.74, h * 0.32), Vector2(w * 0.96, h * 0.32), Color("#12B8D6"), 2.8, true)
				draw_line(Vector2(w * 0.78, h * 0.54), Vector2(w * 0.96, h * 0.54), Color("#12B8D6"), 2.8, true)
			"pendulum_mallet":
				draw_rect(Rect2(w * 0.12, h * 0.08, w * 0.76, h * 0.14), Color("#64748B"), true)
				draw_rect(Rect2(w * 0.12, h * 0.08, w * 0.76, h * 0.14), navy, false, 1.8)
				draw_line(Vector2(w * 0.50, h * 0.22), Vector2(w * 0.64, h * 0.60), navy, 3.4)
				# Mallet head
				var m_pts: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.38, h * 0.48),
					Vector2(w * 0.84, h * 0.34),
					Vector2(w * 0.92, h * 0.70),
					Vector2(w * 0.46, h * 0.84),
				])
				draw_colored_polygon(m_pts, Color("#FFD43B"))
				var mo: PackedVector2Array = m_pts.duplicate()
				mo.append(m_pts[0])
				draw_polyline(mo, navy, 2.2, true)
				draw_line(Vector2(w * 0.43, h * 0.66), Vector2(w * 0.87, h * 0.52), Color("#FF4D4F"), 4.2)
			_:
				draw_circle(size * 0.5, minf(w, h) * 0.34, Color("#12B8D6"))


class _AwardIcon extends Control:
	var award_id: String = "award.champion"

	func _init() -> void:
		custom_minimum_size = Vector2(36, 32)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_award_id(id: String) -> void:
		award_id = id
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var navy: Color = Color("#182B49")
		match award_id:
			"award.champion":
				var pts: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.12, h * 0.84),
					Vector2(w * 0.08, h * 0.30),
					Vector2(w * 0.32, h * 0.52),
					Vector2(w * 0.50, h * 0.12),
					Vector2(w * 0.68, h * 0.52),
					Vector2(w * 0.92, h * 0.30),
					Vector2(w * 0.88, h * 0.84),
				])
				draw_colored_polygon(pts, Color("#FFD43B"))
				var o: PackedVector2Array = pts.duplicate()
				o.append(pts[0])
				draw_polyline(o, navy, 2.2, true)
				draw_circle(Vector2(w * 0.50, h * 0.60), 3.0, Color("#FF4D4F"))
			"award.top_trapper":
				var c: Vector2 = size * 0.5
				draw_circle(c, 12.0, Color("#FF4D4F"))
				draw_arc(c, 12.0, 0.0, TAU, 24, navy, 2.2, true)
				draw_circle(c, 7.0, Color.WHITE)
				draw_circle(c, 3.2, Color("#FF4D4F"))
			"award.combo_master":
				var bolt: PackedVector2Array = PackedVector2Array([
					Vector2(w * 0.56, h * 0.06),
					Vector2(w * 0.22, h * 0.54),
					Vector2(w * 0.50, h * 0.54),
					Vector2(w * 0.42, h * 0.94),
					Vector2(w * 0.78, h * 0.42),
					Vector2(w * 0.50, h * 0.42),
				])
				draw_colored_polygon(bolt, Color("#12B8D6"))
				var bo: PackedVector2Array = bolt.duplicate()
				bo.append(bolt[0])
				draw_polyline(bo, navy, 2.0, true)
			"award.self_trap":
				var c2: Vector2 = size * 0.5
				draw_circle(c2, 12.0, Color("#FFD43B"))
				draw_arc(c2, 12.0, 0.0, TAU, 24, navy, 2.2, true)
				draw_line(Vector2(w * 0.36, h * 0.36), Vector2(w * 0.64, h * 0.64), navy, 3.0, true)
				draw_line(Vector2(w * 0.64, h * 0.36), Vector2(w * 0.36, h * 0.64), navy, 3.0, true)
			_:
				var c3: Vector2 = size * 0.5
				draw_circle(c3, 11.0, Color("#22C55E"))
				draw_arc(c3, 11.0, 0.0, TAU, 24, navy, 2.0, true)


class _ZodiacAvatar extends Control:
	var head_id: String = "dragon"
	var body_color: Color = Color("#FF4F87")

	func _init() -> void:
		custom_minimum_size = Vector2(38, 38)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func configure(h_id: String, col: Color) -> void:
		head_id = h_id
		body_color = col
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var navy: Color = Color("#182B49")
		var c: Vector2 = Vector2(w * 0.5, h * 0.56)
		# Ears / horns behind head
		match head_id:
			"dragon":
				draw_colored_polygon(PackedVector2Array([
					Vector2(w * 0.24, h * 0.36), Vector2(w * 0.14, h * 0.08), Vector2(w * 0.38, h * 0.26)
				]), Color("#FFD43B"))
				draw_colored_polygon(PackedVector2Array([
					Vector2(w * 0.76, h * 0.36), Vector2(w * 0.86, h * 0.08), Vector2(w * 0.62, h * 0.26)
				]), Color("#FFD43B"))
			"tiger":
				draw_circle(Vector2(w * 0.22, h * 0.26), 6.5, navy)
				draw_circle(Vector2(w * 0.22, h * 0.26), 4.6, body_color)
				draw_circle(Vector2(w * 0.78, h * 0.26), 6.5, navy)
				draw_circle(Vector2(w * 0.78, h * 0.26), 4.6, body_color)
			"rabbit":
				draw_rect(Rect2(w * 0.24, h * 0.05, 8.0, 18.0), body_color, true)
				draw_rect(Rect2(w * 0.24, h * 0.05, 8.0, 18.0), navy, false, 1.8)
				draw_rect(Rect2(w * 0.56, h * 0.05, 8.0, 18.0), body_color, true)
				draw_rect(Rect2(w * 0.56, h * 0.05, 8.0, 18.0), navy, false, 1.8)
			"ox":
				draw_arc(Vector2(w * 0.20, h * 0.28), 7.0, 0.2, 3.2, 10, Color("#F8FAFC"), 3.2, true)
				draw_arc(Vector2(w * 0.80, h * 0.28), 7.0, 0.0, 2.9, 10, Color("#F8FAFC"), 3.2, true)
			"rooster":
				draw_circle(Vector2(w * 0.38, h * 0.19), 5.0, Color("#FF4D4F"))
				draw_circle(Vector2(w * 0.52, h * 0.14), 5.8, Color("#FF4D4F"))
				draw_circle(Vector2(w * 0.64, h * 0.20), 4.6, Color("#FF4D4F"))
			"pig":
				draw_colored_polygon(PackedVector2Array([
					Vector2(w * 0.18, h * 0.34), Vector2(w * 0.10, h * 0.16), Vector2(w * 0.34, h * 0.24)
				]), body_color)
				draw_colored_polygon(PackedVector2Array([
					Vector2(w * 0.82, h * 0.34), Vector2(w * 0.90, h * 0.16), Vector2(w * 0.66, h * 0.24)
				]), body_color)
		# Rounded toy head block
		var head_r: Rect2 = Rect2(w * 0.14, h * 0.24, w * 0.72, h * 0.66)
		draw_rect(head_r, body_color, true)
		draw_rect(head_r, navy, false, 2.4)
		# Glossy eyes
		draw_circle(c + Vector2(-6.0, -2.0), 3.3, navy)
		draw_circle(c + Vector2(6.0, -2.0), 3.3, navy)
		draw_circle(c + Vector2(-6.9, -3.1), 1.1, Color.WHITE)
		draw_circle(c + Vector2(5.1, -3.1), 1.1, Color.WHITE)
		# Cute feature
		if head_id == "pig":
			draw_rect(Rect2(c.x - 6.0, c.y + 3.0, 12.0, 7.0), Color("#FDA4AF"), true)
			draw_circle(c + Vector2(-2.6, 6.5), 1.1, navy)
			draw_circle(c + Vector2(2.6, 6.5), 1.1, navy)
		elif head_id == "rooster":
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-4.0, 2.5), c + Vector2(4.0, 2.5), c + Vector2(0.0, 8.5)
			]), Color("#FFD43B"))
		else:
			draw_arc(c + Vector2(0.0, 2.5), 4.5, 0.2, PI - 0.2, 8, navy, 1.8, true)


# --- Lifecycle ---

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_fonts()
	_build_slider_textures()
	_build_all_ui()
	_connect_autoloads()
	_refresh_localization()
	_sync_settings_to_ui()
	set_phase_view("title")


func _exit_tree() -> void:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_signal("locale_changed"):
		var cb: Callable = Callable(self, "_on_locale_changed")
		if loc_node.is_connected("locale_changed", cb):
			loc_node.disconnect("locale_changed", cb)
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		for pair: PackedStringArray in [
			PackedStringArray(["room_state_changed", "_on_room_state_changed"]),
			PackedStringArray(["lan_rooms_updated", "_on_lan_rooms_updated"]),
			PackedStringArray(["steam_rooms_updated", "_on_steam_rooms_updated"]),
			PackedStringArray(["connection_failed", "_on_network_error"]),
			PackedStringArray(["disconnected", "_on_network_error"]),
		]:
			var c: Callable = Callable(self, pair[1])
			if nm.has_signal(pair[0]) and nm.is_connected(pair[0], c):
				nm.disconnect(pair[0], c)
	var wm: Node = get_node_or_null("/root/WorkshopManager")
	if wm != null and wm.has_signal("courses_reloaded"):
		var cw: Callable = Callable(self, "_on_courses_reloaded")
		if wm.is_connected("courses_reloaded", cw):
			wm.disconnect("courses_reloaded", cw)


func _process(delta: float) -> void:
	if _reset_confirm_armed:
		_reset_confirm_timer -= delta
		if _reset_confirm_timer <= 0.0:
			_disarm_reset_confirm()

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false

	# Prune expired live takedown feed popups
	var dirty: bool = false
	for i: int in range(_feed_items.size() - 1, -1, -1):
		var item: Dictionary = _feed_items[i]
		var left: float = float(item.get("ttl", 0.0)) - delta
		if left <= 0.0:
			var n: Control = item.get("node") as Control
			if n != null:
				if n.get_parent() == _race_feed_vbox:
					_race_feed_vbox.remove_child(n)
				n.queue_free()
			_feed_items.remove_at(i)
			dirty = true
		else:
			item["ttl"] = left
			var n2: Control = item.get("node") as Control
			if n2 != null and left < 0.7:
				n2.modulate.a = clampf(left / 0.7, 0.0, 1.0)
			_feed_items[i] = item
	if dirty and _race_feed_vbox != null:
		_race_feed_vbox.queue_sort()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if not kev.pressed or kev.echo:
			return
		if kev.keycode == KEY_ESCAPE:
			_handle_escape_key()
			get_viewport().set_input_as_handled()
		elif (kev.keycode == KEY_ENTER or kev.keycode == KEY_KP_ENTER):
			if _handle_enter_key():
				get_viewport().set_input_as_handled()


func _handle_escape_key() -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		var fo: Control = vp.gui_get_focus_owner()
		if fo != null:
			fo.release_focus()
	if _modal_settings != null and _modal_settings.visible:
		_close_settings()
		return
	if _modal_multiplayer != null and _modal_multiplayer.visible:
		_close_multiplayer()
		return
	if _modal_workshop != null and _modal_workshop.visible:
		_close_workshop()
		return
	if _modal_lobby != null and _modal_lobby.visible:
		_on_lobby_leave_pressed()
		return
	if _modal_pause != null and _modal_pause.visible:
		_set_paused_internal(false)
		return
	if _phase == "prep" or _phase == "race":
		_set_paused_internal(true)


func _handle_enter_key() -> bool:
	var vp: Viewport = get_viewport()
	var fo: Control = vp.gui_get_focus_owner() if vp != null else null
	if _modal_multiplayer != null and _modal_multiplayer.visible:
		if fo == _mp_room_name_edit or fo == _mp_host_port_edit:
			_on_mp_host_lan_pressed()
			return true
		if fo == _mp_join_addr_edit or fo == _mp_join_port_edit:
			_on_mp_direct_join_pressed()
			return true
	if _modal_settings != null and _modal_settings.visible and fo == _edit_nickname:
		_commit_nickname(_edit_nickname.text)
		fo.release_focus()
		return true
	return false


# --- Public API Contract with GameController ---

func setup(controller: Node) -> void:
	_controller = controller
	_sync_settings_to_ui()
	_rebuild_workshop_list()
	_rebuild_course_option()


func set_phase_view(phase: String) -> void:
	var norm: String = phase.strip_edges().to_lower()
	match norm:
		"title":
			_phase = "title"
		"room_lobby", "lobby":
			_phase = "room_lobby"
		"prep":
			_phase = "prep"
		"race":
			_phase = "race"
		"heat_results":
			_phase = "heat_results"
		"cup_end":
			_phase = "cup_end"
		_:
			_phase = norm

	_qa_lobby_demo = false
	_qa_results_demo = false
	_close_all_modals(false)
	_paused = false

	_phase_title.visible = (_phase == "title")
	_phase_prep.visible = (_phase == "prep")
	_phase_race.visible = (_phase == "race")
	_phase_results.visible = (_phase == "heat_results" or _phase == "cup_end")

	if _phase == "room_lobby":
		_open_lobby_modal()
	elif _phase == "heat_results" or _phase == "cup_end":
		_refresh_results_screen(_phase == "cup_end")
	elif _phase == "title":
		_prep_budget_total = 0
		_clear_feed()
	_update_scrim()


func update_prep_hud(
	time_left: float,
	heat_num: int,
	traps_left: int,
	available_traps: Array,
	selected_idx: int,
	target_valid: bool,
	hint_text: String
) -> void:
	_last_prep_time = maxf(0.0, time_left)
	_last_prep_heat = maxi(1, heat_num)
	_last_prep_left = maxi(0, traps_left)
	_prep_budget_total = maxi(_prep_budget_total, _last_prep_left)
	_prep_traps = available_traps.duplicate()
	_prep_selected_idx = clampi(selected_idx, 0, maxi(0, _prep_traps.size() - 1))
	_last_prep_valid = target_valid
	_last_prep_hint = hint_text
	_refresh_prep_visuals()


func update_race_hud(
	heat_num: int,
	total_heats: int,
	time_left: float,
	rank: int,
	total_players: int,
	active_twist_id: String,
	dive_cd: float,
	shove_cd: float,
	respawning: bool,
	respawn_left: float = 0.0
) -> void:
	_last_race_heat = maxi(1, heat_num)
	_last_race_total_heats = maxi(1, total_heats)
	_last_race_time = maxf(0.0, time_left)
	_last_race_rank = maxi(1, rank)
	_last_race_total_players = maxi(1, total_players)
	_last_race_twist = active_twist_id.strip_edges()
	_last_dive_cd = maxf(0.0, dive_cd)
	_last_shove_cd = maxf(0.0, shove_cd)
	_last_respawning = respawning
	_last_respawn_left = maxf(0.0, respawn_left)
	_refresh_race_visuals()


func push_takedown_feed(text: String, accent_color: Color) -> void:
	if _race_feed_vbox == null or text.strip_edges().is_empty():
		return
	while _feed_items.size() >= 4:
		var oldest: Dictionary = _feed_items.pop_front()
		var old_node: Control = oldest.get("node") as Control
		if old_node != null:
			if old_node.get_parent() == _race_feed_vbox:
				_race_feed_vbox.remove_child(old_node)
			old_node.queue_free()

	var card: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = _make_flat_box(
		Color(1.0, 1.0, 1.0, 0.96), 14,
		accent_color.darkened(0.24), 4, 2, Color(0, 0, 0, 0)
	)
	sb.border_width_left = 8
	sb.border_color = accent_color
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 9
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(300, 0)

	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_apply_font(lbl, true, 16, COL_NAVY_INK)
	card.add_child(lbl)

	_race_feed_vbox.add_child(card)
	_race_feed_vbox.move_child(card, 0)
	_feed_items.append({"node": card, "ttl": 4.4})


func show_toast(msg: String, duration: float = 2.4) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_timer = maxf(0.5, duration)


func toggle_pause() -> bool:
	var next_state: bool = not _paused
	_set_paused_internal(next_state)
	return _paused


func is_modal_blocking_input() -> bool:
	if _paused:
		return true
	for m: Control in [_modal_settings, _modal_multiplayer, _modal_lobby, _modal_workshop]:
		if m != null and m.visible:
			return true
	if _phase == "title" or _phase == "room_lobby" or _phase == "heat_results" or _phase == "cup_end":
		return true
	return false


func show_qa_screen(mode: String) -> void:
	var m: String = mode.strip_edges().to_lower()
	_clear_feed()
	_close_all_modals(false)
	_qa_lobby_demo = false
	_qa_results_demo = false
	_paused = false
	_toast_panel.visible = false

	match m:
		"title":
			set_phase_view("title")
		"settings_display":
			set_phase_view("title")
			_open_settings(0)
		"settings_audio":
			set_phase_view("title")
			_open_settings(1)
		"settings_controls":
			set_phase_view("title")
			_open_settings(2)
		"multiplayer_modal", "multiplayer":
			set_phase_view("title")
			_open_multiplayer()
		"room_lobby", "lobby":
			set_phase_view("room_lobby")
			_qa_lobby_demo = true
			_refresh_lobby_view()
		"workshop_modal", "workshop":
			set_phase_view("title")
			_open_workshop()
		"prep_floor_snap", "prep":
			set_phase_view("prep")
			_prep_budget_total = 2
			update_prep_hud(
				14.5, 1, 2,
				["spring_flipper", "ice_slip", "turbo_boost"],
				0, true, _loc("trap.surface.floor") + " · " + _loc("ui.prep.place")
			)
		"prep_wall_snap":
			set_phase_view("prep")
			_prep_budget_total = 2
			update_prep_hud(
				11.2, 2, 1,
				["boxing_wall", "wind_turbine", "pendulum_mallet"],
				0, true, _loc("trap.surface.wall") + " · " + _loc("ui.prep.place")
			)
		"race_sweeper_seesaw", "race":
			set_phase_view("race")
			update_race_hud(1, 3, 68.0, 2, 6, "", 0.0, 0.0, false)
		"race_trap_combo":
			set_phase_view("race")
			update_race_hud(2, 3, 52.0, 1, 6, "", 1.2, 0.0, false)
			push_takedown_feed(
				_loc("ui.feed.direct", {
					"attacker": "小龍",
					"trap": _loc("trap.spring_flipper.short"),
					"victim": "兔寶",
					"pts": 15,
				}),
				COL_TEAL
			)
			push_takedown_feed(
				_loc("ui.feed.combo", {
					"finisher": "小龍",
					"victim": "牛頓",
					"pts": 25,
					"initiator": "小虎",
					"init_pts": 15,
				}),
				COL_CORAL
			)
		"heat3_twist_banner":
			set_phase_view("race")
			update_race_hud(3, 3, 44.0, 1, 6, "double_knockback", 0.0, 0.8, false)
		"heat_results_awards", "cup_end", "heat_results":
			_phase = "cup_end"
			_qa_results_demo = true
			_phase_title.visible = false
			_phase_prep.visible = false
			_phase_race.visible = false
			_phase_results.visible = true
			_refresh_results_screen(true)
			_update_scrim()
		"pause_menu", "pause":
			set_phase_view("race")
			update_race_hud(2, 3, 48.0, 2, 6, "", 0.0, 0.0, false)
			_set_paused_internal(true)
		_:
			set_phase_view("title")


# --- Helpers ---

func _loc(key: String, args: Dictionary = {}) -> String:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("t"):
		return str(loc_node.call("t", key, args))
	return key


func _play_ui_hover() -> void:
	var af: Node = get_node_or_null("/root/AudioFoley")
	if af != null and af.has_method("play_ui_hover"):
		af.call("play_ui_hover")


func _play_ui_click() -> void:
	var af: Node = get_node_or_null("/root/AudioFoley")
	if af != null and af.has_method("play_ui_click"):
		af.call("play_ui_click")


func _load_fonts() -> void:
	_font_heavy = _load_font_safe(FONT_HEAVY_PATH)
	_font_bold = _load_font_safe(FONT_BOLD_PATH)


func _load_font_safe(res_path: String) -> Font:
	if ResourceLoader.exists(res_path):
		var loaded: Font = load(res_path) as Font
		if loaded != null:
			return loaded
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var ff: FontFile = FontFile.new()
		if ff.load_dynamic_font(abs_path) == OK:
			return ff
	return null


func _build_slider_textures() -> void:
	_slider_grabber_tex = _make_circle_tex(24, COL_NAVY_INK, COL_CLOUD_WHITE, COL_TEAL)
	_slider_grabber_hl_tex = _make_circle_tex(26, COL_NAVY_INK, COL_YELLOW, COL_CORAL)
	_dropdown_arrow_tex = _make_chevron_tex(16, COL_NAVY_INK)


func _make_chevron_tex(dim: int, col: Color) -> ImageTexture:
	var img: Image = Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx: float = float(dim - 1) * 0.5
	var cy: float = float(dim - 1) * 0.56
	var p1: Vector2 = Vector2(cx - 4.5, cy - 2.6)
	var p2: Vector2 = Vector2(cx, cy + 2.4)
	var p3: Vector2 = Vector2(cx + 4.5, cy - 2.6)
	for y: int in range(dim):
		for x: int in range(dim):
			var pt: Vector2 = Vector2(float(x), float(y))
			var d1: float = _dist_to_segment(pt, p1, p2)
			var d2: float = _dist_to_segment(pt, p2, p3)
			var d: float = minf(d1, d2)
			if d <= 1.75:
				var aa: float = clampf(1.75 - d + 0.35, 0.0, 1.0)
				img.set_pixel(x, y, Color(col.r, col.g, col.b, aa))
	return ImageTexture.create_from_image(img)


func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _make_circle_tex(dim: int, rim: Color, fill: Color, core: Color) -> ImageTexture:
	var img: Image = Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	var half: float = float(dim - 1) * 0.5
	var r_outer: float = half - 0.5
	var r_fill: float = r_outer - 2.6
	var r_core: float = r_outer * 0.36
	for y: int in range(dim):
		for x: int in range(dim):
			var d: float = Vector2(float(x) - half, float(y) - half).length()
			if d <= r_core:
				img.set_pixel(x, y, core)
			elif d <= r_fill:
				img.set_pixel(x, y, fill)
			elif d <= r_outer:
				var aa: float = clampf(r_outer - d + 0.5, 0.0, 1.0)
				img.set_pixel(x, y, Color(rim.r, rim.g, rim.b, aa))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


func _connect_autoloads() -> void:
	if _connected_signals:
		return
	_connected_signals = true
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_signal("locale_changed"):
		loc_node.connect("locale_changed", Callable(self, "_on_locale_changed"))
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		if nm.has_signal("room_state_changed"):
			nm.connect("room_state_changed", Callable(self, "_on_room_state_changed"))
		if nm.has_signal("lan_rooms_updated"):
			nm.connect("lan_rooms_updated", Callable(self, "_on_lan_rooms_updated"))
		if nm.has_signal("steam_rooms_updated"):
			nm.connect("steam_rooms_updated", Callable(self, "_on_steam_rooms_updated"))
		if nm.has_signal("connection_failed"):
			nm.connect("connection_failed", Callable(self, "_on_network_error"))
		if nm.has_signal("disconnected"):
			nm.connect("disconnected", Callable(self, "_on_network_error"))
	var wm: Node = get_node_or_null("/root/WorkshopManager")
	if wm != null and wm.has_signal("courses_reloaded"):
		wm.connect("courses_reloaded", Callable(self, "_on_courses_reloaded"))


func _apply_font(ctrl: Control, heavy: bool, font_size: int, color: Color) -> void:
	var f: Font = _font_heavy if heavy else _font_bold
	if f != null:
		ctrl.add_theme_font_override("font", f)
	ctrl.add_theme_font_size_override("font_size", font_size)
	ctrl.add_theme_color_override("font_color", color)


func _make_outlined_settings(heavy: bool, font_size: int, fill: Color, outline_px: int, shadow_px: int, shadow_off: Vector2) -> LabelSettings:
	var ls: LabelSettings = LabelSettings.new()
	ls.font = _font_heavy if heavy else _font_bold
	ls.font_size = font_size
	ls.font_color = fill
	ls.outline_size = outline_px
	ls.outline_color = COL_NAVY_INK
	ls.shadow_size = shadow_px
	ls.shadow_offset = shadow_off
	ls.shadow_color = COL_NAVY_INK
	return ls


func _make_flat_box(
	bg: Color,
	radius: int,
	border_col: Color,
	lip_bottom: int,
	border_sides: int = 0,
	_unused: Color = Color.TRANSPARENT
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border_col
	sb.border_width_bottom = lip_bottom
	sb.border_width_left = border_sides
	sb.border_width_right = border_sides
	sb.border_width_top = border_sides
	sb.anti_aliasing = true
	return sb


func _make_chunky_btn(text: String, role: String, min_size: Vector2 = Vector2(0, 48), font_size: int = 19, radius: int = 16) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_ALL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_chunky_btn(btn, role, font_size, radius)
	btn.mouse_entered.connect(_play_ui_hover)
	btn.pressed.connect(_play_ui_click)
	return btn


func _style_chunky_btn(btn: Button, role: String, font_size: int = 19, radius: int = 16) -> void:
	var bg: Color = COL_CORAL
	var bg_h: Color = COL_CORAL_HOVER
	var bg_p: Color = COL_CORAL_PRESS
	var lip: Color = COL_CORAL_LIP
	var ink: Color = Color.WHITE
	var side_b: int = 0

	match role:
		"teal":
			bg = COL_TEAL
			bg_h = COL_TEAL_HOVER
			bg_p = COL_TEAL_PRESS
			lip = COL_TEAL_LIP
			ink = Color.WHITE
		"yellow":
			bg = COL_YELLOW
			bg_h = COL_YELLOW_HOVER
			bg_p = COL_YELLOW_PRESS
			lip = COL_YELLOW_LIP
			ink = COL_NAVY_INK
		"white":
			bg = COL_CLOUD_WHITE
			bg_h = Color("#F1F5F9")
			bg_p = Color("#E2E8F0")
			lip = COL_LIP_WHITE
			ink = COL_BODY_INK
			side_b = 2
		"slate":
			bg = COL_SLATE
			bg_h = COL_SLATE_HOVER
			bg_p = COL_SLATE_PRESS
			lip = COL_SLATE_LIP
			ink = COL_BODY_INK
		_:
			pass

	var pad_top: float = 8.0
	var pad_bot: float = 11.0
	var s_norm: StyleBoxFlat = _make_flat_box(bg, radius, lip, 6, side_b)
	s_norm.content_margin_left = 18.0
	s_norm.content_margin_right = 18.0
	s_norm.content_margin_top = pad_top
	s_norm.content_margin_bottom = pad_bot

	var s_hov: StyleBoxFlat = _make_flat_box(bg_h, radius, lip, 6, side_b)
	s_hov.content_margin_left = 18.0
	s_hov.content_margin_right = 18.0
	s_hov.content_margin_top = pad_top - 1.0
	s_hov.content_margin_bottom = pad_bot + 1.0

	var s_prs: StyleBoxFlat = _make_flat_box(bg_p, radius, lip, 2, side_b)
	s_prs.content_margin_left = 18.0
	s_prs.content_margin_right = 18.0
	s_prs.content_margin_top = pad_top + 4.0
	s_prs.content_margin_bottom = pad_bot - 4.0

	var s_dis: StyleBoxFlat = _make_flat_box(Color("#E2E8F0"), radius, Color("#CBD5E1"), 4, 0)
	s_dis.content_margin_left = 18.0
	s_dis.content_margin_right = 18.0
	s_dis.content_margin_top = pad_top
	s_dis.content_margin_bottom = pad_bot

	var s_foc: StyleBoxFlat = StyleBoxFlat.new()
	s_foc.bg_color = Color(0, 0, 0, 0)
	s_foc.set_corner_radius_all(radius + 2)
	s_foc.set_border_width_all(3)
	s_foc.border_color = COL_YELLOW if role != "yellow" else COL_NAVY_INK

	btn.add_theme_stylebox_override("normal", s_norm)
	btn.add_theme_stylebox_override("hover", s_hov)
	btn.add_theme_stylebox_override("pressed", s_prs)
	btn.add_theme_stylebox_override("hover_pressed", s_prs)
	btn.add_theme_stylebox_override("disabled", s_dis)
	btn.add_theme_stylebox_override("focus", s_foc)
	if _font_heavy != null:
		btn.add_theme_font_override("font", _font_heavy)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", ink)
	btn.add_theme_color_override("font_hover_color", ink)
	btn.add_theme_color_override("font_pressed_color", ink)
	btn.add_theme_color_override("font_focus_color", ink)
	btn.add_theme_color_override("font_disabled_color", COL_MUTED_INK)


func _style_option_btn(opt: OptionButton) -> void:
	opt.custom_minimum_size = Vector2(ALIGNED_COL_W, 40)
	opt.focus_mode = Control.FOCUS_ALL
	var s_norm: StyleBoxFlat = _make_flat_box(COL_CLOUD_SUB, 12, COL_LIP_WHITE, 4, 2)
	s_norm.content_margin_left = 14.0
	s_norm.content_margin_right = 14.0
	s_norm.content_margin_top = 6.0
	s_norm.content_margin_bottom = 8.0
	var s_hov: StyleBoxFlat = _make_flat_box(Color("#F1F5F9"), 12, COL_TEAL, 4, 2)
	s_hov.content_margin_left = 14.0
	s_hov.content_margin_right = 14.0
	s_hov.content_margin_top = 6.0
	s_hov.content_margin_bottom = 8.0
	var s_prs: StyleBoxFlat = _make_flat_box(Color("#E0F2FE"), 12, COL_TEAL_LIP, 2, 2)
	s_prs.content_margin_left = 14.0
	s_prs.content_margin_right = 14.0
	s_prs.content_margin_top = 8.0
	s_prs.content_margin_bottom = 6.0

	opt.add_theme_stylebox_override("normal", s_norm)
	opt.add_theme_stylebox_override("hover", s_hov)
	opt.add_theme_stylebox_override("pressed", s_prs)
	opt.add_theme_stylebox_override("disabled", _make_flat_box(COL_SLATE, 12, COL_LIP_WHITE, 2, 1))
	opt.add_theme_stylebox_override("focus", s_hov)
	if _font_bold != null:
		opt.add_theme_font_override("font", _font_bold)
	opt.add_theme_font_size_override("font_size", 16)
	opt.add_theme_color_override("font_color", COL_BODY_INK)
	opt.add_theme_color_override("font_hover_color", COL_NAVY_INK)
	opt.add_theme_color_override("font_pressed_color", COL_NAVY_INK)
	opt.add_theme_color_override("font_focus_color", COL_NAVY_INK)
	opt.add_theme_color_override("font_disabled_color", COL_MUTED_INK)
	if _dropdown_arrow_tex != null:
		opt.add_theme_icon_override("arrow", _dropdown_arrow_tex)
	var pop: PopupMenu = opt.get_popup()
	if pop != null:
		var p_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 12, COL_LIP_WHITE, 6, 2)
		p_sb.content_margin_left = 6.0
		p_sb.content_margin_right = 6.0
		p_sb.content_margin_top = 6.0
		p_sb.content_margin_bottom = 8.0
		var p_hov: StyleBoxFlat = _make_flat_box(Color("#E0F2FE"), 8, COL_TEAL, 0, 0)
		pop.add_theme_stylebox_override("panel", p_sb)
		pop.add_theme_stylebox_override("hover", p_hov)
		if _font_bold != null:
			pop.add_theme_font_override("font", _font_bold)
		pop.add_theme_font_size_override("font_size", 15)
		pop.add_theme_color_override("font_color", COL_BODY_INK)
		pop.add_theme_color_override("font_hover_color", COL_NAVY_INK)


func _style_line_edit(le: LineEdit, max_len: int = 24) -> void:
	le.custom_minimum_size = Vector2(ALIGNED_COL_W, 40)
	le.max_length = max_len
	var s_norm: StyleBoxFlat = _make_flat_box(COL_CLOUD_SUB, 12, COL_LIP_WHITE, 3, 2)
	s_norm.content_margin_left = 12.0
	s_norm.content_margin_right = 12.0
	var s_foc: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 12, COL_TEAL, 3, 2)
	s_foc.content_margin_left = 12.0
	s_foc.content_margin_right = 12.0
	le.add_theme_stylebox_override("normal", s_norm)
	le.add_theme_stylebox_override("focus", s_foc)
	le.add_theme_stylebox_override("read_only", s_norm)
	if _font_bold != null:
		le.add_theme_font_override("font", _font_bold)
	le.add_theme_font_size_override("font_size", 16)
	le.add_theme_color_override("font_color", COL_BODY_INK)
	le.add_theme_color_override("font_placeholder_color", COL_MUTED_INK)
	le.add_theme_color_override("caret_color", COL_TEAL)


func _make_slider_row(min_val: float, max_val: float, step_val: float, initial: float) -> Dictionary:
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.custom_minimum_size = Vector2(ALIGNED_COL_W, 40)
	hbox.add_theme_constant_override("separation", SLIDER_GAP)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER

	var sld: HSlider = HSlider.new()
	sld.min_value = min_val
	sld.max_value = max_val
	sld.step = step_val
	sld.value = initial
	sld.custom_minimum_size = Vector2(SLIDER_W, 28)
	sld.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sld.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sld.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var groove: StyleBoxFlat = StyleBoxFlat.new()
	groove.bg_color = COL_SLATE
	groove.set_corner_radius_all(6)
	groove.content_margin_top = 5.0
	groove.content_margin_bottom = 5.0
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = COL_TEAL
	fill.set_corner_radius_all(6)
	fill.content_margin_top = 5.0
	fill.content_margin_bottom = 5.0
	var fill_hl: StyleBoxFlat = StyleBoxFlat.new()
	fill_hl.bg_color = COL_TEAL_HOVER
	fill_hl.set_corner_radius_all(6)
	fill_hl.content_margin_top = 5.0
	fill_hl.content_margin_bottom = 5.0
	sld.add_theme_stylebox_override("slider", groove)
	sld.add_theme_stylebox_override("grabber_area", fill)
	sld.add_theme_stylebox_override("grabber_area_highlight", fill_hl)
	if _slider_grabber_tex != null:
		sld.add_theme_icon_override("grabber", _slider_grabber_tex)
	if _slider_grabber_hl_tex != null:
		sld.add_theme_icon_override("grabber_highlight", _slider_grabber_hl_tex)

	var readout: Label = Label.new()
	readout.custom_minimum_size = Vector2(SLIDER_READOUT_W, 28)
	readout.size_flags_horizontal = Control.SIZE_SHRINK_END
	readout.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_font(readout, true, 16, COL_NAVY_INK)

	hbox.add_child(sld)
	hbox.add_child(readout)
	return {"row": hbox, "slider": sld, "readout": readout}


func _add_aligned_row(parent: Control, label_key: String, right_ctrl: Control, tracker: Array[Control]) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 42)
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	var lbl: Label = Label.new()
	lbl.text = _loc(label_key)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_font(lbl, false, 17, COL_BODY_INK)
	_loc_label_refs.append({"label": lbl, "key": label_key})

	right_ctrl.custom_minimum_size = Vector2(ALIGNED_COL_W, maxf(40.0, right_ctrl.custom_minimum_size.y))
	right_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_END
	right_ctrl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	row.add_child(lbl)
	row.add_child(right_ctrl)
	parent.add_child(row)
	tracker.append(right_ctrl)
	return row


func _style_scroll_container(sc: ScrollContainer) -> void:
	var vsb: VScrollBar = sc.get_v_scroll_bar()
	if vsb != null:
		var track: StyleBoxFlat = StyleBoxFlat.new()
		track.bg_color = Color("#F1F5F9")
		track.set_corner_radius_all(6)
		track.content_margin_left = 4.0
		track.content_margin_right = 4.0
		var grab: StyleBoxFlat = StyleBoxFlat.new()
		grab.bg_color = COL_LIP_WHITE
		grab.set_corner_radius_all(6)
		var grab_h: StyleBoxFlat = StyleBoxFlat.new()
		grab_h.bg_color = Color("#94A3B8")
		grab_h.set_corner_radius_all(6)
		vsb.add_theme_stylebox_override("scroll", track)
		vsb.add_theme_stylebox_override("grabber", grab)
		vsb.add_theme_stylebox_override("grabber_highlight", grab_h)
		vsb.add_theme_stylebox_override("grabber_pressed", grab_h)


func _create_modal_shell(modal_name: String, modal_size: Vector2, ribbon_bg: Color, ribbon_lip: Color, ribbon_ink: Color, on_close: Callable) -> Dictionary:
	var holder: Control = Control.new()
	holder.name = modal_name
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.visible = false

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = modal_size
	var card_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 24, COL_LIP_WHITE, 10, 2)
	card_sb.border_width_top = 0
	card_sb.content_margin_left = 0.0
	card_sb.content_margin_right = 0.0
	card_sb.content_margin_top = 0.0
	card_sb.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", card_sb)
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	card.add_child(vbox)

	# Colored rounded top header ribbon
	var ribbon: PanelContainer = PanelContainer.new()
	var r_sb: StyleBoxFlat = StyleBoxFlat.new()
	r_sb.bg_color = ribbon_bg
	r_sb.corner_radius_top_left = 22
	r_sb.corner_radius_top_right = 22
	r_sb.corner_radius_bottom_left = 0
	r_sb.corner_radius_bottom_right = 0
	r_sb.border_width_bottom = 5
	r_sb.border_color = ribbon_lip
	r_sb.content_margin_left = 26.0
	r_sb.content_margin_right = 18.0
	r_sb.content_margin_top = 12.0
	r_sb.content_margin_bottom = 13.0
	ribbon.add_theme_stylebox_override("panel", r_sb)
	ribbon.custom_minimum_size = Vector2(0, 64)
	vbox.add_child(ribbon)

	var r_hbox: HBoxContainer = HBoxContainer.new()
	r_hbox.add_theme_constant_override("separation", 12)
	r_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	ribbon.add_child(r_hbox)

	var title_lbl: Label = Label.new()
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_apply_font(title_lbl, true, 26, ribbon_ink)
	r_hbox.add_child(title_lbl)

	var close_btn: Button = null
	if on_close.is_valid():
		close_btn = _make_chunky_btn("×", "coral", Vector2(42, 40), 22, 12)
		var cs_norm: StyleBoxFlat = close_btn.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		var cs_hov: StyleBoxFlat = close_btn.get_theme_stylebox("hover").duplicate() as StyleBoxFlat
		var cs_prs: StyleBoxFlat = close_btn.get_theme_stylebox("pressed").duplicate() as StyleBoxFlat
		for cs: StyleBoxFlat in [cs_norm, cs_hov, cs_prs]:
			cs.content_margin_left = 6.0
			cs.content_margin_right = 6.0
			cs.content_margin_top = 2.0
			cs.content_margin_bottom = 5.0
		cs_norm.border_width_bottom = 4
		cs_hov.border_width_bottom = 4
		cs_prs.border_width_bottom = 1
		cs_prs.content_margin_top = 5.0
		cs_prs.content_margin_bottom = 2.0
		close_btn.add_theme_stylebox_override("normal", cs_norm)
		close_btn.add_theme_stylebox_override("hover", cs_hov)
		close_btn.add_theme_stylebox_override("pressed", cs_prs)
		close_btn.pressed.connect(on_close)
		r_hbox.add_child(close_btn)

	var body_margin: MarginContainer = MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 26)
	body_margin.add_theme_constant_override("margin_right", 26)
	body_margin.add_theme_constant_override("margin_top", 18)
	body_margin.add_theme_constant_override("margin_bottom", 16)
	vbox.add_child(body_margin)

	return {
		"root": holder,
		"card": card,
		"ribbon": ribbon,
		"ribbon_hbox": r_hbox,
		"title": title_lbl,
		"close": close_btn,
		"body": body_margin,
	}


# --- Build UI Sections ---

func _build_all_ui() -> void:
	_root = Control.new()
	_root.name = "GameHUDRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_title_view()
	_build_prep_hud()
	_build_race_hud()

	_scrim = ColorRect.new()
	_scrim.name = "ModalScrim"
	_scrim.color = COL_SCRIM
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.visible = false
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_scrim)

	_build_results_view()
	_build_workshop_modal()
	_build_lobby_modal()
	_build_multiplayer_modal()
	_build_pause_modal()
	_build_settings_modal()
	_build_toast()


func _build_title_view() -> void:
	_phase_title = Control.new()
	_phase_title.name = "TitlePhase"
	_phase_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_phase_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_phase_title)

	# Open sculptural floating logo upper-left (ZERO dark backing card!)
	var logo_pivot: Control = Control.new()
	logo_pivot.name = "SculpturalLogo"
	logo_pivot.position = Vector2(58, 36)
	logo_pivot.size = Vector2(460, 224)
	logo_pivot.pivot_offset = Vector2(18, 95)
	logo_pivot.rotation_degrees = -3.0
	logo_pivot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_title.add_child(logo_pivot)

	var logo_col: VBoxContainer = VBoxContainer.new()
	logo_col.add_theme_constant_override("separation", -10)
	logo_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_pivot.add_child(logo_col)

	var row1: HBoxContainer = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w_trap: Label = Label.new()
	w_trap.text = "TRAP"
	w_trap.label_settings = _make_outlined_settings(true, 62, COL_YELLOW, 12, 12, Vector2(0, 6))
	var w_toy: Label = Label.new()
	w_toy.text = "TOY"
	w_toy.label_settings = _make_outlined_settings(true, 62, COL_TEAL, 12, 12, Vector2(0, 6))
	row1.add_child(w_trap)
	row1.add_child(w_toy)
	logo_col.add_child(row1)

	var w_dash: Label = Label.new()
	w_dash.text = "DASH!"
	w_dash.label_settings = _make_outlined_settings(true, 76, COL_CORAL, 12, 12, Vector2(0, 6))
	logo_col.add_child(w_dash)

	var sub_pad: MarginContainer = MarginContainer.new()
	sub_pad.add_theme_constant_override("margin_top", 10)
	sub_pad.add_theme_constant_override("margin_left", 6)
	_logo_sub_label = Label.new()
	_logo_sub_label.label_settings = _make_outlined_settings(true, 28, COL_CLOUD_WHITE, 8, 6, Vector2(0, 4))
	sub_pad.add_child(_logo_sub_label)
	logo_col.add_child(sub_pad)

	# Left column controls (leaving right ~62% completely open!)
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.name = "TitleMenuColumn"
	left_col.position = Vector2(58, 286)
	left_col.size = Vector2(360, 400)
	left_col.add_theme_constant_override("separation", 11)
	_phase_title.add_child(left_col)

	# Compact 2-8 player count toggle chips
	var chip_bar: PanelContainer = PanelContainer.new()
	var chip_sb: StyleBoxFlat = _make_flat_box(Color(1, 1, 1, 0.94), 16, COL_LIP_WHITE, 5, 2)
	chip_sb.content_margin_left = 14.0
	chip_sb.content_margin_right = 10.0
	chip_sb.content_margin_top = 6.0
	chip_sb.content_margin_bottom = 8.0
	chip_bar.add_theme_stylebox_override("panel", chip_sb)
	chip_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_col.add_child(chip_bar)

	var chip_hbox: HBoxContainer = HBoxContainer.new()
	chip_hbox.add_theme_constant_override("separation", 6)
	chip_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	chip_bar.add_child(chip_hbox)

	_title_pcount_label = Label.new()
	_apply_font(_title_pcount_label, true, 15, COL_NAVY_INK)
	chip_hbox.add_child(_title_pcount_label)

	var chip_spacer: Control = Control.new()
	chip_spacer.custom_minimum_size = Vector2(4, 0)
	chip_hbox.add_child(chip_spacer)

	_title_pcount_chips.clear()
	for n: int in range(2, 9):
		var cbtn: Button = Button.new()
		cbtn.text = str(n)
		cbtn.custom_minimum_size = Vector2(32, 32)
		cbtn.focus_mode = Control.FOCUS_NONE
		cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var count_val: int = n
		cbtn.mouse_entered.connect(_play_ui_hover)
		cbtn.pressed.connect(func() -> void:
			_play_ui_click()
			_selected_player_count = count_val
			_refresh_title_pcount_chips()
		)
		chip_hbox.add_child(cbtn)
		_title_pcount_chips.append(cbtn)
	_refresh_title_pcount_chips()

	var gap_after_chips: Control = Control.new()
	gap_after_chips.custom_minimum_size = Vector2(0, 2)
	left_col.add_child(gap_after_chips)

	_title_btn_play = _make_chunky_btn("", "coral", Vector2(292, 56), 22, 16)
	_title_btn_play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_btn_play.pressed.connect(func() -> void:
		solo_start_requested.emit(_selected_player_count)
	)
	left_col.add_child(_title_btn_play)

	_title_btn_mp = _make_chunky_btn("", "teal", Vector2(292, 52), 20, 16)
	_title_btn_mp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_btn_mp.pressed.connect(_open_multiplayer)
	left_col.add_child(_title_btn_mp)

	_title_btn_ws = _make_chunky_btn("", "yellow", Vector2(292, 52), 20, 16)
	_title_btn_ws.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_btn_ws.pressed.connect(_open_workshop)
	left_col.add_child(_title_btn_ws)

	_title_btn_settings = _make_chunky_btn("", "white", Vector2(292, 50), 19, 16)
	_title_btn_settings.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_btn_settings.pressed.connect(func() -> void:
		_open_settings(0)
	)
	left_col.add_child(_title_btn_settings)

	_title_btn_quit = _make_chunky_btn("", "white", Vector2(292, 50), 19, 16)
	_title_btn_quit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_btn_quit.pressed.connect(func() -> void:
		get_tree().quit()
	)
	left_col.add_child(_title_btn_quit)


func _refresh_title_pcount_chips() -> void:
	for i: int in range(_title_pcount_chips.size()):
		var btn: Button = _title_pcount_chips[i]
		var n: int = i + 2
		var active: bool = (n == _selected_player_count)
		var bg: Color = COL_TEAL if active else Color("#F1F5F9")
		var lip: Color = COL_TEAL_LIP if active else COL_LIP_WHITE
		var ink: Color = Color.WHITE if active else COL_NAVY_INK
		var s_n: StyleBoxFlat = _make_flat_box(bg, 10, lip, 3, 0)
		s_n.content_margin_left = 4.0
		s_n.content_margin_right = 4.0
		s_n.content_margin_top = 2.0
		s_n.content_margin_bottom = 4.0
		btn.add_theme_stylebox_override("normal", s_n)
		btn.add_theme_stylebox_override("hover", _make_flat_box(bg.lightened(0.08), 10, lip, 3, 0))
		btn.add_theme_stylebox_override("pressed", _make_flat_box(bg.darkened(0.08), 10, lip, 1, 0))
		if _font_heavy != null:
			btn.add_theme_font_override("font", _font_heavy)
		btn.add_theme_font_size_override("font_size", 15)
		btn.add_theme_color_override("font_color", ink)
		btn.add_theme_color_override("font_hover_color", ink)
		btn.add_theme_color_override("font_pressed_color", ink)


func _build_settings_modal() -> void:
	var shell: Dictionary = _create_modal_shell(
		"SettingsModal", Vector2(700, 500),
		COL_TEAL, COL_TEAL_LIP, Color.WHITE,
		Callable(self, "_close_settings")
	)
	_modal_settings = shell["root"] as Control
	_settings_title_label = shell["title"] as Label
	var body: MarginContainer = shell["body"] as MarginContainer
	_root.add_child(_modal_settings)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 16)
	body.add_child(main_vbox)

	# Tab buttons bar
	var tab_hbox: HBoxContainer = HBoxContainer.new()
	tab_hbox.add_theme_constant_override("separation", 12)
	main_vbox.add_child(tab_hbox)

	_settings_tab_btns.clear()
	for i: int in range(3):
		var tbtn: Button = _make_chunky_btn("", "teal" if i == 0 else "white", Vector2(140, 44), 17, 14)
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tab_idx: int = i
		tbtn.pressed.connect(func() -> void:
			_switch_settings_tab(tab_idx)
		)
		tab_hbox.add_child(tbtn)
		_settings_tab_btns.append(tbtn)

	# Content stack
	var page_holder: Control = Control.new()
	page_holder.custom_minimum_size = Vector2(0, 270)
	page_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(page_holder)

	_settings_tab_pages.clear()
	_settings_aligned_rows.clear()

	# Tab 0: Display
	var p_display: VBoxContainer = VBoxContainer.new()
	p_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p_display.add_theme_constant_override("separation", 14)
	page_holder.add_child(p_display)
	_settings_tab_pages.append(p_display)

	_opt_window_mode = OptionButton.new()
	_style_option_btn(_opt_window_mode)
	_opt_window_mode.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		_apply_setting({"window_mode": idx})
	)
	_add_aligned_row(p_display, "settings.window_mode", _opt_window_mode, _settings_aligned_rows)

	_opt_resolution = OptionButton.new()
	_style_option_btn(_opt_resolution)
	for res: String in RESOLUTIONS:
		_opt_resolution.add_item(res)
	_opt_resolution.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		_apply_setting({"resolution": RESOLUTIONS[clampi(idx, 0, RESOLUTIONS.size() - 1)]})
	)
	_add_aligned_row(p_display, "settings.resolution", _opt_resolution, _settings_aligned_rows)

	_btn_vsync = _make_chunky_btn("", "teal", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_btn_vsync.pressed.connect(func() -> void:
		var sm: Node = get_node_or_null("/root/SettingsManager")
		var cur: bool = bool(sm.get("vsync")) if sm != null else true
		_apply_setting({"vsync": not cur})
		_sync_settings_to_ui()
	)
	_add_aligned_row(p_display, "settings.vsync", _btn_vsync, _settings_aligned_rows)

	_opt_shadow = OptionButton.new()
	_style_option_btn(_opt_shadow)
	_opt_shadow.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		_apply_setting({"shadow_quality": idx})
	)
	_add_aligned_row(p_display, "settings.shadow_quality", _opt_shadow, _settings_aligned_rows)

	# Tab 1: Audio
	var p_audio: VBoxContainer = VBoxContainer.new()
	p_audio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p_audio.add_theme_constant_override("separation", 12)
	p_audio.visible = false
	page_holder.add_child(p_audio)
	_settings_tab_pages.append(p_audio)

	var m_pack: Dictionary = _make_slider_row(0.0, 100.0, 1.0, 85.0)
	_sld_master = m_pack["slider"] as HSlider
	_lbl_master_val = m_pack["readout"] as Label
	_sld_master.value_changed.connect(func(v: float) -> void:
		_lbl_master_val.text = "%d%%" % int(round(v))
		if not _syncing_ui:
			_apply_setting({"master_volume": v / 100.0})
	)
	_add_aligned_row(p_audio, "settings.master_volume", m_pack["row"] as Control, _settings_aligned_rows)

	var s_pack: Dictionary = _make_slider_row(0.0, 100.0, 1.0, 90.0)
	_sld_sfx = s_pack["slider"] as HSlider
	_lbl_sfx_val = s_pack["readout"] as Label
	_sld_sfx.value_changed.connect(func(v: float) -> void:
		_lbl_sfx_val.text = "%d%%" % int(round(v))
		if not _syncing_ui:
			_apply_setting({"sfx_volume": v / 100.0})
	)
	_add_aligned_row(p_audio, "settings.sfx_volume", s_pack["row"] as Control, _settings_aligned_rows)

	_btn_muted = _make_chunky_btn("", "slate", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_btn_muted.pressed.connect(func() -> void:
		var sm: Node = get_node_or_null("/root/SettingsManager")
		var cur: bool = bool(sm.get("muted")) if sm != null else false
		_apply_setting({"muted": not cur})
		_sync_settings_to_ui()
	)
	_add_aligned_row(p_audio, "settings.muted", _btn_muted, _settings_aligned_rows)

	_btn_test_sfx = _make_chunky_btn("", "yellow", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_btn_test_sfx.pressed.connect(func() -> void:
		var af: Node = get_node_or_null("/root/AudioFoley")
		if af != null and af.has_method("play_spring_boing"):
			af.call("play_spring_boing")
	)
	_add_aligned_row(p_audio, "settings.test_sfx", _btn_test_sfx, _settings_aligned_rows)

	# Tab 2: Controls & Language
	var p_ctrl: VBoxContainer = VBoxContainer.new()
	p_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p_ctrl.add_theme_constant_override("separation", 12)
	p_ctrl.visible = false
	page_holder.add_child(p_ctrl)
	_settings_tab_pages.append(p_ctrl)

	_opt_language = OptionButton.new()
	_style_option_btn(_opt_language)
	_opt_language.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		var loc_code: String = "zh_TW" if idx == 0 else "en"
		_apply_setting({"locale": loc_code})
	)
	_add_aligned_row(p_ctrl, "settings.language", _opt_language, _settings_aligned_rows)

	_edit_nickname = LineEdit.new()
	_style_line_edit(_edit_nickname, 18)
	_edit_nickname.text_submitted.connect(func(new_text: String) -> void:
		_commit_nickname(new_text)
	)
	_edit_nickname.focus_exited.connect(func() -> void:
		if not _syncing_ui and _modal_settings != null and _modal_settings.visible:
			_commit_nickname(_edit_nickname.text, false)
	)
	_add_aligned_row(p_ctrl, "settings.nickname", _edit_nickname, _settings_aligned_rows)

	var sens_pack: Dictionary = _make_slider_row(0.5, 2.5, 0.1, 1.0)
	_sld_sens = sens_pack["slider"] as HSlider
	_lbl_sens_val = sens_pack["readout"] as Label
	_sld_sens.value_changed.connect(func(v: float) -> void:
		_lbl_sens_val.text = "%.1fx" % v
		if not _syncing_ui:
			_apply_setting({"mouse_sensitivity": v})
	)
	_add_aligned_row(p_ctrl, "settings.mouse_sensitivity", sens_pack["row"] as Control, _settings_aligned_rows)

	_btn_invert_y = _make_chunky_btn("", "slate", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_btn_invert_y.pressed.connect(func() -> void:
		var sm: Node = get_node_or_null("/root/SettingsManager")
		var cur: bool = bool(sm.get("invert_y")) if sm != null else false
		_apply_setting({"invert_y": not cur})
		_sync_settings_to_ui()
	)
	_add_aligned_row(p_ctrl, "settings.invert_y", _btn_invert_y, _settings_aligned_rows)

	_btn_shake = _make_chunky_btn("", "teal", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_btn_shake.pressed.connect(func() -> void:
		var sm: Node = get_node_or_null("/root/SettingsManager")
		var cur: bool = bool(sm.get("screen_shake")) if sm != null else true
		_apply_setting({"screen_shake": not cur})
		_sync_settings_to_ui()
	)
	_add_aligned_row(p_ctrl, "settings.screen_shake", _btn_shake, _settings_aligned_rows)

	# Footer
	var sep: ColorRect = ColorRect.new()
	sep.color = COL_BORDER_SOFT
	sep.custom_minimum_size = Vector2(0, 2)
	main_vbox.add_child(sep)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	main_vbox.add_child(footer)

	_settings_reset_btn = _make_chunky_btn("", "white", Vector2(180, 44), 16, 14)
	_settings_reset_btn.pressed.connect(_on_reset_defaults_pressed)
	footer.add_child(_settings_reset_btn)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(sp)

	_settings_close_btn = _make_chunky_btn("", "teal", Vector2(150, 44), 17, 14)
	_settings_close_btn.pressed.connect(_close_settings)
	footer.add_child(_settings_close_btn)


func _build_multiplayer_modal() -> void:
	var shell: Dictionary = _create_modal_shell(
		"MultiplayerModal", Vector2(960, 560),
		COL_TEAL, COL_TEAL_LIP, Color.WHITE,
		Callable(self, "_close_multiplayer")
	)
	_modal_multiplayer = shell["root"] as Control
	_mp_title_label = shell["title"] as Label
	var body: MarginContainer = shell["body"] as MarginContainer
	_root.add_child(_modal_multiplayer)

	var split: HBoxContainer = HBoxContainer.new()
	split.add_theme_constant_override("separation", 24)
	body.add_child(split)

	# Left column: Host Room
	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 14)
	split.add_child(left)

	_mp_host_heading = Label.new()
	_apply_font(_mp_host_heading, true, 21, COL_NAVY_INK)
	left.add_child(_mp_host_heading)

	_mp_aligned_rows.clear()
	_mp_room_name_edit = LineEdit.new()
	_style_line_edit(_mp_room_name_edit, 22)
	_add_aligned_row(left, "lobby.room_name", _mp_room_name_edit, _mp_aligned_rows)

	_mp_host_port_edit = LineEdit.new()
	_style_line_edit(_mp_host_port_edit, 5)
	_mp_host_port_edit.text = "27680"
	_add_aligned_row(left, "lobby.port", _mp_host_port_edit, _mp_aligned_rows)

	_mp_host_cap_opt = OptionButton.new()
	_style_option_btn(_mp_host_cap_opt)
	_mp_host_cap_opt.item_selected.connect(func(idx: int) -> void:
		_selected_player_count = idx + 2
	)
	_add_aligned_row(left, "lobby.player_count", _mp_host_cap_opt, _mp_aligned_rows)

	var host_btns: HBoxContainer = HBoxContainer.new()
	host_btns.add_theme_constant_override("separation", 12)
	left.add_child(host_btns)

	_mp_btn_host_lan = _make_chunky_btn("", "teal", Vector2(0, 48), 17, 14)
	_mp_btn_host_lan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_btn_host_lan.pressed.connect(_on_mp_host_lan_pressed)
	host_btns.add_child(_mp_btn_host_lan)

	_mp_btn_host_steam = _make_chunky_btn("", "white", Vector2(0, 48), 17, 14)
	_mp_btn_host_steam.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_btn_host_steam.pressed.connect(_on_mp_host_steam_pressed)
	host_btns.add_child(_mp_btn_host_steam)

	_mp_error_label = Label.new()
	_mp_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_error_label.visible = false
	_apply_font(_mp_error_label, false, 15, COL_CORAL)
	left.add_child(_mp_error_label)

	# Vertical divider
	var div: ColorRect = ColorRect.new()
	div.color = COL_BORDER_SOFT
	div.custom_minimum_size = Vector2(2, 0)
	split.add_child(div)

	# Right column: Room List + Direct Join
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	split.add_child(right)

	var r_head: HBoxContainer = HBoxContainer.new()
	r_head.add_theme_constant_override("separation", 10)
	r_head.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(r_head)

	_mp_join_heading = Label.new()
	_mp_join_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_font(_mp_join_heading, true, 21, COL_NAVY_INK)
	r_head.add_child(_mp_join_heading)

	_mp_btn_refresh = _make_chunky_btn("", "white", Vector2(126, 40), 15, 12)
	_mp_btn_refresh.pressed.connect(func() -> void:
		var nm: Node = get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("refresh_room_discovery"):
			nm.call("refresh_room_discovery")
		_rebuild_room_list()
	)
	r_head.add_child(_mp_btn_refresh)

	var list_frame: PanelContainer = PanelContainer.new()
	var lf_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_SUB, 16, COL_BORDER_SOFT, 2, 2)
	lf_sb.content_margin_left = 10.0
	lf_sb.content_margin_right = 10.0
	lf_sb.content_margin_top = 10.0
	lf_sb.content_margin_bottom = 10.0
	list_frame.add_theme_stylebox_override("panel", lf_sb)
	list_frame.custom_minimum_size = Vector2(0, 198)
	list_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(list_frame)

	var sc: ScrollContainer = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scroll_container(sc)
	list_frame.add_child(sc)

	_mp_room_list_vbox = VBoxContainer.new()
	_mp_room_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_room_list_vbox.add_theme_constant_override("separation", 8)
	sc.add_child(_mp_room_list_vbox)

	_mp_join_addr_edit = LineEdit.new()
	_style_line_edit(_mp_join_addr_edit, 48)
	_mp_join_addr_edit.text = "127.0.0.1"
	_add_aligned_row(right, "lobby.address", _mp_join_addr_edit, _mp_aligned_rows)

	_mp_join_port_edit = LineEdit.new()
	_style_line_edit(_mp_join_port_edit, 5)
	_mp_join_port_edit.text = "27680"
	_add_aligned_row(right, "lobby.port", _mp_join_port_edit, _mp_aligned_rows)

	var dj_row: HBoxContainer = HBoxContainer.new()
	var dj_sp: Control = Control.new()
	dj_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dj_row.add_child(dj_sp)
	_mp_btn_direct_join = _make_chunky_btn("", "teal", Vector2(ALIGNED_COL_W, 46), 17, 14)
	_mp_btn_direct_join.pressed.connect(_on_mp_direct_join_pressed)
	dj_row.add_child(_mp_btn_direct_join)
	right.add_child(dj_row)


func _build_lobby_modal() -> void:
	var shell: Dictionary = _create_modal_shell(
		"RoomLobbyModal", Vector2(1060, 620),
		COL_TEAL, COL_TEAL_LIP, Color.WHITE,
		Callable(self, "_on_lobby_leave_pressed")
	)
	_modal_lobby = shell["root"] as Control
	_lobby_title_label = shell["title"] as Label
	var r_hbox: HBoxContainer = shell["ribbon_hbox"] as HBoxContainer
	var body: MarginContainer = shell["body"] as MarginContainer
	_root.add_child(_modal_lobby)

	# Address badge & copy button in header ribbon (high-contrast dark teal pill)
	var addr_pill: PanelContainer = PanelContainer.new()
	var ap_sb: StyleBoxFlat = _make_flat_box(COL_TEAL_LIP, 10, Color(0, 0, 0, 0), 0, 0)
	ap_sb.content_margin_left = 12.0
	ap_sb.content_margin_right = 12.0
	ap_sb.content_margin_top = 5.0
	ap_sb.content_margin_bottom = 5.0
	addr_pill.add_theme_stylebox_override("panel", ap_sb)
	_lobby_addr_label = Label.new()
	_apply_font(_lobby_addr_label, true, 15, Color.WHITE)
	addr_pill.add_child(_lobby_addr_label)
	r_hbox.add_child(addr_pill)
	r_hbox.move_child(addr_pill, 1)

	_lobby_copy_btn = _make_chunky_btn("", "white", Vector2(110, 36), 14, 10)
	_lobby_copy_btn.pressed.connect(func() -> void:
		var addr: String = _lobby_addr_label.text.strip_edges()
		if not addr.is_empty():
			DisplayServer.clipboard_set(addr)
			show_toast(_loc("lobby.copied"))
	)
	r_hbox.add_child(_lobby_copy_btn)
	r_hbox.move_child(_lobby_copy_btn, 2)

	var split: HBoxContainer = HBoxContainer.new()
	split.add_theme_constant_override("separation", 22)
	body.add_child(split)

	# Left column: Roster cards + Interactive Cosmetic Picker
	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	split.add_child(left)

	_lobby_players_heading = Label.new()
	_apply_font(_lobby_players_heading, true, 19, COL_NAVY_INK)
	left.add_child(_lobby_players_heading)

	_lobby_players_grid = GridContainer.new()
	_lobby_players_grid.columns = 2
	_lobby_players_grid.add_theme_constant_override("h_separation", 10)
	_lobby_players_grid.add_theme_constant_override("v_separation", 8)
	_lobby_players_grid.custom_minimum_size = Vector2(0, 232)
	left.add_child(_lobby_players_grid)

	# Cosmetic Picker card
	var cos_card: PanelContainer = PanelContainer.new()
	var cc_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_SUB, 16, COL_BORDER_SOFT, 3, 2)
	cc_sb.content_margin_left = 14.0
	cc_sb.content_margin_right = 14.0
	cc_sb.content_margin_top = 10.0
	cc_sb.content_margin_bottom = 12.0
	cos_card.add_theme_stylebox_override("panel", cc_sb)
	left.add_child(cos_card)

	var cos_vbox: VBoxContainer = VBoxContainer.new()
	cos_vbox.add_theme_constant_override("separation", 8)
	cos_card.add_child(cos_vbox)

	_lobby_cosmetic_heading = Label.new()
	_apply_font(_lobby_cosmetic_heading, true, 17, COL_NAVY_INK)
	cos_vbox.add_child(_lobby_cosmetic_heading)

	# Head row
	var h_row: HBoxContainer = HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 6)
	cos_vbox.add_child(h_row)
	_lobby_head_label = Label.new()
	_lobby_head_label.custom_minimum_size = Vector2(54, 0)
	_apply_font(_lobby_head_label, false, 15, COL_MUTED_INK)
	h_row.add_child(_lobby_head_label)
	var h_flow: HFlowContainer = HFlowContainer.new()
	h_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_flow.add_theme_constant_override("h_separation", 6)
	h_flow.add_theme_constant_override("v_separation", 6)
	h_row.add_child(h_flow)
	_lobby_head_btns.clear()
	for hid: String in ZODIAC_HEADS:
		var hbtn: Button = _make_compact_chip(_loc("cosmetic.head." + hid))
		var cap_h: String = hid
		hbtn.pressed.connect(func() -> void:
			_pick_cosmetic(cap_h, "", -1)
		)
		h_flow.add_child(hbtn)
		_lobby_head_btns[hid] = hbtn

	# Back row
	var b_row: HBoxContainer = HBoxContainer.new()
	b_row.add_theme_constant_override("separation", 6)
	cos_vbox.add_child(b_row)
	_lobby_back_label = Label.new()
	_lobby_back_label.custom_minimum_size = Vector2(54, 0)
	_apply_font(_lobby_back_label, false, 15, COL_MUTED_INK)
	b_row.add_child(_lobby_back_label)
	var b_flow: HFlowContainer = HFlowContainer.new()
	b_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_flow.add_theme_constant_override("h_separation", 4)
	b_flow.add_theme_constant_override("v_separation", 6)
	b_row.add_child(b_flow)
	_lobby_back_btns.clear()
	for bid: String in BACK_ITEMS:
		var bbtn: Button = _make_compact_chip(_loc("cosmetic.back." + bid))
		var cap_b: String = bid
		bbtn.pressed.connect(func() -> void:
			_pick_cosmetic("", cap_b, -1)
		)
		b_flow.add_child(bbtn)
		_lobby_back_btns[bid] = bbtn

	# Color swatch row
	var c_row: HBoxContainer = HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 6)
	c_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	cos_vbox.add_child(c_row)
	_lobby_color_label = Label.new()
	_lobby_color_label.custom_minimum_size = Vector2(54, 0)
	_apply_font(_lobby_color_label, false, 15, COL_MUTED_INK)
	c_row.add_child(_lobby_color_label)
	_lobby_color_btns.clear()
	for c_idx: int in range(PALETTE_HEX.size()):
		var sw: Button = Button.new()
		sw.custom_minimum_size = Vector2(36, 36)
		sw.focus_mode = Control.FOCUS_NONE
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var cap_c: int = c_idx
		sw.mouse_entered.connect(_play_ui_hover)
		sw.pressed.connect(func() -> void:
			_play_ui_click()
			_pick_cosmetic("", "", cap_c)
		)
		c_row.add_child(sw)
		_lobby_color_btns.append(sw)

	# Vertical divider
	var div: ColorRect = ColorRect.new()
	div.color = COL_BORDER_SOFT
	div.custom_minimum_size = Vector2(2, 0)
	split.add_child(div)

	# Right column: 260px-aligned match settings + action buttons
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size = Vector2(400, 0)
	right.add_theme_constant_override("separation", 14)
	split.add_child(right)

	_lobby_aligned_rows.clear()
	_lobby_opt_pcount = OptionButton.new()
	_style_option_btn(_lobby_opt_pcount)
	_lobby_opt_pcount.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		_update_room_setting({"player_count": idx + 2})
	)
	_add_aligned_row(right, "lobby.player_count", _lobby_opt_pcount, _lobby_aligned_rows)

	_lobby_btn_fill_ai = _make_chunky_btn("", "teal", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_lobby_btn_fill_ai.pressed.connect(func() -> void:
		var nm: Node = get_node_or_null("/root/NetworkManager")
		var rs: Dictionary = nm.get("room_settings") if nm != null else {}
		_update_room_setting({"fill_ai": not bool(rs.get("fill_ai", true))})
	)
	_add_aligned_row(right, "lobby.fill_ai", _lobby_btn_fill_ai, _lobby_aligned_rows)

	_lobby_btn_twists = _make_chunky_btn("", "teal", Vector2(ALIGNED_COL_W, 40), 16, 12)
	_lobby_btn_twists.pressed.connect(func() -> void:
		var nm: Node = get_node_or_null("/root/NetworkManager")
		var rs: Dictionary = nm.get("room_settings") if nm != null else {}
		_update_room_setting({"twists_enabled": not bool(rs.get("twists_enabled", true))})
	)
	_add_aligned_row(right, "lobby.twists", _lobby_btn_twists, _lobby_aligned_rows)

	_lobby_opt_course = OptionButton.new()
	_style_option_btn(_lobby_opt_course)
	_lobby_opt_course.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		var meta_id: String = str(_lobby_opt_course.get_item_metadata(idx))
		if not meta_id.is_empty():
			_selected_course_id = meta_id
			_update_room_setting({"course_id": meta_id})
			workshop_selected.emit(meta_id)
	)
	_add_aligned_row(right, "lobby.course", _lobby_opt_course, _lobby_aligned_rows)

	_lobby_opt_heats = OptionButton.new()
	_style_option_btn(_lobby_opt_heats)
	for h_n: int in range(1, 6):
		_lobby_opt_heats.add_item(str(h_n), h_n)
	_lobby_opt_heats.item_selected.connect(func(idx: int) -> void:
		if _syncing_ui:
			return
		_update_room_setting({"heats_count": idx + 1})
	)
	_add_aligned_row(right, "lobby.heats", _lobby_opt_heats, _lobby_aligned_rows)

	var fill_sp: Control = Control.new()
	fill_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(fill_sp)

	_lobby_status_label = Label.new()
	_lobby_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_lobby_status_label, false, 15, COL_MUTED_INK)
	right.add_child(_lobby_status_label)

	_lobby_btn_start = _make_chunky_btn("", "coral", Vector2(0, 52), 20, 16)
	_lobby_btn_start.pressed.connect(func() -> void:
		room_start_requested.emit()
	)
	right.add_child(_lobby_btn_start)

	_lobby_btn_ready = _make_chunky_btn("", "teal", Vector2(0, 52), 20, 16)
	_lobby_btn_ready.pressed.connect(func() -> void:
		var nm: Node = get_node_or_null("/root/NetworkManager")
		if nm != null and nm.has_method("toggle_local_ready"):
			nm.call("toggle_local_ready")
	)
	right.add_child(_lobby_btn_ready)

	_lobby_btn_leave = _make_chunky_btn("", "white", Vector2(0, 46), 17, 14)
	_lobby_btn_leave.pressed.connect(_on_lobby_leave_pressed)
	right.add_child(_lobby_btn_leave)


func _make_compact_chip(label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(48, 30)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(_play_ui_hover)
	btn.pressed.connect(_play_ui_click)
	return btn


func _style_chip(btn: Button, active: bool) -> void:
	var bg: Color = COL_TEAL if active else COL_CLOUD_WHITE
	var lip: Color = COL_TEAL_LIP if active else COL_LIP_WHITE
	var ink: Color = Color.WHITE if active else COL_BODY_INK
	var side: int = 0 if active else 2
	var s_n: StyleBoxFlat = _make_flat_box(bg, 10, lip, 3, side)
	s_n.content_margin_left = 7.0
	s_n.content_margin_right = 7.0
	s_n.content_margin_top = 3.0
	s_n.content_margin_bottom = 5.0
	var s_h: StyleBoxFlat = _make_flat_box(bg.lightened(0.06) if active else Color("#F1F5F9"), 10, lip, 3, side)
	s_h.content_margin_left = 7.0
	s_h.content_margin_right = 7.0
	s_h.content_margin_top = 3.0
	s_h.content_margin_bottom = 5.0
	btn.add_theme_stylebox_override("normal", s_n)
	btn.add_theme_stylebox_override("hover", s_h)
	btn.add_theme_stylebox_override("pressed", s_n)
	if _font_bold != null:
		btn.add_theme_font_override("font", _font_bold)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", ink)
	btn.add_theme_color_override("font_hover_color", ink)
	btn.add_theme_color_override("font_pressed_color", ink)


func _build_workshop_modal() -> void:
	var shell: Dictionary = _create_modal_shell(
		"WorkshopModal", Vector2(880, 560),
		COL_YELLOW, COL_YELLOW_LIP, COL_NAVY_INK,
		Callable(self, "_close_workshop")
	)
	_modal_workshop = shell["root"] as Control
	_ws_title_label = shell["title"] as Label
	var body: MarginContainer = shell["body"] as MarginContainer
	_root.add_child(_modal_workshop)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	body.add_child(vbox)

	var list_frame: PanelContainer = PanelContainer.new()
	var lf_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_SUB, 18, COL_BORDER_SOFT, 2, 2)
	lf_sb.content_margin_left = 14.0
	lf_sb.content_margin_right = 14.0
	lf_sb.content_margin_top = 14.0
	lf_sb.content_margin_bottom = 14.0
	list_frame.add_theme_stylebox_override("panel", lf_sb)
	list_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(list_frame)

	var sc: ScrollContainer = ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scroll_container(sc)
	list_frame.add_child(sc)

	_ws_list_vbox = VBoxContainer.new()
	_ws_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ws_list_vbox.add_theme_constant_override("separation", 12)
	sc.add_child(_ws_list_vbox)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	_ws_btn_reload = _make_chunky_btn("", "white", Vector2(148, 46), 16, 14)
	_ws_btn_reload.pressed.connect(func() -> void:
		var wm: Node = get_node_or_null("/root/WorkshopManager")
		if wm != null and wm.has_method("reload_all"):
			wm.call("reload_all")
			var count: int = (wm.call("get_all_courses") as Array).size()
			show_toast(_loc("workshop.reloaded_toast", {"count": count}))
		_rebuild_workshop_list()
	)
	footer.add_child(_ws_btn_reload)

	_ws_btn_export = _make_chunky_btn("", "teal", Vector2(160, 46), 16, 14)
	_ws_btn_export.pressed.connect(func() -> void:
		var wm: Node = get_node_or_null("/root/WorkshopManager")
		if wm != null and wm.has_method("export_template_json"):
			var res: Dictionary = wm.call("export_template_json") as Dictionary
			if bool(res.get("ok", false)):
				show_toast(_loc("workshop.exported_toast", {"path": str(res.get("path", ""))}))
			else:
				show_toast(_loc("workshop.err_export"))
	)
	footer.add_child(_ws_btn_export)

	_ws_btn_steam = _make_chunky_btn("", "white", Vector2(150, 46), 16, 14)
	_ws_btn_steam.pressed.connect(func() -> void:
		var sm: Node = get_node_or_null("/root/SteamManager")
		if sm != null and sm.has_method("open_workshop_overlay") and bool(sm.call("open_workshop_overlay")):
			return
		show_toast(_loc("workshop.err_steam_offline"))
	)
	footer.add_child(_ws_btn_steam)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(sp)

	_ws_btn_close = _make_chunky_btn("", "yellow", Vector2(140, 46), 17, 14)
	_ws_btn_close.pressed.connect(_close_workshop)
	footer.add_child(_ws_btn_close)


func _build_prep_hud() -> void:
	_phase_prep = Control.new()
	_phase_prep.name = "PrepHUD"
	_phase_prep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_phase_prep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_prep.visible = false
	_root.add_child(_phase_prep)

	# Top-center compact outlined header + budget pill
	var top_center: VBoxContainer = VBoxContainer.new()
	top_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_center.offset_left = -240.0
	top_center.offset_right = 240.0
	top_center.offset_top = 18.0
	top_center.offset_bottom = 128.0
	top_center.add_theme_constant_override("separation", 6)
	top_center.alignment = BoxContainer.ALIGNMENT_CENTER
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_prep.add_child(top_center)

	_prep_header_label = Label.new()
	_prep_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prep_header_label.label_settings = _make_outlined_settings(true, 34, COL_YELLOW, 9, 6, Vector2(0, 4))
	top_center.add_child(_prep_header_label)

	var info_hbox: HBoxContainer = HBoxContainer.new()
	info_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	info_hbox.add_theme_constant_override("separation", 10)
	info_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.add_child(info_hbox)

	var b_pill: PanelContainer = PanelContainer.new()
	var bp_sb: StyleBoxFlat = _make_flat_box(Color(1, 1, 1, 0.95), 14, COL_LIP_WHITE, 4, 2)
	bp_sb.content_margin_left = 14.0
	bp_sb.content_margin_right = 14.0
	bp_sb.content_margin_top = 4.0
	bp_sb.content_margin_bottom = 6.0
	b_pill.add_theme_stylebox_override("panel", bp_sb)
	b_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prep_budget_label = Label.new()
	_apply_font(_prep_budget_label, true, 16, COL_NAVY_INK)
	b_pill.add_child(_prep_budget_label)
	info_hbox.add_child(b_pill)

	var h_pill: PanelContainer = PanelContainer.new()
	var hp_sb: StyleBoxFlat = _make_flat_box(COL_TEAL, 14, COL_TEAL_LIP, 4, 0)
	hp_sb.content_margin_left = 12.0
	hp_sb.content_margin_right = 12.0
	hp_sb.content_margin_top = 4.0
	hp_sb.content_margin_bottom = 6.0
	h_pill.add_theme_stylebox_override("panel", hp_sb)
	h_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prep_heat_label = Label.new()
	_apply_font(_prep_heat_label, true, 16, Color.WHITE)
	h_pill.add_child(_prep_heat_label)
	info_hbox.add_child(h_pill)

	# Tiny subtle center crosshair dot
	var cross_center: CenterContainer = CenterContainer.new()
	cross_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cross_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_prep.add_child(cross_center)
	_prep_crosshair = _CrosshairDot.new()
	cross_center.add_child(_prep_crosshair)

	_prep_hint_label = Label.new()
	_prep_hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prep_hint_label.offset_left = -280.0
	_prep_hint_label.offset_right = 280.0
	_prep_hint_label.offset_top = -222.0
	_prep_hint_label.offset_bottom = -188.0
	_prep_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prep_hint_label.label_settings = _make_outlined_settings(true, 18, COL_CLOUD_WHITE, 6, 3, Vector2(0, 2))
	_prep_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_prep.add_child(_prep_hint_label)

	# Bottom-center 3-slot Orcs Must Die! floating trap hotbar
	var bot_wrap: VBoxContainer = VBoxContainer.new()
	bot_wrap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bot_wrap.offset_left = -280.0
	bot_wrap.offset_right = 280.0
	bot_wrap.offset_top = -176.0
	bot_wrap.offset_bottom = -14.0
	bot_wrap.add_theme_constant_override("separation", 10)
	bot_wrap.alignment = BoxContainer.ALIGNMENT_END
	bot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_prep.add_child(bot_wrap)

	var hotbar: HBoxContainer = HBoxContainer.new()
	hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar.add_theme_constant_override("separation", 16)
	hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_wrap.add_child(hotbar)

	_prep_slot_panels.clear()
	_prep_slot_glows.clear()
	_prep_slot_icons.clear()
	_prep_slot_names.clear()
	_prep_slot_surfaces.clear()
	_prep_slot_surf_bgs.clear()

	for i: int in range(3):
		var slot_root: Control = Control.new()
		slot_root.custom_minimum_size = Vector2(158, 118)
		slot_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hotbar.add_child(slot_root)

		var glow: Panel = Panel.new()
		glow.position = Vector2(-5, -5)
		glow.size = Vector2(168, 120)
		var g_sb: StyleBoxFlat = StyleBoxFlat.new()
		g_sb.bg_color = Color(0.07, 0.72, 0.84, 0.30)
		g_sb.set_corner_radius_all(22)
		g_sb.set_border_width_all(3)
		g_sb.border_color = Color(0.07, 0.72, 0.84, 0.90)
		glow.add_theme_stylebox_override("panel", g_sb)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.visible = false
		slot_root.add_child(glow)
		_prep_slot_glows.append(glow)

		var tile: PanelContainer = PanelContainer.new()
		tile.position = Vector2(0, 8)
		tile.size = Vector2(158, 108)
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var cap_idx: int = i
		tile.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb: InputEventMouseButton = ev as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					_play_ui_click()
					var page_start: int = (_prep_selected_idx / 3) * 3
					trap_slot_selected.emit(clampi(page_start + cap_idx, 0, maxi(0, _prep_traps.size() - 1)))
		)
		slot_root.add_child(tile)
		_prep_slot_panels.append(tile)

		var tv: VBoxContainer = VBoxContainer.new()
		tv.add_theme_constant_override("separation", 3)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(tv)

		var top_r: HBoxContainer = HBoxContainer.new()
		top_r.alignment = BoxContainer.ALIGNMENT_CENTER
		top_r.add_theme_constant_override("separation", 6)
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(top_r)

		var surf_bg: PanelContainer = PanelContainer.new()
		surf_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var surf_lbl: Label = Label.new()
		_apply_font(surf_lbl, true, 12, COL_NAVY_INK)
		surf_bg.add_child(surf_lbl)
		top_r.add_child(surf_bg)
		_prep_slot_surf_bgs.append(surf_bg)
		_prep_slot_surfaces.append(surf_lbl)

		var icon_center: CenterContainer = CenterContainer.new()
		icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ico: _TrapIcon = _TrapIcon.new()
		icon_center.add_child(ico)
		tv.add_child(icon_center)
		_prep_slot_icons.append(ico)

		var nm_lbl: Label = Label.new()
		nm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_font(nm_lbl, true, 17, COL_NAVY_INK)
		tv.add_child(nm_lbl)
		_prep_slot_names.append(nm_lbl)

	# Keycap chips bar (honestly reflects exact controls: R rotate, LMB place, Q cycle traps, 1-3 sector teleport)
	var key_row: HBoxContainer = HBoxContainer.new()
	key_row.alignment = BoxContainer.ALIGNMENT_CENTER
	key_row.add_theme_constant_override("separation", 10)
	key_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_wrap.add_child(key_row)

	var rot_pack: Dictionary = _make_keycap_chip("R", "")
	_prep_key_rotate_lbl = rot_pack["label"] as Label
	key_row.add_child(rot_pack["panel"] as Control)

	var plc_pack: Dictionary = _make_keycap_chip("LMB", "")
	_prep_key_place_cap = plc_pack["key"] as Label
	_prep_key_place_lbl = plc_pack["label"] as Label
	key_row.add_child(plc_pack["panel"] as Control)

	var cyc_pack: Dictionary = _make_keycap_chip("Q", "")
	_prep_key_cycle_lbl = cyc_pack["label"] as Label
	key_row.add_child(cyc_pack["panel"] as Control)

	var tp_pack: Dictionary = _make_keycap_chip("1-3", "")
	_prep_key_teleport_lbl = tp_pack["label"] as Label
	key_row.add_child(tp_pack["panel"] as Control)

	_prep_page_badge = Label.new()
	_prep_page_badge.label_settings = _make_outlined_settings(true, 14, COL_CLOUD_WHITE, 5, 2, Vector2(0, 1))
	key_row.add_child(_prep_page_badge)


func _make_keycap_chip(key_text: String, action_text: String) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = _make_flat_box(Color(1, 1, 1, 0.94), 12, COL_LIP_WHITE, 4, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hb)

	var cap: PanelContainer = PanelContainer.new()
	var c_sb: StyleBoxFlat = _make_flat_box(COL_NAVY_INK, 7, Color("#0F172A"), 2, 0)
	c_sb.content_margin_left = 7.0
	c_sb.content_margin_right = 7.0
	c_sb.content_margin_top = 1.0
	c_sb.content_margin_bottom = 2.0
	cap.add_theme_stylebox_override("panel", c_sb)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k_lbl: Label = Label.new()
	k_lbl.text = key_text
	_apply_font(k_lbl, true, 13, Color.WHITE)
	cap.add_child(k_lbl)
	hb.add_child(cap)

	var a_lbl: Label = Label.new()
	a_lbl.text = action_text
	_apply_font(a_lbl, true, 14, COL_NAVY_INK)
	hb.add_child(a_lbl)

	return {"panel": panel, "key": k_lbl, "label": a_lbl}


func _build_race_hud() -> void:
	_phase_race = Control.new()
	_phase_race.name = "RaceHUD"
	_phase_race.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_phase_race.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_race.visible = false
	_root.add_child(_phase_race)

	# Top-left chunky white/navy rank badge
	var rank_card: PanelContainer = PanelContainer.new()
	rank_card.position = Vector2(24, 20)
	var rc_sb: StyleBoxFlat = _make_flat_box(Color(1, 1, 1, 0.96), 18, COL_LIP_WHITE, 6, 2)
	rc_sb.content_margin_left = 16.0
	rc_sb.content_margin_right = 18.0
	rc_sb.content_margin_top = 8.0
	rc_sb.content_margin_bottom = 10.0
	rank_card.add_theme_stylebox_override("panel", rc_sb)
	rank_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_race.add_child(rank_card)

	var rc_hb: HBoxContainer = HBoxContainer.new()
	rc_hb.add_theme_constant_override("separation", 8)
	rc_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	rc_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_card.add_child(rc_hb)

	_race_rank_crown = _MiniCrown.new()
	rc_hb.add_child(_race_rank_crown)

	_race_rank_label = Label.new()
	_race_rank_label.text = "1/4"
	_apply_font(_race_rank_label, true, 30, COL_NAVY_INK)
	rc_hb.add_child(_race_rank_label)

	# Top-center bold outlined timer + heat label
	var top_center: VBoxContainer = VBoxContainer.new()
	top_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_center.offset_left = -280.0
	top_center.offset_right = 280.0
	top_center.offset_top = 12.0
	top_center.offset_bottom = 200.0
	top_center.add_theme_constant_override("separation", 2)
	top_center.alignment = BoxContainer.ALIGNMENT_CENTER
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_race.add_child(top_center)

	_race_timer_label = Label.new()
	_race_timer_label.text = "01:08"
	_race_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race_timer_label.label_settings = _make_outlined_settings(true, 44, COL_CLOUD_WHITE, 10, 8, Vector2(0, 4))
	top_center.add_child(_race_timer_label)

	_race_heat_label = Label.new()
	_race_heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race_heat_label.label_settings = _make_outlined_settings(true, 17, COL_YELLOW, 6, 3, Vector2(0, 2))
	top_center.add_child(_race_heat_label)

	# Heat 3 / Twist floating sky banner (upper-center, never blocks runners!)
	_race_twist_wrap = VBoxContainer.new()
	_race_twist_wrap.add_theme_constant_override("separation", 6)
	_race_twist_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_race_twist_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_twist_wrap.visible = false
	top_center.add_child(_race_twist_wrap)

	var fb_center: CenterContainer = CenterContainer.new()
	fb_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fb_panel: PanelContainer = PanelContainer.new()
	var fb_sb: StyleBoxFlat = _make_flat_box(COL_YELLOW, 16, COL_YELLOW_LIP, 5, 2)
	fb_sb.border_color = COL_NAVY_INK
	fb_sb.border_width_bottom = 5
	fb_sb.content_margin_left = 20.0
	fb_sb.content_margin_right = 20.0
	fb_sb.content_margin_top = 5.0
	fb_sb.content_margin_bottom = 7.0
	fb_panel.add_theme_stylebox_override("panel", fb_sb)
	_race_final_banner_lbl = Label.new()
	_apply_font(_race_final_banner_lbl, true, 20, COL_NAVY_INK)
	fb_panel.add_child(_race_final_banner_lbl)
	fb_center.add_child(fb_panel)
	_race_twist_wrap.add_child(fb_center)

	var tw_center: CenterContainer = CenterContainer.new()
	tw_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw_panel: PanelContainer = PanelContainer.new()
	var tw_sb: StyleBoxFlat = _make_flat_box(COL_CORAL, 14, COL_CORAL_LIP, 4, 0)
	tw_sb.content_margin_left = 18.0
	tw_sb.content_margin_right = 18.0
	tw_sb.content_margin_top = 4.0
	tw_sb.content_margin_bottom = 6.0
	tw_panel.add_theme_stylebox_override("panel", tw_sb)
	_race_twist_banner_lbl = Label.new()
	_apply_font(_race_twist_banner_lbl, true, 16, Color.WHITE)
	tw_panel.add_child(_race_twist_banner_lbl)
	tw_center.add_child(tw_panel)
	_race_twist_wrap.add_child(tw_center)

	# Top-right live takedown feed
	_race_feed_vbox = VBoxContainer.new()
	_race_feed_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_race_feed_vbox.offset_left = -384.0
	_race_feed_vbox.offset_right = -24.0
	_race_feed_vbox.offset_top = 22.0
	_race_feed_vbox.offset_bottom = 320.0
	_race_feed_vbox.add_theme_constant_override("separation", 8)
	_race_feed_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_race.add_child(_race_feed_vbox)

	# Respawning label
	_race_respawn_label = Label.new()
	_race_respawn_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_race_respawn_label.offset_left = -180.0
	_race_respawn_label.offset_right = 180.0
	_race_respawn_label.offset_top = -118.0
	_race_respawn_label.offset_bottom = -80.0
	_race_respawn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race_respawn_label.label_settings = _make_outlined_settings(true, 26, COL_CORAL, 8, 5, Vector2(0, 3))
	_race_respawn_label.visible = false
	_phase_race.add_child(_race_respawn_label)

	# Bottom-center slim action + onboarding keycap bar
	var bot_center: CenterContainer = CenterContainer.new()
	bot_center.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bot_center.offset_left = -360.0
	bot_center.offset_right = 360.0
	bot_center.offset_top = -62.0
	bot_center.offset_bottom = -14.0
	bot_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phase_race.add_child(bot_center)

	var pill_hbox: HBoxContainer = HBoxContainer.new()
	pill_hbox.add_theme_constant_override("separation", 10)
	pill_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pill_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_center.add_child(pill_hbox)

	var move_pack: Dictionary = _make_keycap_chip("WASD", "")
	_race_move_key_lbl = move_pack["label"] as Label
	pill_hbox.add_child(move_pack["panel"] as Control)

	var jump_pack: Dictionary = _make_keycap_chip("Space", "")
	_race_jump_key_lbl = jump_pack["label"] as Label
	pill_hbox.add_child(jump_pack["panel"] as Control)

	var dive_pack: Dictionary = _make_keycap_chip("Shift", "")
	_race_dive_pill = dive_pack["panel"] as PanelContainer
	_race_dive_key_lbl = dive_pack["label"] as Label
	pill_hbox.add_child(_race_dive_pill)

	var shove_pack: Dictionary = _make_keycap_chip("E", "")
	_race_shove_pill = shove_pack["panel"] as PanelContainer
	_race_shove_key_lbl = shove_pack["label"] as Label
	pill_hbox.add_child(_race_shove_pill)


func _build_results_view() -> void:
	_phase_results = Control.new()
	_phase_results.name = "ResultsView"
	_phase_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_phase_results.visible = false
	_root.add_child(_phase_results)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_phase_results.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(960, 560)
	var c_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 24, COL_LIP_WHITE, 10, 2)
	c_sb.border_width_top = 0
	c_sb.content_margin_left = 0.0
	c_sb.content_margin_right = 0.0
	c_sb.content_margin_top = 0.0
	c_sb.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", c_sb)
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	card.add_child(vbox)

	_results_ribbon = PanelContainer.new()
	vbox.add_child(_results_ribbon)
	var rh: HBoxContainer = HBoxContainer.new()
	rh.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_theme_constant_override("separation", 16)
	_results_ribbon.add_child(rh)

	_results_title_label = Label.new()
	_results_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_font(_results_title_label, true, 26, COL_NAVY_INK)
	rh.add_child(_results_title_label)

	_results_sub_label = Label.new()
	_apply_font(_results_sub_label, true, 16, COL_NAVY_INK)
	rh.add_child(_results_sub_label)

	var body: MarginContainer = MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("margin_left", 26)
	body.add_theme_constant_override("margin_right", 26)
	body.add_theme_constant_override("margin_top", 12)
	body.add_theme_constant_override("margin_bottom", 12)
	vbox.add_child(body)

	var bv: VBoxContainer = VBoxContainer.new()
	bv.add_theme_constant_override("separation", 12)
	body.add_child(bv)

	_results_standings_vbox = VBoxContainer.new()
	_results_standings_vbox.add_theme_constant_override("separation", 6)
	_results_standings_vbox.custom_minimum_size = Vector2(0, 210)
	bv.add_child(_results_standings_vbox)

	_results_awards_hbox = HBoxContainer.new()
	_results_awards_hbox.add_theme_constant_override("separation", 14)
	_results_awards_hbox.custom_minimum_size = Vector2(0, 128)
	bv.add_child(_results_awards_hbox)

	_results_next_twist_label = Label.new()
	_results_next_twist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_results_next_twist_label, true, 17, COL_CORAL)
	_results_next_twist_label.visible = false
	bv.add_child(_results_next_twist_label)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	bv.add_child(footer)

	_results_btn_title = _make_chunky_btn("", "white", Vector2(210, 50), 18, 16)
	_results_btn_title.pressed.connect(func() -> void:
		return_to_title_requested.emit()
	)
	footer.add_child(_results_btn_title)

	_results_btn_primary = _make_chunky_btn("", "coral", Vector2(230, 52), 20, 16)
	_results_btn_primary.pressed.connect(func() -> void:
		if _phase == "cup_end":
			rematch_requested.emit()
		else:
			continue_heat_requested.emit()
	)
	footer.add_child(_results_btn_primary)


func _build_pause_modal() -> void:
	var shell: Dictionary = _create_modal_shell(
		"PauseModal", Vector2(430, 404),
		COL_TEAL, COL_TEAL_LIP, Color.WHITE,
		Callable(self, "_on_pause_resume")
	)
	_modal_pause = shell["root"] as Control
	_pause_title_label = shell["title"] as Label
	var body: MarginContainer = shell["body"] as MarginContainer
	_root.add_child(_modal_pause)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(vbox)

	_pause_online_label = Label.new()
	_pause_online_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_online_label.visible = false
	_apply_font(_pause_online_label, false, 14, COL_MUTED_INK)
	vbox.add_child(_pause_online_label)

	_pause_btn_resume = _make_chunky_btn("", "coral", Vector2(290, 52), 20, 16)
	_pause_btn_resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_btn_resume.pressed.connect(_on_pause_resume)
	vbox.add_child(_pause_btn_resume)

	_pause_btn_settings = _make_chunky_btn("", "teal", Vector2(290, 48), 18, 16)
	_pause_btn_settings.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_btn_settings.pressed.connect(func() -> void:
		_open_settings(0)
	)
	vbox.add_child(_pause_btn_settings)

	_pause_btn_restart = _make_chunky_btn("", "yellow", Vector2(290, 48), 18, 16)
	_pause_btn_restart.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_btn_restart.pressed.connect(func() -> void:
		_set_paused_internal(false)
		restart_cup_requested.emit()
	)
	vbox.add_child(_pause_btn_restart)

	_pause_btn_title = _make_chunky_btn("", "white", Vector2(290, 48), 18, 16)
	_pause_btn_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_btn_title.pressed.connect(func() -> void:
		_set_paused_internal(false)
		return_to_title_requested.emit()
	)
	vbox.add_child(_pause_btn_title)


func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastBanner"
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.offset_left = -240.0
	_toast_panel.offset_right = 240.0
	_toast_panel.offset_top = -116.0
	_toast_panel.offset_bottom = -64.0
	var t_sb: StyleBoxFlat = _make_flat_box(COL_NAVY_INK, 14, Color("#0F172A"), 5, 0)
	t_sb.content_margin_left = 18.0
	t_sb.content_margin_right = 18.0
	t_sb.content_margin_top = 10.0
	t_sb.content_margin_bottom = 12.0
	_toast_panel.add_theme_stylebox_override("panel", t_sb)
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_font(_toast_label, true, 16, Color.WHITE)
	_toast_panel.add_child(_toast_label)


# --- Modal Open/Close & State Sync ---

func _update_scrim() -> void:
	var any_modal: bool = false
	for m: Control in [_modal_settings, _modal_multiplayer, _modal_lobby, _modal_workshop, _modal_pause]:
		if m != null and m.visible:
			any_modal = true
			break
	if _phase_results != null and _phase_results.visible:
		any_modal = true
	if _scrim != null:
		_scrim.visible = any_modal
	# Keep title logo/buttons cleanly hidden while a modal covers the title screen
	if _phase_title != null:
		_phase_title.visible = (_phase == "title") and not any_modal


func _close_all_modals(emit_unpause: bool = true) -> void:
	_disarm_reset_confirm()
	for m: Control in [_modal_settings, _modal_multiplayer, _modal_lobby, _modal_workshop, _modal_pause]:
		if m != null:
			m.visible = false
	if emit_unpause and _paused:
		_paused = false
		pause_toggled.emit(false)
	_update_scrim()


func _open_settings(tab_idx: int) -> void:
	_switch_settings_tab(tab_idx)
	_sync_settings_to_ui()
	_disarm_reset_confirm()
	_modal_settings.visible = true
	_update_scrim()


func _close_settings() -> void:
	_disarm_reset_confirm()
	_modal_settings.visible = false
	_update_scrim()


func _switch_settings_tab(tab_idx: int) -> void:
	_settings_tab = clampi(tab_idx, 0, _settings_tab_pages.size() - 1)
	for i: int in range(_settings_tab_pages.size()):
		_settings_tab_pages[i].visible = (i == _settings_tab)
	for i: int in range(_settings_tab_btns.size()):
		_style_chunky_btn(_settings_tab_btns[i], "teal" if i == _settings_tab else "white", 17, 14)


func _open_multiplayer() -> void:
	_mp_error_label.visible = false
	_mp_host_cap_opt.select(clampi(_selected_player_count - 2, 0, 6))
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_nickname"):
		var nick: String = str(sm.call("get_effective_nickname"))
		_mp_room_name_edit.placeholder_text = _loc("lobby.default_room_fmt", {"name": nick})
	_modal_multiplayer.visible = true
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("start_room_discovery"):
		nm.call("start_room_discovery")
	_rebuild_room_list()
	_update_scrim()


func _close_multiplayer() -> void:
	_modal_multiplayer.visible = false
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("stop_room_discovery"):
		nm.call("stop_room_discovery")
	_update_scrim()


func _open_lobby_modal() -> void:
	_rebuild_course_option()
	_modal_multiplayer.visible = false
	_modal_lobby.visible = true
	_refresh_lobby_view()
	_update_scrim()


func _open_workshop() -> void:
	_rebuild_workshop_list()
	_modal_workshop.visible = true
	_update_scrim()


func _close_workshop() -> void:
	_modal_workshop.visible = false
	_update_scrim()


func _set_paused_internal(paused_state: bool) -> void:
	if _phase != "prep" and _phase != "race":
		return
	_paused = paused_state
	_modal_pause.visible = _paused
	if _paused:
		var nm: Node = get_node_or_null("/root/NetworkManager")
		var is_online: bool = nm != null and bool(nm.call("is_online"))
		if is_online:
			var tr: String = str(nm.get("transport"))
			var badge: String = _loc("lobby.steam_badge") if tr == "STEAM" else _loc("lobby.lan_badge")
			_pause_online_label.text = _loc("pause.online_notice", {"badge": badge})
			_pause_online_label.visible = true
			_pause_btn_restart.disabled = not bool(nm.get("is_host"))
		else:
			_pause_online_label.visible = false
			_pause_btn_restart.disabled = false
	else:
		_modal_settings.visible = false
	_update_scrim()
	pause_toggled.emit(_paused)


func _on_pause_resume() -> void:
	_set_paused_internal(false)


# --- Settings Actions ---

func _apply_setting(partial: Dictionary) -> void:
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("apply_partial"):
		sm.call("apply_partial", partial, true)


func _commit_nickname(raw: String, notify: bool = true) -> void:
	var clean: String = raw.strip_edges().substr(0, 18)
	_apply_setting({"nickname": clean})
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("update_local_profile"):
		var eff: String = clean if not clean.is_empty() else _loc("common.default_nick")
		nm.call("update_local_profile", {"name": eff})
	if notify:
		show_toast(_loc("settings.saved_toast"))


func _on_reset_defaults_pressed() -> void:
	if not _reset_confirm_armed:
		_reset_confirm_armed = true
		_reset_confirm_timer = 3.5
		_settings_reset_btn.text = _loc("menu.confirm") + " · " + _loc("menu.reset")
		_style_chunky_btn(_settings_reset_btn, "coral", 16, 14)
		return
	_disarm_reset_confirm()
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("reset_defaults"):
		sm.call("reset_defaults", true)
	_sync_settings_to_ui()
	show_toast(_loc("settings.reset_toast"))


func _disarm_reset_confirm() -> void:
	_reset_confirm_armed = false
	_reset_confirm_timer = 0.0
	if _settings_reset_btn != null:
		_settings_reset_btn.text = _loc("menu.reset")
		_style_chunky_btn(_settings_reset_btn, "white", 16, 14)


func _sync_settings_to_ui() -> void:
	if _opt_window_mode == null:
		return
	_syncing_ui = true
	var sm: Node = get_node_or_null("/root/SettingsManager")
	var wm: int = int(sm.get("window_mode")) if sm != null else 0
	var res: String = str(sm.get("resolution")) if sm != null else "1280x720"
	var vsync: bool = bool(sm.get("vsync")) if sm != null else true
	var shd: int = int(sm.get("shadow_quality")) if sm != null else 1
	var m_vol: float = float(sm.get("master_volume")) if sm != null else 0.85
	var s_vol: float = float(sm.get("sfx_volume")) if sm != null else 0.90
	var muted: bool = bool(sm.get("muted")) if sm != null else false
	var sens: float = float(sm.get("mouse_sensitivity")) if sm != null else 1.0
	var inv_y: bool = bool(sm.get("invert_y")) if sm != null else false
	var shake: bool = bool(sm.get("screen_shake")) if sm != null else true
	var loc_code: String = str(sm.get("locale")) if sm != null else "zh_TW"
	var nick: String = str(sm.get("nickname")) if sm != null else ""

	_opt_window_mode.select(clampi(wm, 0, 2))
	var res_idx: int = RESOLUTIONS.find(res)
	_opt_resolution.select(res_idx if res_idx >= 0 else 0)
	_set_toggle_btn(_btn_vsync, vsync, false)
	_opt_shadow.select(clampi(shd, 0, 2))

	_sld_master.value = round(m_vol * 100.0)
	_lbl_master_val.text = "%d%%" % int(round(m_vol * 100.0))
	_sld_sfx.value = round(s_vol * 100.0)
	_lbl_sfx_val.text = "%d%%" % int(round(s_vol * 100.0))
	_set_toggle_btn(_btn_muted, muted, true)

	_opt_language.select(0 if loc_code == "zh_TW" else 1)
	_edit_nickname.text = nick
	_sld_sens.value = sens
	_lbl_sens_val.text = "%.1fx" % sens
	_set_toggle_btn(_btn_invert_y, inv_y, false)
	_set_toggle_btn(_btn_shake, shake, false)
	_syncing_ui = false


func _set_toggle_btn(btn: Button, is_on: bool, coral_when_on: bool) -> void:
	btn.text = _loc("common.on") if is_on else _loc("common.off")
	var role: String = ("coral" if coral_when_on else "teal") if is_on else "slate"
	_style_chunky_btn(btn, role, 16, 12)


# --- Multiplayer & Lobby Handlers ---

func _parse_valid_port(raw: String) -> int:
	var clean: String = raw.strip_edges()
	if not clean.is_valid_int():
		return -1
	var p: int = clean.to_int()
	if p < 1024 or p > 65535:
		return -1
	return p


func _on_mp_host_lan_pressed() -> void:
	_mp_error_label.visible = false
	var port: int = _parse_valid_port(_mp_host_port_edit.text)
	if port < 0:
		_mp_error_label.text = _loc("lobby.err_bind_port", {"start": 1024, "end": 65535})
		_mp_error_label.visible = true
		show_toast(_mp_error_label.text)
		return
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var res: Dictionary = nm.call("host_lan_room", _mp_room_name_edit.text, port) as Dictionary
	if bool(res.get("ok", false)):
		var cap: int = clampi(_mp_host_cap_opt.selected + 2, 2, 8)
		nm.call("update_room_settings", {"player_count": cap, "course_id": _selected_course_id})
		set_phase_view("room_lobby")
	else:
		_mp_error_label.text = str(res.get("error", ""))
		_mp_error_label.visible = true


func _on_mp_host_steam_pressed() -> void:
	_mp_error_label.visible = false
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var cap: int = clampi(_mp_host_cap_opt.selected + 2, 2, 8)
	var res: Dictionary = nm.call("host_steam_room", _mp_room_name_edit.text, cap, 1) as Dictionary
	if bool(res.get("ok", false)):
		set_phase_view("room_lobby")
	else:
		_mp_error_label.text = str(res.get("error", _loc("lobby.err_steam_offline")))
		_mp_error_label.visible = true
		show_toast(_mp_error_label.text)


func _on_mp_direct_join_pressed() -> void:
	_mp_error_label.visible = false
	var addr: String = _mp_join_addr_edit.text.strip_edges()
	var port: int = _parse_valid_port(_mp_join_port_edit.text)
	if addr.find(":") < 0 and port < 0:
		_mp_error_label.text = _loc("lobby.err_bind_port", {"start": 1024, "end": 65535})
		_mp_error_label.visible = true
		return
	if port < 0:
		port = 27680
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm == null:
		return
	var res: Dictionary = nm.call("join_lan_room", addr, port) as Dictionary
	if bool(res.get("ok", false)):
		set_phase_view("room_lobby")
	else:
		_mp_error_label.text = str(res.get("error", ""))
		_mp_error_label.visible = true


func _on_lan_rooms_updated(rooms: Array) -> void:
	_lan_rooms = rooms.duplicate(true)
	_rebuild_room_list()


func _on_steam_rooms_updated(rooms: Array) -> void:
	_steam_rooms = rooms.duplicate(true)
	_rebuild_room_list()


func _on_network_error(reason: String) -> void:
	if not reason.is_empty():
		show_toast(reason, 3.2)
		if _mp_error_label != null and _modal_multiplayer.visible:
			_mp_error_label.text = reason
			_mp_error_label.visible = true
	if _phase == "room_lobby":
		set_phase_view("title")


func _on_room_state_changed() -> void:
	if _phase == "room_lobby" and _modal_lobby != null and _modal_lobby.visible:
		_refresh_lobby_view()


func _rebuild_room_list() -> void:
	if _mp_room_list_vbox == null:
		return
	for ch: Node in _mp_room_list_vbox.get_children():
		_mp_room_list_vbox.remove_child(ch)
		ch.queue_free()

	var combined: Array[Dictionary] = []
	for r: Variant in _lan_rooms:
		if typeof(r) == TYPE_DICTIONARY:
			combined.append(r as Dictionary)
	for r2: Variant in _steam_rooms:
		if typeof(r2) == TYPE_DICTIONARY:
			combined.append(r2 as Dictionary)

	if combined.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = _loc("lobby.no_rooms")
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.custom_minimum_size = Vector2(0, 140)
		_apply_font(empty_lbl, false, 16, COL_MUTED_INK)
		_mp_room_list_vbox.add_child(empty_lbl)
		return

	for room: Dictionary in combined:
		var row_card: PanelContainer = PanelContainer.new()
		var rc_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 14, COL_LIP_WHITE, 4, 2)
		rc_sb.content_margin_left = 12.0
		rc_sb.content_margin_right = 12.0
		rc_sb.content_margin_top = 8.0
		rc_sb.content_margin_bottom = 10.0
		row_card.add_theme_stylebox_override("panel", rc_sb)
		_mp_room_list_vbox.add_child(row_card)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		row_card.add_child(hb)

		var tr_str: String = str(room.get("transport", "ENET"))
		var badge_lbl: Label = Label.new()
		badge_lbl.text = _loc("lobby.steam_badge") if tr_str == "STEAM" else _loc("lobby.lan_badge")
		_apply_font(badge_lbl, true, 13, COL_TEAL if tr_str != "STEAM" else COL_CORAL)
		hb.add_child(badge_lbl)

		var name_lbl: Label = Label.new()
		name_lbl.text = str(room.get("name", _loc("lobby.title")))
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		_apply_font(name_lbl, true, 16, COL_NAVY_INK)
		hb.add_child(name_lbl)

		var cnt_lbl: Label = Label.new()
		cnt_lbl.text = "%d/%d" % [int(room.get("players", 1)), int(room.get("max", 4))]
		_apply_font(cnt_lbl, true, 15, COL_MUTED_INK)
		hb.add_child(cnt_lbl)

		var jbtn: Button = _make_chunky_btn(_loc("lobby.connect"), "teal", Vector2(98, 36), 14, 10)
		var cap_room: Dictionary = room.duplicate(true)
		jbtn.pressed.connect(func() -> void:
			var nm: Node = get_node_or_null("/root/NetworkManager")
			if nm == null:
				return
			if str(cap_room.get("transport", "ENET")) == "STEAM":
				var lid: int = int(cap_room.get("lobby_id", 0))
				var res: Dictionary = nm.call("join_steam_room", lid) as Dictionary
				if bool(res.get("ok", false)):
					set_phase_view("room_lobby")
			else:
				var r_addr: String = str(cap_room.get("address", "127.0.0.1"))
				var r_port: int = int(cap_room.get("port", 27680))
				var res2: Dictionary = nm.call("join_lan_room", r_addr, r_port) as Dictionary
				if bool(res2.get("ok", false)):
					set_phase_view("room_lobby")
		)
		hb.add_child(jbtn)


func _pick_cosmetic(head_id: String, back_id: String, color_idx: int) -> void:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	var sm: Node = get_node_or_null("/root/SettingsManager")
	var cur_h: String = str(sm.get("cosmetic_head")) if sm != null else "dragon"
	var cur_b: String = str(sm.get("cosmetic_back")) if sm != null else "windup_key"
	var cur_c: int = int(sm.get("cosmetic_color_idx")) if sm != null else 0

	var next_h: String = head_id if not head_id.is_empty() else cur_h
	var next_b: String = back_id if not back_id.is_empty() else cur_b
	var next_c: int = color_idx if color_idx >= 0 else cur_c

	if nm != null and nm.has_method("update_local_cosmetic"):
		nm.call("update_local_cosmetic", next_h, next_b, next_c)
	elif sm != null and sm.has_method("apply_partial"):
		sm.call("apply_partial", {
			"cosmetic_head": next_h,
			"cosmetic_back": next_b,
			"cosmetic_color_idx": next_c,
		}, true)
	cosmetic_changed.emit(next_h, next_b, next_c)
	_refresh_lobby_view()


func _update_room_setting(partial: Dictionary) -> void:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("update_room_settings"):
		nm.call("update_room_settings", partial)
	_refresh_lobby_view()


func _on_lobby_leave_pressed() -> void:
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_method("leave_room") and bool(nm.call("is_online")):
		nm.call("leave_room", false)
	set_phase_view("title")


func _refresh_lobby_view() -> void:
	if _lobby_players_grid == null:
		return
	var nm: Node = get_node_or_null("/root/NetworkManager")
	var sm: Node = get_node_or_null("/root/SettingsManager")
	var is_host: bool = true
	var is_online: bool = false
	var roster: Array[Dictionary] = []
	var settings: Dictionary = {
		"player_count": _selected_player_count,
		"fill_ai": true,
		"twists_enabled": true,
		"course_id": _selected_course_id,
		"heats_count": 3,
	}

	var cur_h: String = str(sm.get("cosmetic_head")) if sm != null else "dragon"
	var cur_b: String = str(sm.get("cosmetic_back")) if sm != null else "windup_key"
	var cur_c: int = clampi(int(sm.get("cosmetic_color_idx")) if sm != null else 0, 0, PALETTE_HEX.size() - 1)

	if nm != null and bool(nm.call("is_online")) and not _qa_lobby_demo:
		is_online = true
		is_host = bool(nm.get("is_host"))
		_lobby_title_label.text = str(nm.get("room_name"))
		_lobby_addr_label.text = str(nm.call("get_local_connect_string"))
		var raw_r: Variant = nm.get("room_roster")
		if typeof(raw_r) == TYPE_ARRAY:
			for e: Variant in (raw_r as Array):
				if typeof(e) == TYPE_DICTIONARY:
					roster.append(e as Dictionary)
		var rs_v: Variant = nm.get("room_settings")
		if typeof(rs_v) == TYPE_DICTIONARY:
			settings = rs_v as Dictionary
	else:
		var nick: String = str(sm.call("get_effective_nickname")) if (sm != null and sm.has_method("get_effective_nickname")) else _loc("common.default_nick")
		_lobby_title_label.text = _loc("lobby.default_room_fmt", {"name": nick})
		_lobby_addr_label.text = "192.168.1.24:27680"
		roster = [
			{"id": "p-1", "name": nick, "head": cur_h, "back": cur_b, "color_idx": cur_c, "is_host": true, "ready": true, "is_you": true},
			{"id": "p-2", "name": "小虎", "head": "tiger", "back": "tiger_tail", "color_idx": 1, "is_host": false, "ready": true, "is_ai": true},
			{"id": "p-3", "name": "兔寶", "head": "rabbit", "back": "rabbit_tail", "color_idx": 2, "is_host": false, "ready": true, "is_ai": true},
			{"id": "p-4", "name": "牛頓", "head": "ox", "back": "ox_tail", "color_idx": 3, "is_host": false, "ready": true, "is_ai": true},
			{"id": "p-5", "name": "金雞", "head": "rooster", "back": "rooster_wings", "color_idx": 4, "is_host": false, "ready": true, "is_ai": true},
			{"id": "p-6", "name": "粉豬", "head": "pig", "back": "pig_tail", "color_idx": 5, "is_host": false, "ready": true, "is_ai": true},
		]
		settings["player_count"] = 6

	_lobby_addr_label.get_parent().visible = not _lobby_addr_label.text.is_empty()
	_lobby_copy_btn.visible = not _lobby_addr_label.text.is_empty()

	var max_p: int = clampi(int(settings.get("player_count", 4)), 2, 8)
	_lobby_players_heading.text = "%s (%d / %d)" % [_loc("lobby.players"), roster.size(), max_p]

	for ch: Node in _lobby_players_grid.get_children():
		_lobby_players_grid.remove_child(ch)
		ch.queue_free()

	for i: int in range(roster.size()):
		var entry: Dictionary = roster[i]
		var e_head: String = str(entry.get("head", "dragon"))
		var e_cidx: int = clampi(int(entry.get("color_idx", i)), 0, PALETTE_HEX.size() - 1)
		var e_col: Color = Color.from_string(PALETTE_HEX[e_cidx], COL_TEAL)
		var e_ready: bool = bool(entry.get("ready", false))
		var e_host: bool = bool(entry.get("is_host", false))
		var e_ai: bool = bool(entry.get("is_ai", false))
		var e_you: bool = bool(entry.get("is_you", false))
		if nm != null and is_online and str(entry.get("peer_key", "")) == str(nm.get("local_peer_key")):
			e_you = true

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 14, e_col.darkened(0.22), 4, 2)
		card_sb.border_color = e_col if e_you else COL_LIP_WHITE
		card_sb.border_width_left = 6
		card_sb.content_margin_left = 10.0
		card_sb.content_margin_right = 12.0
		card_sb.content_margin_top = 6.0
		card_sb.content_margin_bottom = 8.0
		card.add_theme_stylebox_override("panel", card_sb)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hb)

		var av: _ZodiacAvatar = _ZodiacAvatar.new()
		av.configure(e_head, e_col)
		hb.add_child(av)

		var tv: VBoxContainer = VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 1)
		hb.add_child(tv)

		var nm_lbl: Label = Label.new()
		nm_lbl.text = str(entry.get("name", _loc("common.player")))
		nm_lbl.clip_text = true
		_apply_font(nm_lbl, true, 16, COL_NAVY_INK)
		tv.add_child(nm_lbl)

		var role_bits: PackedStringArray = PackedStringArray()
		if e_host:
			role_bits.append(_loc("common.host"))
		elif e_ai:
			role_bits.append(_loc("common.ai"))
		if e_you:
			role_bits.append(_loc("common.you"))
		role_bits.append(_loc("cosmetic.head." + e_head))
		var sub_lbl: Label = Label.new()
		sub_lbl.text = " · ".join(role_bits)
		_apply_font(sub_lbl, false, 12, COL_MUTED_INK)
		tv.add_child(sub_lbl)

		var rdy_lbl: Label = Label.new()
		rdy_lbl.text = _loc("common.ready_badge") if e_ready else _loc("common.not_ready_badge")
		_apply_font(rdy_lbl, true, 13, COL_TEAL_LIP if e_ready else COL_CORAL)
		hb.add_child(rdy_lbl)

		_lobby_players_grid.add_child(card)

	# Cosmetic picker selection visuals
	for hid: String in ZODIAC_HEADS:
		if _lobby_head_btns.has(hid):
			_style_chip(_lobby_head_btns[hid] as Button, hid == cur_h)
	for bid: String in BACK_ITEMS:
		if _lobby_back_btns.has(bid):
			_style_chip(_lobby_back_btns[bid] as Button, bid == cur_b)
	for c_idx: int in range(_lobby_color_btns.size()):
		var sw: Button = _lobby_color_btns[c_idx]
		var col: Color = Color.from_string(PALETTE_HEX[c_idx], COL_TEAL)
		var active: bool = (c_idx == cur_c)
		var s_sw: StyleBoxFlat = StyleBoxFlat.new()
		s_sw.bg_color = col
		s_sw.set_corner_radius_all(18)
		s_sw.set_border_width_all(4 if active else 2)
		var is_dark: bool = col.get_luminance() < 0.14
		s_sw.border_color = (COL_YELLOW if is_dark else COL_NAVY_INK) if active else col.darkened(0.25)
		sw.add_theme_stylebox_override("normal", s_sw)
		sw.add_theme_stylebox_override("hover", s_sw)
		sw.add_theme_stylebox_override("pressed", s_sw)
		sw.tooltip_text = _loc("cosmetic.color.%d" % c_idx)

	# Right column Match Settings
	_syncing_ui = true
	_lobby_opt_pcount.select(clampi(max_p - 2, 0, 6))
	_lobby_opt_pcount.disabled = not is_host
	_set_toggle_btn(_lobby_btn_fill_ai, bool(settings.get("fill_ai", true)), false)
	_lobby_btn_fill_ai.disabled = not is_host
	_set_toggle_btn(_lobby_btn_twists, bool(settings.get("twists_enabled", true)), false)
	_lobby_btn_twists.disabled = not is_host
	_lobby_opt_heats.select(clampi(int(settings.get("heats_count", 3)) - 1, 0, 4))
	_lobby_opt_heats.disabled = not is_host

	var target_cid: String = str(settings.get("course_id", _selected_course_id))
	for i: int in range(_lobby_opt_course.item_count):
		if str(_lobby_opt_course.get_item_metadata(i)) == target_cid:
			_lobby_opt_course.select(i)
			break
	_lobby_opt_course.disabled = not is_host
	_syncing_ui = false

	_lobby_btn_start.visible = is_host
	_lobby_btn_ready.visible = not is_host
	var local_ready: bool = false
	if nm != null and is_online:
		var lpk: String = str(nm.get("local_peer_key"))
		for e2: Dictionary in roster:
			if str(e2.get("peer_key", "")) == lpk:
				local_ready = bool(e2.get("ready", false))
				break
	_lobby_btn_ready.text = _loc("menu.unready") if local_ready else _loc("menu.ready")
	_style_chunky_btn(_lobby_btn_ready, "slate" if local_ready else "teal", 20, 16)
	_lobby_status_label.text = "" if is_host else _loc("lobby.waiting")


func _rebuild_course_option() -> void:
	if _lobby_opt_course == null:
		return
	var prev_sync: bool = _syncing_ui
	_syncing_ui = true
	_lobby_opt_course.clear()
	var wm: Node = get_node_or_null("/root/WorkshopManager")
	if wm != null and wm.has_method("get_all_courses"):
		var courses: Array = wm.call("get_all_courses") as Array
		for i: int in range(courses.size()):
			var c: Dictionary = courses[i] as Dictionary
			var title: String = str(wm.call("get_course_display_title", c))
			var cid: String = str(c.get("id", "sky_dash"))
			_lobby_opt_course.add_item(title, i)
			_lobby_opt_course.set_item_metadata(i, cid)
	_syncing_ui = prev_sync


# --- Workshop ---

func _on_courses_reloaded(_count: int) -> void:
	_rebuild_workshop_list()
	_rebuild_course_option()


func _rebuild_workshop_list() -> void:
	if _ws_list_vbox == null:
		return
	for ch: Node in _ws_list_vbox.get_children():
		_ws_list_vbox.remove_child(ch)
		ch.queue_free()

	var wm: Node = get_node_or_null("/root/WorkshopManager")
	var courses: Array = wm.call("get_all_courses") as Array if (wm != null and wm.has_method("get_all_courses")) else []
	for c_var: Variant in courses:
		if typeof(c_var) != TYPE_DICTIONARY:
			continue
		var c: Dictionary = c_var as Dictionary
		var cid: String = str(c.get("id", "sky_dash"))
		var is_sel: bool = (cid == _selected_course_id)
		var is_off: bool = bool(c.get("is_official", false))
		var is_ver: bool = bool(c.get("creator_verified", false))
		var title: String = str(wm.call("get_course_display_title", c)) if wm != null else cid
		var po: Dictionary = c.get("physics_overrides", {}) as Dictionary
		var presets: Array = c.get("preset_traps", []) as Array

		var card: PanelContainer = PanelContainer.new()
		var c_sb: StyleBoxFlat = _make_flat_box(
			COL_CLOUD_WHITE, 18,
			COL_TEAL_LIP if is_sel else COL_LIP_WHITE,
			5, 3 if is_sel else 2
		)
		if is_sel:
			c_sb.border_color = COL_TEAL
			c_sb.border_width_bottom = 6
		c_sb.content_margin_left = 18.0
		c_sb.content_margin_right = 18.0
		c_sb.content_margin_top = 14.0
		c_sb.content_margin_bottom = 16.0
		card.add_theme_stylebox_override("panel", c_sb)
		_ws_list_vbox.add_child(card)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 16)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hb)

		var info: VBoxContainer = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 6)
		hb.add_child(info)

		var t_row: HBoxContainer = HBoxContainer.new()
		t_row.add_theme_constant_override("separation", 10)
		t_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		info.add_child(t_row)

		var t_lbl: Label = Label.new()
		t_lbl.text = title
		_apply_font(t_lbl, true, 22, COL_NAVY_INK)
		t_row.add_child(t_lbl)

		if is_off or is_ver:
			var seal_hb: HBoxContainer = HBoxContainer.new()
			seal_hb.add_theme_constant_override("separation", 4)
			seal_hb.alignment = BoxContainer.ALIGNMENT_CENTER
			var seal: _VerifiedSeal = _VerifiedSeal.new()
			seal_hb.add_child(seal)
			var ver_lbl: Label = Label.new()
			ver_lbl.text = _loc("workshop.verified")
			_apply_font(ver_lbl, true, 13, COL_TEAL_LIP)
			seal_hb.add_child(ver_lbl)
			t_row.add_child(seal_hb)
		else:
			var src_key: String = "workshop.local" if str(c.get("source", "")) == "user" else "workshop.community"
			var src_panel: PanelContainer = PanelContainer.new()
			var sp_sb: StyleBoxFlat = _make_flat_box(COL_SLATE, 8, COL_LIP_WHITE, 2, 0)
			sp_sb.content_margin_left = 8.0
			sp_sb.content_margin_right = 8.0
			sp_sb.content_margin_top = 2.0
			sp_sb.content_margin_bottom = 3.0
			src_panel.add_theme_stylebox_override("panel", sp_sb)
			var src_lbl: Label = Label.new()
			src_lbl.text = _loc(src_key)
			_apply_font(src_lbl, true, 12, COL_NAVY_INK)
			src_panel.add_child(src_lbl)
			t_row.add_child(src_panel)

		var meta_lbl: Label = Label.new()
		meta_lbl.text = "%s  ·  %s" % [
			_loc("workshop.author_fmt", {"author": str(c.get("author", ""))}),
			_loc("workshop.preset_count_fmt", {"count": presets.size()}),
		]
		_apply_font(meta_lbl, false, 14, COL_MUTED_INK)
		info.add_child(meta_lbl)

		var phys_row: HBoxContainer = HBoxContainer.new()
		phys_row.add_theme_constant_override("separation", 10)
		info.add_child(phys_row)

		var phys_lbl: Label = Label.new()
		phys_lbl.text = _loc("workshop.physics_summary", {
			"g": "%.2f" % float(po.get("gravity_mult", 1.0)),
			"k": "%.2f" % float(po.get("knockback_mult", 1.0)),
			"c": "%.2f" % float(po.get("cooldown_mult", 1.0)),
		})
		_apply_font(phys_lbl, true, 14, COL_BODY_INK)
		phys_row.add_child(phys_lbl)

		var s_btn: Button = _make_chunky_btn(
			_loc("workshop.selected") if is_sel else _loc("workshop.select"),
			"slate" if is_sel else "yellow",
			Vector2(142, 46), 16, 14
		)
		s_btn.disabled = is_sel
		var cap_id: String = cid
		s_btn.pressed.connect(func() -> void:
			_selected_course_id = cap_id
			workshop_selected.emit(cap_id)
			_rebuild_workshop_list()
			_rebuild_course_option()
			show_toast(title)
		)
		hb.add_child(s_btn)


# --- Prep & Race Visual Updates ---

func _refresh_prep_visuals() -> void:
	if _prep_header_label == null:
		return
	var urgent: bool = _last_prep_time <= 4.0
	_prep_header_label.text = "%s · %.1fs" % [_loc("ui.prep.title"), _last_prep_time]
	_prep_header_label.label_settings = _make_outlined_settings(
		true, 34, COL_CORAL if urgent else COL_YELLOW, 9, 6, Vector2(0, 4)
	)
	_prep_budget_label.text = _loc("ui.prep.budget_fmt", {"left": _last_prep_left, "total": _prep_budget_total})
	var ms: Node = get_node_or_null("/root/MatchState")
	var total_h: int = int(ms.get("heats_count")) if ms != null else 3
	_prep_heat_label.text = _loc("common.heat_fmt", {"current": _last_prep_heat, "total": total_h})

	_prep_crosshair.set_valid(_last_prep_valid)
	_prep_hint_label.text = _last_prep_hint
	_prep_hint_label.visible = not _last_prep_hint.strip_edges().is_empty()
	_prep_hint_label.label_settings = _make_outlined_settings(
		true, 17, COL_TEAL if _last_prep_valid else COL_CORAL, 6, 3, Vector2(0, 2)
	)

	var page_count: int = maxi(1, int(ceil(float(_prep_traps.size()) / 3.0)))
	var page_idx: int = clampi(_prep_selected_idx / 3, 0, page_count - 1)
	var page_start: int = page_idx * 3
	if _prep_page_badge != null:
		_prep_page_badge.visible = (page_count > 1)
		_prep_page_badge.text = "%d/%d" % [page_idx + 1, page_count]

	for i: int in range(3):
		var tile: PanelContainer = _prep_slot_panels[i]
		var glow: Panel = _prep_slot_glows[i]
		var trap_idx: int = page_start + i
		if trap_idx >= _prep_traps.size():
			tile.visible = false
			glow.visible = false
			continue
		tile.visible = true
		var raw_item: Variant = _prep_traps[trap_idx]
		var tid: String = "spring_flipper"
		var surface: String = "floor"
		if typeof(raw_item) == TYPE_DICTIONARY:
			var td: Dictionary = raw_item as Dictionary
			tid = str(td.get("id", "spring_flipper"))
			surface = str(td.get("surface", "floor"))
		else:
			tid = str(raw_item)
			if ms != null and ms.has_method("get_trap_def"):
				var tdef: Dictionary = ms.call("get_trap_def", tid) as Dictionary
				surface = str(tdef.get("surface", "floor"))

		var sel: bool = (trap_idx == _prep_selected_idx)
		glow.visible = sel
		glow.position = Vector2(-5, -8 if sel else 3)
		tile.position = Vector2(0, -2 if sel else 8)
		var t_sb: StyleBoxFlat = _make_flat_box(
			COL_CLOUD_WHITE, 18,
			COL_TEAL_LIP if sel else COL_LIP_WHITE,
			7 if sel else 5,
			4 if sel else 2
		)
		if sel:
			t_sb.border_color = COL_TEAL
		t_sb.content_margin_left = 10.0
		t_sb.content_margin_right = 10.0
		t_sb.content_margin_top = 8.0
		t_sb.content_margin_bottom = 10.0
		tile.add_theme_stylebox_override("panel", t_sb)

		_prep_slot_icons[i].set_trap_id(tid)
		_prep_slot_names[i].text = _loc("trap.%s.short" % tid)
		_prep_slot_surfaces[i].text = _loc("trap.surface." + surface)
		var surf_col: Color = Color("#E0F2FE") if surface == "floor" else (Color("#FCE7F3") if surface == "wall" else Color("#FEF3C7"))
		var s_sb: StyleBoxFlat = _make_flat_box(surf_col, 6, surf_col.darkened(0.18), 1, 0)
		s_sb.content_margin_left = 8.0
		s_sb.content_margin_right = 8.0
		s_sb.content_margin_top = 1.0
		s_sb.content_margin_bottom = 1.0
		_prep_slot_surf_bgs[i].add_theme_stylebox_override("panel", s_sb)


func _refresh_race_visuals() -> void:
	if _race_timer_label == null:
		return
	var secs: int = maxi(0, int(ceil(_last_race_time)))
	_race_timer_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	var t_col: Color = COL_CORAL if secs <= 10 else COL_CLOUD_WHITE
	_race_timer_label.label_settings = _make_outlined_settings(true, 44, t_col, 10, 8, Vector2(0, 4))

	_race_rank_crown.visible = (_last_race_rank == 1)
	_race_rank_label.text = "%d/%d" % [_last_race_rank, _last_race_total_players]
	_race_rank_label.add_theme_color_override("font_color", Color("#CC9A06") if _last_race_rank == 1 else COL_NAVY_INK)
	_race_heat_label.text = _loc("common.heat_fmt", {"current": _last_race_heat, "total": _last_race_total_heats})

	var is_final: bool = (_last_race_total_heats >= 2 and _last_race_heat >= _last_race_total_heats)
	var has_twist: bool = not _last_race_twist.is_empty()
	_race_twist_wrap.visible = is_final or has_twist
	_race_final_banner_lbl.get_parent().visible = is_final
	if is_final:
		_race_final_banner_lbl.text = _loc("ui.race.heat_mult_2x")
	_race_twist_banner_lbl.get_parent().visible = has_twist
	if has_twist:
		_race_twist_banner_lbl.text = _loc("twist.banner_fmt", {
			"name": _loc("twist.%s.name" % _last_race_twist),
		})

	if _last_dive_cd > 0.05:
		_race_dive_key_lbl.text = "%.1fs" % _last_dive_cd
		_race_dive_pill.modulate.a = 0.65
	else:
		_race_dive_key_lbl.text = _loc("ui.race.dive").replace("Shift ", "")
		_race_dive_pill.modulate.a = 1.0

	if _last_shove_cd > 0.05:
		_race_shove_key_lbl.text = "%.1fs" % _last_shove_cd
		_race_shove_pill.modulate.a = 0.65
	else:
		_race_shove_key_lbl.text = _loc("ui.race.shove").replace("E ", "")
		_race_shove_pill.modulate.a = 1.0

	_race_respawn_label.visible = _last_respawning
	if _last_respawning:
		var r_sec: float = _last_respawn_left if _last_respawn_left > 0.0 else 1.5
		_race_respawn_label.text = _loc("ui.race.respawning", {"sec": "%.1f" % r_sec})


func _clear_feed() -> void:
	for item: Dictionary in _feed_items:
		var n: Control = item.get("node") as Control
		if n != null:
			if _race_feed_vbox != null and n.get_parent() == _race_feed_vbox:
				_race_feed_vbox.remove_child(n)
			n.queue_free()
	_feed_items.clear()


# --- Results & Awards ---

func _refresh_results_screen(is_cup_end: bool) -> void:
	var r_bg: Color = COL_YELLOW if is_cup_end else COL_TEAL
	var r_lip: Color = COL_YELLOW_LIP if is_cup_end else COL_TEAL_LIP
	var r_ink: Color = COL_NAVY_INK if is_cup_end else Color.WHITE
	var r_sb: StyleBoxFlat = StyleBoxFlat.new()
	r_sb.bg_color = r_bg
	r_sb.corner_radius_top_left = 22
	r_sb.corner_radius_top_right = 22
	r_sb.border_width_bottom = 5
	r_sb.border_color = r_lip
	r_sb.content_margin_left = 26.0
	r_sb.content_margin_right = 26.0
	r_sb.content_margin_top = 12.0
	r_sb.content_margin_bottom = 14.0
	_results_ribbon.add_theme_stylebox_override("panel", r_sb)
	_apply_font(_results_title_label, true, 28, r_ink)
	_apply_font(_results_sub_label, true, 16, r_ink)

	var ms: Node = get_node_or_null("/root/MatchState")
	var standings: Array = []
	var awards: Array = []
	var trap_cnt: int = 0
	var upcoming_twist: String = ""

	if _qa_results_demo or ms == null or (ms.get("players") as Array).is_empty():
		standings = [
			{"id": "p-1", "name": "小龍", "color_hex": "#FF4F87", "heat_score": 215, "score": 410, "takedowns": 5, "combo_count": 2, "self_traps": 0},
			{"id": "ai-1", "name": "小虎", "color_hex": "#18A0FB", "heat_score": 160, "score": 325, "takedowns": 4, "combo_count": 3, "self_traps": 1},
			{"id": "ai-2", "name": "兔寶", "color_hex": "#22C55E", "heat_score": 130, "score": 270, "takedowns": 2, "combo_count": 1, "self_traps": 2},
			{"id": "ai-3", "name": "牛頓", "color_hex": "#FF7A1A", "heat_score": 100, "score": 215, "takedowns": 1, "combo_count": 0, "self_traps": 3},
			{"id": "ai-4", "name": "金雞", "color_hex": "#7C3AED", "heat_score": 80, "score": 170, "takedowns": 1, "combo_count": 0, "self_traps": 1},
			{"id": "ai-5", "name": "粉豬", "color_hex": "#FACC15", "heat_score": 60, "score": 125, "takedowns": 0, "combo_count": 0, "self_traps": 2},
		]
		awards = [
			{"id": "award.champion", "title_key": "award.champion", "player_name": "小龍", "color_hex": "#FF4F87", "value": 410, "earned": true},
			{"id": "award.top_trapper", "title_key": "award.top_trapper", "player_name": "小龍", "color_hex": "#FF4F87", "value": 5, "earned": true},
			{"id": "award.combo_master", "title_key": "award.combo_master", "player_name": "小虎", "color_hex": "#18A0FB", "value": 3, "earned": true},
			{"id": "award.self_trap", "title_key": "award.self_trap", "player_name": "牛頓", "color_hex": "#FF7A1A", "value": 3, "earned": true},
		]
		trap_cnt = 7
	else:
		standings = ms.call("get_standings") as Array
		awards = ms.call("compute_cup_awards") as Array
		trap_cnt = (ms.get("persistent_traps") as Array).size()
		upcoming_twist = str(ms.get("upcoming_twist_id"))

	_results_title_label.text = _loc("ui.cup_end.title") if is_cup_end else _loc("ui.heat_results.title")
	_results_sub_label.text = _loc("ui.heat_results.persistent_traps_fmt", {"count": trap_cnt})

	for ch: Node in _results_standings_vbox.get_children():
		_results_standings_vbox.remove_child(ch)
		ch.queue_free()
	var max_score: int = 1
	for st_v: Variant in standings:
		var s: int = int((st_v as Dictionary).get("score", 0))
		if s > max_score:
			max_score = s

	var shown: int = mini(6, standings.size())
	for idx: int in range(shown):
		var p: Dictionary = standings[idx] as Dictionary
		var col: Color = Color.from_string(str(p.get("color_hex", "#12B8D6")), COL_TEAL)
		var score_val: int = int(p.get("score", 0))
		var row_card: PanelContainer = PanelContainer.new()
		var rc_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_SUB, 12, COL_BORDER_SOFT, 3, 2)
		rc_sb.content_margin_left = 14.0
		rc_sb.content_margin_right = 14.0
		rc_sb.content_margin_top = 4.0
		rc_sb.content_margin_bottom = 5.0
		row_card.add_theme_stylebox_override("panel", rc_sb)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		row_card.add_child(hb)

		var rk_wrap: HBoxContainer = HBoxContainer.new()
		rk_wrap.custom_minimum_size = Vector2(56, 22)
		rk_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
		rk_wrap.add_theme_constant_override("separation", 4)
		if idx == 0:
			var mc: _MiniCrown = _MiniCrown.new()
			rk_wrap.add_child(mc)
		var rk_lbl: Label = Label.new()
		rk_lbl.text = str(idx + 1)
		_apply_font(rk_lbl, true, 17, COL_NAVY_INK)
		rk_wrap.add_child(rk_lbl)
		hb.add_child(rk_wrap)

		var dot: Panel = Panel.new()
		dot.custom_minimum_size = Vector2(18, 18)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", _make_flat_box(col, 9, COL_NAVY_INK, 2, 2))
		hb.add_child(dot)

		var nm: Label = Label.new()
		nm.text = str(p.get("name", ""))
		nm.custom_minimum_size = Vector2(124, 0)
		nm.clip_text = true
		_apply_font(nm, true, 17, COL_NAVY_INK)
		hb.add_child(nm)

		var bar: ProgressBar = ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = 0.0
		bar.max_value = float(max_score)
		bar.value = float(score_val)
		bar.custom_minimum_size = Vector2(0, 20)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var b_bg: StyleBoxFlat = _make_flat_box(COL_SLATE, 10, COL_SLATE, 0, 0)
		var b_fg: StyleBoxFlat = _make_flat_box(col, 10, col.darkened(0.22), 3, 0)
		bar.add_theme_stylebox_override("background", b_bg)
		bar.add_theme_stylebox_override("fill", b_fg)
		hb.add_child(bar)

		var pts_lbl: Label = Label.new()
		pts_lbl.text = "%d %s" % [score_val, _loc("common.points_unit")]
		pts_lbl.custom_minimum_size = Vector2(96, 0)
		pts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_apply_font(pts_lbl, true, 17, COL_NAVY_INK)
		hb.add_child(pts_lbl)

		var ko_lbl: Label = Label.new()
		ko_lbl.text = "%s %d" % [_loc("ui.heat_results.col_ko"), int(p.get("takedowns", 0))]
		ko_lbl.custom_minimum_size = Vector2(74, 0)
		ko_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_apply_font(ko_lbl, false, 14, COL_MUTED_INK)
		hb.add_child(ko_lbl)

		_results_standings_vbox.add_child(row_card)

	# 4 Award Cards
	for ch2: Node in _results_awards_hbox.get_children():
		_results_awards_hbox.remove_child(ch2)
		ch2.queue_free()
	var picked_awards: Array[Dictionary] = []
	for aid: String in AWARD_ORDER:
		for av: Variant in awards:
			if typeof(av) == TYPE_DICTIONARY and str((av as Dictionary).get("id", "")) == aid:
				picked_awards.append(av as Dictionary)
				break
	if picked_awards.is_empty():
		for i2: int in range(mini(4, awards.size())):
			picked_awards.append(awards[i2] as Dictionary)

	for aw: Dictionary in picked_awards:
		var aw_id: String = str(aw.get("id", "award.champion"))
		var aw_col: Color = COL_YELLOW if aw_id == "award.champion" else (
			COL_CORAL if aw_id == "award.top_trapper" else (
				COL_TEAL if aw_id == "award.combo_master" else Color("#FF7A1A")
			)
		)
		var acard: PanelContainer = PanelContainer.new()
		acard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var a_sb: StyleBoxFlat = _make_flat_box(COL_CLOUD_WHITE, 18, aw_col.darkened(0.24), 6, 2)
		a_sb.border_color = aw_col
		a_sb.content_margin_left = 10.0
		a_sb.content_margin_right = 10.0
		a_sb.content_margin_top = 12.0
		a_sb.content_margin_bottom = 12.0
		acard.add_theme_stylebox_override("panel", a_sb)

		var avb: VBoxContainer = VBoxContainer.new()
		avb.alignment = BoxContainer.ALIGNMENT_CENTER
		avb.add_theme_constant_override("separation", 6)
		acard.add_child(avb)

		var ico_cc: CenterContainer = CenterContainer.new()
		var ai: _AwardIcon = _AwardIcon.new()
		ai.set_award_id(aw_id)
		ico_cc.add_child(ai)
		avb.add_child(ico_cc)

		var ttl: Label = Label.new()
		ttl.text = _loc(str(aw.get("title_key", aw_id)))
		ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_font(ttl, true, 16, COL_NAVY_INK)
		avb.add_child(ttl)

		var winner: Label = Label.new()
		winner.text = str(aw.get("player_name", "-"))
		winner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_font(winner, true, 19, Color.from_string(str(aw.get("color_hex", "#182B49")), COL_NAVY_INK))
		avb.add_child(winner)

		var stat_lbl: Label = Label.new()
		var unit: String = _loc("common.points_unit") if aw_id == "award.champion" else "x"
		stat_lbl.text = "%d %s" % [int(aw.get("value", 0)), unit]
		stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_apply_font(stat_lbl, false, 14, COL_MUTED_INK)
		avb.add_child(stat_lbl)

		_results_awards_hbox.add_child(acard)

	_results_awards_hbox.visible = not picked_awards.is_empty()
	_results_next_twist_label.visible = (not is_cup_end and not upcoming_twist.is_empty())
	if _results_next_twist_label.visible:
		_results_next_twist_label.text = _loc("ui.heat_results.next_twist", {
			"twist": _loc("twist.%s.name" % upcoming_twist),
		})

	_results_btn_title.text = _loc("menu.return_title")
	_results_btn_primary.text = _loc("menu.play_again") if is_cup_end else _loc("menu.next_heat")


# --- Live Localization Refresh ---

func _on_locale_changed(_locale: String) -> void:
	_refresh_localization()
	_sync_settings_to_ui()
	_rebuild_course_option()
	_rebuild_workshop_list()
	if _modal_lobby != null and _modal_lobby.visible:
		_refresh_lobby_view()
	if _phase_prep != null and _phase_prep.visible:
		_refresh_prep_visuals()
	if _phase_race != null and _phase_race.visible:
		_refresh_race_visuals()
	if _phase_results != null and _phase_results.visible:
		_refresh_results_screen(_phase == "cup_end")


func _refresh_localization() -> void:
	for rec: Dictionary in _loc_label_refs:
		var lbl: Label = rec.get("label") as Label
		if lbl != null:
			lbl.text = _loc(str(rec.get("key", "")))

	# Title
	_logo_sub_label.text = _loc("game.title_sub")
	_title_pcount_label.text = _loc("lobby.player_count")
	_title_btn_play.text = _loc("menu.play_solo")
	_title_btn_mp.text = _loc("menu.multiplayer")
	_title_btn_ws.text = _loc("menu.workshop")
	_title_btn_settings.text = _loc("menu.settings")
	_title_btn_quit.text = _loc("menu.quit")

	# Settings
	_settings_title_label.text = _loc("settings.title")
	_settings_tab_btns[0].text = _loc("settings.tab.display")
	_settings_tab_btns[1].text = _loc("settings.tab.audio")
	_settings_tab_btns[2].text = _loc("settings.tab.controls")
	_settings_close_btn.text = _loc("menu.close")
	if not _reset_confirm_armed:
		_settings_reset_btn.text = _loc("menu.reset")

	var prev_sync: bool = _syncing_ui
	_syncing_ui = true
	var wm_sel: int = maxi(0, _opt_window_mode.selected)
	_opt_window_mode.clear()
	for i: int in range(3):
		_opt_window_mode.add_item(_loc("settings.window_mode.%d" % i), i)
	_opt_window_mode.select(clampi(wm_sel, 0, 2))

	var shd_sel: int = maxi(0, _opt_shadow.selected)
	_opt_shadow.clear()
	for i: int in range(3):
		_opt_shadow.add_item(_loc("settings.shadow.%d" % i), i)
	_opt_shadow.select(clampi(shd_sel, 0, 2))

	if _btn_test_sfx != null:
		_btn_test_sfx.text = _loc("settings.test_sfx_btn")

	var lang_sel: int = maxi(0, _opt_language.selected)
	_opt_language.clear()
	_opt_language.add_item(_loc("settings.lang.zh_TW"), 0)
	_opt_language.add_item(_loc("settings.lang.en"), 1)
	_opt_language.select(clampi(lang_sel, 0, 1))
	_edit_nickname.placeholder_text = _loc("settings.nickname_hint")

	var mp_cap_sel: int = maxi(0, _mp_host_cap_opt.selected)
	_mp_host_cap_opt.clear()
	var lb_cap_sel: int = maxi(0, _lobby_opt_pcount.selected)
	_lobby_opt_pcount.clear()
	for n: int in range(2, 9):
		var lbl_p: String = _loc("common.players_fmt", {"count": n})
		_mp_host_cap_opt.add_item(lbl_p, n)
		_lobby_opt_pcount.add_item(lbl_p, n)
	_mp_host_cap_opt.select(clampi(mp_cap_sel, 0, 6))
	_lobby_opt_pcount.select(clampi(lb_cap_sel, 0, 6))
	_syncing_ui = prev_sync

	# Multiplayer
	_mp_title_label.text = _loc("lobby.title")
	_mp_host_heading.text = _loc("lobby.host_section")
	_mp_join_heading.text = _loc("lobby.join_section")
	_mp_btn_host_lan.text = _loc("lobby.host_lan")
	_mp_btn_host_steam.text = _loc("lobby.host_steam")
	_mp_btn_refresh.text = _loc("lobby.refresh")
	_mp_btn_direct_join.text = _loc("lobby.connect")

	# Lobby
	_lobby_copy_btn.text = _loc("lobby.copy_addr")
	_lobby_cosmetic_heading.text = _loc("cosmetic.title")
	_lobby_head_label.text = _loc("cosmetic.slot.head")
	_lobby_back_label.text = _loc("cosmetic.slot.back")
	_lobby_color_label.text = _loc("cosmetic.slot.color")
	for hid: String in ZODIAC_HEADS:
		if _lobby_head_btns.has(hid):
			(_lobby_head_btns[hid] as Button).text = _loc("cosmetic.head." + hid)
	for bid: String in BACK_ITEMS:
		if _lobby_back_btns.has(bid):
			(_lobby_back_btns[bid] as Button).text = _loc("cosmetic.back." + bid)
	_lobby_btn_start.text = _loc("menu.start")
	_lobby_btn_ready.text = _loc("menu.ready")
	_lobby_btn_leave.text = _loc("menu.leave")

	# Workshop
	_ws_title_label.text = _loc("workshop.title")
	_ws_btn_reload.text = _loc("workshop.reload")
	_ws_btn_export.text = _loc("workshop.export_template")
	_ws_btn_steam.text = _loc("workshop.open_steam")
	_ws_btn_close.text = _loc("menu.close")

	# Prep keycaps
	_prep_key_rotate_lbl.text = _loc("ui.prep.rotate").replace("R ", "")
	var plc_full: String = _loc("ui.prep.place")
	if plc_full.begins_with("左鍵"):
		_prep_key_place_cap.text = "左鍵"
		_prep_key_place_lbl.text = plc_full.trim_prefix("左鍵").strip_edges()
	elif plc_full.begins_with("Click "):
		_prep_key_place_cap.text = "LMB"
		_prep_key_place_lbl.text = plc_full.trim_prefix("Click ").strip_edges()
	else:
		_prep_key_place_cap.text = "LMB"
		_prep_key_place_lbl.text = plc_full
	_prep_key_cycle_lbl.text = _loc("ui.prep.cycle").replace("Q ", "")
	if _prep_key_teleport_lbl != null:
		_prep_key_teleport_lbl.text = _loc("ui.prep.teleport").replace("1-3 ", "")

	# Race onboarding keycaps
	if _race_move_key_lbl != null:
		_race_move_key_lbl.text = _loc("ui.race.move").replace("WASD ", "")
	if _race_jump_key_lbl != null:
		_race_jump_key_lbl.text = _loc("ui.race.jump").replace("空白 ", "").replace("Space ", "")

	# Pause
	_pause_title_label.text = _loc("pause.title")
	_pause_btn_resume.text = _loc("pause.resume")
	_pause_btn_settings.text = _loc("pause.settings")
	_pause_btn_restart.text = _loc("pause.restart")
	_pause_btn_title.text = _loc("pause.return_title")

	# Results
	_results_btn_title.text = _loc("menu.return_title")
	_results_btn_primary.text = _loc("menu.play_again") if _phase == "cup_end" else _loc("menu.next_heat")
