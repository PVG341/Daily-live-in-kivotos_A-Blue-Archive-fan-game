# scripts/tools/ShaderPreviewStage.gd
class_name ShaderPreviewStage
extends Node3D

const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")
const HubLightingControllerScript := preload("res://scripts/hub/HubLightingController.gd")
const FurnitureMeshFactoryScript := preload("res://scripts/hub/FurnitureMeshFactory.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const StylizedGrassFieldScript := preload("res://scripts/hub/StylizedGrassField.gd")
const ChunkedFoliageFieldScript := preload("res://scripts/hub/ChunkedFoliageField.gd")
const UnderwaterVolumeScript := preload("res://scripts/hub/UnderwaterVolume.gd")
const StylizedLightFixtureScript := preload("res://scripts/hub/StylizedLightFixture.gd")
const PreviewAssetScannerScript := preload("res://scripts/tools/PreviewAssetScanner.gd")

const STYLIZED_GROUND_SHADER := preload("res://shaders/stylized_ground.gdshader")
const STYLIZED_SAND_SHADER := preload("res://shaders/stylized_sand.gdshader")
const STYLIZED_WATER_SHADER := preload("res://shaders/stylized_water.gdshader")
const STYLIZED_WATER_LOW_SHADER := preload("res://shaders/stylized_water_low.gdshader")
const STYLIZED_SKY_SHADER := preload("res://shaders/stylized_sky.gdshader")
const TOON_RAMP := preload("res://assets/shaders/totk_toon_ramp.tres")

const _TOD_CYCLE: Array[String] = ["DAWN", "MORNING", "AFTERNOON", "EVENING", "NIGHT"]
const _TOD_TO_NORMALIZED: Dictionary = {
	"DAWN": 0.20,
	"MORNING": 0.36,
	"AFTERNOON": 0.56,
	"EVENING": 0.76,
	"NIGHT": 0.96,
}
const _CHIBI_ANIMS: Array[String] = ["Cafe_Idle", "Cafe_Reaction", "Move_Ing", "Normal_Attack_Ing", "Exs"]

const _VIEW_NATURE: String = "NATURE"
const _VIEW_DIORAMA: String = "DIORAMA"
const _VIEW_SINGLE: String = "SINGLE"

const NATURE_POND_CENTER := Vector2(4.2, -2.4)
const NATURE_WATER_LEVEL: float = -0.15

@export var skip_external_assets: bool = false

@export_group("Water Surface (Daylight)")
@export var water_shallow_color_day: Color = Color(0.435, 0.839, 0.769, 1.0)
@export var water_deep_color_day: Color = Color(0.122, 0.435, 0.588, 1.0)
@export_range(0.0, 0.5, 0.002) var water_ripple_speed: float = 0.028
@export_range(0.0, 1.0, 0.01) var water_ripple_strength: float = 0.16
@export_range(0.0, 0.05, 0.001) var water_refract_strength: float = 0.006
@export_range(0.5, 8.0, 0.1) var water_fresnel_power: float = 3.6
@export_range(0.0, 1.0, 0.02) var water_reflection_strength: float = 0.62
@export_range(0.0, 0.12, 0.002) var water_reflection_distortion: float = 0.035
@export var day_water_ref_lighting: bool = true

@export_group("Night & Time of Day")
@export_range(0.0, 1.0, 0.005) var time_of_day_value: float = 0.36
@export var water_shallow_color_night: Color = Color(0.071, 0.200, 0.239, 1.0)
@export var water_deep_color_night: Color = Color(0.027, 0.075, 0.122, 1.0)
@export_range(0.0, 1.0, 0.02) var water_reflection_strength_night: float = 0.88
@export_range(0.0, 0.12, 0.002) var water_reflection_distortion_night: float = 0.056
@export var moon_light_color: Color = Color(0.498, 0.612, 0.839, 1.0)

var current_preset: String = "HIGH"
var current_tod: String = "MORNING"
var cel_enabled: bool = true
var view_mode: String = _VIEW_NATURE

var world_env: WorldEnvironment = null
var dir_light: DirectionalLight3D = null
var lighting_controller: HubLightingControllerScript = null
var nature_lab_root: Node3D = null
var sand_shore_mesh: MeshInstance3D = null
var meadow_ground_mesh: MeshInstance3D = null
var water_mesh: MeshInstance3D = null
var shore_rocks_root: Node3D = null
var pond_dock_root: Node3D = null
var _nature_tree_root: Node3D = null
var architecture_root: Node3D = null
var foliage_root: Node3D = null
var grass_field: StylizedGrassFieldScript = null
var chunked_foliage: ChunkedFoliageFieldScript = null
var underwater_volume: UnderwaterVolumeScript = null
var light_fixtures_root: Node3D = null
var _light_fixtures: Array[StylizedLightFixtureScript] = []
var diorama_root: Node3D = null
var single_model_root: Node3D = null
var character_root: Node3D = null
var preview_camera: Camera3D = null
var reflection_viewport: SubViewport = null
var reflection_camera: Camera3D = null

var _shared_noise_tex: ImageTexture = null
var _water_noise_tex: ImageTexture = null
var _water_normal_tex: ImageTexture = null
var _nature_path_mask_tex: ImageTexture = null
var _sand_mat: ShaderMaterial = null
var _ground_mat: ShaderMaterial = null
var _water_mat: ShaderMaterial = null
var _water_low_mat: ShaderMaterial = null
var _sky_mat: ShaderMaterial = null
var _active_night_factor: float = 0.0
var _active_fog_color: Color = Color(0.76, 0.88, 1.0, 1.0)
var _active_warm_color: Color = Color(1.0, 0.96, 0.88, 1.0)
var _active_cloud_strength: float = 0.44
var _grass_configured_mode: String = ""
var is_overhead_view: bool = false
var is_underwater_view: bool = false
var demo_lights_enabled: bool = true
var current_foliage_preset: String = "MEADOW_GRASS"

var _hud_layer: CanvasLayer = null
var _status_label: Label = null
var _fps_label: Label = null
var _copy_feedback_label: Label = null
var _model_info_label: Label = null
var _single_controls_box: VBoxContainer = null
var _scale_slider: HSlider = null
var _scale_val_label: Label = null
var _z_up_btn: Button = null
var _mode_nature_btn: Button = null
var _mode_diorama_btn: Button = null
var _mode_single_btn: Button = null
var _preset_meadow_btn: Button = null
var _preset_rice_btn: Button = null
var _cel_btn: Button = null
var _overhead_btn: Button = null
var _underwater_btn: Button = null
var _lights_btn: Button = null
var _tod_slider: HSlider = null
var _tod_val_label: Label = null
var _play_pause_btn: Button = null
var _shadow_swatch: ColorRect = null

var _scanned_assets: Array[Dictionary] = []
var _selected_asset_idx: int = 0
var _single_scale: float = 1.0
var _single_z_up: bool = false
var _single_model_node: Node3D = null
var _active_chibi_anim: String = "Cafe_Idle"
var _chibi_anim_paused: bool = false
var _hoshino_anim_player: AnimationPlayer = null

var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.0
var _rmb_held: bool = false
var _fps_accum: float = 0.0
var _built: bool = false
var _suppress_slider_signals: bool = false

var _tuning: Dictionary = {
	"shadow_r": 0.42,
	"shadow_g": 0.46,
	"shadow_b": 0.68,
	"shadow_threshold": 0.45,
	"shadow_smoothness": 0.08,
	"face_shading_softness": 0.50,
	"rim_strength": 0.28,
	"outline_width": 0.0045,
	"fog_depth_begin": 45.0,
	"fog_depth_end": 195.0,
	"glow_bloom": 0.12,
	"wind_strength": 0.095,
}
var _slider_widgets: Dictionary = {}
var _slider_val_labels: Dictionary = {}

class _PreviewSettingsProxy extends Node:
	var active_preset: String = "HIGH"
	var bloom_enabled: bool = true
	var dof_enabled: bool = true
	var shadow_tier: int = 3

func _ready() -> void:
	_build_stage()
	apply_preview_state(current_preset, current_tod, cel_enabled, 0.0)
	play_chibi_animation(_active_chibi_anim, -1.0)

func _exit_tree() -> void:
	if _rmb_held and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_rmb_held = false
	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.set_active(false)
	if typeof(reflection_viewport) == TYPE_OBJECT and is_instance_valid(reflection_viewport):
		reflection_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_clear_single_model()

func _unhandled_input(event: InputEvent) -> void:
	if DisplayServer.get_name() != "headless":
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_rmb_held = mb.pressed
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _rmb_held else Input.MOUSE_MODE_VISIBLE
		elif event is InputEventMouseMotion and _rmb_held and preview_camera != null:
			var mm := event as InputEventMouseMotion
			_cam_yaw -= mm.relative.x * 0.0032
			_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.0032, -1.38, 1.38)
			_apply_camera_angles()

	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		match k:
			KEY_1:
				apply_preview_state("LOW", current_tod, cel_enabled)
			KEY_2:
				apply_preview_state("MEDIUM", current_tod, cel_enabled)
			KEY_3:
				apply_preview_state("HIGH", current_tod, cel_enabled)
			KEY_T:
				var idx: int = _TOD_CYCLE.find(current_tod)
				var next_tod: String = _TOD_CYCLE[(idx + 1) % _TOD_CYCLE.size()]
				apply_preview_state(current_preset, next_tod, cel_enabled)
			KEY_C:
				apply_preview_state(current_preset, current_tod, not cel_enabled)
			KEY_V:
				toggle_overhead_view()
			KEY_U:
				toggle_underwater_view()
			KEY_L:
				toggle_demo_lights()
			KEY_R:
				set_foliage_preset("RICE_FIELD" if current_foliage_preset == "MEADOW_GRASS" else "MEADOW_GRASS")
			KEY_H:
				toggle_hud_visible()
			KEY_BRACKETLEFT:
				if view_mode == _VIEW_SINGLE:
					step_single_model(-1)
			KEY_BRACKETRIGHT:
				if view_mode == _VIEW_SINGLE:
					step_single_model(1)

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if preview_camera != null and is_instance_valid(preview_camera):
		var move_vec := Vector3.ZERO
		var cam_basis := preview_camera.global_transform.basis
		var fwd := -cam_basis.z
		var right := cam_basis.x
		if Input.is_key_pressed(KEY_W):
			move_vec += fwd
		if Input.is_key_pressed(KEY_S):
			move_vec -= fwd
		if Input.is_key_pressed(KEY_D):
			move_vec += right
		if Input.is_key_pressed(KEY_A):
			move_vec -= right
		if Input.is_key_pressed(KEY_E):
			move_vec += Vector3.UP
		if Input.is_key_pressed(KEY_Q):
			move_vec += Vector3.DOWN
		if move_vec.length_squared() > 0.0001:
			var speed: float = 18.0 if Input.is_key_pressed(KEY_SHIFT) else 5.2
			preview_camera.position += move_vec.normalized() * speed * delta
		if view_mode == _VIEW_NATURE and typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
			chunked_foliage.update_camera_position(preview_camera.global_position, false)
		if view_mode == _VIEW_NATURE and typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
			underwater_volume.update_camera(preview_camera, delta)
		_sync_planar_reflection()

	_fps_accum += delta
	if _fps_accum >= 0.2:
		_fps_accum = 0.0
		_update_fps_readout()

func _apply_camera_angles() -> void:
	if preview_camera == null:
		return
	preview_camera.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)

func _sample_meadow_height(wx: float, wz: float) -> float:
	# Flat central plateau for Diorama (-2.4..2.4, -5.6..-1.2), walkway & Chibi so objects sit at y = 0.0 cleanly.
	if absf(wx) < 3.6 and wz > -6.4 and wz < 6.4:
		return 0.0
	var dist_x: float = maxf(0.0, absf(wx) - 3.6)
	var dist_z: float = maxf(0.0, (-wz - 6.4) if wz < -6.4 else (wz - 6.4 if wz > 6.4 else 0.0))
	var edge_dist: float = sqrt(dist_x * dist_x + dist_z * dist_z)
	var blend: float = clampf(edge_dist / 4.2, 0.0, 1.0)
	blend = blend * blend * (3.0 - 2.0 * blend)
	var undulation: float = 0.85 + 0.55 * sin(wx * 0.24 + 0.4) * cos(wz * 0.22 - 0.3) + 0.35 * sin(wx * 0.14 - wz * 0.17)
	return maxf(0.0, undulation * blend)

func _build_stage() -> void:
	if _built:
		return
	_built = true
	_ensure_shared_noise_texture()
	_ensure_water_noise_texture()
	_ensure_water_normal_texture()

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = STYLIZED_SKY_SHADER
	sky.sky_material = _sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.48
	world_env.environment = env
	add_child(world_env)

	dir_light = DirectionalLight3D.new()
	dir_light.name = "DirectionalLight3D"
	dir_light.shadow_enabled = true
	add_child(dir_light)

	lighting_controller = HubLightingControllerScript.new()
	lighting_controller.name = "HubLightingController"
	add_child(lighting_controller)
	lighting_controller.bind_scene(self)

	_build_nature_lab()
	_build_architecture()
	_build_foliage()
	_build_character()
	_build_asset_stages()

	preview_camera = Camera3D.new()
	preview_camera.name = "PreviewCamera"
	preview_camera.cull_mask = 1 | 2 | 4 | 8
	preview_camera.fov = 45.0
	preview_camera.far = 450.0
	add_child(preview_camera)

	_build_hud()
	set_view_mode(_VIEW_NATURE)
	_sync_planar_reflection()

func _ensure_shared_noise_texture() -> ImageTexture:
	if _shared_noise_tex != null:
		return _shared_noise_tex
	var noise := FastNoiseLite.new()
	noise.seed = 202612
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	var img: Image = noise.get_seamless_image(256, 256, false, false, 0.15)
	if img != null:
		img.generate_mipmaps()
		_shared_noise_tex = ImageTexture.create_from_image(img)
	return _shared_noise_tex

func _ensure_water_noise_texture() -> ImageTexture:
	if _water_noise_tex != null:
		return _water_noise_tex
	var noise := FastNoiseLite.new()
	noise.seed = 202699
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.022
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2
	var img: Image = noise.get_seamless_image(128, 128, false, false, 0.15)
	if img != null:
		img.generate_mipmaps()
		_water_noise_tex = ImageTexture.create_from_image(img)
	return _water_noise_tex

func _ensure_water_normal_texture() -> ImageTexture:
	if _water_normal_tex != null:
		return _water_normal_tex
	const TEX_SZ := 128
	var noise := FastNoiseLite.new()
	noise.seed = 202705
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.032
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 2
	var h_img: Image = noise.get_seamless_image(TEX_SZ, TEX_SZ, false, false, 0.18)
	var bytes := PackedByteArray()
	bytes.resize(TEX_SZ * TEX_SZ * 3)
	if h_img != null:
		for y in range(TEX_SZ):
			var ym: int = (y + TEX_SZ - 1) % TEX_SZ
			var yp: int = (y + 1) % TEX_SZ
			for x in range(TEX_SZ):
				var xm: int = (x + TEX_SZ - 1) % TEX_SZ
				var xp: int = (x + 1) % TEX_SZ
				var hl: float = h_img.get_pixel(xm, y).r
				var hr: float = h_img.get_pixel(xp, y).r
				var hu: float = h_img.get_pixel(x, ym).r
				var hd: float = h_img.get_pixel(x, yp).r
				var n := Vector3(-(hr - hl) * 3.5, 1.0, -(hd - hu) * 3.5).normalized()
				var idx: int = (y * TEX_SZ + x) * 3
				bytes[idx] = clampi(int(round((n.x * 0.5 + 0.5) * 255.0)), 0, 255)
				bytes[idx + 1] = clampi(int(round((n.z * 0.5 + 0.5) * 255.0)), 0, 255)
				bytes[idx + 2] = 255
	else:
		for i in range(TEX_SZ * TEX_SZ):
			var idx: int = i * 3
			bytes[idx] = 128
			bytes[idx + 1] = 128
			bytes[idx + 2] = 255
	var n_img := Image.create_from_data(TEX_SZ, TEX_SZ, false, Image.FORMAT_RGB8, bytes)
	n_img.generate_mipmaps()
	_water_normal_tex = ImageTexture.create_from_image(n_img)
	return _water_normal_tex

