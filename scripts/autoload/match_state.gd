extends Node
## Authoritative 3-Heat Persistent Tournament Cup state machine.
## Tracks persistent traps, comeback trap budget, Heat 3 Stage Twists,
## live takedown scoring (direct/combo/assist/self-trap with 5s spam guard), and cup awards.
## Autoload script (no class_name).

enum Phase {
	TITLE,
	ROOM_LOBBY,
	PREP,
	RACE,
	HEAT_RESULTS,
	CUP_END,
}

const PLACEMENT_POINTS_LARGE: Array[int] = [100, 80, 65, 50, 40, 30, 20, 10]
const PLACEMENT_POINTS_SMALL: Array[int] = [100, 65, 35]

const COMBO_WINDOW_SEC: float = 3.0
const SHOVE_ASSIST_WINDOW_SEC: float = 2.0
const TAKEDOWN_COOLDOWN_SEC: float = 5.0
const COMEBACK_GAP_THRESHOLD: int = 70

const DIRECT_TAKEDOWN_PTS: int = 15
const COMBO_FINISHER_PTS: int = 25
const COMBO_INITIATOR_PTS: int = 15
const SHOVE_ASSIST_PTS: int = 10
const SELF_TRAP_PENALTY: int = 5

const TRAP_CATALOG: Dictionary = {
	"spring_flipper": {
		"id": "spring_flipper",
		"name_key": "trap.spring_flipper.name",
		"short_key": "trap.spring_flipper.short",
		"desc_key": "trap.spring_flipper.desc",
		"surface": "floor",
		"cooldown": 4.5,
		"color_hex": "#FF7A1A",
		"can_takedown": true,
	},
	"ice_slip": {
		"id": "ice_slip",
		"name_key": "trap.ice_slip.name",
		"short_key": "trap.ice_slip.short",
		"desc_key": "trap.ice_slip.desc",
		"surface": "floor",
		"cooldown": 0.0,
		"color_hex": "#18A0FB",
		"can_takedown": true,
	},
	"turbo_boost": {
		"id": "turbo_boost",
		"name_key": "trap.turbo_boost.name",
		"short_key": "trap.turbo_boost.short",
		"desc_key": "trap.turbo_boost.desc",
		"surface": "floor",
		"cooldown": 0.0,
		"color_hex": "#22C55E",
		"can_takedown": true,
	},
	"boxing_wall": {
		"id": "boxing_wall",
		"name_key": "trap.boxing_wall.name",
		"short_key": "trap.boxing_wall.short",
		"desc_key": "trap.boxing_wall.desc",
		"surface": "wall",
		"cooldown": 4.0,
		"color_hex": "#FF4F87",
		"can_takedown": true,
	},
	"wind_turbine": {
		"id": "wind_turbine",
		"name_key": "trap.wind_turbine.name",
		"short_key": "trap.wind_turbine.short",
		"desc_key": "trap.wind_turbine.desc",
		"surface": "wall",
		"cooldown": 5.0,
		"color_hex": "#7C3AED",
		"can_takedown": true,
	},
	"pendulum_mallet": {
		"id": "pendulum_mallet",
		"name_key": "trap.pendulum_mallet.name",
		"short_key": "trap.pendulum_mallet.short",
		"desc_key": "trap.pendulum_mallet.desc",
		"surface": "overhead",
		"cooldown": 2.8,
		"color_hex": "#FACC15",
		"can_takedown": true,
	},
}

const TWIST_CATALOG: Dictionary = {
	"double_knockback": {
		"id": "double_knockback",
		"name_key": "twist.double_knockback.name",
		"desc_key": "twist.double_knockback.desc",
		"knockback_mult": 1.6,
	},
	"icy_track": {
		"id": "icy_track",
		"name_key": "twist.icy_track.name",
		"desc_key": "twist.icy_track.desc",
		"floor_friction_mult": 0.6,
	},
	"overclock_traps": {
		"id": "overclock_traps",
		"name_key": "twist.overclock_traps.name",
		"desc_key": "twist.overclock_traps.desc",
		"cooldown_mult": 0.65,
		"hazard_speed_mult": 1.35,
	},
	"low_gravity": {
		"id": "low_gravity",
		"name_key": "twist.low_gravity.name",
		"desc_key": "twist.low_gravity.desc",
		"gravity_mult": 0.72,
	},
}

const TRAP_ORDER: Array[String] = [
	"spring_flipper", "ice_slip", "turbo_boost",
	"boxing_wall", "wind_turbine", "pendulum_mallet",
]
const TWIST_ORDER: Array[String] = [
	"double_knockback", "icy_track", "overclock_traps", "low_gravity",
]

signal phase_changed(phase: int)
signal scores_updated()
signal takedown_scored(event: Dictionary)
signal heat_resolved(summary: Dictionary)
signal trap_placed_recorded(trap_data: Dictionary)

var phase: int = Phase.TITLE
var course_id: String = "sky_dash"
var current_heat: int = 1
var heats_count: int = 3
var twists_enabled: bool = true
var active_twist_id: String = ""
var upcoming_twist_id: String = ""

