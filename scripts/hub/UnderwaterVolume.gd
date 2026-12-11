# scripts/hub/UnderwaterVolume.gd
class_name UnderwaterVolume
extends Node3D

const UNDERWATER_POST_SHADER := preload("res://shaders/underwater_post.gdshader")
const UNDERWATER_GODRAY_SHADER := preload("res://shaders/underwater_godray.gdshader")
const UNDERWATER_KELP_SHADER := preload("res://shaders/underwater_kelp.gdshader")
const TOON_RAMP := preload("res://assets/shaders/totk_toon_ramp.tres")

const DUST_AMOUNT_MEDIUM: int = 32
const DUST_AMOUNT_HIGH: int = 64
const PLANKTON_LOW: int = 12
const PLANKTON_MEDIUM: int = 32
const PLANKTON_HIGH: int = 60
const KELP_LOW: int = 24
const KELP_MEDIUM: int = 64
const KELP_HIGH: int = 120
const GODRAY_COUNT: int = 6

static var _shared_caustics_tex: ImageTexture = null
static var _shared_soft_dot_tex: ImageTexture = null

@export var water_level: float = -0.15
@export var max_depth_for_tint: float = 3.0
@export var volume_center: Vector2 = Vector2.ZERO
@export var volume_radius: float = 6.5
@export var underwater_fog_begin: float = 1.5
@export var underwater_fog_end: float = 15.0
@export var underwater_fog_density: float = 0.72
@export var underwater_fog_color: Color = Color(0.055, 0.345, 0.435, 1.0)
@export var absorption_coeffs: Vector3 = Vector3(0.36, 0.13, 0.08)
@export_range(0.0, 1.0, 0.01) var post_fog_density: float = 0.14
@export_range(0.0, 20.0, 0.1) var post_fog_start: float = 1.2
@export_range(0.0, 0.015, 0.0002) var post_distortion_strength: float = 0.0022
@export_range(0.0, 0.6, 0.01) var kelp_sway_amplitude: float = 0.16

var bounds_predicate: Callable = Callable()
var seabed_height_sampler: Callable = Callable()
var shore_sdf_sampler: Callable = Callable()

var _world_env: WorldEnvironment = null
var _dir_light: DirectionalLight3D = null
var _current_tier: String = "HIGH"
var _current_tod: String = "MORNING"
var _volume_active: bool = true
var _is_submerged: bool = false
var _submersion_depth: float = 0.0
var _caustics_strength: float = 0.90
var _night_factor: float = 0.0
var _effective_godray_intensity: float = 0.0
var _built: bool = false

var _overlay_layer: CanvasLayer = null
var _overlay_rect: ColorRect = null
var _post_mesh: MeshInstance3D = null
var _post_mat: ShaderMaterial = null
var _dust_particles: GPUParticles3D = null
var _plankton_particles: GPUParticles3D = null
var _plankton_draw_mat: StandardMaterial3D = null
var _kelp_mm: MultiMeshInstance3D = null
var _kelp_mat: ShaderMaterial = null
var _kelp_placed_count: int = 0
var _godrays_root: Node3D = null
var _godray_meshes: Array[MeshInstance3D] = []
var _godray_mats: Array[ShaderMaterial] = []

var _has_base_fog: bool = false
var _underwater_fog_active: bool = false
var _base_fog_enabled: bool = false
var _base_fog_mode: int = Environment.FOG_MODE_DEPTH
var _base_fog_light_color: Color = Color(0.76, 0.88, 1.0)
var _base_fog_depth_begin: float = 45.0
var _base_fog_depth_end: float = 195.0
var _base_fog_density: float = 0.48
var _base_fog_sky_affect: float = 0.18
var _base_ambient_source: int = Environment.AMBIENT_SOURCE_SKY
var _base_ambient_color: Color = Color(0.38, 0.72, 0.74)
var _base_ambient_energy: float = 0.48
var _base_ambient_sky_contrib: float = 0.45

static func get_shared_caustics_texture() -> ImageTexture:
	if _shared_caustics_tex != null:
		return _shared_caustics_tex
	const TEX_SZ := 128
	var noise := FastNoiseLite.new()
	noise.seed = 202631
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.frequency = 0.055

	var h_img: Image = noise.get_seamless_image(TEX_SZ, TEX_SZ, false, false, 0.18)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SZ * TEX_SZ)
	if h_img != null:
		for y in range(TEX_SZ):
			var row_off: int = y * TEX_SZ
			for x in range(TEX_SZ):
				var d: float = h_img.get_pixel(x, y).r
				var ridge: float = pow(clampf(1.0 - d * 2.1, 0.0, 1.0), 2.2)
				bytes[row_off + x] = clampi(int(round(ridge * 255.0)), 0, 255)
	else:
		bytes.fill(96)
	var out_img := Image.create_from_data(TEX_SZ, TEX_SZ, false, Image.FORMAT_L8, bytes)
	out_img.generate_mipmaps()
	_shared_caustics_tex = ImageTexture.create_from_image(out_img)
	return _shared_caustics_tex

