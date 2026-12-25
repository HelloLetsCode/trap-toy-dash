class_name SurfaceTrap3D
extends Node3D
## Surface-snap 3D trap supporting floor, wall, and overhead mounts,
## electric-cyan/red OMD hologram blueprint mode with thrust arrow + 90-deg rotation ring,
## owner rivets, live telegraphs, and deterministic capture pose support.

signal trap_triggered(trap: SurfaceTrap3D, racer: Node3D)

const TRAP_MODEL_DIR: String = "res://assets/models/traps"

static var _cached_scenes: Dictionary = {}
static var _cached_ao_mats: Dictionary = {}

var instance_id: String = ""
var trap_id: String = "spring_flipper"
var owner_id: String = ""
var owner_color: Color = Color("#FF4F87")
var surface: String = "floor"
var socket_id: String = ""
var sector_idx: int = 0
var rot_steps: int = 0
var is_blueprint: bool = false
var blueprint_valid: bool = true

var _surface_normal: Vector3 = Vector3.UP
var _base_basis: Basis = Basis.IDENTITY
var _model_root: Node3D = null
var _flipper_plate: Node3D = null
var _scissor_spring: Node3D = null
var _glove_head: Node3D = null
var _fan_blades: Node3D = null
var _pendulum_arm: Node3D = null
var _owner_badge_group: Node3D = null
var _blueprint_fx_root: Node3D = null
var _blueprint_arrow: Node3D = null
var _blueprint_ring: Node3D = null
var _blueprint_mat: StandardMaterial3D = null
var _blueprint_glow_mat: StandardMaterial3D = null
var _blueprint_ring_mat: StandardMaterial3D = null
var _danger_strip_mesh: MeshInstance3D = null
var _danger_strip_mat: StandardMaterial3D = null
var _wind_ribbons: Array[MeshInstance3D] = []
var _orig_materials: Dictionary = {}

var _cooldown_timer: float = 0.0
var _spring_state: int = 0 # 0=idle, 1=tremor, 2=flipped, 3=reset
var _spring_timer: float = 0.0
var _spring_pending_racer: Node3D = null

var _box_state: int = 0 # 0=idle, 1=pullback, 2=punch_out, 3=retract
var _box_timer: float = 0.0
var _box_hit_ids: Dictionary = {}

var _wind_phase: float = 0.0
var _wind_blowing: bool = true
var _pendulum_phase: float = 0.0
var _pendulum_hit_cooldowns: Dictionary = {}
var _turbo_cooldowns: Dictionary = {}
var _anim_clock: float = 0.0
var _blueprint_base_pos: Vector3 = Vector3.ZERO
var _capture_lock: bool = false
var _wind_audio_cooldown: float = 0.0
var _mallet_audio_sign: int = 1


func setup(
	new_trap_id: String,
	new_surface: String,
	normal: Vector3,
	steps: int,
	new_owner_id: String = "",
	new_owner_color: Color = Color("#FF4F87"),
	new_instance_id: String = "",
	new_socket_id: String = "",
	new_sector: int = 0
) -> void:
	trap_id = new_trap_id
	surface = new_surface
	_surface_normal = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	rot_steps = posmod(steps, 4)
	owner_id = new_owner_id
	owner_color = new_owner_color
	instance_id = new_instance_id
	socket_id = new_socket_id
	sector_idx = new_sector

	_compute_orientation()
	if is_node_ready():
		_rebuild_visuals()


func _ready() -> void:
	_compute_orientation()
	_rebuild_visuals()


func _compute_orientation() -> void:
	if surface == "wall":
		# Wall GLBs sit back at Z=0, punch/blow forward along local +Z
		var fwd_n: Vector3 = Vector3(_surface_normal.x, 0.0, _surface_normal.z)
		if fwd_n.length_squared() < 0.001:
			fwd_n = Vector3.RIGHT
		fwd_n = fwd_n.normalized()
		var yaw: float = atan2(fwd_n.x, fwd_n.z)
		_base_basis = Basis(Vector3.UP, yaw)
		basis = _base_basis * Basis(Vector3.BACK, float(rot_steps) * PI * 0.5)
	elif surface == "overhead":
		# Overhead GLB top mount at Y=0, hangs down along -Y, swings along +-Z
		_base_basis = Basis.IDENTITY
		basis = Basis(Vector3.UP, float(rot_steps) * PI * 0.5)
	else:
		# Floor GLBs sit minY=0, chevrons point local -Z
		_base_basis = Basis.IDENTITY
		basis = Basis(Vector3.UP, float(rot_steps) * PI * 0.5)


func get_thrust_direction() -> Vector3:
	if surface == "wall":
		return (global_basis * Vector3(0.0, 0.0, 1.0)).normalized()
	elif surface == "overhead":
		return (global_basis * Vector3(0.0, 0.0, -1.0)).normalized()
	else:
		return (global_basis * Vector3(0.0, 0.0, -1.0)).normalized()


func set_rotation_steps(steps: int) -> void:
	rot_steps = posmod(steps, 4)
	_compute_orientation()
	_update_blueprint_indicator_transform()


