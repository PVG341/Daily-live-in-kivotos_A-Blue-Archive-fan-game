# scripts/hub/StylizedGrassField.gd
class_name StylizedGrassField
extends MultiMeshInstance3D

## Single-draw-call painterly TotK meadow grass field using shaders/stylized_grass.gdshader.
## Forces world-space upward normals and disables shadow casting so grass blends into terrain
## while cleanly receiving shadows cast by rocks, trees, buildings, and Chibi characters.

const GRASS_SHADER := preload("res://shaders/stylized_grass.gdshader")
const TOON_RAMP := preload("res://assets/shaders/totk_toon_ramp.tres")
const PAINTERLY_TEX_SIZE := 256
const PAINTERLY_BLUR_RADIUS := 4
const PAINTERLY_BLUR_PASSES := 3

static var _shared_painterly_field_tex: ImageTexture = null

@export var field_size: Vector2 = Vector2(28.0, 28.0)
@export var density_low: int = 300
@export var density_medium: int = 1500
@export var density_high: int = 4000
@export var tuft_height: float = 0.58
@export var scale_range: Vector2 = Vector2(0.84, 1.38)

@export var flow_direction: Vector2 = Vector2(1.0, 0.45)
@export var yaw_spread_rad: float = 2.0
@export var tilt_spread_rad: float = 0.0
@export var painterly_field_scale: float = 0.045
@export var hill_normal_strength: float = 0.84
@export var wind_band_color: Color = Color(0.19, 0.46, 0.27, 1.0)
@export var path_blend_color: Color = Color(0.50, 0.63, 0.36, 1.0)

@export var root_color: Color = Color(0.227, 0.431, 0.208, 1.0)
@export var tip_color: Color = Color(0.533, 0.769, 0.286, 1.0)
@export var macro_tint_color: Color = Color(0.72, 0.85, 0.32, 1.0)
@export var macro_variation_strength: float = 0.42
@export var shadow_color: Color = Color(0.46, 0.50, 0.74, 1.0)
@export var use_global_palette: bool = true

@export var exclusion_rects: Array[Rect2] = []
@export var min_spawn_y: float = -9999.0
@export var seed_value: int = 2026
@export var auto_sync_settings: bool = true

var height_sampler: Callable = Callable()
var exclusion_predicate: Callable = Callable()
var edge_mask_sampler: Callable = Callable()

var _grass_shader_mat: ShaderMaterial = null
var _plain_mat: StandardMaterial3D = null
var _current_tier: String = "HIGH"
var _current_cel_enabled: bool = true
var _current_fade_start: float = 34.0
var _current_fade_end: float = 65.0
var _placed_positions: PackedVector3Array = PackedVector3Array()
var _placed_height_scales: PackedFloat32Array = PackedFloat32Array()
var _placed_scales: PackedVector3Array = PackedVector3Array()
var _placed_custom_data: PackedColorArray = PackedColorArray()