static func _get_shared_soft_dot_texture() -> ImageTexture:
	if _shared_soft_dot_tex != null:
		return _shared_soft_dot_tex
	const SZ := 32
	var bytes := PackedByteArray()
	bytes.resize(SZ * SZ * 4)
	var half: float = float(SZ - 1) * 0.5
	for y in range(SZ):
		for x in range(SZ):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - r, 0.0, 1.0), 1.8)
			var idx: int = (y * SZ + x) * 4
			bytes[idx] = 255
			bytes[idx + 1] = 255
			bytes[idx + 2] = 255
			bytes[idx + 3] = clampi(int(round(a * 255.0)), 0, 255)
	var img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	_shared_soft_dot_tex = ImageTexture.create_from_image(img)
	return _shared_soft_dot_tex

func _ready() -> void:
	add_to_group(&"skip_cel_applier")
	_ensure_children()
	_sync_quality_and_visibility()

func _exit_tree() -> void:
	_restore_base_fog()
	_world_env = null
	_dir_light = null
	bounds_predicate = Callable()
	seabed_height_sampler = Callable()
	shore_sdf_sampler = Callable()

func _ensure_children() -> void:
	if _built:
		return
	_built = true
	add_to_group(&"skip_cel_applier")

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "UnderwaterOverlayLayer"
	_overlay_layer.layer = 0
	_overlay_layer.add_to_group(&"skip_cel_applier")
	add_child(_overlay_layer)

	_overlay_rect = ColorRect.new()
	_overlay_rect.name = "UnderwaterOverlayRect"
	_overlay_rect.anchor_left = 0.0
	_overlay_rect.anchor_top = 0.0
	_overlay_rect.anchor_right = 1.0
	_overlay_rect.anchor_bottom = 1.0
	_overlay_rect.offset_left = 0.0
	_overlay_rect.offset_top = 0.0
	_overlay_rect.offset_right = 0.0
	_overlay_rect.offset_bottom = 0.0
	_overlay_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_rect.visible = false
	_overlay_rect.material = null
	_overlay_rect.color = Color(0.06, 0.42, 0.50, 0.34)
	_overlay_rect.add_to_group(&"skip_cel_applier")
	_overlay_layer.add_child(_overlay_rect)

	_post_mat = ShaderMaterial.new()
	_post_mat.shader = UNDERWATER_POST_SHADER
	_post_mat.render_priority = 10
	_post_mat.next_pass = null

	var post_quad := QuadMesh.new()
	post_quad.size = Vector2(2.0, 2.0)
	post_quad.flip_faces = true

	_post_mesh = MeshInstance3D.new()
	_post_mesh.name = "UnderwaterPostMesh"
	_post_mesh.mesh = post_quad
	_post_mesh.material_override = _post_mat
	_post_mesh.extra_cull_margin = 16384.0
	_post_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_post_mesh.layers = 8
	_post_mesh.visible = false
	_post_mesh.add_to_group(&"skip_cel_applier")
	add_child(_post_mesh)

	var dust_grad := Gradient.new()
	dust_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.78, 1.0])
	dust_grad.colors = PackedColorArray([
		Color(0.75, 0.98, 0.98, 0.0),
		Color(0.78, 0.99, 0.98, 0.72),
		Color(0.78, 0.99, 0.98, 0.72),
		Color(0.75, 0.98, 0.98, 0.0),
	])
	var dust_ramp := GradientTexture1D.new()
	dust_ramp.gradient = dust_grad

	var dust_proc := ParticleProcessMaterial.new()
	dust_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dust_proc.emission_box_extents = Vector3(4.8, 1.4, 4.8)
	dust_proc.gravity = Vector3(0.0, 0.03, 0.0)
	dust_proc.initial_velocity_min = 0.02
	dust_proc.initial_velocity_max = 0.06
	dust_proc.turbulence_enabled = true
	dust_proc.turbulence_noise_strength = 0.15
	dust_proc.scale_min = 0.4
	dust_proc.scale_max = 1.1
	dust_proc.color_ramp = dust_ramp

	var dust_draw_mat := StandardMaterial3D.new()
	dust_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dust_draw_mat.billboard_keep_scale = true
	dust_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_draw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dust_draw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dust_draw_mat.vertex_color_use_as_albedo = true
	dust_draw_mat.disable_receive_shadows = true
	dust_draw_mat.disable_fog = true
	dust_draw_mat.albedo_texture = _get_shared_soft_dot_texture()
	dust_draw_mat.render_priority = 13
	dust_draw_mat.next_pass = null

	var dust_quad := QuadMesh.new()
	dust_quad.size = Vector2(0.038, 0.038)
	dust_quad.material = dust_draw_mat

	_dust_particles = GPUParticles3D.new()
	_dust_particles.name = "UnderwaterDustParticles"
	_dust_particles.amount = DUST_AMOUNT_HIGH
	_dust_particles.lifetime = 5.0
	_dust_particles.preprocess = 2.5
	_dust_particles.visibility_aabb = AABB(Vector3(-7.0, -3.5, -7.0), Vector3(14.0, 7.0, 14.0))
	_dust_particles.process_material = dust_proc
	_dust_particles.draw_pass_1 = dust_quad
	_dust_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust_particles.layers = 8
	_dust_particles.emitting = false
	_dust_particles.visible = false
	_dust_particles.add_to_group(&"skip_cel_applier")
	add_child(_dust_particles)

	var plank_grad := Gradient.new()
	plank_grad.offsets = PackedFloat32Array([0.0, 0.22, 0.50, 0.78, 1.0])
	plank_grad.colors = PackedColorArray([
		Color(0.48, 0.98, 0.86, 0.0),
		Color(0.56, 1.0, 0.82, 0.95),
		Color(0.76, 1.0, 0.70, 0.42),
		Color(0.48, 0.98, 0.86, 1.0),
		Color(0.48, 0.98, 0.86, 0.0),
	])
	var plank_ramp := GradientTexture1D.new()
	plank_ramp.gradient = plank_grad

	var plank_proc := ParticleProcessMaterial.new()
	plank_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	plank_proc.emission_box_extents = Vector3(4.2, 0.85, 4.2)
	plank_proc.gravity = Vector3(0.0, 0.008, 0.0)
	plank_proc.initial_velocity_min = 0.005
	plank_proc.initial_velocity_max = 0.025
	plank_proc.turbulence_enabled = true
	plank_proc.turbulence_noise_strength = 0.08
	plank_proc.scale_min = 0.55
	plank_proc.scale_max = 1.25
	plank_proc.color_ramp = plank_ramp

	_plankton_draw_mat = StandardMaterial3D.new()
	_plankton_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_plankton_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_plankton_draw_mat.billboard_keep_scale = true
	_plankton_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_plankton_draw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_plankton_draw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_plankton_draw_mat.vertex_color_use_as_albedo = true
	_plankton_draw_mat.disable_receive_shadows = true
	_plankton_draw_mat.disable_fog = true
	_plankton_draw_mat.albedo_texture = _get_shared_soft_dot_texture()
	_plankton_draw_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_plankton_draw_mat.render_priority = 14
	_plankton_draw_mat.next_pass = null

	var plank_quad := QuadMesh.new()
	plank_quad.size = Vector2(0.055, 0.055)
	plank_quad.material = _plankton_draw_mat

	_plankton_particles = GPUParticles3D.new()
	_plankton_particles.name = "BioluminescentPlanktonParticles"
	_plankton_particles.amount = PLANKTON_HIGH
	_plankton_particles.lifetime = 6.5
	_plankton_particles.preprocess = 3.0
	_plankton_particles.visibility_aabb = AABB(Vector3(-7.0, -3.0, -7.0), Vector3(14.0, 6.0, 14.0))
	_plankton_particles.process_material = plank_proc
	_plankton_particles.draw_pass_1 = plank_quad
	_plankton_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plankton_particles.layers = 8
	_plankton_particles.emitting = false
	_plankton_particles.visible = false
	_plankton_particles.add_to_group(&"skip_cel_applier")
	add_child(_plankton_particles)

	_kelp_mat = ShaderMaterial.new()
	_kelp_mat.shader = UNDERWATER_KELP_SHADER
	_kelp_mat.set_shader_parameter(&"caustics_tex", get_shared_caustics_texture())
	_kelp_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	_kelp_mat.set_shader_parameter(&"water_level", water_level)
	_kelp_mat.set_shader_parameter(&"underwater_caustics_strength", _caustics_strength)
	_kelp_mat.next_pass = null

	var kelp_mm := MultiMesh.new()
	kelp_mm.transform_format = MultiMesh.TRANSFORM_3D
	kelp_mm.use_colors = false
	kelp_mm.use_custom_data = true
	kelp_mm.mesh = _build_kelp_tuft_mesh()
	kelp_mm.instance_count = KELP_HIGH
	kelp_mm.visible_instance_count = KELP_HIGH

	_kelp_mm = MultiMeshInstance3D.new()
	_kelp_mm.name = "UnderwaterKelpField"
	_kelp_mm.multimesh = kelp_mm
	_kelp_mm.material_override = _kelp_mat
	_kelp_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kelp_mm.layers = 8
	_kelp_mm.visible = _volume_active
	_kelp_mm.add_to_group(&"skip_cel_applier")
	add_child(_kelp_mm)

	_godrays_root = Node3D.new()
	_godrays_root.name = "UnderwaterGodRays"
	_godrays_root.visible = false
	_godrays_root.add_to_group(&"skip_cel_applier")
	add_child(_godrays_root)

	var ray_quad := QuadMesh.new()
	ray_quad.size = Vector2(2.1, 3.2)
	ray_quad.subdivide_width = 2
	ray_quad.subdivide_depth = 8
	for i in range(GODRAY_COUNT):
		var rmat := ShaderMaterial.new()
		rmat.shader = UNDERWATER_GODRAY_SHADER
		rmat.set_shader_parameter(&"ray_phase", float(i) * 1.18)
		rmat.set_shader_parameter(&"scroll_speed", 0.85 + 0.14 * float(i % 3))
		rmat.render_priority = 12
		rmat.next_pass = null

		var rmi := MeshInstance3D.new()
		rmi.name = "GodRay_%d" % i
		rmi.mesh = ray_quad
		rmi.material_override = rmat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rmi.layers = 8
		rmi.add_to_group(&"skip_cel_applier")
		_godrays_root.add_child(rmi)
		_godray_meshes.append(rmi)
		_godray_mats.append(rmat)

	_layout_effects()

