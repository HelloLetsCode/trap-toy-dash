class_name ToyRacer3D
extends CharacterBody3D
## Vivid Block-Zodiac 3D character controller with modular Scheme C cosmetics,
## grounded radial contact shadow, Dive/Shove slapstick actions, and fast respawn.

signal shove_requested(racer: ToyRacer3D, origin: Vector3, forward_dir: Vector3)
signal dive_performed(racer: ToyRacer3D)
signal jumped(racer: ToyRacer3D)
signal respawn_completed(racer: ToyRacer3D)
signal fell_into_void(racer: ToyRacer3D)

const BASE_MODEL_PATH: String = "res://assets/models/characters/zodiac_block_base.glb"
const COSMETIC_DIR: String = "res://assets/models/characters/cosmetics"
const BADGE_FONT_PATH: String = "res://assets/fonts/GenSenRounded2TW-B.otf"

const MOVE_SPEED: float = 8.4
const GROUND_ACCEL: float = 34.0
const GROUND_FRICTION: float = 28.0
const AIR_ACCEL: float = 16.0
const AIR_DRAG: float = 4.2
const JUMP_VELOCITY: float = 11.4
const DIVE_SPEED: float = 12.6
const DIVE_UP_SPEED: float = 4.8
const DIVE_RECOVERY_SEC: float = 0.45
const DIVE_COOLDOWN_SEC: float = 0.85
const SHOVE_COOLDOWN_SEC: float = 0.70
const SHOVE_RANGE: float = 1.65
const COYOTE_SEC: float = 0.12
const JUMP_BUFFER_SEC: float = 0.12
const RESPAWN_DELAY_SEC: float = 1.5
const INVULN_DURATION_SEC: float = 1.2
const TURBO_DURATION_SEC: float = 0.80
const TURBO_MULT: float = 1.90
const VOID_KILL_Y: float = -10.5

const VALID_HEADS: Array[String] = ["dragon", "tiger", "rabbit", "ox", "rooster", "pig"]
const VALID_BACKS: Array[String] = [
	"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
	"rooster_wings", "pig_tail", "windup_key",
]

static var _cached_base_scene: PackedScene = null
static var _cached_cosmetics: Dictionary = {}
static var _cached_shadow_tex: GradientTexture2D = null
static var _cached_badge_font: Font = null

var player_id: String = "p-1"
var display_name: String = ""
var is_human: bool = false
var is_local_player: bool = false
var head_id: String = "dragon"
var back_id: String = "windup_key"
var tint_color: Color = Color("#FF4F87")
var color_idx: int = 0

var checkpoint_index: int = 0
var checkpoint_pos: Vector3 = Vector3(0.0, 0.25, 1.5)
var race_finished: bool = false
var finish_rank: int = 0
var is_respawning: bool = false
var invulnerable_timer: float = 0.0
var is_controlled_externally: bool = false

# External movement inputs set by Player camera input or BotRacerAI
var move_wish: Vector3 = Vector3.ZERO
var jump_just_pressed: bool = false
var dive_just_pressed: bool = false
var shove_just_pressed: bool = false

# Active status effects
var on_ice_surface: bool = false
var ice_push_dir: Vector3 = Vector3.ZERO
var global_friction_mult: float = 1.0
var external_wind_accel: Vector3 = Vector3.ZERO
var seesaw_slide_vel: Vector3 = Vector3.ZERO

var _turbo_timer: float = 0.0
var _turbo_dir: Vector3 = Vector3.ZERO
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dive_timer: float = 0.0
var _dive_cooldown: float = 0.0
var _shove_timer: float = 0.0
var _shove_cooldown: float = 0.0
var _stun_timer: float = 0.0
var _respawn_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _run_cycle: float = 0.0
var _squash_vec: Vector3 = Vector3.ONE
var _was_on_floor: bool = false
var _facing_yaw: float = 0.0
var _badge_allowed: bool = true
var _pose_override_active: bool = false

var _visual_root: Node3D = null
var _model_root: Node3D = null
var _torso: Node3D = null
var _head_pivot: Node3D = null
var _head_slot: Node3D = null
var _back_slot: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _head_node: Node3D = null
var _back_node: Node3D = null
var _tinted_materials: Array[StandardMaterial3D] = []