func _nature_pond_radius(ang: float) -> float:
	return 6.0 + 0.85 * sin(ang * 2.0 + 0.5) + 0.45 * cos(ang * 3.0 - 0.7)

func _nature_shore_sdf(wx: float, wz: float) -> float:
	var dx: float = wx - NATURE_POND_CENTER.x
	var dz: float = wz - NATURE_POND_CENTER.y
	return sqrt(dx * dx + dz * dz) - _nature_pond_radius(atan2(dz, dx))

func _nature_height_from_sdf(d: float, wx: float, wz: float) -> float:
	if d <= 0.0:
		var t_in: float = clampf(-d / 4.2, 0.0, 1.0)
		return NATURE_WATER_LEVEL - pow(t_in, 0.82) * 3.10
	if d <= 0.85:
		var t_beach: float = d / 0.85
		var s_beach: float = t_beach * t_beach * (3.0 - 2.0 * t_beach)
		return lerpf(NATURE_WATER_LEVEL, 0.32, s_beach)
	var t_hill: float = clampf((d - 0.85) / 14.0, 0.0, 1.0)
	var hill_env: float = sin(wx * 0.16 + 0.3) * cos(wz * 0.15 - 0.4) * 0.5 + 0.5
	var far_rise: float = t_hill * t_hill * (0.45 + 0.90 * hill_env)
	var blend_lip: float = clampf((d - 0.85) / 2.0, 0.0, 1.0)
	blend_lip = blend_lip * blend_lip * (3.0 - 2.0 * blend_lip)
	return 0.32 + far_rise * blend_lip

func _is_point_in_nature_pond(wx: float, wz: float) -> bool:
	return _nature_shore_sdf(wx, wz) < 0.0

func _sample_nature_height(wx: float, wz: float) -> float:
	return _nature_height_from_sdf(_nature_shore_sdf(wx, wz), wx, wz)

func _dist_to_segment_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var denom: float = ab.length_squared()
	if denom <= 0.00001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _nature_path_sdf(wx: float, wz: float) -> float:
	var p := Vector2(wx, wz)
	var pts: Array[Vector2] = [
		Vector2(-52.0, 48.0),
		Vector2(-36.0, 34.0),
		Vector2(-21.0, 22.0),
		Vector2(-12.5, 14.0),
		Vector2(-8.2, 6.2),
		Vector2(-6.6, 2.0),
		Vector2(-6.3, -2.2),
		Vector2(-4.8, -6.5),
		Vector2(-1.0, -10.2),
		Vector2(3.8, -11.8),
		Vector2(9.2, -11.2),
		Vector2(14.5, -9.2),
		Vector2(21.5, -10.5),
		Vector2(31.0, -16.5),
		Vector2(42.0, -28.0),
		Vector2(54.0, -42.0),
	]
	var min_d: float = 999.0
	for i in range(pts.size() - 1):
		min_d = minf(min_d, _dist_to_segment_2d(p, pts[i], pts[i + 1]))
	return min_d

func _sample_nature_grass_mask(wx: float, wz: float) -> float:
	var shore_d: float = _nature_shore_sdf(wx, wz)
	var shore_mask: float = smoothstep(0.92, 1.95, shore_d)
	var path_d: float = _nature_path_sdf(wx, wz)
	var path_mask: float = smoothstep(1.32, 2.35, path_d)
	var dx_c: float = wx - (-2.35)
	var dz_c: float = wz - 0.55
	var char_mask: float = smoothstep(0.48, 1.12, sqrt(dx_c * dx_c + dz_c * dz_c))
	var dx_s: float = wx - (-3.15)
	var dz_s: float = wz - 1.55
	var sight_mask: float = smoothstep(0.62, 1.50, sqrt(dx_s * dx_s + dz_s * dz_s))
	return minf(shore_mask, minf(path_mask, minf(char_mask, sight_mask)))

func _ensure_nature_path_mask_texture() -> ImageTexture:
	if _nature_path_mask_tex != null:
		return _nature_path_mask_tex
	var size: int = 256
	var bytes := PackedByteArray()
	bytes.resize(size * size)
	for gz in range(size):
		var wz: float = -64.0 + (float(gz) + 0.5) / float(size) * 128.0
		var row_off: int = gz * size
		for gx in range(size):
			var wx: float = -64.0 + (float(gx) + 0.5) / float(size) * 128.0
			var d: float = _nature_path_sdf(wx, wz)
			var border_d: float = maxf(absf(wx), absf(wz))
			var edge_fade: float = 1.0 - smoothstep(58.0, 63.0, border_d)
			var val: float = (1.0 - smoothstep(0.75, 1.35, d)) * edge_fade
			bytes[row_off + gx] = clampi(int(round(val * 255.0)), 0, 255)
	var img := Image.create_from_data(size, size, false, Image.FORMAT_L8, bytes)
	_nature_path_mask_tex = ImageTexture.create_from_image(img)
	return _nature_path_mask_tex

func _is_nature_grass_excluded(wx: float, wz: float) -> bool:
	return _sample_nature_grass_mask(wx, wz) < 0.08

func _nature_outer_square_radius(ang: float) -> float:
	var dir_x: float = cos(ang)
	var dir_z: float = sin(ang)
	var tx: float = INF
	if dir_x > 0.0001:
		tx = (72.0 - NATURE_POND_CENTER.x) / dir_x
	elif dir_x < -0.0001:
		tx = (-72.0 - NATURE_POND_CENTER.x) / dir_x
	var tz: float = INF
	if dir_z > 0.0001:
		tz = (72.0 - NATURE_POND_CENTER.y) / dir_z
	elif dir_z < -0.0001:
		tz = (-72.0 - NATURE_POND_CENTER.y) / dir_z
	return minf(tx, tz)

func _build_nature_sand_mesh() -> ArrayMesh:
	var ang_segs: int = 64
	var rad_segs: int = 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cx: float = NATURE_POND_CENTER.x
	var cz: float = NATURE_POND_CENTER.y
	var center_pt := Vector3(cx, _sample_nature_height(cx, cz), cz)
	var ring_pts: Array = []

	for r_i in range(rad_segs + 1):
		var t_r: float = float(r_i + 1) / float(rad_segs + 1)
		var ring: PackedVector3Array = PackedVector3Array()
		ring.resize(ang_segs)
		for a_i in range(ang_segs):
			var ang: float = (float(a_i) / float(ang_segs)) * TAU
			var r_border: float = _nature_pond_radius(ang) + 0.85
			var rad: float = lerpf(0.18, r_border, t_r)
			var wx: float = cx + cos(ang) * rad
			var wz: float = cz + sin(ang) * rad
			ring[a_i] = Vector3(wx, _sample_nature_height(wx, wz), wz)
		ring_pts.append(ring)

	var first_ring: PackedVector3Array = ring_pts[0]
	for a_i in range(ang_segs):
		var next_a: int = (a_i + 1) % ang_segs
		var p1: Vector3 = first_ring[a_i]
		var p2: Vector3 = first_ring[next_a]
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(center_pt)
		st.set_uv(Vector2(p1.x * 0.1, p1.z * 0.1))
		st.add_vertex(p1)
		st.set_uv(Vector2(p2.x * 0.1, p2.z * 0.1))
		st.add_vertex(p2)

	for r_i in range(rad_segs):
		var r0: PackedVector3Array = ring_pts[r_i]
		var r1: PackedVector3Array = ring_pts[r_i + 1]
		for a_i in range(ang_segs):
			var next_a: int = (a_i + 1) % ang_segs
			var p00: Vector3 = r0[a_i]
			var p10: Vector3 = r1[a_i]
			var p11: Vector3 = r1[next_a]
			var p01: Vector3 = r0[next_a]

			st.set_uv(Vector2(p00.x * 0.1, p00.z * 0.1))
			st.add_vertex(p00)
			st.set_uv(Vector2(p10.x * 0.1, p10.z * 0.1))
			st.add_vertex(p10)
			st.set_uv(Vector2(p11.x * 0.1, p11.z * 0.1))
			st.add_vertex(p11)

			st.set_uv(Vector2(p00.x * 0.1, p00.z * 0.1))
			st.add_vertex(p00)
			st.set_uv(Vector2(p11.x * 0.1, p11.z * 0.1))
			st.add_vertex(p11)
			st.set_uv(Vector2(p01.x * 0.1, p01.z * 0.1))
			st.add_vertex(p01)

	st.generate_normals()
	return st.commit()

func _build_nature_ground_mesh() -> ArrayMesh:
	var ang_segs: int = 64
	var rad_segs: int = 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cx: float = NATURE_POND_CENTER.x
	var cz: float = NATURE_POND_CENTER.y
	var ring_pts: Array = []

	for r_i in range(rad_segs + 1):
		var t_r: float = float(r_i) / float(rad_segs)
		var ring: PackedVector3Array = PackedVector3Array()
		ring.resize(ang_segs)
		for a_i in range(ang_segs):
			var ang: float = (float(a_i) / float(ang_segs)) * TAU
			var r_border: float = _nature_pond_radius(ang) + 0.85
			var r_outer: float = _nature_outer_square_radius(ang)
			var rad: float = lerpf(r_border, r_outer, t_r)
			var wx: float = cx + cos(ang) * rad
			var wz: float = cz + sin(ang) * rad
			ring[a_i] = Vector3(wx, _sample_nature_height(wx, wz), wz)
		ring_pts.append(ring)

	for r_i in range(rad_segs):
		var r0: PackedVector3Array = ring_pts[r_i]
		var r1: PackedVector3Array = ring_pts[r_i + 1]
		for a_i in range(ang_segs):
			var next_a: int = (a_i + 1) % ang_segs
			var p00: Vector3 = r0[a_i]
			var p10: Vector3 = r1[a_i]
			var p11: Vector3 = r1[next_a]
			var p01: Vector3 = r0[next_a]

			st.set_uv(Vector2(p00.x * 0.05, p00.z * 0.05))
			st.add_vertex(p00)
			st.set_uv(Vector2(p10.x * 0.05, p10.z * 0.05))
			st.add_vertex(p10)
			st.set_uv(Vector2(p11.x * 0.05, p11.z * 0.05))
			st.add_vertex(p11)

			st.set_uv(Vector2(p00.x * 0.05, p00.z * 0.05))
			st.add_vertex(p00)
			st.set_uv(Vector2(p11.x * 0.05, p11.z * 0.05))
			st.add_vertex(p11)
			st.set_uv(Vector2(p01.x * 0.05, p01.z * 0.05))
			st.add_vertex(p01)

	st.generate_normals()
	return st.commit()

func _build_stylized_rock_mesh(seed_val: int, radii: Vector3) -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 14
	sph.rings = 10

	var base_arr := ArrayMesh.new()
	base_arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())

	var mdt := MeshDataTool.new()
	mdt.create_from_surface(base_arr, 0)
	var ph: float = float(seed_val) * 1.37
	for i in range(mdt.get_vertex_count()):
		var v: Vector3 = mdt.get_vertex(i)
		var warp: float = 1.0 + 0.16 * sin(v.x * 3.2 + ph) * cos(v.z * 2.8 - ph) + 0.10 * sin(v.y * 4.1 + v.x * 2.1)
		v *= warp
		v *= radii
		if v.y < -radii.y * 0.45:
			v.y = lerpf(v.y, -radii.y * 0.45, 0.55)
		mdt.set_vertex(i, v)

	var warped_arr := ArrayMesh.new()
	mdt.commit_to_surface(warped_arr)
	var st := SurfaceTool.new()
	st.create_from(warped_arr, 0)
	st.generate_normals()
	return st.commit()

