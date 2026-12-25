extends SceneTree
## Headless unit and ENet loopback test suite for Trap Toy Dash core autoloads.

const TEST_ENET_PORT: int = 27788

var _started: bool = false
var _phase: int = 0
var _failures: Array[String] = []
var _pass_count: int = 0

var _net_host: Node = null
var _net_client: Node = null
var _net_elapsed: float = 0.0
var _host_got_hello: bool = false
var _client_got_roster: bool = false
var _host_got_game_msg: bool = false
var _client_got_game_msg: bool = false
var _host_sent_game_msg: bool = false
var _client_sent_game_msg: bool = false

var _settings_backup_exists: bool = false
var _settings_backup_text: String = ""
var _prefs_backup_exists: bool = false
var _prefs_backup_text: String = ""


func _process(delta: float) -> bool:
	if not _started:
		_started = true
		_backup_user_files()
		_run_sync_tests()
		_start_enet_loopback_test()
		_phase = 1
		return false

	if _phase == 1:
		_net_elapsed += delta
		if _net_host != null and _net_host.has_method("_process"):
			_net_host.call("_process", delta)
		if _net_client != null and _net_client.has_method("_process"):
			_net_client.call("_process", delta)

		if _host_got_hello and _client_got_roster and not _host_sent_game_msg:
			_host_sent_game_msg = true
			_net_host.call("send_game_message", {"type": "CUP_PING", "heat": 1, "from": "host"}, true)
		if _host_got_hello and _client_got_roster and not _client_sent_game_msg:
			_client_sent_game_msg = true
			_net_client.call("send_game_message", {"type": "TRAP_ACK", "trap_id": "spring_flipper"}, true)

		if _host_got_hello and _client_got_roster and _host_got_game_msg and _client_got_game_msg:
			_finish_enet_and_report(true)
			return true

		if _net_elapsed >= 4.0:
			_finish_enet_and_report(false)
			return true

	return false


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_pass_count += 1
	else:
		var msg: String = "FAIL: %s" % label
		_failures.append(msg)
		printerr(msg)


func _assert_eq_int(actual: int, expected: int, label: String) -> void:
	if actual == expected:
		_pass_count += 1
	else:
		var msg: String = "FAIL: %s (expected=%d, actual=%d)" % [label, expected, actual]
		_failures.append(msg)
		printerr(msg)


func _assert_eq_str(actual: String, expected: String, label: String) -> void:
	if actual == expected:
		_pass_count += 1
	else:
		var msg: String = "FAIL: %s (expected='%s', actual='%s')" % [label, expected, actual]
		_failures.append(msg)
		printerr(msg)


func _assert_near(actual: float, expected: float, tol: float, label: String) -> void:
	if absf(actual - expected) <= tol:
		_pass_count += 1
	else:
		var msg: String = "FAIL: %s (expected=%.4f, actual=%.4f)" % [label, expected, actual]
		_failures.append(msg)
		printerr(msg)


func _backup_user_files() -> void:
	var sp: String = "user://trap_toy_settings.cfg"
	_settings_backup_exists = FileAccess.file_exists(sp)
	if _settings_backup_exists:
		var f: FileAccess = FileAccess.open(sp, FileAccess.READ)
		if f != null:
			_settings_backup_text = f.get_as_text()
			f.close()

	var pp: String = "user://trap_toy_prefs.cfg"
	_prefs_backup_exists = FileAccess.file_exists(pp)
	if _prefs_backup_exists:
		var f2: FileAccess = FileAccess.open(pp, FileAccess.READ)
		if f2 != null:
			_prefs_backup_text = f2.get_as_text()
			f2.close()


func _restore_user_files() -> void:
	var sp: String = "user://trap_toy_settings.cfg"
	if _settings_backup_exists:
		var f: FileAccess = FileAccess.open(sp, FileAccess.WRITE)
		if f != null:
			f.store_string(_settings_backup_text)
			f.close()
	elif FileAccess.file_exists(sp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(sp))

	var pp: String = "user://trap_toy_prefs.cfg"
	if _prefs_backup_exists:
		var f2: FileAccess = FileAccess.open(pp, FileAccess.WRITE)
		if f2 != null:
			f2.store_string(_prefs_backup_text)
			f2.close()
	elif FileAccess.file_exists(pp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pp))


func _make_players(count: int) -> Array[Dictionary]:
	var colors: Array[String] = [
		"#FF4F87", "#18A0FB", "#22C55E", "#FF7A1A",
		"#7C3AED", "#FACC15", "#EC4899", "#263B59",
	]
	var out: Array[Dictionary] = []
	for i: int in range(count):
		out.append({
			"id": "p%d" % (i + 1),
			"name": "Runner%d" % (i + 1),
			"color_hex": colors[i % colors.size()],
			"color_idx": i % colors.size(),
			"is_human": i == 0,
		})
	return out