var _shadow_ray: RayCast3D = null
var _shadow_mesh: MeshInstance3D = null
var _shadow_mat: StandardMaterial3D = null
var _name_badge: Label3D = null
var _fx_parent: Node3D = null
var _active_bursts: Array[Dictionary] = []
var _turbo_trail_timer: float = 0.0
var _collision_shape: CollisionShape3D = null


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_stop_on_slope = true
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.25

	_build_collider()
	_build_visuals()
	_build_contact_shadow()
	_build_name_badge()

	_fx_parent = Node3D.new()
	_fx_parent.name = "FxRoot"
	_fx_parent.top_level = true
	add_child(_fx_parent)

	apply_cosmetics(head_id, back_id, tint_color)
	set_display_name(display_name)


func _build_collider() -> void:
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "BodyCapsule"
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.24
	_collision_shape.shape = cap
	_collision_shape.position = Vector3(0.0, 0.62, 0.0)
	add_child(_collision_shape)


func _build_visuals() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if _cached_base_scene == null and ResourceLoader.exists(BASE_MODEL_PATH):
		_cached_base_scene = load(BASE_MODEL_PATH) as PackedScene

	if _cached_base_scene != null:
		_model_root = _cached_base_scene.instantiate() as Node3D
		_model_root.name = "ZodiacBase"
		_visual_root.add_child(_model_root)
		_torso = _find_node3d(_model_root, "Torso")
		_head_pivot = _find_node3d(_model_root, "HeadPivot")
		_head_slot = _find_node3d(_model_root, "HeadSlot")
		_back_slot = _find_node3d(_model_root, "BackSlot")
		_leg_l = _find_node3d(_model_root, "LegL")
		_leg_r = _find_node3d(_model_root, "LegR")
		_arm_l = _find_node3d(_model_root, "ArmL")
		_arm_r = _find_node3d(_model_root, "ArmR")
	else:
		# Safe geometric fallback if GLB fails to import
		var box_mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.65, 1.15, 0.55)
		box_mi.mesh = bm
		box_mi.position = Vector3(0.0, 0.575, 0.0)
		var fallback_mat: StandardMaterial3D = StandardMaterial3D.new()
		fallback_mat.resource_name = "Mat_PlayerTint"
		box_mi.material_override = fallback_mat
		_visual_root.add_child(box_mi)
		_model_root = _visual_root

	_collect_and_clone_tint_materials(_model_root)


func _build_contact_shadow() -> void:
	_shadow_ray = RayCast3D.new()
	_shadow_ray.name = "ShadowRay"
	_shadow_ray.position = Vector3(0.0, 0.60, 0.0)
	_shadow_ray.target_position = Vector3(0.0, -10.5, 0.0)
	_shadow_ray.collision_mask = 1
	_shadow_ray.hit_from_inside = false
	add_child(_shadow_ray)

	if _cached_shadow_tex == null:
		var grad: Gradient = Gradient.new()
		grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		grad.add_point(0.45, Color(1.0, 1.0, 1.0, 0.62))
		grad.add_point(0.75, Color(1.0, 1.0, 1.0, 0.22))
		var tex: GradientTexture2D = GradientTexture2D.new()
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.gradient = grad
		_cached_shadow_tex = tex

	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_color = Color(0.094, 0.169, 0.286, 0.58)
	_shadow_mat.albedo_texture = _cached_shadow_tex
	_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shadow_mat.render_priority = 2

	_shadow_mesh = MeshInstance3D.new()
	_shadow_mesh.name = "ContactShadow"
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2(1.08, 1.08)
	_shadow_mesh.mesh = quad
	_shadow_mesh.material_override = _shadow_mat
	_shadow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mesh.top_level = true
	add_child(_shadow_mesh)


func _build_name_badge() -> void:
	if _cached_badge_font == null and ResourceLoader.exists(BADGE_FONT_PATH):
		_cached_badge_font = load(BADGE_FONT_PATH) as Font

	_name_badge = Label3D.new()
	_name_badge.name = "NameBadge"
	_name_badge.position = Vector3(0.0, 2.02, 0.0)
	_name_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_badge.no_depth_test = false
	_name_badge.fixed_size = false
	_name_badge.pixel_size = 0.0052
	_name_badge.font_size = 44
	_name_badge.outline_size = 12
	_name_badge.modulate = Color(1.0, 1.0, 1.0, 0.98)
	_name_badge.outline_modulate = Color(0.094, 0.169, 0.286, 0.98)
	_name_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _cached_badge_font != null:
		_name_badge.font = _cached_badge_font
	add_child(_name_badge)


