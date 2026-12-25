class_name CourseSkyDash
extends Node3D
## Course 1: 雲霄彩虹衝刺 (Sky Dash) — bright 4-layer daylight 3D obstacle gauntlet
## with 2m x 2m matte checkerboard tiles, dynamic obstacles, sky clouds/islands,
## and layer-8 OMD surface-snap trap sockets with Open Clearance Lane validation.

const COURSE_MODEL_DIR: String = "res://assets/models/course"
const TILE_IVORY_TEX_PATH: String = "res://assets/textures/tile_ivory_albedo.png"
const TILE_SLATE_TEX_PATH: String = "res://assets/textures/tile_slate_albedo.png"
const TILE_NORMAL_TEX_PATH: String = "res://assets/textures/tile_normal.png"
const VINYL_SHADER_PATH: String = "res://shaders/fall_toy_vinyl.gdshader"
const PODIUM_CENTER: Vector3 = Vector3(0.0, 6.0, -172.0)
const CONFETTI_COUNT: int = 96
const TRAP_SOCKET_LAYER_NUM: int = 8
const TRAP_SOCKET_MASK: int = 1 << 7

const FLOOR_COLS: Array[float] = [-4.0, -2.0, 0.0, 2.0, 4.0]
const FINISH_Z: float = -138.0
const FINISH_Y: float = 1.0
const CHECKPOINT_1_Z: float = -64.0
const CHECKPOINT_2_Z: float = -100.0

var sockets: Array[Dictionary] = []
var _socket_by_id: Dictionary = {}
var _floor_row_totals: Dictionary = {}

var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _narrow_rails_root: Node3D = null
var _socket_highlights_root: Node3D = null

var _sweepers: Array[Dictionary] = []
var _seesaws: Array[Dictionary] = []
var _pushers: Array[Dictionary] = []
var _bumpers: Array[Dictionary] = []
var _crown_mesh: Node3D = null
var _clouds: Array[Dictionary] = []
var _balloons: Array[Dictionary] = []
var _pinwheels: Array[Dictionary] = []
var _podium_root: Node3D = null
var _confetti_mm_inst: MultiMeshInstance3D = null
var _confetti_data: Array[Dictionary] = []
var _podium_confetti_active: bool = false

var _cached_scenes: Dictionary = {}
var _vinyl_shader: Shader = null
var _vinyl_mat_cache: Dictionary = {}
var _tile_mat_ivory: Material = null
var _tile_mat_slate: Material = null
var _tile_mat_mid_deck: StandardMaterial3D = null
var _ramp_mat_cream: StandardMaterial3D = null
var _ramp_mat_stripe: StandardMaterial3D = null
var _navy_trim_mat: StandardMaterial3D = null
var _socket_pad_mat_floor: StandardMaterial3D = null
var _socket_pad_mat_wall: StandardMaterial3D = null
var _socket_pad_mat_overhead: StandardMaterial3D = null
var _socket_frame_mat: StandardMaterial3D = null

var _prep_highlights_on: bool = false
var _capture_lock: bool = false
var _anim_time: float = 0.0
var _bumper_hit_cooldowns: Dictionary = {}
var _sweeper_hit_cd: Dictionary = {}
var _pusher_hit_cd: Dictionary = {}


func _ready() -> void:
	_build_materials()
	_build_lighting_and_sky()
	_build_sky_scenery()
	_build_course_geometry()
	_build_victory_podium()
	_build_narrow_lane_rails()
	set_prep_highlights_visible(false)


func _make_tile_texture(base_col: Color, seam_col: Color, inner_hi: Color) -> ImageTexture:
	var dim: int = 128
	var img: Image = Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	img.fill(base_col)
	for y: int in range(dim):
		for x: int in range(dim):
			var d_edge: int = mini(mini(x, dim - 1 - x), mini(y, dim - 1 - y))
			if d_edge <= 3:
				img.set_pixel(x, y, seam_col)
			elif d_edge <= 6:
				img.set_pixel(x, y, inner_hi)
	return ImageTexture.create_from_image(img)


func _load_tex_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Texture2D = load(res_path) as Texture2D
		if loaded != null:
			return loaded
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null


func _make_tile_vinyl_mat(albedo_tex: Texture2D, normal_tex: Texture2D) -> Material:
	if _vinyl_shader != null:
		var smat: ShaderMaterial = ShaderMaterial.new()
		smat.shader = _vinyl_shader
		smat.set_shader_parameter("albedo_color", Color.WHITE)
		smat.set_shader_parameter("has_albedo_tex", albedo_tex != null)
		if albedo_tex != null:
			smat.set_shader_parameter("albedo_tex", albedo_tex)
		smat.set_shader_parameter("has_normal_tex", normal_tex != null)
		if normal_tex != null:
			smat.set_shader_parameter("normal_tex", normal_tex)
		smat.set_shader_parameter("normal_depth", 0.55)
		smat.set_shader_parameter("ao_strength", 0.72)
		smat.set_shader_parameter("crevice_tint", Color(0.68, 0.82, 0.98, 1.0))
		smat.set_shader_parameter("roughness_val", 0.62)
		smat.set_shader_parameter("rim_strength", 0.18)
		smat.set_shader_parameter("rim_color", Color(0.95, 0.98, 1.0, 1.0))
		smat.set_shader_parameter("rim_power", 2.8)
		smat.set_shader_parameter("use_vertex_ao", true)
		smat.set_shader_parameter("metallic_val", 0.0)
		return smat
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = albedo_tex
	mat.vertex_color_use_as_albedo = true
	if normal_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = normal_tex
		mat.normal_scale = 0.55
	mat.roughness = 0.64
	mat.metallic = 0.0
	return mat


func _build_materials() -> void:
	if ResourceLoader.exists(VINYL_SHADER_PATH):
		_vinyl_shader = load(VINYL_SHADER_PATH) as Shader
	_vinyl_mat_cache.clear()

	var ivory_tex: Texture2D = _load_tex_safe(TILE_IVORY_TEX_PATH)
	if ivory_tex == null:
		ivory_tex = _make_tile_texture(
			Color("#EBE6DA"),
			Color("#8BA4B8"),
			Color("#F5F2EA")
		)

	var slate_tex: Texture2D = _load_tex_safe(TILE_SLATE_TEX_PATH)
	if slate_tex == null:
		slate_tex = _make_tile_texture(
			Color("#BFD0DF"),
			Color("#748FA6"),
			Color("#D1DFEB")
		)

	var tile_norm: Texture2D = _load_tex_safe(TILE_NORMAL_TEX_PATH)

	_tile_mat_ivory = _make_tile_vinyl_mat(ivory_tex, tile_norm)
	_tile_mat_slate = _make_tile_vinyl_mat(slate_tex, tile_norm)

	_tile_mat_mid_deck = StandardMaterial3D.new()
	_tile_mat_mid_deck.albedo_color = Color("#EDE9DF")
	_tile_mat_mid_deck.roughness = 0.66
	_tile_mat_mid_deck.metallic = 0.0
	_tile_mat_mid_deck.rim_enabled = true
	_tile_mat_mid_deck.rim = 0.22
	_tile_mat_mid_deck.rim_tint = 0.30

	_ramp_mat_cream = StandardMaterial3D.new()
	_ramp_mat_cream.albedo_color = Color("#EAE4D7")
	_ramp_mat_cream.roughness = 0.72
	_ramp_mat_cream.metallic = 0.0
	_ramp_mat_cream.rim_enabled = true
	_ramp_mat_cream.rim = 0.22
	_ramp_mat_cream.rim_tint = 0.30

	_ramp_mat_stripe = StandardMaterial3D.new()
	_ramp_mat_stripe.albedo_color = Color("#FFD43B")
	_ramp_mat_stripe.roughness = 0.34
	_ramp_mat_stripe.rim_enabled = true
	_ramp_mat_stripe.rim = 0.36
	_ramp_mat_stripe.rim_tint = 0.25

	_navy_trim_mat = StandardMaterial3D.new()
	_navy_trim_mat.albedo_color = Color("#1F3557")
	_navy_trim_mat.roughness = 0.46

	_socket_pad_mat_floor = _make_socket_mat(Color(0.04, 0.72, 0.88, 0.16))
	_socket_pad_mat_wall = _make_socket_mat(Color(0.04, 0.72, 0.88, 0.20))
	_socket_pad_mat_overhead = _make_socket_mat(Color(0.04, 0.72, 0.88, 0.26))
	_socket_frame_mat = _make_socket_mat(Color(0.0, 0.78, 0.92, 0.76))