func _build_nature_lab() -> void:
	nature_lab_root = Node3D.new()
	nature_lab_root.name = "NatureLabRoot"
	add_child(nature_lab_root)

	_sand_mat = ShaderMaterial.new()
	_sand_mat.shader = STYLIZED_SAND_SHADER
	_sand_mat.set_shader_parameter(&"noise_tex", _shared_noise_tex)
	_sand_mat.set_shader_parameter(&"caustics_tex", UnderwaterVolumeScript.get_shared_caustics_texture())
	_sand_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	_sand_mat.set_shader_parameter(&"water_level", NATURE_WATER_LEVEL)
	_sand_mat.set_shader_parameter(&"pebble_density", 0.58)
	_sand_mat.next_pass = null

	sand_shore_mesh = MeshInstance3D.new()
	sand_shore_mesh.name = "SandShoreMesh"
	sand_shore_mesh.mesh = _build_nature_sand_mesh()
	sand_shore_mesh.layers = 8
	sand_shore_mesh.material_override = _sand_mat
	sand_shore_mesh.add_to_group(&"skip_cel_applier")
	nature_lab_root.add_child(sand_shore_mesh)

	_ensure_nature_path_mask_texture()
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = STYLIZED_GROUND_SHADER
	_ground_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	_ground_mat.set_shader_parameter(&"painterly_field_tex", StylizedGrassFieldScript.get_shared_painterly_field_texture())
	_ground_mat.set_shader_parameter(&"use_painterly_field_tex", 1.0)
	_ground_mat.set_shader_parameter(&"painterly_field_scale", 0.045)
	_ground_mat.set_shader_parameter(&"hill_normal_strength", 0.68)
	_ground_mat.set_shader_parameter(&"ground_dark_color", Color(0.24, 0.52, 0.29, 1.0))
	_ground_mat.set_shader_parameter(&"ground_light_color", Color(0.50, 0.74, 0.29, 1.0))
	_ground_mat.set_shader_parameter(&"macro_tint_color", Color(0.65, 0.80, 0.32, 1.0))
	_ground_mat.set_shader_parameter(&"macro_variation_scale", 0.14)
	_ground_mat.set_shader_parameter(&"macro_variation_strength", 0.32)
	_ground_mat.set_shader_parameter(&"root_ao_tint", 0.95)
	_ground_mat.set_shader_parameter(&"path_mask_tex", _nature_path_mask_tex)
	_ground_mat.set_shader_parameter(&"path_mask_bounds", Vector4(-64.0, -64.0, 128.0, 128.0))
	_ground_mat.set_shader_parameter(&"use_path_mask", 1.0)
	_ground_mat.set_shader_parameter(&"cloud_shadow_tex", ChunkedFoliageFieldScript.get_shared_cloud_shadow_texture())
	_ground_mat.next_pass = null

	meadow_ground_mesh = MeshInstance3D.new()
	meadow_ground_mesh.name = "MeadowGroundMesh"
	meadow_ground_mesh.mesh = _build_nature_ground_mesh()
	meadow_ground_mesh.material_override = _ground_mat
	meadow_ground_mesh.add_to_group(&"skip_cel_applier")
	nature_lab_root.add_child(meadow_ground_mesh)

	chunked_foliage = ChunkedFoliageFieldScript.new()
	chunked_foliage.name = "ChunkedFoliageField"
	chunked_foliage.world_bounds = Rect2(-60.0, -60.0, 120.0, 120.0)
	chunked_foliage.auto_sync_settings = false
	chunked_foliage.preset_id = current_foliage_preset
	chunked_foliage.height_sampler = Callable(self, "_sample_nature_height")
	chunked_foliage.edge_mask_sampler = Callable(self, "_sample_nature_grass_mask")
	nature_lab_root.add_child(chunked_foliage)
	_sync_ground_preset_colors()

	reflection_viewport = SubViewport.new()
	reflection_viewport.name = "PlanarReflectionViewport"
	reflection_viewport.size = Vector2i(320, 180)
	reflection_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	reflection_viewport.msaa_3d = Viewport.MSAA_DISABLED
	reflection_viewport.positional_shadow_atlas_size = 0
	reflection_viewport.transparent_bg = false
	nature_lab_root.add_child(reflection_viewport)

	reflection_camera = Camera3D.new()
	reflection_camera.name = "PlanarReflectionCamera"
	reflection_camera.cull_mask = 1
	reflection_camera.fov = 45.0
	reflection_camera.far = 450.0
	reflection_camera.current = true
	reflection_viewport.add_child(reflection_camera)

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = STYLIZED_WATER_SHADER
	_water_mat.set_shader_parameter(&"noise_tex", _water_noise_tex)
	_water_mat.set_shader_parameter(&"water_normal_tex", _ensure_water_normal_texture())
	_water_mat.set_shader_parameter(&"use_water_normal_tex", 1.0)
	_water_mat.set_shader_parameter(&"planar_reflection_tex", reflection_viewport.get_texture())
	_water_mat.next_pass = null

	_water_low_mat = ShaderMaterial.new()
	_water_low_mat.shader = STYLIZED_WATER_LOW_SHADER
	_water_low_mat.next_pass = null

	water_mesh = MeshInstance3D.new()
	water_mesh.name = "WaterSurfaceMesh"
	var w_plane := PlaneMesh.new()
	w_plane.size = Vector2(20.0, 20.0)
	w_plane.subdivide_width = 20
	w_plane.subdivide_depth = 20
	water_mesh.mesh = w_plane
	water_mesh.position = Vector3(NATURE_POND_CENTER.x, NATURE_WATER_LEVEL, NATURE_POND_CENTER.y)
	water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_mesh.layers = 4
	water_mesh.material_override = _water_mat
	water_mesh.add_to_group(&"skip_cel_applier")
	nature_lab_root.add_child(water_mesh)

	shore_rocks_root = Node3D.new()
	shore_rocks_root.name = "ShoreRocksRoot"
	nature_lab_root.add_child(shore_rocks_root)

	var mat_rock_dry := StandardMaterial3D.new()
	mat_rock_dry.albedo_color = Color(0.58, 0.56, 0.54)
	var mat_rock_wet := StandardMaterial3D.new()
	mat_rock_wet.albedo_color = Color(0.46, 0.50, 0.49)

	var rock_specs: Array[Dictionary] = [
		{"name": "ShoreRock_01", "ang": -2.05, "d": 0.25, "radii": Vector3(0.75, 0.45, 0.62), "ry": 22.0, "mode": "shore", "seed": 11},
		{"name": "ShoreRock_02", "ang": -0.35, "d": 0.28, "radii": Vector3(0.68, 0.42, 0.56), "ry": -35.0, "mode": "shore", "seed": 23},
		{"name": "HalfRock_01", "ang": -1.35, "d": -1.55, "radii": Vector3(0.92, 0.66, 0.82), "ry": 15.0, "mode": "half", "seed": 37},
		{"name": "HalfRock_02", "ang": 0.45, "d": -1.75, "radii": Vector3(0.85, 0.62, 0.76), "ry": 64.0, "mode": "half", "seed": 49},
		{"name": "HalfRock_03", "ang": 1.75, "d": -1.35, "radii": Vector3(0.68, 0.50, 0.58), "ry": -28.0, "mode": "half", "seed": 59},
		{"name": "SubRock_01", "ang": 2.15, "d": -1.15, "radii": Vector3(0.60, 0.26, 0.52), "ry": 42.0, "mode": "sub", "seed": 71},
		{"name": "SubRock_02", "ang": -0.85, "d": -1.25, "radii": Vector3(0.55, 0.26, 0.48), "ry": -18.0, "mode": "sub", "seed": 83},
		{"name": "DeepRock_01", "ang": -0.65, "d": -2.85, "radii": Vector3(0.72, 0.34, 0.64), "ry": 31.0, "mode": "sub", "seed": 97},
		{"name": "DeepRock_02", "ang": 2.85, "d": -2.55, "radii": Vector3(0.62, 0.28, 0.54), "ry": -52.0, "mode": "sub", "seed": 109},
	]
	for spec in rock_specs:
		var ang: float = float(spec["ang"])
		var r_pos: float = _nature_pond_radius(ang) + float(spec["d"])
		var wx: float = NATURE_POND_CENTER.x + cos(ang) * r_pos
		var wz: float = NATURE_POND_CENTER.y + sin(ang) * r_pos
		var gy: float = _sample_nature_height(wx, wz)
		var radii: Vector3 = spec["radii"] as Vector3
		var mode_str: String = str(spec["mode"])
		var eff_radii: Vector3 = radii
		var py: float = gy + radii.y * 0.52
		if mode_str == "half":
			var top_y: float = NATURE_WATER_LEVEL + radii.y * 0.62
			var span_y: float = maxf(radii.y * 2.0, top_y - (gy - 0.25))
			eff_radii.y = span_y * 0.5
			py = top_y - eff_radii.y
		elif mode_str == "sub":
			py = gy + radii.y * 0.48
		var rock_mi := MeshInstance3D.new()
		rock_mi.name = str(spec["name"])
		var rmesh: ArrayMesh = _build_stylized_rock_mesh(int(spec["seed"]), eff_radii)
		rmesh.surface_set_material(0, mat_rock_wet if mode_str == "sub" else mat_rock_dry)
		rock_mi.mesh = rmesh
		rock_mi.layers = 8 if mode_str == "sub" else 1
		rock_mi.position = Vector3(wx, py, wz)
		rock_mi.rotation_degrees = Vector3(0.0, float(spec["ry"]), 0.0)
		shore_rocks_root.add_child(rock_mi)

	_nature_tree_root = Node3D.new()
	_nature_tree_root.name = "NatureTreeRoot"
	var t_ang: float = 3.16
	var t_r: float = _nature_pond_radius(t_ang) + 2.8
	var tx: float = NATURE_POND_CENTER.x + cos(t_ang) * t_r
	var tz: float = NATURE_POND_CENTER.y + sin(t_ang) * t_r
	_nature_tree_root.position = Vector3(tx, _sample_nature_height(tx, tz) - 0.15, tz)
	nature_lab_root.add_child(_nature_tree_root)

	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.46, 0.30, 0.19)
	var trunk_mi := MeshInstance3D.new()
	trunk_mi.name = "NatureTreeTrunk"
	var trunk_cyl := CylinderMesh.new()
	trunk_cyl.top_radius = 0.22
	trunk_cyl.bottom_radius = 0.36
	trunk_cyl.height = 2.35
	trunk_cyl.material = bark_mat
	trunk_mi.mesh = trunk_cyl
	trunk_mi.position = Vector3(0.0, 1.15, 0.0)
	_nature_tree_root.add_child(trunk_mi)

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.28, 0.64, 0.32)
	for leaf_spec in [
		{"name": "NatureTreeLeaf_Center", "r": 1.12, "pos": Vector3(0.0, 2.65, 0.0)},
		{"name": "NatureTreeLeaf_L", "r": 0.82, "pos": Vector3(-0.68, 2.36, 0.25)},
		{"name": "NatureTreeLeaf_R", "r": 0.78, "pos": Vector3(0.65, 2.40, -0.15)},
		{"name": "NatureTreeLeaf_Crown", "r": 0.74, "pos": Vector3(0.05, 3.35, 0.08)},
	]:
		var lmi := MeshInstance3D.new()
		lmi.name = str(leaf_spec["name"])
		var lsph := SphereMesh.new()
		lsph.radius = float(leaf_spec["r"])
		lsph.height = float(leaf_spec["r"]) * 2.0
		lsph.radial_segments = 20
		lsph.rings = 14
		lsph.material = leaf_mat
		lmi.mesh = lsph
		lmi.position = leaf_spec["pos"] as Vector3
		lmi.add_to_group(&"foliage")
		lmi.set_meta(&"is_foliage", true)
		lmi.set_meta(&"foliage_root_color", Color(0.18, 0.44, 0.24))
		lmi.set_meta(&"foliage_tip_color", Color(0.60, 0.86, 0.36))
		_nature_tree_root.add_child(lmi)

	underwater_volume = UnderwaterVolumeScript.new()
	underwater_volume.name = "UnderwaterVolume"
	underwater_volume.water_level = NATURE_WATER_LEVEL
	underwater_volume.max_depth_for_tint = 3.0
	underwater_volume.volume_center = NATURE_POND_CENTER
	underwater_volume.volume_radius = 6.8
	underwater_volume.bounds_predicate = Callable(self, "_is_point_in_nature_pond")
	underwater_volume.seabed_height_sampler = Callable(self, "_sample_nature_height")
	underwater_volume.shore_sdf_sampler = Callable(self, "_nature_shore_sdf")
	nature_lab_root.add_child(underwater_volume)
	underwater_volume.recenter_effects()
	underwater_volume.bind_environment(world_env, dir_light)

	pond_dock_root = Node3D.new()
	pond_dock_root.name = "PondLanternDock"
	var dock_ang: float = -0.82
	var dock_edge_r: float = _nature_pond_radius(dock_ang) + 0.15
	var dock_origin := Vector3(
		NATURE_POND_CENTER.x + cos(dock_ang) * dock_edge_r,
		0.28,
		NATURE_POND_CENTER.y + sin(dock_ang) * dock_edge_r
	)
	var pond_aim := Vector3(NATURE_POND_CENTER.x, 0.28, NATURE_POND_CENTER.y)
	nature_lab_root.add_child(pond_dock_root)
	pond_dock_root.look_at_from_position(dock_origin, pond_aim, Vector3.UP)

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.36, 0.22, 0.14)
	wood_mat.roughness = 0.88
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.24, 0.16, 0.11)
	beam_mat.roughness = 0.92

	for p_i in range(7):
		var pz: float = -1.45 + float(p_i) * 0.40
		var plank_mi := MeshInstance3D.new()
		plank_mi.name = "DockPlank_%d" % p_i
		var plank_mesh := BoxMesh.new()
		plank_mesh.size = Vector3(1.18, 0.06, 0.34)
		plank_mesh.material = wood_mat
		plank_mi.mesh = plank_mesh
		plank_mi.layers = 1
		plank_mi.position = Vector3(0.0, 0.0, pz)
		pond_dock_root.add_child(plank_mi)

	for s_i in [-1.0, 1.0]:
		var rail_mi := MeshInstance3D.new()
		rail_mi.name = "DockStringer_%d" % int(s_i + 2.0)
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.10, 0.09, 2.75)
		rail_mesh.material = beam_mat
		rail_mi.mesh = rail_mesh
		rail_mi.layers = 1
		rail_mi.position = Vector3(0.46 * s_i, -0.06, -0.25)
		pond_dock_root.add_child(rail_mi)

	for post_off in [Vector2(-0.46, -1.42), Vector2(0.46, -1.42), Vector2(-0.46, -0.25), Vector2(0.46, -0.25)]:
		var piling_mi := MeshInstance3D.new()
		piling_mi.name = "DockPiling"
		var piling_cyl := CylinderMesh.new()
		piling_cyl.top_radius = 0.075
		piling_cyl.bottom_radius = 0.085
		piling_cyl.height = 2.65
		piling_cyl.material = beam_mat
		piling_mi.mesh = piling_cyl
		piling_mi.layers = 1
		piling_mi.position = Vector3(post_off.x, -1.10, post_off.y)
		pond_dock_root.add_child(piling_mi)

	light_fixtures_root = Node3D.new()
	light_fixtures_root.name = "DemoLightFixturesRoot"
	nature_lab_root.add_child(light_fixtures_root)
	_light_fixtures.clear()

	var dock_lantern_wpos: Vector3 = pond_dock_root.to_global(Vector3(0.32, 0.03, -1.28))
	var fixture_specs: Array[Dictionary] = [
		{"name": "WarmLanternFixture", "preset": "WARM_YELLOW", "pos": dock_lantern_wpos, "phase": 0.4},
		{"name": "RedBeaconFixture", "preset": "NEON_RED", "x": -0.65, "z": -7.55, "phase": 1.05},
		{"name": "BlueHologramFixture", "preset": "KIVOTOS_BLUE", "x": 10.05, "z": 1.95, "phase": 0.85},
	]
	for fspec in fixture_specs:
		var fix := StylizedLightFixtureScript.new()
		fix.name = str(fspec["name"])
		fix.preset_id = str(fspec["preset"])
		fix.phase_offset = float(fspec["phase"])
		if fspec.has("pos"):
			fix.position = fspec["pos"] as Vector3
		else:
			var fx: float = float(fspec["x"])
			var fz: float = float(fspec["z"])
			fix.position = Vector3(fx, _sample_nature_height(fx, fz), fz)
		light_fixtures_root.add_child(fix)
		_light_fixtures.append(fix)

func _build_meadow_terrain_mesh() -> ArrayMesh:
	var size_xz: float = 44.0
	var segs: int = 44
	var half: float = size_xz * 0.5
	var step: float = size_xz / float(segs)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(segs):
		for iz in range(segs):
			var x0: float = -half + float(ix) * step
			var x1: float = x0 + step
			var z0: float = -half + float(iz) * step
			var z1: float = z0 + step

			var p00 := Vector3(x0, _sample_meadow_height(x0, z0), z0)
			var p10 := Vector3(x1, _sample_meadow_height(x1, z0), z0)
			var p11 := Vector3(x1, _sample_meadow_height(x1, z1), z1)
			var p01 := Vector3(x0, _sample_meadow_height(x0, z1), z1)

			st.set_uv(Vector2(float(ix) / float(segs), float(iz) / float(segs)))
			st.add_vertex(p00)
			st.set_uv(Vector2(float(ix + 1) / float(segs), float(iz) / float(segs)))
			st.add_vertex(p10)
			st.set_uv(Vector2(float(ix + 1) / float(segs), float(iz + 1) / float(segs)))
			st.add_vertex(p11)

			st.set_uv(Vector2(float(ix) / float(segs), float(iz) / float(segs)))
			st.add_vertex(p00)
			st.set_uv(Vector2(float(ix + 1) / float(segs), float(iz + 1) / float(segs)))
			st.add_vertex(p11)
			st.set_uv(Vector2(float(ix) / float(segs), float(iz + 1) / float(segs)))
			st.add_vertex(p01)

	st.generate_normals()
	return st.commit()

func _build_architecture() -> void:
	architecture_root = Node3D.new()
	architecture_root.name = "ArchitectureRoot"
	add_child(architecture_root)

	# Meadow hill mesh matching StylizedGrassField root_color
	var ground_mi := MeshInstance3D.new()
	ground_mi.name = "MeadowHillFloor"
	var terrain_mesh := _build_meadow_terrain_mesh()
	var mat_meadow := StandardMaterial3D.new()
	mat_meadow.albedo_color = Color(0.35, 0.60, 0.32)
	terrain_mesh.surface_set_material(0, mat_meadow)
	ground_mi.mesh = terrain_mesh
	architecture_root.add_child(ground_mi)

	var mat_stone := StandardMaterial3D.new()
	mat_stone.albedo_color = Color(0.84, 0.80, 0.72)
	var walkway := CSGBox3D.new()
	walkway.name = "StoneWalkway"
	walkway.size = Vector3(2.1, 0.04, 7.6)
	walkway.position = Vector3(-0.35, 0.015, 2.2)
	walkway.material = mat_stone
	architecture_root.add_child(walkway)

	var mat_cream := StandardMaterial3D.new()
	mat_cream.albedo_color = Color(0.95, 0.92, 0.86)
	var distant_tower := CSGBox3D.new()
	distant_tower.name = "DistantHorizonBlock"
	distant_tower.size = Vector3(16.0, 9.0, 6.0)
	distant_tower.position = Vector3(-14.0, 4.5, -58.0)
	distant_tower.material = mat_cream
	architecture_root.add_child(distant_tower)

	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "TranslucentGlassPane"
	var glass_box := BoxMesh.new()
	glass_box.size = Vector3(1.1, 1.9, 0.08)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.45, 0.80, 0.98, 0.38)
	glass_box.material = glass_mat
	glass_mi.mesh = glass_box
	glass_mi.position = Vector3(3.0, 0.95, -0.8)
	architecture_root.add_child(glass_mi)

	var neon_mi := MeshInstance3D.new()
	neon_mi.name = "EmissiveSignBar"
	var neon_box := BoxMesh.new()
	neon_box.size = Vector3(1.6, 0.14, 0.12)
	var neon_mat := StandardMaterial3D.new()
	neon_mat.albedo_color = Color(0.32, 0.92, 1.0)
	neon_mat.emission_enabled = true
	neon_mat.emission = Color(0.32, 0.92, 1.0)
	neon_mat.emission_energy_multiplier = 2.4
	neon_box.material = neon_mat
	neon_mi.mesh = neon_box
	neon_mi.position = Vector3(3.0, 2.0, -0.8)
	architecture_root.add_child(neon_mi)

	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.46, 0.30, 0.19)
	var trunk_mi := MeshInstance3D.new()
	trunk_mi.name = "StylizedTreeTrunk"
	var trunk_cyl := CylinderMesh.new()
	trunk_cyl.top_radius = 0.24
	trunk_cyl.bottom_radius = 0.38
	trunk_cyl.height = 2.4
	trunk_cyl.material = bark_mat
	trunk_mi.mesh = trunk_cyl
	trunk_mi.position = Vector3(-3.3, 1.2, 0.2)
	architecture_root.add_child(trunk_mi)

