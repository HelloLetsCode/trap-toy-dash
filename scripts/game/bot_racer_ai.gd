class_name BotRacerAI
extends RefCounted
## Lightweight AI controller for racing Block-Zodiac bots and smart PREP trap placement.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _lane_bias: float = 0.0
var _decision_timer: float = 0.0
var _jump_cooldown: float = 0.0
var _dive_cooldown: float = 0.0
var _shove_cooldown: float = 0.0
var _skill_mult: float = 1.0


func _init(seed_offset: int = 0) -> void:
	_rng.seed = 9001 + seed_offset * 137
	_lane_bias = _rng.randf_range(-2.6, 2.6)
	_skill_mult = _rng.randf_range(0.86, 1.02)
	_jump_cooldown = _rng.randf_range(0.2, 0.7)
	_dive_cooldown = _rng.randf_range(1.2, 3.0)
	_shove_cooldown = _rng.randf_range(1.0, 2.8)


func update_racer(racer: ToyRacer3D, delta: float, all_racers: Array) -> void:
	if racer == null or racer.is_respawning or racer.race_finished:
		if racer != null:
			racer.move_wish = Vector3.ZERO
		return

	_decision_timer -= delta
	_jump_cooldown = maxf(0.0, _jump_cooldown - delta)
	_dive_cooldown = maxf(0.0, _dive_cooldown - delta)
	_shove_cooldown = maxf(0.0, _shove_cooldown - delta)

	var pos: Vector3 = racer.global_position
	if _decision_timer <= 0.0:
		_decision_timer = _rng.randf_range(0.65, 1.4)
		_lane_bias = clampf(_lane_bias + _rng.randf_range(-1.4, 1.4), -3.1, 3.1)

	var target_x: float = _lane_bias
	var want_jump: bool = false

	# Sector 1: Sweeper Arena (avoid exact hub center & hop approaching arms)
	if pos.z <= -8.0 and pos.z >= -34.0:
		if absf(pos.z + 16.0) < 3.6 or absf(pos.z + 28.0) < 3.6:
			if absf(target_x) < 1.1:
				target_x = 1.9 if pos.x >= 0.0 else -1.9
			if _jump_cooldown <= 0.0 and racer.is_on_floor():
				want_jump = true
				_jump_cooldown = _rng.randf_range(0.85, 1.45)

	# Sector 2: Seesaw Bridge (pick left or right yellow plank strictly!)
	elif pos.z < -34.0 and pos.z >= -61.5:
		target_x = -2.25 if pos.x < 0.0 else 2.25
		if absf(pos.z + 48.0) < 1.2:
			target_x = -2.25 if _lane_bias < 0.0 else 2.25

	# Sector 3: Pusher Corridor (weave & jump occasionally)
	elif pos.z < -67.0 and pos.z >= -97.0:
		if _jump_cooldown <= 0.0 and racer.is_on_floor() and _rng.randf() < 0.03:
			want_jump = true
			_jump_cooldown = _rng.randf_range(1.2, 2.2)
		if absf(pos.z + 74.0) < 2.2 or absf(pos.z + 84.0) < 2.2 or absf(pos.z + 94.0) < 2.2:
			target_x = clampf(sin(pos.z * 0.4 + _lane_bias) * 3.1, -3.2, 3.2)

	# Sector 4: Bouncy Bumper Plaza (dodge pillars)
	elif pos.z < -103.0 and pos.z >= -125.0:
		var bumpers: Array[Vector3] = [
			Vector3(-2.8, 0.0, -108.0),
			Vector3(2.8, 0.0, -108.0),
			Vector3(0.0, 0.0, -114.0),
			Vector3(-2.8, 0.0, -120.0),
			Vector3(2.8, 0.0, -120.0),
		]
		for bp: Vector3 in bumpers:
			var dz: float = pos.z - bp.z
			if dz > 0.2 and dz < 4.2 and absf(pos.x - bp.x) < 1.45:
				target_x = bp.x + (1.9 if pos.x >= bp.x else -1.9)
				target_x = clampf(target_x, -3.6, 3.6)

	# Sector 5: Launch Ramp & Finish Sprint
	elif pos.z < -125.0:
		target_x = clampf(_lane_bias * 0.4, -1.8, 1.8)

	var target: Vector3 = Vector3(target_x, pos.y, pos.z - 6.0)
	var wish: Vector3 = (target - pos)
	wish.y = 0.0
	if wish.length_squared() > 0.001:
		wish = wish.normalized() * _skill_mult
	else:
		wish = Vector3(0.0, 0.0, -1.0) * _skill_mult

	racer.move_wish = wish
	if want_jump:
		racer.jump_just_pressed = true

	# Occasional playful dive on straightaways
	if _dive_cooldown <= 0.0 and racer.is_on_floor() and pos.z < -10.0 and pos.z > -134.0:
		if absf(pos.z + 48.0) > 8.0 and _rng.randf() < 0.015:
			racer.dive_just_pressed = true
			_dive_cooldown = _rng.randf_range(3.2, 6.0)

	# Opportunistic shove when close behind a rival
	if _shove_cooldown <= 0.0 and racer.is_on_floor():
		for other_v: Variant in all_racers:
			var other: ToyRacer3D = other_v as ToyRacer3D
			if other == null or other == racer or other.is_respawning or other.race_finished:
				continue
			var dist: float = racer.global_position.distance_to(other.global_position)
			if dist <= 1.55 and other.global_position.z < racer.global_position.z + 0.4:
				racer.shove_just_pressed = true
				_shove_cooldown = _rng.randf_range(2.6, 5.2)
				break