func _build_kelp_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	const SEGS: int = 5
	var frond_angles: Array[float] = [0.0, 2.01, 4.10]
	var frond_leans: Array[float] = [0.14, 0.19, 0.16]
	for b_i in range(frond_angles.size()):
		var ang: float = frond_angles[b_i]
		var cos_a: float = cos(ang)
		var sin_a: float = sin(ang)
		var right := Vector3(cos_a, 0.0, -sin_a)
		var out_dir := Vector3(sin_a, 0.0, cos_a)
		var base_off: Vector3 = out_dir * 0.055
		var lean_amt: float = frond_leans[b_i]

		for s in range(SEGS):
			var t0: float = float(s) / float(SEGS)
			var t1: float = float(s + 1) / float(SEGS)
			var y0: float = -0.06 + t0 * 1.06
			var y1: float = -0.06 + t1 * 1.06
			var w0: float = lerpf(0.032, 0.068, sin(minf(t0, 0.92) * PI)) * (1.0 - t0 * 0.48)
			var w1: float = maxf(0.008, lerpf(0.032, 0.068, sin(minf(t1, 0.96) * PI)) * (1.0 - t1 * 0.58))
			var wav0: float = sin(t0 * TAU * 2.1 + float(b_i) * 1.7) * 0.015 * sin(t0 * PI)
			var wav1: float = sin(t1 * TAU * 2.1 + float(b_i) * 1.7) * 0.015 * sin(t1 * PI)
			var arch0: float = sin(t0 * PI * 0.85) * 0.06
			var arch1: float = sin(t1 * PI * 0.85) * 0.06

			var c0: Vector3 = base_off + Vector3(0.0, y0, 0.0) + out_dir * (t0 * t0 * lean_amt + arch0)
			var c1: Vector3 = base_off + Vector3(0.0, y1, 0.0) + out_dir * (t1 * t1 * lean_amt + arch1)
			var p00: Vector3 = c0 - right * (w0 + wav0)
			var p01: Vector3 = c0 + right * (w0 - wav0)
			var p10: Vector3 = c1 - right * (w1 + wav1)
			var p11: Vector3 = c1 + right * (w1 - wav1)

			st.set_uv(Vector2(0.0, t0))
			st.add_vertex(p00)
			st.set_uv(Vector2(1.0, t0))
			st.add_vertex(p01)
			st.set_uv(Vector2(1.0, t1))
			st.add_vertex(p11)

			st.set_uv(Vector2(0.0, t0))
			st.add_vertex(p00)
			st.set_uv(Vector2(1.0, t1))
			st.add_vertex(p11)
			st.set_uv(Vector2(0.0, t1))
			st.add_vertex(p10)

	st.generate_normals()
	return st.commit()