static func get_shared_painterly_field_texture() -> ImageTexture:
	if _shared_painterly_field_tex != null:
		return _shared_painterly_field_tex

	var noise := FastNoiseLite.new()
	noise.seed = 20261210
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.52
	noise.frequency = 0.018
	noise.domain_warp_enabled = true
	noise.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
	noise.domain_warp_amplitude = 18.0
	noise.domain_warp_frequency = 0.025

	var src_img: Image = noise.get_seamless_image(PAINTERLY_TEX_SIZE, PAINTERLY_TEX_SIZE, false, false, 0.18)
	var total: int = PAINTERLY_TEX_SIZE * PAINTERLY_TEX_SIZE
	var q_arr := PackedFloat32Array()
	q_arr.resize(total)

	var is_l8: bool = src_img != null and src_img.get_format() == Image.FORMAT_L8
	var src_bytes: PackedByteArray = src_img.get_data() if is_l8 else PackedByteArray()

	for y in range(PAINTERLY_TEX_SIZE):
		var row_off: int = y * PAINTERLY_TEX_SIZE
		for x in range(PAINTERLY_TEX_SIZE):
			var idx: int = row_off + x
			var v: float = 0.5
			if is_l8:
				v = float(src_bytes[idx]) / 255.0
			elif src_img != null:
				v = src_img.get_pixel(x, y).r
			var v_c: float = smoothstep(0.18, 0.84, v)
			var scaled: float = v_c * 6.0
			var idx_step: float = floor(scaled)
			var frac: float = scaled - idx_step
			q_arr[idx] = clampf((idx_step + smoothstep(0.36, 0.64, frac)) / 6.0, 0.0, 1.0)

	# 3 passes of separable wrapped box-blur (radius 4) to derive smooth hill slopes from quantized brush height.
	var buf_a: PackedFloat32Array = q_arr.duplicate()
	var buf_b := PackedFloat32Array()
	buf_b.resize(total)
	var inv_k: float = 1.0 / float(PAINTERLY_BLUR_RADIUS * 2 + 1)
	var mask: int = PAINTERLY_TEX_SIZE - 1

	for _pass_idx in range(PAINTERLY_BLUR_PASSES):
		for y in range(PAINTERLY_TEX_SIZE):
			var row_off: int = y * PAINTERLY_TEX_SIZE
			var rsum: float = 0.0
			for k in range(-PAINTERLY_BLUR_RADIUS, PAINTERLY_BLUR_RADIUS + 1):
				rsum += buf_a[row_off + ((k + PAINTERLY_TEX_SIZE) & mask)]
			for x in range(PAINTERLY_TEX_SIZE):
				buf_b[row_off + x] = rsum * inv_k
				rsum += buf_a[row_off + ((x + PAINTERLY_BLUR_RADIUS + 1) & mask)]
				rsum -= buf_a[row_off + ((x - PAINTERLY_BLUR_RADIUS + PAINTERLY_TEX_SIZE) & mask)]

		for x in range(PAINTERLY_TEX_SIZE):
			var csum: float = 0.0
			for k in range(-PAINTERLY_BLUR_RADIUS, PAINTERLY_BLUR_RADIUS + 1):
				csum += buf_b[((k + PAINTERLY_TEX_SIZE) & mask) * PAINTERLY_TEX_SIZE + x]
			for y in range(PAINTERLY_TEX_SIZE):
				buf_a[y * PAINTERLY_TEX_SIZE + x] = csum * inv_k
				csum += buf_b[((y + PAINTERLY_BLUR_RADIUS + 1) & mask) * PAINTERLY_TEX_SIZE + x]
				csum -= buf_b[((y - PAINTERLY_BLUR_RADIUS + PAINTERLY_TEX_SIZE) & mask) * PAINTERLY_TEX_SIZE + x]

	var out_bytes := PackedByteArray()
	out_bytes.resize(total * 3)
	var slope_scale: float = 10.5

	for y in range(PAINTERLY_TEX_SIZE):
		var row_off: int = y * PAINTERLY_TEX_SIZE
		var y_up: int = ((y - 1 + PAINTERLY_TEX_SIZE) & mask) * PAINTERLY_TEX_SIZE
		var y_dn: int = ((y + 1) & mask) * PAINTERLY_TEX_SIZE
		for x in range(PAINTERLY_TEX_SIZE):
			var idx: int = row_off + x
			var h_left: float = buf_a[row_off + ((x - 1 + PAINTERLY_TEX_SIZE) & mask)]
			var h_right: float = buf_a[row_off + ((x + 1) & mask)]
			var h_up: float = buf_a[y_up + x]
			var h_down: float = buf_a[y_dn + x]
			var nx: float = (h_left - h_right) * slope_scale
			var nz: float = (h_up - h_down) * slope_scale
			var n := Vector3(nx, 1.0, nz).normalized()
			var byte_off: int = idx * 3
			out_bytes[byte_off] = clampi(int(round(q_arr[idx] * 255.0)), 0, 255)
			out_bytes[byte_off + 1] = clampi(int(round((n.x * 0.5 + 0.5) * 255.0)), 0, 255)
			out_bytes[byte_off + 2] = clampi(int(round((n.z * 0.5 + 0.5) * 255.0)), 0, 255)

	var out_img := Image.create_from_data(PAINTERLY_TEX_SIZE, PAINTERLY_TEX_SIZE, false, Image.FORMAT_RGB8, out_bytes)
	out_img.generate_mipmaps()
	_shared_painterly_field_tex = ImageTexture.create_from_image(out_img)
	return _shared_painterly_field_tex