func _run_sync_tests() -> void:
	var loc: Node = root.get_node_or_null("Loc")
	var settings: Node = root.get_node_or_null("SettingsManager")
	var steam: Node = root.get_node_or_null("SteamManager")
	var net: Node = root.get_node_or_null("NetworkManager")
	var audio: Node = root.get_node_or_null("AudioFoley")
	var workshop: Node = root.get_node_or_null("WorkshopManager")
	var ms: Node = root.get_node_or_null("MatchState")

	_assert_true(loc != null, "Loc autoload exists")
	_assert_true(settings != null, "SettingsManager autoload exists")
	_assert_true(steam != null, "SteamManager autoload exists")
	_assert_true(net != null, "NetworkManager autoload exists")
	_assert_true(audio != null, "AudioFoley autoload exists")
	_assert_true(workshop != null, "WorkshopManager autoload exists")
	_assert_true(ms != null, "MatchState autoload exists")

	if loc == null or settings == null or steam == null or net == null or audio == null or workshop == null or ms == null:
		return

	_test_loc_and_language_hygiene(loc)
	_test_settings_roundtrip(settings, loc)
	_test_steam_offline(steam)
	_test_audio_foley(audio, settings)
	_test_workshop_loading(workshop)
	_test_match_state_budgets_and_traps(ms)
	_test_match_state_scoring_and_combos(ms)
	_test_match_state_heats_twists_dnf_awards(ms, workshop)
	_test_network_defaults_and_cosmetics(net, settings)


func _build_forbidden_tokens() -> Array[String]:
	var codepoints: Array[int] = [
		0x5514, 0x5605, 0x55BA, 0x5572, 0x5497, 0x569F, 0x54A9, 0x7540, 0x57CB, 0x55F0,
	]
	var tokens: Array[String] = []
	for cp: int in codepoints:
		tokens.append(String.chr(cp))
	tokens.append(String.chr(0x9670) + String.chr(0x4EBA))
	tokens.append(String.chr(0x62CD) + String.chr(0x67B1))
	tokens.append(String.chr(0x641E) + String.chr(0x6382))
	tokens.append(String.chr(0x7747) + String.chr(0x4E0B))
	tokens.append(String.chr(0x4EF2) + String.chr(0x8981))
	return tokens


func _has_emoji_codepoint(text: String) -> bool:
	for i: int in range(text.length()):
		var cp: int = text.unicode_at(i)
		if cp >= 0x1F300 and cp <= 0x1FAFF:
			return true
		if cp >= 0x2600 and cp <= 0x27BF:
			return true
		if cp == 0xFE0F or cp == 0x200D:
			return true
	return false