func _layout_kelp_instances() -> void:
	if typeof(_kelp_mm) != TYPE_OBJECT or not is_instance_valid(_kelp_mm) or _kelp_mm.multimesh == null:
		return
	var mm := _kelp_mm.multimesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 202635

	var has_sdf: bool = shore_sdf_sampler.is_valid()
	var has_height: bool = seabed_height_sampler.is_valid()
	var max_r: float = maxf(1.8, volume_radius * 0.88)
	var placed: int = 0
	var attempts: int = 0

	while placed < KELP_HIGH and attempts < 1600:
		attempts += 1
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = sqrt(rng.randf_range(0.04, 1.0)) * max_r
		var wx: float = volume_center.x + cos(ang) * rad
		var wz: float = volume_center.y + sin(ang) * rad

		if has_sdf:
			if float(shore_sdf_sampler.call(wx, wz)) >= -0.75:
				continue
		else:
			if rad > volume_radius * 0.78:
				continue

		var gy: float = float(seabed_height_sampler.call(wx, wz)) if has_height else (water_level - 1.85)
		var avail_depth: float = water_level - 0.22 - gy
		if avail_depth < 0.65:
			continue

		var h_target: float = clampf(rng.randf_range(0.68, 1.42), 0.55, avail_depth)
		var w_scale: float = rng.randf_range(0.80, 1.18)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis := Basis.from_euler(Vector3(0.0, yaw, 0.0)).scaled(Vector3(w_scale, h_target, w_scale))
		mm.set_instance_transform(placed, Transform3D(basis, Vector3(wx, gy, wz)))
		mm.set_instance_custom_data(placed, Color(rng.randf(), rng.randf(), 0.0, 1.0))
		placed += 1

	_kelp_placed_count = placed