func _rebuild_visuals() -> void:
	for child: Node in get_children():
		child.queue_free()

	_orig_materials.clear()
	_wind_ribbons.clear()
	_flipper_plate = null
	_scissor_spring = null
	_glove_head = null
	_fan_blades = null
	_pendulum_arm = null
	_owner_badge_group = null
	_blueprint_fx_root = null
	_blueprint_arrow = null
	_blueprint_ring = null
	_danger_strip_mesh = null

	var scene: PackedScene = _load_trap_scene(trap_id)
	if scene != null:
		_model_root = scene.instantiate() as Node3D
		_model_root.name = "TrapModel"
		add_child(_model_root)
		_flipper_plate = _find_node3d(_model_root, "FlipperPlate")
		_scissor_spring = _find_node3d(_model_root, "ScissorSpring")
		_glove_head = _find_node3d(_model_root, "GloveHead")
		_fan_blades = _find_node3d(_model_root, "FanBlades")
		_pendulum_arm = _find_node3d(_model_root, "PendulumArm")
	else:
		var fb: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(1.6, 0.3, 1.6)
		fb.mesh = bm
		add_child(fb)
		_model_root = fb

	_cache_original_materials(_model_root)
	_build_owner_rivets()
	_build_telegraphs_and_fx()
	_build_blueprint_indicators()

	if is_blueprint:
		set_blueprint_mode(true, blueprint_valid)
	else:
		set_blueprint_mode(false, true)


func _build_owner_rivets() -> void:
	if owner_id.is_empty() or owner_id == "workshop":
		return
	_owner_badge_group = Node3D.new()
	_owner_badge_group.name = "OwnerRivets"
	add_child(_owner_badge_group)

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.albedo_color = Color("#182B49")
	ring_mat.roughness = 0.35

	var dot_mat: StandardMaterial3D = StandardMaterial3D.new()
	dot_mat.albedo_color = owner_color
	dot_mat.emission_enabled = true
	dot_mat.emission = owner_color
	dot_mat.emission_energy_multiplier = 0.25
	dot_mat.roughness = 0.25

	var rim_mesh: CylinderMesh = CylinderMesh.new()
	rim_mesh.top_radius = 0.145
	rim_mesh.bottom_radius = 0.145
	rim_mesh.height = 0.045
	rim_mesh.radial_segments = 16

	var dot_mesh: CylinderMesh = CylinderMesh.new()
	dot_mesh.top_radius = 0.105
	dot_mesh.bottom_radius = 0.105
	dot_mesh.height = 0.055
	dot_mesh.radial_segments = 16

	var badge_node: Node3D = Node3D.new()
	var rim_mi: MeshInstance3D = MeshInstance3D.new()
	rim_mi.mesh = rim_mesh
	rim_mi.material_override = ring_mat
	var dot_mi: MeshInstance3D = MeshInstance3D.new()
	dot_mi.mesh = dot_mesh
	dot_mi.material_override = dot_mat
	badge_node.add_child(rim_mi)
	badge_node.add_child(dot_mi)

	if surface == "wall":
		badge_node.position = Vector3(0.66, 0.66, 0.14)
		badge_node.rotation.x = PI * 0.5
	elif surface == "overhead":
		badge_node.position = Vector3(0.56, -0.10, 0.42)
	else:
		badge_node.position = Vector3(0.68, 0.21, 0.68)
	_owner_badge_group.add_child(badge_node)


func _build_telegraphs_and_fx() -> void:
	if trap_id == "boxing_wall":
		_danger_strip_mat = StandardMaterial3D.new()
		_danger_strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_danger_strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_danger_strip_mat.albedo_color = Color(1.0, 0.23, 0.19, 0.0)
		_danger_strip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_danger_strip_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_danger_strip_mat.render_priority = 3

		_danger_strip_mesh = MeshInstance3D.new()
		_danger_strip_mesh.name = "BoxingDangerStrip"
		var strip: PlaneMesh = PlaneMesh.new()
		strip.size = Vector2(1.55, 3.35)
		_danger_strip_mesh.mesh = strip
		_danger_strip_mesh.material_override = _danger_strip_mat
		_danger_strip_mesh.position = Vector3(0.0, -0.96, 1.85)
		_danger_strip_mesh.top_level = true
		_danger_strip_mesh.visible = false
		_danger_strip_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_danger_strip_mesh)
		_sync_boxing_strip_transform()

	elif trap_id == "pendulum_mallet":
		_danger_strip_mat = StandardMaterial3D.new()
		_danger_strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_danger_strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_danger_strip_mat.albedo_color = Color(1.0, 0.26, 0.22, 0.34)
		_danger_strip_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_danger_strip_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_danger_strip_mat.render_priority = 3

		_danger_strip_mesh = MeshInstance3D.new()
		_danger_strip_mesh.name = "PendulumDangerArc"
		var arc_plane: PlaneMesh = PlaneMesh.new()
		arc_plane.size = Vector2(1.75, 5.4)
		_danger_strip_mesh.mesh = arc_plane
		_danger_strip_mesh.material_override = _danger_strip_mat
		# Positioned right above floor (beam underside Y=4.50 -> floor at local Y=-4.47)
		_danger_strip_mesh.position = Vector3(0.0, -4.465, 0.0)
		_danger_strip_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_danger_strip_mesh)

	elif trap_id == "wind_turbine":
		var ribbon_mesh: BoxMesh = BoxMesh.new()
		ribbon_mesh.size = Vector3(0.16, 0.06, 1.25)
		var rmat: StandardMaterial3D = StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = Color(0.14, 0.82, 1.0, 0.72)
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		for i: int in range(6):
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = ribbon_mesh
			mi.material_override = rmat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ang: float = TAU * float(i) / 6.0
			mi.position = Vector3(cos(ang) * 0.44, sin(ang) * 0.44, 1.2 + float(i) * 0.72)
			add_child(mi)
			_wind_ribbons.append(mi)


