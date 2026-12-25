class_name ToyRacer3D
extends CharacterBody3D
## Vivid Block-Zodiac 3D character controller with modular Scheme C cosmetics,
## grounded radial contact shadow, Dive/Shove slapstick actions, and fast respawn.

signal shove_requested(racer: ToyRacer3D, origin: Vector3, forward_dir: Vector3)
signal dive_performed(racer: ToyRacer3D)
signal jumped(racer: ToyRacer3D)
signal landed(racer: ToyRacer3D, impact_speed: float)
signal heavy_hit_received(racer: ToyRacer3D, magnitude: float)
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
const APEX_HANG_VEL: float = 2.6
const APEX_GRAVITY_MULT: float = 0.52
const FALL_GRAVITY_MULT: float = 1.55
const JUMP_CUT_MULT: float = 0.62
const DIVE_SPEED: float = 13.2
const DIVE_UP_SPEED: float = 4.8
const DIVE_SLIDE_SEC: float = 0.28
const DIVE_POPUP_VY: float = 3.8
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

const SQUASH_SPRING_K: float = 180.0
const SQUASH_SPRING_DAMP: float = 14.0
const SQUASH_MIN: float = 0.65
const SQUASH_MAX: float = 1.40

const BUMP_RADIUS: float = 0.78
const BUMP_HEIGHT_TOL: float = 1.05
const BUMP_MIN_IMPULSE: float = 2.2
const BUMP_MAX_IMPULSE: float = 4.8
const BUMP_COOLDOWN_SEC: float = 0.16

const VALID_HEADS: Array[String] = ["dragon", "tiger", "rabbit", "ox", "rooster", "pig"]
const VALID_BACKS: Array[String] = [
	"dragon_wings", "tiger_tail", "rabbit_tail", "ox_tail",
	"rooster_wings", "pig_tail", "windup_key",
]

static var _cached_base_scene: PackedScene = null
static var _cached_cosmetics: Dictionary = {}
static var _cached_shadow_tex: GradientTexture2D = null
static var _cached_badge_font: Font = null
static var _cached_dust_mesh: SphereMesh = null
static var _cached_ring_mesh: TorusMesh = null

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
var jump_held: bool = false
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
var _jump_launched_by_player: bool = false
var _jump_cut_applied: bool = false
var _dive_state: String = ""
var _dive_timer: float = 0.0
var _dive_slide_timer: float = 0.0
var _dive_air_elapsed: float = 0.0
var _dive_dust_timer: float = 0.0
var _dive_cooldown: float = 0.0
var _shove_timer: float = 0.0
var _shove_cooldown: float = 0.0
var _stun_timer: float = 0.0
var _bump_cooldown: float = 0.0
var _respawn_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _run_cycle: float = 0.0
var _wing_phase: float = 0.0
var _squash_vec: Vector3 = Vector3.ONE
var _squash_vel: Vector3 = Vector3.ZERO
var _was_on_floor: bool = false
var _last_air_vy: float = 0.0
var _facing_yaw: float = 0.0
var _prev_facing_yaw: float = 0.0
var _turn_rate: float = 0.0
var _head_bobble: float = 0.0
var _head_bobble_vel: float = 0.0
var _tumble_pitch: float = 0.0
var _tumble_roll: float = 0.0
var _is_tumbling: bool = false
var _footstep_dust_timer: float = 0.0
var _badge_allowed: bool = true
var _pose_override_active: bool = false

var _arm_l_rot_x: float = 0.0
var _arm_r_rot_x: float = 0.0
var _arm_l_rot_z: float = 0.0
var _arm_r_rot_z: float = 0.0
var _leg_l_rot_x: float = 0.0
var _leg_r_rot_x: float = 0.0
var _leg_l_rot_z: float = 0.0
var _leg_r_rot_z: float = 0.0
var _head_rot: Vector3 = Vector3.ZERO
var _torso_rot: Vector3 = Vector3.ZERO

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
var _active_dust: Array[Dictionary] = []
var _active_rings: Array[Dictionary] = []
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
	visible = true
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
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_jump_launched_by_player = false
	_jump_cut_applied = false
	_dive_state = ""
	_dive_timer = 0.0
	_dive_slide_timer = 0.0
	_dive_air_elapsed = 0.0
	_dive_dust_timer = 0.0
	_dive_cooldown = 0.0
	_shove_timer = 0.0
	_shove_cooldown = 0.0
	_stun_timer = 0.0
	_bump_cooldown = 0.0
	_footstep_dust_timer = 0.0
	_squash_vec = Vector3.ONE
	_squash_vel = Vector3.ZERO
	_was_on_floor = false
	_last_air_vy = 0.0
	_facing_yaw = yaw_rad
	_prev_facing_yaw = yaw_rad
	_turn_rate = 0.0
	_head_bobble = 0.0
	_head_bobble_vel = 0.0
	_tumble_pitch = 0.0
	_tumble_roll = 0.0
	_is_tumbling = false
	_head_rot = Vector3.ZERO
	_torso_rot = Vector3.ZERO
	_arm_l_rot_x = 0.0
	_arm_r_rot_x = 0.0
	_arm_l_rot_z = 0.0
	_arm_r_rot_z = 0.0
	_leg_l_rot_x = 0.0
	_leg_r_rot_x = 0.0
	_leg_l_rot_z = 0.0
	_leg_r_rot_z = 0.0
	move_wish = Vector3.ZERO
	jump_just_pressed = false
	jump_held = false
	dive_just_pressed = false
	shove_just_pressed = false
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
		_visual_root.scale = Vector3.ONE
	if _head_pivot != null:
		_head_pivot.rotation = Vector3.ZERO
	if _torso != null:
		_torso.rotation = Vector3.ZERO
	_apply_limb_pose(0.0, 0.0, 0.0, 0.0)
	if _collision_shape != null:
		_collision_shape.disabled = false
	if _name_badge != null:
		_name_badge.visible = _badge_allowed and not display_name.is_empty()
	_update_contact_shadow()