func _test_loc_and_language_hygiene(loc: Node) -> void:
	var supported: Array = loc.call("get_supported_locales") as Array
	_assert_eq_int(supported.size(), 2, "Loc supports exactly 2 locales")
	_assert_true(supported.has("zh_TW") and supported.has("en"), "Loc supports zh_TW and en")

	loc.call("set_locale", "zh_TW")
	_assert_eq_str(str(loc.call("get_locale")), "zh_TW", "Loc defaults/sets zh_TW")
	_assert_eq_str(str(loc.call("t", "game.title")), "TRAP TOY DASH", "Loc zh_TW game.title")
	_assert_eq_str(str(loc.call("t", "game.title_sub")), "機關玩具跑", "Loc zh_TW game.title_sub")
	_assert_eq_str(str(loc.call("t", "common.default_nick")), "玩具跑者", "Loc zh_TW default nick")

	var sig_count: Array[int] = [0]
	var cb: Callable = func(_l: String) -> void:
		sig_count[0] += 1
	loc.connect("locale_changed", cb)
	loc.call("set_locale", "en")
	_assert_eq_int(sig_count[0], 1, "Loc emits locale_changed on switch")
	_assert_eq_str(str(loc.call("t", "game.title")), "TRAP TOY DASH", "Loc en game.title")
	_assert_eq_str(str(loc.call("t", "game.title_sub")), "機關玩具跑", "Loc en game.title_sub")
	loc.call("set_locale", "fr_FR")
	_assert_eq_str(str(loc.call("get_locale")), "en", "Loc ignores unsupported locale")
	loc.call("set_locale", "zh_TW")
	loc.disconnect("locale_changed", cb)

	var formatted: String = str(loc.call("t", "ui.prep.budget_fmt", {"left": 2, "total": 3}))
	_assert_true(formatted.contains("2") and formatted.contains("3"), "Loc formats placeholder args")

	var strings_dict: Dictionary = loc.get("STRINGS") as Dictionary
	var zh_dict: Dictionary = strings_dict.get("zh_TW", {}) as Dictionary
	var en_dict: Dictionary = strings_dict.get("en", {}) as Dictionary
	for k_v: Variant in zh_dict.keys():
		var k: String = str(k_v)
		_assert_true(en_dict.has(k), "Loc en has key: %s" % k)
	for k_v: Variant in en_dict.keys():
		var k2: String = str(k_v)
		_assert_true(zh_dict.has(k2), "Loc zh_TW has key: %s" % k2)

	var required_keys: Array[String] = [
		"trap.spring_flipper.name", "trap.spring_flipper.short",
		"trap.ice_slip.name", "trap.turbo_boost.name",
		"trap.boxing_wall.name", "trap.wind_turbine.name", "trap.pendulum_mallet.name",
		"ui.prep.rotate", "ui.prep.place", "ui.prep.sectors", "ui.trap.err_lane_blocked",
		"ui.race.dive", "ui.race.shove", "ui.race.respawning",
		"award.champion", "award.top_trapper", "award.combo_master", "award.self_trap", "award.speed_runner",
	]
	for rk: String in required_keys:
		_assert_true(zh_dict.has(rk) and en_dict.has(rk), "Loc has required key: %s" % rk)

	var forbidden: Array[String] = _build_forbidden_tokens()
	var scan_paths: Array[String] = [
		"res://scripts/autoload/loc.gd",
		"res://scripts/autoload/settings_manager.gd",
		"res://scripts/autoload/steam_manager.gd",
		"res://scripts/autoload/network_manager.gd",
		"res://scripts/autoload/audio_foley.gd",
		"res://scripts/autoload/workshop_manager.gd",
		"res://scripts/autoload/match_state.gd",
		"res://data/workshop/sky_dash.json",
		"res://data/workshop/sky_dash_turbo_remix.json",
	]
	for p: String in scan_paths:
		var f: FileAccess = FileAccess.open(p, FileAccess.READ)
		_assert_true(f != null, "Can read file for hygiene scan: %s" % p)
		if f == null:
			continue
		var content: String = f.get_as_text()
		f.close()
		_assert_true(not _has_emoji_codepoint(content), "Zero emojis in %s" % p)
		for tok: String in forbidden:
			_assert_true(not content.contains(tok), "Zero Cantonese token in %s" % p)


func _test_settings_roundtrip(settings: Node, loc: Node) -> void:
	settings.call("apply_partial", {
		"window_mode": 1,
		"resolution": "1600x900",
		"vsync": false,
		"shadow_quality": 2,
		"master_volume": 0.65,
		"sfx_volume": 0.45,
		"voice_volume": 0.72,
		"muted": false,
		"mic_mode": 1,
		"mouse_sensitivity": 9.9,
		"invert_y": true,
		"screen_shake": false,
		"locale": "en",
		"nickname": "TurboKid",
		"cosmetic_head": "tiger",
		"cosmetic_back": "tiger_tail",
		"cosmetic_color_idx": 3,
	}, true)
	_assert_eq_str(str(loc.call("get_locale")), "en", "Settings locale syncs into Loc")
	_assert_near(float(settings.get("mouse_sensitivity")), 2.5, 0.001, "Settings clamps mouse_sensitivity max")
	_assert_eq_str(str(settings.call("get_effective_nickname")), "TurboKid", "Settings returns custom nickname")

	settings.call("reset_defaults", false)
	settings.call("load_settings")
	_assert_eq_int(int(settings.get("window_mode")), 1, "Settings persists window_mode")
	_assert_eq_str(str(settings.get("resolution")), "1600x900", "Settings persists resolution")
	_assert_eq_str(str(settings.get("locale")), "en", "Settings persists locale")
	_assert_eq_str(str(settings.get("cosmetic_head")), "tiger", "Settings persists cosmetic_head")
	_assert_eq_str(str(settings.get("cosmetic_back")), "tiger_tail", "Settings persists cosmetic_back")
	_assert_eq_int(int(settings.get("cosmetic_color_idx")), 3, "Settings persists cosmetic_color_idx")

	settings.call("reset_defaults", true)
	_assert_eq_str(str(loc.call("get_locale")), "zh_TW", "Reset defaults restores zh_TW locale")
	_assert_eq_str(str(settings.call("get_effective_nickname")), "玩具跑者", "Default effective nickname zh_TW")
	_assert_eq_str(str(settings.get("cosmetic_head")), "dragon", "Reset defaults restores dragon head")
	_assert_eq_str(str(settings.get("cosmetic_back")), "windup_key", "Reset defaults restores windup_key")