func _make_socket_mat(col: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.render_priority = 2
	return m


func _build_lighting_and_sky() -> void:
	var is_forward: bool = (RenderingServer.get_current_rendering_method() != "gl_compatibility")

	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#2B92E4")
	sky_mat.sky_horizon_color = Color("#A8DEF9")
	sky_mat.ground_horizon_color = Color("#A8DEF9")
	sky_mat.ground_bottom_color = Color("#5CA8D8")
	sky_mat.sun_angle_max = 22.0
	sky_mat.sun_curve = 0.16

	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#8AC4F0")
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.94 if is_forward else 0.86
	env.tonemap_white = 2.6
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("#A8DEF9")
	env.fog_depth_begin = 68.0
	env.fog_depth_end = 190.0
	env.fog_depth_curve = 1.15
	env.fog_sky_affect = 0.0
	if is_forward:
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.45
		env.ssil_enabled = true
		env.ssil_intensity = 0.65
		env.glow_enabled = true
		env.glow_intensity = 0.30
		env.glow_bloom = 0.14
		env.glow_hdr_threshold = 1.08
	else:
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.glow_enabled = false
	env.sdfgi_enabled = false
	env.ssr_enabled = false
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.14

	_world_env = WorldEnvironment.new()
	_world_env.name = "DaylightEnv"
	_world_env.environment = env
	add_child(_world_env)

	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "SunLight"
	_sun_light.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	_sun_light.light_color = Color("#FFF4E0")
	_sun_light.light_energy = 1.00 if is_forward else 0.94
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun_light.directional_shadow_max_distance = 52.0
	_sun_light.shadow_blur = 1.1
	_sun_light.directional_shadow_blend_splits = true
	add_child(_sun_light)

	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null:
		apply_shadow_quality(int(sm.get("shadow_quality")))


func apply_shadow_quality(q: int) -> void:
	if _sun_light == null:
		return
	match clampi(q, 0, 2):
		0:
			_sun_light.shadow_enabled = true
			_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			_sun_light.directional_shadow_max_distance = 30.0
			_sun_light.shadow_blur = 1.6
		1:
			_sun_light.shadow_enabled = true
			_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_sun_light.directional_shadow_max_distance = 48.0
			_sun_light.shadow_blur = 1.2
		_:
			_sun_light.shadow_enabled = true
			_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_sun_light.directional_shadow_max_distance = 72.0
			_sun_light.shadow_blur = 0.85


func _build_sky_scenery() -> void:
	var scenery_root: Node3D = Node3D.new()
	scenery_root.name = "SkyScenery"
	add_child(scenery_root)

	# Keep upper-left sky relative to the Title camera (-13.8, 7.9, -4.8 -> 0.2, 2.15, -22.5) airy & clean,
	# and keep the Victory Podium showcase window (0, 6.0, -172.0) 100% unobstructed!
	var cloud_specs: Array[Dictionary] = [
		{"pos": Vector3(24.0, 5.2, -26.0), "scale": 2.3, "speed": 0.45, "yaw": 0.18},
		{"pos": Vector3(31.0, 8.2, -54.0), "scale": 2.9, "speed": 0.35, "yaw": -0.16},
		{"pos": Vector3(26.0, -1.0, -76.0), "scale": 2.8, "speed": 0.55, "yaw": 0.22},
		{"pos": Vector3(34.0, 11.2, -108.0), "scale": 3.4, "speed": 0.30, "yaw": -0.20},
		{"pos": Vector3(24.0, 5.8, -138.0), "scale": 3.0, "speed": 0.42, "yaw": 0.14},
		{"pos": Vector3(26.0, 11.8, -196.0), "scale": 3.4, "speed": 0.25, "yaw": -0.18},
		{"pos": Vector3(-28.0, -8.8, -28.0), "scale": 2.1, "speed": 0.50, "yaw": 0.24},
		{"pos": Vector3(-32.0, -4.0, -58.0), "scale": 3.0, "speed": 0.40, "yaw": -0.14},
		{"pos": Vector3(-26.0, 3.0, -94.0), "scale": 2.8, "speed": 0.48, "yaw": 0.16},
		{"pos": Vector3(-36.0, 8.0, -126.0), "scale": 3.4, "speed": 0.32, "yaw": -0.22},
		{"pos": Vector3(-26.0, 10.5, -198.0), "scale": 3.5, "speed": 0.28, "yaw": 0.20},
		{"pos": Vector3(18.0, -9.5, -6.0), "scale": 2.6, "speed": 0.42, "yaw": -0.12},
		{"pos": Vector3(-12.0, -11.0, -44.0), "scale": 3.2, "speed": 0.38, "yaw": 0.10},
		{"pos": Vector3(10.0, -11.5, -96.0), "scale": 3.5, "speed": 0.30, "yaw": -0.15},
		{"pos": Vector3(0.0, -12.0, -136.0), "scale": 3.9, "speed": 0.24, "yaw": 0.08},
		# Soft fluffy cloud cradle positioned cleanly BELOW the Victory Podium base (world Y=5.89)
		{"pos": Vector3(0.0, 2.25, -172.8), "scale": 2.35, "speed": 0.18, "yaw": 0.05},
		{"pos": Vector3(-14.5, 4.0, -187.0), "scale": 2.7, "speed": 0.22, "yaw": -0.15},
		{"pos": Vector3(15.0, 4.4, -189.0), "scale": 2.7, "speed": 0.20, "yaw": 0.15},
	]
	var cloud_scene: PackedScene = _load_course_glb("bg_cloud")
	if cloud_scene != null:
		for i: int in range(cloud_specs.size()):
			var spec: Dictionary = cloud_specs[i]
			var c_node: Node3D = cloud_scene.instantiate() as Node3D
			var base_p: Vector3 = spec.get("pos", Vector3.ZERO) as Vector3
			var sc: float = float(spec.get("scale", 2.0))
			c_node.position = base_p
			c_node.scale = Vector3.ONE * sc
			c_node.rotation.y = float(spec.get("yaw", 0.0))
			_upgrade_glb_materials(c_node, 0.52, 0.32)
			_set_shadow_cast_off(c_node)
			scenery_root.add_child(c_node)
			_clouds.append({
				"node": c_node,
				"base_pos": base_p,
				"speed": float(spec.get("speed", 0.4)),
				"phase": float(i) * 1.13,
			})

	var island_specs: Array[Dictionary] = [
		{"pos": Vector3(26.0, -5.0, -30.0), "scale": 2.1, "yaw": 0.4},
		{"pos": Vector3(36.0, -1.5, -72.0), "scale": 2.7, "yaw": 1.2},
		{"pos": Vector3(28.0, 1.5, -118.0), "scale": 2.5, "yaw": 2.1},
		{"pos": Vector3(22.0, 3.5, -158.0), "scale": 3.2, "yaw": 0.9},
		{"pos": Vector3(-28.0, -8.5, -42.0), "scale": 2.2, "yaw": 1.8},
		{"pos": Vector3(-34.0, -4.5, -86.0), "scale": 2.9, "yaw": 0.2},
		{"pos": Vector3(-30.0, 1.0, -132.0), "scale": 2.6, "yaw": 2.7},
		{"pos": Vector3(-18.0, 3.0, -162.0), "scale": 3.4, "yaw": 1.5},
	]
	var island_scene: PackedScene = _load_course_glb("bg_floating_island")
	if island_scene != null:
		for spec: Dictionary in island_specs:
			var isl: Node3D = island_scene.instantiate() as Node3D
			isl.position = spec.get("pos", Vector3.ZERO) as Vector3
			isl.scale = Vector3.ONE * float(spec.get("scale", 2.0))
			isl.rotation.y = float(spec.get("yaw", 0.0))
			_upgrade_glb_materials(isl, 0.72, 0.30)
			_set_shadow_cast_off(isl)
			scenery_root.add_child(isl)

	# Festive hot air balloons flanking the daylight sky horizon (guarded for Wave 1 export)
	var balloon_scene: PackedScene = _load_course_glb("bg_hot_air_balloon")
	if balloon_scene != null:
		var balloon_specs: Array[Dictionary] = [
			{"pos": Vector3(24.0, 1.8, -36.0), "scale": 1.38, "speed": 0.65, "yaw": 0.35},
			{"pos": Vector3(31.0, 3.0, -88.0), "scale": 1.65, "speed": 0.52, "yaw": 1.40},
			{"pos": Vector3(-25.0, 1.4, -106.0), "scale": 1.55, "speed": 0.58, "yaw": 2.25},
			{"pos": Vector3(13.5, 4.0, -196.0), "scale": 1.45, "speed": 0.48, "yaw": 0.85},
		]
		for i: int in range(balloon_specs.size()):
			var bspec: Dictionary = balloon_specs[i]
			var b_node: Node3D = balloon_scene.instantiate() as Node3D
			var base_p: Vector3 = bspec.get("pos", Vector3.ZERO) as Vector3
			var b_yaw: float = float(bspec.get("yaw", 0.0))
			b_node.position = base_p
			b_node.scale = Vector3.ONE * float(bspec.get("scale", 1.8))
			b_node.rotation.y = b_yaw
			_upgrade_glb_materials(b_node, 0.78, 0.44)
			_set_shadow_cast_off(b_node)
			scenery_root.add_child(b_node)
			_balloons.append({
				"node": b_node,
				"base_pos": base_p,
				"base_yaw": b_yaw,
				"speed": float(bspec.get("speed", 0.55)),
				"phase": float(i) * 1.47,
			})

	# Festive pinwheel towers with smoothly spinning blades (guarded for Wave 1 export)
	var pinwheel_scene: PackedScene = _load_course_glb("bg_pinwheel_tower")
	if pinwheel_scene != null:
		var tower_specs: Array[Dictionary] = [
			{"pos": Vector3(18.5, -2.5, -52.0), "scale": 1.65, "yaw": -0.55, "speed": 1.85},
			{"pos": Vector3(-20.0, -1.5, -72.0), "scale": 1.75, "yaw": 0.65, "speed": -1.65},
			{"pos": Vector3(-13.5, 2.2, -192.0), "scale": 1.45, "yaw": 0.35, "speed": 2.15},
		]
		for tspec: Dictionary in tower_specs:
			var t_node: Node3D = pinwheel_scene.instantiate() as Node3D
			t_node.position = tspec.get("pos", Vector3.ZERO) as Vector3
			t_node.scale = Vector3.ONE * float(tspec.get("scale", 1.6))
			t_node.rotation.y = float(tspec.get("yaw", 0.0))
			_upgrade_glb_materials(t_node, 0.78, 0.42)
			_set_shadow_cast_off(t_node)
			scenery_root.add_child(t_node)
			var blades: Node = t_node.find_child("PinwheelBlades", true, false)
			if blades is Node3D:
				_pinwheels.append({
					"blades": blades as Node3D,
					"speed": float(tspec.get("speed", 1.8)),
				})


func _build_course_geometry() -> void:
	_socket_highlights_root = Node3D.new()
	_socket_highlights_root.name = "SocketHighlights"
	add_child(_socket_highlights_root)

	# 1. Start Deck (Z: +4..-6, top Y=0, protected)
	_build_tiled_deck("StartDeck", [4.0, 2.0, 0.0, -2.0, -4.0, -6.0], 0.0)
	_add_floor_slab_collider("StartSlab", Vector3(0.0, -0.225, -1.0), Vector3(10.0, 0.45, 12.0))
	for x_col: float in FLOOR_COLS:
		_place_rail(Vector3(x_col, 0.0, 5.0), 0.0)
	for z_row: float in [4.0, 2.0, 0.0, -2.0, -4.0, -6.0]:
		_place_rail(Vector3(-5.0, 0.0, z_row), PI * 0.5)
		_place_rail(Vector3(5.0, 0.0, z_row), PI * 0.5)

	# 2. Sector 1: Sweeper Arena (Z: -8..-34, top Y=0)
	var s1_rows: Array[float] = [-8.0, -10.0, -12.0, -14.0, -16.0, -18.0, -20.0, -22.0, -24.0, -26.0, -28.0, -30.0, -32.0, -34.0]
	_build_tiled_deck("Sector1Deck", s1_rows, 0.0)
	_add_floor_slab_collider("Sector1Slab", Vector3(0.0, -0.225, -21.0), Vector3(10.0, 0.45, 28.0))

	var s1_wall_rows: Array[float] = [-14.0, -16.0, -18.0, -26.0, -28.0, -30.0]
	for z_r: float in s1_rows:
		if s1_wall_rows.has(z_r):
			_place_wall_panel_and_socket(Vector3(-5.0, 0.0, z_r), true, 0)
			_place_wall_panel_and_socket(Vector3(5.0, 0.0, z_r), false, 0)
		else:
			_place_rail(Vector3(-5.0, 0.0, z_r), PI * 0.5)
			_place_rail(Vector3(5.0, 0.0, z_r), PI * 0.5)

	# Counter-rotating Sweeper bars
	_place_sweeper(Vector3(0.0, 0.0, -16.0), 1.65, 0.25)
	_place_sweeper(Vector3(0.0, 0.0, -28.0), -1.85, 1.45)

	# Sector 1 overhead gantry at Z = -22
	_place_overhead_arch(Vector3(0.0, 0.0, -22.0), 0)

	# Sector 1 floor sockets (skipping sweeper hub rows -14..-18 and -26..-30 center)
	var s1_floor_sock_rows: Array[float] = [-10.0, -12.0, -20.0, -22.0, -24.0, -32.0, -34.0]
	for z_r: float in s1_floor_sock_rows:
		for x_c: float in FLOOR_COLS:
			_register_floor_socket(Vector3(x_c, 0.0, z_r), 0)

	# 3. Sector 2: Dual Sunshine-Yellow Seesaw Bridge (Z: -35..-61)
	_build_ramp("SeesawEntryRamp", Vector3(0.0, 0.0, -35.0), Vector3(0.0, 0.85, -39.6), 9.6)
	_place_seesaw(Vector3(-2.35, 0.0, -43.5), 0.12)
	_place_seesaw(Vector3(2.35, 0.0, -43.5), -0.14)
	_build_solid_box_deck("SeesawMidDeck", Vector3(0.0, 0.63, -48.0), Vector3(9.4, 0.44, 1.65))
	_place_seesaw(Vector3(-2.35, 0.0, -52.5), -0.10)
	_place_seesaw(Vector3(2.35, 0.0, -52.5), 0.13)
	_build_ramp("SeesawExitRamp", Vector3(0.0, 0.85, -56.4), Vector3(0.0, 0.0, -61.0), 9.6)

	# 4. Checkpoint 1 Deck (Z: -62..-66, protected)
	_build_tiled_deck("CP1Deck", [-62.0, -64.0, -66.0], 0.0)
	_add_floor_slab_collider("CP1Slab", Vector3(0.0, -0.225, -64.0), Vector3(10.0, 0.45, 6.0))
	for z_r: float in [-62.0, -64.0, -66.0]:
		_place_rail(Vector3(-5.0, 0.0, z_r), PI * 0.5)
		_place_rail(Vector3(5.0, 0.0, z_r), PI * 0.5)
	_place_static_arch("checkpoint_arch", Vector3(0.0, 0.0, CHECKPOINT_1_Z))

	# 5. Sector 3: Pusher Corridor & Overhead Gauntlet (Z: -68..-96)
	var s3_rows: Array[float] = [-68.0, -70.0, -72.0, -74.0, -76.0, -78.0, -80.0, -82.0, -84.0, -86.0, -88.0, -90.0, -92.0, -94.0, -96.0]
	_build_tiled_deck("Sector3Deck", s3_rows, 0.0)
	_add_floor_slab_collider("Sector3Slab", Vector3(0.0, -0.225, -82.0), Vector3(10.0, 0.45, 30.0))

	var s3_wall_rows: Array[float] = [-70.0, -72.0, -74.0, -76.0, -80.0, -82.0, -84.0, -86.0, -90.0, -92.0, -94.0]
	for z_r: float in s3_rows:
		if s3_wall_rows.has(z_r):
			_place_wall_panel_and_socket(Vector3(-5.0, 0.0, z_r), true, 1)
			_place_wall_panel_and_socket(Vector3(5.0, 0.0, z_r), false, 1)
		else:
			_place_rail(Vector3(-5.0, 0.0, z_r), PI * 0.5)
			_place_rail(Vector3(5.0, 0.0, z_r), PI * 0.5)

	# 3 alternating sliding pusher gates
	_place_pusher_gate(Vector3(0.0, 0.0, -74.0), 3.0, 1.35, 0.0)
	_place_pusher_gate(Vector3(0.0, 0.0, -84.0), 3.0, 1.45, PI)
	_place_pusher_gate(Vector3(0.0, 0.0, -94.0), 3.0, 1.65, PI * 0.5)

	# 2 Overhead gantries (6 ceiling sockets total in Sector 3)
	_place_overhead_arch(Vector3(0.0, 0.0, -78.0), 1)
	_place_overhead_arch(Vector3(0.0, 0.0, -88.0), 1)

	var s3_floor_sock_rows: Array[float] = [-70.0, -72.0, -76.0, -78.0, -80.0, -82.0, -86.0, -88.0, -90.0, -92.0, -96.0]
	for z_r: float in s3_floor_sock_rows:
		for x_c: float in FLOOR_COLS:
			_register_floor_socket(Vector3(x_c, 0.0, z_r), 1)

	# 6. Checkpoint 2 Deck (Z: -98..-102, protected)
	_build_tiled_deck("CP2Deck", [-98.0, -100.0, -102.0], 0.0)
	_add_floor_slab_collider("CP2Slab", Vector3(0.0, -0.225, -100.0), Vector3(10.0, 0.45, 6.0))
	for z_r: float in [-98.0, -100.0, -102.0]:
		_place_rail(Vector3(-5.0, 0.0, z_r), PI * 0.5)
		_place_rail(Vector3(5.0, 0.0, z_r), PI * 0.5)
	_place_static_arch("checkpoint_arch", Vector3(0.0, 0.0, CHECKPOINT_2_Z))

	# 7. Sector 4: Bouncy Bumper Plaza (Z: -104..-124)
	var s4_rows: Array[float] = [-104.0, -106.0, -108.0, -110.0, -112.0, -114.0, -116.0, -118.0, -120.0, -122.0, -124.0]
	_build_tiled_deck("Sector4Deck", s4_rows, 0.0)
	_add_floor_slab_collider("Sector4Slab", Vector3(0.0, -0.225, -114.0), Vector3(10.0, 0.45, 22.0))

	var s4_wall_rows: Array[float] = [-106.0, -110.0, -112.0, -116.0, -118.0, -122.0]
	for z_r: float in s4_rows:
		if s4_wall_rows.has(z_r):
			_place_wall_panel_and_socket(Vector3(-5.0, 0.0, z_r), true, 2)
			_place_wall_panel_and_socket(Vector3(5.0, 0.0, z_r), false, 2)
		else:
			_place_rail(Vector3(-5.0, 0.0, z_r), PI * 0.5)
			_place_rail(Vector3(5.0, 0.0, z_r), PI * 0.5)

	# 5 bouncy tangerine bumper pillars
	var bumper_positions: Array[Vector3] = [
		Vector3(-2.8, 0.0, -108.0),
		Vector3(2.8, 0.0, -108.0),
		Vector3(0.0, 0.0, -114.0),
		Vector3(-2.8, 0.0, -120.0),
		Vector3(2.8, 0.0, -120.0),
	]
	for bp: Vector3 in bumper_positions:
		_place_bumper_pillar(bp)

	# Overhead arch cleanly separated from center bumper
	_place_overhead_arch(Vector3(0.0, 0.0, -111.0), 2)

	var s4_floor_sock_rows: Array[float] = [-106.0, -110.0, -112.0, -116.0, -118.0, -122.0, -124.0]
	for z_r: float in s4_floor_sock_rows:
		for x_c: float in FLOOR_COLS:
			_register_floor_socket(Vector3(x_c, 0.0, z_r), 2)

	# 8. Sector 5: Launch Ramp & Finish Crown Plaza (Z: -125..-142, protected)
	_build_ramp("FinishLaunchRamp", Vector3(0.0, 0.0, -125.0), Vector3(0.0, FINISH_Y, -131.0), 10.0)
	_build_tiled_deck("FinishPlaza", [-132.0, -134.0, -136.0, -138.0, -140.0, -142.0], FINISH_Y)
	_add_floor_slab_collider("FinishSlab", Vector3(0.0, FINISH_Y - 0.225, -137.0), Vector3(10.0, 0.45, 12.0))
	for z_r: float in [-132.0, -134.0, -136.0, -138.0, -140.0, -142.0]:
		_place_rail(Vector3(-5.0, FINISH_Y, z_r), PI * 0.5)
		_place_rail(Vector3(5.0, FINISH_Y, z_r), PI * 0.5)
	for x_col: float in FLOOR_COLS:
		_place_rail(Vector3(x_col, FINISH_Y, -143.0), 0.0)

	var finish_scene: PackedScene = _load_course_glb("finish_crown_arch")
	if finish_scene != null:
		var fin_node: Node3D = finish_scene.instantiate() as Node3D
		fin_node.name = "FinishCrownArch"
		fin_node.position = Vector3(0.0, FINISH_Y, FINISH_Z)
		_upgrade_glb_materials(fin_node, 0.85, 0.46)
		add_child(fin_node)
		var crown_found: Node = fin_node.find_child("CrownMesh", true, false)
		if crown_found is Node3D:
			_crown_mesh = crown_found as Node3D
		# Pillar colliders matching arch outer posts at X=+-4.7
		_add_box_pillar_collider(Vector3(-4.7, FINISH_Y + 2.5, FINISH_Z), Vector3(1.1, 5.0, 1.1))
		_add_box_pillar_collider(Vector3(4.7, FINISH_Y + 2.5, FINISH_Z), Vector3(1.1, 5.0, 1.1))


func _build_victory_podium() -> void:
	_podium_root = Node3D.new()
	_podium_root.name = "VictoryPodiumStage"
	_podium_root.position = PODIUM_CENTER
	add_child(_podium_root)

	var podium_scene: PackedScene = _load_course_glb("victory_podium_3d")
	if podium_scene != null:
		var p_model: Node3D = podium_scene.instantiate() as Node3D
		p_model.name = "VictoryPodiumModel"
		_upgrade_glb_materials(p_model, 0.82, 0.48)
		_podium_root.add_child(p_model)
	else:
		# Vibrant geometric fallback stage matching exact 1st/2nd/3rd heights
		var cloud_mat: StandardMaterial3D = StandardMaterial3D.new()
		cloud_mat.albedo_color = Color("#F5FAFF")
		cloud_mat.roughness = 0.92
		var cloud_mesh: SphereMesh = SphereMesh.new()
		cloud_mesh.radius = 1.45
		cloud_mesh.height = 1.55
		cloud_mesh.radial_segments = 14
		cloud_mesh.rings = 8
		var puff_offsets: Array[Vector3] = [
			Vector3(-3.3, -0.35, 0.2), Vector3(-1.8, -0.42, 0.7), Vector3(0.0, -0.38, 0.9),
			Vector3(1.8, -0.42, 0.7), Vector3(3.3, -0.35, 0.2), Vector3(-2.6, -0.45, -1.0),
			Vector3(0.0, -0.40, -1.1), Vector3(2.6, -0.45, -1.0),
		]
		for po: Vector3 in puff_offsets:
			var cp: MeshInstance3D = MeshInstance3D.new()
			cp.mesh = cloud_mesh
			cp.position = po
			cp.scale = Vector3(1.25, 0.72, 1.05)
			cp.material_override = cloud_mat
			cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_podium_root.add_child(cp)

		_add_podium_block(Vector3(0.0, 0.80, 0.0), Vector3(2.15, 1.60, 1.95), Color("#FFF8EB"), Color("#FFD43B"))
		_add_podium_block(Vector3(-2.35, 0.55, 0.0), Vector3(2.00, 1.10, 1.85), Color("#EBF7FF"), Color("#38BDF8"))
		_add_podium_block(Vector3(2.35, 0.39, 0.0), Vector3(2.00, 0.78, 1.85), Color("#FFF1E6"), Color("#FF7A1A"))

	# Layer-1 top deck colliders so radial ContactShadow projects cleanly under Top 3 dancers
	_add_static_box_child(_podium_root, Vector3(0.0, 1.50, 0.0), Vector3(2.20, 0.20, 2.00))
	_add_static_box_child(_podium_root, Vector3(-2.35, 1.00, 0.0), Vector3(2.05, 0.20, 1.90))
	_add_static_box_child(_podium_root, Vector3(2.35, 0.68, 0.0), Vector3(2.05, 0.20, 1.90))

	_build_podium_confetti()


func _add_podium_block(center_local: Vector3, sz: Vector3, body_col: Color, rim_col: Color) -> void:
	var body_mat: StandardMaterial3D = StandardMaterial3D.new()
	body_mat.albedo_color = body_col
	body_mat.roughness = 0.42
	var body_mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	body_mi.mesh = bm
	body_mi.position = center_local
	body_mi.material_override = body_mat
	_podium_root.add_child(body_mi)

	var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
	rim_mat.albedo_color = rim_col
	rim_mat.roughness = 0.28
	rim_mat.clearcoat_enabled = true
	rim_mat.clearcoat = 0.4
	var rim_mi: MeshInstance3D = MeshInstance3D.new()
	var rm: BoxMesh = BoxMesh.new()
	rm.size = Vector3(sz.x + 0.14, 0.20, sz.z + 0.14)
	rim_mi.mesh = rm
	rim_mi.position = Vector3(center_local.x, center_local.y + sz.y * 0.5 - 0.10, center_local.z)
	rim_mi.material_override = rim_mat
	_podium_root.add_child(rim_mi)

	var stripe_mi: MeshInstance3D = MeshInstance3D.new()
	var sm: BoxMesh = BoxMesh.new()
	sm.size = Vector3(sz.x + 0.06, 0.16, sz.z + 0.06)
	stripe_mi.mesh = sm
	stripe_mi.position = Vector3(center_local.x, center_local.y - sz.y * 0.5 + 0.08, center_local.z)
	stripe_mi.material_override = rim_mat
	_podium_root.add_child(stripe_mi)


func _build_podium_confetti() -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = CONFETTI_COUNT

	var rib_mesh: BoxMesh = BoxMesh.new()
	rib_mesh.size = Vector3(0.14, 0.025, 0.34)
	mm.mesh = rib_mesh

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_confetti_mm_inst = MultiMeshInstance3D.new()
	_confetti_mm_inst.name = "PodiumConfetti"
	_confetti_mm_inst.multimesh = mm
	_confetti_mm_inst.material_override = mat
	_confetti_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_confetti_mm_inst.visible = false
	_podium_root.add_child(_confetti_mm_inst)

	var palette: Array[Color] = [
		Color("#FF4F87"), Color("#FFD43B"), Color("#00F0FF"),
		Color("#22C55E"), Color("#FF7A1A"), Color("#7C3AED"), Color("#FFFFFF"),
	]
	_confetti_data.clear()
	for i: int in range(CONFETTI_COUNT):
		var col: Color = palette[i % palette.size()]
		var base_x: float = randf_range(-5.8, 5.8)
		var base_y: float = randf_range(0.6, 6.2)
		var base_z: float = randf_range(-3.0, 3.2)
		var fall_spd: float = randf_range(1.1, 2.3)
		var sway_amp: float = randf_range(0.25, 0.72)
		var phase: float = randf_range(0.0, TAU)
		var spin: Vector3 = Vector3(randf_range(2.2, 5.6), randf_range(1.4, 4.2), randf_range(2.0, 5.0))
		_confetti_data.append({
			"base_x": base_x,
			"y": base_y,
			"z": base_z,
			"fall_spd": fall_spd,
			"sway_amp": sway_amp,
			"phase": phase,
			"spin": spin,
		})
		mm.set_instance_color(i, col)
	_update_confetti_transforms(0.0)


func _update_confetti_transforms(delta: float) -> void:
	if _confetti_mm_inst == null or _confetti_mm_inst.multimesh == null:
		return
	var mm: MultiMesh = _confetti_mm_inst.multimesh
	for i: int in range(_confetti_data.size()):
		var d: Dictionary = _confetti_data[i]
		var y_val: float = float(d.get("y", 4.0)) - float(d.get("fall_spd", 1.5)) * delta
		if y_val < 0.2:
			y_val = randf_range(5.6, 6.8)
		d["y"] = y_val
		var ph: float = float(d.get("phase", 0.0))
		var bx: float = float(d.get("base_x", 0.0)) + sin(_anim_time * 1.9 + ph) * float(d.get("sway_amp", 0.4))
		var bz: float = float(d.get("z", 0.0)) + cos(_anim_time * 1.4 + ph) * 0.25
		var sp: Vector3 = d.get("spin", Vector3.ONE) as Vector3
		var b: Basis = Basis.from_euler(Vector3(
			_anim_time * sp.x + ph,
			_anim_time * sp.y + ph * 0.7,
			_anim_time * sp.z
		))
		mm.set_instance_transform(i, Transform3D(b, Vector3(bx, y_val, bz)))


func get_podium_spots() -> Array[Vector3]:
	return [
		PODIUM_CENTER + Vector3(0.0, 1.60, 0.0),
		PODIUM_CENTER + Vector3(-2.35, 1.10, 0.0),
		PODIUM_CENTER + Vector3(2.35, 0.78, 0.0),
	]


func get_podium_camera_pose() -> Dictionary:
	return {
		"pos": PODIUM_CENTER + Vector3(0.35, 1.85, 12.6),
		"look_at": PODIUM_CENTER + Vector3(0.0, 0.72, 0.0),
		"fov": 46.0,
	}


func set_podium_confetti_active(active: bool) -> void:
	_podium_confetti_active = active
	if _confetti_mm_inst != null:
		_confetti_mm_inst.visible = active
		if active:
			_update_confetti_transforms(0.0)


func _build_narrow_lane_rails() -> void:
	_narrow_rails_root = Node3D.new()
	_narrow_rails_root.name = "NarrowLaneRails"
	add_child(_narrow_rails_root)

	var narrow_z_rows: Array[float] = [4.0, 2.0, 0.0, -2.0, -4.0, -6.0, -62.0, -64.0, -66.0, -98.0, -100.0, -102.0]
	var rail_scene: PackedScene = _load_course_glb("rail_guard_2m")
	for z_r: float in narrow_z_rows:
		for sx: float in [-3.0, 3.0]:
			if rail_scene != null:
				var r: Node3D = rail_scene.instantiate() as Node3D
				r.position = Vector3(sx, 0.0, z_r)
				r.rotation.y = PI * 0.5
				_upgrade_glb_materials(r, 0.82, 0.36)
				_narrow_rails_root.add_child(r)
			_add_static_box_child(_narrow_rails_root, Vector3(sx, 0.45, z_r), Vector3(0.24, 0.90, 2.02))
	_narrow_rails_root.visible = false
	_set_colliders_disabled(_narrow_rails_root, true)


func configure_lane_width(player_count: int) -> void:
	var use_narrow: bool = player_count <= 3
	if _narrow_rails_root != null:
		_narrow_rails_root.visible = use_narrow
		_set_colliders_disabled(_narrow_rails_root, not use_narrow)


func _build_tiled_deck(deck_name: String, z_rows: Array[float], top_y: float) -> void:
	var tile_scene: PackedScene = _load_course_glb("tile_floor_2x2")
	var grp: Node3D = Node3D.new()
	grp.name = deck_name
	add_child(grp)

	if tile_scene == null:
		return

	for r_idx: int in range(z_rows.size()):
		var z_val: float = z_rows[r_idx]
		for c_idx: int in range(FLOOR_COLS.size()):
			var x_val: float = FLOOR_COLS[c_idx]
			var t: Node3D = tile_scene.instantiate() as Node3D
			t.position = Vector3(x_val, top_y, z_val)
			var use_ivory: bool = ((r_idx + c_idx) % 2) == 0
			_apply_tile_materials(t, _tile_mat_ivory if use_ivory else _tile_mat_slate)
			grp.add_child(t)


func _build_solid_box_deck(node_name: String, center_pos: Vector3, size_v: Vector3) -> void:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = center_pos
	add_child(sb)

	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size_v
	mi.mesh = bm
	mi.material_override = _tile_mat_mid_deck
	sb.add_child(mi)

	var stripe: MeshInstance3D = MeshInstance3D.new()
	var sm: BoxMesh = BoxMesh.new()
	sm.size = Vector3(size_v.x + 0.1, 0.10, size_v.z + 0.08)
	stripe.mesh = sm
	stripe.material_override = _navy_trim_mat
	stripe.position = Vector3(0.0, -size_v.y * 0.5 + 0.05, 0.0)
	sb.add_child(stripe)

	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = size_v
	cs.shape = bs
	sb.add_child(cs)


func _build_ramp(node_name: String, start_pt: Vector3, end_pt: Vector3, width: float) -> void:
	var delta_v: Vector3 = end_pt - start_pt
	var length: float = Vector2(delta_v.z, delta_v.y).length()
	var pitch: float = atan2(delta_v.y, -delta_v.z)
	var thickness: float = 0.42
	var mid: Vector3 = (start_pt + end_pt) * 0.5

	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = mid + Vector3(0.0, -thickness * 0.5 * cos(pitch), 0.0)
	sb.rotation.x = pitch
	add_child(sb)

	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(width, thickness, length + 0.18)
	mi.mesh = bm
	mi.material_override = _ramp_mat_cream
	sb.add_child(mi)

	for sx: float in [-1.8, 0.0, 1.8]:
		var stripe: MeshInstance3D = MeshInstance3D.new()
		var sm: BoxMesh = BoxMesh.new()
		sm.size = Vector3(0.75, 0.04, length * 0.78)
		stripe.mesh = sm
		stripe.material_override = _ramp_mat_stripe
		stripe.position = Vector3(sx, thickness * 0.5 + 0.015, 0.0)
		sb.add_child(stripe)

	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = Vector3(width, thickness, length + 0.25)
	cs.shape = bs
	sb.add_child(cs)


func _place_rail(pos: Vector3, yaw: float) -> void:
	var rail_scene: PackedScene = _load_course_glb("rail_guard_2m")
	if rail_scene != null:
		var r: Node3D = rail_scene.instantiate() as Node3D
		r.position = pos
		r.rotation.y = yaw
		_upgrade_glb_materials(r, 0.82, 0.36)
		add_child(r)
	var col_size: Vector3 = Vector3(0.24, 0.90, 2.02) if absf(sin(yaw)) > 0.5 else Vector3(2.02, 0.90, 0.24)
	_add_static_box_child(self, pos + Vector3(0.0, 0.45, 0.0), col_size)


func _place_wall_panel_and_socket(base_pos: Vector3, is_left_wall: bool, sector_idx: int) -> void:
	var wall_scene: PackedScene = _load_course_glb("wall_trap_panel_2x2")
	var yaw: float = PI * 0.5 if is_left_wall else -PI * 0.5
	var normal: Vector3 = Vector3.RIGHT if is_left_wall else Vector3.LEFT
	if wall_scene != null:
		var w: Node3D = wall_scene.instantiate() as Node3D
		w.position = base_pos
		w.rotation.y = yaw
		_upgrade_glb_materials(w, 0.85, 0.40)
		add_child(w)
	# Solid backing collider
	_add_static_box_child(self, base_pos + Vector3(0.0, 1.0, 0.0), Vector3(0.38, 2.0, 2.02))

	# Wall socket positioned flush against front cyan socket face (local Z = +0.20)
	var sock_pos: Vector3 = base_pos + normal * 0.20 + Vector3(0.0, 1.0, 0.0)
	var sid: String = "w_%s_%d" % ["L" if is_left_wall else "R", int(round(-base_pos.z))]
	_register_socket(sid, sector_idx, "wall", sock_pos, normal, "w_%d" % int(round(base_pos.z)))


func _place_overhead_arch(base_pos: Vector3, sector_idx: int) -> void:
	var arch_scene: PackedScene = _load_course_glb("overhead_beam_arch")
	if arch_scene != null:
		var a: Node3D = arch_scene.instantiate() as Node3D
		a.position = base_pos
		_upgrade_glb_materials(a, 0.85, 0.40)
		add_child(a)
	_add_box_pillar_collider(base_pos + Vector3(-4.7, 2.25, 0.0), Vector3(0.85, 4.5, 0.95))
	_add_box_pillar_collider(base_pos + Vector3(4.7, 2.25, 0.0), Vector3(0.85, 4.5, 0.95))

	for x_pad: float in [-3.0, 0.0, 3.0]:
		var sid: String = "o_%d_%d" % [int(round(x_pad)), int(round(-base_pos.z))]
		_register_socket(
			sid,
			sector_idx,
			"overhead",
			base_pos + Vector3(x_pad, 4.50, 0.0),
			Vector3.DOWN,
			"o_%d" % int(round(base_pos.z))
		)


func _place_static_arch(stem: String, base_pos: Vector3) -> void:
	var arch_scene: PackedScene = _load_course_glb(stem)
	if arch_scene != null:
		var a: Node3D = arch_scene.instantiate() as Node3D
		a.position = base_pos
		_upgrade_glb_materials(a, 0.85, 0.44)
		add_child(a)
	_add_box_pillar_collider(base_pos + Vector3(-4.7, 2.5, 0.0), Vector3(0.95, 5.0, 0.95))
	_add_box_pillar_collider(base_pos + Vector3(4.7, 2.5, 0.0), Vector3(0.95, 5.0, 0.95))


func _place_sweeper(pos: Vector3, speed_rad: float, initial_angle: float) -> void:
	var scene: PackedScene = _load_course_glb("obs_sweeper_bar")
	var arm: Node3D = null
	if scene != null:
		var root_n: Node3D = scene.instantiate() as Node3D
		root_n.position = pos
		_upgrade_glb_materials(root_n, 0.85, 0.48)
		add_child(root_n)
		var found: Node = root_n.find_child("SweeperArm", true, false)
		if found is Node3D:
			arm = found as Node3D
			arm.rotation.y = initial_angle
	# Solid hub cylinder so racers don't walk inside the pivot
	var sb: StaticBody3D = StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos + Vector3(0.0, 0.45, 0.0)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.56
	cyl.height = 0.90
	cs.shape = cyl
	sb.add_child(cs)
	add_child(sb)

	_sweepers.append({
		"origin": pos,
		"arm": arm,
		"speed": speed_rad,
		"angle": initial_angle,
		"half_len": 3.15,
	})


func _place_seesaw(pos: Vector3, init_tilt: float) -> void:
	var scene: PackedScene = _load_course_glb("obs_seesaw_plank")
	var deck_visual: Node3D = null
	if scene != null:
		var root_n: Node3D = scene.instantiate() as Node3D
		root_n.position = pos
		_upgrade_glb_materials(root_n, 0.85, 0.46)
		add_child(root_n)
		var found: Node = root_n.find_child("SeesawDeck", true, false)
		if found is Node3D:
			deck_visual = found as Node3D
			deck_visual.rotation.z = init_tilt

	# Pedestal foundation cap beneath cradle
	var cap: MeshInstance3D = MeshInstance3D.new()
	var cm: BoxMesh = BoxMesh.new()
	cm.size = Vector3(1.6, 0.36, 4.1)
	cap.mesh = cm
	cap.material_override = _navy_trim_mat
	cap.position = pos + Vector3(0.0, -0.18, 0.0)
	add_child(cap)

	var body: AnimatableBody3D = AnimatableBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos + Vector3(0.0, 0.72, 0.0)
	body.rotation.z = init_tilt
	body.sync_to_physics = false
	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = Vector3(4.0, 0.38, 7.5)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)

	_seesaws.append({
		"origin": pos,
		"deck": deck_visual,
		"body": body,
		"tilt": init_tilt,
		"tilt_vel": 0.0,
		"bias": init_tilt,
	})