func _build_foliage() -> void:
	foliage_root = Node3D.new()
	foliage_root.name = "FoliageRoot"
	add_child(foliage_root)

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.28, 0.64, 0.32)

	var canopy_specs: Array[Dictionary] = [
		{"name": "TreeLeaf_Center", "r": 1.05, "pos": Vector3(-3.3, 2.65, 0.2)},
		{"name": "TreeLeaf_Left", "r": 0.78, "pos": Vector3(-3.95, 2.38, 0.45)},
		{"name": "TreeLeaf_Right", "r": 0.76, "pos": Vector3(-2.65, 2.42, 0.05)},
		{"name": "TreeLeaf_Crown", "r": 0.70, "pos": Vector3(-3.25, 3.30, 0.25)},
	]
	for spec in canopy_specs:
		var mi := MeshInstance3D.new()
		mi.name = str(spec["name"])
		var sph := SphereMesh.new()
		sph.radius = float(spec["r"])
		sph.height = float(spec["r"]) * 2.0
		sph.radial_segments = 24
		sph.rings = 16
		sph.material = leaf_mat
		mi.mesh = sph
		mi.position = spec["pos"] as Vector3
		mi.add_to_group(&"foliage")
		mi.set_meta(&"is_foliage", true)
		mi.set_meta(&"foliage_root_color", Color(0.16, 0.42, 0.24))
		mi.set_meta(&"foliage_tip_color", Color(0.62, 0.88, 0.36))
		foliage_root.add_child(mi)

	var ficus := FurnitureMeshFactoryScript.build_furniture_node("potted_ficus", Vector2i(1, 1), false)
	ficus.position = Vector3(-2.3, 0.0, -1.6)
	foliage_root.add_child(ficus)

	grass_field = StylizedGrassFieldScript.new()
	grass_field.name = "StylizedGrassField"
	grass_field.layers = 2
	grass_field.field_size = Vector2(28.0, 28.0)
	grass_field.density_low = 300
	grass_field.density_medium = 1500
	grass_field.density_high = 4000
	grass_field.tuft_height = 0.58
	grass_field.root_color = Color(0.34, 0.58, 0.31, 1.0)
	grass_field.tip_color = Color(0.58, 0.80, 0.38, 1.0)
	grass_field.macro_tint_color = Color(0.70, 0.84, 0.34, 1.0)
	grass_field.macro_variation_strength = 0.40
	grass_field.auto_sync_settings = false
	grass_field.exclusion_rects = [
		Rect2(-1.95, -5.05, 3.85, 3.65),
		Rect2(-1.30, -1.45, 1.90, 7.20),
	]
	grass_field.height_sampler = Callable(self, "_sample_meadow_height")
	add_child(grass_field)

func _build_character() -> void:
	character_root = Node3D.new()
	character_root.name = "CharacterRoot"
	character_root.position = Vector3(-0.35, 0.0, 1.65)
	character_root.rotation_degrees = Vector3(0.0, 24.0, 0.0)
	add_child(character_root)

	var hoshino := ModelAssetLoaderScript.instantiate_student_model("hoshino", "default", "HoshinoPreview")
	if hoshino != null:
		hoshino.scale = Vector3.ONE * 1.25
		character_root.add_child(hoshino)
		_hoshino_anim_player = _find_anim_player(hoshino)
	else:
		var fallback := MeshInstance3D.new()
		fallback.name = "HoshinoFallback"
		var cap := CapsuleMesh.new()
		cap.radius = 0.25
		cap.height = 1.1
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.96, 0.72, 0.82)
		cap.material = cmat
		fallback.mesh = cap
		fallback.position = Vector3(0.0, 0.55, 0.0)
		character_root.add_child(fallback)

func _build_asset_stages() -> void:
	diorama_root = Node3D.new()
	diorama_root.name = "DioramaRoot"
	add_child(diorama_root)

	single_model_root = Node3D.new()
	single_model_root.name = "SingleModelRoot"
	single_model_root.position = Vector3(0.5, 0.0, -2.0)
	add_child(single_model_root)

	if OS.has_feature("editor") and not skip_external_assets:
		_scanned_assets = PreviewAssetScannerScript.scan_dev_assets()
		_build_hotsprings_diorama()
		if not _scanned_assets.is_empty():
			# Prefer woodenbathtub as the initial Single GLB showcase item if available.
			for i in range(_scanned_assets.size()):
				if "woodenbathtub.glb" in str(_scanned_assets[i].get("name", "")).to_lower():
					_selected_asset_idx = i
					break
	else:
		_build_fallback_archway_diorama()

func _place_diorama_glb(rel_path: String, pos: Vector3, rot_y_deg: float, z_up_fix: bool, target_y: float = 0.0, scale_mult: float = 1.0) -> bool:
	var full_path := PreviewAssetScannerScript.DEFAULT_DEV_ASSETS_DIR.path_join(rel_path)
	var inst := PreviewAssetScannerScript.load_glb_instance(full_path, true)
	if inst == null:
		return false
	diorama_root.add_child(inst)
	inst.position = pos
	inst.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	inst.scale = Vector3.ONE * scale_mult
	PreviewAssetScannerScript.align_node_to_ground(inst, z_up_fix, true, target_y / maxf(0.01, scale_mult))
	return true

func _build_hotsprings_diorama() -> void:
	var placed_any: bool = false
	var base_cx: float = 0.0
	var base_cz: float = -3.2

	# 3x3 Hotsprings patio floor tiles (1.2m x 1.2m each, slab top aligned at y = 0.0 -> bottom at -0.28)
	for ix in range(-1, 2):
		for iz in range(-1, 2):
			var tx: float = base_cx + float(ix) * 1.2
			var tz: float = base_cz + float(iz) * 1.2
			if _place_diorama_glb("_MX/Cafe/Hotsprings/tile/Prefab/my_hotsprings_01_tile_2x2.glb", Vector3(tx, 0.0, tz), 0.0, true, -0.28):
				placed_any = true

	if not placed_any:
		_build_fallback_archway_diorama()
		return

	# Back wall (3 segments along X)
	for ix in range(-1, 2):
		var wx: float = base_cx + float(ix) * 1.2
		_place_diorama_glb("_MX/Cafe/Hotsprings/wall/Prefab/my_hotsprings_01_wall_left.glb", Vector3(wx, 0.0, base_cz - 1.68), 0.0, true, -0.28)

	# Right corner wall (3 segments along Z)
	for iz in range(-1, 2):
		var wz: float = base_cz + float(iz) * 1.2
		_place_diorama_glb("_MX/Cafe/Hotsprings/wall/Prefab/my_hotsprings_01_wall_right.glb", Vector3(base_cx + 1.68, 0.0, wz), 0.0, true, -0.28)

	# Window mounted cleanly on the inner back wall face above bathtub
	_place_diorama_glb("_MX/Cafe/Hotsprings/window/Prefab/my_hotsprings_01_window.glb", Vector3(base_cx - 0.15, 0.0, base_cz - 1.32), 90.0, true, 1.55)

	# Textured Wooden Bathtub (FBX is already Y-up) + Props on floor top y = 0.0
	_place_diorama_glb("_MX/Cafe/Hotsprings/woodenbathtub/FBX/my_hotsprings_woodenbathtub.glb", Vector3(base_cx - 0.62, 0.0, base_cz - 0.45), 14.0, false, 0.0)
	_place_diorama_glb("_MX/Cafe/Hotsprings/table_03/Prefab/my_hotsprings_01_table_03.glb", Vector3(base_cx + 0.92, 0.0, base_cz + 0.42), -18.0, true, 0.0)
	_place_diorama_glb("_MX/Cafe/Hotsprings/gachamachine/Prefab/my_hotsprings_01_gachamachine.glb", Vector3(base_cx + 0.88, 0.0, base_cz - 0.85), -90.0, true, 0.0)
	_place_diorama_glb("_MX/Cafe/Hotsprings/light_01/Prefab/my_hotsprings_01_light_01.glb", Vector3(base_cx - 1.38, 0.0, base_cz + 0.78), 0.0, true, 0.0)

func _build_fallback_archway_diorama() -> void:
	var mat_cream := StandardMaterial3D.new()
	mat_cream.albedo_color = Color(0.95, 0.92, 0.86)
	var mat_kivotos_blue := StandardMaterial3D.new()
	mat_kivotos_blue.albedo_color = Color(0.18, 0.56, 0.88)

	for spec in [
		{"name": "FallbackArch_L", "size": Vector3(0.85, 3.4, 0.85), "pos": Vector3(-1.8, 1.7, -3.4), "mat": mat_cream},
		{"name": "FallbackArch_R", "size": Vector3(0.85, 3.4, 0.85), "pos": Vector3(1.8, 1.7, -3.4), "mat": mat_cream},
		{"name": "FallbackArch_Top", "size": Vector3(4.8, 0.7, 1.0), "pos": Vector3(0.0, 3.65, -3.4), "mat": mat_kivotos_blue},
	]:
		var b := CSGBox3D.new()
		b.name = str(spec["name"])
		b.size = spec["size"] as Vector3
		b.position = spec["pos"] as Vector3
		b.material = spec["mat"] as Material
		diorama_root.add_child(b)

func _clear_single_model() -> void:
	if _single_model_node != null and is_instance_valid(_single_model_node):
		if _single_model_node.get_parent() != null:
			_single_model_node.get_parent().remove_child(_single_model_node)
		_single_model_node.free()
	_single_model_node = null

func _load_selected_single_model() -> void:
	_clear_single_model()
	if _scanned_assets.is_empty():
		if _model_info_label != null:
			_model_info_label.text = "Không có file .glb khả dụng (cần Editor)."
		return
	_selected_asset_idx = posmod(_selected_asset_idx, _scanned_assets.size())
	var entry := _scanned_assets[_selected_asset_idx]
	var disk_path := str(entry.get("path", ""))
	var rel_path := str(entry.get("rel_path", ""))
	var inst := PreviewAssetScannerScript.load_glb_instance(disk_path, true)
	if inst == null:
		if _model_info_label != null:
			_model_info_label.text = "[%d/%d] Lỗi nạp: %s" % [_selected_asset_idx + 1, _scanned_assets.size(), str(entry.get("name", ""))]
		return

	single_model_root.add_child(inst)
	_single_model_node = inst
	_single_z_up = PreviewAssetScannerScript.is_likely_z_up_hotsprings(rel_path, inst)
	if _z_up_btn != null:
		_z_up_btn.button_pressed = _single_z_up
	_apply_single_transform_and_shader()
	if _model_info_label != null:
		_model_info_label.text = "[%d/%d] %s" % [_selected_asset_idx + 1, _scanned_assets.size(), str(entry.get("name", ""))]

func _apply_single_transform_and_shader() -> void:
	if _single_model_node == null or not is_instance_valid(_single_model_node):
		return
	_single_model_node.scale = Vector3.ONE * _single_scale
	PreviewAssetScannerScript.align_node_to_ground(_single_model_node, _single_z_up, true, 0.0)
	CelShadingApplierScript.apply_to_environment_subtree(single_model_root, cel_enabled, current_preset)
	apply_tuning_to_scene()

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func play_chibi_animation(anim_name: String, pause_at_sec: float = -1.0) -> bool:
	_active_chibi_anim = anim_name
	if _hoshino_anim_player == null or not is_instance_valid(_hoshino_anim_player):
		return false
	var resolved: String = ""
	if _hoshino_anim_player.has_animation(anim_name):
		resolved = anim_name
	else:
		for anim_id in _hoshino_anim_player.get_animation_list():
			if str(anim_id).ends_with(anim_name):
				resolved = str(anim_id)
				break
	if resolved.is_empty():
		return false
	var anim_res: Animation = _hoshino_anim_player.get_animation(resolved)
	if anim_res != null:
		anim_res.loop_mode = Animation.LOOP_LINEAR
	_hoshino_anim_player.play(resolved)
	if pause_at_sec >= 0.0:
		_hoshino_anim_player.seek(pause_at_sec, true)
		_hoshino_anim_player.speed_scale = 0.0
		_chibi_anim_paused = true
	else:
		_hoshino_anim_player.speed_scale = 0.0 if _chibi_anim_paused else 1.0
	if _play_pause_btn != null:
		_play_pause_btn.text = "▶ Tiếp" if _chibi_anim_paused else "⏸ Dừng"
	return true

var _cam_mode_group: String = ""

func _configure_grass_for_mode(mode_name: String) -> void:
	if grass_field == null or not is_instance_valid(grass_field):
		return
	var want_nature: bool = (mode_name == _VIEW_NATURE)
	grass_field.visible = not want_nature
	var mode_tag: String = _VIEW_NATURE if want_nature else _VIEW_DIORAMA
	if _grass_configured_mode == mode_tag:
		return
	_grass_configured_mode = mode_tag

	if want_nature:
		grass_field.visible = false
		return

	grass_field.field_size = Vector2(28.0, 28.0)
	grass_field.density_low = 300
	grass_field.density_medium = 1500
	grass_field.density_high = 4000
	grass_field.tuft_height = 0.58
	grass_field.yaw_spread_rad = 2.0
	grass_field.tilt_spread_rad = 0.0
	grass_field.root_color = Color(0.34, 0.58, 0.31, 1.0)
	grass_field.tip_color = Color(0.58, 0.80, 0.38, 1.0)
	grass_field.macro_tint_color = Color(0.70, 0.84, 0.34, 1.0)
	grass_field.macro_variation_strength = 0.40
	grass_field.exclusion_rects = [
		Rect2(-1.95, -5.05, 3.85, 3.65),
		Rect2(-1.30, -1.45, 1.90, 7.20),
	]
	grass_field.exclusion_predicate = Callable()
	grass_field.edge_mask_sampler = Callable()
	grass_field.height_sampler = Callable(self, "_sample_meadow_height")
	grass_field.rebuild_field()
	grass_field.apply_quality_tier(current_preset, cel_enabled)

func _get_cloud_shadow_strength(preset: String, tod: String) -> float:
	if not cel_enabled or preset == "LOW":
		return 0.0
	match tod:
		"DAWN":
			return 0.26
		"MORNING":
			return 0.44
		"AFTERNOON":
			return 0.50
		"EVENING":
			return 0.30
		"NIGHT":
			return 0.12
		_:
			return 0.40

func _sync_ground_preset_colors() -> void:
	if _ground_mat == null:
		return
	if current_foliage_preset == "RICE_FIELD":
		_ground_mat.set_shader_parameter(&"ground_dark_color", Color(0.32, 0.47, 0.18, 1.0))
		_ground_mat.set_shader_parameter(&"ground_light_color", Color(0.76, 0.65, 0.22, 1.0))
		_ground_mat.set_shader_parameter(&"macro_tint_color", Color(0.90, 0.78, 0.30, 1.0))
		_ground_mat.set_shader_parameter(&"wind_band_color", Color(0.56, 0.44, 0.15, 1.0))
		_ground_mat.set_shader_parameter(&"hill_normal_strength", 0.64)
	else:
		_ground_mat.set_shader_parameter(&"ground_dark_color", Color(0.22, 0.50, 0.28, 1.0))
		_ground_mat.set_shader_parameter(&"ground_light_color", Color(0.50, 0.74, 0.28, 1.0))
		_ground_mat.set_shader_parameter(&"macro_tint_color", Color(0.66, 0.82, 0.32, 1.0))
		_ground_mat.set_shader_parameter(&"wind_band_color", Color(0.15, 0.42, 0.24, 1.0))
		_ground_mat.set_shader_parameter(&"hill_normal_strength", 0.68)

	var wind_mult: float = 0.0 if current_preset == "LOW" else (0.72 if current_preset == "MEDIUM" else 1.0)
	var base_w_band: float = 0.32 if current_foliage_preset == "RICE_FIELD" else 0.24
	_ground_mat.set_shader_parameter(&"wind_band_strength", base_w_band * wind_mult)

