# scripts/hub/StylizedLightFixture.gd
class_name StylizedLightFixture
extends Node3D

const HALO_SHADER := preload("res://shaders/stylized_light_halo.gdshader")

const PRESETS: Dictionary = {
	"WARM_YELLOW": {
		"light_color": Color(1.0, 0.651, 0.251),
		"emission_color": Color(1.0, 0.72, 0.32),
		"emission_energy": 3.4,
		"light_energy": 3.2,
		"omni_range": 10.5,
		"halo_size": 1.35,
		"pulse_mode": "STATIC",
		"stand_color": Color(0.24, 0.20, 0.18),
	},
	"LANTERN_AMBER": {
		"light_color": Color(1.0, 0.651, 0.251),
		"emission_color": Color(1.0, 0.72, 0.32),
		"emission_energy": 3.4,
		"light_energy": 3.2,
		"omni_range": 10.5,
		"halo_size": 1.35,
		"pulse_mode": "STATIC",
		"stand_color": Color(0.24, 0.20, 0.18),
	},
	"NEON_RED": {
		"light_color": Color(1.0, 0.24, 0.30),
		"emission_color": Color(1.0, 0.28, 0.34),
		"emission_energy": 3.1,
		"light_energy": 2.6,
		"omni_range": 8.0,
		"halo_size": 1.25,
		"pulse_mode": "BLINK",
		"stand_color": Color(0.26, 0.27, 0.31),
	},
	"KIVOTOS_BLUE": {
		"light_color": Color(0.24, 0.82, 1.0),
		"emission_color": Color(0.36, 0.90, 1.0),
		"emission_energy": 2.9,
		"light_energy": 2.5,
		"omni_range": 8.5,
		"halo_size": 1.30,
		"pulse_mode": "PULSE",
		"stand_color": Color(0.84, 0.89, 0.96),
	},
}

const _TOD_ENERGY_MULT: Dictionary = {
	"NIGHT": 1.30,
	"EVENING": 1.05,
	"DAWN": 0.95,
	"MORNING": 0.42,
	"AFTERNOON": 0.35,
}

@export var preset_id: String = "WARM_YELLOW"
@export var phase_offset: float = 1.05

var _built: bool = false
var _current_tier: String = "HIGH"
var _current_tod: String = "MORNING"
var _enabled: bool = true
var _continuous_tod_mult: float = -1.0
var _time_accum: float = 0.0
var _last_pulse_mult: float = 1.0

var _stand_mesh: MeshInstance3D = null
var _cap_mesh: MeshInstance3D = null
var _emitter_mesh: MeshInstance3D = null
var _halo_mesh: MeshInstance3D = null
var _omni_light: OmniLight3D = null

var _stand_mat: StandardMaterial3D = null
var _emitter_mat: StandardMaterial3D = null
var _halo_mat: ShaderMaterial = null

func _ready() -> void:
	_ensure_nodes()
	set_preset(preset_id)
	apply_state(_current_tier, _current_tod, _enabled)

func _process(delta: float) -> void:
	if not _enabled:
		return
	step_animation(delta)

func _ensure_nodes() -> void:
	if _built:
		return
	_built = true

	_stand_mat = StandardMaterial3D.new()
	_stand_mat.albedo_color = Color(0.24, 0.22, 0.26)
	_stand_mat.roughness = 0.85

	_stand_mesh = MeshInstance3D.new()
	_stand_mesh.name = "FixtureStandMesh"
	_stand_mesh.layers = 1
	add_child(_stand_mesh)

	_cap_mesh = MeshInstance3D.new()
	_cap_mesh.name = "FixtureCapMesh"
	_cap_mesh.layers = 1
	add_child(_cap_mesh)

	_emitter_mat = StandardMaterial3D.new()
	_emitter_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_emitter_mat.emission_enabled = true
	_emitter_mat.disable_receive_shadows = true

	_emitter_mesh = MeshInstance3D.new()
	_emitter_mesh.name = "FixtureEmitterMesh"
	_emitter_mesh.layers = 1
	_emitter_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emitter_mesh.material_override = _emitter_mat
	_emitter_mesh.add_to_group(&"skip_cel_applier")
	add_child(_emitter_mesh)

	_halo_mat = ShaderMaterial.new()
	_halo_mat.shader = HALO_SHADER
	_halo_mat.next_pass = null

	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(1.0, 1.0)

	_halo_mesh = MeshInstance3D.new()
	_halo_mesh.name = "HaloMesh"
	_halo_mesh.layers = 1
	_halo_mesh.mesh = halo_quad
	_halo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo_mesh.material_override = _halo_mat
	_halo_mesh.add_to_group(&"skip_cel_applier")
	add_child(_halo_mesh)

	_omni_light = OmniLight3D.new()
	_omni_light.name = "FixtureOmniLight"
	_omni_light.shadow_enabled = false
	_omni_light.omni_attenuation = 1.6
	_omni_light.add_to_group(&"skip_hub_indoor_light")
	add_child(_omni_light)

	_rebuild_geometry_for_preset()