func _place_pusher_gate(base_pos: Vector3, amp_x: float, speed_rad: float, phase: float) -> void:
	var scene: PackedScene = _load_course_glb("obs_pusher_gate")
	var gate_body: AnimatableBody3D = AnimatableBody3D.new()
	gate_body.collision_layer = 1
	gate_body.collision_mask = 0
	gate_body.position = base_pos + Vector3(sin(phase) * amp_x, 0.0, 0.0)
	gate_body.sync_to_physics = false
	if scene != null:
		var visual: Node3D = scene.instantiate() as Node3D
		_upgrade_glb_materials(visual, 0.85, 0.48)
		gate_body.add_child(visual)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = Vector3(3.8, 2.2, 0.7)
	cs.shape = bs
	cs.position = Vector3(0.0, 1.1, 0.0)
	gate_body.add_child(cs)
	add_child(gate_body)

	_pushers.append({
		"body": gate_body,
		"base_pos": base_pos,
		"amp_x": amp_x,
		"speed": speed_rad,
		"phase": phase,
		"last_x": gate_body.position.x,
	})


func _place_bumper_pillar(pos: Vector3) -> void:
	var scene: PackedScene = _load_course_glb("obs_bumper_pillar")
	var visual: Node3D = null
	if scene != null:
		visual = scene.instantiate() as Node3D
		visual.position = pos
		_upgrade_glb_materials(visual, 0.85, 0.50)
		add_child(visual)
	var sb: StaticBody3D = StaticBody3D.new()
	sb.collision_layer = 1
	sb.position = pos + Vector3(0.0, 0.9, 0.0)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 0.74
	cyl.height = 1.8
	cs.shape = cyl
	sb.add_child(cs)
	add_child(sb)

	_bumpers.append({
		"pos": pos,
		"visual": visual,
		"pulse": 0.0,
	})