func _layout_effects() -> void:
	if typeof(_dust_particles) == TYPE_OBJECT and is_instance_valid(_dust_particles):
		_dust_particles.position = Vector3(volume_center.x, water_level - 1.55, volume_center.y)
	if typeof(_plankton_particles) == TYPE_OBJECT and is_instance_valid(_plankton_particles):
		_plankton_particles.position = Vector3(volume_center.x, water_level - 1.10, volume_center.y)
	_layout_kelp_instances()
	_orient_godrays_to_sun()

func recenter_effects() -> void:
	_ensure_children()
	_layout_effects()
	_sync_quality_and_visibility()

func bind_environment(world_env: WorldEnvironment, dir_light: DirectionalLight3D = null) -> void:
	_ensure_children()
	_world_env = world_env
	_dir_light = dir_light
	sync_base_fog_from_env(true)
	_orient_godrays_to_sun()
	_sync_quality_and_visibility()

func sync_base_fog_from_env(force: bool = false) -> void:
	if typeof(_world_env) != TYPE_OBJECT or not is_instance_valid(_world_env):
		return
	var env: Environment = _world_env.environment
	if env == null:
		return
	if _underwater_fog_active and not force:
		return
	_base_fog_enabled = env.fog_enabled
	_base_fog_mode = env.fog_mode
	_base_fog_light_color = env.fog_light_color
	_base_fog_depth_begin = env.fog_depth_begin
	_base_fog_depth_end = env.fog_depth_end
	_base_fog_density = env.fog_density
	_base_fog_sky_affect = env.fog_sky_affect
	_base_ambient_source = env.ambient_light_source
	_base_ambient_color = env.ambient_light_color
	_base_ambient_energy = env.ambient_light_energy
	_base_ambient_sky_contrib = env.ambient_light_sky_contribution
	_has_base_fog = true

func set_base_fog_depth_range(begin_d: float, end_d: float) -> void:
	_base_fog_depth_begin = begin_d
	_base_fog_depth_end = maxf(begin_d + 5.0, end_d)
	_has_base_fog = true

func suspend_underwater_fog() -> void:
	if _underwater_fog_active:
		_restore_base_fog()

func _apply_underwater_fog() -> void:
	if typeof(_world_env) != TYPE_OBJECT or not is_instance_valid(_world_env):
		return
	var env: Environment = _world_env.environment
	if env == null:
		return
	if not _has_base_fog:
		sync_base_fog_from_env(true)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	if _current_tier == "LOW":
		env.fog_depth_begin = underwater_fog_begin
		env.fog_depth_end = underwater_fog_end
		env.fog_density = underwater_fog_density
		env.fog_sky_affect = 0.08
	else:
		# Subtle far fog preserves Beer-Lambert red absorption gradient in underwater_post.gdshader.
		env.fog_depth_begin = 2.5
		env.fog_depth_end = 24.0
		env.fog_density = 0.14
		env.fog_sky_affect = 0.05
	env.fog_light_color = _get_tod_underwater_fog_color()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.72, 0.74).lerp(Color(0.08, 0.20, 0.30), _night_factor)
	env.ambient_light_energy = lerpf(0.62, 0.38, _night_factor)
	env.ambient_light_sky_contribution = 0.20
	_underwater_fog_active = true