var players: Array[Dictionary] = []
var persistent_traps: Array[Dictionary] = []
var heat_trap_placements_used: Dictionary = {}
var heat_finish_order: Array[String] = []
var first_finisher_reached: bool = false
var heat_history: Array[Dictionary] = []
var takedown_feed: Array[Dictionary] = []
var last_heat_summary: Dictionary = {}

var _player_index_by_id: Dictionary = {}
var _heat_start_scores: Dictionary = {}
var _victim_hit_history: Dictionary = {}
var _victim_last_shove: Dictionary = {}
var _victim_last_takedown_time: Dictionary = {}
var _next_trap_seq: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func _loc(key: String, args: Dictionary = {}) -> String:
	var loc_node: Node = get_node_or_null("/root/Loc")
	if loc_node != null and loc_node.has_method("t"):
		return str(loc_node.call("t", key, args))
	return key


func set_phase(new_phase: int) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	phase_changed.emit(phase)


func begin_race() -> void:
	first_finisher_reached = false
	heat_finish_order.clear()
	_victim_hit_history.clear()
	_victim_last_shove.clear()
	_victim_last_takedown_time.clear()
	set_phase(Phase.RACE)


func start_cup(
	player_defs: Array[Dictionary],
	target_course_id: String = "sky_dash",
	target_heats_count: int = 3,
	enable_twists: bool = true
) -> void:
	course_id = target_course_id.strip_edges()
	if course_id.is_empty():
		course_id = "sky_dash"
	heats_count = clampi(target_heats_count, 1, 5)
	current_heat = 1
	twists_enabled = enable_twists
	active_twist_id = ""
	upcoming_twist_id = ""

	players.clear()
	_player_index_by_id.clear()
	persistent_traps.clear()
	heat_trap_placements_used.clear()
	heat_finish_order.clear()
	first_finisher_reached = false
	heat_history.clear()
	takedown_feed.clear()
	last_heat_summary.clear()
	_heat_start_scores.clear()
	_victim_hit_history.clear()
	_victim_last_shove.clear()
	_victim_last_takedown_time.clear()
	_next_trap_seq = 1

	var default_palette: Array[String] = [
		"#FF4F87", "#18A0FB", "#22C55E", "#FF7A1A",
		"#7C3AED", "#FACC15", "#EC4899", "#263B59",
	]
	var default_heads: Array[String] = ["dragon", "tiger", "rabbit", "ox", "rooster", "pig"]
	var default_backs: Array[String] = [
		"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
		"rooster_wings", "pig_tail", "windup_key",
	]

	for i: int in range(player_defs.size()):
		var def: Dictionary = player_defs[i]
		var pid: String = str(def.get("id", "p-%d" % (i + 1)))
		var hex: String = str(def.get("color_hex", default_palette[i % default_palette.size()]))
		var c_idx: int = clampi(int(def.get("color_idx", i)), 0, default_palette.size() - 1)
		var passed_cos_v: Variant = def.get("cosmetics", {})
		var passed_cos: Dictionary = passed_cos_v as Dictionary if typeof(passed_cos_v) == TYPE_DICTIONARY else {}
		var head_id: String = str(passed_cos.get("head", def.get("head", default_heads[i % default_heads.size()])))
		var back_id: String = str(passed_cos.get("back", def.get("back", default_backs[i % default_backs.size()])))
		var torso_hex: String = str(passed_cos.get("torso_color", hex))
		var face_id: String = str(passed_cos.get("face", "cheerful"))
		var ko_fx_id: String = str(passed_cos.get("ko_fx", "toy_burst"))
		var emote_id: String = str(passed_cos.get("emote", "wave"))

		var p_entry: Dictionary = {
			"id": pid,
			"peer_key": str(def.get("peer_key", "")),
			"name": str(def.get("name", _loc("common.player"))),
			"is_human": bool(def.get("is_human", i == 0)),
			"color_hex": hex,
			"color_idx": c_idx,
			"cosmetics": {
				"head": head_id,
				"face": face_id,
				"torso_color": torso_hex,
				"back": back_id,
				"ko_fx": ko_fx_id,
				"emote": emote_id,
			},
			"score": 0,
			"heat_score": 0,
			"heat_placement_pts": 0,
			"heat_takedown_pts": 0,
			"heat_finish_rank": 0,
			"heat_finished": false,
			"takedowns": 0,
			"combo_count": 0,
			"combo_assists": 0,
			"shove_assists": 0,
			"self_traps": 0,
			"first_place_finishes": 0,
			"best_rank": 0,
			"total_finish_rank_sum": 0,
			"finishes_count": 0,
			"last_heat_score": 0,
		}
		_player_index_by_id[pid] = players.size()
		players.append(p_entry)
		heat_trap_placements_used[pid] = 0
		_heat_start_scores[pid] = 0

	var wm: Node = get_node_or_null("/root/WorkshopManager")
	if wm != null and wm.has_method("get_course"):
		var course_v: Variant = wm.call("get_course", course_id)
		if typeof(course_v) == TYPE_DICTIONARY:
			var course: Dictionary = course_v as Dictionary
			var presets_v: Variant = course.get("preset_traps", [])
			if typeof(presets_v) == TYPE_ARRAY:
				var presets: Array = presets_v as Array
				for pt_v: Variant in presets:
					if typeof(pt_v) == TYPE_DICTIONARY:
						var pt: Dictionary = (pt_v as Dictionary).duplicate(true)
						pt["is_preset"] = true
						pt["heat_placed"] = 0
						persistent_traps.append(pt)

	if heats_count == 1 and twists_enabled:
		active_twist_id = ""

	phase = Phase.PREP
	phase_changed.emit(phase)
	scores_updated.emit()