func set_foliage_preset(new_preset: String) -> void:
	var cfg := ChunkedFoliageFieldScript.get_preset_config(new_preset)
	current_foliage_preset = str(cfg["id"])
	if typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
		chunked_foliage.set_preset(current_foliage_preset)
	_sync_ground_preset_colors()
	if _preset_meadow_btn != null and is_instance_valid(_preset_meadow_btn):
		_preset_meadow_btn.button_pressed = (current_foliage_preset == "MEADOW_GRASS")
	if _preset_rice_btn != null and is_instance_valid(_preset_rice_btn):
		_preset_rice_btn.button_pressed = (current_foliage_preset == "RICE_FIELD")
	apply_tuning_to_scene()
	_update_header_readout()

func set_overhead_view(enabled: bool) -> void:
	is_overhead_view = enabled
	if is_overhead_view:
		is_underwater_view = false
	if _overhead_btn != null and is_instance_valid(_overhead_btn):
		_overhead_btn.button_pressed = is_overhead_view
	if _underwater_btn != null and is_instance_valid(_underwater_btn):
		_underwater_btn.button_pressed = is_underwater_view
	if preview_camera == null or not is_instance_valid(preview_camera):
		return
	if is_overhead_view:
		preview_camera.look_at_from_position(Vector3(-4.5, 13.5, 10.5), Vector3(1.5, 0.2, -2.5), Vector3.UP)
	elif is_underwater_view and view_mode == _VIEW_NATURE:
		var uw_pos := Vector3(NATURE_POND_CENTER.x - 1.8, NATURE_WATER_LEVEL - 1.45, NATURE_POND_CENTER.y + 1.9)
		var uw_look := Vector3(NATURE_POND_CENTER.x + 1.5, NATURE_WATER_LEVEL - 1.15, NATURE_POND_CENTER.y - 1.6)
		preview_camera.look_at_from_position(uw_pos, uw_look, Vector3.UP)
	elif view_mode == _VIEW_NATURE:
		preview_camera.look_at_from_position(Vector3(-5.8, 3.15, 5.1), Vector3(2.2, 0.05, -1.6), Vector3.UP)
	else:
		preview_camera.look_at_from_position(Vector3(3.8, 2.75, 7.8), Vector3(-0.3, 1.05, -2.2), Vector3.UP)
	_cam_yaw = preview_camera.rotation.y
	_cam_pitch = preview_camera.rotation.x
	if view_mode == _VIEW_NATURE and typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
		chunked_foliage.update_camera_position(preview_camera.global_position, true)
	if view_mode == _VIEW_NATURE and typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.update_camera(preview_camera, 0.0)
	_sync_planar_reflection()
	_update_header_readout()

func toggle_overhead_view() -> void:
	set_overhead_view(not is_overhead_view)

func set_underwater_view(enabled: bool) -> void:
	if view_mode != _VIEW_NATURE:
		is_underwater_view = false
		if _underwater_btn != null and is_instance_valid(_underwater_btn):
			_underwater_btn.button_pressed = false
		return
	is_underwater_view = enabled
	if is_underwater_view:
		is_overhead_view = false
	if _overhead_btn != null and is_instance_valid(_overhead_btn):
		_overhead_btn.button_pressed = is_overhead_view
	if _underwater_btn != null and is_instance_valid(_underwater_btn):
		_underwater_btn.button_pressed = is_underwater_view
	if preview_camera == null or not is_instance_valid(preview_camera):
		return
	if is_underwater_view:
		var uw_pos := Vector3(NATURE_POND_CENTER.x - 1.8, NATURE_WATER_LEVEL - 1.45, NATURE_POND_CENTER.y + 1.9)
		var uw_look := Vector3(NATURE_POND_CENTER.x + 1.5, NATURE_WATER_LEVEL - 1.15, NATURE_POND_CENTER.y - 1.6)
		preview_camera.look_at_from_position(uw_pos, uw_look, Vector3.UP)
	elif is_overhead_view:
		preview_camera.look_at_from_position(Vector3(-4.5, 13.5, 10.5), Vector3(1.5, 0.2, -2.5), Vector3.UP)
	else:
		preview_camera.look_at_from_position(Vector3(-5.8, 3.15, 5.1), Vector3(2.2, 0.05, -1.6), Vector3.UP)
	_cam_yaw = preview_camera.rotation.y
	_cam_pitch = preview_camera.rotation.x
	if typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
		chunked_foliage.update_camera_position(preview_camera.global_position, true)
	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.update_camera(preview_camera, 0.0)
	_sync_planar_reflection()
	_update_header_readout()

func toggle_underwater_view() -> void:
	set_underwater_view(not is_underwater_view)

func set_demo_lights_enabled(enabled: bool) -> void:
	demo_lights_enabled = enabled
	for fix in _light_fixtures:
		if typeof(fix) == TYPE_OBJECT and is_instance_valid(fix):
			fix.apply_continuous_state(current_preset, _active_night_factor, demo_lights_enabled)
	if _lights_btn != null and is_instance_valid(_lights_btn):
		_lights_btn.button_pressed = demo_lights_enabled
		_lights_btn.text = "Đèn: BẬT (L)" if demo_lights_enabled else "Đèn: TẮT (L)"
	_update_header_readout()

func toggle_demo_lights() -> void:
	set_demo_lights_enabled(not demo_lights_enabled)

func set_view_mode(mode_name: String) -> void:
	var upper := mode_name.strip_edges().to_upper()
	if upper == _VIEW_NATURE:
		view_mode = _VIEW_NATURE
	elif upper == _VIEW_SINGLE:
		view_mode = _VIEW_SINGLE
	else:
		view_mode = _VIEW_DIORAMA

	var is_nature: bool = (view_mode == _VIEW_NATURE)
	if not is_nature:
		is_underwater_view = false
	if _underwater_btn != null and is_instance_valid(_underwater_btn):
		_underwater_btn.button_pressed = is_underwater_view
	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.set_active(is_nature)
	if nature_lab_root != null:
		nature_lab_root.visible = is_nature
	if architecture_root != null:
		architecture_root.visible = not is_nature
	if foliage_root != null:
		foliage_root.visible = not is_nature
	if diorama_root != null:
		diorama_root.visible = (view_mode == _VIEW_DIORAMA)
	if single_model_root != null:
		single_model_root.visible = (view_mode == _VIEW_SINGLE)
	if _single_controls_box != null:
		_single_controls_box.visible = (view_mode == _VIEW_SINGLE)
	if _mode_nature_btn != null:
		_mode_nature_btn.button_pressed = is_nature
	if _mode_diorama_btn != null:
		_mode_diorama_btn.button_pressed = (view_mode == _VIEW_DIORAMA)
	if _mode_single_btn != null:
		_mode_single_btn.button_pressed = (view_mode == _VIEW_SINGLE)

	if character_root != null:
		if is_nature:
			character_root.position = Vector3(-2.35, _sample_nature_height(-2.35, 0.55), 0.55)
			character_root.rotation_degrees = Vector3(0.0, -32.0, 0.0)
		else:
			character_root.position = Vector3(-0.35, 0.0, 1.65)
			character_root.rotation_degrees = Vector3(0.0, 24.0, 0.0)

	var next_group: String = "NATURE" if is_nature else "SHOWCASE"
	if preview_camera != null and is_instance_valid(preview_camera) and _cam_mode_group != next_group:
		_cam_mode_group = next_group
		set_overhead_view(false)

	_configure_grass_for_mode(view_mode)
	_sync_planar_reflection()
	if view_mode == _VIEW_SINGLE and (_single_model_node == null or not is_instance_valid(_single_model_node)):
		_load_selected_single_model()

func step_single_model(delta_idx: int) -> void:
	if _scanned_assets.is_empty():
		return
	_selected_asset_idx = posmod(_selected_asset_idx + delta_idx, _scanned_assets.size())
	_load_selected_single_model()

func toggle_hud_visible() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.visible = not _hud_layer.visible

func set_tuning_param(param_key: String, value: float) -> void:
	if not _tuning.has(param_key):
		return
	_tuning[param_key] = value
	if _slider_widgets.has(param_key):
		_suppress_slider_signals = true
		(_slider_widgets[param_key] as HSlider).value = value
		_suppress_slider_signals = false
	if _slider_val_labels.has(param_key):
		_update_slider_value_label(param_key, value)
	apply_tuning_to_scene()

func _sync_preset_tuning_defaults(preset: String, tod: String = "MORNING") -> void:
	var st: Dictionary = _sample_tod_state(float(_TOD_TO_NORMALIZED.get(tod, time_of_day_value)))
	var pal_sh: Color = st["shadow_color"] as Color
	var pal_wind: float = float(st["wind_base"]) * HubLightingControllerScript.get_tier_wind_scale(preset)

	match preset:
		"LOW":
			_tuning["rim_strength"] = 0.0
			_tuning["outline_width"] = 0.0
			_tuning["glow_bloom"] = 0.0
		"MEDIUM":
			_tuning["rim_strength"] = 0.12
			_tuning["outline_width"] = 0.0045
			_tuning["glow_bloom"] = 0.06
		_:
			_tuning["rim_strength"] = 0.28
			_tuning["outline_width"] = 0.0045
			_tuning["glow_bloom"] = 0.12

	_tuning["shadow_r"] = pal_sh.r
	_tuning["shadow_g"] = pal_sh.g
	_tuning["shadow_b"] = pal_sh.b
	_tuning["wind_strength"] = pal_wind
	_tuning["shadow_threshold"] = 0.45
	_tuning["shadow_smoothness"] = 0.08
	_tuning["face_shading_softness"] = 0.50
	_tuning["fog_depth_begin"] = 45.0
	_tuning["fog_depth_end"] = 195.0

	_suppress_slider_signals = true
	for key in _slider_widgets.keys():
		var sl := _slider_widgets[key] as HSlider
		var v: float = float(_tuning.get(key, 0.0))
		sl.value = v
		_update_slider_value_label(str(key), v)
	_suppress_slider_signals = false

func _sync_planar_reflection() -> void:
	if typeof(reflection_viewport) != TYPE_OBJECT or not is_instance_valid(reflection_viewport):
		return
	var underwater_now: bool = is_underwater_view or (
		typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume) and underwater_volume.is_camera_submerged()
	)
	var cam_above: bool = (
		typeof(preview_camera) == TYPE_OBJECT and is_instance_valid(preview_camera)
		and preview_camera.global_position.y > (NATURE_WATER_LEVEL + 0.05)
	)
	var enable_refl: bool = (view_mode == _VIEW_NATURE and current_preset == "HIGH" and cam_above and not underwater_now)
	reflection_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if enable_refl else SubViewport.UPDATE_DISABLED
	if _water_mat != null:
		_water_mat.render_priority = 11 if underwater_now else 0
		_water_mat.set_shader_parameter(&"use_planar_reflection", 1.0 if enable_refl else 0.0)
	if enable_refl and typeof(reflection_camera) == TYPE_OBJECT and is_instance_valid(reflection_camera):
		var p: Vector3 = preview_camera.global_position
		var fwd: Vector3 = -preview_camera.global_transform.basis.z
		var h_w: float = NATURE_WATER_LEVEL
		var pos_r := Vector3(p.x, 2.0 * h_w - p.y, p.z)
		var t: Vector3 = p + fwd
		var t_r := Vector3(t.x, 2.0 * h_w - t.y, t.z)
		reflection_camera.fov = preview_camera.fov
		reflection_camera.near = preview_camera.near
		reflection_camera.far = preview_camera.far
		var dir_r: Vector3 = (t_r - pos_r).normalized()
		if absf(dir_r.dot(Vector3.UP)) < 0.998:
			reflection_camera.look_at_from_position(pos_r, t_r, Vector3.UP)
		else:
			reflection_camera.look_at_from_position(pos_r, t_r, Vector3.FORWARD)

func _apply_nature_water_tier(preset: String, fog_b: float, fog_e: float) -> void:
	var nf: float = clampf(_active_night_factor, 0.0, 1.0)
	var day_caustic_dim: float = 1.0 - smoothstep(0.35, 0.85, nf) * 0.94
	var eff_shallow: Color = water_shallow_color_day.lerp(water_shallow_color_night, nf)
	var eff_deep: Color = water_deep_color_day.lerp(water_deep_color_night, nf)
	var mid_col: Color = eff_shallow.lerp(eff_deep, 0.50)
	if _water_low_mat != null:
		_water_low_mat.set_shader_parameter(&"shallow_color", eff_shallow)
		_water_low_mat.set_shader_parameter(&"deep_color", eff_deep)
	if water_mesh != null and is_instance_valid(water_mesh):
		if preset == "LOW":
			water_mesh.material_override = _water_low_mat
		else:
			water_mesh.material_override = _water_mat
			if _water_mat != null:
				var is_high: bool = (preset == "HIGH")
				var eff_refl: float = lerpf(water_reflection_strength, water_reflection_strength_night, nf) if is_high else lerpf(water_reflection_strength * 0.55, water_reflection_strength_night * 0.72, nf)
				var eff_refl_dist: float = lerpf(water_reflection_distortion, water_reflection_distortion_night, nf)
				_water_mat.set_shader_parameter(&"shallow_color", eff_shallow)
				_water_mat.set_shader_parameter(&"mid_color", mid_col)
				_water_mat.set_shader_parameter(&"deep_color", eff_deep)
				_water_mat.set_shader_parameter(&"shallow_alpha", lerpf(0.22, 0.30, nf))
				_water_mat.set_shader_parameter(&"deep_alpha", lerpf(0.86, 0.78, nf))
				_water_mat.set_shader_parameter(&"water_normal_tex", _ensure_water_normal_texture())
				_water_mat.set_shader_parameter(&"use_water_normal_tex", 1.0)
				_water_mat.set_shader_parameter(&"wave_height", 0.012 if is_high else 0.006)
				_water_mat.set_shader_parameter(&"wave_peak_strength", (0.08 if is_high else 0.04) * lerpf(1.0, 0.45, nf))
				_water_mat.set_shader_parameter(&"ripple_speed", water_ripple_speed)
				_water_mat.set_shader_parameter(&"ripple_normal_strength", water_ripple_strength if is_high else (water_ripple_strength * 0.5))
				_water_mat.set_shader_parameter(&"refract_strength", water_refract_strength if is_high else 0.0)
				_water_mat.set_shader_parameter(&"caustic_strength", (0.26 if is_high else 0.16) * day_caustic_dim)
				_water_mat.set_shader_parameter(&"surface_foam_strength", 0.0)
				_water_mat.set_shader_parameter(&"underwater_foam_opacity", 0.0)
				_water_mat.set_shader_parameter(&"specular_strength", 0.35 if is_high else 0.18)
				_water_mat.set_shader_parameter(&"fresnel_power", lerpf(water_fresnel_power, maxf(1.8, water_fresnel_power * 0.72), nf))
				_water_mat.set_shader_parameter(&"fresnel_strength", 0.22 if is_high else 0.12)
				_water_mat.set_shader_parameter(&"reflection_strength", eff_refl)
				_water_mat.set_shader_parameter(&"reflection_distortion", eff_refl_dist)
				_water_mat.set_shader_parameter(&"night_factor", nf)
				_water_mat.set_shader_parameter(&"water_shadow_opacity", lerpf(0.65, 0.45, nf))
				_water_mat.set_shader_parameter(&"fog_blend", 0.22 if is_high else 0.0)
				_water_mat.set_shader_parameter(&"fog_start", fog_b)
				_water_mat.set_shader_parameter(&"fog_end", fog_e)
	_sync_planar_reflection()

	var ground_fog: float = 0.22 if preset == "HIGH" else 0.0
	var ramp_flag: float = 1.0 if preset != "LOW" else 0.0
	if _ground_mat != null:
		_ground_mat.set_shader_parameter(&"use_ramp_texture", ramp_flag)
		_ground_mat.set_shader_parameter(&"fog_blend", ground_fog)
		_ground_mat.set_shader_parameter(&"fog_start", 34.0)
		_ground_mat.set_shader_parameter(&"fog_end", 160.0)
	if _sand_mat != null:
		_sand_mat.set_shader_parameter(&"use_ramp_texture", ramp_flag)
		_sand_mat.set_shader_parameter(&"fog_blend", 0.18 if preset == "HIGH" else 0.0)
		_sand_mat.set_shader_parameter(&"fog_start", fog_b)
		_sand_mat.set_shader_parameter(&"fog_end", fog_e)