func _register_floor_socket(pos: Vector3, sector_idx: int) -> void:
	var r_key: String = "f_%d" % int(round(-pos.z))
	var sid: String = "f_%d_%d" % [int(round(pos.x)), int(round(-pos.z))]
	_floor_row_totals[r_key] = int(_floor_row_totals.get(r_key, 0)) + 1
	_register_socket(sid, sector_idx, "floor", pos, Vector3.UP, r_key)


func _register_socket(
	sid: String,
	sector_idx: int,
	surface: String,
	pos: Vector3,
	normal: Vector3,
	row_key: String
) -> void:
	# Layer-8 raycast collider for crisp OMD surface snapping
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Sock_%s" % sid
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(TRAP_SOCKET_LAYER_NUM, true)
	body.position = pos
	body.set_meta("socket_id", sid)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	if surface == "wall":
		bs.size = Vector3(0.32, 1.92, 1.92)
	elif surface == "overhead":
		bs.size = Vector3(1.92, 0.45, 1.92)
		cs.position = Vector3(0.0, -0.15, 0.0)
	else:
		bs.size = Vector3(1.96, 0.20, 1.96)
		cs.position = Vector3(0.0, 0.08, 0.0)
	cs.shape = bs
	body.add_child(cs)
	add_child(body)

	# Glowing cyan highlight pad visible during PREP
	var hl_root: Node3D = Node3D.new()
	hl_root.position = pos
	var pad: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(1.86, 1.86)
	pad.mesh = pm
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if surface == "wall":
		pad.material_override = _socket_pad_mat_wall
		var yaw: float = atan2(normal.x, normal.z)
		hl_root.rotation.y = yaw
		pad.rotation.x = PI * 0.5
		pad.position = Vector3(0.0, 0.0, 0.03)
	elif surface == "overhead":
		pad.material_override = _socket_pad_mat_overhead
		pad.position = Vector3(0.0, -0.05, 0.0)
	else:
		pad.material_override = _socket_pad_mat_floor
		pad.position = Vector3(0.0, 0.025, 0.0)
	hl_root.add_child(pad)

	# Crisp outer grid border
	var border_h: BoxMesh = BoxMesh.new()
	border_h.size = Vector3(1.88, 0.03, 0.065)
	var border_v: BoxMesh = BoxMesh.new()
	border_v.size = Vector3(0.065, 0.03, 1.88)
	var b_pos: Array[Vector3] = [
		Vector3(0.0, 0.035, -0.91),
		Vector3(0.0, 0.035, 0.91),
		Vector3(-0.91, 0.035, 0.0),
		Vector3(0.91, 0.035, 0.0),
	]
	for i: int in range(4):
		var bm: MeshInstance3D = MeshInstance3D.new()
		bm.mesh = border_h if i < 2 else border_v
		bm.material_override = _socket_frame_mat
		bm.position = b_pos[i]
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if surface == "wall":
			var wp: Vector3 = b_pos[i]
			bm.position = Vector3(wp.x, -wp.z, 0.04)
			bm.rotation.x = PI * 0.5
		elif surface == "overhead":
			bm.position.y = -0.06
		hl_root.add_child(bm)

	_socket_highlights_root.add_child(hl_root)

	var entry: Dictionary = {
		"id": sid,
		"sector": sector_idx,
		"surface": surface,
		"position": pos,
		"normal": normal.normalized(),
		"row_key": row_key,
		"occupied": false,
		"trap_instance_id": "",
		"highlight_node": hl_root,
		"collider": body,
	}
	sockets.append(entry)
	_socket_by_id[sid] = entry