func pick_trap_placement(course: CourseSkyDash, preferred_trap_id: String = "") -> Dictionary:
	if course == null or course.sockets.is_empty():
		return {}

	var trap_ids: Array[String] = [
		"spring_flipper", "ice_slip", "turbo_boost",
		"boxing_wall", "wind_turbine", "pendulum_mallet",
	]
	var ms: Node = course.get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("get_trap_ids"):
		var raw_ids: Array = ms.call("get_trap_ids") as Array
		if not raw_ids.is_empty():
			trap_ids.clear()
			for rv: Variant in raw_ids:
				trap_ids.append(str(rv))

	var chosen_trap: String = preferred_trap_id
	if chosen_trap.is_empty() or not trap_ids.has(chosen_trap):
		chosen_trap = trap_ids[_rng.randi_range(0, trap_ids.size() - 1)]

	var candidate_traps: Array[String] = [chosen_trap]
	for t: String in trap_ids:
		if not candidate_traps.has(t):
			candidate_traps.append(t)

	for tid: String in candidate_traps:
		var best_list: Array[Dictionary] = []
		for sock: Dictionary in course.sockets:
			var sid: String = str(sock.get("id", ""))
			var vres: Dictionary = course.validate_socket_placement(sid, tid)
			if not bool(vres.get("ok", false)):
				continue
			var score: float = _score_socket_for_trap(sock, tid)
			best_list.append({"socket": sock, "score": score})

		if not best_list.is_empty():
			best_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a.get("score", 0.0)) > float(b.get("score", 0.0))
			)
			var pick_pool: int = mini(4, best_list.size())
			var chosen: Dictionary = best_list[_rng.randi_range(0, pick_pool - 1)]
			var csock: Dictionary = chosen.get("socket", {}) as Dictionary
			var surf: String = str(csock.get("surface", "floor"))
			var rot_steps: int = 0
			if surf == "floor":
				if tid == "turbo_boost":
					rot_steps = 0 if _rng.randf() < 0.7 else (_rng.randi_range(0, 3))
				else:
					rot_steps = _rng.randi_range(0, 3)
			elif surf == "overhead":
				rot_steps = 0 if _rng.randf() < 0.65 else 1
			return {
				"trap_id": tid,
				"socket_id": str(csock.get("id", "")),
				"rot_steps": rot_steps,
			}

	return {}


func _score_socket_for_trap(sock: Dictionary, tid: String) -> float:
	var pos: Vector3 = sock.get("position", Vector3.ZERO) as Vector3
	var sec: int = int(sock.get("sector", 0))
	var s: float = _rng.randf_range(0.0, 2.5)
	if sec == 1:
		s += 3.0 # Pusher corridor is prime trap territory!
	elif sec == 0:
		s += 2.0
	else:
		s += 1.6
	if tid == "spring_flipper" or tid == "ice_slip":
		if absf(pos.x) <= 2.2:
			s += 2.0
	elif tid == "turbo_boost":
		if absf(pos.x) >= 1.8:
			s += 1.2
	elif tid == "pendulum_mallet":
		if absf(pos.x) < 0.5:
			s += 2.4
	return s