func _enable_preview_global_palette(node: Node, is_character: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var mname := str(mi.name).to_lower()
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_surface_override_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					var palette_weight: float = 0.85
					if is_character:
						var src_mat: Material = mi.mesh.surface_get_material(s)
						var rname := str(src_mat.resource_name).to_lower() if src_mat != null else ""
						var is_face_part := ("_face" in rname or rname == "face" or "face" in mname or mname.begins_with("mouth_") or "eyemouth" in rname or "mouth_" in rname or "eyebrow" in rname)
						palette_weight = 0.40 if is_face_part else 0.85
					smat.set_shader_parameter(&"use_global_palette", palette_weight)
	for ch in node.get_children():
		_enable_preview_global_palette(ch, is_character)

func _get_underwater_caustics_strength(preset: String, _tod: String) -> float:
	if preset == "LOW":
		return 0.0
	var base: float = 0.90 if preset == "HIGH" else 0.62
	var day_caustic_dim: float = 1.0 - smoothstep(0.35, 0.85, _active_night_factor) * 0.94
	return base * day_caustic_dim

func get_sky_material() -> ShaderMaterial:
	return _sky_mat

func _tod_anchors() -> Array[Dictionary]:
	var ref_day: bool = (view_mode == _VIEW_NATURE and day_water_ref_lighting)
	var morning_light := Color(0.910, 1.0, 0.949) if ref_day else Color(1.0, 0.96, 0.88)
	var morning_shadow := Color(0.32, 0.56, 0.64, 1.0) if ref_day else Color(0.46, 0.50, 0.74, 1.0)
	var morning_amb := Color(0.38, 0.72, 0.74) if ref_day else Color(0.45, 0.62, 0.82)
	var night_anchor := {
		"t": 0.00,
		"label": "NIGHT",
		"night": 1.0,
		"light_color": moon_light_color,
		"light_energy": 0.34,
		"rot_x_deg": -18.0,
		"rot_y_deg": 132.0,
		"sky_top": Color(0.027, 0.063, 0.133),
		"sky_horizon": Color(0.075, 0.137, 0.251),
		"ground_horizon": Color(0.035, 0.065, 0.125),
		"ground_bottom": Color(0.020, 0.035, 0.075),
		"cloud_color": Color(0.14, 0.22, 0.40),
		"cloud_shadow": Color(0.05, 0.09, 0.19),
		"fog_color": Color(0.07, 0.12, 0.24),
		"shadow_color": Color(0.16, 0.22, 0.42, 1.0),
		"warm_color": Color(0.55, 0.68, 0.95, 1.0),
		"ambient_color": Color(0.14, 0.22, 0.40),
		"ambient_energy": 0.34,
		"ambient_sky_contrib": 0.32,
		"wind_base": 0.06,
		"cloud_shadow_str": 0.06,
	}
	var end_night := night_anchor.duplicate()
	end_night["t"] = 0.94
	var wrap_night := night_anchor.duplicate()
	wrap_night["t"] = 1.00
	return [
		night_anchor,
		{
			"t": 0.20,
			"label": "DAWN",
			"night": 0.28,
			"light_color": Color(1.0, 0.80, 0.68),
			"light_energy": 0.86,
			"rot_x_deg": -14.0,
			"rot_y_deg": 68.0,
			"sky_top": Color(0.24, 0.36, 0.68),
			"sky_horizon": Color(0.98, 0.74, 0.68),
			"ground_horizon": Color(0.58, 0.50, 0.56),
			"ground_bottom": Color(0.20, 0.18, 0.26),
			"cloud_color": Color(1.0, 0.88, 0.84),
			"cloud_shadow": Color(0.62, 0.52, 0.68),
			"fog_color": Color(0.88, 0.78, 0.84),
			"shadow_color": Color(0.38, 0.42, 0.68, 1.0),
			"warm_color": Color(1.0, 0.78, 0.64, 1.0),
			"ambient_color": Color(0.46, 0.48, 0.68),
			"ambient_energy": 0.42,
			"ambient_sky_contrib": 0.42,
			"wind_base": 0.08,
			"cloud_shadow_str": 0.26,
		},
		{
			"t": 0.36,
			"label": "MORNING",
			"night": 0.0,
			"light_color": morning_light,
			"light_energy": 1.15,
			"rot_x_deg": -38.0,
			"rot_y_deg": 28.0,
			"sky_top": Color(0.28, 0.62, 0.96),
			"sky_horizon": Color(0.76, 0.90, 1.0),
			"ground_horizon": Color(0.68, 0.76, 0.84),
			"ground_bottom": Color(0.18, 0.24, 0.30),
			"cloud_color": Color(0.98, 0.99, 1.0),
			"cloud_shadow": Color(0.66, 0.78, 0.90),
			"fog_color": Color(0.76, 0.88, 1.0),
			"shadow_color": morning_shadow,
			"warm_color": Color(1.0, 0.96, 0.88, 1.0),
			"ambient_color": morning_amb,
			"ambient_energy": 0.46,
			"ambient_sky_contrib": 0.45,
			"wind_base": 0.09,
			"cloud_shadow_str": 0.44,
		},
		{
			"t": 0.56,
			"label": "AFTERNOON",
			"night": 0.0,
			"light_color": morning_light,
			"light_energy": 1.30,
			"rot_x_deg": -55.0,
			"rot_y_deg": -15.0,
			"sky_top": Color(0.18, 0.54, 0.96),
			"sky_horizon": Color(0.68, 0.88, 1.0),
			"ground_horizon": Color(0.62, 0.72, 0.82),
			"ground_bottom": Color(0.18, 0.24, 0.30),
			"cloud_color": Color(1.0, 1.0, 0.98),
			"cloud_shadow": Color(0.62, 0.74, 0.88),
			"fog_color": Color(0.74, 0.90, 0.99),
			"shadow_color": morning_shadow,
			"warm_color": Color(1.0, 0.99, 0.94, 1.0),
			"ambient_color": morning_amb,
			"ambient_energy": 0.54,
			"ambient_sky_contrib": 0.45,
			"wind_base": 0.10,
			"cloud_shadow_str": 0.50,
		},
		{
			"t": 0.76,
			"label": "EVENING",
			"night": 0.32,
			"light_color": Color(1.0, 0.64, 0.36),
			"light_energy": 0.88,
			"rot_x_deg": -18.0,
			"rot_y_deg": -62.0,
			"sky_top": Color(0.32, 0.28, 0.58),
			"sky_horizon": Color(0.98, 0.58, 0.38),
			"ground_horizon": Color(0.55, 0.36, 0.34),
			"ground_bottom": Color(0.16, 0.12, 0.18),
			"cloud_color": Color(1.0, 0.78, 0.58),
			"cloud_shadow": Color(0.56, 0.38, 0.54),
			"fog_color": Color(0.95, 0.64, 0.46),
			"shadow_color": Color(0.44, 0.34, 0.58, 1.0),
			"warm_color": Color(1.0, 0.68, 0.42, 1.0),
			"ambient_color": Color(0.46, 0.38, 0.56),
			"ambient_energy": 0.40,
			"ambient_sky_contrib": 0.40,
			"wind_base": 0.11,
			"cloud_shadow_str": 0.30,
		},
		end_night,
		wrap_night,
	]

func _sample_tod_state(t_norm: float) -> Dictionary:
	var t: float = fposmod(clampf(t_norm, 0.0, 1.0), 1.0)
	if is_equal_approx(t_norm, 1.0):
		t = 1.0
	var anchors := _tod_anchors()
	var a: Dictionary = anchors[0]
	var b: Dictionary = anchors[anchors.size() - 1]
	for i in range(anchors.size() - 1):
		var ta: float = float(anchors[i]["t"])
		var tb: float = float(anchors[i + 1]["t"])
		if t >= ta and t <= tb:
			a = anchors[i]
			b = anchors[i + 1]
			break
	var span: float = maxf(0.0001, float(b["t"]) - float(a["t"]))
	var w: float = clampf((t - float(a["t"])) / span, 0.0, 1.0)
	var label_str: String = "NIGHT"
	if t >= 0.10 and t < 0.28:
		label_str = "DAWN"
	elif t >= 0.28 and t < 0.46:
		label_str = "MORNING"
	elif t >= 0.46 and t < 0.66:
		label_str = "AFTERNOON"
	elif t >= 0.66 and t < 0.88:
		label_str = "EVENING"

	var rot_y_rad: float = lerp_angle(deg_to_rad(float(a["rot_y_deg"])), deg_to_rad(float(b["rot_y_deg"])), w)
	return {
		"label": label_str,
		"night": lerpf(float(a["night"]), float(b["night"]), w),
		"light_color": (a["light_color"] as Color).lerp(b["light_color"] as Color, w),
		"light_energy": lerpf(float(a["light_energy"]), float(b["light_energy"]), w),
		"rot_x_deg": lerpf(float(a["rot_x_deg"]), float(b["rot_x_deg"]), w),
		"rot_y_deg": rad_to_deg(rot_y_rad),
		"sky_top": (a["sky_top"] as Color).lerp(b["sky_top"] as Color, w),
		"sky_horizon": (a["sky_horizon"] as Color).lerp(b["sky_horizon"] as Color, w),
		"ground_horizon": (a["ground_horizon"] as Color).lerp(b["ground_horizon"] as Color, w),
		"ground_bottom": (a["ground_bottom"] as Color).lerp(b["ground_bottom"] as Color, w),
		"cloud_color": (a["cloud_color"] as Color).lerp(b["cloud_color"] as Color, w),
		"cloud_shadow": (a["cloud_shadow"] as Color).lerp(b["cloud_shadow"] as Color, w),
		"fog_color": (a["fog_color"] as Color).lerp(b["fog_color"] as Color, w),
		"shadow_color": (a["shadow_color"] as Color).lerp(b["shadow_color"] as Color, w),
		"warm_color": (a["warm_color"] as Color).lerp(b["warm_color"] as Color, w),
		"ambient_color": (a["ambient_color"] as Color).lerp(b["ambient_color"] as Color, w),
		"ambient_energy": lerpf(float(a["ambient_energy"]), float(b["ambient_energy"]), w),
		"ambient_sky_contrib": lerpf(float(a["ambient_sky_contrib"]), float(b["ambient_sky_contrib"]), w),
		"wind_base": lerpf(float(a["wind_base"]), float(b["wind_base"]), w),
		"cloud_shadow_str": lerpf(float(a["cloud_shadow_str"]), float(b["cloud_shadow_str"]), w),
	}

func _apply_tod_visuals(t_norm: float, wind_time_offset: float = -1.0, label_override: String = "") -> void:
	time_of_day_value = clampf(t_norm, 0.0, 1.0)
	var st: Dictionary = _sample_tod_state(time_of_day_value)
	current_tod = label_override if not label_override.is_empty() else str(st["label"])
	_active_night_factor = float(st["night"])
	_active_fog_color = st["fog_color"] as Color
	_active_warm_color = st["warm_color"] as Color
	_active_cloud_strength = float(st["cloud_shadow_str"]) if (cel_enabled and current_preset != "LOW") else 0.0

	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.suspend_underwater_fog()

	if dir_light != null and is_instance_valid(dir_light):
		dir_light.light_color = st["light_color"] as Color
		dir_light.light_energy = float(st["light_energy"])
		dir_light.rotation = Vector3(deg_to_rad(float(st["rot_x_deg"])), deg_to_rad(float(st["rot_y_deg"])), 0.0)

	if world_env != null and is_instance_valid(world_env):
		if world_env.environment != null:
			var env: Environment = world_env.environment
			env.ambient_light_color = st["ambient_color"] as Color
			env.ambient_light_energy = float(st["ambient_energy"])
			env.ambient_light_sky_contribution = float(st["ambient_sky_contrib"])
			env.fog_light_color = _active_fog_color
			env.adjustment_enabled = (view_mode == _VIEW_NATURE and current_preset != "LOW")
			env.adjustment_saturation = 1.12
		if view_mode == _VIEW_NATURE and world_env.camera_attributes is CameraAttributesPractical:
			(world_env.camera_attributes as CameraAttributesPractical).dof_blur_far_enabled = false

	if _sky_mat != null:
		_sky_mat.set_shader_parameter(&"sky_top_color", st["sky_top"])
		_sky_mat.set_shader_parameter(&"sky_horizon_color", st["sky_horizon"])
		_sky_mat.set_shader_parameter(&"ground_horizon_color", st["ground_horizon"])
		_sky_mat.set_shader_parameter(&"ground_bottom_color", st["ground_bottom"])
		_sky_mat.set_shader_parameter(&"cloud_color", st["cloud_color"])
		_sky_mat.set_shader_parameter(&"cloud_shadow_color", st["cloud_shadow"])
		_sky_mat.set_shader_parameter(&"moon_color", moon_light_color)
		_sky_mat.set_shader_parameter(&"sun_color", st["warm_color"])
		_sky_mat.set_shader_parameter(&"cloud_coverage", lerpf(0.44, 0.32, _active_night_factor))
		_sky_mat.set_shader_parameter(&"night_factor", _active_night_factor)
		_sky_mat.set_shader_parameter(&"quality_level", 0.0 if current_preset == "LOW" else (1.0 if current_preset == "MEDIUM" else 2.0))

	var sh_col := st["shadow_color"] as Color
	var eff_wind: float = float(st["wind_base"]) * HubLightingControllerScript.get_tier_wind_scale(current_preset)
	_tuning["shadow_r"] = sh_col.r
	_tuning["shadow_g"] = sh_col.g
	_tuning["shadow_b"] = sh_col.b
	_tuning["wind_strength"] = eff_wind

	_suppress_slider_signals = true
	for k_sl in ["shadow_r", "shadow_g", "shadow_b", "wind_strength"]:
		if _slider_widgets.has(k_sl):
			(_slider_widgets[k_sl] as HSlider).value = float(_tuning[k_sl])
			_update_slider_value_label(k_sl, float(_tuning[k_sl]))
	if _tod_slider != null and is_instance_valid(_tod_slider):
		_tod_slider.value = time_of_day_value
	if _tod_val_label != null and is_instance_valid(_tod_val_label):
		_tod_val_label.text = "%.2f (%s)" % [time_of_day_value, current_tod]
	_suppress_slider_signals = false

	for fix in _light_fixtures:
		if typeof(fix) == TYPE_OBJECT and is_instance_valid(fix):
			fix.apply_continuous_state(current_preset, _active_night_factor, demo_lights_enabled)

	apply_tuning_to_scene(wind_time_offset)
	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.sync_base_fog_from_env(true)
		underwater_volume.apply_quality_tier(current_preset, current_tod)
		underwater_volume.set_night_factor(_active_night_factor)
		if view_mode == _VIEW_NATURE and preview_camera != null and is_instance_valid(preview_camera):
			underwater_volume.update_camera(preview_camera, 0.0)
	_sync_planar_reflection()
	_update_header_readout()

func apply_time_of_day_normalized(t_norm: float) -> void:
	_apply_tod_visuals(t_norm, -1.0, "")

func set_time_of_day_normalized(t_norm: float) -> void:
	apply_time_of_day_normalized(t_norm)

func _apply_underwater_caustics(strength: float) -> void:
	var ctex: ImageTexture = UnderwaterVolumeScript.get_shared_caustics_texture()
	if _sand_mat != null:
		_sand_mat.set_shader_parameter(&"caustics_tex", ctex)
		_sand_mat.set_shader_parameter(&"water_level", NATURE_WATER_LEVEL)
		_sand_mat.set_shader_parameter(&"underwater_caustics_strength", strength)
		_sand_mat.set_shader_parameter(&"underwater_caustics_scale", 0.28)
		_sand_mat.set_shader_parameter(&"underwater_caustics_speed", 0.04)
	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.set_caustics_strength(strength)
	if typeof(shore_rocks_root) == TYPE_OBJECT and is_instance_valid(shore_rocks_root):
		for ch in shore_rocks_root.get_children():
			if ch is MeshInstance3D:
				var rmi := ch as MeshInstance3D
				if rmi.mesh != null:
					for s in range(rmi.mesh.get_surface_count()):
						var mat := rmi.get_surface_override_material(s)
						if mat is ShaderMaterial:
							var smat := mat as ShaderMaterial
							smat.set_shader_parameter(&"caustics_tex", ctex)
							smat.set_shader_parameter(&"underwater_water_level", NATURE_WATER_LEVEL)
							smat.set_shader_parameter(&"underwater_caustics_strength", strength)
							smat.set_shader_parameter(&"underwater_caustics_scale", 0.28)
							smat.set_shader_parameter(&"underwater_caustics_speed", 0.04)

func _apply_nature_day_lighting_overrides() -> void:
	var is_nature: bool = (view_mode == _VIEW_NATURE)
	if world_env != null and is_instance_valid(world_env) and world_env.environment != null:
		var env: Environment = world_env.environment
		env.adjustment_enabled = is_nature and (current_preset != "LOW")
		env.adjustment_saturation = 1.12

func apply_preview_state(preset: String, tod: String = "MORNING", cel_on: bool = true, wind_time_offset: float = 0.0) -> void:
	current_preset = preset.strip_edges().to_upper()
	if not (current_preset in ["LOW", "MEDIUM", "HIGH"]):
		current_preset = "HIGH"
	current_tod = tod.strip_edges().to_upper()
	if not (current_tod in _TOD_CYCLE):
		current_tod = "MORNING"
	cel_enabled = cel_on
	time_of_day_value = float(_TOD_TO_NORMALIZED.get(current_tod, 0.36))

	if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
		underwater_volume.suspend_underwater_fog()

	if lighting_controller != null and is_instance_valid(lighting_controller):
		lighting_controller.set_quality_tier(current_preset, true)
		lighting_controller.apply_time_of_day(current_tod, true)

	var sm := _PreviewSettingsProxy.new()
	sm.active_preset = current_preset
	sm.bloom_enabled = current_preset != "LOW"
	sm.dof_enabled = current_preset == "HIGH"
	sm.shadow_tier = 0 if current_preset == "LOW" else (3 if current_preset == "HIGH" else 2)
	CelShadingApplierScript.apply_environment_settings(world_env, dir_light, sm, false)
	sm.free()
	_apply_nature_day_lighting_overrides()

	CelShadingApplierScript.apply_to_environment_subtree(nature_lab_root, cel_enabled, current_preset)
	CelShadingApplierScript.apply_to_environment_subtree(architecture_root, cel_enabled, current_preset)
	CelShadingApplierScript.apply_to_environment_subtree(foliage_root, cel_enabled, current_preset)
	CelShadingApplierScript.apply_to_environment_subtree(diorama_root, cel_enabled, current_preset)
	if view_mode == _VIEW_SINGLE:
		CelShadingApplierScript.apply_to_environment_subtree(single_model_root, cel_enabled, current_preset)
	CelShadingApplierScript.apply_to_subtree(character_root, cel_enabled, cel_enabled and current_preset != "LOW", current_preset)

	if cel_enabled:
		_enable_preview_global_palette(character_root, true)
		_enable_preview_global_palette(shore_rocks_root, false)
		_enable_preview_global_palette(pond_dock_root, false)
		_enable_preview_global_palette(light_fixtures_root, false)

	if typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
		chunked_foliage.apply_quality_tier(current_preset, cel_enabled)
		chunked_foliage.set_cloud_shadow_strength(_get_cloud_shadow_strength(current_preset, current_tod))
		if view_mode == _VIEW_NATURE and preview_camera != null and is_instance_valid(preview_camera):
			chunked_foliage.update_camera_position(preview_camera.global_position, true)

	if grass_field != null and is_instance_valid(grass_field):
		grass_field.visible = (view_mode != _VIEW_NATURE)
		if grass_field.visible:
			grass_field.apply_quality_tier(current_preset, cel_enabled)

	_sync_ground_preset_colors()
	_sync_preset_tuning_defaults(current_preset, current_tod)
	_apply_tod_visuals(time_of_day_value, wind_time_offset, current_tod)

func _push_preview_global_tuning(sh_col: Color, wind: float) -> void:
	if ProjectSettings.has_setting("shader_globals/global_shadow_color"):
		RenderingServer.global_shader_parameter_set(&"global_shadow_color", sh_col)
	if ProjectSettings.has_setting("shader_globals/global_fog_color"):
		RenderingServer.global_shader_parameter_set(&"global_fog_color", Color(_active_fog_color.r, _active_fog_color.g, _active_fog_color.b, 1.0))
	if ProjectSettings.has_setting("shader_globals/global_warm_light_color"):
		RenderingServer.global_shader_parameter_set(&"global_warm_light_color", _active_warm_color)
	if ProjectSettings.has_setting("shader_globals/global_wind_strength"):
		RenderingServer.global_shader_parameter_set(&"global_wind_strength", wind)

func apply_tuning_to_scene(wind_time_offset_override: float = -1.0) -> void:
	var sh_col := Color(float(_tuning["shadow_r"]), float(_tuning["shadow_g"]), float(_tuning["shadow_b"]), 1.0)
	var char_shadow_col := sh_col.lerp(Color(0.56, 0.56, 0.78, 1.0), 0.35)
	if _shadow_swatch != null:
		_shadow_swatch.color = sh_col

	var thresh := float(_tuning["shadow_threshold"])
	var smooth := float(_tuning["shadow_smoothness"])
	var face_soft := float(_tuning["face_shading_softness"])
	var rim := float(_tuning["rim_strength"])
	var out_w := float(_tuning["outline_width"])
	var bloom := float(_tuning["glow_bloom"])
	var wind := float(_tuning["wind_strength"])
	var fog_b := float(_tuning["fog_depth_begin"])
	var fog_e := maxf(fog_b + 5.0, float(_tuning["fog_depth_end"]))

	_push_preview_global_tuning(sh_col, wind)
	_apply_nature_water_tier(current_preset, fog_b, fog_e)
	var uw_caustics: float = _get_underwater_caustics_strength(current_preset, current_tod)
	_apply_underwater_caustics(uw_caustics)

	if world_env != null and is_instance_valid(world_env) and world_env.environment != null:
		var env: Environment = world_env.environment
		var uw_submerged: bool = typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume) and underwater_volume.is_camera_submerged()
		if uw_submerged:
			underwater_volume.set_base_fog_depth_range(fog_b, fog_e)
		else:
			env.fog_depth_begin = fog_b
			env.fog_depth_end = fog_e
			if typeof(underwater_volume) == TYPE_OBJECT and is_instance_valid(underwater_volume):
				underwater_volume.sync_base_fog_from_env()
		env.glow_bloom = bloom
		if current_preset != "LOW":
			env.glow_enabled = bloom > 0.001

	var cloud_str: float = _active_cloud_strength if (cel_enabled and current_preset != "LOW") else 0.0
	var cloud_tex: ImageTexture = ChunkedFoliageFieldScript.get_shared_cloud_shadow_texture()

	if _water_mat != null:
		_water_mat.set_shader_parameter(&"cloud_shadow_tex", cloud_tex)
		_water_mat.set_shader_parameter(&"cloud_shadow_strength", cloud_str)

	if typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
		chunked_foliage.set_cloud_shadow_strength(cloud_str)

	if cel_enabled:
		for env_branch in [shore_rocks_root, pond_dock_root, light_fixtures_root, _nature_tree_root, architecture_root, foliage_root, diorama_root, single_model_root]:
			_apply_shader_params_recursive(env_branch, sh_col, thresh, smooth, face_soft, rim, out_w, wind, wind_time_offset_override, false)
		_apply_shader_params_recursive(character_root, char_shadow_col, thresh, smooth, face_soft, rim, out_w, wind, wind_time_offset_override, true)

		if _ground_mat != null:
			_ground_mat.set_shader_parameter(&"shadow_threshold", thresh)
			_ground_mat.set_shader_parameter(&"shadow_smoothness", smooth)
			_ground_mat.set_shader_parameter(&"wind_strength", wind)
			if wind_time_offset_override >= 0.0:
				_ground_mat.set_shader_parameter(&"wind_time_offset", wind_time_offset_override)
			_ground_mat.set_shader_parameter(&"cloud_shadow_tex", cloud_tex)
			_ground_mat.set_shader_parameter(&"cloud_shadow_strength", cloud_str)
		if _sand_mat != null:
			_sand_mat.set_shader_parameter(&"shadow_threshold", thresh)
			_sand_mat.set_shader_parameter(&"shadow_smoothness", smooth)
			_sand_mat.set_shader_parameter(&"cloud_shadow_tex", cloud_tex)
			_sand_mat.set_shader_parameter(&"cloud_shadow_strength", cloud_str)

		if typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
			var cmat: ShaderMaterial = chunked_foliage.get_shader_material()
			if cmat != null:
				cmat.set_shader_parameter(&"shadow_color", sh_col)
				cmat.set_shader_parameter(&"shadow_threshold", thresh)
				cmat.set_shader_parameter(&"shadow_smoothness", smooth)
				cmat.set_shader_parameter(&"wind_strength", wind)
				if wind_time_offset_override >= 0.0:
					cmat.set_shader_parameter(&"wind_time_offset", wind_time_offset_override)

		if grass_field != null and is_instance_valid(grass_field) and grass_field.visible:
			var gmat := grass_field.get_grass_shader_material()
			if gmat != null:
				gmat.set_shader_parameter(&"shadow_color", sh_col)
				gmat.set_shader_parameter(&"shadow_threshold", thresh)
				gmat.set_shader_parameter(&"shadow_smoothness", smooth)
				gmat.set_shader_parameter(&"wind_strength", wind)
				gmat.set_shader_parameter(&"cloud_shadow_tex", cloud_tex)
				gmat.set_shader_parameter(&"cloud_shadow_strength", cloud_str)
				if wind_time_offset_override >= 0.0:
					gmat.set_shader_parameter(&"wind_time_offset", wind_time_offset_override)
	else:
		if _ground_mat != null:
			_ground_mat.set_shader_parameter(&"cloud_shadow_strength", 0.0)
		if _sand_mat != null:
			_sand_mat.set_shader_parameter(&"cloud_shadow_strength", 0.0)