func get_heat_multiplier() -> int:
	return 2 if (heats_count >= 2 and current_heat >= heats_count) else 1


func get_player_trap_budget(player_id: String) -> int:
	var base: int = 2 if players.size() <= 3 else 1
	if is_comeback_eligible(player_id):
		return base + 1
	return base


func is_comeback_eligible(player_id: String) -> bool:
	if current_heat < 2 or not _player_index_by_id.has(player_id):
		return false
	var leader_score: int = 0
	for p: Dictionary in players:
		var pid: String = str(p.get("id", ""))
		var s: int = int(_heat_start_scores.get(pid, p.get("score", 0)))
		if s > leader_score:
			leader_score = s
	var p_score: int = int(_heat_start_scores.get(player_id, 0))
	return (leader_score - p_score) >= COMEBACK_GAP_THRESHOLD


func get_traps_remaining(player_id: String) -> int:
	var budget: int = get_player_trap_budget(player_id)
	var used: int = int(heat_trap_placements_used.get(player_id, 0))
	return maxi(0, budget - used)


func record_placed_trap(trap_data: Dictionary) -> Dictionary:
	var entry: Dictionary = trap_data.duplicate(true)
	if not entry.has("instance_id") or str(entry.get("instance_id", "")).is_empty():
		entry["instance_id"] = "trap_%d_%d" % [current_heat, _next_trap_seq]
		_next_trap_seq += 1
	if not entry.has("heat_placed"):
		entry["heat_placed"] = current_heat
	var tid: String = str(entry.get("trap_id", "spring_flipper"))
	if not entry.has("surface") and TRAP_CATALOG.has(tid):
		var def: Dictionary = TRAP_CATALOG[tid] as Dictionary
		entry["surface"] = str(def.get("surface", "floor"))
	persistent_traps.append(entry)

	var is_preset: bool = bool(entry.get("is_preset", false))
	var owner_id: String = str(entry.get("owner_id", ""))
	if not is_preset and _player_index_by_id.has(owner_id):
		heat_trap_placements_used[owner_id] = int(heat_trap_placements_used.get(owner_id, 0)) + 1

	trap_placed_recorded.emit(entry.duplicate(true))
	return entry.duplicate(true)


func get_persistent_traps() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in persistent_traps:
		out.append(t.duplicate(true))
	return out


func record_trap_hit(victim_id: String, attacker_id: String, trap_id: String, now_sec: float, trap_instance_id: String = "") -> void:
	if not _player_index_by_id.has(victim_id):
		return
	var hist: Array[Dictionary] = _get_pruned_hit_history(victim_id, now_sec)
	hist.append({
		"attacker_id": attacker_id,
		"trap_id": trap_id,
		"trap_instance_id": trap_instance_id,
		"time": now_sec,
		"kind": "trap",
	})
	_victim_hit_history[victim_id] = hist


func record_shove_assist(victim_id: String, attacker_id: String, now_sec: float) -> void:
	if not _player_index_by_id.has(victim_id) or not _player_index_by_id.has(attacker_id):
		return
	if victim_id == attacker_id:
		return
	_victim_last_shove[victim_id] = {
		"attacker_id": attacker_id,
		"time": now_sec,
	}