func configure_player(info: Dictionary) -> void:
	player_id = str(info.get("id", player_id))
	display_name = str(info.get("name", display_name))
	is_human = bool(info.get("is_human", false))
	color_idx = int(info.get("color_idx", 0))
	var hex: String = str(info.get("color_hex", "#FF4F87"))
	tint_color = Color.from_string(hex, Color("#FF4F87"))
	var cos_v: Variant = info.get("cosmetics", {})
	var cos_d: Dictionary = cos_v as Dictionary if typeof(cos_v) == TYPE_DICTIONARY else {}
	head_id = str(cos_d.get("head", info.get("head", "dragon")))
	back_id = str(cos_d.get("back", info.get("back", "windup_key")))
	if not VALID_HEADS.has(head_id):
		head_id = "dragon"
	if not VALID_BACKS.has(back_id):
		back_id = "windup_key"
	if is_node_ready():
		apply_cosmetics(head_id, back_id, tint_color)
		set_display_name(display_name)


func set_display_name(new_name: String) -> void:
	display_name = new_name
	if _name_badge != null:
		_name_badge.text = display_name
		_name_badge.visible = _badge_allowed and not display_name.is_empty() and not is_respawning


func set_badge_visible(show_badge: bool) -> void:
	_badge_allowed = show_badge
	if _name_badge != null:
		_name_badge.visible = _badge_allowed and not display_name.is_empty() and not is_respawning


func apply_cosmetics(new_head_id: String, new_back_id: String, new_color: Color) -> void:
	head_id = new_head_id if VALID_HEADS.has(new_head_id) else "dragon"
	back_id = new_back_id if VALID_BACKS.has(new_back_id) else "windup_key"
	tint_color = new_color

	_tinted_materials.clear()
	if _model_root != null:
		_collect_and_clone_tint_materials(_model_root)

	if _head_slot != null:
		if _head_node != null:
			_head_node.queue_free()
			_head_node = null
		var h_scene: PackedScene = _load_cosmetic("head_%s" % head_id)
		if h_scene != null:
			_head_node = h_scene.instantiate() as Node3D
			_head_node.name = "HeadCosmetic"
			_head_slot.add_child(_head_node)
			_head_node.position = Vector3.ZERO
			_head_node.rotation = Vector3.ZERO
			_collect_and_clone_tint_materials(_head_node)

	if _back_slot != null:
		if _back_node != null:
			_back_node.queue_free()
			_back_node = null
		var b_scene: PackedScene = _load_cosmetic("back_%s" % back_id)
		if b_scene != null:
			_back_node = b_scene.instantiate() as Node3D
			_back_node.name = "BackCosmetic"
			_back_slot.add_child(_back_node)
			_back_node.position = Vector3.ZERO
			_back_node.rotation = Vector3.ZERO
			_collect_and_clone_tint_materials(_back_node)

	_apply_tint_color(tint_color)


func get_forward_dir() -> Vector3:
	return Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()


func set_facing_yaw(yaw_rad: float) -> void:
	_facing_yaw = yaw_rad
	if _visual_root != null:
		_visual_root.rotation.y = _facing_yaw


func get_facing_yaw() -> float:
	return _facing_yaw


func reset_for_heat(spawn_pos: Vector3, yaw_rad: float = 0.0) -> void:
	_pose_override_active = false
	global_position = spawn_pos
	checkpoint_index = 0
	checkpoint_pos = spawn_pos
	velocity = Vector3.ZERO
	_knockback_vel = Vector3.ZERO
	seesaw_slide_vel = Vector3.ZERO
	external_wind_accel = Vector3.ZERO
	on_ice_surface = false
	ice_push_dir = Vector3.ZERO
	race_finished = false
	finish_rank = 0
	is_respawning = false
	_respawn_timer = 0.0
	invulnerable_timer = 0.0
	_turbo_timer = 0.0
	_dive_timer = 0.0
	_dive_cooldown = 0.0
	_shove_timer = 0.0
	_shove_cooldown = 0.0
	_stun_timer = 0.0
	_squash_vec = Vector3.ONE
	_facing_yaw = yaw_rad
	move_wish = Vector3.ZERO
	jump_just_pressed = false
	dive_just_pressed = false
	shove_just_pressed = false
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
		_visual_root.scale = Vector3.ONE
	if _collision_shape != null:
		_collision_shape.disabled = false
	if _name_badge != null:
		_name_badge.visible = _badge_allowed and not display_name.is_empty()
	_update_contact_shadow()