func _apply_shader_params_recursive(
	node: Node,
	sh_col: Color,
	thresh: float,
	smooth: float,
	face_soft: float,
	rim: float,
	out_w: float,
	wind: float,
	wind_offset: float,
	is_character: bool
) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_surface_override_material(s)
				if mat is ShaderMaterial:
					_update_shader_mat(mat as ShaderMaterial, mi, s, sh_col, thresh, smooth, face_soft, rim, out_w, wind, wind_offset, is_character)
	elif node is CSGPrimitive3D:
		var cmat: Variant = (node as CSGPrimitive3D).get(&"material")
		if cmat is ShaderMaterial:
			_update_shader_mat(cmat as ShaderMaterial, null, 0, sh_col, thresh, smooth, face_soft, rim, out_w, wind, wind_offset, false)
	for ch in node.get_children():
		_apply_shader_params_recursive(ch, sh_col, thresh, smooth, face_soft, rim, out_w, wind, wind_offset, is_character)

func _update_shader_mat(
	smat: ShaderMaterial,
	mi: MeshInstance3D,
	surf_idx: int,
	sh_col: Color,
	thresh: float,
	smooth: float,
	face_soft: float,
	rim: float,
	out_w: float,
	wind: float,
	wind_offset: float,
	is_character: bool
) -> void:
	if smat.shader == CelShadingApplierScript.FOLIAGE_SHADER:
		smat.set_shader_parameter(&"shadow_color", sh_col)
		smat.set_shader_parameter(&"shadow_threshold", thresh)
		smat.set_shader_parameter(&"shadow_smoothness", smooth)
		smat.set_shader_parameter(&"wind_strength", wind)
		if wind_offset >= 0.0:
			smat.set_shader_parameter(&"wind_time_offset", wind_offset)
		return

	smat.set_shader_parameter(&"shadow_threshold", thresh)
	smat.set_shader_parameter(&"shadow_smoothness", smooth)
	if not is_character:
		smat.set_shader_parameter(&"shadow_color", sh_col)
		return

	var src_mat: Material = mi.mesh.surface_get_material(surf_idx) if mi != null and mi.mesh != null else null
	var mname := str(mi.name).to_lower() if mi != null else ""
	var rname := str(src_mat.resource_name).to_lower() if src_mat != null else ""
	var is_eyemouth := mname.begins_with("mouth_") or "eyemouth" in rname or "mouth_" in rname or "eyebrow" in rname
	var is_face := ("_face" in rname or rname == "face" or "face" in mname) and not is_eyemouth

	if is_eyemouth:
		smat.set_shader_parameter(&"face_shading_softness", minf(1.0, face_soft + 0.15))
		smat.set_shader_parameter(&"rim_strength", 0.0)
	elif is_face:
		smat.set_shader_parameter(&"face_shading_softness", face_soft)
		smat.set_shader_parameter(&"rim_strength", rim * 0.5)
	else:
		smat.set_shader_parameter(&"shadow_color", sh_col)
		smat.set_shader_parameter(&"rim_strength", rim)

	if smat.next_pass is ShaderMaterial:
		var omat := smat.next_pass as ShaderMaterial
		omat.set_shader_parameter(&"outline_width", out_w * (0.62 if is_face else 1.0))

func _get_active_foliage_summary() -> Dictionary:
	if view_mode == _VIEW_NATURE and typeof(chunked_foliage) == TYPE_OBJECT and is_instance_valid(chunked_foliage):
		return {
			"chunks": chunked_foliage.get_active_chunk_count(),
			"lods": chunked_foliage.get_lod_chunk_counts(),
			"instances": chunked_foliage.get_active_instance_count(),
			"preset_label": "Lúa Vàng" if current_foliage_preset == "RICE_FIELD" else "Đồng Cỏ",
		}
	var cnt: int = grass_field.get_active_instance_count() if grass_field != null else 0
	return {
		"chunks": 1,
		"lods": {0: 1, 1: 0, 2: 0},
		"instances": cnt,
		"preset_label": "Diorama",
	}

func format_current_tuning_report() -> String:
	var sum: Dictionary = _get_active_foliage_summary()
	var lines: PackedStringArray = [
		"=== TOTK Shader Tuning Report ===",
		"preset=%s | time=%s (%.2f) | cel=%s | mode=%s | foliage=%s | grass_instances=%d" % [current_preset, current_tod, time_of_day_value, str(cel_enabled), view_mode, str(sum["preset_label"]), int(sum["instances"])],
		"shadow_color = Color(%.3f, %.3f, %.3f, 1.0)" % [float(_tuning["shadow_r"]), float(_tuning["shadow_g"]), float(_tuning["shadow_b"])],
		"shadow_threshold = %.3f" % float(_tuning["shadow_threshold"]),
		"shadow_smoothness = %.3f" % float(_tuning["shadow_smoothness"]),
		"face_shading_softness = %.3f" % float(_tuning["face_shading_softness"]),
		"rim_strength = %.3f" % float(_tuning["rim_strength"]),
		"outline_width = %.4f" % float(_tuning["outline_width"]),
		"fog_depth_begin = %.1f | fog_depth_end = %.1f" % [float(_tuning["fog_depth_begin"]), float(_tuning["fog_depth_end"])],
		"glow_bloom = %.3f" % float(_tuning["glow_bloom"]),
		"wind_strength = %.3f" % float(_tuning["wind_strength"]),
	]
	return "\n".join(lines)

func _on_copy_report_pressed() -> void:
	var txt := format_current_tuning_report()
	print(txt)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(txt)
	if _copy_feedback_label != null:
		_copy_feedback_label.text = "✓ Đã in Output & Copy Clipboard!"

