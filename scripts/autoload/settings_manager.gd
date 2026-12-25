extends Node
## Persistent user preferences for display, audio, controls, locale, and modular cosmetics.
## Autoload script (no class_name).

const SETTINGS_PATH: String = "user://trap_toy_settings.cfg"
const SECTION_DISPLAY: String = "display"
const SECTION_AUDIO: String = "audio"
const SECTION_CONTROLS: String = "controls"
const SECTION_COSMETIC: String = "cosmetic"

const RESOLUTIONS: Array[String] = ["1280x720", "1280x800", "1600x900", "1920x1080"]
const SUPPORTED_LOCALES: Array[String] = ["zh_TW", "en"]
const VALID_HEADS: Array[String] = ["dragon", "tiger", "rabbit", "ox", "rooster", "pig"]
const VALID_BACKS: Array[String] = [
	"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
	"rooster_wings", "pig_tail", "windup_key",
]

signal settings_changed(settings: Dictionary)

# Display
var window_mode: int = 0
var resolution: String = "1280x720"
var vsync: bool = true
var shadow_quality: int = 1

# Audio
var master_volume: float = 0.85
var sfx_volume: float = 0.90
var voice_volume: float = 0.90
var muted: bool = false
var mic_mode: int = 0

# Controls & Profile
var mouse_sensitivity: float = 1.0
var invert_y: bool = false
var screen_shake: bool = true
var locale: String = "zh_TW"
var nickname: String = ""

# Modular Scheme C Cosmetic Loadout
var cosmetic_head: String = "dragon"
var cosmetic_back: String = "windup_key"
var cosmetic_color_idx: int = 0


func _ready() -> void:
	load_settings()
	_sync_locale()
	apply_engine_settings()


func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return

	window_mode = clampi(int(cfg.get_value(SECTION_DISPLAY, "window_mode", 0)), 0, 2)
	var res: String = str(cfg.get_value(SECTION_DISPLAY, "resolution", "1280x720")).strip_edges()
	resolution = res if RESOLUTIONS.has(res) else "1280x720"
	vsync = bool(cfg.get_value(SECTION_DISPLAY, "vsync", true))
	shadow_quality = clampi(int(cfg.get_value(SECTION_DISPLAY, "shadow_quality", 1)), 0, 2)

	master_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "master_volume", 0.85)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "sfx_volume", 0.90)), 0.0, 1.0)
	voice_volume = clampf(float(cfg.get_value(SECTION_AUDIO, "voice_volume", 0.90)), 0.0, 1.0)
	muted = bool(cfg.get_value(SECTION_AUDIO, "muted", false))
	mic_mode = clampi(int(cfg.get_value(SECTION_AUDIO, "mic_mode", 0)), 0, 2)

	mouse_sensitivity = clampf(float(cfg.get_value(SECTION_CONTROLS, "mouse_sensitivity", 1.0)), 0.5, 2.5)
	invert_y = bool(cfg.get_value(SECTION_CONTROLS, "invert_y", false))
	screen_shake = bool(cfg.get_value(SECTION_CONTROLS, "screen_shake", true))
	var loaded_locale: String = str(cfg.get_value(SECTION_CONTROLS, "locale", "zh_TW")).strip_edges()
	locale = loaded_locale if SUPPORTED_LOCALES.has(loaded_locale) else "zh_TW"
	nickname = str(cfg.get_value(SECTION_CONTROLS, "nickname", "")).strip_edges().substr(0, 18)

	var head_val: String = str(cfg.get_value(SECTION_COSMETIC, "cosmetic_head", "dragon")).strip_edges()
	cosmetic_head = head_val if VALID_HEADS.has(head_val) else "dragon"
	var back_val: String = str(cfg.get_value(SECTION_COSMETIC, "cosmetic_back", "windup_key")).strip_edges()
	cosmetic_back = back_val if VALID_BACKS.has(back_val) else "windup_key"
	cosmetic_color_idx = clampi(int(cfg.get_value(SECTION_COSMETIC, "cosmetic_color_idx", 0)), 0, 7)

	_sync_locale()


