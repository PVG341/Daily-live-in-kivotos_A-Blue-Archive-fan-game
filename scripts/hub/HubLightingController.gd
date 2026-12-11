# scripts/hub/HubLightingController.gd
class_name HubLightingController
extends Node

const LIGHTING_PRESETS: Dictionary = {
	"DAWN": {
		"light_color": Color(1.0, 0.80, 0.68),
		"light_energy": 0.86,
		"rot_x_deg": -14.0,
		"rot_y_deg": 68.0,
		"sky_top": Color(0.24, 0.36, 0.68),
		"sky_horizon": Color(0.98, 0.74, 0.68),
		"ground_horizon": Color(0.58, 0.50, 0.56),
		"fog_color": Color(0.88, 0.78, 0.84),
		"shadow_color": Color(0.38, 0.42, 0.68, 1.0),
		"warm_light_color": Color(1.0, 0.78, 0.64, 1.0),
		"wind_base": 0.08,
		"ambient_energy": 0.42,
		"indoor_energy": 0.95,
	},
	"MORNING": {
		"light_color": Color(1.0, 0.96, 0.88),
		"light_energy": 1.15,
		"rot_x_deg": -38.0,
		"rot_y_deg": 28.0,
		"sky_top": Color(0.28, 0.62, 0.96),
		"sky_horizon": Color(0.76, 0.90, 1.0),
		"ground_horizon": Color(0.68, 0.76, 0.84),
		"fog_color": Color(0.76, 0.88, 1.0),
		"shadow_color": Color(0.46, 0.50, 0.74, 1.0),
		"warm_light_color": Color(1.0, 0.96, 0.88, 1.0),
		"wind_base": 0.09,
		"ambient_energy": 0.45,
		"indoor_energy": 0.60,
	},
	"AFTERNOON": {
		"light_color": Color(1.0, 0.99, 0.95),
		"light_energy": 1.30,
		"rot_x_deg": -55.0,
		"rot_y_deg": -15.0,
		"sky_top": Color(0.18, 0.54, 0.96),
		"sky_horizon": Color(0.68, 0.88, 1.0),
		"ground_horizon": Color(0.62, 0.72, 0.82),
		"fog_color": Color(0.74, 0.90, 0.99),
		"shadow_color": Color(0.42, 0.48, 0.72, 1.0),
		"warm_light_color": Color(1.0, 0.99, 0.94, 1.0),
		"wind_base": 0.10,
		"ambient_energy": 0.55,
		"indoor_energy": 0.45,
	},
	"EVENING": {
		"light_color": Color(1.0, 0.64, 0.36),
		"light_energy": 0.88,
		"rot_x_deg": -18.0,
		"rot_y_deg": -62.0,
		"sky_top": Color(0.32, 0.28, 0.58),
		"sky_horizon": Color(0.98, 0.58, 0.38),
		"ground_horizon": Color(0.55, 0.36, 0.34),
		"fog_color": Color(0.95, 0.64, 0.46),
		"shadow_color": Color(0.44, 0.34, 0.58, 1.0),
		"warm_light_color": Color(1.0, 0.68, 0.42, 1.0),
		"wind_base": 0.11,
		"ambient_energy": 0.40,
		"indoor_energy": 1.15,
	},
	"NIGHT": {
		"light_color": Color(0.45, 0.58, 0.88),
		"light_energy": 0.38,
		"rot_x_deg": -42.0,
		"rot_y_deg": 120.0,
		"sky_top": Color(0.03, 0.06, 0.16),
		"sky_horizon": Color(0.10, 0.16, 0.34),
		"ground_horizon": Color(0.06, 0.09, 0.18),
		"fog_color": Color(0.11, 0.16, 0.30),
		"shadow_color": Color(0.18, 0.22, 0.42, 1.0),
		"warm_light_color": Color(0.55, 0.68, 0.95, 1.0),
		"wind_base": 0.06,
		"ambient_energy": 0.30,
		"indoor_energy": 1.55,
	},
}