func set_pose_override(pos: Vector3, yaw_rad: float, anim_mode: String, anim_t: float) -> void:
	_pose_override_active = true
	global_position = pos
	_facing_yaw = yaw_rad
	velocity = Vector3.ZERO
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.rotation = Vector3(0.0, yaw_rad, 0.0)
		_visual_root.scale = Vector3.ONE
		_visual_root.position = Vector3.ZERO
	if _head_pivot != null:
		_head_pivot.rotation = Vector3.ZERO
	if _torso != null:
		_torso.rotation = Vector3.ZERO

	match anim_mode:
		"run":
			var ph: float = anim_t * 11.0
			_apply_limb_pose(sin(ph) * 0.72, -sin(ph) * 0.72, -sin(ph) * 0.65, sin(ph) * 0.65)
			if _visual_root != null:
				_visual_root.position.y = absf(sin(ph)) * 0.08
				_visual_root.rotation.x = -0.14
		"jump":
			_apply_limb_pose(0.68, -0.52, -1.15, -1.05)
			if _visual_root != null:
				_visual_root.scale = Vector3(0.90, 1.14, 0.90)
				_visual_root.rotation.x = -0.18
		"dive":
			_apply_limb_pose(0.35, 0.45, -1.45, -1.45)
			if _visual_root != null:
				_visual_root.rotation.x = -1.18
				_visual_root.position.y = 0.28
		"launched":
			_apply_limb_pose(-0.6, 0.8, -2.0, -1.7)
			if _visual_root != null:
				_visual_root.rotation.x = -0.55
				_visual_root.rotation.z = 0.42
				_visual_root.scale = Vector3(0.88, 1.18, 0.88)
		"cheer":
			var ch: float = anim_t * 7.0
			_apply_limb_pose(0.15, -0.15, -2.35 + sin(ch) * 0.25, -2.35 - sin(ch) * 0.25)
			if _visual_root != null:
				_visual_root.position.y = absf(sin(ch)) * 0.24
		_:
			_apply_limb_pose(0.0, 0.0, 0.0, 0.0)

	if _back_node != null and back_id == "windup_key":
		_back_node.rotation.z = anim_t * 3.8
	_update_contact_shadow()


func clear_pose_override() -> void:
	_pose_override_active = false
	if _visual_root != null:
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
		_visual_root.scale = Vector3.ONE


func update_checkpoint(idx: int, pos: Vector3) -> bool:
	if idx > checkpoint_index:
		checkpoint_index = idx
		checkpoint_pos = pos
		return true
	return false


func apply_knockback(impulse: Vector3, stun_sec: float = 0.30, spawn_burst: bool = false) -> void:
	if is_respawning or invulnerable_timer > 0.0:
		return
	velocity.x = impulse.x * 0.82
	velocity.z = impulse.z * 0.82
	velocity.y = maxf(velocity.y, impulse.y)
	_knockback_vel = Vector3(impulse.x * 0.35, 0.0, impulse.z * 0.35)
	_stun_timer = maxf(_stun_timer, stun_sec)
	_dive_timer = 0.0
	_squash_vec = Vector3(1.22, 0.78, 1.22)
	if spawn_burst:
		spawn_toy_burst(global_position + Vector3(0.0, 0.75, 0.0), 10)


func apply_turbo_boost(dir: Vector3, duration: float = TURBO_DURATION_SEC) -> void:
	if is_respawning:
		return
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.001:
		flat = get_forward_dir()
	_turbo_dir = flat.normalized()
	_turbo_timer = maxf(_turbo_timer, duration)
	velocity.x = _turbo_dir.x * MOVE_SPEED * TURBO_MULT
	velocity.z = _turbo_dir.z * MOVE_SPEED * TURBO_MULT
	_squash_vec = Vector3(0.86, 1.12, 1.16)


func is_turbo_active() -> bool:
	return _turbo_timer > 0.0