func set_pose_override(pos: Vector3, yaw_rad: float, anim_mode: String, anim_t: float) -> void:
	_pose_override_active = true
	visible = true
	global_position = pos
	_facing_yaw = yaw_rad
	_prev_facing_yaw = yaw_rad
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
				_visual_root.position.y = absf(sin(ph)) * 0.085
				_visual_root.rotation.x = -0.14
			if _torso != null:
				_torso.rotation.z = sin(ph) * 0.10
				_torso.rotation.y = -sin(ph) * 0.07
			if _head_pivot != null:
				_head_pivot.rotation.z = -sin(ph) * 0.05
				_head_pivot.rotation.x = absf(sin(ph)) * 0.06
		"jump":
			_apply_limb_pose(0.68, -0.52, -1.25, -1.10, -0.14, 0.14, 0.10, -0.10)
			if _visual_root != null:
				_visual_root.scale = Vector3(0.84, 1.24, 0.84)
				_visual_root.rotation.x = -0.18
			if _head_pivot != null:
				_head_pivot.rotation.x = -0.10
		"dive":
			_apply_limb_pose(0.35, 0.45, -1.52, -1.52, -0.18, 0.18, 0.08, -0.08)
			if _visual_root != null:
				_visual_root.rotation.x = -1.22
				_visual_root.position.y = 0.28
				_visual_root.scale = Vector3(0.84, 0.84, 1.28)
			if _head_pivot != null:
				_head_pivot.rotation.x = 0.56
		"launched":
			_apply_limb_pose(-0.78, 0.92, -2.35, -1.95, -0.52, 0.48, -0.24, 0.24)
			if _visual_root != null:
				_visual_root.rotation.x = -0.75 - sin(anim_t * 10.0) * 0.25
				_visual_root.rotation.z = 0.48
				_visual_root.scale = Vector3(0.84, 1.22, 0.84)
			if _head_pivot != null:
				_head_pivot.rotation.x = 0.22
				_head_pivot.rotation.z = -0.18
		"cheer":
			var ch: float = anim_t * 7.0
			_apply_limb_pose(0.15, -0.15, -2.35 + sin(ch) * 0.25, -2.35 - sin(ch) * 0.25, -0.22, 0.22)
			if _visual_root != null:
				_visual_root.position.y = absf(sin(ch)) * 0.24
		"podium_1":
			var p1: float = anim_t * 7.4
			var jump_arc: float = absf(sin(p1))
			var wave: float = sin(p1 * 1.15)
			_apply_limb_pose(
				0.32 * jump_arc,
				0.26 * jump_arc,
				-2.55 + wave * 0.22,
				-2.55 - wave * 0.22,
				-0.36 - wave * 0.26,
				0.36 + wave * 0.26,
				-0.14 * jump_arc,
				0.14 * jump_arc
			)
			if _visual_root != null:
				_visual_root.position.y = jump_arc * 0.34
				_visual_root.scale = Vector3(
					lerpf(1.08, 0.88, jump_arc),
					lerpf(0.90, 1.16, jump_arc),
					lerpf(1.08, 0.88, jump_arc)
				)
				_visual_root.rotation.x = -0.06 * jump_arc
			if _torso != null:
				_torso.rotation.z = wave * 0.11
			if _head_pivot != null:
				_head_pivot.rotation.x = -0.12 * jump_arc
				_head_pivot.rotation.z = -wave * 0.10
		"podium_2":
			var p2: float = anim_t * 6.0
			var bounce: float = absf(sin(p2))
			var clap: float = absf(sin(p2 * 1.5))
			_apply_limb_pose(
				sin(p2) * 0.20,
				-sin(p2) * 0.20,
				-1.45 - 0.18 * bounce,
				-1.45 - 0.18 * bounce,
				0.32 * clap - 0.18,
				-0.32 * clap + 0.18
			)
			if _visual_root != null:
				_visual_root.position.y = bounce * 0.16
				_visual_root.scale = Vector3(
					lerpf(1.05, 0.94, bounce),
					lerpf(0.94, 1.09, bounce),
					lerpf(1.05, 0.94, bounce)
				)
			if _torso != null:
				_torso.rotation.z = sin(p2 * 0.5) * 0.09
			if _head_pivot != null:
				_head_pivot.rotation.x = -0.08 + bounce * 0.10
				_head_pivot.rotation.y = sin(p2 * 0.5) * 0.16
		"podium_3":
			var p3: float = anim_t * 5.4
			var sway: float = sin(p3)
			var pump: float = sin(p3 * 2.0)
			_apply_limb_pose(
				0.26 * maxf(0.0, sway),
				0.26 * maxf(0.0, -sway),
				-2.18 + pump * 0.42,
				-2.18 - pump * 0.42,
				-0.28,
				0.28
			)
			if _visual_root != null:
				_visual_root.position.y = absf(pump) * 0.12
				_visual_root.rotation.z = sway * 0.16
			if _torso != null:
				_torso.rotation.y = sway * 0.18
			if _head_pivot != null:
				_head_pivot.rotation.z = -sway * 0.14
				_head_pivot.rotation.x = absf(sway) * 0.09
		_:
			_apply_limb_pose(0.0, 0.0, 0.0, 0.0)

	if _back_node != null:
		if back_id == "windup_key":
			_back_node.rotation.z = anim_t * 4.4
		elif back_id.ends_with("wings"):
			_back_node.rotation.x = sin(anim_t * 9.0) * 0.16
		elif back_id.ends_with("tail"):
			_back_node.rotation.y = sin(anim_t * 8.0) * 0.22
	_update_contact_shadow()