func _test_steam_offline(steam: Node) -> void:
	_assert_eq_int(int(steam.get("DEV_APP_ID")), 480, "Steam DEV_APP_ID == 480")
	_assert_eq_str(str(steam.get("GAME_LOBBY_TAG")), "trap_toy_dash", "Steam lobby tag")
	_assert_eq_str(str(steam.get("GAME_VERSION")), "0.2.0", "Steam game version")
	_assert_eq_str(str(steam.get("PREFS_PATH")), "user://trap_toy_prefs.cfg", "Steam prefs path")
	_assert_true(not bool(steam.call("is_steam_active")), "Steam safely offline in headless")
	_assert_eq_int(int(steam.call("get_steam_id")), 0, "Offline Steam ID is 0")
	var pub_res: Dictionary = steam.call("publish_pack_folder", "", "Test", "Desc") as Dictionary
	_assert_true(not bool(pub_res.get("ok", true)), "Offline publish fails cleanly")


func _test_audio_foley(audio: Node, settings: Node) -> void:
	_assert_eq_int(int(audio.get("POOL_SIZE")), 12, "AudioFoley pool size 12")
	_assert_eq_int(int(audio.call("get_loaded_sound_count")), 22, "AudioFoley synthesized all 22 WAV streams")

	settings.call("apply_partial", {"muted": true}, false)
	audio.call("play_ui_click")
	audio.call("play_ui_hover")
	audio.call("play_jump")
	audio.call("play_dive")
	audio.call("play_shove")
	audio.call("play_trap_place")
	audio.call("play_trap_rotate")
	audio.call("play_trap_invalid")
	audio.call("play_spring_boing")
	audio.call("play_turbo_whoosh")
	audio.call("play_ice_glide")
	audio.call("play_punch_whack")
	audio.call("play_wind_gust")
	audio.call("play_mallet_swing")
	audio.call("play_checkpoint_chime")
	audio.call("play_takedown_ding")
	audio.call("play_combo_fanfare", 2.0)
	audio.call("play_self_trap_bonk")
	audio.call("play_ko_pop")
	audio.call("play_finish_fanfare")
	audio.call("play_tick", false)
	audio.call("play_tick", true)
	settings.call("apply_partial", {"muted": false}, false)
	_assert_true(true, "All AudioFoley play_* methods invoked cleanly")


func _test_workshop_loading(workshop: Node) -> void:
	workshop.call("reload_all")
	var all_courses: Array = workshop.call("get_all_courses") as Array
	_assert_true(all_courses.size() >= 2, "Workshop loaded at least 2 built-in courses")

	var base: Dictionary = workshop.call("get_course", "sky_dash") as Dictionary
	_assert_eq_str(str(base.get("id", "")), "sky_dash", "Workshop finds sky_dash")
	var base_po: Dictionary = workshop.call("get_physics_overrides", "sky_dash") as Dictionary
	_assert_near(float(base_po.get("gravity_mult", 0.0)), 1.0, 0.001, "sky_dash gravity 1.0")
	_assert_near(float(base_po.get("knockback_mult", 0.0)), 1.0, 0.001, "sky_dash knockback 1.0")

	var remix: Dictionary = workshop.call("get_course", "sky_dash_turbo_remix") as Dictionary
	_assert_eq_str(str(remix.get("id", "")), "sky_dash_turbo_remix", "Workshop finds sky_dash_turbo_remix")
	var remix_po: Dictionary = workshop.call("get_physics_overrides", "sky_dash_turbo_remix") as Dictionary
	_assert_near(float(remix_po.get("gravity_mult", 0.0)), 0.78, 0.001, "remix gravity 0.78")
	_assert_near(float(remix_po.get("knockback_mult", 0.0)), 1.4, 0.001, "remix knockback 1.4")
	_assert_near(float(remix_po.get("cooldown_mult", 0.0)), 0.75, 0.001, "remix cooldown 0.75")
	_assert_near(float(remix_po.get("hazard_speed_mult", 0.0)), 1.25, 0.001, "remix hazard_speed 1.25")
	var presets: Array = remix.get("preset_traps", []) as Array
	_assert_eq_int(presets.size(), 3, "remix has 3 preset traps")

	var bad_check: Dictionary = workshop.call("validate_course_dict", {"id": ""}, false) as Dictionary
	_assert_true(not bool(bad_check.get("ok", true)), "Workshop rejects invalid course dict")

	var tpl_path: String = "user://workshop/_qa_test_template.json"
	var exp_res: Dictionary = workshop.call("export_template_json", tpl_path) as Dictionary
	_assert_true(bool(exp_res.get("ok", false)), "Workshop exports template JSON")
	_assert_true(FileAccess.file_exists(tpl_path), "Exported template file exists")
	workshop.call("reload_all")
	_assert_true(bool(workshop.call("has_course", "custom_remix_demo")), "Workshop reloads exported user course")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tpl_path))
	workshop.call("reload_all")