func _build_blueprint_indicators() -> void:
	_blueprint_mat = StandardMaterial3D.new()
	_blueprint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_blueprint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blueprint_mat.albedo_color = Color(0.06, 0.78, 0.95, 0.62)
	_blueprint_mat.roughness = 0.28
	_blueprint_mat.emission_enabled = true
	_blueprint_mat.emission = Color(0.0, 0.84, 1.0)
	_blueprint_mat.emission_energy_multiplier = 0.38
	_blueprint_mat.rim_enabled = true
	_blueprint_mat.rim = 0.80
	_blueprint_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blueprint_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_blueprint_mat.render_priority = 4

	_blueprint_glow_mat = StandardMaterial3D.new()
	_blueprint_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blueprint_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blueprint_glow_mat.albedo_color = Color(0.0, 0.94, 1.0, 0.92)
	_blueprint_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blueprint_glow_mat.no_depth_test = false
	_blueprint_glow_mat.render_priority = 5

	_blueprint_ring_mat = StandardMaterial3D.new()
	_blueprint_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blueprint_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blueprint_ring_mat.albedo_color = Color(0.35, 0.98, 1.0, 0.88)
	_blueprint_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blueprint_ring_mat.render_priority = 5

	_blueprint_fx_root = Node3D.new()
	_blueprint_fx_root.name = "BlueprintFx"
	add_child(_blueprint_fx_root)

	# Crisp directional thrust arrow
	_blueprint_arrow = Node3D.new()
	_blueprint_arrow.name = "ThrustArrow"
	var shaft: MeshInstance3D = MeshInstance3D.new()
	var sm: BoxMesh = BoxMesh.new()
	sm.size = Vector3(0.24, 0.08, 1.05)
	shaft.mesh = sm
	shaft.material_override = _blueprint_glow_mat
	shaft.position = Vector3(0.0, 0.0, -0.25)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blueprint_arrow.add_child(shaft)

	var head: MeshInstance3D = MeshInstance3D.new()
	var hm: PrismMesh = PrismMesh.new()
	hm.size = Vector3(0.68, 0.62, 0.10)
	head.mesh = hm
	head.material_override = _blueprint_glow_mat
	head.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	head.position = Vector3(0.0, 0.0, -1.04)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blueprint_arrow.add_child(head)
	_blueprint_fx_root.add_child(_blueprint_arrow)

	# Curved 90-degree rotation indicator arc + arrowhead
	_blueprint_ring = Node3D.new()
	_blueprint_ring.name = "RotateRing"
	var seg_mesh: BoxMesh = BoxMesh.new()
	seg_mesh.size = Vector3(0.22, 0.06, 0.07)
	var radius: float = 1.24
	for i: int in range(18):
		var frac: float = float(i) / 18.0
		var ang: float = lerpf(-0.35, 1.95, frac)
		var seg: MeshInstance3D = MeshInstance3D.new()
		seg.mesh = seg_mesh
		seg.material_override = _blueprint_ring_mat
		seg.position = Vector3(cos(ang) * radius, 0.0, sin(ang) * radius)
		seg.rotation.y = -ang
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_blueprint_ring.add_child(seg)
	var tip: MeshInstance3D = MeshInstance3D.new()
	var tip_m: PrismMesh = PrismMesh.new()
	tip_m.size = Vector3(0.28, 0.30, 0.07)
	tip.mesh = tip_m
	tip.material_override = _blueprint_ring_mat
	var end_ang: float = 2.02
	tip.position = Vector3(cos(end_ang) * radius, 0.0, sin(end_ang) * radius)
	tip.rotation = Vector3(PI * 0.5, -end_ang + PI * 0.5, 0.0)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blueprint_ring.add_child(tip)
	_blueprint_fx_root.add_child(_blueprint_ring)

	# Grounded glowing border frame outline matching 2m x 2m snap cell
	var frame_root: Node3D = Node3D.new()
	var bar_h: BoxMesh = BoxMesh.new()
	bar_h.size = Vector3(1.96, 0.055, 0.085)
	var bar_v: BoxMesh = BoxMesh.new()
	bar_v.size = Vector3(0.085, 0.055, 1.96)
	var positions: Array[Vector3] = [
		Vector3(0.0, 0.04, -0.94),
		Vector3(0.0, 0.04, 0.94),
		Vector3(-0.94, 0.04, 0.0),
		Vector3(0.94, 0.04, 0.0),
	]
	for idx: int in range(4):
		var bmi: MeshInstance3D = MeshInstance3D.new()
		bmi.mesh = bar_h if idx < 2 else bar_v
		bmi.material_override = _blueprint_glow_mat
		bmi.position = positions[idx]
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame_root.add_child(bmi)
	if surface == "wall":
		frame_root.rotation.x = PI * 0.5
		frame_root.position = Vector3(0.0, 0.0, 0.04)
	elif surface == "overhead":
		frame_root.position = Vector3(0.0, -0.06, 0.0)
	_blueprint_fx_root.add_child(frame_root)

	_update_blueprint_indicator_transform()