func _restore_base_fog() -> void:
	if not _underwater_fog_active or not _has_base_fog:
		_underwater_fog_active = false
		return
	if typeof(_world_env) == TYPE_OBJECT and is_instance_valid(_world_env) and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.fog_enabled = _base_fog_enabled
		env.fog_mode = _base_fog_mode as Environment.FogMode
		env.fog_light_color = _base_fog_light_color
		env.fog_depth_begin = _base_fog_depth_begin
		env.fog_depth_end = _base_fog_depth_end
		env.fog_density = _base_fog_density
		env.fog_sky_affect = _base_fog_sky_affect
		env.ambient_light_source = _base_ambient_source as Environment.AmbientSource
		env.ambient_light_color = _base_ambient_color
		env.ambient_light_energy = _base_ambient_energy
		env.ambient_light_sky_contribution = _base_ambient_sky_contrib
	_underwater_fog_active = false

func set_active(enabled: bool) -> void:
	_ensure_children()
	_volume_active = enabled
	if not _volume_active:
		_is_submerged = false
		_submersion_depth = 0.0
		_restore_base_fog()
	_sync_quality_and_visibility()

func set_caustics_strength(strength: float) -> void:
	_caustics_strength = clampf(strength, 0.0, 1.5)
	_ensure_children()
	if _kelp_mat != null:
		var day_factor: float = 1.0 - smoothstep(0.35, 0.85, _night_factor) * 0.94
		_kelp_mat.set_shader_parameter(&"water_level", water_level)
		_kelp_mat.set_shader_parameter(&"underwater_caustics_strength", 0.0 if _current_tier == "LOW" else (_caustics_strength * day_factor))

func set_night_factor(nf: float) -> void:
	_night_factor = clampf(nf, 0.0, 1.0)
	_ensure_children()
	_sync_quality_and_visibility()
	if _is_submerged and _volume_active:
		_apply_underwater_fog()

func _default_night_factor_for_tod(tod: String) -> float:
	match tod:
		"NIGHT":
			return 1.0
		"DAWN":
			return 0.28
		"EVENING":
			return 0.32
		_:
			return 0.0

func apply_quality_tier(tier: String, tod: String = "MORNING") -> void:
	_ensure_children()
	var clean_tier := tier.strip_edges().to_upper()
	if clean_tier != "LOW" and clean_tier != "MEDIUM" and clean_tier != "HIGH":
		clean_tier = "HIGH"
	_current_tier = clean_tier
	_current_tod = tod.strip_edges().to_upper()
	if _current_tod.is_empty():
		_current_tod = "MORNING"
	_night_factor = _default_night_factor_for_tod(_current_tod)
	_orient_godrays_to_sun()
	_sync_quality_and_visibility()
	if _is_submerged and _volume_active:
		_apply_underwater_fog()

func update_camera(cam: Camera3D, _delta: float = 0.0) -> void:
	_ensure_children()
	var now_submerged: bool = false
	var depth: float = 0.0
	if _volume_active and typeof(cam) == TYPE_OBJECT and is_instance_valid(cam):
		var cpos: Vector3 = cam.global_position
		if _is_point_inside(cpos):
			now_submerged = true
			depth = maxf(0.0, water_level - cpos.y)

	var was_submerged: bool = _is_submerged
	_is_submerged = now_submerged
	_submersion_depth = depth

	if _is_submerged:
		if not was_submerged or not _underwater_fog_active:
			_apply_underwater_fog()
	elif was_submerged or _underwater_fog_active:
		_restore_base_fog()

	_sync_quality_and_visibility()

func _is_point_inside(pos: Vector3) -> bool:
	if pos.y >= water_level - 0.02:
		return false
	if bounds_predicate.is_valid():
		return bool(bounds_predicate.call(pos.x, pos.z))
	var dx: float = pos.x - volume_center.x
	var dz: float = pos.z - volume_center.y
	return (dx * dx + dz * dz) <= (volume_radius * volume_radius)

func _get_tod_underwater_fog_color() -> Color:
	var base_day := underwater_fog_color
	match _current_tod:
		"DAWN":
			base_day = Color(0.11, 0.42, 0.54, 1.0)
		"EVENING":
			base_day = Color(0.12, 0.36, 0.46, 1.0)
		"AFTERNOON":
			base_day = Color(0.07, 0.41, 0.49, 1.0)
	return base_day.lerp(Color(0.03, 0.14, 0.25, 1.0), _night_factor)