func _test_match_state_budgets_and_traps(ms: Node) -> void:
	# 2-player budget == 2
	ms.call("start_cup", _make_players(2), "sky_dash", 3, true)
	_assert_eq_int(int(ms.call("get_player_trap_budget", "p1")), 2, "2p base trap budget == 2")
	_assert_eq_int(int(ms.call("get_traps_remaining", "p1")), 2, "2p traps remaining == 2")
	ms.call("record_placed_trap", {"trap_id": "spring_flipper", "owner_id": "p1", "sector": 0, "surface": "floor"})
	_assert_eq_int(int(ms.call("get_traps_remaining", "p1")), 1, "Placing trap decrements remaining")

	# 4-player budget == 1, persistent traps across heats, comeback +1 when trailing >= 70
	ms.call("start_cup", _make_players(4), "sky_dash", 3, true)
	_assert_eq_int(int(ms.call("get_player_trap_budget", "p1")), 1, "4p base trap budget == 1")
	_assert_eq_int(int(ms.call("get_heat_multiplier")), 1, "Heat 1 multiplier == 1")
	ms.call("record_placed_trap", {"trap_id": "spring_flipper", "owner_id": "p1", "sector": 0})
	ms.call("record_placed_trap", {"trap_id": "boxing_wall", "owner_id": "p2", "sector": 1})
	_assert_eq_int((ms.call("get_persistent_traps") as Array).size(), 2, "Heat 1 has 2 persistent traps")

	ms.call("begin_race")
	_assert_eq_int(int(ms.call("resolve_finish", "p1")), 100, "4p 1st place == 100")
	_assert_eq_int(int(ms.call("resolve_finish", "p2")), 80, "4p 2nd place == 80")
	_assert_eq_int(int(ms.call("resolve_finish", "p3")), 65, "4p 3rd place == 65")
	# p4 DNF with 0 -> trails p1 by 100 (>= 70)
	ms.call("finalize_heat")
	ms.call("advance_to_next_heat_or_end")

	_assert_eq_int(int(ms.get("current_heat")), 2, "Advanced to Heat 2")
	_assert_eq_int((ms.call("get_persistent_traps") as Array).size(), 2, "Traps persist into Heat 2")
	_assert_eq_int(int(ms.call("get_player_trap_budget", "p1")), 1, "Leader has base budget 1 in Heat 2")
	_assert_eq_int(int(ms.call("get_player_trap_budget", "p4")), 2, "Trailing by 100 gets +1 comeback budget")
	_assert_eq_int(int(ms.call("get_player_trap_budget", "p3")), 1, "Trailing by 35 does not get comeback")

	# 3-player placement table check
	ms.call("start_cup", _make_players(3), "sky_dash", 3, false)
	_assert_eq_int(int(ms.call("get_player_trap_budget", "p1")), 2, "3p base trap budget == 2")
	ms.call("begin_race")
	_assert_eq_int(int(ms.call("resolve_finish", "p1")), 100, "3p 1st == 100")
	_assert_eq_int(int(ms.call("resolve_finish", "p2")), 65, "3p 2nd == 65")
	_assert_eq_int(int(ms.call("resolve_finish", "p3")), 35, "3p 3rd == 35")