func _rebuild_geometry_for_preset() -> void:
	var cfg: Dictionary = PRESETS.get(preset_id, PRESETS["WARM_YELLOW"]) as Dictionary
	var stand_col: Color = cfg["stand_color"] as Color
	if _stand_mat != null:
		_stand_mat.albedo_color = stand_col

	var core_y: float = 1.10
	if preset_id == "NEON_RED":
		core_y = 1.02
		var post_red := CylinderMesh.new()
		post_red.top_radius = 0.06
		post_red.bottom_radius = 0.11
		post_red.height = 1.02
		post_red.material = _stand_mat
		_stand_mesh.mesh = post_red
		_stand_mesh.position = Vector3(0.0, 0.39, 0.0)

		var collar := CylinderMesh.new()
		collar.top_radius = 0.16
		collar.bottom_radius = 0.14
		collar.height = 0.08
		collar.material = _stand_mat
		_cap_mesh.mesh = collar
		_cap_mesh.position = Vector3(0.0, 0.89, 0.0)
		_cap_mesh.visible = true

		var beacon_core := CylinderMesh.new()
		beacon_core.top_radius = 0.12
		beacon_core.bottom_radius = 0.13
		beacon_core.height = 0.24
		_emitter_mesh.mesh = beacon_core
		_emitter_mesh.position = Vector3(0.0, core_y, 0.0)
	elif preset_id == "KIVOTOS_BLUE":
		core_y = 1.16
		var plinth := CylinderMesh.new()
		plinth.top_radius = 0.12
		plinth.bottom_radius = 0.18
		plinth.height = 0.92
		plinth.material = _stand_mat
		_stand_mesh.mesh = plinth
		_stand_mesh.position = Vector3(0.0, 0.34, 0.0)

		var ring_plate := CylinderMesh.new()
		ring_plate.top_radius = 0.22
		ring_plate.bottom_radius = 0.20
		ring_plate.height = 0.06
		ring_plate.material = _stand_mat
		_cap_mesh.mesh = ring_plate
		_cap_mesh.position = Vector3(0.0, 0.82, 0.0)
		_cap_mesh.visible = true

		var holo_crystal := SphereMesh.new()
		holo_crystal.radius = 0.15
		holo_crystal.height = 0.42
		holo_crystal.radial_segments = 4
		holo_crystal.rings = 2
		_emitter_mesh.mesh = holo_crystal
		_emitter_mesh.position = Vector3(0.0, core_y, 0.0)
	else:
		core_y = 1.10
		var pole := CylinderMesh.new()
		pole.top_radius = 0.045
		pole.bottom_radius = 0.075
		pole.height = 1.12
		pole.material = _stand_mat
		_stand_mesh.mesh = pole
		_stand_mesh.position = Vector3(0.0, 0.44, 0.0)

		var roof := CylinderMesh.new()
		roof.top_radius = 0.03
		roof.bottom_radius = 0.22
		roof.height = 0.14
		roof.material = _stand_mat
		_cap_mesh.mesh = roof
		_cap_mesh.position = Vector3(0.0, 1.29, 0.0)
		_cap_mesh.visible = true

		var lantern_core := CylinderMesh.new()
		lantern_core.top_radius = 0.14
		lantern_core.bottom_radius = 0.12
		lantern_core.height = 0.26
		_emitter_mesh.mesh = lantern_core
		_emitter_mesh.position = Vector3(0.0, core_y, 0.0)

	if _halo_mesh != null:
		_halo_mesh.position = Vector3(0.0, core_y, 0.0)
		var h_size: float = float(cfg["halo_size"])
		_halo_mesh.scale = Vector3(h_size, h_size, 1.0)
	if _omni_light != null:
		_omni_light.position = Vector3(0.0, core_y + 0.05, 0.0)

func set_preset(new_preset_id: String) -> void:
	_ensure_nodes()
	var clean_id := new_preset_id.strip_edges().to_upper()
	if not PRESETS.has(clean_id):
		clean_id = "WARM_YELLOW"
	preset_id = clean_id
	_rebuild_geometry_for_preset()
	_refresh_visual_outputs()