var current_time_of_day: String = "MORNING"
var current_quality_tier: String = "HIGH"

var _dir_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _indoor_lights: Array[OmniLight3D] = []

var _target_light_color: Color = Color(1.0, 0.96, 0.88)
var _target_light_energy: float = 1.15
var _target_rot_deg: Vector3 = Vector3(-38.0, 28.0, 0.0)
var _target_sky_top: Color = Color(0.28, 0.62, 0.96)
var _target_sky_horizon: Color = Color(0.76, 0.90, 1.0)
var _target_ground_horizon: Color = Color(0.68, 0.76, 0.84)
var _target_fog_color: Color = Color(0.76, 0.88, 1.0)
var _cur_fog_color: Color = Color(0.76, 0.88, 1.0, 1.0)
var _cur_shadow_color: Color = Color(0.46, 0.50, 0.74, 1.0)
var _target_shadow_color: Color = Color(0.46, 0.50, 0.74, 1.0)
var _cur_warm_light_color: Color = Color(1.0, 0.96, 0.88, 1.0)
var _target_warm_light_color: Color = Color(1.0, 0.96, 0.88, 1.0)
var _cur_wind_strength: float = 0.09
var _target_wind_base: float = 0.09
var _target_ambient_energy: float = 0.45
var _target_indoor_energy: float = 0.60
var _is_interpolating: bool = false

static func get_tier_wind_scale(tier: String) -> float:
	var clean_tier: String = tier.strip_edges().to_upper()
	if clean_tier == "LOW":
		return 0.0
	if clean_tier == "MEDIUM":
		return 0.5
	return 1.0

func set_quality_tier(tier: String, instant: bool = true) -> void:
	var clean_tier: String = tier.strip_edges().to_upper()
	if clean_tier != "LOW" and clean_tier != "MEDIUM" and clean_tier != "HIGH":
		clean_tier = "HIGH"
	current_quality_tier = clean_tier
	if instant or not _is_interpolating or DisplayServer.get_name() == "headless":
		_cur_wind_strength = _target_wind_base * get_tier_wind_scale(current_quality_tier)
		_push_global_shader_params()

func get_preset_global_palette(tod: String = "") -> Dictionary:
	var clean_tod: String = tod.strip_edges().to_upper() if not tod.is_empty() else current_time_of_day
	if not LIGHTING_PRESETS.has(clean_tod):
		clean_tod = "MORNING"
	var preset: Dictionary = LIGHTING_PRESETS[clean_tod]
	var wind_base: float = float(preset["wind_base"])
	return {
		"shadow_color": preset["shadow_color"],
		"fog_color": preset["fog_color"],
		"warm_light_color": preset["warm_light_color"],
		"wind_base": wind_base,
		"wind_strength": wind_base * get_tier_wind_scale(current_quality_tier),
	}

func get_active_global_palette() -> Dictionary:
	return {
		"shadow_color": _cur_shadow_color,
		"fog_color": _cur_fog_color,
		"warm_light_color": _cur_warm_light_color,
		"wind_strength": _cur_wind_strength,
	}

func _push_global_shader_params() -> void:
	if ProjectSettings.has_setting("shader_globals/global_shadow_color"):
		RenderingServer.global_shader_parameter_set(&"global_shadow_color", _cur_shadow_color)
	if ProjectSettings.has_setting("shader_globals/global_fog_color"):
		RenderingServer.global_shader_parameter_set(&"global_fog_color", _cur_fog_color)
	if ProjectSettings.has_setting("shader_globals/global_warm_light_color"):
		RenderingServer.global_shader_parameter_set(&"global_warm_light_color", _cur_warm_light_color)
	if ProjectSettings.has_setting("shader_globals/global_wind_strength"):
		RenderingServer.global_shader_parameter_set(&"global_wind_strength", _cur_wind_strength)

func bind_scene(scene_root: Node) -> void:
	_dir_light = null
	_world_env = null
	_indoor_lights.clear()
	if scene_root == null or not is_instance_valid(scene_root):
		return
	_collect_nodes(scene_root)