func resolve_takedown(victim_id: String, reason_trap_id: String, now_sec: float) -> Dictionary:
	if not _player_index_by_id.has(victim_id):
		return {"scored": false, "type": "none", "reason": "unknown_victim", "points": 0}

	if _victim_last_takedown_time.has(victim_id):
		var elapsed: float = now_sec - float(_victim_last_takedown_time.get(victim_id, -999.0))
		if elapsed >= 0.0 and elapsed < TAKEDOWN_COOLDOWN_SEC:
			return {"scored": false, "type": "cooldown", "reason": "cooldown", "victim_id": victim_id, "points": 0}

	var hist: Array[Dictionary] = _get_pruned_hit_history(victim_id, now_sec)
	var distinct_events: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	for ev: Dictionary in hist:
		var ev_key: String = "%s|%s|%s" % [
			str(ev.get("attacker_id", "")),
			str(ev.get("trap_id", "")),
			str(ev.get("trap_instance_id", "")),
		]
		if not seen_keys.has(ev_key):
			seen_keys[ev_key] = true
			distinct_events.append(ev)

	var heat_mult: int = get_heat_multiplier()
	var victim_name: String = _get_player_name(victim_id)

	if not hist.is_empty():
		var last_ev: Dictionary = hist[hist.size() - 1]
		var last_attacker: String = str(last_ev.get("attacker_id", ""))
		var last_trap_id: String = str(last_ev.get("trap_id", reason_trap_id))
		if last_trap_id.is_empty():
			last_trap_id = reason_trap_id

		# Case A: Self-trap penalty
		if last_attacker == victim_id:
			var penalty: int = SELF_TRAP_PENALTY * heat_mult
			var actual_delta: int = _apply_score_delta(victim_id, -penalty, false)
			var v_idx: int = int(_player_index_by_id.get(victim_id, -1))
			if v_idx >= 0:
				var vp: Dictionary = players[v_idx]
				vp["self_traps"] = int(vp.get("self_traps", 0)) + 1
				players[v_idx] = vp
			_commit_takedown_state(victim_id, now_sec)
			var self_ev: Dictionary = {
				"scored": true,
				"type": "self_trap",
				"victim_id": victim_id,
				"victim_name": victim_name,
				"attacker_id": victim_id,
				"attacker_name": victim_name,
				"trap_id": last_trap_id,
				"points": -penalty,
				"actual_delta": actual_delta,
				"heat_mult": heat_mult,
				"time": now_sec,
				"text": _loc("ui.feed.self_trap", {"victim": victim_name, "pts": actual_delta}),
			}
			_record_feed(self_ev)
			takedown_scored.emit(self_ev.duplicate(true))
			scores_updated.emit()
			return self_ev

		# Case B: Multi-trap combo (>= 2 distinct trap events within 3.0s)
		if distinct_events.size() >= 2 and _player_index_by_id.has(last_attacker):
			var finisher_id: String = last_attacker
			var initiator_id: String = ""
			for j: int in range(distinct_events.size() - 2, -1, -1):
				var cand_id: String = str(distinct_events[j].get("attacker_id", ""))
				if cand_id != victim_id and cand_id != finisher_id and _player_index_by_id.has(cand_id):
					initiator_id = cand_id
					break
			if initiator_id.is_empty():
				var first_cand: String = str(distinct_events[0].get("attacker_id", ""))
				if first_cand != victim_id and _player_index_by_id.has(first_cand):
					initiator_id = first_cand

			var finisher_pts: int = COMBO_FINISHER_PTS * heat_mult
			_apply_score_delta(finisher_id, finisher_pts, false)
			var f_idx: int = int(_player_index_by_id.get(finisher_id, -1))
			if f_idx >= 0:
				var fp: Dictionary = players[f_idx]
				fp["takedowns"] = int(fp.get("takedowns", 0)) + 1
				fp["combo_count"] = int(fp.get("combo_count", 0)) + 1
				players[f_idx] = fp

			var initiator_pts: int = 0
			if not initiator_id.is_empty() and initiator_id != finisher_id and initiator_id != victim_id:
				initiator_pts = COMBO_INITIATOR_PTS * heat_mult
				_apply_score_delta(initiator_id, initiator_pts, false)
				var i_idx: int = int(_player_index_by_id.get(initiator_id, -1))
				if i_idx >= 0:
					var ip: Dictionary = players[i_idx]
					ip["combo_count"] = int(ip.get("combo_count", 0)) + 1
					ip["combo_assists"] = int(ip.get("combo_assists", 0)) + 1
					players[i_idx] = ip

			_commit_takedown_state(victim_id, now_sec)
			var f_name: String = _get_player_name(finisher_id)
			var i_name: String = _get_player_name(initiator_id) if not initiator_id.is_empty() else ""
			var combo_ev: Dictionary = {
				"scored": true,
				"type": "combo",
				"victim_id": victim_id,
				"victim_name": victim_name,
				"attacker_id": finisher_id,
				"attacker_name": f_name,
				"finisher_id": finisher_id,
				"finisher_name": f_name,
				"initiator_id": initiator_id,
				"initiator_name": i_name,
				"trap_id": last_trap_id,
				"points": finisher_pts,
				"finisher_pts": finisher_pts,
				"initiator_pts": initiator_pts,
				"heat_mult": heat_mult,
				"time": now_sec,
				"text": _loc("ui.feed.combo", {
					"finisher": f_name,
					"victim": victim_name,
					"pts": finisher_pts,
					"initiator": i_name if not i_name.is_empty() else f_name,
					"init_pts": initiator_pts,
				}),
			}
			_record_feed(combo_ev)
			takedown_scored.emit(combo_ev.duplicate(true))
			scores_updated.emit()
			return combo_ev

		# Case C: Direct single-trap takedown
		if not last_attacker.is_empty() and last_attacker != victim_id and _player_index_by_id.has(last_attacker):
			var direct_pts: int = DIRECT_TAKEDOWN_PTS * heat_mult
			_apply_score_delta(last_attacker, direct_pts, false)
			var a_idx: int = int(_player_index_by_id.get(last_attacker, -1))
			if a_idx >= 0:
				var ap: Dictionary = players[a_idx]
				ap["takedowns"] = int(ap.get("takedowns", 0)) + 1
				players[a_idx] = ap
			_commit_takedown_state(victim_id, now_sec)
			var a_name: String = _get_player_name(last_attacker)
			var trap_label: String = _get_trap_short_name(last_trap_id)
			var direct_ev: Dictionary = {
				"scored": true,
				"type": "direct",
				"victim_id": victim_id,
				"victim_name": victim_name,
				"attacker_id": last_attacker,
				"attacker_name": a_name,
				"trap_id": last_trap_id,
				"points": direct_pts,
				"heat_mult": heat_mult,
				"time": now_sec,
				"text": _loc("ui.feed.direct", {
					"attacker": a_name,
					"trap": trap_label,
					"victim": victim_name,
					"pts": direct_pts,
				}),
			}
			_record_feed(direct_ev)
			takedown_scored.emit(direct_ev.duplicate(true))
			scores_updated.emit()
			return direct_ev

	# Case D: Shove / dive assist within 2.0s
	if _victim_last_shove.has(victim_id):
		var sh_v: Variant = _victim_last_shove.get(victim_id, {})
		if typeof(sh_v) == TYPE_DICTIONARY:
			var sh: Dictionary = sh_v as Dictionary
			var sh_time: float = float(sh.get("time", -999.0))
			var sh_attacker: String = str(sh.get("attacker_id", ""))
			if (now_sec - sh_time) >= 0.0 and (now_sec - sh_time) <= SHOVE_ASSIST_WINDOW_SEC:
				if sh_attacker != victim_id and _player_index_by_id.has(sh_attacker):
					var assist_pts: int = SHOVE_ASSIST_PTS * heat_mult
					_apply_score_delta(sh_attacker, assist_pts, false)
					var s_idx: int = int(_player_index_by_id.get(sh_attacker, -1))
					if s_idx >= 0:
						var sp: Dictionary = players[s_idx]
						sp["shove_assists"] = int(sp.get("shove_assists", 0)) + 1
						players[s_idx] = sp
					_commit_takedown_state(victim_id, now_sec)
					var s_name: String = _get_player_name(sh_attacker)
					var assist_ev: Dictionary = {
						"scored": true,
						"type": "assist",
						"victim_id": victim_id,
						"victim_name": victim_name,
						"attacker_id": sh_attacker,
						"attacker_name": s_name,
						"trap_id": "shove",
						"points": assist_pts,
						"heat_mult": heat_mult,
						"time": now_sec,
						"text": _loc("ui.feed.assist", {
							"attacker": s_name,
							"victim": victim_name,
							"pts": assist_pts,
						}),
					}
					_record_feed(assist_ev)
					takedown_scored.emit(assist_ev.duplicate(true))
					scores_updated.emit()
					return assist_ev

	# Case E: Unattributed environmental fall
	_victim_hit_history.erase(victim_id)
	_victim_last_shove.erase(victim_id)
	var fall_ev: Dictionary = {
		"scored": false,
		"type": "fall",
		"reason": "no_attacker",
		"victim_id": victim_id,
		"victim_name": victim_name,
		"points": 0,
		"time": now_sec,
		"text": _loc("ui.feed.fall", {"victim": victim_name}),
	}
	_record_feed(fall_ev)
	return fall_ev