func _ready() -> void:
	add_to_group(&"skip_cel_applier")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rebuild_field()
	apply_quality_tier("", true)
	if auto_sync_settings and is_inside_tree():
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and sm.has_signal(&"settings_changed") and not sm.is_connected(&"settings_changed", _on_settings_changed):
			sm.connect(&"settings_changed", _on_settings_changed)

func _exit_tree() -> void:
	var sm := get_node_or_null("/root/SettingsManager") if is_inside_tree() else null
	if sm != null and sm.has_signal(&"settings_changed") and sm.is_connected(&"settings_changed", _on_settings_changed):
		sm.disconnect(&"settings_changed", _on_settings_changed)
	if DisplayServer.get_name() == "headless":
		material_override = null

func _on_settings_changed() -> void:
	apply_quality_tier("", true)

func rebuild_field() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var max_count: int = maxi(1, maxi(density_high, maxi(density_medium, density_low)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _build_tuft_mesh()
	mm.instance_count = max_count

	var positions: Array[Vector2] = _generate_stratified_positions(max_count)
	_placed_positions.resize(max_count)
	_placed_height_scales.resize(max_count)
	_placed_scales.resize(max_count)
	_placed_custom_data.resize(max_count)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7919

	var flow_dir: Vector2 = flow_direction.normalized() if flow_direction.length_squared() > 0.0001 else Vector2(1.0, 0.0)
	var base_yaw: float = atan2(-flow_dir.y, flow_dir.x)
	var has_height: bool = height_sampler.is_valid()
	var has_edge: bool = edge_mask_sampler.is_valid()

	for i in range(max_count):
		var p2: Vector2 = positions[i % positions.size()] if not positions.is_empty() else Vector2.ZERO
		var y_pos: float = 0.0
		var terrain_n := Vector3.UP
		if has_height:
			y_pos = float(height_sampler.call(p2.x, p2.y))
			var hx0 := float(height_sampler.call(p2.x - 0.35, p2.y))
			var hx1 := float(height_sampler.call(p2.x + 0.35, p2.y))
			var hz0 := float(height_sampler.call(p2.x, p2.y - 0.35))
			var hz1 := float(height_sampler.call(p2.x, p2.y + 0.35))
			terrain_n = Vector3(hx0 - hx1, 0.70, hz0 - hz1).normalized()
		var pos3 := Vector3(p2.x, y_pos, p2.y)
		_placed_positions[i] = pos3

		var mask_val: float = clampf(float(edge_mask_sampler.call(p2.x, p2.y)), 0.0, 1.0) if has_edge else 1.0
		var edge_scale: float = smoothstep(0.08, 0.78, mask_val)
		var safe_edge: float = maxf(0.20, edge_scale)
		var edge_blend: float = 1.0 - smoothstep(0.08, 0.85, mask_val)
		_placed_height_scales[i] = safe_edge

		var yaw: float = base_yaw + rng.randf_range(-yaw_spread_rad * 0.5, yaw_spread_rad * 0.5)
		var sx: float = rng.randf_range(scale_range.x, scale_range.y) * safe_edge
		var sy: float = rng.randf_range(scale_range.x * 0.9, scale_range.y * 1.12) * safe_edge
		var sz: float = sx * rng.randf_range(0.88, 1.12)
		_placed_scales[i] = Vector3(sx, sy, sz)

		var up_n: Vector3 = Vector3.UP.lerp(terrain_n, 0.28).normalized()
		var rot_b := Basis(Quaternion(Vector3.UP, up_n)) * Basis(Vector3.UP, yaw)
		if tilt_spread_rad > 0.0001:
			var tilt_x: float = rng.randf_range(-tilt_spread_rad, tilt_spread_rad)
			var tilt_z: float = rng.randf_range(-tilt_spread_rad, tilt_spread_rad)
			rot_b = rot_b * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		var b := rot_b.scaled_local(Vector3(sx, sy, sz))
		mm.set_instance_transform(i, Transform3D(b, pos3))

		var cdata := Color(edge_blend, rng.randf(), terrain_n.x * 0.5 + 0.5, terrain_n.z * 0.5 + 0.5)
		_placed_custom_data[i] = cdata
		mm.set_instance_custom_data(i, cdata)

	multimesh = mm
	_apply_visibility_count(_current_tier)

func _generate_stratified_positions(target_count: int) -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var half_x: float = maxf(0.5, field_size.x * 0.5)
	var half_z: float = maxf(0.5, field_size.y * 0.5)

	var has_custom_excl: bool = exclusion_predicate.is_valid() or edge_mask_sampler.is_valid() or min_spawn_y > -9000.0 or not exclusion_rects.is_empty()
	var grid_mult: float = 2.15 if has_custom_excl else 1.45

	var candidates: Array[Vector2] = []
	var grid_n: int = maxi(8, int(ceil(sqrt(float(target_count) * grid_mult))))
	var step_x: float = (half_x * 2.0) / float(grid_n)
	var step_z: float = (half_z * 2.0) / float(grid_n)

	for gx in range(grid_n):
		for gz in range(grid_n):
			var px: float = -half_x + (float(gx) + rng.randf_range(0.08, 0.92)) * step_x
			var pz: float = -half_z + (float(gz) + rng.randf_range(0.08, 0.92)) * step_z
			if not _is_excluded(px, pz):
				candidates.append(Vector2(px, pz))

	var retries: int = 0
	var max_retries: int = target_count * (12 if has_custom_excl else 6)
	while candidates.size() < target_count and retries < max_retries:
		retries += 1
		var rx: float = rng.randf_range(-half_x, half_x)
		var rz: float = rng.randf_range(-half_z, half_z)
		if not _is_excluded(rx, rz):
			candidates.append(Vector2(rx, rz))

	# Deterministic Fisher-Yates shuffle so visible_instance_count subsets stay uniformly distributed.
	var n: int = candidates.size()
	for i in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2 = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	if candidates.size() > target_count:
		candidates.resize(target_count)
	return candidates

func _is_excluded(px: float, pz: float) -> bool:
	var pt := Vector2(px, pz)
	for rect in exclusion_rects:
		if rect.has_point(pt):
			return true
	if exclusion_predicate.is_valid() and bool(exclusion_predicate.call(px, pz)):
		return true
	if edge_mask_sampler.is_valid() and clampf(float(edge_mask_sampler.call(px, pz)), 0.0, 1.0) < 0.08:
		return true
	if min_spawn_y > -9000.0 and height_sampler.is_valid():
		if float(height_sampler.call(px, pz)) < min_spawn_y:
			return true
	return false

func _build_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 101

	# 3 wide tapered flow-aligned blades per tuft x 3 segments (15 tris/tuft); every normal points strictly Vector3.UP.
	var azimuth_deg: Array[float] = [-26.0, 0.0, 26.0]
	var twist_deg: Array[float] = [-34.0, 4.0, 38.0]
	var height_mults: Array[float] = [0.74, 0.94, 1.14]
	var t_levels: Array[float] = [0.0, 0.333333, 0.666667, 1.0]
	var w_mults: Array[float] = [0.78, 0.88, 0.46, 0.0]

	var blade_count: int = 3
	var segs: int = 3
	for b in range(blade_count):
		var lean_angle: float = deg_to_rad(azimuth_deg[b]) + rng.randf_range(-0.08, 0.08)
		var twist_rad: float = deg_to_rad(twist_deg[b]) + rng.randf_range(-0.08, 0.08)
		var base_center := Vector3(rng.randf_range(-0.035, 0.035), 0.0, (float(b) - 1.0) * 0.05 + rng.randf_range(-0.02, 0.02))
		var lean_dir := Vector3(cos(lean_angle), 0.0, sin(lean_angle))
		var right_dir := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, lean_angle + twist_rad)
		var blade_h: float = tuft_height * height_mults[b] * rng.randf_range(0.92, 1.08)
		var base_w: float = rng.randf_range(0.090, 0.118)
		var lean_amt: float = rng.randf_range(0.16, 0.26)

		for s in range(segs):
			var t0: float = t_levels[s]
			var t1: float = t_levels[s + 1]
			var w0: float = base_w * w_mults[s]
			var w1: float = base_w * w_mults[s + 1]

			var c0: Vector3 = Vector3(base_center.x, lerpf(-0.025, blade_h, t0), base_center.z) + lean_dir * (t0 * t0 * lean_amt)
			var c1: Vector3 = Vector3(base_center.x, lerpf(-0.025, blade_h, t1), base_center.z) + lean_dir * (t1 * t1 * lean_amt)

			var p0l: Vector3 = c0 - right_dir * w0
			var p0r: Vector3 = c0 + right_dir * w0
			var p1l: Vector3 = c1 - right_dir * w1
			var p1r: Vector3 = c1 + right_dir * w1
			var blade_col := Color(right_dir.x * 0.5 + 0.5, right_dir.z * 0.5 + 0.5, 1.0, 1.0)

			st.set_color(blade_col)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0, t0))
			st.add_vertex(p0l)
			st.set_color(blade_col)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(1.0, t0))
			st.add_vertex(p0r)
			st.set_color(blade_col)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5 if w1 <= 0.0005 else 1.0, t1))
			st.add_vertex(p1r)

			if w1 > 0.0005:
				st.set_color(blade_col)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.0, t0))
				st.add_vertex(p0l)
				st.set_color(blade_col)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(1.0, t1))
				st.add_vertex(p1r)
				st.set_color(blade_col)
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.0, t1))
				st.add_vertex(p1l)

	return st.commit()