func apply_state(tier: String, tod: String, enabled: bool = true) -> void:
	_ensure_nodes()
	var clean_tier := tier.strip_edges().to_upper()
	if clean_tier != "LOW" and clean_tier != "MEDIUM" and clean_tier != "HIGH":
		clean_tier = "HIGH"
	_current_tier = clean_tier
	_current_tod = tod.strip_edges().to_upper()
	if _current_tod.is_empty():
		_current_tod = "MORNING"
	_continuous_tod_mult = -1.0
	_enabled = enabled
	_refresh_visual_outputs()

func apply_continuous_state(tier: String, night_factor: float, enabled: bool = true) -> void:
	_ensure_nodes()
	var clean_tier := tier.strip_edges().to_upper()
	if clean_tier != "LOW" and clean_tier != "MEDIUM" and clean_tier != "HIGH":
		clean_tier = "HIGH"
	_current_tier = clean_tier
	_continuous_tod_mult = lerpf(0.38, 1.48, clampf(night_factor, 0.0, 1.0))
	_enabled = enabled
	_refresh_visual_outputs()

func step_animation(delta: float) -> void:
	_ensure_nodes()
	if delta > 0.0:
		_time_accum += delta
	_refresh_visual_outputs()

func _compute_pulse_multiplier(pulse_mode: String) -> float:
	if pulse_mode == "PULSE":
		return 0.78 + 0.34 * (sin(_time_accum * 2.4 + phase_offset) * 0.5 + 0.5)
	if pulse_mode == "BLINK":
		var raw: float = sin(_time_accum * 3.6 + phase_offset) * 0.5 + 0.5
		var s: float = clampf((raw - 0.15) / 0.70, 0.0, 1.0)
		s = s * s * (3.0 - 2.0 * s)
		return lerpf(0.32, 1.18, s)
	return 1.0

func _refresh_visual_outputs() -> void:
	var cfg: Dictionary = PRESETS.get(preset_id, PRESETS["WARM_YELLOW"]) as Dictionary
	var l_col: Color = cfg["light_color"] as Color
	var e_col: Color = cfg["emission_color"] as Color
	var base_e_energy: float = float(cfg["emission_energy"])
	var base_l_energy: float = float(cfg["light_energy"])
	var o_range: float = float(cfg["omni_range"])
	var pulse_mode: String = str(cfg["pulse_mode"])
	var tod_mult: float = _continuous_tod_mult if _continuous_tod_mult >= 0.0 else float(_TOD_ENERGY_MULT.get(_current_tod, 0.80))

	_last_pulse_mult = _compute_pulse_multiplier(pulse_mode) if _enabled else 0.0
	var halo_tier_mult: float = 1.15 if _current_tier == "LOW" else 1.0

	if _emitter_mat != null:
		_emitter_mat.albedo_color = e_col if _enabled else (e_col * 0.35)
		_emitter_mat.emission = e_col
		_emitter_mat.emission_energy_multiplier = (base_e_energy * tod_mult * _last_pulse_mult) if _enabled else 0.12

	if _halo_mat != null:
		_halo_mat.set_shader_parameter(&"halo_color", Color(e_col.r, e_col.g, e_col.b, 1.0))
		_halo_mat.set_shader_parameter(&"intensity", (0.95 * tod_mult * _last_pulse_mult * halo_tier_mult) if _enabled else 0.0)

	if typeof(_halo_mesh) == TYPE_OBJECT and is_instance_valid(_halo_mesh):
		_halo_mesh.visible = _enabled

	if typeof(_omni_light) == TYPE_OBJECT and is_instance_valid(_omni_light):
		_omni_light.shadow_enabled = false
		_omni_light.visible = _enabled
		_omni_light.light_color = l_col
		_omni_light.omni_range = o_range
		_omni_light.light_energy = (base_l_energy * tod_mult * _last_pulse_mult) if _enabled else 0.0

func get_omni_light() -> OmniLight3D:
	_ensure_nodes()
	return _omni_light

func get_halo_mesh() -> MeshInstance3D:
	_ensure_nodes()
	return _halo_mesh

func get_emitter_mesh() -> MeshInstance3D:
	_ensure_nodes()
	return _emitter_mesh

func get_preset() -> String:
	return preset_id

func is_fixture_enabled() -> bool:
	return _enabled

func get_pulse_multiplier() -> float:
	return _last_pulse_mult