func trigger_ko_respawn(play_burst: bool = true) -> void:
	if is_respawning:
		return
	is_respawning = true
	_respawn_timer = RESPAWN_DELAY_SEC
	velocity = Vector3.ZERO
	_knockback_vel = Vector3.ZERO
	if play_burst:
		spawn_toy_burst(global_position + Vector3(0.0, 0.7, 0.0), 14)
	if _visual_root != null:
		_visual_root.visible = false
	if _shadow_mesh != null:
		_shadow_mesh.visible = false
	if _collision_shape != null:
		_collision_shape.disabled = true
	if _name_badge != null:
		_name_badge.visible = false


func spawn_toy_burst(world_pos: Vector3, count: int = 12) -> void:
	if _fx_parent == null or not is_inside_tree():
		return
	var palette: Array[Color] = [
		tint_color,
		Color("#FACC15"),
		Color("#FFFFFF"),
		Color("#00F0FF"),
		Color("#FF7A1A"),
	]
	var cube_mesh: BoxMesh = BoxMesh.new()
	cube_mesh.size = Vector3(0.18, 0.18, 0.18)
	for i: int in range(count):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = cube_mesh
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = palette[i % palette.size()]
		mi.material_override = mat
		_fx_parent.add_child(mi)
		mi.global_position = world_pos
		var angle: float = (TAU * float(i) / float(maxi(1, count))) + randf_range(-0.22, 0.22)
		var speed: float = randf_range(3.2, 6.8)
		var vel: Vector3 = Vector3(cos(angle) * speed, randf_range(4.5, 9.2), sin(angle) * speed)
		var rot_v: Vector3 = Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))
		_active_bursts.append({
			"node": mi,
			"vel": vel,
			"rot_vel": rot_v,
			"life": 0.0,
			"max_life": randf_range(0.55, 0.90),
		})


func is_shoving() -> bool:
	return _shove_timer > 0.0


func get_dive_cooldown() -> float:
	return maxf(0.0, _dive_cooldown)


func get_shove_cooldown() -> float:
	return maxf(0.0, _shove_cooldown)


func get_respawn_time_left() -> float:
	return maxf(0.0, _respawn_timer) if is_respawning else 0.0