func _sync_quality_and_visibility() -> void:
	var show_all: bool = _volume_active and _is_submerged
	var is_low: bool = (_current_tier == "LOW")
	var day_light_factor: float = 1.0 - smoothstep(0.35, 0.85, _night_factor) * 0.94

	if typeof(_overlay_rect) == TYPE_OBJECT and is_instance_valid(_overlay_rect):
		_overlay_rect.visible = show_all and is_low
		_overlay_rect.material = null
		_overlay_rect.color = Color(0.06, 0.42, 0.50, 0.34).lerp(Color(0.02, 0.12, 0.22, 0.42), _night_factor)

	if typeof(_post_mesh) == TYPE_OBJECT and is_instance_valid(_post_mesh):
		_post_mesh.visible = show_all and not is_low
		if _post_mesh.visible and _post_mat != null:
			var df: float = clampf(_submersion_depth / maxf(0.25, max_depth_for_tint), 0.0, 1.0)
			_post_mat.set_shader_parameter(&"depth_factor", df)
			_post_mat.set_shader_parameter(&"absorption_coeffs", absorption_coeffs)
			_post_mat.set_shader_parameter(&"fog_start_dist", post_fog_start)
			_post_mat.set_shader_parameter(&"fog_density", post_fog_density if _current_tier == "HIGH" else (post_fog_density * 0.90))
			_post_mat.set_shader_parameter(&"distortion_strength", post_distortion_strength if _current_tier == "HIGH" else (post_distortion_strength * 0.72))
			_post_mat.set_shader_parameter(&"top_shimmer_strength", (0.06 if _current_tier == "HIGH" else 0.03) * day_light_factor)
			_post_mat.set_shader_parameter(&"vignette_strength", 0.22 if _current_tier == "HIGH" else 0.16)
			var day_shallow := Color(0.14, 0.62, 0.68, 1.0)
			var day_deep := underwater_fog_color
			if _current_tod == "DAWN":
				day_shallow = Color(0.14, 0.54, 0.62, 1.0)
				day_deep = Color(0.06, 0.28, 0.40, 1.0)
			elif _current_tod == "EVENING":
				day_shallow = Color(0.15, 0.46, 0.54, 1.0)
				day_deep = Color(0.05, 0.22, 0.34, 1.0)
			_post_mat.set_shader_parameter(&"shallow_tint", day_shallow.lerp(Color(0.05, 0.22, 0.34, 1.0), _night_factor))
			_post_mat.set_shader_parameter(&"fog_color", day_deep.lerp(Color(0.02, 0.09, 0.18, 1.0), _night_factor))

	var target_dust: int = DUST_AMOUNT_HIGH if _current_tier == "HIGH" else (DUST_AMOUNT_MEDIUM if _current_tier == "MEDIUM" else 0)
	if typeof(_dust_particles) == TYPE_OBJECT and is_instance_valid(_dust_particles):
		var want_dust: bool = show_all and target_dust > 0
		if target_dust > 0 and _dust_particles.amount != target_dust:
			_dust_particles.amount = target_dust
		_dust_particles.emitting = want_dust
		_dust_particles.visible = want_dust

	if typeof(_plankton_particles) == TYPE_OBJECT and is_instance_valid(_plankton_particles):
		var target_plank: int = PLANKTON_HIGH if _current_tier == "HIGH" else (PLANKTON_MEDIUM if _current_tier == "MEDIUM" else PLANKTON_LOW)
		var want_plank: bool = _volume_active and _night_factor > 0.25
		if _plankton_particles.amount != target_plank:
			_plankton_particles.amount = target_plank
		_plankton_particles.emitting = want_plank
		_plankton_particles.visible = want_plank
		if _plankton_draw_mat != null:
			var p_alpha: float = smoothstep(0.25, 0.72, _night_factor) * (1.0 if _is_submerged else 0.85)
			_plankton_draw_mat.albedo_color = Color(1.0, 1.0, 1.0, p_alpha)

	if typeof(_kelp_mm) == TYPE_OBJECT and is_instance_valid(_kelp_mm) and _kelp_mm.multimesh != null:
		var target_kelp: int = KELP_HIGH if _current_tier == "HIGH" else (KELP_MEDIUM if _current_tier == "MEDIUM" else KELP_LOW)
		_kelp_mm.multimesh.visible_instance_count = mini(target_kelp, _kelp_placed_count)
		_kelp_mm.visible = _volume_active
		if _kelp_mat != null:
			_kelp_mat.set_shader_parameter(&"sway_amplitude", 0.0 if is_low else kelp_sway_amplitude)
			_kelp_mat.set_shader_parameter(&"use_ramp_texture", 0.0 if is_low else 1.0)
			_kelp_mat.set_shader_parameter(&"water_level", water_level)
			_kelp_mat.set_shader_parameter(&"underwater_caustics_strength", 0.0 if is_low else (_caustics_strength * day_light_factor))

	var show_rays: bool = show_all and _current_tier == "HIGH"
	_effective_godray_intensity = 0.0
	if typeof(_godrays_root) == TYPE_OBJECT and is_instance_valid(_godrays_root):
		_godrays_root.visible = show_rays and day_light_factor > 0.02
		var day_tint := Color(0.68, 0.98, 0.94, 1.0)
		var tod_mult: float = 1.0
		match _current_tod:
			"DAWN":
				day_tint = Color(0.76, 0.92, 0.90, 1.0)
				tod_mult = 0.95
			"EVENING":
				day_tint = Color(0.92, 0.78, 0.64, 1.0)
				tod_mult = 0.85
			"AFTERNOON":
				day_tint = Color(0.70, 0.99, 0.96, 1.0)
				tod_mult = 1.10
		var eff_ray_col: Color = day_tint.lerp(Color(0.32, 0.52, 0.88, 1.0), _night_factor)
		var base_ray_i: float = 0.28 * lerpf(tod_mult, 1.0, _night_factor) * day_light_factor
		_effective_godray_intensity = base_ray_i if show_rays else 0.0
		for i in range(_godray_mats.size()):
			var rmat := _godray_mats[i]
			if rmat != null:
				rmat.set_shader_parameter(&"ray_color", eff_ray_col)
				rmat.set_shader_parameter(&"ray_intensity", (0.28 + 0.05 * float(i % 3)) * lerpf(tod_mult, 1.0, _night_factor) * day_light_factor)