func _ensure_materials() -> void:
	if _grass_shader_mat == null:
		_grass_shader_mat = ShaderMaterial.new()
		_grass_shader_mat.shader = GRASS_SHADER
		_grass_shader_mat.next_pass = null
	if _plain_mat == null:
		_plain_mat = StandardMaterial3D.new()
		_plain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_plain_mat.roughness = 0.85

func _resolve_tier(tier_override: String) -> String:
	var t := tier_override.strip_edges().to_upper()
	if t == "LOW" or t == "MEDIUM" or t == "HIGH":
		return t
	if is_inside_tree():
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and is_instance_valid(sm) and &"active_preset" in sm:
			var p := str(sm.get(&"active_preset")).strip_edges().to_upper()
			if p == "LOW" or p == "MEDIUM" or p == "HIGH":
				return p
	return "HIGH"

func _resolve_draw_distance(tier: String) -> float:
	if is_inside_tree():
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and is_instance_valid(sm) and &"current_draw_distance" in sm:
			return float(sm.get(&"current_draw_distance"))
	if tier == "LOW":
		return 70.0
	if tier == "MEDIUM":
		return 120.0
	return 180.0

func _apply_visibility_count(tier: String) -> void:
	if multimesh == null:
		return
	var target: int = density_high
	match tier:
		"LOW":
			target = density_low
		"MEDIUM":
			target = density_medium
		_:
			target = density_high
	multimesh.visible_instance_count = clampi(target, 0, multimesh.instance_count)