func _physics_process(delta: float) -> void:
	_update_bursts(delta)

	if _pose_override_active:
		return

	if invulnerable_timer > 0.0:
		invulnerable_timer = maxf(0.0, invulnerable_timer - delta)
		if _visual_root != null and not is_respawning:
			var blink_on: bool = fmod(invulnerable_timer * 14.0, 1.0) > 0.35
			_visual_root.visible = blink_on or invulnerable_timer <= 0.0
	elif _visual_root != null and not is_respawning and not _visual_root.visible:
		_visual_root.visible = true

	if is_respawning:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			is_respawning = false
			global_position = checkpoint_pos + Vector3(randf_range(-0.8, 0.8), 0.35, randf_range(-0.4, 0.4))
			velocity = Vector3.ZERO
			_knockback_vel = Vector3.ZERO
			invulnerable_timer = INVULN_DURATION_SEC
			_stun_timer = 0.0
			_dive_timer = 0.0
			_turbo_timer = 0.0
			if _visual_root != null:
				_visual_root.visible = true
				_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
			if _collision_shape != null:
				_collision_shape.disabled = false
			if _name_badge != null:
				_name_badge.visible = _badge_allowed and not display_name.is_empty()
			spawn_toy_burst(global_position + Vector3(0.0, 0.65, 0.0), 8)
			respawn_completed.emit(self)
		return

	if is_controlled_externally:
		_animate_visuals(delta, Vector2(velocity.x, velocity.z).length(), is_on_floor())
		_update_contact_shadow()
		return

	var base_gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 26.0))
	var g_mult: float = 1.0
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("get_effective_gravity_mult"):
		g_mult = float(ms.call("get_effective_gravity_mult"))
	var eff_gravity: float = base_gravity * g_mult

	var grounded: bool = is_on_floor()
	if grounded:
		_coyote_timer = COYOTE_SEC
		if not _was_on_floor:
			_squash_vec = Vector3(1.18, 0.82, 1.18)
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_was_on_floor = grounded

	if jump_just_pressed:
		_jump_buffer_timer = JUMP_BUFFER_SEC
		jump_just_pressed = false
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	_dive_cooldown = maxf(0.0, _dive_cooldown - delta)
	_shove_cooldown = maxf(0.0, _shove_cooldown - delta)
	_shove_timer = maxf(0.0, _shove_timer - delta)
	_stun_timer = maxf(0.0, _stun_timer - delta)

	var flat_wish: Vector3 = Vector3(move_wish.x, 0.0, move_wish.z)
	if flat_wish.length() > 1.0:
		flat_wish = flat_wish.normalized()

	var speed_cap: float = MOVE_SPEED
	if _turbo_timer > 0.0:
		_turbo_timer = maxf(0.0, _turbo_timer - delta)
		speed_cap = MOVE_SPEED * TURBO_MULT
		_turbo_trail_timer -= delta
		if _turbo_trail_timer <= 0.0:
			_turbo_trail_timer = 0.08
			spawn_toy_burst(global_position + Vector3(0.0, 0.35, 0.0), 1)

	# Handle Dive action (belly-flop lunge + 0.45s recovery)
	if dive_just_pressed:
		dive_just_pressed = false
		if _dive_cooldown <= 0.0 and _dive_timer <= 0.0 and _stun_timer <= 0.0:
			var lunge_dir: Vector3 = flat_wish.normalized() if flat_wish.length_squared() > 0.04 else get_forward_dir()
			_facing_yaw = atan2(-lunge_dir.x, -lunge_dir.z)
			velocity.x = lunge_dir.x * DIVE_SPEED
			velocity.z = lunge_dir.z * DIVE_SPEED
			velocity.y = maxf(velocity.y, DIVE_UP_SPEED)
			_dive_timer = DIVE_RECOVERY_SEC
			_dive_cooldown = DIVE_COOLDOWN_SEC
			_squash_vec = Vector3(0.84, 0.80, 1.32)
			dive_performed.emit(self)

	# Handle Shove action (1.65m forward knockback)
	if shove_just_pressed:
		shove_just_pressed = false
		if _shove_cooldown <= 0.0 and _dive_timer <= 0.0 and _stun_timer <= 0.0:
			_shove_timer = 0.24
			_shove_cooldown = SHOVE_COOLDOWN_SEC
			shove_requested.emit(self, global_position + Vector3(0.0, 0.7, 0.0), get_forward_dir())

	# Execute buffered / coyote jump
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and _dive_timer <= 0.14 and _stun_timer <= 0.0:
		velocity.y = JUMP_VELOCITY * sqrt(maxf(0.5, g_mult)) * (1.0 / maxf(0.72, g_mult) if g_mult < 1.0 else 1.0)
		velocity.y = clampf(velocity.y, JUMP_VELOCITY * 0.92, JUMP_VELOCITY * 1.25)
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		_dive_timer = 0.0
		_squash_vec = Vector3(0.84, 1.22, 0.84)
		jumped.emit(self)

	# Horizontal motion
	var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if _dive_timer > 0.0:
		_dive_timer = maxf(0.0, _dive_timer - delta)
		var slide_drag: float = 5.5 if not on_ice_surface else 1.6
		horiz = horiz.move_toward(Vector3.ZERO, slide_drag * delta)
	elif _stun_timer > 0.0:
		horiz = horiz.move_toward(Vector3.ZERO, 4.5 * delta)
	else:
		var friction_factor: float = clampf(global_friction_mult, 0.25, 1.5)
		if on_ice_surface:
			friction_factor *= 0.22
		var accel: float = (GROUND_ACCEL * friction_factor) if grounded else AIR_ACCEL
		var decel: float = (GROUND_FRICTION * friction_factor) if grounded else AIR_DRAG
		if _turbo_timer > 0.0 and flat_wish.length_squared() < 0.04:
			horiz = horiz.move_toward(_turbo_dir * speed_cap, accel * delta)
		elif flat_wish.length_squared() > 0.01:
			var target_v: Vector3 = flat_wish * speed_cap
			if _turbo_timer > 0.0:
				target_v = (flat_wish * 0.65 + _turbo_dir * 0.35).normalized() * speed_cap
			horiz = horiz.move_toward(target_v, accel * delta)
			var desired_yaw: float = atan2(-flat_wish.x, -flat_wish.z)
			_facing_yaw = lerp_angle(_facing_yaw, desired_yaw, clampf(delta * 13.0, 0.0, 1.0))
		else:
			horiz = horiz.move_toward(Vector3.ZERO, decel * delta)

	# Apply active wind, ice glide push, seesaw tilt slide, and decaying knockback residual
	if external_wind_accel.length_squared() > 0.01:
		horiz += Vector3(external_wind_accel.x, 0.0, external_wind_accel.z) * delta
	if on_ice_surface and ice_push_dir.length_squared() > 0.01:
		horiz += Vector3(ice_push_dir.x, 0.0, ice_push_dir.z) * 4.2 * delta
	if seesaw_slide_vel.length_squared() > 0.01:
		horiz += seesaw_slide_vel * delta * 5.0
	if _knockback_vel.length_squared() > 0.01:
		horiz += _knockback_vel * delta * 2.4
		_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 22.0 * delta)

	velocity.x = horiz.x
	velocity.z = horiz.z

	if not grounded:
		velocity.y -= eff_gravity * delta
		velocity.y = maxf(velocity.y, -28.0)

	# Clear per-frame surface forces before collision step refreshes them
	on_ice_surface = false
	ice_push_dir = Vector3.ZERO
	external_wind_accel = Vector3.ZERO
	seesaw_slide_vel = Vector3.ZERO

	move_and_slide()

	if global_position.y < VOID_KILL_Y:
		fell_into_void.emit(self)
		return

	_animate_visuals(delta, Vector2(velocity.x, velocity.z).length(), is_on_floor())
	_update_contact_shadow()