func clear_pose_override() -> void:
	_pose_override_active = false
	if _visual_root != null:
		_visual_root.position = Vector3.ZERO
		_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
		_visual_root.scale = Vector3.ONE
	if _head_pivot != null:
		_head_pivot.rotation = Vector3.ZERO
	if _torso != null:
		_torso.rotation = Vector3.ZERO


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
	_dive_state = ""
	_dive_timer = 0.0
	_dive_slide_timer = 0.0
	_jump_launched_by_player = false
	_jump_cut_applied = true
	_apply_squash_impulse(Vector3(1.28, 0.72, 1.28), Vector3(1.8, -2.6, 1.8))
	_head_bobble_vel -= 9.5
	var imp_len: float = impulse.length()
	if imp_len > 5.0 and stun_sec >= 0.24:
		_is_tumbling = true
	if spawn_burst:
		spawn_toy_burst(global_position + Vector3(0.0, 0.75, 0.0), 10)
		spawn_impact_ring(global_position + Vector3(0.0, 0.65, 0.0), Color("#FFD43B"))
		spawn_dust_puff(global_position + Vector3(0.0, 0.35, 0.0), 5, 1.05)
		if imp_len >= 9.0:
			heavy_hit_received.emit(self, imp_len)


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
	_apply_squash_impulse(Vector3(0.84, 1.14, 1.24), Vector3(-1.2, 1.2, 2.0))
	spawn_dust_puff(global_position + Vector3(0.0, 0.22, 0.0), 4, 0.90)


func is_turbo_active() -> bool:
	return _turbo_timer > 0.0


func is_diving() -> bool:
	return not _dive_state.is_empty()


func is_in_dive_slide() -> bool:
	return _dive_state == "slide"


func get_dive_state() -> String:
	return _dive_state


func resolve_racer_bump(other: ToyRacer3D, delta: float) -> bool:
	if other == null or other == self:
		return false
	if is_respawning or other.is_respawning:
		return false
	if race_finished or other.race_finished:
		return false
	if invulnerable_timer > 0.0 or other.invulnerable_timer > 0.0:
		return false
	if absf(global_position.y - other.global_position.y) >= BUMP_HEIGHT_TOL:
		return false

	var delta_xz: Vector3 = Vector3(other.global_position.x - global_position.x, 0.0, other.global_position.z - global_position.z)
	var horiz_dist: float = delta_xz.length()
	if horiz_dist >= BUMP_RADIUS:
		return false

	var normal: Vector3 = Vector3.RIGHT
	if horiz_dist > 0.001:
		normal = delta_xz / horiz_dist
	else:
		normal = Vector3(1.0, 0.0, 0.0) if (player_id < other.player_id) else Vector3(-1.0, 0.0, 0.0)

	var overlap: float = BUMP_RADIUS - horiz_dist
	var sep_weight: float = clampf(delta * 28.0, 0.40, 1.0)
	var sep: Vector3 = normal * overlap * 0.5 * sep_weight
	global_position -= sep
	other.global_position += sep

	if _bump_cooldown > 0.0 or other._bump_cooldown > 0.0:
		return false

	var rel_v: Vector3 = velocity - other.velocity
	var closing_speed: float = maxf(0.0, rel_v.x * normal.x + rel_v.z * normal.z)
	var impulse_mag: float = clampf(BUMP_MIN_IMPULSE + closing_speed * 0.42, BUMP_MIN_IMPULSE, BUMP_MAX_IMPULSE)

	# Elastic rubber jostle impulse
	velocity.x -= normal.x * impulse_mag * 0.65
	velocity.z -= normal.z * impulse_mag * 0.65
	other.velocity.x += normal.x * impulse_mag * 0.65
	other.velocity.z += normal.z * impulse_mag * 0.65
	if closing_speed > 3.6:
		if is_on_floor():
			velocity.y = maxf(velocity.y, 1.45)
		if other.is_on_floor():
			other.velocity.y = maxf(other.velocity.y, 1.45)

	_bump_cooldown = BUMP_COOLDOWN_SEC
	other._bump_cooldown = BUMP_COOLDOWN_SEC

	_apply_squash_impulse(Vector3(1.20, 0.88, 0.86), Vector3(1.6, -1.0, -1.4))
	other._apply_squash_impulse(Vector3(1.20, 0.88, 0.86), Vector3(1.6, -1.0, -1.4))
	_head_bobble_vel -= 3.8
	other._head_bobble_vel -= 3.8

	var mid: Vector3 = (global_position + other.global_position) * 0.5 + Vector3(0.0, 0.55, 0.0)
	spawn_dust_puff(mid, 3, 0.72)
	return true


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