func get_socket(socket_id: String) -> Dictionary:
	var s_v: Variant = _socket_by_id.get(socket_id, {})
	return s_v as Dictionary if typeof(s_v) == TYPE_DICTIONARY else {}


func find_nearest_socket_for_pos(world_pos: Vector3, surface: String, max_dist: float = 2.6) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = max_dist
	for s: Dictionary in sockets:
		if str(s.get("surface", "")) != surface:
			continue
		if bool(s.get("occupied", false)):
			continue
		var sp: Vector3 = s.get("position", Vector3.ZERO) as Vector3
		var d: float = sp.distance_to(world_pos)
		if d < best_d:
			best_d = d
			best = s
	return best


func validate_socket_placement(socket_id: String, trap_id: String) -> Dictionary:
	if not _socket_by_id.has(socket_id):
		return {"ok": false, "error_key": "ui.trap.err_out_of_zone"}
	var s: Dictionary = _socket_by_id[socket_id] as Dictionary
	if bool(s.get("occupied", false)):
		return {"ok": false, "error_key": "ui.trap.err_overlap"}

	var expected_surface: String = "floor"
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null and ms.has_method("get_trap_def"):
		var tdef_v: Variant = ms.call("get_trap_def", trap_id)
		if typeof(tdef_v) == TYPE_DICTIONARY:
			expected_surface = str((tdef_v as Dictionary).get("surface", "floor"))
	if str(s.get("surface", "")) != expected_surface:
		return {"ok": false, "error_key": "ui.trap.err_surface"}

	# Open Clearance Lane Rule: never block 100% of a floor row
	if expected_surface == "floor":
		var r_key: String = str(s.get("row_key", ""))
		var row_total: int = int(_floor_row_totals.get(r_key, 5))
		var row_occ: int = 0
		for other: Dictionary in sockets:
			if str(other.get("surface", "")) == "floor" and str(other.get("row_key", "")) == r_key:
				if bool(other.get("occupied", false)):
					row_occ += 1
		if row_occ + 1 >= row_total:
			return {"ok": false, "error_key": "ui.trap.err_lane_blocked"}

	return {"ok": true, "error_key": ""}