func _animate_visuals(delta: float, h_speed: float, grounded: bool) -> void:
	if _visual_root == null:
		return

	_squash_vec = _squash_vec.lerp(Vector3.ONE, clampf(delta * 12.0, 0.0, 1.0))
	_visual_root.scale = _squash_vec
	_visual_root.rotation.y = _facing_yaw

	var target_pitch: float = 0.0
	var target_roll: float = 0.0
	var body_y_off: float = 0.0

	if race_finished:
		_run_cycle += delta * 6.5
		body_y_off = absf(sin(_run_cycle)) * 0.20
		_apply_limb_pose(0.18, -0.18, -2.35 + sin(_run_cycle) * 0.28, -2.35 - sin(_run_cycle) * 0.28)
	elif _dive_timer > 0.0:
		target_pitch = -1.16
		body_y_off = 0.28
		_apply_limb_pose(0.35, 0.45, -1.48, -1.48)
	elif _stun_timer > 0.0:
		target_pitch = -0.35
		target_roll = sin(_run_cycle * 3.0) * 0.25
		_run_cycle += delta * 14.0
		_apply_limb_pose(-0.55, 0.65, -1.75, -1.50)
	elif not grounded:
		target_pitch = clampf(-velocity.y * 0.025, -0.24, 0.22)
		_apply_limb_pose(0.55, -0.45, -1.05, -0.95)
	elif h_speed > 0.45:
		var freq: float = clampf(h_speed * 1.45, 5.0, 16.0)
		_run_cycle += delta * freq
		var swing: float = clampf(h_speed / MOVE_SPEED, 0.25, 1.15)
		body_y_off = absf(sin(_run_cycle)) * 0.075 * swing
		target_pitch = -0.09 * swing
		var arm_l_x: float = -sin(_run_cycle) * 0.72 * swing
		var arm_r_x: float = sin(_run_cycle) * 0.72 * swing
		if _shove_timer > 0.0:
			arm_l_x = -1.45
			arm_r_x = -1.45
		_apply_limb_pose(sin(_run_cycle) * 0.78 * swing, -sin(_run_cycle) * 0.78 * swing, arm_l_x, arm_r_x)
	else:
		_run_cycle += delta * 2.4
		body_y_off = sin(_run_cycle) * 0.015
		if _shove_timer > 0.0:
			_apply_limb_pose(0.0, 0.0, -1.45, -1.45)
		else:
			_apply_limb_pose(0.0, 0.0, sin(_run_cycle) * 0.06, -sin(_run_cycle) * 0.06)

	_visual_root.position.y = lerpf(_visual_root.position.y, body_y_off, clampf(delta * 16.0, 0.0, 1.0))
	_visual_root.rotation.x = lerp_angle(_visual_root.rotation.x, target_pitch, clampf(delta * 14.0, 0.0, 1.0))
	_visual_root.rotation.z = lerp_angle(_visual_root.rotation.z, target_roll, clampf(delta * 14.0, 0.0, 1.0))

	if _back_node != null and back_id == "windup_key":
		var spin_rate: float = 10.5 if _turbo_timer > 0.0 else (5.0 if h_speed > 0.8 else 2.4)
		_back_node.rotation.z += delta * spin_rate