func _update_header_readout() -> void:
	var sum: Dictionary = _get_active_foliage_summary()
	var lods: Dictionary = sum["lods"]
	if _status_label != null and is_instance_valid(_status_label):
		_status_label.text = "[1/2/3] %s | [T] %s | [C] Cel:%s | [V] Cao | [U] Dưới Nước:%s | [L] Đèn:%s | [R] %s | [H] UI | Ô:%d (%d/%d/%d) | Cụm:%d" % [
			current_preset,
			current_tod,
			"BẬT" if cel_enabled else "TẮT",
			"BẬT" if is_underwater_view else "TẮT",
			"BẬT" if demo_lights_enabled else "TẮT",
			str(sum["preset_label"]),
			int(sum["chunks"]),
			int(lods.get(0, 0)),
			int(lods.get(1, 0)),
			int(lods.get(2, 0)),
			int(sum["instances"]),
		]
	if _cel_btn != null:
		_cel_btn.button_pressed = cel_enabled
		_cel_btn.text = "Cel: BẬT (C)" if cel_enabled else "Cel: TẮT (C)"
	if _overhead_btn != null:
		_overhead_btn.button_pressed = is_overhead_view
	if _underwater_btn != null:
		_underwater_btn.button_pressed = is_underwater_view
	if _lights_btn != null:
		_lights_btn.button_pressed = demo_lights_enabled
		_lights_btn.text = "Đèn: BẬT (L)" if demo_lights_enabled else "Đèn: TẮT (L)"
	if _preset_meadow_btn != null:
		_preset_meadow_btn.button_pressed = (current_foliage_preset == "MEADOW_GRASS")
	if _preset_rice_btn != null:
		_preset_rice_btn.button_pressed = (current_foliage_preset == "RICE_FIELD")
	if _tod_val_label != null and is_instance_valid(_tod_val_label):
		_tod_val_label.text = "%.2f (%s)" % [time_of_day_value, current_tod]
	_update_fps_readout()

func _update_fps_readout() -> void:
	if _fps_label == null or not is_instance_valid(_fps_label):
		return
	var sum: Dictionary = _get_active_foliage_summary()
	var lods: Dictionary = sum["lods"]
	var fps_val: int = int(round(Engine.get_frames_per_second()))
	_fps_label.text = "FPS: %d  |  %s  |  Ô: %d (%d/%d/%d)  |  Cụm: %d  |  %s" % [
		fps_val,
		current_preset,
		int(sum["chunks"]),
		int(lods.get(0, 0)),
		int(lods.get(1, 0)),
		int(lods.get(2, 0)),
		int(sum["instances"]),
		str(sum["preset_label"]),
	]

func _make_btn(text_str: String, toggle: bool = false, on_press: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text_str
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b

func _add_slider_row(parent: VBoxContainer, key: String, title: String, min_v: float, max_v: float, step_v: float) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override(&"separation", 2)
	parent.add_child(row)

	var top := HBoxContainer.new()
	row.add_child(top)
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override(&"font_size", 12)
	top.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.add_theme_font_size_override(&"font_size", 12)
	top.add_child(val_lbl)
	_slider_val_labels[key] = val_lbl

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = float(_tuning.get(key, min_v))
	sl.focus_mode = Control.FOCUS_NONE
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float) -> void:
		if _suppress_slider_signals:
			return
		_tuning[key] = v
		_update_slider_value_label(key, v)
		apply_tuning_to_scene()
	)
	row.add_child(sl)
	_slider_widgets[key] = sl
	_update_slider_value_label(key, sl.value)

func _update_slider_value_label(key: String, val: float) -> void:
	if not _slider_val_labels.has(key):
		return
	var lbl := _slider_val_labels[key] as Label
	if key == "outline_width":
		lbl.text = "%.4f" % val
	elif key == "fog_depth_begin" or key == "fog_depth_end":
		lbl.text = "%.0f m" % val
	else:
		lbl.text = "%.2f" % val

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "PreviewHUD"
	_hud_layer.layer = 1
	add_child(_hud_layer)

	var top_panel := PanelContainer.new()
	top_panel.position = Vector2(12.0, 10.0)
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.08, 0.11, 0.18, 0.78)
	top_style.set_corner_radius_all(6)
	top_style.set_content_margin_all(8)
	top_panel.add_theme_stylebox_override(&"panel", top_style)
	_hud_layer.add_child(top_panel)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override(&"font_size", 13)
	top_panel.add_child(_status_label)

	var dock := PanelContainer.new()
	dock.anchor_left = 1.0
	dock.anchor_right = 1.0
	dock.anchor_top = 0.0
	dock.anchor_bottom = 1.0
	dock.offset_left = -356.0
	dock.offset_right = -10.0
	dock.offset_top = 10.0
	dock.offset_bottom = -10.0
	var dock_style := StyleBoxFlat.new()
	dock_style.bg_color = Color(0.07, 0.09, 0.15, 0.84)
	dock_style.set_corner_radius_all(8)
	dock_style.set_content_margin_all(10)
	dock.add_theme_stylebox_override(&"panel", dock_style)
	_hud_layer.add_child(dock)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 7)
	scroll.add_child(vbox)

	_fps_label = Label.new()
	_fps_label.add_theme_font_size_override(&"font_size", 13)
	_fps_label.modulate = Color(0.72, 0.96, 1.0)
	vbox.add_child(_fps_label)

	# Preset / Time / Cel bar
	var row_preset := HBoxContainer.new()
	row_preset.add_theme_constant_override(&"separation", 4)
	vbox.add_child(row_preset)
	for p: String in ["LOW", "MEDIUM", "HIGH"]:
		var label_p: String = "MED" if p == "MEDIUM" else p
		var btn := _make_btn(label_p, false, func() -> void:
			apply_preview_state(p, current_tod, cel_enabled)
		)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_preset.add_child(btn)

	var row_env := HBoxContainer.new()
	row_env.add_theme_constant_override(&"separation", 4)
	vbox.add_child(row_env)
	var tod_btn := _make_btn("Buổi (T)", false, func() -> void:
		var idx: int = _TOD_CYCLE.find(current_tod)
		apply_preview_state(current_preset, _TOD_CYCLE[(idx + 1) % _TOD_CYCLE.size()], cel_enabled)
	)
	tod_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_env.add_child(tod_btn)
	_cel_btn = _make_btn("Cel: BẬT (C)", true, func() -> void:
		apply_preview_state(current_preset, current_tod, _cel_btn.button_pressed)
	)
	_cel_btn.button_pressed = cel_enabled
	_cel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_env.add_child(_cel_btn)
	_overhead_btn = _make_btn("Góc Cao (V)", true, func() -> void:
		set_overhead_view(_overhead_btn.button_pressed)
	)
	_overhead_btn.button_pressed = is_overhead_view
	_overhead_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_env.add_child(_overhead_btn)

	var tod_row := VBoxContainer.new()
	tod_row.add_theme_constant_override(&"separation", 2)
	vbox.add_child(tod_row)
	var tod_hdr := HBoxContainer.new()
	tod_row.add_child(tod_hdr)
	var tod_lbl := Label.new()
	tod_lbl.text = "Time of Day (0-1)"
	tod_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tod_lbl.add_theme_font_size_override(&"font_size", 12)
	tod_hdr.add_child(tod_lbl)
	_tod_val_label = Label.new()
	_tod_val_label.text = "%.2f (%s)" % [time_of_day_value, current_tod]
	_tod_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tod_val_label.add_theme_font_size_override(&"font_size", 12)
	tod_hdr.add_child(_tod_val_label)
	_tod_slider = HSlider.new()
	_tod_slider.name = "TimeOfDaySlider"
	_tod_slider.min_value = 0.0
	_tod_slider.max_value = 1.0
	_tod_slider.step = 0.005
	_tod_slider.value = time_of_day_value
	_tod_slider.focus_mode = Control.FOCUS_NONE
	_tod_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tod_slider.value_changed.connect(func(v: float) -> void:
		if _suppress_slider_signals:
			return
		set_time_of_day_normalized(v)
	)
	tod_row.add_child(_tod_slider)

	var row_step1e := HBoxContainer.new()
	row_step1e.add_theme_constant_override(&"separation", 4)
	vbox.add_child(row_step1e)
	_underwater_btn = _make_btn("Dưới Nước (U)", true, func() -> void:
		set_underwater_view(_underwater_btn.button_pressed)
	)
	_underwater_btn.button_pressed = is_underwater_view
	_underwater_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_step1e.add_child(_underwater_btn)
	_lights_btn = _make_btn("Đèn: BẬT (L)", true, func() -> void:
		set_demo_lights_enabled(_lights_btn.button_pressed)
	)
	_lights_btn.button_pressed = demo_lights_enabled
	_lights_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_step1e.add_child(_lights_btn)

	var row_foliage := HBoxContainer.new()
	row_foliage.add_theme_constant_override(&"separation", 4)
	vbox.add_child(row_foliage)
	_preset_meadow_btn = _make_btn("Đồng Cỏ", true, func() -> void:
		set_foliage_preset("MEADOW_GRASS")
	)
	_preset_meadow_btn.button_pressed = (current_foliage_preset == "MEADOW_GRASS")
	_preset_meadow_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_foliage.add_child(_preset_meadow_btn)
	_preset_rice_btn = _make_btn("Cánh Đồng Lúa", true, func() -> void:
		set_foliage_preset("RICE_FIELD")
	)
	_preset_rice_btn.button_pressed = (current_foliage_preset == "RICE_FIELD")
	_preset_rice_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_foliage.add_child(_preset_rice_btn)

	# Asset View Mode Section
	var mode_lbl := Label.new()
	mode_lbl.text = "Chế độ Xem Model Thật (%d .glb)" % _scanned_assets.size()
	mode_lbl.add_theme_font_size_override(&"font_size", 13)
	vbox.add_child(mode_lbl)

	var row_mode := HBoxContainer.new()
	row_mode.add_theme_constant_override(&"separation", 4)
	vbox.add_child(row_mode)
	_mode_nature_btn = _make_btn("Thiên Nhiên", true, func() -> void: set_view_mode(_VIEW_NATURE))
	_mode_nature_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_mode.add_child(_mode_nature_btn)
	_mode_diorama_btn = _make_btn("Góc Công Trình", true, func() -> void: set_view_mode(_VIEW_DIORAMA))
	_mode_diorama_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_mode.add_child(_mode_diorama_btn)
	_mode_single_btn = _make_btn("Xem Lẻ .glb", true, func() -> void: set_view_mode(_VIEW_SINGLE))
	_mode_single_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_mode.add_child(_mode_single_btn)

	_single_controls_box = VBoxContainer.new()
	_single_controls_box.add_theme_constant_override(&"separation", 4)
	vbox.add_child(_single_controls_box)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override(&"separation", 4)
	_single_controls_box.add_child(nav_row)
	var prev_btn := _make_btn("◀ Prev ([)", false, func() -> void: step_single_model(-1))
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_row.add_child(prev_btn)
	var next_btn := _make_btn("Next (]) ▶", false, func() -> void: step_single_model(1))
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_row.add_child(next_btn)

	_model_info_label = Label.new()
	_model_info_label.text = "[0/0] Chưa nạp"
	_model_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_model_info_label.add_theme_font_size_override(&"font_size", 11)
	_single_controls_box.add_child(_model_info_label)

	var scale_hdr := HBoxContainer.new()
	_single_controls_box.add_child(scale_hdr)
	var scale_title := Label.new()
	scale_title.text = "Scale"
	scale_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_title.add_theme_font_size_override(&"font_size", 12)
	scale_hdr.add_child(scale_title)
	_scale_val_label = Label.new()
	_scale_val_label.text = "1.0x"
	_scale_val_label.add_theme_font_size_override(&"font_size", 12)
	scale_hdr.add_child(_scale_val_label)

	_scale_slider = HSlider.new()
	_scale_slider.min_value = 0.1
	_scale_slider.max_value = 10.0
	_scale_slider.step = 0.1
	_scale_slider.value = 1.0
	_scale_slider.focus_mode = Control.FOCUS_NONE
	_scale_slider.value_changed.connect(func(v: float) -> void:
		_single_scale = v
		if _scale_val_label != null:
			_scale_val_label.text = "%.1fx" % v
		_apply_single_transform_and_shader()
	)
	_single_controls_box.add_child(_scale_slider)

	_z_up_btn = _make_btn("Xoay trục Z-Up (-90° X)", true, func() -> void:
		_single_z_up = _z_up_btn.button_pressed
		_apply_single_transform_and_shader()
	)
	_single_controls_box.add_child(_z_up_btn)

	# Chibi Animations Section
	var anim_hdr := HBoxContainer.new()
	vbox.add_child(anim_hdr)
	var anim_lbl := Label.new()
	anim_lbl.text = "Animation Hoshino"
	anim_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_lbl.add_theme_font_size_override(&"font_size", 13)
	anim_hdr.add_child(anim_lbl)
	_play_pause_btn = _make_btn("⏸ Dừng", false, func() -> void:
		_chibi_anim_paused = not _chibi_anim_paused
		if _hoshino_anim_player != null:
			_hoshino_anim_player.speed_scale = 0.0 if _chibi_anim_paused else 1.0
		_play_pause_btn.text = "▶ Tiếp" if _chibi_anim_paused else "⏸ Dừng"
	)
	anim_hdr.add_child(_play_pause_btn)

	var anim_flow := HFlowContainer.new()
	anim_flow.add_theme_constant_override(&"h_separation", 4)
	anim_flow.add_theme_constant_override(&"v_separation", 4)
	vbox.add_child(anim_flow)
	for anim_id in _CHIBI_ANIMS:
		var ab := _make_btn(anim_id, false, func() -> void:
			_chibi_anim_paused = false
			play_chibi_animation(anim_id, -1.0)
		)
		ab.add_theme_font_size_override(&"font_size", 11)
		anim_flow.add_child(ab)

	# Shader Sliders Section
	var sh_row := HBoxContainer.new()
	vbox.add_child(sh_row)
	var sh_lbl := Label.new()
	sh_lbl.text = "Tinh chỉnh Shader Realtime"
	sh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_lbl.add_theme_font_size_override(&"font_size", 13)
	sh_row.add_child(sh_lbl)
	_shadow_swatch = ColorRect.new()
	_shadow_swatch.custom_minimum_size = Vector2(28.0, 16.0)
	sh_row.add_child(_shadow_swatch)

	_add_slider_row(vbox, "shadow_r", "Shadow R", 0.0, 1.0, 0.01)
	_add_slider_row(vbox, "shadow_g", "Shadow G", 0.0, 1.0, 0.01)
	_add_slider_row(vbox, "shadow_b", "Shadow B", 0.0, 1.0, 0.01)
	_add_slider_row(vbox, "shadow_threshold", "Shadow Threshold", 0.0, 1.0, 0.01)
	_add_slider_row(vbox, "shadow_smoothness", "Shadow Smoothness", 0.005, 0.25, 0.005)
	_add_slider_row(vbox, "face_shading_softness", "Face Softness", 0.0, 1.0, 0.01)
	_add_slider_row(vbox, "rim_strength", "Rim Strength", 0.0, 1.0, 0.01)
	_add_slider_row(vbox, "outline_width", "Outline Width", 0.0, 0.015, 0.0005)
	_add_slider_row(vbox, "fog_depth_begin", "Fog Begin", 5.0, 150.0, 1.0)
	_add_slider_row(vbox, "fog_depth_end", "Fog End", 40.0, 350.0, 2.0)
	_add_slider_row(vbox, "glow_bloom", "Glow Bloom", 0.0, 0.60, 0.01)
	_add_slider_row(vbox, "wind_strength", "Wind Strength", 0.0, 0.35, 0.005)

	var copy_btn := _make_btn("📋 In / Copy thông số hiện tại", false, _on_copy_report_pressed)
	vbox.add_child(copy_btn)

	_copy_feedback_label = Label.new()
	_copy_feedback_label.text = ""
	_copy_feedback_label.modulate = Color(0.55, 0.96, 0.65)
	_copy_feedback_label.add_theme_font_size_override(&"font_size", 11)
	vbox.add_child(_copy_feedback_label)