func mark_socket_occupied(socket_id: String, trap_instance_id: String) -> void:
	if not _socket_by_id.has(socket_id):
		return
	var s: Dictionary = _socket_by_id[socket_id] as Dictionary
	s["occupied"] = true
	s["trap_instance_id"] = trap_instance_id
	_socket_by_id[socket_id] = s
	var hl: Node3D = s.get("highlight_node") as Node3D
	if hl != null:
		hl.visible = false


func clear_all_socket_occupancy() -> void:
	for s: Dictionary in sockets:
		s["occupied"] = false
		s["trap_instance_id"] = ""
		var hl: Node3D = s.get("highlight_node") as Node3D
		if hl != null:
			hl.visible = _prep_highlights_on


func set_prep_highlights_visible(show_hl: bool, filter_surface: String = "") -> void:
	_prep_highlights_on = show_hl
	for s: Dictionary in sockets:
		var hl: Node3D = s.get("highlight_node") as Node3D
		if hl == null:
			continue
		if not show_hl or bool(s.get("occupied", false)):
			hl.visible = false
		elif filter_surface.is_empty():
			hl.visible = true
		else:
			hl.visible = (str(s.get("surface", "")) == filter_surface)


func get_sector_anchor(idx: int) -> Vector3:
	match clampi(idx, 0, 2):
		0:
			return Vector3(0.0, 0.25, -8.5)
		1:
			return Vector3(0.0, 0.25, -67.5)
		_:
			return Vector3(0.0, 0.25, -103.5)