func _apply_limb_pose(leg_lx: float, leg_rx: float, arm_lx: float, arm_rx: float) -> void:
	if _leg_l != null:
		_leg_l.rotation.x = leg_lx
	if _leg_r != null:
		_leg_r.rotation.x = leg_rx
	if _arm_l != null:
		_arm_l.rotation.x = arm_lx
	if _arm_r != null:
		_arm_r.rotation.x = arm_rx


func _update_contact_shadow() -> void:
	if _shadow_ray == null or _shadow_mesh == null or _shadow_mat == null:
		return
	if is_respawning:
		_shadow_mesh.visible = false
		return
	_shadow_ray.force_raycast_update()
	if not _shadow_ray.is_colliding():
		_shadow_mesh.visible = false
		return

	var hit_pos: Vector3 = _shadow_ray.get_collision_point()
	var hit_norm: Vector3 = _shadow_ray.get_collision_normal().normalized()
	var height: float = maxf(0.0, global_position.y - hit_pos.y)
	var t: float = clampf(height / 4.8, 0.0, 1.0)
	var sc: float = lerpf(1.0, 0.52, t)
	var alpha: float = lerpf(0.62, 0.22, t)

	_shadow_mesh.visible = true
	_shadow_mesh.global_position = hit_pos + hit_norm * 0.03
	var up_ref: Vector3 = Vector3.FORWARD if absf(hit_norm.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var x_axis: Vector3 = up_ref.cross(hit_norm).normalized()
	var z_axis: Vector3 = hit_norm.cross(x_axis).normalized()
	_shadow_mesh.global_basis = Basis(x_axis * sc, hit_norm, z_axis * sc)
	_shadow_mat.albedo_color = Color(0.094, 0.169, 0.286, alpha)
	# Also ensure shadow renders slightly higher than floor highlight decals without clipping feet
	_shadow_mesh.global_position = hit_pos + hit_norm * 0.032


func _update_bursts(delta: float) -> void:
	for i: int in range(_active_bursts.size() - 1, -1, -1):
		var item: Dictionary = _active_bursts[i]
		var life: float = float(item.get("life", 0.0)) + delta
		var max_life: float = float(item.get("max_life", 0.6))
		var node: MeshInstance3D = item.get("node") as MeshInstance3D
		if node == null or life >= max_life:
			if node != null:
				node.queue_free()
			_active_bursts.remove_at(i)
			continue
		var vel: Vector3 = item.get("vel", Vector3.ZERO) as Vector3
		var rv: Vector3 = item.get("rot_vel", Vector3.ZERO) as Vector3
		vel.y -= 20.0 * delta
		node.global_position += vel * delta
		node.rotation += rv * delta
		var frac: float = 1.0 - (life / max_life)
		node.scale = Vector3.ONE * maxf(0.01, frac)
		item["life"] = life
		item["vel"] = vel
		_active_bursts[i] = item


func _load_cosmetic(stem: String) -> PackedScene:
	if _cached_cosmetics.has(stem):
		return _cached_cosmetics[stem] as PackedScene
	var path: String = "%s/%s.glb" % [COSMETIC_DIR, stem]
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path) as PackedScene
		_cached_cosmetics[stem] = ps
		return ps
	return null


func _find_node3d(root_node: Node, target_name: String) -> Node3D:
	if root_node == null:
		return null
	var found: Node = root_node.find_child(target_name, true, false)
	if found is Node3D:
		return found as Node3D
	return null


func _collect_and_clone_tint_materials(node: Node) -> void:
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
					if sm.resource_name.begins_with("Mat_PlayerTint"):
						var dup: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
						dup.resource_name = "Mat_PlayerTint_%s" % player_id
						dup.roughness = 0.28
						dup.clearcoat_enabled = true
						dup.clearcoat = 0.42
						dup.clearcoat_roughness = 0.14
						dup.rim_enabled = true
						dup.rim = 0.50
						dup.rim_tint = 0.25
						mi.set_surface_override_material(s_idx, dup)
						_tinted_materials.append(dup)
	for child: Node in node.get_children():
		_collect_and_clone_tint_materials(child)


func _apply_tint_color(col: Color) -> void:
	for sm: StandardMaterial3D in _tinted_materials:
		sm.albedo_color = col