func _collect_nodes(node: Node) -> void:
	if node is DirectionalLight3D and _dir_light == null:
		_dir_light = node as DirectionalLight3D
	elif node is WorldEnvironment and _world_env == null:
		_world_env = node as WorldEnvironment
	elif node is OmniLight3D and not node.is_in_group(&"skip_hub_indoor_light"):
		_indoor_lights.append(node as OmniLight3D)
	for child in node.get_children():
		_collect_nodes(child)

func apply_time_of_day(tod: String, instant: bool = false) -> void:
	var clean_tod: String = tod.strip_edges().to_upper()
	if not LIGHTING_PRESETS.has(clean_tod):
		clean_tod = "MORNING"
	current_time_of_day = clean_tod

	var preset: Dictionary = LIGHTING_PRESETS[clean_tod]
	_target_light_color = preset["light_color"]
	_target_light_energy = float(preset["light_energy"])
	_target_rot_deg = Vector3(float(preset["rot_x_deg"]), float(preset["rot_y_deg"]), 0.0)
	_target_sky_top = preset["sky_top"]
	_target_sky_horizon = preset["sky_horizon"]
	_target_ground_horizon = preset["ground_horizon"]
	_target_fog_color = preset["fog_color"]
	_target_shadow_color = preset["shadow_color"]
	_target_warm_light_color = preset["warm_light_color"]
	_target_wind_base = float(preset["wind_base"])
	_target_ambient_energy = float(preset["ambient_energy"])
	_target_indoor_energy = float(preset["indoor_energy"])

	if instant or DisplayServer.get_name() == "headless":
		_apply_step(1.0)
		_is_interpolating = false
	else:
		_is_interpolating = true

func _process(delta: float) -> void:
	if not _is_interpolating:
		return
	var w: float = 1.0 - exp(-4.5 * delta)
	_apply_step(w)
	if _dir_light != null and is_instance_valid(_dir_light):
		if _dir_light.light_color.is_equal_approx(_target_light_color) and absf(_dir_light.light_energy - _target_light_energy) < 0.01 and _cur_shadow_color.is_equal_approx(_target_shadow_color):
			_apply_step(1.0)
			_is_interpolating = false
	else:
		_apply_step(1.0)
		_is_interpolating = false

func _apply_step(weight: float) -> void:
	var w: float = clampf(weight, 0.0, 1.0)
	_cur_shadow_color = _cur_shadow_color.lerp(_target_shadow_color, w)
	_cur_warm_light_color = _cur_warm_light_color.lerp(_target_warm_light_color, w)
	_cur_fog_color = _cur_fog_color.lerp(Color(_target_fog_color.r, _target_fog_color.g, _target_fog_color.b, 1.0), w)
	var target_wind: float = _target_wind_base * get_tier_wind_scale(current_quality_tier)
	_cur_wind_strength = lerpf(_cur_wind_strength, target_wind, w)

	if _dir_light != null and is_instance_valid(_dir_light):
		_dir_light.light_color = _dir_light.light_color.lerp(_target_light_color, w)
		_dir_light.light_energy = lerpf(_dir_light.light_energy, _target_light_energy, w)
		var target_rad := Vector3(deg_to_rad(_target_rot_deg.x), deg_to_rad(_target_rot_deg.y), 0.0)
		_dir_light.rotation = _dir_light.rotation.lerp(target_rad, w)

	if _world_env != null and is_instance_valid(_world_env) and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ambient_light_energy = lerpf(env.ambient_light_energy, _target_ambient_energy, w)
		env.fog_light_color = env.fog_light_color.lerp(_target_fog_color, w)
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
			sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(_target_sky_top, w)
			sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(_target_sky_horizon, w)
			sky_mat.ground_horizon_color = sky_mat.ground_horizon_color.lerp(_target_ground_horizon, w)

	for il in _indoor_lights:
		if il != null and is_instance_valid(il):
			il.light_energy = lerpf(il.light_energy, _target_indoor_energy, w)

	_push_global_shader_params()