func resolve_finish(player_id: String) -> int:
	if not _player_index_by_id.has(player_id):
		return 0
	var idx: int = int(_player_index_by_id.get(player_id, -1))
	if idx < 0:
		return 0
	var p: Dictionary = players[idx]
	if bool(p.get("heat_finished", false)):
		return 0

	heat_finish_order.append(player_id)
	var rank: int = heat_finish_order.size()
	var table: Array[int] = PLACEMENT_POINTS_SMALL if players.size() <= 3 else PLACEMENT_POINTS_LARGE
	var base_pts: int = table[rank - 1] if (rank - 1) < table.size() else 10
	var awarded: int = base_pts * get_heat_multiplier()

	_apply_score_delta(player_id, awarded, true)
	p = players[idx]
	p["heat_finish_rank"] = rank
	p["heat_finished"] = true
	p["finishes_count"] = int(p.get("finishes_count", 0)) + 1
	p["total_finish_rank_sum"] = int(p.get("total_finish_rank_sum", 0)) + rank
	var prev_best: int = int(p.get("best_rank", 0))
	p["best_rank"] = rank if prev_best == 0 else mini(prev_best, rank)
	if rank == 1:
		p["first_place_finishes"] = int(p.get("first_place_finishes", 0)) + 1
	players[idx] = p
	first_finisher_reached = true

	var finish_ev: Dictionary = {
		"scored": true,
		"type": "finish",
		"player_id": player_id,
		"rank": rank,
		"points": awarded,
		"text": _loc("ui.feed.finish", {
			"player": str(p.get("name", player_id)),
			"rank": rank,
			"pts": awarded,
		}),
	}
	_record_feed(finish_ev)
	scores_updated.emit()
	return awarded


func finalize_heat() -> Dictionary:
	# DNF players intentionally retain all live takedown/assist points earned this heat.
	for i: int in range(players.size()):
		var p: Dictionary = players[i]
		p["last_heat_score"] = int(p.get("heat_score", 0))
		players[i] = p

	if current_heat < heats_count and (current_heat + 1) == heats_count and twists_enabled:
		if upcoming_twist_id.is_empty():
			upcoming_twist_id = _pick_random_twist()
	else:
		upcoming_twist_id = ""

	var standings: Array[Dictionary] = get_standings()
	var heat_rows: Array[Dictionary] = []
	for p: Dictionary in players:
		heat_rows.append(p.duplicate(true))
	heat_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("heat_score", 0))
		var sb: int = int(b.get("heat_score", 0))
		if sa != sb:
			return sa > sb
		var ra: int = int(a.get("heat_finish_rank", 0))
		var rb: int = int(b.get("heat_finish_rank", 0))
		if ra != rb:
			if ra == 0:
				return false
			if rb == 0:
				return true
			return ra < rb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)

	var summary: Dictionary = {
		"heat": current_heat,
		"heats_count": heats_count,
		"heat_multiplier": get_heat_multiplier(),
		"active_twist_id": active_twist_id,
		"upcoming_twist_id": upcoming_twist_id,
		"persistent_trap_count": persistent_traps.size(),
		"finish_order": heat_finish_order.duplicate(),
		"heat_rows": heat_rows,
		"standings": standings,
	}
	last_heat_summary = summary.duplicate(true)
	heat_history.append(summary.duplicate(true))
	phase = Phase.HEAT_RESULTS
	heat_resolved.emit(summary.duplicate(true))
	phase_changed.emit(phase)
	return summary