func _update_blueprint_indicator_transform() -> void:
	if _blueprint_arrow == null or _blueprint_ring == null:
		return
	if surface == "wall":
		_blueprint_arrow.position = Vector3(0.0, 0.0, 1.48)
		_blueprint_arrow.rotation = Vector3(0.0, PI, 0.0)
		_blueprint_ring.position = Vector3(0.0, 0.0, 0.25)
		_blueprint_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_blueprint_ring.scale = Vector3.ONE * 0.90
	elif surface == "overhead":
		_blueprint_arrow.position = Vector3(0.0, -2.8, 0.0)
		_blueprint_arrow.rotation = Vector3.ZERO
		_blueprint_ring.position = Vector3(0.0, -0.35, 0.0)
		_blueprint_ring.rotation = Vector3.ZERO
		_blueprint_ring.scale = Vector3.ONE
	else:
		_blueprint_arrow.position = Vector3(0.0, 0.62, -0.15)
		_blueprint_arrow.rotation = Vector3.ZERO
		_blueprint_ring.position = Vector3(0.0, 0.42, 0.0)
		_blueprint_ring.rotation = Vector3.ZERO
		_blueprint_ring.scale = Vector3.ONE


func set_blueprint_mode(active: bool, valid: bool = true) -> void:
	is_blueprint = active
	blueprint_valid = valid

	if _blueprint_fx_root != null:
		_blueprint_fx_root.visible = active
	if _owner_badge_group != null:
		_owner_badge_group.visible = not active
	if _danger_strip_mesh != null:
		_danger_strip_mesh.visible = (not active) and (trap_id == "pendulum_mallet")
	for rib: MeshInstance3D in _wind_ribbons:
		rib.visible = (not active) and _wind_blowing

	if active:
		_blueprint_base_pos = position
		var body_col: Color = Color(0.06, 0.78, 0.95, 0.62) if valid else Color(0.95, 0.22, 0.18, 0.64)
		var em_col: Color = Color(0.0, 0.84, 1.0) if valid else Color(1.0, 0.22, 0.18)
		var glow_col: Color = Color(0.0, 0.86, 0.98, 0.94) if valid else Color(1.0, 0.26, 0.20, 0.95)
		var ring_col: Color = Color(0.28, 0.92, 1.0, 0.90) if valid else Color(1.0, 0.42, 0.35, 0.90)
		if _blueprint_mat != null:
			_blueprint_mat.albedo_color = body_col
			_blueprint_mat.emission = em_col
		if _blueprint_glow_mat != null:
			_blueprint_glow_mat.albedo_color = glow_col
		if _blueprint_ring_mat != null:
			_blueprint_ring_mat.albedo_color = ring_col
		_apply_material_override_recursive(_model_root, _blueprint_mat)
		_set_shadow_casting_recursive(_model_root, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		_restore_original_materials(_model_root)
		_set_shadow_casting_recursive(_model_root, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


func set_capture_anim(phase_val: float) -> void:
	_capture_lock = true
	var p: float = clampf(phase_val, 0.0, 1.0)
	match trap_id:
		"spring_flipper":
			if _flipper_plate != null:
				_flipper_plate.rotation.x = p * 0.95
		"boxing_wall":
			if _scissor_spring != null:
				_scissor_spring.scale.z = lerpf(1.0, 3.2, p)
			if _glove_head != null:
				_glove_head.position.z = lerpf(0.60, 2.25, p)
			if _danger_strip_mesh != null and _danger_strip_mat != null:
				_sync_boxing_strip_transform()
				_danger_strip_mesh.visible = p > 0.05
				_danger_strip_mat.albedo_color = Color(1.0, 0.23, 0.19, 0.45 * p)
		"wind_turbine":
			if _fan_blades != null:
				_fan_blades.rotation.z = p * TAU * 1.5
			for i: int in range(_wind_ribbons.size()):
				var rib: MeshInstance3D = _wind_ribbons[i]
				rib.visible = true
				rib.position.z = 0.85 + fmod(p * 3.0 + float(i) * 0.65, 3.8)
		"pendulum_mallet":
			if _pendulum_arm != null:
				_pendulum_arm.rotation.x = sin((p - 0.5) * PI) * 0.82
			if _danger_strip_mesh != null and _danger_strip_mat != null:
				_danger_strip_mesh.visible = true
				_danger_strip_mat.albedo_color = Color(1.0, 0.26, 0.22, 0.44)


func _process(delta: float) -> void:
	_anim_clock += delta
	if is_blueprint:
		if _blueprint_ring != null:
			_blueprint_ring.rotation.y = sin(_anim_clock * 2.2) * 0.14 if surface != "wall" else 0.0
			if surface == "wall":
				_blueprint_ring.rotation.z = sin(_anim_clock * 2.2) * 0.14
		if _blueprint_arrow != null:
			var pulse: float = sin(_anim_clock * 5.0) * 0.10
			if surface == "wall":
				_blueprint_arrow.position.z = 1.48 + pulse
			elif surface == "overhead":
				_blueprint_arrow.position.y = -2.8 + pulse * 0.5
			else:
				_blueprint_arrow.position.y = 0.62 + pulse * 0.6
		if _model_root != null:
			if not blueprint_valid:
				_model_root.position.x = sin(_anim_clock * 36.0) * 0.06
			else:
				_model_root.position.x = 0.0
		return

	if _capture_lock:
		return

	var speed_mult: float = _get_ms_mult("get_effective_hazard_speed_mult")

	if trap_id == "wind_turbine":
		_update_wind_visuals(delta, speed_mult)
	elif trap_id == "pendulum_mallet":
		_update_pendulum_visuals(delta, speed_mult)
	elif trap_id == "spring_flipper":
		_update_spring_anim(delta)
	elif trap_id == "boxing_wall":
		_update_boxing_anim(delta)


func tick_live_racers(delta: float, racers: Array, race_time_sec: float, play_audio: bool = true) -> void:
	if is_blueprint or _capture_lock:
		return
	var cd_mult: float = _get_ms_mult("get_effective_cooldown_mult")
	var kb_mult: float = _get_ms_mult("get_effective_knockback_mult")
	var speed_mult: float = _get_ms_mult("get_effective_hazard_speed_mult")

	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)
	if _wind_audio_cooldown > 0.0:
		_wind_audio_cooldown = maxf(0.0, _wind_audio_cooldown - delta)

	for key_v: Variant in _turbo_cooldowns.keys():
		var rem: float = float(_turbo_cooldowns.get(key_v, 0.0)) - delta
		if rem <= 0.0:
			_turbo_cooldowns.erase(key_v)
		else:
			_turbo_cooldowns[key_v] = rem
	for key_v: Variant in _pendulum_hit_cooldowns.keys():
		var rem2: float = float(_pendulum_hit_cooldowns.get(key_v, 0.0)) - delta
		if rem2 <= 0.0:
			_pendulum_hit_cooldowns.erase(key_v)
		else:
			_pendulum_hit_cooldowns[key_v] = rem2

	match trap_id:
		"spring_flipper":
			_check_spring_flipper(racers, kb_mult, cd_mult, race_time_sec, play_audio)
		"ice_slip":
			_check_ice_slip(racers, race_time_sec)
		"turbo_boost":
			_check_turbo_boost(racers, race_time_sec, play_audio)
		"boxing_wall":
			_check_boxing_wall(racers, kb_mult, cd_mult, speed_mult, race_time_sec, play_audio)
		"wind_turbine":
			_check_wind_turbine(racers, kb_mult, race_time_sec, play_audio)
		"pendulum_mallet":
			_check_pendulum_mallet(racers, kb_mult, race_time_sec, play_audio)


func _check_spring_flipper(racers: Array, kb_mult: float, cd_mult: float, race_time_sec: float, play_audio: bool) -> void:
	if _spring_state != 0 or _cooldown_timer > 0.0:
		return
	var trap_pos: Vector3 = global_position
	for r_v: Variant in racers:
		var racer: ToyRacer3D = r_v as ToyRacer3D
		if racer == null or racer.is_respawning or racer.race_finished:
			continue
		var d: Vector3 = racer.global_position - trap_pos
		if absf(d.x) < 0.96 and absf(d.z) < 0.96 and d.y >= -0.25 and d.y <= 1.25:
			_spring_state = 1
			_spring_timer = 0.25
			_spring_pending_racer = racer
			_cooldown_timer = 4.5 * cd_mult
			_pending_launch_meta(kb_mult, race_time_sec, play_audio)
			return


var _spring_kb_mult: float = 1.0
var _spring_hit_time: float = 0.0
var _spring_play_audio: bool = true


func _pending_launch_meta(kb_mult: float, race_time_sec: float, play_audio: bool) -> void:
	_spring_kb_mult = kb_mult
	_spring_hit_time = race_time_sec
	_spring_play_audio = play_audio


func _update_spring_anim(delta: float) -> void:
	if _flipper_plate == null:
		return
	if _spring_state == 1:
		_spring_timer -= delta
		_flipper_plate.rotation.x = sin(_anim_clock * 58.0) * 0.08
		if _spring_timer <= 0.0:
			_spring_state = 2
			_spring_timer = 0.28
			_fire_spring_launch()
	elif _spring_state == 2:
		_spring_timer -= delta
		_flipper_plate.rotation.x = lerpf(_flipper_plate.rotation.x, 0.95, clampf(delta * 20.0, 0.0, 1.0))
		if _spring_timer <= 0.0:
			_spring_state = 3
	elif _spring_state == 3:
		_flipper_plate.rotation.x = lerpf(_flipper_plate.rotation.x, 0.0, clampf(delta * 7.5, 0.0, 1.0))
		if absf(_flipper_plate.rotation.x) < 0.01:
			_flipper_plate.rotation.x = 0.0
			_spring_state = 0


func _fire_spring_launch() -> void:
	if _spring_play_audio:
		var af: Node = get_node_or_null("/root/AudioFoley")
		if af != null and af.has_method("play_spring_boing"):
			af.call("play_spring_boing")

	var launch_dir: Vector3 = get_thrust_direction()
	var impulse: Vector3 = Vector3(launch_dir.x * 10.5, 12.5, launch_dir.z * 10.5) * _spring_kb_mult
	impulse.y = clampf(impulse.y, 11.0, 18.5)
	if _spring_pending_racer != null and is_instance_valid(_spring_pending_racer):
		var target: ToyRacer3D = _spring_pending_racer as ToyRacer3D
		if target != null and not target.is_respawning:
			var dist: Vector3 = target.global_position - global_position
			if absf(dist.x) < 1.35 and absf(dist.z) < 1.35 and dist.y >= -0.4 and dist.y <= 1.8:
				target.apply_knockback(impulse, 0.42, true)
				_record_hit(target.player_id, _spring_hit_time)
				trap_triggered.emit(self, target)
	_spring_pending_racer = null


func _check_ice_slip(racers: Array, race_time_sec: float) -> void:
	var trap_pos: Vector3 = global_position
	var glide_dir: Vector3 = get_thrust_direction()
	for r_v: Variant in racers:
		var racer: ToyRacer3D = r_v as ToyRacer3D
		if racer == null or racer.is_respawning or racer.race_finished:
			continue
		var d: Vector3 = racer.global_position - trap_pos
		if absf(d.x) < 0.98 and absf(d.z) < 0.98 and d.y >= -0.25 and d.y <= 0.95:
			racer.on_ice_surface = true
			racer.ice_push_dir = glide_dir
			if not _turbo_cooldowns.has(racer.player_id):
				_turbo_cooldowns[racer.player_id] = 1.1
				_record_hit(racer.player_id, race_time_sec)


func _check_turbo_boost(racers: Array, race_time_sec: float, play_audio: bool) -> void:
	var trap_pos: Vector3 = global_position
	var boost_dir: Vector3 = get_thrust_direction()
	for r_v: Variant in racers:
		var racer: ToyRacer3D = r_v as ToyRacer3D
		if racer == null or racer.is_respawning or racer.race_finished:
			continue
		var d: Vector3 = racer.global_position - trap_pos
		if absf(d.x) < 0.96 and absf(d.z) < 0.96 and d.y >= -0.25 and d.y <= 1.15:
			if not _turbo_cooldowns.has(racer.player_id):
				_turbo_cooldowns[racer.player_id] = 0.72
				racer.apply_turbo_boost(boost_dir, 0.80)
				_record_hit(racer.player_id, race_time_sec)
				trap_triggered.emit(self, racer)
				if play_audio:
					var af: Node = get_node_or_null("/root/AudioFoley")
					if af != null and af.has_method("play_turbo_whoosh"):
						af.call("play_turbo_whoosh")


var _box_kb_mult: float = 1.0
var _box_hit_time: float = 0.0
var _box_play_audio: bool = true
var _box_racers_ref: Array = []


func _check_boxing_wall(racers: Array, kb_mult: float, cd_mult: float, _speed_mult: float, race_time_sec: float, play_audio: bool) -> void:
	_box_kb_mult = kb_mult
	_box_hit_time = race_time_sec
	_box_play_audio = play_audio
	_box_racers_ref = racers

	if _box_state == 0 and _cooldown_timer <= 0.0:
		var push_dir: Vector3 = get_thrust_direction()
		for r_v: Variant in racers:
			var racer: ToyRacer3D = r_v as ToyRacer3D
			if racer == null or racer.is_respawning or racer.race_finished:
				continue
			var rel: Vector3 = racer.global_position - global_position
			var along: float = rel.dot(push_dir)
			var lateral: Vector3 = rel - push_dir * along
			if along >= 0.0 and along <= 3.6 and absf(lateral.x) <= 1.25 and absf(lateral.z) <= 1.25 and absf(rel.y) <= 1.6:
				_box_state = 1
				_box_timer = 0.50
				_box_hit_ids.clear()
				_cooldown_timer = 4.0 * cd_mult
				return


func _update_boxing_anim(delta: float) -> void:
	if _box_state == 1:
		_box_timer -= delta
		if _scissor_spring != null:
			_scissor_spring.scale.z = lerpf(_scissor_spring.scale.z, 0.55, clampf(delta * 10.0, 0.0, 1.0))
		if _glove_head != null:
			_glove_head.position.z = lerpf(_glove_head.position.z, 0.42, clampf(delta * 10.0, 0.0, 1.0))
		if _danger_strip_mesh != null and _danger_strip_mat != null:
			_sync_boxing_strip_transform()
			_danger_strip_mesh.visible = true
			var pulse: float = 0.34 + 0.16 * sin(_anim_clock * 28.0)
			_danger_strip_mat.albedo_color = Color(1.0, 0.23, 0.19, pulse)
		if _box_timer <= 0.0:
			_box_state = 2
			_box_timer = 0.26
			_execute_boxing_punch()
	elif _box_state == 2:
		_box_timer -= delta
		if _scissor_spring != null:
			_scissor_spring.scale.z = lerpf(_scissor_spring.scale.z, 3.3, clampf(delta * 26.0, 0.0, 1.0))
		if _glove_head != null:
			_glove_head.position.z = lerpf(_glove_head.position.z, 2.35, clampf(delta * 26.0, 0.0, 1.0))
		if _box_timer <= 0.0:
			_box_state = 3
	elif _box_state == 3:
		if _scissor_spring != null:
			_scissor_spring.scale.z = lerpf(_scissor_spring.scale.z, 1.0, clampf(delta * 8.0, 0.0, 1.0))
		if _glove_head != null:
			_glove_head.position.z = lerpf(_glove_head.position.z, 0.60, clampf(delta * 8.0, 0.0, 1.0))
		if _danger_strip_mesh != null and _danger_strip_mat != null:
			_danger_strip_mat.albedo_color.a = maxf(0.0, _danger_strip_mat.albedo_color.a - delta * 2.5)
			if _danger_strip_mat.albedo_color.a <= 0.01:
				_danger_strip_mesh.visible = false
		if _glove_head != null and absf(_glove_head.position.z - 0.60) < 0.03:
			_glove_head.position.z = 0.60
			if _scissor_spring != null:
				_scissor_spring.scale.z = 1.0
			_box_state = 0


func _execute_boxing_punch() -> void:
	if _box_play_audio:
		var af: Node = get_node_or_null("/root/AudioFoley")
		if af != null and af.has_method("play_punch_whack"):
			af.call("play_punch_whack")
	var push_dir: Vector3 = get_thrust_direction()
	for r_v: Variant in _box_racers_ref:
		var racer: ToyRacer3D = r_v as ToyRacer3D
		if racer == null or racer.is_respawning or racer.race_finished:
			continue
		if _box_hit_ids.has(racer.player_id):
			continue
		var rel: Vector3 = racer.global_position - global_position
		var along: float = rel.dot(push_dir)
		var lateral: Vector3 = rel - push_dir * along
		if along >= 0.0 and along <= 3.7 and absf(lateral.x) <= 1.25 and absf(lateral.z) <= 1.25 and absf(rel.y) <= 1.65:
			_box_hit_ids[racer.player_id] = true
			var impulse: Vector3 = push_dir * (14.5 * _box_kb_mult) + Vector3(0.0, 5.2, 0.0)
			racer.apply_knockback(impulse, 0.45, true)
			_record_hit(racer.player_id, _box_hit_time)
			trap_triggered.emit(self, racer)


func _update_wind_visuals(delta: float, speed_mult: float) -> void:
	_wind_phase = fmod(_wind_phase + delta * speed_mult, 5.0)
	_wind_blowing = _wind_phase < 3.5
	var spin: float = (18.0 if _wind_blowing else 2.2) * speed_mult
	if _fan_blades != null:
		_fan_blades.rotation.z += delta * spin
	for i: int in range(_wind_ribbons.size()):
		var rib: MeshInstance3D = _wind_ribbons[i]
		rib.visible = _wind_blowing
		if _wind_blowing:
			var ang: float = TAU * float(i) / float(_wind_ribbons.size()) + _anim_clock * 0.9
			rib.position.x = cos(ang) * 0.46
			rib.position.y = sin(ang) * 0.46
			rib.position.z = 0.85 + fmod(_anim_clock * 7.5 + float(i) * 0.85, 5.2)


func _check_wind_turbine(racers: Array, kb_mult: float, race_time_sec: float, play_audio: bool) -> void:
	if not _wind_blowing:
		return
	var blow_dir: Vector3 = get_thrust_direction()
	for r_v: Variant in racers:
		var racer: ToyRacer3D = r_v as ToyRacer3D
		if racer == null or racer.is_respawning or racer.race_finished:
			continue
		var rel: Vector3 = racer.global_position - global_position
		var along: float = rel.dot(blow_dir)
		var lateral: Vector3 = rel - blow_dir * along
		if along >= 0.2 and along <= 6.8 and absf(lateral.x) <= 1.35 and absf(lateral.z) <= 1.35 and absf(rel.y) <= 1.85:
			racer.external_wind_accel += blow_dir * (13.0 * kb_mult)
			if not _turbo_cooldowns.has(racer.player_id):
				_turbo_cooldowns[racer.player_id] = 1.4
				_record_hit(racer.player_id, race_time_sec)
				if play_audio and _wind_audio_cooldown <= 0.0:
					_wind_audio_cooldown = 1.5
					var af: Node = get_node_or_null("/root/AudioFoley")
					if af != null and af.has_method("play_wind_gust"):
						af.call("play_wind_gust")


func _update_pendulum_visuals(delta: float, speed_mult: float) -> void:
	var period: float = maxf(0.9, 2.8 / maxf(0.35, speed_mult))
	_pendulum_phase += delta * (TAU / period)
	var swing_angle: float = sin(_pendulum_phase) * 0.92
	if _pendulum_arm != null:
		_pendulum_arm.rotation.x = swing_angle
	if _danger_strip_mesh != null and _danger_strip_mat != null:
		_danger_strip_mesh.visible = true
		var intensity: float = 0.28 + 0.14 * absf(cos(_pendulum_phase))
		_danger_strip_mat.albedo_color = Color(1.0, 0.26, 0.22, intensity)
	var cur_sign: int = 1 if sin(_pendulum_phase) >= 0.0 else -1
	if cur_sign != _mallet_audio_sign:
		_mallet_audio_sign = cur_sign


func _check_pendulum_mallet(racers: Array, kb_mult: float, race_time_sec: float, play_audio: bool) -> void:
	if _pendulum_arm == null:
		return
	# Mallet center hangs at local (0, -2.82, 0) on PendulumArm
	var mallet_world: Vector3 = _pendulum_arm.to_global(Vector3(0.0, -2.82, 0.0))
	var swing_dir: Vector3 = (global_basis * Vector3(0.0, 0.0, 1.0 if cos(_pendulum_phase) >= 0.0 else -1.0)).normalized()
	for r_v: Variant in racers:
		var racer: ToyRacer3D = r_v as ToyRacer3D
		if racer == null or racer.is_respawning or racer.race_finished:
			continue
		if _pendulum_hit_cooldowns.has(racer.player_id):
			continue
		var r_center: Vector3 = racer.global_position + Vector3(0.0, 0.65, 0.0)
		var dist: Vector3 = r_center - mallet_world
		if dist.length() <= 1.18:
			_pendulum_hit_cooldowns[racer.player_id] = 0.75
			var impulse: Vector3 = swing_dir * (13.5 * kb_mult) + Vector3(0.0, 5.8, 0.0)
			racer.apply_knockback(impulse, 0.48, true)
			_record_hit(racer.player_id, race_time_sec)
			trap_triggered.emit(self, racer)
			if play_audio:
				var af: Node = get_node_or_null("/root/AudioFoley")
				if af != null and af.has_method("play_mallet_swing"):
					af.call("play_mallet_swing")


func _record_hit(victim_id: String, race_time_sec: float) -> void:
	if owner_id.is_empty() or owner_id == "workshop":
		return
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("record_trap_hit"):
		ms.call("record_trap_hit", victim_id, owner_id, trap_id, race_time_sec, instance_id)


func _get_ms_mult(method_name: String) -> float:
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method(method_name):
		return float(ms.call(method_name))
	return 1.0


func _load_trap_scene(tid: String) -> PackedScene:
	if _cached_scenes.has(tid):
		return _cached_scenes[tid] as PackedScene
	var path: String = "%s/trap_%s.glb" % [TRAP_MODEL_DIR, tid]
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path) as PackedScene
		_cached_scenes[tid] = ps
		return ps
	return null