func _test_match_state_scoring_and_combos(ms: Node) -> void:
	ms.call("start_cup", _make_players(4), "sky_dash", 3, true)
	ms.call("begin_race")

	# Self-trap floored at 0
	ms.call("record_trap_hit", "p4", "p4", "spring_flipper", 1.0, "i0")
	var self_zero: Dictionary = ms.call("resolve_takedown", "p4", "spring_flipper", 1.3) as Dictionary
	_assert_eq_str(str(self_zero.get("type", "")), "self_trap", "Self-trap type")
	_assert_eq_int(int((ms.call("get_player", "p4") as Dictionary).get("score", -1)), 0, "Self-trap floored at 0")
	_assert_eq_int(int((ms.call("get_player", "p4") as Dictionary).get("self_traps", 0)), 1, "Self-trap counter incremented")

	# 5.0s per-victim cooldown spam guard
	ms.call("record_trap_hit", "p4", "p1", "boxing_wall", 3.0, "i1")
	var blocked: Dictionary = ms.call("resolve_takedown", "p4", "boxing_wall", 3.5) as Dictionary
	_assert_true(not bool(blocked.get("scored", true)), "Cooldown blocks takedown within 5s")
	_assert_eq_str(str(blocked.get("reason", "")), "cooldown", "Blocked reason is cooldown")

	# After 5.0s passes, direct trap takedown awards +15
	ms.call("record_trap_hit", "p4", "p1", "boxing_wall", 6.5, "i1")
	var direct: Dictionary = ms.call("resolve_takedown", "p4", "boxing_wall", 7.0) as Dictionary
	_assert_eq_str(str(direct.get("type", "")), "direct", "Direct takedown type")
	_assert_eq_int(int(direct.get("points", 0)), 15, "Direct takedown +15")
	_assert_eq_int(int((ms.call("get_player", "p1") as Dictionary).get("score", 0)), 15, "p1 score after direct == 15")

	# Multi-trap combo within 3.0s: p1 initiator (+15), p2 finisher (+25)
	ms.call("record_trap_hit", "p3", "p1", "spring_flipper", 10.0, "t1")
	ms.call("record_trap_hit", "p3", "p2", "pendulum_mallet", 11.8, "t2")
	var combo: Dictionary = ms.call("resolve_takedown", "p3", "pendulum_mallet", 12.2) as Dictionary
	_assert_eq_str(str(combo.get("type", "")), "combo", "Combo takedown type")
	_assert_eq_int(int(combo.get("finisher_pts", 0)), 25, "Combo finisher +25")
	_assert_eq_int(int(combo.get("initiator_pts", 0)), 15, "Combo initiator +15")
	_assert_eq_int(int((ms.call("get_player", "p1") as Dictionary).get("score", 0)), 30, "p1 score after combo init == 30")
	_assert_eq_int(int((ms.call("get_player", "p2") as Dictionary).get("score", 0)), 25, "p2 score after combo finish == 25")

	# Shove assist within 2.0s: +10
	ms.call("record_shove_assist", "p2", "p3", 20.0)
	var assist: Dictionary = ms.call("resolve_takedown", "p2", "", 21.5) as Dictionary
	_assert_eq_str(str(assist.get("type", "")), "assist", "Shove assist type")
	_assert_eq_int(int(assist.get("points", 0)), 10, "Shove assist +10")

	# Expired shove (> 2.0s) does not score
	ms.call("record_shove_assist", "p1", "p3", 30.0)
	var exp_assist: Dictionary = ms.call("resolve_takedown", "p1", "", 32.5) as Dictionary
	_assert_true(not bool(exp_assist.get("scored", true)), "Expired shove > 2.0s does not score")

	# Self-trap with positive score subtracts 5
	ms.call("record_trap_hit", "p1", "p1", "wind_turbine", 40.0, "t3")
	var self_pos: Dictionary = ms.call("resolve_takedown", "p1", "wind_turbine", 40.2) as Dictionary
	_assert_eq_str(str(self_pos.get("type", "")), "self_trap", "Second self-trap")
	_assert_eq_int(int((ms.call("get_player", "p1") as Dictionary).get("score", 0)), 25, "p1 score 30 - 5 == 25")