func spawn_dust_puff(world_pos: Vector3, count: int = 4, scale_mult: float = 1.0) -> void:
	if _fx_parent == null or not is_inside_tree():
		return
	if _cached_dust_mesh == null:
		_cached_dust_mesh = SphereMesh.new()
		_cached_dust_mesh.radius = 0.22
		_cached_dust_mesh.height = 0.44
		_cached_dust_mesh.radial_segments = 10
		_cached_dust_mesh.rings = 6
	for i: int in range(count):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = _cached_dust_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.97, 0.985, 1.0, 0.84)
		mi.material_override = mat
		_fx_parent.add_child(mi)
		var angle: float = (TAU * float(i) / float(maxi(1, count))) + randf_range(-0.35, 0.35)
		var spread: float = randf_range(0.08, 0.28) * scale_mult
		mi.global_position = world_pos + Vector3(cos(angle) * spread, randf_range(0.02, 0.14), sin(angle) * spread)
		var base_s: float = randf_range(0.55, 0.88) * scale_mult
		mi.scale = Vector3.ONE * base_s
		var spd: float = randf_range(1.1, 2.7) * scale_mult
		var vel: Vector3 = Vector3(cos(angle) * spd, randf_range(0.65, 1.85) * scale_mult, sin(angle) * spd)
		_active_dust.append({
			"node": mi,
			"mat": mat,
			"vel": vel,
			"start_scale": base_s,
			"end_scale": base_s * randf_range(1.65, 2.25),
			"life": 0.0,
			"max_life": randf_range(0.36, 0.56),
		})