func _find_node3d(root_node: Node, target_name: String) -> Node3D:
	if root_node == null:
		return null
	var found: Node = root_node.find_child(target_name, true, false)
	if found is Node3D:
		return found as Node3D
	return null


func _cache_original_materials(node: Node) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var sc: int = mi.mesh.get_surface_count()
			for s_idx: int in range(sc):
				var cur_mat: Material = mi.get_surface_override_material(s_idx)
				if cur_mat == null:
					cur_mat = mi.mesh.surface_get_material(s_idx)
				if cur_mat is StandardMaterial3D:
					var sm: StandardMaterial3D = cur_mat as StandardMaterial3D
					if sm.emission_enabled or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						continue
					var rname: String = sm.resource_name
					if rname.begins_with("Mat_Eye") or rname.contains("Glow") or rname.contains("Flame"):
						continue
					var mat_key: int = sm.get_instance_id()
					var ao_mat: StandardMaterial3D = _cached_ao_mats.get(mat_key, null) as StandardMaterial3D
					if ao_mat == null:
						ao_mat = sm.duplicate() as StandardMaterial3D
						ao_mat.vertex_color_use_as_albedo = true
						ao_mat.rim_enabled = true
						ao_mat.rim = 0.42
						ao_mat.rim_tint = 0.30
						_cached_ao_mats[mat_key] = ao_mat
					mi.set_surface_override_material(s_idx, ao_mat)
		_orig_materials[mi] = mi.material_override
	for child: Node in node.get_children():
		_cache_original_materials(child)


func _apply_material_override_recursive(node: Node, mat: Material) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child: Node in node.get_children():
		_apply_material_override_recursive(child, mat)


func _restore_original_materials(node: Node) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var orig_v: Variant = _orig_materials.get(mi, null)
		mi.material_override = orig_v as Material if orig_v is Material else null
	for child: Node in node.get_children():
		_restore_original_materials(child)


func _set_shadow_casting_recursive(node: Node, mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	if node == null:
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = mode
	for child: Node in node.get_children():
		_set_shadow_casting_recursive(child, mode)


func _sync_boxing_strip_transform() -> void:
	if _danger_strip_mesh == null or trap_id != "boxing_wall":
		return
	if not is_inside_tree():
		return
	var parent_b: Basis = get_parent().global_basis if get_parent() is Node3D else Basis.IDENTITY
	var flat_basis: Basis = parent_b * _base_basis
	var out_dir: Vector3 = (flat_basis * Vector3(0.0, 0.0, 1.0)).normalized()
	_danger_strip_mesh.global_basis = flat_basis
	_danger_strip_mesh.global_position = global_position + out_dir * 1.85 + Vector3(0.0, -0.96, 0.0)