func apply_quality_tier(tier_override: String = "", cel_enabled: bool = true) -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tier := _resolve_tier(tier_override)
	var eff_cel: bool = cel_enabled
	if tier_override.is_empty() and is_inside_tree():
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and is_instance_valid(sm) and &"cel_shading_enabled" in sm:
			eff_cel = bool(sm.get(&"cel_shading_enabled"))

	var draw_dist: float = _resolve_draw_distance(tier)
	var fade_start: float = 34.0
	var fade_end: float = 65.0
	var wind_val: float = 0.10
	var fog_blend_val: float = 0.22
	var tier_boost: float = 1.0
	var wind_band_str: float = 0.28
	match tier:
		"LOW":
			fade_start = 14.0
			fade_end = 24.0
			wind_val = 0.0
			fog_blend_val = 0.0
			tier_boost = 1.32
			wind_band_str = 0.0
		"MEDIUM":
			fade_start = 24.0
			fade_end = maxf(28.0, minf(44.0, draw_dist * 0.45))
			wind_val = 0.05
			fog_blend_val = 0.0
			tier_boost = 1.15
			wind_band_str = 0.20
		_:
			fade_start = 34.0
			fade_end = maxf(38.0, minf(65.0, draw_dist * 0.65))
			wind_val = 0.10
			fog_blend_val = 0.22
			tier_boost = 1.0
			wind_band_str = 0.28

	_current_tier = tier
	_current_cel_enabled = eff_cel
	_current_fade_start = fade_start
	_current_fade_end = fade_end
	visibility_range_end = fade_end + 2.0

	_apply_visibility_count(tier)
	_ensure_materials()

	if not eff_cel:
		_plain_mat.albedo_color = root_color.lerp(tip_color, 0.45)
		material_override = _plain_mat
		return

	_grass_shader_mat.set_shader_parameter(&"root_color", root_color)
	_grass_shader_mat.set_shader_parameter(&"tip_color", tip_color)
	_grass_shader_mat.set_shader_parameter(&"macro_tint_color", macro_tint_color)
	_grass_shader_mat.set_shader_parameter(&"macro_variation_strength", macro_variation_strength)
	_grass_shader_mat.set_shader_parameter(&"macro_variation_scale", 0.14)
	_grass_shader_mat.set_shader_parameter(&"gradient_power", 0.88)
	_grass_shader_mat.set_shader_parameter(&"root_ao_strength", 0.16)
	_grass_shader_mat.set_shader_parameter(&"use_upward_normal", 1.0)
	_grass_shader_mat.set_shader_parameter(&"use_global_palette", 1.0 if use_global_palette else 0.0)
	_grass_shader_mat.set_shader_parameter(&"wind_strength", wind_val)
	_grass_shader_mat.set_shader_parameter(&"wind_speed", 1.75)
	_grass_shader_mat.set_shader_parameter(&"wind_direction", flow_direction)
	_grass_shader_mat.set_shader_parameter(&"fade_start", fade_start)
	_grass_shader_mat.set_shader_parameter(&"fade_end", fade_end)
	_grass_shader_mat.set_shader_parameter(&"shadow_color", shadow_color)
	_grass_shader_mat.set_shader_parameter(&"shadow_threshold", 0.45)
	_grass_shader_mat.set_shader_parameter(&"shadow_smoothness", 0.08)
	_grass_shader_mat.set_shader_parameter(&"use_ramp_texture", 1.0 if tier != "LOW" else 0.0)
	_grass_shader_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	_grass_shader_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.78 if tier != "LOW" else 0.45)
	_grass_shader_mat.set_shader_parameter(&"fog_blend", fog_blend_val)
	_grass_shader_mat.set_shader_parameter(&"fog_start", fade_start)
	_grass_shader_mat.set_shader_parameter(&"fog_end", 160.0)
	_grass_shader_mat.set_shader_parameter(&"painterly_field_tex", get_shared_painterly_field_texture())
	_grass_shader_mat.set_shader_parameter(&"use_painterly_field_tex", 1.0)
	_grass_shader_mat.set_shader_parameter(&"painterly_field_scale", painterly_field_scale)
	_grass_shader_mat.set_shader_parameter(&"hill_normal_strength", hill_normal_strength)
	_grass_shader_mat.set_shader_parameter(&"wind_band_color", wind_band_color)
	_grass_shader_mat.set_shader_parameter(&"wind_band_strength", wind_band_str)
	_grass_shader_mat.set_shader_parameter(&"path_blend_color", path_blend_color)
	_grass_shader_mat.set_shader_parameter(&"tier_width_boost", tier_boost)
	_grass_shader_mat.next_pass = null
	material_override = _grass_shader_mat

func get_fade_range() -> Vector2:
	return Vector2(_current_fade_start, _current_fade_end)

func get_grass_shader_material() -> ShaderMaterial:
	return _grass_shader_mat

func get_active_instance_count() -> int:
	if multimesh == null:
		return 0
	if multimesh.visible_instance_count >= 0:
		return multimesh.visible_instance_count
	return multimesh.instance_count

func get_placed_positions() -> PackedVector3Array:
	return _placed_positions

func get_placed_height_scales() -> PackedFloat32Array:
	return _placed_height_scales

func get_placed_scales() -> PackedVector3Array:
	return _placed_scales

func get_placed_custom_data() -> PackedColorArray:
	return _placed_custom_data