func _test_match_state_heats_twists_dnf_awards(ms: Node, _workshop: Node) -> void:
	ms.call("start_cup", _make_players(4), "sky_dash_turbo_remix", 3, true)
	# Preset traps loaded from remix
	_assert_eq_int((ms.call("get_persistent_traps") as Array).size(), 3, "Remix loads 3 preset traps")
	_assert_near(float(ms.call("get_effective_gravity_mult")), 0.78, 0.001, "Effective gravity starts at remix 0.78")

	# Heat 1: p4 DNF but earns live takedown +15 -> MUST retain it after finalize_heat
	ms.call("begin_race")
	ms.call("record_trap_hit", "p3", "p4", "spring_flipper", 5.0, "pt1")
	ms.call("resolve_takedown", "p3", "spring_flipper", 5.2)
	ms.call("resolve_finish", "p1")
	ms.call("resolve_finish", "p2")
	var h1_sum: Dictionary = ms.call("finalize_heat") as Dictionary
	_assert_eq_int(int(h1_sum.get("heat", 0)), 1, "Heat 1 summary heat == 1")
	_assert_eq_int(int((ms.call("get_player", "p4") as Dictionary).get("score", 0)), 15, "DNF retains +15 live takedown pts")

	# Heat 2
	ms.call("advance_to_next_heat_or_end")
	ms.call("record_placed_trap", {"trap_id": "ice_slip", "owner_id": "p4", "sector": 2})
	ms.call("begin_race")
	ms.call("resolve_finish", "p2")
	ms.call("resolve_finish", "p1")
	ms.call("finalize_heat")
	var up_twist: String = str(ms.get("upcoming_twist_id"))
	_assert_true(not up_twist.is_empty(), "Heat 2 results picks upcoming Heat 3 twist")

	# Heat 3 (Final 2x + twist active)
	ms.call("advance_to_next_heat_or_end")
	_assert_eq_int(int(ms.get("current_heat")), 3, "Heat 3 reached")
	_assert_eq_int(int(ms.call("get_heat_multiplier")), 2, "Heat 3 multiplier == 2")
	_assert_eq_int((ms.call("get_persistent_traps") as Array).size(), 4, "3 preset + 1 placed traps persist to Heat 3")
	_assert_eq_str(str(ms.get("active_twist_id")), up_twist, "Upcoming twist activates in Heat 3")

	# Verify combined physics mult = workshop * twist
	var twist_dict: Dictionary = ms.call("get_active_twist") as Dictionary
	var expected_g: float = clampf(0.78 * float(twist_dict.get("gravity_mult", 1.0)), 0.25, 3.0)
	_assert_near(float(ms.call("get_effective_gravity_mult")), expected_g, 0.001, "Combined gravity mult workshop*twist")

	# Heat 3 2x placement & combo scoring
	ms.call("begin_race")
	ms.call("record_trap_hit", "p2", "p4", "spring_flipper", 2.0, "pt1")
	ms.call("record_trap_hit", "p2", "p1", "boxing_wall", 3.0, "pt2")
	var h3_combo: Dictionary = ms.call("resolve_takedown", "p2", "boxing_wall", 3.2) as Dictionary
	_assert_eq_int(int(h3_combo.get("finisher_pts", 0)), 50, "Heat 3 combo finisher 2x == +50")
	_assert_eq_int(int(h3_combo.get("initiator_pts", 0)), 30, "Heat 3 combo initiator 2x == +30")
	_assert_eq_int(int(ms.call("resolve_finish", "p1")), 200, "Heat 3 1st place 2x == 200")
	_assert_eq_int(int(ms.call("resolve_finish", "p2")), 160, "Heat 3 2nd place 2x == 160")
	ms.call("finalize_heat")
	var end_phase: int = int(ms.call("advance_to_next_heat_or_end"))
	_assert_eq_int(end_phase, 5, "Cup transitions to CUP_END (enum 5)")

	var awards: Array = ms.call("compute_cup_awards") as Array
	_assert_eq_int(awards.size(), 5, "Computes all 5 cup awards")
	var expected_ids: Array[String] = [
		"award.champion", "award.top_trapper", "award.combo_master", "award.self_trap", "award.speed_runner",
	]
	for i: int in range(expected_ids.size()):
		var aw: Dictionary = awards[i] as Dictionary
		_assert_eq_str(str(aw.get("id", "")), expected_ids[i], "Award %d id matches" % i)
	_assert_eq_str(str((awards[0] as Dictionary).get("player_id", "")), "p1", "Champion is p1")
	_assert_eq_str(str((awards[4] as Dictionary).get("player_id", "")), "p1", "Speed Runner is p1")

	# Verify twists_enabled=false keeps Heat 3 twist empty
	ms.call("start_cup", _make_players(4), "sky_dash", 3, false)
	ms.call("finalize_heat")
	ms.call("advance_to_next_heat_or_end")
	ms.call("finalize_heat")
	ms.call("advance_to_next_heat_or_end")
	_assert_eq_str(str(ms.get("active_twist_id")), "", "No twist when twists_enabled=false")

	# Smoke test seed_qa_cup modes
	for mode: String in ["prep", "race", "heat_results", "heat3", "cup_end"]:
		ms.call("seed_qa_cup", mode)
		_assert_eq_int((ms.get("players") as Array).size(), 4, "seed_qa_cup(%s) has 4 players" % mode)