func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SECTION_DISPLAY, "window_mode", window_mode)
	cfg.set_value(SECTION_DISPLAY, "resolution", resolution)
	cfg.set_value(SECTION_DISPLAY, "vsync", vsync)
	cfg.set_value(SECTION_DISPLAY, "shadow_quality", shadow_quality)

	cfg.set_value(SECTION_AUDIO, "master_volume", master_volume)
	cfg.set_value(SECTION_AUDIO, "sfx_volume", sfx_volume)
	cfg.set_value(SECTION_AUDIO, "voice_volume", voice_volume)
	cfg.set_value(SECTION_AUDIO, "muted", muted)
	cfg.set_value(SECTION_AUDIO, "mic_mode", mic_mode)

	cfg.set_value(SECTION_CONTROLS, "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value(SECTION_CONTROLS, "invert_y", invert_y)
	cfg.set_value(SECTION_CONTROLS, "screen_shake", screen_shake)
	cfg.set_value(SECTION_CONTROLS, "locale", locale)
	cfg.set_value(SECTION_CONTROLS, "nickname", nickname)

	cfg.set_value(SECTION_COSMETIC, "cosmetic_head", cosmetic_head)
	cfg.set_value(SECTION_COSMETIC, "cosmetic_back", cosmetic_back)
	cfg.set_value(SECTION_COSMETIC, "cosmetic_color_idx", cosmetic_color_idx)
	cfg.save(SETTINGS_PATH)


func get_all() -> Dictionary:
	return {
		"window_mode": window_mode,
		"resolution": resolution,
		"vsync": vsync,
		"shadow_quality": shadow_quality,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"voice_volume": voice_volume,
		"muted": muted,
		"mic_mode": mic_mode,
		"mouse_sensitivity": mouse_sensitivity,
		"invert_y": invert_y,
		"screen_shake": screen_shake,
		"locale": locale,
		"nickname": nickname,
		"cosmetic_head": cosmetic_head,
		"cosmetic_back": cosmetic_back,
		"cosmetic_color_idx": cosmetic_color_idx,
	}


func get_cosmetic_loadout() -> Dictionary:
	return {
		"head": cosmetic_head,
		"back": cosmetic_back,
		"color_idx": cosmetic_color_idx,
	}


func apply_partial(partial: Dictionary, persist: bool = true) -> void:
	if partial.has("window_mode"):
		window_mode = clampi(int(partial.get("window_mode", window_mode)), 0, 2)
	if partial.has("resolution"):
		var res: String = str(partial.get("resolution", resolution)).strip_edges()
		if RESOLUTIONS.has(res):
			resolution = res
	if partial.has("vsync"):
		vsync = bool(partial.get("vsync", vsync))
	if partial.has("shadow_quality"):
		shadow_quality = clampi(int(partial.get("shadow_quality", shadow_quality)), 0, 2)

	if partial.has("master_volume"):
		master_volume = clampf(float(partial.get("master_volume", master_volume)), 0.0, 1.0)
	if partial.has("sfx_volume"):
		sfx_volume = clampf(float(partial.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	if partial.has("voice_volume"):
		voice_volume = clampf(float(partial.get("voice_volume", voice_volume)), 0.0, 1.0)
	if partial.has("muted"):
		muted = bool(partial.get("muted", muted))
	if partial.has("mic_mode"):
		mic_mode = clampi(int(partial.get("mic_mode", mic_mode)), 0, 2)

	if partial.has("mouse_sensitivity"):
		mouse_sensitivity = clampf(float(partial.get("mouse_sensitivity", mouse_sensitivity)), 0.5, 2.5)
	if partial.has("invert_y"):
		invert_y = bool(partial.get("invert_y", invert_y))
	if partial.has("screen_shake"):
		screen_shake = bool(partial.get("screen_shake", screen_shake))
	if partial.has("locale"):
		var loc_val: String = str(partial.get("locale", locale)).strip_edges()
		if SUPPORTED_LOCALES.has(loc_val):
			locale = loc_val
	if partial.has("nickname"):
		nickname = str(partial.get("nickname", nickname)).strip_edges().substr(0, 18)

	if partial.has("cosmetic_head"):
		var head_val: String = str(partial.get("cosmetic_head", cosmetic_head)).strip_edges()
		if VALID_HEADS.has(head_val):
			cosmetic_head = head_val
	if partial.has("cosmetic_back"):
		var back_val: String = str(partial.get("cosmetic_back", cosmetic_back)).strip_edges()
		if VALID_BACKS.has(back_val):
			cosmetic_back = back_val
	if partial.has("cosmetic_color_idx"):
		cosmetic_color_idx = clampi(int(partial.get("cosmetic_color_idx", cosmetic_color_idx)), 0, 7)

	_sync_locale()
	if persist:
		save_settings()
	apply_engine_settings()
	settings_changed.emit(get_all())


func reset_defaults(persist: bool = true) -> void:
	apply_partial({
		"window_mode": 0,
		"resolution": "1280x720",
		"vsync": true,
		"shadow_quality": 1,
		"master_volume": 0.85,
		"sfx_volume": 0.90,
		"voice_volume": 0.90,
		"muted": false,
		"mic_mode": 0,
		"mouse_sensitivity": 1.0,
		"invert_y": false,
		"screen_shake": true,
		"locale": "zh_TW",
		"nickname": "",
		"cosmetic_head": "dragon",
		"cosmetic_back": "windup_key",
		"cosmetic_color_idx": 0,
	}, persist)


func _sync_locale() -> void:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("set_locale"):
		loc_node.call("set_locale", locale)


func apply_engine_settings() -> void:
	if AudioServer.get_bus_count() > 0:
		var db: float = -80.0 if (muted or master_volume <= 0.001) else linear_to_db(master_volume)
		AudioServer.set_bus_volume_db(0, db)
		AudioServer.set_bus_mute(0, muted)

	var is_script_mode: bool = false
	for arg: String in OS.get_cmdline_args():
		if arg == "--script" or arg == "-s":
			is_script_mode = true
			break
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless") or is_script_mode:
		return

	match window_mode:
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var parts: PackedStringArray = resolution.split("x")
			if parts.size() == 2:
				var w: int = clampi(parts[0].to_int(), 960, 3840)
				var h: int = clampi(parts[1].to_int(), 540, 2160)
				DisplayServer.window_set_size(Vector2i(w, h))

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)


func get_effective_nickname() -> String:
	var clean: String = nickname.strip_edges()
	if not clean.is_empty():
		return clean
	var sm: Node = get_node_or_null("/root/SteamManager")
	if sm != null and sm.has_method("is_steam_active") and bool(sm.call("is_steam_active")):
		var sname: String = str(sm.call("get_persona_name")).strip_edges()
		if not sname.is_empty():
			return sname
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("t"):
		return str(loc_node.call("t", "common.default_nick"))
	return "玩具跑者"