func spawn_impact_ring(world_pos: Vector3, col: Color = Color("#FFD43B")) -> void:
	if _fx_parent == null or not is_inside_tree():
		return
	if _cached_ring_mesh == null:
		_cached_ring_mesh = TorusMesh.new()
		_cached_ring_mesh.inner_radius = 0.38
		_cached_ring_mesh.outer_radius = 0.52
		_cached_ring_mesh.rings = 18
		_cached_ring_mesh.ring_segments = 8
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _cached_ring_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(col.r, col.g, col.b, 0.92)
	mi.material_override = mat
	_fx_parent.add_child(mi)
	mi.global_position = world_pos
	mi.scale = Vector3(0.72, 0.40, 0.72)
	_active_rings.append({
		"node": mi,
		"mat": mat,
		"base_color": col,
		"life": 0.0,
		"max_life": 0.32,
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
	_update_dust(delta)
	_update_rings(delta)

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
			_dive_state = ""
			_dive_timer = 0.0
			_dive_slide_timer = 0.0
			_turbo_timer = 0.0
			_is_tumbling = false
			_tumble_pitch = 0.0
			_tumble_roll = 0.0
			_jump_launched_by_player = false
			_jump_cut_applied = false
			_apply_squash_impulse(Vector3(0.82, 1.24, 0.82), Vector3(-1.0, 1.6, -1.0))
			if _visual_root != null:
				_visual_root.visible = true
				_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
			if _collision_shape != null:
				_collision_shape.disabled = false
			if _name_badge != null:
				_name_badge.visible = _badge_allowed and not display_name.is_empty()
			spawn_toy_burst(global_position + Vector3(0.0, 0.65, 0.0), 8)
			spawn_dust_puff(global_position + Vector3(0.0, 0.35, 0.0), 5, 1.0)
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
			var impact_speed: float = absf(_last_air_vy)
			var impact: float = clampf((impact_speed - 1.8) / 14.0, 0.12, 1.0)
			_apply_squash_impulse(
				Vector3(1.0 + 0.28 * impact, 1.0 - 0.30 * impact, 1.0 + 0.28 * impact),
				Vector3(1.6, -2.2, 1.6) * impact
			)
			_head_bobble_vel -= 7.8 * impact
			_jump_launched_by_player = false
			_jump_cut_applied = false
			if impact_speed > 4.2 and _dive_state != "air":
				var puff_count: int = clampi(int(round(3.0 + impact * 5.0)), 4, 8)
				spawn_dust_puff(global_position + Vector3(0.0, 0.10, 0.0), puff_count, 0.78 + impact * 0.50)
			landed.emit(self, impact_speed)
			if _dive_state == "air" and _dive_air_elapsed > 0.06:
				_enter_dive_belly_slide()
		_last_air_vy = 0.0
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		_last_air_vy = velocity.y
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
	_bump_cooldown = maxf(0.0, _bump_cooldown - delta)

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
			spawn_dust_puff(global_position + Vector3(0.0, 0.16, 0.0), 2, 0.65)

	# Handle Dive action (true jump-to-dive -> belly slide -> bouncy pop-up)
	if dive_just_pressed:
		dive_just_pressed = false
		if _dive_cooldown <= 0.0 and _dive_state.is_empty() and _stun_timer <= 0.0:
			var lunge_dir: Vector3 = flat_wish.normalized() if flat_wish.length_squared() > 0.04 else get_forward_dir()
			_facing_yaw = atan2(-lunge_dir.x, -lunge_dir.z)
			velocity.x = lunge_dir.x * DIVE_SPEED
			velocity.z = lunge_dir.z * DIVE_SPEED
			velocity.y = maxf(velocity.y, DIVE_UP_SPEED)
			_dive_state = "air"
			_dive_air_elapsed = 0.0
			_dive_slide_timer = 0.0
			_dive_timer = DIVE_RECOVERY_SEC
			_dive_cooldown = DIVE_COOLDOWN_SEC
			_jump_launched_by_player = false
			_jump_cut_applied = true
			_apply_squash_impulse(Vector3(0.80, 0.80, 1.34), Vector3(-1.1, -0.9, 2.2))
			spawn_dust_puff(global_position + Vector3(0.0, 0.24, 0.0), 5, 0.96)
			dive_performed.emit(self)

	# Handle Shove action (1.65m forward knockback)
	if shove_just_pressed:
		shove_just_pressed = false
		if _shove_cooldown <= 0.0 and _dive_state.is_empty() and _stun_timer <= 0.0:
			_shove_timer = 0.24
			_shove_cooldown = SHOVE_COOLDOWN_SEC
			_apply_squash_impulse(Vector3(0.92, 0.95, 1.16), Vector3(-0.6, -0.3, 1.4))
			shove_requested.emit(self, global_position + Vector3(0.0, 0.7, 0.0), get_forward_dir())

	# Execute buffered / coyote jump
	var can_jump_from_dive: bool = _dive_state.is_empty() or (_dive_state == "slide" and _dive_slide_timer <= 0.10)
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0 and can_jump_from_dive and _stun_timer <= 0.0:
		velocity.y = JUMP_VELOCITY * sqrt(maxf(0.5, g_mult)) * (1.0 / maxf(0.72, g_mult) if g_mult < 1.0 else 1.0)
		velocity.y = clampf(velocity.y, JUMP_VELOCITY * 0.92, JUMP_VELOCITY * 1.25)
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		_dive_state = ""
		_dive_timer = 0.0
		_dive_slide_timer = 0.0
		_jump_launched_by_player = is_local_player
		_jump_cut_applied = false
		_apply_squash_impulse(Vector3(0.80, 1.28, 0.80), Vector3(-1.2, 2.2, -1.2))
		_head_bobble_vel += 4.2
		spawn_dust_puff(global_position + Vector3(0.0, 0.10, 0.0), 5, 1.0)
		jumped.emit(self)

	# Variable jump height cut on early Jump release (local player micro-hops over sweepers)
	if is_local_player and not jump_held and _jump_launched_by_player and not _jump_cut_applied:
		if velocity.y > 4.0 and _stun_timer <= 0.0 and _dive_state.is_empty():
			velocity.y *= JUMP_CUT_MULT
			_jump_cut_applied = true

	# Horizontal motion & dive state machine
	var horiz: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if _dive_state == "air":
		_dive_air_elapsed += delta
		_dive_timer = maxf(0.28, DIVE_RECOVERY_SEC - _dive_air_elapsed * 0.3)
		var air_slide_drag: float = AIR_DRAG * 0.45
		horiz = horiz.move_toward(Vector3.ZERO, air_slide_drag * delta)
	elif _dive_state == "slide":
		_dive_slide_timer -= delta
		_dive_timer = maxf(0.0, _dive_slide_timer)
		_dive_dust_timer -= delta
		if _dive_dust_timer <= 0.0:
			_dive_dust_timer = 0.062
			spawn_dust_puff(global_position + Vector3(0.0, 0.10, 0.0) - get_forward_dir() * 0.25, 2, 0.80)
		var slide_drag: float = 7.4 if not on_ice_surface else 1.4
		horiz = horiz.move_toward(Vector3.ZERO, slide_drag * delta)
		if _dive_slide_timer <= 0.0:
			_dive_state = ""
			_dive_timer = 0.0
			if grounded:
				velocity.y = maxf(velocity.y, DIVE_POPUP_VY)
				_jump_launched_by_player = false
				_jump_cut_applied = true
			_apply_squash_impulse(Vector3(0.84, 1.22, 0.84), Vector3(-1.0, 1.8, -1.0))
			spawn_dust_puff(global_position + Vector3(0.0, 0.14, 0.0), 3, 0.82)
	elif _stun_timer > 0.0:
		horiz = horiz.move_toward(Vector3.ZERO, 4.5 * delta)
	else:
		_dive_timer = 0.0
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

	# Asymmetric jump gravity: 1.0x rise, 0.52x apex hang-time, 1.55x snappy fall
	if not grounded:
		var arc_mult: float = 1.0
		if absf(velocity.y) < APEX_HANG_VEL:
			arc_mult = APEX_GRAVITY_MULT
		elif velocity.y < 0.0:
			arc_mult = FALL_GRAVITY_MULT
		velocity.y -= eff_gravity * arc_mult * delta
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

	var post_grounded: bool = is_on_floor()
	var post_h_speed: float = Vector2(velocity.x, velocity.z).length()

	# Immediate belly-slam transition when air dive lands on this step
	if _dive_state == "air" and post_grounded and (_dive_air_elapsed > 0.08 or velocity.y <= 0.1):
		_enter_dive_belly_slide()

	# Throttled footstep dust puffs while sprinting
	if post_grounded and _dive_state.is_empty() and _stun_timer <= 0.0 and post_h_speed > 3.2:
		_footstep_dust_timer -= delta
		if _footstep_dust_timer <= 0.0:
			_footstep_dust_timer = clampf(0.24 - post_h_speed * 0.011, 0.11, 0.22)
			spawn_dust_puff(global_position + Vector3(0.0, 0.08, 0.0), 2, 0.56)
	else:
		_footstep_dust_timer = minf(_footstep_dust_timer, 0.06)

	_animate_visuals(delta, post_h_speed, post_grounded)
	_update_contact_shadow()


func _enter_dive_belly_slide() -> void:
	_dive_state = "slide"
	_dive_slide_timer = DIVE_SLIDE_SEC
	_dive_timer = DIVE_SLIDE_SEC
	_dive_dust_timer = 0.0
	_apply_squash_impulse(Vector3(1.32, 0.68, 1.26), Vector3(1.8, -2.5, 1.4))
	_head_bobble_vel -= 6.0
	spawn_dust_puff(global_position + Vector3(0.0, 0.12, 0.0), 6, 1.15)


func _apply_squash_impulse(instant_scale: Vector3, vel_kick: Vector3 = Vector3.ZERO) -> void:
	_squash_vec = Vector3(
		clampf(instant_scale.x, SQUASH_MIN, SQUASH_MAX),
		clampf(instant_scale.y, SQUASH_MIN, SQUASH_MAX),
		clampf(instant_scale.z, SQUASH_MIN, SQUASH_MAX)
	)
	_squash_vel = _squash_vel * 0.30 + vel_kick


func _step_squash_spring(delta: float) -> void:
	var dt_total: float = minf(delta, 0.05)
	var steps: int = 2 if dt_total > 0.024 else 1
	var h: float = dt_total / float(steps)
	for _s: int in range(steps):
		var accel: Vector3 = (Vector3.ONE - _squash_vec) * SQUASH_SPRING_K - _squash_vel * SQUASH_SPRING_DAMP
		_squash_vel += accel * h
		_squash_vec += _squash_vel * h
	_squash_vec.x = clampf(_squash_vec.x, SQUASH_MIN, SQUASH_MAX)
	_squash_vec.y = clampf(_squash_vec.y, SQUASH_MIN, SQUASH_MAX)
	_squash_vec.z = clampf(_squash_vec.z, SQUASH_MIN, SQUASH_MAX)

	var hb_accel: float = -_head_bobble * 145.0 - _head_bobble_vel * 12.5
	_head_bobble_vel += hb_accel * dt_total
	_head_bobble = clampf(_head_bobble + _head_bobble_vel * dt_total, -0.42, 0.38)


func _animate_visuals(delta: float, h_speed: float, grounded: bool) -> void:
	if _visual_root == null:
		return

	_step_squash_spring(delta)
	_visual_root.scale = _squash_vec
	_visual_root.rotation.y = _facing_yaw

	var raw_turn: float = angle_difference(_prev_facing_yaw, _facing_yaw) / maxf(0.001, delta)
	_prev_facing_yaw = _facing_yaw
	_turn_rate = lerpf(_turn_rate, clampf(raw_turn, -8.0, 8.0), clampf(delta * 10.0, 0.0, 1.0))

	var limb_blend: float = clampf(delta * 14.0, 0.0, 1.0)
	var target_pitch: float = 0.0
	var target_roll: float = 0.0
	var body_y_off: float = 0.0
	var torso_pitch: float = 0.0
	var torso_yaw: float = 0.0
	var torso_roll: float = 0.0
	var head_pitch: float = _head_bobble
	var head_yaw: float = clampf(_turn_rate * 0.14, -0.34, 0.34)
	var head_roll: float = 0.0

	var t_leg_lx: float = 0.0
	var t_leg_rx: float = 0.0
	var t_leg_lz: float = 0.0
	var t_leg_rz: float = 0.0
	var t_arm_lx: float = 0.0
	var t_arm_rx: float = 0.0
	var t_arm_lz: float = 0.0
	var t_arm_rz: float = 0.0

	var total_speed: float = velocity.length()
	var wants_tumble: bool = _stun_timer > 0.0 and (h_speed > 5.0 or absf(velocity.y) > 5.0 or (_is_tumbling and not grounded))
	if not wants_tumble and _is_tumbling:
		_is_tumbling = false

	if race_finished:
		_run_cycle += delta * 6.8
		body_y_off = absf(sin(_run_cycle)) * 0.22
		t_leg_lx = 0.18
		t_leg_rx = -0.18
		t_arm_lx = -2.42 + sin(_run_cycle) * 0.30
		t_arm_rx = -2.42 - sin(_run_cycle) * 0.30
		t_arm_lz = -0.26
		t_arm_rz = 0.26
		torso_roll = sin(_run_cycle * 0.5) * 0.10
		head_pitch += -0.10 * absf(sin(_run_cycle))
	elif _dive_state == "air":
		target_pitch = -1.24
		body_y_off = 0.28
		t_leg_lx = 0.35
		t_leg_rx = 0.45
		t_arm_lx = -1.55
		t_arm_rx = -1.55
		t_arm_lz = -0.16
		t_arm_rz = 0.16
		head_pitch += 0.58
		head_yaw *= 0.4
	elif _dive_state == "slide":
		target_pitch = -1.32
		body_y_off = 0.22
		t_leg_lx = 0.48
		t_leg_rx = 0.32
		t_arm_lx = -1.35
		t_arm_rx = -1.35
		t_arm_lz = -0.30
		t_arm_rz = 0.30
		head_pitch += 0.62
		torso_roll = sin(_run_cycle * 3.0) * 0.08
	elif wants_tumble:
		_is_tumbling = true
		_run_cycle += delta * 18.0
		_tumble_pitch += delta * 11.5
		_tumble_roll = sin(_run_cycle * 0.85) * 0.55
		t_leg_lx = sin(_run_cycle * 1.4) * 1.15
		t_leg_rx = -sin(_run_cycle * 1.4) * 1.15
		t_leg_lz = 0.22
		t_leg_rz = -0.22
		t_arm_lx = -1.95 + sin(_run_cycle * 1.7) * 0.85
		t_arm_rx = -1.95 - sin(_run_cycle * 1.7) * 0.85
		t_arm_lz = -0.62 + cos(_run_cycle * 1.3) * 0.28
		t_arm_rz = 0.62 - cos(_run_cycle * 1.3) * 0.28
		head_roll = sin(_run_cycle * 1.1) * 0.24
	elif _stun_timer > 0.0:
		_run_cycle += delta * 14.0
		target_pitch = -0.32
		target_roll = sin(_run_cycle * 2.1) * 0.24
		t_leg_lx = -0.52 + sin(_run_cycle) * 0.25
		t_leg_rx = 0.60 - sin(_run_cycle) * 0.25
		t_arm_lx = -1.78 + sin(_run_cycle * 1.5) * 0.35
		t_arm_rx = -1.52 - sin(_run_cycle * 1.5) * 0.35
		t_arm_lz = -0.36
		t_arm_rz = 0.36
		head_roll = -target_roll * 0.6
	elif not grounded:
		target_pitch = clampf(-velocity.y * 0.028, -0.26, 0.24)
		torso_roll = clampf(_turn_rate * 0.06, -0.16, 0.16)
		var air_wave: float = sin(_run_cycle * 2.0) * 0.12
		t_leg_lx = 0.58 + air_wave
		t_leg_rx = -0.42 - air_wave
		t_arm_lx = -1.18 - clampf(velocity.y * 0.04, -0.35, 0.45)
		t_arm_rx = -1.04 - clampf(velocity.y * 0.04, -0.35, 0.45)
		t_arm_lz = -0.22
		t_arm_rz = 0.22
		head_pitch += clampf(-velocity.y * 0.018, -0.16, 0.22)
	elif h_speed > 0.45:
		var freq: float = clampf(h_speed * 1.48, 5.2, 16.5)
		_run_cycle += delta * freq
		var swing: float = clampf(h_speed / MOVE_SPEED, 0.25, 1.20)
		var s_ph: float = sin(_run_cycle)
		body_y_off = absf(s_ph) * 0.08 * swing
		target_pitch = -0.095 * swing
		torso_roll = s_ph * 0.11 * minf(swing, 1.0) + clampf(_turn_rate * 0.085, -0.22, 0.22)
		torso_yaw = -s_ph * 0.08 * minf(swing, 1.0)
		head_roll = -s_ph * 0.048 * minf(swing, 1.0)
		head_pitch += absf(s_ph) * 0.055 * swing
		t_leg_lx = s_ph * 0.80 * swing
		t_leg_rx = -s_ph * 0.80 * swing
		t_arm_lx = -s_ph * 0.74 * swing
		t_arm_rx = s_ph * 0.74 * swing
		t_arm_lz = -0.08 * swing
		t_arm_rz = 0.08 * swing
	else:
		_run_cycle += delta * 2.4
		body_y_off = sin(_run_cycle) * 0.018
		torso_roll = sin(_run_cycle * 0.5) * 0.025
		head_pitch += sin(_run_cycle) * 0.032
		t_arm_lx = sin(_run_cycle) * 0.07
		t_arm_rx = -sin(_run_cycle) * 0.07

	if _shove_timer > 0.0 and _dive_state.is_empty() and _stun_timer <= 0.0:
		t_arm_lx = -1.55
		t_arm_rx = -1.55
		t_arm_lz = 0.12
		t_arm_rz = -0.12
		torso_yaw = -0.32
		torso_pitch = -0.22
		head_pitch += 0.14

	if _torso == null:
		target_roll += torso_roll
		target_pitch += torso_pitch

	# Smooth visual root orientation & bounce height
	_visual_root.position.y = lerpf(_visual_root.position.y, body_y_off, clampf(delta * 16.0, 0.0, 1.0))
	if _is_tumbling:
		_visual_root.rotation.x = _tumble_pitch
		_visual_root.rotation.z = lerp_angle(_visual_root.rotation.z, _tumble_roll, clampf(delta * 10.0, 0.0, 1.0))
	else:
		_tumble_pitch = lerp_angle(_visual_root.rotation.x, target_pitch, clampf(delta * 14.0, 0.0, 1.0))
		_visual_root.rotation.x = _tumble_pitch
		_visual_root.rotation.z = lerp_angle(_visual_root.rotation.z, target_roll, clampf(delta * 14.0, 0.0, 1.0))

	# Smooth hierarchical secondary nodes
	if _torso != null:
		_torso_rot.x = lerp_angle(_torso_rot.x, torso_pitch, limb_blend)
		_torso_rot.y = lerp_angle(_torso_rot.y, torso_yaw, limb_blend)
		_torso_rot.z = lerp_angle(_torso_rot.z, torso_roll, limb_blend)
		_torso.rotation = _torso_rot

	if _head_pivot != null:
		_head_rot.x = lerp_angle(_head_rot.x, head_pitch, clampf(delta * 15.0, 0.0, 1.0))
		_head_rot.y = lerp_angle(_head_rot.y, head_yaw, clampf(delta * 11.0, 0.0, 1.0))
		_head_rot.z = lerp_angle(_head_rot.z, head_roll, clampf(delta * 13.0, 0.0, 1.0))
		_head_pivot.rotation = _head_rot

	# Smooth every limb via lerp_angle (zero harsh state snaps)
	_leg_l_rot_x = lerp_angle(_leg_l_rot_x, t_leg_lx, limb_blend)
	_leg_r_rot_x = lerp_angle(_leg_r_rot_x, t_leg_rx, limb_blend)
	_leg_l_rot_z = lerp_angle(_leg_l_rot_z, t_leg_lz, limb_blend)
	_leg_r_rot_z = lerp_angle(_leg_r_rot_z, t_leg_rz, limb_blend)
	_arm_l_rot_x = lerp_angle(_arm_l_rot_x, t_arm_lx, limb_blend)
	_arm_r_rot_x = lerp_angle(_arm_r_rot_x, t_arm_rx, limb_blend)
	_arm_l_rot_z = lerp_angle(_arm_l_rot_z, t_arm_lz, limb_blend)
	_arm_r_rot_z = lerp_angle(_arm_r_rot_z, t_arm_rz, limb_blend)

	if _leg_l != null:
		_leg_l.rotation.x = _leg_l_rot_x
		_leg_l.rotation.z = _leg_l_rot_z
	if _leg_r != null:
		_leg_r.rotation.x = _leg_r_rot_x
		_leg_r.rotation.z = _leg_r_rot_z
	if _arm_l != null:
		_arm_l.rotation.x = _arm_l_rot_x
		_arm_l.rotation.z = _arm_l_rot_z
	if _arm_r != null:
		_arm_r.rotation.x = _arm_r_rot_x
		_arm_r.rotation.z = _arm_r_rot_z

	# Velocity-reactive accessories
	if _back_node != null:
		if back_id == "windup_key":
			var spin_rate: float = 16.0 if (_turbo_timer > 0.0 or not _dive_state.is_empty()) else (3.0 + total_speed * 0.95)
			_back_node.rotation.z += delta * spin_rate
		elif back_id.ends_with("wings"):
			var flap_freq: float = 15.0 if (not grounded or _turbo_timer > 0.0) else (4.0 + h_speed * 0.8)
			_wing_phase += delta * flap_freq
			_back_node.rotation.x = sin(_wing_phase) * (0.24 if not grounded else 0.12)
		elif back_id.ends_with("tail"):
			_back_node.rotation.y = sin(_run_cycle * 1.15) * (0.14 + clampf(h_speed * 0.03, 0.0, 0.24))


func _apply_limb_pose(
	leg_lx: float,
	leg_rx: float,
	arm_lx: float,
	arm_rx: float,
	arm_lz: float = 0.0,
	arm_rz: float = 0.0,
	leg_lz: float = 0.0,
	leg_rz: float = 0.0
) -> void:
	_leg_l_rot_x = leg_lx
	_leg_r_rot_x = leg_rx
	_leg_l_rot_z = leg_lz
	_leg_r_rot_z = leg_rz
	_arm_l_rot_x = arm_lx
	_arm_r_rot_x = arm_rx
	_arm_l_rot_z = arm_lz
	_arm_r_rot_z = arm_rz
	if _leg_l != null:
		_leg_l.rotation.x = leg_lx
		_leg_l.rotation.z = leg_lz
	if _leg_r != null:
		_leg_r.rotation.x = leg_rx
		_leg_r.rotation.z = leg_rz
	if _arm_l != null:
		_arm_l.rotation.x = arm_lx
		_arm_l.rotation.z = arm_lz
	if _arm_r != null:
		_arm_r.rotation.x = arm_rx
		_arm_r.rotation.z = arm_rz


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


func _update_dust(delta: float) -> void:
	for i: int in range(_active_dust.size() - 1, -1, -1):
		var item: Dictionary = _active_dust[i]
		var life: float = float(item.get("life", 0.0)) + delta
		var max_life: float = float(item.get("max_life", 0.45))
		var node: MeshInstance3D = item.get("node") as MeshInstance3D
		var mat: StandardMaterial3D = item.get("mat") as StandardMaterial3D
		if node == null or mat == null or life >= max_life:
			if node != null:
				node.queue_free()
			_active_dust.remove_at(i)
			continue
		var t: float = clampf(life / max_life, 0.0, 1.0)
		var vel: Vector3 = item.get("vel", Vector3.ZERO) as Vector3
		vel.x *= clampf(1.0 - delta * 3.8, 0.0, 1.0)
		vel.z *= clampf(1.0 - delta * 3.8, 0.0, 1.0)
		vel.y += 1.4 * delta
		node.global_position += vel * delta
		var sc: float = lerpf(float(item.get("start_scale", 0.6)), float(item.get("end_scale", 1.3)), sqrt(t))
		node.scale = Vector3.ONE * sc
		mat.albedo_color.a = 0.84 * (1.0 - t * t)
		item["life"] = life
		item["vel"] = vel
		_active_dust[i] = item


func _update_rings(delta: float) -> void:
	for i: int in range(_active_rings.size() - 1, -1, -1):
		var item: Dictionary = _active_rings[i]
		var life: float = float(item.get("life", 0.0)) + delta
		var max_life: float = float(item.get("max_life", 0.32))
		var node: MeshInstance3D = item.get("node") as MeshInstance3D
		var mat: StandardMaterial3D = item.get("mat") as StandardMaterial3D
		if node == null or mat == null or life >= max_life:
			if node != null:
				node.queue_free()
			_active_rings.remove_at(i)
			continue
		var t: float = clampf(life / max_life, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
		var sc_xz: float = lerpf(0.72, 2.55, ease_out)
		var sc_y: float = lerpf(0.42, 0.14, ease_out)
		node.scale = Vector3(sc_xz, sc_y, sc_xz)
		var base_col: Color = item.get("base_color", Color("#FFD43B")) as Color
		mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.92 * (1.0 - t))
		item["life"] = life
		_active_rings[i] = item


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
					var rname: String = sm.resource_name
					if rname.begins_with("Mat_Eye") or sm.emission_enabled:
						continue
					if rname.begins_with("Mat_PlayerTint"):
						if rname == "Mat_PlayerTint_%s" % player_id:
							if not _tinted_materials.has(sm):
								_tinted_materials.append(sm)
							continue
						var dup: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
						dup.resource_name = "Mat_PlayerTint_%s" % player_id
						dup.vertex_color_use_as_albedo = true
						dup.roughness = 0.28
						dup.clearcoat_enabled = true
						dup.clearcoat = 0.42
						dup.clearcoat_roughness = 0.14
						dup.rim_enabled = true
						dup.rim = 0.45
						dup.rim_tint = 0.30
						mi.set_surface_override_material(s_idx, dup)
						_tinted_materials.append(dup)
					elif not rname.ends_with("_AO"):
						var cdup: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
						cdup.resource_name = rname + "_AO"
						cdup.vertex_color_use_as_albedo = true
						cdup.roughness = clampf(sm.roughness, 0.22, 0.65)
						cdup.rim_enabled = true
						cdup.rim = 0.45 if sm.metallic < 0.5 else 0.30
						cdup.rim_tint = 0.30
						mi.set_surface_override_material(s_idx, cdup)
	for child: Node in node.get_children():
		_collect_and_clone_tint_materials(child)


func _apply_tint_color(col: Color) -> void:
	for sm: StandardMaterial3D in _tinted_materials:
		sm.albedo_color = col