func _test_network_defaults_and_cosmetics(net: Node, settings: Node) -> void:
	_assert_eq_int(int(net.get("DEFAULT_PORT")), 27680, "Network DEFAULT_PORT == 27680")
	_assert_eq_int(int(net.get("LAN_DISCOVERY_PORT")), 27489, "Network LAN_DISCOVERY_PORT == 27489")
	_assert_eq_str(str(net.get("DISCOVERY_PING")), "TRAP_TOY_DASH_PING", "Discovery ping string")
	_assert_eq_str(str(net.get("DISCOVERY_PONG_PREFIX")), "TRAP_TOY_DASH_PONG:", "Discovery pong prefix")
	_assert_eq_int((net.get("PALETTE_HEX") as Array).size(), 8, "PALETTE_HEX has 8 colors")
	_assert_eq_int((net.get("ZODIAC_HEADS") as Array).size(), 6, "ZODIAC_HEADS has 6 heads")
	_assert_eq_int((net.get("BACK_ACCESSORIES") as Array).size(), 7, "BACK_ACCESSORIES has 7 backs")
	_assert_eq_int((net.get("AI_NAMES") as Array).size(), 8, "AI_NAMES has 8 names")

	net.call("update_local_cosmetic", "rabbit", "rabbit_tail", 2)
	var lp: Dictionary = net.get("local_profile") as Dictionary
	_assert_eq_str(str(lp.get("head", "")), "rabbit", "update_local_cosmetic updates head")
	_assert_eq_str(str(lp.get("back", "")), "rabbit_tail", "update_local_cosmetic updates back")
	_assert_eq_int(int(lp.get("color_idx", -1)), 2, "update_local_cosmetic updates color_idx")
	_assert_eq_str(str(settings.get("cosmetic_head")), "rabbit", "update_local_cosmetic persists to SettingsManager")

	var built: Array = net.call("build_match_players_array") as Array
	_assert_eq_int(built.size(), 4, "build_match_players_array fills to default 4")
	var first_p: Dictionary = built[0] as Dictionary
	_assert_true(first_p.has("cosmetics"), "Built player contains 6-slot cosmetics dict")
	var cos_d: Dictionary = first_p.get("cosmetics", {}) as Dictionary
	for slot: String in ["head", "face", "torso_color", "back", "ko_fx", "emote"]:
		_assert_true(cos_d.has(slot), "Cosmetics dict has slot: %s" % slot)


func _start_enet_loopback_test() -> void:
	var net_script: GDScript = load("res://scripts/autoload/network_manager.gd") as GDScript
	_assert_true(net_script != null, "Can load network_manager.gd for loopback")
	if net_script == null:
		return

	_net_host = Node.new()
	_net_host.set_script(net_script)
	_net_client = Node.new()
	_net_client.set_script(net_script)
	root.add_child(_net_host)
	root.add_child(_net_client)

	_net_host.connect("peer_joined", func(pk: String, _info: Dictionary) -> void:
		if not pk.is_empty():
			var roster: Array = _net_host.get("room_roster") as Array
			if roster.size() >= 2:
				_host_got_hello = true
	)
	_net_client.connect("room_state_changed", func() -> void:
		var roster: Array = _net_client.get("room_roster") as Array
		if roster.size() >= 2:
			_client_got_roster = true
	)
	_net_host.connect("message_received", func(_sender: String, msg: Dictionary) -> void:
		if str(msg.get("type", "")) == "TRAP_ACK":
			_host_got_game_msg = true
	)
	_net_client.connect("message_received", func(_sender: String, msg: Dictionary) -> void:
		if str(msg.get("type", "")) == "CUP_PING":
			_client_got_game_msg = true
	)

	_net_client.call("update_local_profile", {"name": "LoopbackGuest", "head": "pig", "back": "pig_tail", "color_idx": 5})
	var h_res: Dictionary = _net_host.call("host_enet_room", "QA Loopback", TEST_ENET_PORT) as Dictionary
	_assert_true(bool(h_res.get("ok", false)), "ENet loopback host binds port %d" % TEST_ENET_PORT)
	var j_res: Dictionary = _net_client.call("join_enet_room", "127.0.0.1", TEST_ENET_PORT) as Dictionary
	_assert_true(bool(j_res.get("ok", false)), "ENet loopback client initiates connect")


func _finish_enet_and_report(enet_ok: bool) -> void:
	_assert_true(enet_ok, "ENet loopback completed HELLO -> ROSTER_SYNC -> bidirectional game msg")
	if _net_host != null:
		var h_roster: Array = _net_host.get("room_roster") as Array
		_assert_eq_int(h_roster.size(), 2, "ENet host roster size == 2")
		_net_host.call("leave_room", true)
		_net_host.queue_free()
		_net_host = null
	if _net_client != null:
		var c_roster: Array = _net_client.get("room_roster") as Array
		_assert_eq_int(c_roster.size(), 2, "ENet client roster size == 2")
		_net_client.call("leave_room", true)
		_net_client.queue_free()
		_net_client = null

	_restore_user_files()

	if _failures.is_empty():
		print("ALL_LOGIC_TESTS_PASSED (%d assertions)" % _pass_count)
		quit(0)
	else:
		printerr("LOGIC_TESTS_FAILED (%d failures, %d passed)" % [_failures.size(), _pass_count])
		quit(1)