func advance_to_next_heat_or_end() -> int:
	if current_heat >= heats_count:
		phase = Phase.CUP_END
		phase_changed.emit(phase)
		return phase

	current_heat += 1
	if current_heat == heats_count and twists_enabled:
		if upcoming_twist_id.is_empty():
			upcoming_twist_id = _pick_random_twist()
		active_twist_id = upcoming_twist_id
	else:
		active_twist_id = ""
	upcoming_twist_id = ""

	# Reset per-heat tracking while KEEPING persistent_traps intact!
	heat_finish_order.clear()
	first_finisher_reached = false
	_victim_hit_history.clear()
	_victim_last_shove.clear()
	_victim_last_takedown_time.clear()

	for i: int in range(players.size()):
		var p: Dictionary = players[i]
		var pid: String = str(p.get("id", ""))
		p["heat_score"] = 0
		p["heat_placement_pts"] = 0
		p["heat_takedown_pts"] = 0
		p["heat_finish_rank"] = 0
		p["heat_finished"] = false
		players[i] = p
		heat_trap_placements_used[pid] = 0
		_heat_start_scores[pid] = int(p.get("score", 0))

	phase = Phase.PREP
	phase_changed.emit(phase)
	scores_updated.emit()
	return phase


func compute_cup_awards() -> Array[Dictionary]:
	var awards: Array[Dictionary] = []
	if players.is_empty():
		return awards

	var champ: Dictionary = _pick_best_player(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("score", 0))
		var sb: int = int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		var fa: int = int(a.get("first_place_finishes", 0))
		var fb: int = int(b.get("first_place_finishes", 0))
		if fa != fb:
			return fa > fb
		return int(a.get("takedowns", 0)) > int(b.get("takedowns", 0))
	)
	awards.append(_make_award("award.champion", champ, int(champ.get("score", 0)), true))

	var trapper: Dictionary = _pick_best_player(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a.get("takedowns", 0))
		var tb: int = int(b.get("takedowns", 0))
		if ta != tb:
			return ta > tb
		var sha: int = int(a.get("shove_assists", 0))
		var shb: int = int(b.get("shove_assists", 0))
		if sha != shb:
			return sha > shb
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	var trapper_val: int = int(trapper.get("takedowns", 0))
	awards.append(_make_award("award.top_trapper", trapper, trapper_val, trapper_val > 0))

	var comboer: Dictionary = _pick_best_player(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("combo_count", 0))
		var cb: int = int(b.get("combo_count", 0))
		if ca != cb:
			return ca > cb
		var ta: int = int(a.get("takedowns", 0))
		var tb: int = int(b.get("takedowns", 0))
		if ta != tb:
			return ta > tb
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	var combo_val: int = int(comboer.get("combo_count", 0))
	awards.append(_make_award("award.combo_master", comboer, combo_val, combo_val > 0))

	var selfer: Dictionary = _pick_best_player(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("self_traps", 0))
		var sb: int = int(b.get("self_traps", 0))
		if sa != sb:
			return sa > sb
		return int(a.get("score", 0)) < int(b.get("score", 0))
	)
	var self_val: int = int(selfer.get("self_traps", 0))
	awards.append(_make_award("award.self_trap", selfer, self_val, self_val > 0))

	var runner: Dictionary = _pick_best_player(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: int = int(a.get("first_place_finishes", 0))
		var fb: int = int(b.get("first_place_finishes", 0))
		if fa != fb:
			return fa > fb
		var cnt_a: int = int(a.get("finishes_count", 0))
		var cnt_b: int = int(b.get("finishes_count", 0))
		var avg_a: float = float(a.get("total_finish_rank_sum", 99)) / float(maxi(1, cnt_a)) if cnt_a > 0 else 99.0
		var avg_b: float = float(b.get("total_finish_rank_sum", 99)) / float(maxi(1, cnt_b)) if cnt_b > 0 else 99.0
		if not is_equal_approx(avg_a, avg_b):
			return avg_a < avg_b
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	var runner_val: int = int(runner.get("first_place_finishes", 0))
	awards.append(_make_award("award.speed_runner", runner, runner_val, runner_val > 0 or int(runner.get("finishes_count", 0)) > 0))

	return awards


func get_effective_gravity_mult() -> float:
	return _get_combined_mult("gravity_mult")


func get_effective_knockback_mult() -> float:
	return _get_combined_mult("knockback_mult")


func get_effective_cooldown_mult() -> float:
	return _get_combined_mult("cooldown_mult")


func get_effective_hazard_speed_mult() -> float:
	return _get_combined_mult("hazard_speed_mult")


func get_effective_friction_mult() -> float:
	return _get_combined_mult("floor_friction_mult")


func get_standings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in players:
		out.append(p.duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("score", 0))
		var sb: int = int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		var ta: int = int(a.get("takedowns", 0))
		var tb: int = int(b.get("takedowns", 0))
		if ta != tb:
			return ta > tb
		var ra: int = int(a.get("heat_finish_rank", 0))
		var rb: int = int(b.get("heat_finish_rank", 0))
		if ra != rb:
			if ra == 0:
				return false
			if rb == 0:
				return true
			return ra < rb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return out


func get_player(player_id: String) -> Dictionary:
	if not _player_index_by_id.has(player_id):
		return {}
	var idx: int = int(_player_index_by_id.get(player_id, -1))
	if idx < 0 or idx >= players.size():
		return {}
	return players[idx].duplicate(true)


func get_trap_def(trap_id: String) -> Dictionary:
	var d_v: Variant = TRAP_CATALOG.get(trap_id, {})
	return (d_v as Dictionary).duplicate(true) if typeof(d_v) == TYPE_DICTIONARY else {}


func get_trap_ids() -> Array[String]:
	return TRAP_ORDER.duplicate()


func get_twist_ids() -> Array[String]:
	return TWIST_ORDER.duplicate()


func get_active_twist() -> Dictionary:
	if active_twist_id.is_empty() or not TWIST_CATALOG.has(active_twist_id):
		return {}
	return (TWIST_CATALOG[active_twist_id] as Dictionary).duplicate(true)


func get_upcoming_twist() -> Dictionary:
	if upcoming_twist_id.is_empty() or not TWIST_CATALOG.has(upcoming_twist_id):
		return {}
	return (TWIST_CATALOG[upcoming_twist_id] as Dictionary).duplicate(true)


func get_recent_feed(max_items: int = 5) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var start: int = maxi(0, takedown_feed.size() - maxi(1, max_items))
	for i: int in range(start, takedown_feed.size()):
		out.append(takedown_feed[i].duplicate(true))
	return out


func get_heat_summary() -> Dictionary:
	return last_heat_summary.duplicate(true)


func seed_qa_cup(mode: String = "prep") -> void:
	var qa_players: Array[Dictionary] = [
		{"id": "p-1", "name": "小龍", "color_hex": "#FF4F87", "color_idx": 0, "is_human": true, "head": "dragon", "back": "windup_key"},
		{"id": "ai-1", "name": "小虎", "color_hex": "#18A0FB", "color_idx": 1, "is_human": false, "head": "tiger", "back": "tiger_tail"},
		{"id": "ai-2", "name": "兔寶", "color_hex": "#22C55E", "color_idx": 2, "is_human": false, "head": "rabbit", "back": "rabbit_tail"},
		{"id": "ai-3", "name": "牛頓", "color_hex": "#FF7A1A", "color_idx": 3, "is_human": false, "head": "ox", "back": "ox_tail"},
	]
	start_cup(qa_players, "sky_dash", 3, true)

	if mode == "prep":
		record_placed_trap({"trap_id": "spring_flipper", "owner_id": "ai-1", "sector": 0, "surface": "floor", "position": [-2.0, 0.0, -18.0], "rotation_deg": 0.0})
		return

	# Populate realistic Heat 1 results
	record_placed_trap({"trap_id": "spring_flipper", "owner_id": "p-1", "sector": 0, "surface": "floor", "position": [-2.0, 0.0, -16.0], "rotation_deg": 0.0})
	record_placed_trap({"trap_id": "boxing_wall", "owner_id": "ai-1", "sector": 1, "surface": "wall", "position": [4.0, 1.0, -34.0], "rotation_deg": 90.0})
	record_placed_trap({"trap_id": "wind_turbine", "owner_id": "ai-2", "sector": 1, "surface": "wall", "position": [-4.0, 1.2, -40.0], "rotation_deg": -90.0})
	record_placed_trap({"trap_id": "pendulum_mallet", "owner_id": "ai-3", "sector": 2, "surface": "overhead", "position": [0.0, 4.2, -56.0], "rotation_deg": 0.0})
	begin_race()
	record_trap_hit("ai-2", "p-1", "spring_flipper", 10.0, "t1")
	resolve_takedown("ai-2", "spring_flipper", 10.2)
	record_trap_hit("ai-3", "p-1", "spring_flipper", 20.0, "t1")
	record_trap_hit("ai-3", "ai-1", "boxing_wall", 21.0, "t2")
	resolve_takedown("ai-3", "boxing_wall", 21.2)
	record_trap_hit("ai-2", "ai-2", "wind_turbine", 30.0, "t3")
	resolve_takedown("ai-2", "wind_turbine", 30.2)
	resolve_finish("p-1")
	resolve_finish("ai-1")
	resolve_finish("ai-2")

	if mode == "race":
		return

	finalize_heat()
	if mode == "heat_results":
		return

	advance_to_next_heat_or_end()
	record_placed_trap({"trap_id": "turbo_boost", "owner_id": "p-1", "sector": 0, "surface": "floor", "position": [1.5, 0.0, -20.0], "rotation_deg": 0.0})
	record_placed_trap({"trap_id": "ice_slip", "owner_id": "ai-3", "sector": 2, "surface": "floor", "position": [0.0, 0.0, -52.0], "rotation_deg": 0.0})
	begin_race()
	record_shove_assist("ai-1", "p-1", 12.0)
	resolve_takedown("ai-1", "", 12.8)
	resolve_finish("ai-1")
	resolve_finish("p-1")
	resolve_finish("ai-3")
	finalize_heat()
	advance_to_next_heat_or_end()
	if mode == "heat3":
		begin_race()
		return

	# Complete Heat 3 for cup_end showcase
	begin_race()
	record_trap_hit("ai-1", "p-1", "spring_flipper", 15.0, "t1")
	resolve_takedown("ai-1", "spring_flipper", 15.3)
	resolve_finish("p-1")
	resolve_finish("ai-2")
	resolve_finish("ai-1")
	resolve_finish("ai-3")
	finalize_heat()
	advance_to_next_heat_or_end()


func _get_combined_mult(key: String) -> float:
	var course_mult: float = 1.0
	var wm: Node = get_node_or_null("/root/WorkshopManager")
	if wm != null and wm.has_method("get_physics_overrides"):
		var ov_v: Variant = wm.call("get_physics_overrides", course_id)
		if typeof(ov_v) == TYPE_DICTIONARY:
			var ov: Dictionary = ov_v as Dictionary
			course_mult = float(ov.get(key, 1.0))

	var twist_mult: float = 1.0
	if not active_twist_id.is_empty() and TWIST_CATALOG.has(active_twist_id):
		var twist: Dictionary = TWIST_CATALOG[active_twist_id] as Dictionary
		if twist.has(key):
			twist_mult = float(twist.get(key, 1.0))

	return clampf(course_mult * twist_mult, 0.25, 3.0)


func _get_pruned_hit_history(victim_id: String, now_sec: float) -> Array[Dictionary]:
	var pruned: Array[Dictionary] = []
	var raw_v: Variant = _victim_hit_history.get(victim_id, [])
	if typeof(raw_v) == TYPE_ARRAY:
		var raw_arr: Array = raw_v as Array
		for ev_v: Variant in raw_arr:
			if typeof(ev_v) == TYPE_DICTIONARY:
				var ev: Dictionary = ev_v as Dictionary
				var t: float = float(ev.get("time", -999.0))
				if (now_sec - t) >= 0.0 and (now_sec - t) <= COMBO_WINDOW_SEC:
					pruned.append(ev)
	_victim_hit_history[victim_id] = pruned
	return pruned


func _commit_takedown_state(victim_id: String, now_sec: float) -> void:
	_victim_last_takedown_time[victim_id] = now_sec
	_victim_hit_history.erase(victim_id)
	_victim_last_shove.erase(victim_id)


func _apply_score_delta(player_id: String, delta: int, is_placement: bool) -> int:
	if not _player_index_by_id.has(player_id):
		return 0
	var idx: int = int(_player_index_by_id.get(player_id, -1))
	if idx < 0:
		return 0
	var p: Dictionary = players[idx]
	var old_score: int = int(p.get("score", 0))
	var new_score: int = maxi(0, old_score + delta)
	var actual_delta: int = new_score - old_score
	p["score"] = new_score
	p["heat_score"] = maxi(0, int(p.get("heat_score", 0)) + actual_delta)
	if is_placement:
		p["heat_placement_pts"] = int(p.get("heat_placement_pts", 0)) + actual_delta
	else:
		p["heat_takedown_pts"] = int(p.get("heat_takedown_pts", 0)) + actual_delta
	players[idx] = p
	return actual_delta


func _get_player_name(player_id: String) -> String:
	if not _player_index_by_id.has(player_id):
		return player_id
	var idx: int = int(_player_index_by_id.get(player_id, -1))
	if idx < 0 or idx >= players.size():
		return player_id
	return str(players[idx].get("name", player_id))


func _get_trap_short_name(trap_id: String) -> String:
	if TRAP_CATALOG.has(trap_id):
		var td: Dictionary = TRAP_CATALOG[trap_id] as Dictionary
		return _loc(str(td.get("short_key", trap_id)))
	return trap_id


func _record_feed(ev: Dictionary) -> void:
	takedown_feed.append(ev.duplicate(true))
	while takedown_feed.size() > 24:
		takedown_feed.pop_front()


func _pick_random_twist() -> String:
	if TWIST_ORDER.is_empty():
		return ""
	var idx: int = _rng.randi_range(0, TWIST_ORDER.size() - 1)
	return TWIST_ORDER[idx]


func _pick_best_player(is_better: Callable) -> Dictionary:
	var best: Dictionary = players[0]
	for i: int in range(1, players.size()):
		var cand: Dictionary = players[i]
		if bool(is_better.call(cand, best)):
			best = cand
	return best


func _make_award(award_id: String, player_data: Dictionary, value: int, earned: bool) -> Dictionary:
	return {
		"id": award_id,
		"title_key": award_id,
		"desc_key": "%s.desc" % award_id,
		"player_id": str(player_data.get("id", "")),
		"player_name": str(player_data.get("name", "")),
		"color_hex": str(player_data.get("color_hex", "#FF4F87")),
		"value": value,
		"earned": earned,
	}