func get_checkpoint_pos(idx: int) -> Vector3:
	match clampi(idx, 0, 2):
		0:
			return Vector3(0.0, 0.25, 1.0)
		1:
			return Vector3(0.0, 0.25, CHECKPOINT_1_Z)
		_:
			return Vector3(0.0, 0.25, CHECKPOINT_2_Z)


func clamp_camera_clearance(desired_pos: Vector3) -> Vector3:
	var out: Vector3 = desired_pos
	for arch_z: float in [-22.0, -78.0, -88.0, -111.0, CHECKPOINT_1_Z, CHECKPOINT_2_Z, FINISH_Z]:
		if absf(out.z - arch_z) <= 1.85 and out.y >= 3.55 and out.y <= 6.2:
			out.y = 3.45
	return out


func get_spawn_positions(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var wide_xs: Array[float] = []
	if count > 3:
		wide_xs = [-3.0, -1.0, 1.0, 3.0]
	else:
		wide_xs = [-1.6, 0.0, 1.6]
	var cols: int = wide_xs.size()
	for i: int in range(count):
		var col: int = i % cols
		var row: int = i / cols
		var x_pos: float = wide_xs[col]
		var z_pos: float = 0.5 + float(row) * 2.1
		out.append(Vector3(x_pos, 0.15, z_pos))
	return out


func set_capture_obstacles(sweeper_angle: float, seesaw_tilt: float, pusher_phase: float, crown_angle: float) -> void:
	_capture_lock = true
	for i: int in range(_sweepers.size()):
		var sw: Dictionary = _sweepers[i]
		var arm: Node3D = sw.get("arm") as Node3D
		if arm != null:
			arm.rotation.y = sweeper_angle if i == 0 else -sweeper_angle + 0.65
	for i: int in range(_seesaws.size()):
		var ss: Dictionary = _seesaws[i]
		var t: float = seesaw_tilt if (i % 2 == 0) else -seesaw_tilt * 0.8
		var dk: Node3D = ss.get("deck") as Node3D
		var bd: AnimatableBody3D = ss.get("body") as AnimatableBody3D
		if dk != null:
			dk.rotation.z = t
		if bd != null:
			bd.rotation.z = t
	for p: Dictionary in _pushers:
		var body: AnimatableBody3D = p.get("body") as AnimatableBody3D
		if body != null:
			var bp: Vector3 = p.get("base_pos", Vector3.ZERO) as Vector3
			var amp: float = float(p.get("amp_x", 3.0))
			var ph: float = float(p.get("phase", 0.0)) + pusher_phase
			body.position = bp + Vector3(sin(ph) * amp, 0.0, 0.0)
	if _crown_mesh != null:
		_crown_mesh.rotation.y = crown_angle


func clear_capture_lock() -> void:
	_capture_lock = false


func _process(delta: float) -> void:
	_anim_time += delta
	for c: Dictionary in _clouds:
		var cn: Node3D = c.get("node") as Node3D
		if cn != null:
			var bp: Vector3 = c.get("base_pos", Vector3.ZERO) as Vector3
			var sp: float = float(c.get("speed", 0.4))
			var ph: float = float(c.get("phase", 0.0))
			cn.position.x = bp.x + sin(_anim_time * sp * 0.25 + ph) * 2.2
			cn.position.y = bp.y + cos(_anim_time * sp * 0.35 + ph) * 0.55

	for bl: Dictionary in _balloons:
		var bn: Node3D = bl.get("node") as Node3D
		if bn != null:
			var bbp: Vector3 = bl.get("base_pos", Vector3.ZERO) as Vector3
			var bsp: float = float(bl.get("speed", 0.55))
			var bph: float = float(bl.get("phase", 0.0))
			var byaw: float = float(bl.get("base_yaw", 0.0))
			bn.position.y = bbp.y + sin(_anim_time * bsp + bph) * 1.15
			bn.position.x = bbp.x + cos(_anim_time * bsp * 0.45 + bph) * 0.65
			bn.rotation.y = byaw + sin(_anim_time * 0.32 + bph) * 0.14

	for pw: Dictionary in _pinwheels:
		var blades: Node3D = pw.get("blades") as Node3D
		if blades != null:
			blades.rotation.z += float(pw.get("speed", 1.8)) * delta

	if _podium_confetti_active:
		_update_confetti_transforms(delta)

	if _crown_mesh != null and not _capture_lock:
		_crown_mesh.rotation.y += delta * 1.15

	for b: Dictionary in _bumpers:
		var pulse: float = float(b.get("pulse", 0.0))
		if pulse > 0.0:
			pulse = maxf(0.0, pulse - delta * 4.5)
			b["pulse"] = pulse
			var vis: Node3D = b.get("visual") as Node3D
			if vis != null:
				var s_xz: float = 1.0 + sin(pulse * PI) * 0.22
				vis.scale = Vector3(s_xz, 1.0 - sin(pulse * PI) * 0.08, s_xz)


func tick_obstacles(delta: float, racers: Array, play_audio: bool = true) -> void:
	if _capture_lock:
		return

	var speed_mult: float = 1.0
	var kb_mult: float = 1.0
	var ms: Node = get_node_or_null("/root/MatchState")
	if ms != null:
		if ms.has_method("get_effective_hazard_speed_mult"):
			speed_mult = float(ms.call("get_effective_hazard_speed_mult"))
		if ms.has_method("get_effective_knockback_mult"):
			kb_mult = float(ms.call("get_effective_knockback_mult"))

	for k_v: Variant in _bumper_hit_cooldowns.keys():
		var rem: float = float(_bumper_hit_cooldowns.get(k_v, 0.0)) - delta
		if rem <= 0.0:
			_bumper_hit_cooldowns.erase(k_v)
		else:
			_bumper_hit_cooldowns[k_v] = rem

	for sk_v: Variant in _sweeper_hit_cd.keys():
		var srem: float = float(_sweeper_hit_cd.get(sk_v, 0.0)) - delta
		if srem <= 0.0:
			_sweeper_hit_cd.erase(sk_v)
		else:
			_sweeper_hit_cd[sk_v] = srem

	for pk_v: Variant in _pusher_hit_cd.keys():
		var prem: float = float(_pusher_hit_cd.get(pk_v, 0.0)) - delta
		if prem <= 0.0:
			_pusher_hit_cd.erase(pk_v)
		else:
			_pusher_hit_cd[pk_v] = prem

	# 1. Counter-rotating sweeper bars (0.45s per-player hit cooldown)
	for sw_idx: int in range(_sweepers.size()):
		var sw: Dictionary = _sweepers[sw_idx]
		var ang: float = float(sw.get("angle", 0.0)) + float(sw.get("speed", 1.5)) * speed_mult * delta
		sw["angle"] = ang
		var arm: Node3D = sw.get("arm") as Node3D
		if arm != null:
			arm.rotation.y = ang
		var origin: Vector3 = sw.get("origin", Vector3.ZERO) as Vector3
		var half_len: float = float(sw.get("half_len", 3.15))
		var bar_dir: Vector3 = Vector3(cos(ang), 0.0, -sin(ang)).normalized()
		var tang_sign: float = 1.0 if float(sw.get("speed", 1.5)) >= 0.0 else -1.0
		var push_dir: Vector3 = Vector3(-sin(ang), 0.0, -cos(ang)).normalized() * tang_sign
		for r_v: Variant in racers:
			var racer: ToyRacer3D = r_v as ToyRacer3D
			if racer == null or racer.is_respawning or racer.race_finished:
				continue
			if racer.global_position.y > 0.88 or racer.global_position.y < -0.3:
				continue
			var sw_key: String = "%s_%d" % [racer.player_id, sw_idx]
			if _sweeper_hit_cd.has(sw_key):
				continue
			var rel: Vector3 = racer.global_position - origin
			var along: float = rel.dot(bar_dir)
			var perp: float = absf(rel.dot(push_dir))
			if absf(along) <= half_len and absf(along) >= 0.45 and perp <= 0.56:
				_sweeper_hit_cd[sw_key] = 0.45
				racer.apply_knockback(push_dir * (11.2 * kb_mult) + Vector3(0.0, 5.2, 0.0), 0.36, true)
				if play_audio:
					var af: Node = get_node_or_null("/root/AudioFoley")
					if af != null and af.has_method("play_punch_whack"):
						af.call("play_punch_whack")

	# 2. Tilting dual seesaw planks
	for i: int in range(_seesaws.size()):
		var ss: Dictionary = _seesaws[i]
		var origin: Vector3 = ss.get("origin", Vector3.ZERO) as Vector3
		var torque: float = 0.0
		var standing: Array[ToyRacer3D] = []
		for r_v: Variant in racers:
			var racer: ToyRacer3D = r_v as ToyRacer3D
			if racer == null or racer.is_respawning or racer.race_finished:
				continue
			var rel: Vector3 = racer.global_position - origin
			if absf(rel.x) <= 2.15 and absf(rel.z) <= 3.85 and rel.y >= 0.3 and rel.y <= 1.7:
				torque += -rel.x * 0.55
				standing.append(racer)
		var gentle_sway: float = sin(_anim_time * 0.85 + float(i) * 1.4) * 0.065
		var cur_tilt: float = float(ss.get("tilt", 0.0))
		var tilt_vel: float = float(ss.get("tilt_vel", 0.0))
		tilt_vel += (torque + (gentle_sway - cur_tilt) * 2.2) * delta
		tilt_vel *= clampf(1.0 - delta * 2.8, 0.0, 1.0)
		cur_tilt = clampf(cur_tilt + tilt_vel * delta, -0.32, 0.32)
		ss["tilt"] = cur_tilt
		ss["tilt_vel"] = tilt_vel
		var dk: Node3D = ss.get("deck") as Node3D
		var bd: AnimatableBody3D = ss.get("body") as AnimatableBody3D
		if dk != null:
			dk.rotation.z = cur_tilt
		if bd != null:
			bd.rotation.z = cur_tilt
		for racer: ToyRacer3D in standing:
			# Positive rotation.z lifts +X and drops -X, so slide toward -sin(tilt)
			racer.seesaw_slide_vel.x += -sin(cur_tilt) * 14.5

	# 3. Sliding pusher gates (0.45s per-player hit cooldown)
	for p_idx: int in range(_pushers.size()):
		var p: Dictionary = _pushers[p_idx]
		var body: AnimatableBody3D = p.get("body") as AnimatableBody3D
		if body == null:
			continue
		var bp: Vector3 = p.get("base_pos", Vector3.ZERO) as Vector3
		var amp: float = float(p.get("amp_x", 3.0))
		var ph: float = float(p.get("phase", 0.0)) + float(p.get("speed", 1.4)) * speed_mult * delta
		p["phase"] = ph
		var last_x: float = float(p.get("last_x", body.position.x))
		var new_x: float = bp.x + sin(ph) * amp
		var vel_x: float = (new_x - last_x) / maxf(0.001, delta)
		p["last_x"] = new_x
		body.position = Vector3(new_x, bp.y, bp.z)
		for r_v: Variant in racers:
			var racer: ToyRacer3D = r_v as ToyRacer3D
			if racer == null or racer.is_respawning or racer.race_finished:
				continue
			var p_key: String = "%s_%d" % [racer.player_id, p_idx]
			if _pusher_hit_cd.has(p_key):
				continue
			var rel: Vector3 = racer.global_position - body.position
			if absf(rel.x) <= 2.25 and absf(rel.z) <= 0.72 and rel.y >= -0.2 and rel.y <= 2.2:
				_pusher_hit_cd[p_key] = 0.45
				var side: float = 1.0 if (vel_x >= 0.0) else -1.0
				racer.apply_knockback(Vector3(side * (10.2 * kb_mult), 4.2, 0.0), 0.30, true)
				if play_audio:
					var af: Node = get_node_or_null("/root/AudioFoley")
					if af != null and af.has_method("play_punch_whack"):
						af.call("play_punch_whack")

	# 4. Bouncy tangerine bumper pillars
	for b: Dictionary in _bumpers:
		var bp: Vector3 = b.get("pos", Vector3.ZERO) as Vector3
		for r_v: Variant in racers:
			var racer: ToyRacer3D = r_v as ToyRacer3D
			if racer == null or racer.is_respawning or racer.race_finished:
				continue
			var key: String = "%s_%d" % [racer.player_id, int(round(-bp.z * 10.0 + bp.x))]
			if _bumper_hit_cooldowns.has(key):
				continue
			var rel: Vector3 = racer.global_position - bp
			var horiz_dist: float = Vector2(rel.x, rel.z).length()
			if horiz_dist <= 1.22 and rel.y >= -0.2 and rel.y <= 2.0:
				_bumper_hit_cooldowns[key] = 0.45
				b["pulse"] = 1.0
				var out_dir: Vector3 = Vector3(rel.x, 0.0, rel.z)
				if out_dir.length_squared() < 0.001:
					out_dir = Vector3.BACK
				out_dir = out_dir.normalized()
				racer.apply_knockback(out_dir * (12.8 * kb_mult) + Vector3(0.0, 5.4, 0.0), 0.34, true)
				if play_audio:
					var af: Node = get_node_or_null("/root/AudioFoley")
					if af != null and af.has_method("play_spring_boing"):
						af.call("play_spring_boing")


func _add_floor_slab_collider(node_name: String, center_pos: Vector3, size_v: Vector3) -> void:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = center_pos
	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = size_v
	cs.shape = bs
	sb.add_child(cs)
	add_child(sb)


func _add_box_pillar_collider(center_pos: Vector3, size_v: Vector3) -> void:
	_add_static_box_child(self, center_pos, size_v)


func _add_static_box_child(parent_node: Node, center_pos: Vector3, size_v: Vector3) -> void:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = center_pos
	var cs: CollisionShape3D = CollisionShape3D.new()
	var bs: BoxShape3D = BoxShape3D.new()
	bs.size = size_v
	cs.shape = bs
	sb.add_child(cs)
	parent_node.add_child(sb)


func _set_colliders_disabled(node: Node, is_disabled: bool) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = is_disabled
	for child: Node in node.get_children():
		_set_colliders_disabled(child, is_disabled)


func _apply_tile_materials(node: Node, top_mat: Material) -> void:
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
					if sm.resource_name.begins_with("Mat_TrackIvory") or sm.albedo_texture != null:
						mi.set_surface_override_material(s_idx, top_mat)
					else:
						mi.set_surface_override_material(s_idx, _convert_to_vinyl_mat(sm, 0.78, 0.24))
	for child: Node in node.get_children():
		_apply_tile_materials(child, top_mat)


func _upgrade_glb_materials(node: Node, ao_strength: float = 0.85, rim_strength: float = 0.42) -> void:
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
					mi.set_surface_override_material(s_idx, _convert_to_vinyl_mat(sm, ao_strength, rim_strength))
	for child: Node in node.get_children():
		_upgrade_glb_materials(child, ao_strength, rim_strength)


func _convert_to_vinyl_mat(sm: StandardMaterial3D, ao_strength: float, rim_strength: float) -> Material:
	var cache_key: String = "%d_%.2f_%.2f" % [sm.get_instance_id(), ao_strength, rim_strength]
	if _vinyl_mat_cache.has(cache_key):
		return _vinyl_mat_cache[cache_key] as Material

	var result: Material = null
	if _vinyl_shader != null:
		var sh: ShaderMaterial = ShaderMaterial.new()
		sh.shader = _vinyl_shader
		sh.set_shader_parameter("albedo_color", sm.albedo_color)
		var has_tex: bool = (sm.albedo_texture != null)
		sh.set_shader_parameter("has_albedo_tex", has_tex)
		if has_tex:
			sh.set_shader_parameter("albedo_tex", sm.albedo_texture)
		var has_norm: bool = (sm.normal_enabled and sm.normal_texture != null)
		sh.set_shader_parameter("has_normal_tex", has_norm)
		if has_norm:
			sh.set_shader_parameter("normal_tex", sm.normal_texture)
			sh.set_shader_parameter("normal_depth", sm.normal_scale)
		sh.set_shader_parameter("ao_strength", ao_strength)
		sh.set_shader_parameter("crevice_tint", Color(0.68, 0.82, 0.98, 1.0))
		sh.set_shader_parameter("roughness_val", clampf(sm.roughness, 0.16, 0.88))
		sh.set_shader_parameter("rim_strength", rim_strength)
		sh.set_shader_parameter("rim_color", Color(0.95, 0.98, 1.0, 1.0))
		sh.set_shader_parameter("rim_power", 2.6)
		sh.set_shader_parameter("use_vertex_ao", true)
		sh.set_shader_parameter("metallic_val", sm.metallic)
		result = sh
	else:
		var dup: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
		dup.vertex_color_use_as_albedo = true
		dup.rim_enabled = true
		dup.rim = rim_strength
		dup.rim_tint = 0.30
		result = dup

	_vinyl_mat_cache[cache_key] = result
	return result


func _override_all_mesh_materials(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child: Node in node.get_children():
		_override_all_mesh_materials(child, mat)


func _set_shadow_cast_off(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_set_shadow_cast_off(child)


func _load_course_glb(stem: String) -> PackedScene:
	if _cached_scenes.has(stem):
		return _cached_scenes[stem] as PackedScene
	var path: String = "%s/%s.glb" % [COURSE_MODEL_DIR, stem]
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path) as PackedScene
		_cached_scenes[stem] = ps
		return ps
	return null