func _orient_godrays_to_sun() -> void:
	if typeof(_godrays_root) != TYPE_OBJECT or not is_instance_valid(_godrays_root):
		return
	_godrays_root.position = Vector3(volume_center.x, water_level - 1.52, volume_center.y)
	var sun_xz := Vector2(0.28, -0.22)
	if typeof(_dir_light) == TYPE_OBJECT and is_instance_valid(_dir_light):
		var light_fwd: Vector3 = -_dir_light.global_transform.basis.z
		sun_xz = Vector2(light_fwd.x, light_fwd.z)
		if sun_xz.length_squared() > 0.0001:
			sun_xz = sun_xz.normalized() * 0.30
		else:
			sun_xz = Vector2(0.22, -0.18)

	var offsets: Array[Vector3] = [
		Vector3(-0.35, 0.02, -0.35),
		Vector3(0.75, 0.06, -0.85),
		Vector3(1.65, -0.02, -0.45),
		Vector3(0.15, -0.04, -1.75),
		Vector3(2.05, 0.04, -1.65),
		Vector3(-1.15, -0.02, 0.35),
	]
	var yaws_deg: Array[float] = [32.0, 68.0, 14.0, -28.0, 52.0, 82.0]
	var up_dir := Vector3(sun_xz.x, 1.0, sun_xz.y).normalized()
	for i in range(mini(GODRAY_COUNT, _godray_meshes.size())):
		var rmi := _godray_meshes[i]
		rmi.position = offsets[i]
		var yaw: float = deg_to_rad(yaws_deg[i])
		var rough_right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := rough_right.cross(up_dir)
		if fwd.length_squared() < 0.0001:
			fwd = Vector3(0.0, 0.0, 1.0)
		fwd = fwd.normalized()
		var right := up_dir.cross(fwd).normalized()
		rmi.transform.basis = Basis(right, up_dir, fwd)

func is_camera_submerged() -> bool:
	return _is_submerged

func get_submersion_depth() -> float:
	return _submersion_depth

func get_active_godray_count() -> int:
	if _volume_active and _is_submerged and _current_tier == "HIGH":
		return _godray_meshes.size()
	return 0

func get_active_mote_count() -> int:
	if typeof(_dust_particles) == TYPE_OBJECT and is_instance_valid(_dust_particles) and _dust_particles.visible and _dust_particles.emitting:
		return _dust_particles.amount
	return 0

func get_active_kelp_count() -> int:
	if typeof(_kelp_mm) == TYPE_OBJECT and is_instance_valid(_kelp_mm) and _kelp_mm.visible and _kelp_mm.multimesh != null:
		return _kelp_mm.multimesh.visible_instance_count
	return 0

func get_post_mesh() -> MeshInstance3D:
	_ensure_children()
	return _post_mesh

func get_post_material() -> ShaderMaterial:
	_ensure_children()
	return _post_mat

func get_dust_particles() -> GPUParticles3D:
	_ensure_children()
	return _dust_particles

func get_kelp_field() -> MultiMeshInstance3D:
	_ensure_children()
	return _kelp_mm

func get_kelp_material() -> ShaderMaterial:
	_ensure_children()
	return _kelp_mat

func get_plankton_particles() -> GPUParticles3D:
	_ensure_children()
	return _plankton_particles

func get_active_plankton_count() -> int:
	if typeof(_plankton_particles) == TYPE_OBJECT and is_instance_valid(_plankton_particles) and _plankton_particles.visible and _plankton_particles.emitting:
		return _plankton_particles.amount
	return 0

func get_night_factor() -> float:
	return _night_factor

func get_effective_godray_intensity() -> float:
	return _effective_godray_intensity

func get_overlay_rect() -> ColorRect:
	_ensure_children()
	return _overlay_rect

func get_overlay_layer() -> CanvasLayer:
	_ensure_children()
	return _overlay_layer
