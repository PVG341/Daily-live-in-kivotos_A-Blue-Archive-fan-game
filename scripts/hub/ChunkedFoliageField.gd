# scripts/hub/ChunkedFoliageField.gd
class_name ChunkedFoliageField
extends Node3D

## Reusable streaming chunked foliage field with Object Pooling, 3-tier Distance LOD,
## view-space blade widening vertex colors, and scrolling cloud shadow support.
## Supports built-in "MEADOW_GRASS" and "RICE_FIELD" presets.

const StylizedGrassFieldScript := preload("res://scripts/hub/StylizedGrassField.gd")
const GRASS_SHADER := preload("res://shaders/stylized_grass.gdshader")
const TOON_RAMP := preload("res://assets/shaders/totk_toon_ramp.tres")

const PRESET_MEADOW: String = "MEADOW_GRASS"
const PRESET_RICE: String = "RICE_FIELD"
const CLOUD_TEX_SIZE := 128
const LOD_HYSTERESIS := 1.5

static var _shared_cloud_shadow_tex: ImageTexture = null

@export var chunk_size: float = 12.0
@export var world_bounds: Rect2 = Rect2(-60.0, -60.0, 120.0, 120.0)
@export var max_chunks_per_frame: int = 2
@export var preset_id: String = PRESET_MEADOW
@export var flow_direction: Vector2 = Vector2(1.0, 0.45)
@export var yaw_spread_rad: float = 2.0
@export var tilt_spread_rad: float = 0.0
@export var painterly_field_scale: float = 0.045
@export var scale_range: Vector2 = Vector2(0.86, 1.28)
@export var min_spawn_y: float = -9999.0
@export var exclusion_rects: Array[Rect2] = []
@export var seed_value: int = 2026
@export var shadow_color: Color = Color(0.46, 0.50, 0.74, 1.0)
@export var use_global_palette: bool = true
@export var auto_sync_settings: bool = true

var height_sampler: Callable = Callable()
var exclusion_predicate: Callable = Callable()
var edge_mask_sampler: Callable = Callable()

var _preset_cfg: Dictionary = {}
var _lod_meshes: Array[ArrayMesh] = []
var _shader_mat: ShaderMaterial = null
var _plain_mat: StandardMaterial3D = null

var _current_tier: String = "HIGH"
var _current_cel_enabled: bool = true
var _cloud_shadow_strength: float = 0.0
var _last_cam_pos: Vector3 = Vector3.ZERO
var _has_cam_pos: bool = false

var _active_chunks: Dictionary = {} # Vector2i -> Dictionary
var _empty_chunks: Dictionary = {}  # Vector2i -> bool
var _pool: Array[MultiMeshInstance3D] = []

static func get_shared_cloud_shadow_texture() -> ImageTexture:
	if _shared_cloud_shadow_tex != null:
		return _shared_cloud_shadow_tex

	var noise := FastNoiseLite.new()
	noise.seed = 20261211
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.50
	noise.frequency = 0.024

	var img: Image = noise.get_seamless_image(CLOUD_TEX_SIZE, CLOUD_TEX_SIZE, false, false, 0.22)
	if img == null:
		var fallback := PackedByteArray()
		fallback.resize(CLOUD_TEX_SIZE * CLOUD_TEX_SIZE)
		fallback.fill(128)
		img = Image.create_from_data(CLOUD_TEX_SIZE, CLOUD_TEX_SIZE, false, Image.FORMAT_L8, fallback)
	img.generate_mipmaps()
	_shared_cloud_shadow_tex = ImageTexture.create_from_image(img)
	return _shared_cloud_shadow_tex

static func get_preset_config(preset_name: String) -> Dictionary:
	var key := preset_name.strip_edges().to_upper()
	if key == PRESET_RICE or key == "RICE":
		return {
			"id": PRESET_RICE,
			"tuft_height": 1.02,
			"base_w_min": 0.062,
			"base_w_max": 0.088,
			"lean_min": 0.28,
			"lean_max": 0.44,
			"tip_droop": 0.24,
			"root_color": Color(0.30, 0.46, 0.18, 1.0),
			"tip_color": Color(0.88, 0.73, 0.22, 1.0),
			"macro_tint_color": Color(0.96, 0.84, 0.34, 1.0),
			"wind_band_color": Color(0.62, 0.48, 0.16, 1.0),
			"blade_gradient_strength": 0.54,
			"static_lean_amount": 0.26,
			"wind_band_strength": 0.36,
			"hill_normal_strength": 0.76,
			"macro_variation_strength": 0.36,
			"path_blend_color": Color(0.64, 0.58, 0.30, 1.0),
		}
	return {
		"id": PRESET_MEADOW,
		"tuft_height": 0.56,
		"base_w_min": 0.095,
		"base_w_max": 0.125,
		"lean_min": 0.16,
		"lean_max": 0.25,
		"tip_droop": 0.0,
		"root_color": Color(0.22, 0.50, 0.28, 1.0),
		"tip_color": Color(0.50, 0.74, 0.28, 1.0),
		"macro_tint_color": Color(0.66, 0.82, 0.32, 1.0),
		"wind_band_color": Color(0.15, 0.42, 0.24, 1.0),
		"blade_gradient_strength": 0.22,
		"static_lean_amount": 0.18,
		"wind_band_strength": 0.28,
		"hill_normal_strength": 0.84,
		"macro_variation_strength": 0.34,
		"path_blend_color": Color(0.50, 0.63, 0.36, 1.0),
	}

func _ready() -> void:
	add_to_group(&"skip_cel_applier")
	_preset_cfg = get_preset_config(preset_id)
	preset_id = str(_preset_cfg["id"])
	_rebuild_lod_meshes()
	apply_quality_tier("", true)
	if auto_sync_settings and is_inside_tree():
		var sm := get_node_or_null("/root/SettingsManager")
		if typeof(sm) == TYPE_OBJECT and is_instance_valid(sm) and sm.has_signal(&"settings_changed"):
			if not sm.is_connected(&"settings_changed", _on_settings_changed):
				sm.connect(&"settings_changed", _on_settings_changed)
	if _has_cam_pos:
		update_camera_position(_last_cam_pos, true)

func _exit_tree() -> void:
	var sm := get_node_or_null("/root/SettingsManager") if is_inside_tree() else null
	if typeof(sm) == TYPE_OBJECT and is_instance_valid(sm) and sm.has_signal(&"settings_changed"):
		if sm.is_connected(&"settings_changed", _on_settings_changed):
			sm.disconnect(&"settings_changed", _on_settings_changed)
	if DisplayServer.get_name() == "headless":
		for key in _active_chunks.keys():
			var rec: Dictionary = _active_chunks[key]
			var mi: Variant = rec.get("node", null)
			if typeof(mi) == TYPE_OBJECT and is_instance_valid(mi) and mi is MultiMeshInstance3D:
				(mi as MultiMeshInstance3D).material_override = null
		for p_mi in _pool:
			if typeof(p_mi) == TYPE_OBJECT and is_instance_valid(p_mi):
				p_mi.material_override = null
	_active_chunks.clear()
	_empty_chunks.clear()
	_pool.clear()
	height_sampler = Callable()
	exclusion_predicate = Callable()
	edge_mask_sampler = Callable()

func _on_settings_changed() -> void:
	apply_quality_tier("", true)

func set_preset(new_preset_id: String, force_rebuild: bool = false) -> void:
	var cfg := get_preset_config(new_preset_id)
	var clean_id := str(cfg["id"])
	if not force_rebuild and clean_id == preset_id and not _lod_meshes.is_empty():
		return
	preset_id = clean_id
	_preset_cfg = cfg
	_rebuild_lod_meshes()
	_apply_material_uniforms()
	invalidate_all_chunks(true)

func get_preset() -> String:
	return preset_id

func set_cloud_shadow_strength(strength: float) -> void:
	_cloud_shadow_strength = clampf(strength, 0.0, 1.0)
	if _shader_mat != null:
		var eff: float = 0.0 if _current_tier == "LOW" else _cloud_shadow_strength
		_shader_mat.set_shader_parameter(&"cloud_shadow_tex", get_shared_cloud_shadow_texture())
		_shader_mat.set_shader_parameter(&"cloud_shadow_strength", eff)

func apply_quality_tier(tier_override: String = "", cel_enabled: bool = true) -> void:
	var tier := _resolve_tier(tier_override)
	var eff_cel: bool = cel_enabled
	if tier_override.is_empty() and is_inside_tree():
		var sm := get_node_or_null("/root/SettingsManager")
		if typeof(sm) == TYPE_OBJECT and is_instance_valid(sm) and &"cel_shading_enabled" in sm:
			eff_cel = bool(sm.get(&"cel_shading_enabled"))

	var tier_changed: bool = (tier != _current_tier)
	_current_tier = tier
	_current_cel_enabled = eff_cel

	if _preset_cfg.is_empty():
		_preset_cfg = get_preset_config(preset_id)
		preset_id = str(_preset_cfg["id"])
	if _lod_meshes.is_empty():
		_rebuild_lod_meshes()

	_ensure_materials()
	_apply_material_uniforms()

	var tier_cfg := _get_tier_params(_current_tier)
	var vis_end: float = float(tier_cfg["fade_end"]) + chunk_size * 0.85
	var active_mat: Material = _shader_mat if _current_cel_enabled else _plain_mat
	for key in _active_chunks.keys():
		var rec: Dictionary = _active_chunks[key]
		var mi: Variant = rec.get("node", null)
		if typeof(mi) == TYPE_OBJECT and is_instance_valid(mi) and mi is MultiMeshInstance3D:
			var mmi := mi as MultiMeshInstance3D
			mmi.material_override = active_mat
			mmi.visibility_range_end = vis_end
			mmi.layers = 2

	if tier_changed and _has_cam_pos:
		invalidate_all_chunks(true)
	elif _has_cam_pos and _active_chunks.is_empty():
		update_camera_position(_last_cam_pos, true)

func invalidate_all_chunks(repopulate_if_cam: bool = true) -> void:
	for key in _active_chunks.keys():
		var rec: Dictionary = _active_chunks[key]
		var mi: Variant = rec.get("node", null)
		if typeof(mi) == TYPE_OBJECT and is_instance_valid(mi) and mi is MultiMeshInstance3D:
			_release_chunk_node(mi as MultiMeshInstance3D)
	_active_chunks.clear()
	_empty_chunks.clear()
	if repopulate_if_cam and _has_cam_pos:
		update_camera_position(_last_cam_pos, true)

func update_camera_position(cam_pos: Vector3, instant: bool = false) -> void:
	_last_cam_pos = cam_pos
	_has_cam_pos = true

	if _preset_cfg.is_empty():
		_preset_cfg = get_preset_config(preset_id)
	if _lod_meshes.is_empty():
		_rebuild_lod_meshes()
	_ensure_materials()

	var tier_cfg := _get_tier_params(_current_tier)
	var c_size: float = maxf(2.0, chunk_size)
	var active_r: float = maxf(float(tier_cfg["active_radius"]), float(tier_cfg["fade_end"]) + c_size * 0.75)
	var reclaim_r: float = active_r + c_size * 0.75
	var reclaim_r_sq: float = reclaim_r * reclaim_r
	var active_r_sq: float = active_r * active_r

	# 1. Reclaim distant or out-of-bounds chunks cleanly into Object Pool (0 queue_free).
	var to_reclaim: Array[Vector2i] = []
	for key in _active_chunks.keys():
		var ck := key as Vector2i
		if not _is_chunk_in_world_bounds(ck, c_size):
			to_reclaim.append(ck)
			continue
		var center_xz := _chunk_center_xz(ck, c_size)
		var dx: float = center_xz.x - cam_pos.x
		var dz: float = center_xz.y - cam_pos.z
		if dx * dx + dz * dz > reclaim_r_sq:
			to_reclaim.append(ck)

	for ck in to_reclaim:
		var rec: Dictionary = _active_chunks[ck]
		var mi: Variant = rec.get("node", null)
		if typeof(mi) == TYPE_OBJECT and is_instance_valid(mi) and mi is MultiMeshInstance3D:
			_release_chunk_node(mi as MultiMeshInstance3D)
		_active_chunks.erase(ck)

	# 2. Scan candidate chunks in active radius ring.
	var span: int = int(ceil(active_r / c_size)) + 1
	var cam_cx: int = int(floor(cam_pos.x / c_size))
	var cam_cz: int = int(floor(cam_pos.z / c_size))
	var rebuild_queue: Array[Dictionary] = []

	for cx in range(cam_cx - span, cam_cx + span + 1):
		for cz in range(cam_cz - span, cam_cz + span + 1):
			var ck := Vector2i(cx, cz)
			if not _is_chunk_in_world_bounds(ck, c_size):
				continue
			var center_xz := _chunk_center_xz(ck, c_size)
			var dx: float = center_xz.x - cam_pos.x
			var dz: float = center_xz.y - cam_pos.z
			var dist_sq: float = dx * dx + dz * dz
			if dist_sq > active_r_sq:
				continue
			var edge_dist_sq: float = _chunk_edge_dist_sq(ck, c_size, cam_pos)
			var edge_dist: float = sqrt(edge_dist_sq)

			if _active_chunks.has(ck):
				var rec: Dictionary = _active_chunks[ck]
				var cur_lod: int = int(rec.get("lod", -1))
				var target_lod: int = _select_lod_for_dist(edge_dist, cur_lod, tier_cfg)
				if target_lod == cur_lod:
					continue
				var needed: int = _get_lod_instance_budget(target_lod, tier_cfg, c_size)
				var built_for: int = int(rec.get("built_for", 0))
				var max_built: int = int(rec.get("max_built", 0))
				if needed <= built_for and needed > 0:
					# O(1) instant LOD transition without allocating or repopulating instances.
					var mi_v: Variant = rec.get("node", null)
					if typeof(mi_v) == TYPE_OBJECT and is_instance_valid(mi_v) and mi_v is MultiMeshInstance3D:
						var mmi := mi_v as MultiMeshInstance3D
						if mmi.multimesh != null:
							mmi.multimesh.mesh = _lod_meshes[target_lod]
							mmi.multimesh.visible_instance_count = mini(max_built, needed)
							rec["lod"] = target_lod
							continue
				rebuild_queue.append({"key": ck, "lod": target_lod, "edge_dist_sq": edge_dist_sq})
			else:
				var fresh_lod: int = _select_lod_for_dist(edge_dist, -1, tier_cfg)
				var fresh_needed: int = _get_lod_instance_budget(fresh_lod, tier_cfg, c_size)
				if _empty_chunks.has(ck) and fresh_needed <= int(_empty_chunks[ck]):
					continue
				rebuild_queue.append({"key": ck, "lod": fresh_lod, "edge_dist_sq": edge_dist_sq})

	if rebuild_queue.is_empty():
		return

	rebuild_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["edge_dist_sq"]) < float(b["edge_dist_sq"])
	)

	var limit: int = rebuild_queue.size() if instant else maxi(1, max_chunks_per_frame)
	var built_now: int = 0
	var built_lod0: int = 0
	for item in rebuild_queue:
		if built_now >= limit:
			break
		var t_lod: int = int(item["lod"])
		if not instant and t_lod == 0 and built_lod0 >= 1 and float(item["edge_dist_sq"]) > 256.0:
			continue
		var ck := item["key"] as Vector2i
		_build_or_upgrade_chunk(ck, t_lod, tier_cfg, c_size)
		built_now += 1
		if t_lod == 0:
			built_lod0 += 1

func _is_chunk_in_world_bounds(ck: Vector2i, c_size: float) -> bool:
	if world_bounds.size.x <= 0.001 or world_bounds.size.y <= 0.001:
		return true
	var chunk_rect := Rect2(float(ck.x) * c_size, float(ck.y) * c_size, c_size, c_size)
	return world_bounds.intersects(chunk_rect)

func _chunk_center_xz(ck: Vector2i, c_size: float) -> Vector2:
	return Vector2((float(ck.x) + 0.5) * c_size, (float(ck.y) + 0.5) * c_size)

func _chunk_edge_dist_sq(ck: Vector2i, c_size: float, cam_pos: Vector3) -> float:
	var min_x: float = float(ck.x) * c_size
	var min_z: float = float(ck.y) * c_size
	var cx: float = clampf(cam_pos.x, min_x, min_x + c_size)
	var cz: float = clampf(cam_pos.z, min_z, min_z + c_size)
	var dx: float = cam_pos.x - cx
	var dz: float = cam_pos.z - cz
	return dx * dx + dz * dz

func _select_lod_for_dist(dist: float, cur_lod: int, tier_cfg: Dictionary) -> int:
	if _current_tier == "LOW":
		return 1
	var lod0_r: float = float(tier_cfg["lod0_radius"])
	var lod1_r: float = float(tier_cfg["lod1_radius"])
	var has_lod2: bool = (_current_tier == "HIGH")

	if cur_lod < 0:
		if dist < lod0_r:
			return 0
		if dist < lod1_r or not has_lod2:
			return 1
		return 2

	if cur_lod == 0:
		if dist < lod0_r + LOD_HYSTERESIS:
			return 0
		if dist < lod1_r or not has_lod2:
			return 1
		return 2

	if cur_lod == 1:
		if dist < maxf(0.0, lod0_r - LOD_HYSTERESIS):
			return 0
		if has_lod2 and dist >= lod1_r + LOD_HYSTERESIS:
			return 2
		return 1

	# cur_lod == 2
	if not has_lod2:
		return 1
	if dist < maxf(0.0, lod1_r - LOD_HYSTERESIS):
		if dist < maxf(0.0, lod0_r - LOD_HYSTERESIS):
			return 0
		return 1
	return 2

func _get_lod_instance_budget(lod: int, tier_cfg: Dictionary, c_size: float) -> int:
	var counts: Array = tier_cfg["lod_counts"]
	var base_cnt: int = int(counts[clampi(lod, 0, 2)])
	var area_scale: float = (c_size * c_size) / 144.0
	return maxi(0, int(round(float(base_cnt) * area_scale)))

func _acquire_chunk_node() -> MultiMeshInstance3D:
	while not _pool.is_empty():
		var pooled: Variant = _pool.pop_back()
		if typeof(pooled) == TYPE_OBJECT and is_instance_valid(pooled) and pooled is MultiMeshInstance3D:
			var mi := pooled as MultiMeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.layers = 2
			mi.visible = true
			return mi
	var fresh := MultiMeshInstance3D.new()
	fresh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fresh.layers = 2
	fresh.add_to_group(&"skip_cel_applier")
	add_child(fresh)
	return fresh

func _release_chunk_node(mi: MultiMeshInstance3D) -> void:
	if typeof(mi) != TYPE_OBJECT or not is_instance_valid(mi):
		return
	mi.visible = false
	if not _pool.has(mi):
		_pool.append(mi)

func _build_or_upgrade_chunk(ck: Vector2i, target_lod: int, tier_cfg: Dictionary, c_size: float) -> void:
	var needed: int = _get_lod_instance_budget(target_lod, tier_cfg, c_size)
	if needed <= 0:
		return
	var max_tier_budget: int = maxi(
		_get_lod_instance_budget(0, tier_cfg, c_size),
		maxi(_get_lod_instance_budget(1, tier_cfg, c_size), _get_lod_instance_budget(2, tier_cfg, c_size))
	)
	if max_tier_budget <= 0:
		max_tier_budget = needed

	var origin_x: float = float(ck.x) * c_size
	var origin_z: float = float(ck.y) * c_size
	var chunk_seed: int = seed_value + ck.x * 73856093 + ck.y * 19349663
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed

	var grid_n: int = maxi(4, int(ceil(sqrt(float(max_tier_budget)))))
	var step: float = c_size / float(grid_n)
	var candidates: Array[Vector2] = []
	var candidate_masks := PackedFloat32Array()
	var has_edge: bool = edge_mask_sampler.is_valid()
	var has_height: bool = height_sampler.is_valid()
	var has_rects: bool = not exclusion_rects.is_empty()
	var has_pred: bool = exclusion_predicate.is_valid()

	for gx in range(grid_n):
		for gz in range(grid_n):
			var wx: float = origin_x + (float(gx) + rng.randf_range(0.08, 0.92)) * step
			var wz: float = origin_z + (float(gz) + rng.randf_range(0.08, 0.92)) * step
			if world_bounds.size.x > 0.001 and world_bounds.size.y > 0.001:
				if not world_bounds.has_point(Vector2(wx, wz)):
					continue
			if has_rects:
				var rect_hit: bool = false
				var pt2 := Vector2(wx, wz)
				for rect in exclusion_rects:
					if rect.has_point(pt2):
						rect_hit = true
						break
				if rect_hit:
					continue
			if has_pred and bool(exclusion_predicate.call(wx, wz)):
				continue
			var m_val: float = 1.0
			if has_edge:
				m_val = clampf(float(edge_mask_sampler.call(wx, wz)), 0.0, 1.0)
				if m_val < 0.08:
					continue
			if min_spawn_y > -9000.0 and has_height:
				if float(height_sampler.call(wx, wz)) < min_spawn_y:
					continue
			candidates.append(Vector2(wx, wz))
			candidate_masks.append(m_val)

	var n_cand: int = candidates.size()
	if n_cand == 0:
		if _active_chunks.has(ck):
			var old_rec: Dictionary = _active_chunks[ck]
			var old_mi: Variant = old_rec.get("node", null)
			if typeof(old_mi) == TYPE_OBJECT and is_instance_valid(old_mi) and old_mi is MultiMeshInstance3D:
				_release_chunk_node(old_mi as MultiMeshInstance3D)
			_active_chunks.erase(ck)
		_empty_chunks[ck] = needed
		return

	for i in range(n_cand - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2 = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
		var tmp_m: float = candidate_masks[i]
		candidate_masks[i] = candidate_masks[j]
		candidate_masks[j] = tmp_m

	if n_cand > needed:
		candidates.resize(needed)
		candidate_masks.resize(needed)
		n_cand = needed

	# Pre-sample 17x17 local height LUT (with 1-cell border) so 2000+ tufts interpolate height/slope in O(1) without per-tuft Callable overhead.
	const H_SPAN := 14
	const H_DIM := 17
	var h_grid := PackedFloat32Array()
	var h_step: float = c_size / float(H_SPAN)
	var use_h_lut: bool = has_height and max_tier_budget > 280
	if use_h_lut:
		h_grid.resize(H_DIM * H_DIM)
		for gy in range(H_DIM):
			var sz_coord: float = origin_z + float(gy - 1) * h_step
			var row_o: int = gy * H_DIM
			for gx in range(H_DIM):
				var sx_coord: float = origin_x + float(gx - 1) * h_step
				h_grid[row_o + gx] = float(height_sampler.call(sx_coord, sz_coord))

	var mi: MultiMeshInstance3D = null
	if _active_chunks.has(ck):
		var existing_rec: Dictionary = _active_chunks[ck]
		var ex_v: Variant = existing_rec.get("node", null)
		if typeof(ex_v) == TYPE_OBJECT and is_instance_valid(ex_v) and ex_v is MultiMeshInstance3D:
			mi = ex_v as MultiMeshInstance3D
	if mi == null:
		mi = _acquire_chunk_node()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _lod_meshes[target_lod]
	mm.instance_count = n_cand

	var flow_dir: Vector2 = flow_direction.normalized() if flow_direction.length_squared() > 0.0001 else Vector2(1.0, 0.0)
	var base_yaw: float = atan2(-flow_dir.y, flow_dir.x)
	var min_y: float = 0.0
	var max_y: float = 0.0
	var sample_positions := PackedVector3Array()
	sample_positions.resize(n_cand)
	var sample_scales := PackedVector3Array()
	sample_scales.resize(n_cand)

	for i in range(n_cand):
		var p2: Vector2 = candidates[i]
		var y_pos: float = 0.0
		var terrain_n := Vector3.UP
		if use_h_lut:
			var fx: float = clampf((p2.x - origin_x) / h_step + 1.0, 1.0, float(H_DIM - 2))
			var fz: float = clampf((p2.y - origin_z) / h_step + 1.0, 1.0, float(H_DIM - 2))
			var ix: int = int(floor(fx))
			var iz: int = int(floor(fz))
			var tx: float = fx - float(ix)
			var tz: float = fz - float(iz)
			var r0: int = iz * H_DIM + ix
			var r1: int = (iz + 1) * H_DIM + ix
			var h00: float = h_grid[r0]
			var h10: float = h_grid[r0 + 1]
			var h01: float = h_grid[r1]
			var h11: float = h_grid[r1 + 1]
			y_pos = lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
			var slope_x: float = h_grid[r0 - 1] - h10
			var slope_z: float = h_grid[(iz - 1) * H_DIM + ix] - h01
			terrain_n = Vector3(slope_x, h_step * 2.0, slope_z).normalized()
		elif has_height:
			y_pos = float(height_sampler.call(p2.x, p2.y))
			var hx0 := float(height_sampler.call(p2.x - 0.35, p2.y))
			var hx1 := float(height_sampler.call(p2.x + 0.35, p2.y))
			var hz0 := float(height_sampler.call(p2.x, p2.y - 0.35))
			var hz1 := float(height_sampler.call(p2.x, p2.y + 0.35))
			terrain_n = Vector3(hx0 - hx1, 0.70, hz0 - hz1).normalized()
		if i == 0:
			min_y = y_pos
			max_y = y_pos
		else:
			min_y = minf(min_y, y_pos)
			max_y = maxf(max_y, y_pos)

		sample_positions[i] = Vector3(p2.x, y_pos, p2.y)
		var local_pos := Vector3(p2.x - origin_x, y_pos, p2.y - origin_z)

		var mask_val: float = candidate_masks[i]
		var edge_scale: float = smoothstep(0.08, 0.78, mask_val)
		var safe_edge: float = maxf(0.20, edge_scale)
		var edge_blend: float = 1.0 - smoothstep(0.08, 0.85, mask_val)

		var yaw: float = base_yaw + rng.randf_range(-yaw_spread_rad * 0.5, yaw_spread_rad * 0.5)
		var sx: float = rng.randf_range(scale_range.x, scale_range.y) * safe_edge
		var sy: float = rng.randf_range(scale_range.x * 0.9, scale_range.y * 1.12) * safe_edge
		var sz: float = sx * rng.randf_range(0.88, 1.12)
		sample_scales[i] = Vector3(sx, sy, sz)

		var up_n: Vector3 = Vector3.UP.lerp(terrain_n, 0.28).normalized()
		var rot_b := Basis(Quaternion(Vector3.UP, up_n)) * Basis(Vector3.UP, yaw)
		if tilt_spread_rad > 0.0001:
			var tilt_x: float = rng.randf_range(-tilt_spread_rad, tilt_spread_rad)
			var tilt_z: float = rng.randf_range(-tilt_spread_rad, tilt_spread_rad)
			rot_b = rot_b * Basis(Vector3.RIGHT, tilt_x) * Basis(Vector3.FORWARD, tilt_z)
		var b := rot_b.scaled_local(Vector3(sx, sy, sz))
		mm.set_instance_transform(i, Transform3D(b, local_pos))

		var tuft_rank: float = clampf(float(i) / float(maxi(1, max_tier_budget)), 0.0, 0.9999)
		var cdata := Color(edge_blend, tuft_rank, terrain_n.x * 0.5 + 0.5, terrain_n.z * 0.5 + 0.5)
		mm.set_instance_custom_data(i, cdata)

	mm.visible_instance_count = n_cand
	mi.position = Vector3(origin_x, 0.0, origin_z)
	mi.multimesh = mm
	var tuft_h: float = float(_preset_cfg.get("tuft_height", 0.56))
	mi.custom_aabb = AABB(
		Vector3(-0.6, min_y - 0.5, -0.6),
		Vector3(c_size + 1.2, (max_y - min_y) + tuft_h * 2.2 + 1.2, c_size + 1.2)
	)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	mi.visibility_range_end = float(tier_cfg["fade_end"]) + c_size * 0.85
	mi.material_override = _shader_mat if _current_cel_enabled else _plain_mat
	mi.visible = true

	_active_chunks[ck] = {
		"node": mi,
		"lod": target_lod,
		"built_for": needed,
		"max_built": n_cand,
		"sample_pos": sample_positions,
		"sample_scales": sample_scales,
	}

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

func _emit_blade_segments(
	st: SurfaceTool,
	base_center: Vector3,
	lean_dir: Vector3,
	right_dir: Vector3,
	blade_h: float,
	base_w: float,
	lean_amt: float,
	tip_droop: float,
	t_levels: PackedFloat32Array,
	w_mults: PackedFloat32Array,
	y_mults: PackedFloat32Array = PackedFloat32Array()
) -> void:
	var blade_col := Color(right_dir.x * 0.5 + 0.5, right_dir.z * 0.5 + 0.5, 1.0, 1.0)
	var segs: int = t_levels.size() - 1
	var use_custom_y: bool = (y_mults.size() == t_levels.size())

	for s in range(segs):
		var t0: float = t_levels[s]
		var t1: float = t_levels[s + 1]
		var w0: float = base_w * w_mults[s]
		var w1: float = base_w * w_mults[s + 1]

		var y0: float = (-0.025 if s == 0 else y_mults[s] * blade_h) if use_custom_y else lerpf(-0.025, blade_h, t0)
		var y1: float = (y_mults[s + 1] * blade_h) if use_custom_y else lerpf(-0.025, blade_h, t1)

		var reach0: float = (t0 * t0) * lean_amt + (tip_droop * clampf((t0 - 0.5) / 0.5, 0.0, 1.0) * 0.55 if tip_droop > 0.001 else 0.0)
		var reach1: float = (t1 * t1) * lean_amt + (tip_droop * clampf((t1 - 0.5) / 0.5, 0.0, 1.0) * 0.55 if tip_droop > 0.001 else 0.0)

		var c0 := Vector3(base_center.x, y0, base_center.z) + lean_dir * reach0
		var c1 := Vector3(base_center.x, y1, base_center.z) + lean_dir * reach1

		var p0l: Vector3 = c0 - right_dir * w0
		var p0r: Vector3 = c0 + right_dir * w0
		var p1l: Vector3 = c1 - right_dir * w1
		var p1r: Vector3 = c1 + right_dir * w1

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

func _rebuild_lod_meshes() -> void:
	if _preset_cfg.is_empty():
		_preset_cfg = get_preset_config(preset_id)
	var tuft_h: float = float(_preset_cfg["tuft_height"])
	var w_min: float = float(_preset_cfg["base_w_min"])
	var w_max: float = float(_preset_cfg["base_w_max"])
	var l_min: float = float(_preset_cfg["lean_min"])
	var l_max: float = float(_preset_cfg["lean_max"])
	var tip_droop: float = float(_preset_cfg["tip_droop"])
	var is_rice: bool = (tip_droop > 0.001)

	# LOD0: 3 blades x 3 segments (15 tris/tuft)
	var st0 := SurfaceTool.new()
	st0.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng0 := RandomNumberGenerator.new()
	rng0.seed = seed_value + 101
	var az0: Array[float] = [-26.0, 0.0, 26.0]
	var tw0: Array[float] = [-34.0, 4.0, 38.0]
	var hm0: Array[float] = [0.74, 0.94, 1.14]
	var t0 := PackedFloat32Array([0.0, 0.333333, 0.666667, 1.0])
	var wm0 := PackedFloat32Array([0.78, 0.88, 0.46, 0.0])
	var ym0 := PackedFloat32Array()
	if is_rice:
		t0 = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
		wm0 = PackedFloat32Array([0.75, 0.82, 1.24, 0.0])
		ym0 = PackedFloat32Array([0.0, 0.42, 0.90, 0.90 - tip_droop * 0.95])

	for b in range(3):
		var la: float = deg_to_rad(az0[b]) + rng0.randf_range(-0.08, 0.08)
		var tr: float = deg_to_rad(tw0[b]) + rng0.randf_range(-0.08, 0.08)
		var bc := Vector3(rng0.randf_range(-0.035, 0.035), 0.0, (float(b) - 1.0) * 0.05 + rng0.randf_range(-0.02, 0.02))
		var ld := Vector3(cos(la), 0.0, sin(la))
		var rd := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, la + tr)
		var bh: float = tuft_h * hm0[b] * rng0.randf_range(0.92, 1.08)
		var bw: float = rng0.randf_range(w_min, w_max)
		var lm: float = rng0.randf_range(l_min, l_max)
		_emit_blade_segments(st0, bc, ld, rd, bh, bw, lm, tip_droop, t0, wm0, ym0)
	var mesh0: ArrayMesh = st0.commit()

	# LOD1: 2 blades x 2 segments (6 tris/tuft), 1.16x width compensation matching LOD0 silhouette
	var st1 := SurfaceTool.new()
	st1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = seed_value + 202
	var az1: Array[float] = [-22.0, 22.0]
	var tw1: Array[float] = [-30.0, 34.0]
	var hm1: Array[float] = [0.84, 1.10]
	var t1 := PackedFloat32Array([0.0, 0.48, 1.0])
	var wm1 := PackedFloat32Array([0.80, 0.68, 0.0])
	var ym1 := PackedFloat32Array()
	if is_rice:
		t1 = PackedFloat32Array([0.0, 0.62, 1.0])
		wm1 = PackedFloat32Array([0.78, 1.16, 0.0])
		ym1 = PackedFloat32Array([0.0, 0.88, 0.88 - tip_droop * 0.90])

	for b in range(2):
		var la: float = deg_to_rad(az1[b]) + rng1.randf_range(-0.06, 0.06)
		var tr: float = deg_to_rad(tw1[b])
		var bc := Vector3(0.0, 0.0, (float(b) - 0.5) * 0.06)
		var ld := Vector3(cos(la), 0.0, sin(la))
		var rd := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, la + tr)
		var bh: float = tuft_h * hm1[b]
		var bw: float = lerpf(w_min, w_max, 0.55) * 1.16
		var lm: float = lerpf(l_min, l_max, 0.5)
		_emit_blade_segments(st1, bc, ld, rd, bh, bw, lm, tip_droop, t1, wm1, ym1)
	var mesh1: ArrayMesh = st1.commit()

	# LOD2: 1 broad tapered strip (2 tris/tuft), 1.75x width compensation for far horizon band
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t2 := PackedFloat32Array([0.0, 1.0])
	var wm2 := PackedFloat32Array([1.0, 0.36])
	var ym2 := PackedFloat32Array()
	if is_rice:
		ym2 = PackedFloat32Array([0.0, 0.86])
	var ld2 := Vector3(1.0, 0.0, 0.0)
	var rd2 := Vector3(0.0, 0.0, 1.0)
	var bw2: float = lerpf(w_min, w_max, 0.7) * 1.75
	_emit_blade_segments(st2, Vector3.ZERO, ld2, rd2, tuft_h * 0.95, bw2, lerpf(l_min, l_max, 0.4), tip_droop * 0.4, t2, wm2, ym2)
	var mesh2: ArrayMesh = st2.commit()

	_lod_meshes.clear()
	_lod_meshes.append(mesh0)
	_lod_meshes.append(mesh1)
	_lod_meshes.append(mesh2)

func _ensure_materials() -> void:
	if _shader_mat == null:
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = GRASS_SHADER
		_shader_mat.next_pass = null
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
		if typeof(sm) == TYPE_OBJECT and is_instance_valid(sm) and &"active_preset" in sm:
			var p := str(sm.get(&"active_preset")).strip_edges().to_upper()
			if p == "LOW" or p == "MEDIUM" or p == "HIGH":
				return p
	return "HIGH"

func _get_tier_params(tier: String) -> Dictionary:
	var pad: float = maxf(2.0, chunk_size) * 0.75
	match tier:
		"LOW":
			return {
				"active_radius": maxf(27.0, 18.0 + pad),
				"lod0_radius": -1.0,
				"lod1_radius": maxf(27.0, 18.0 + pad),
				"lod2_radius": -1.0,
				"lod_counts": [0, 648, 0],
				"tier_width_boost": 1.32,
				"fade_start": 13.0,
				"fade_end": 18.0,
				"lod0_fade_radius": 12.0,
				"lod1_fade_radius": 18.0,
				"lod1_rank_cutoff": 1.0,
				"lod2_rank_cutoff": 1.0,
				"wind": 0.0,
				"fog_blend": 0.0,
				"use_ramp": 0.0,
				"shadow_atten": 0.45,
				"wind_band_mult": 0.0,
				"cloud_allowed": false,
			}
		"MEDIUM":
			return {
				"active_radius": maxf(47.0, 38.0 + pad),
				"lod0_radius": 19.5,
				"lod1_radius": maxf(47.0, 38.0 + pad),
				"lod2_radius": -1.0,
				"lod_counts": [1584, 648, 0],
				"tier_width_boost": 1.15,
				"fade_start": 29.0,
				"fade_end": 38.0,
				"lod0_fade_radius": 11.5,
				"lod1_fade_radius": 38.0,
				"lod1_rank_cutoff": 648.0 / 1584.0,
				"lod2_rank_cutoff": 648.0 / 1584.0,
				"wind": 0.05,
				"fog_blend": 0.0,
				"use_ramp": 1.0,
				"shadow_atten": 0.78,
				"wind_band_mult": 0.72,
				"cloud_allowed": true,
			}
		_:
			return {
				"active_radius": maxf(69.0, 60.0 + pad),
				"lod0_radius": 20.5,
				"lod1_radius": 38.0,
				"lod2_radius": maxf(69.0, 60.0 + pad),
				"lod_counts": [2160, 864, 360],
				"tier_width_boost": 1.0,
				"fade_start": 48.0,
				"fade_end": 60.0,
				"lod0_fade_radius": 12.5,
				"lod1_fade_radius": 29.0,
				"lod1_rank_cutoff": 864.0 / 2160.0,
				"lod2_rank_cutoff": 360.0 / 2160.0,
				"wind": 0.10,
				"fog_blend": 0.22,
				"use_ramp": 1.0,
				"shadow_atten": 0.78,
				"wind_band_mult": 1.0,
				"cloud_allowed": true,
			}

func _apply_material_uniforms() -> void:
	_ensure_materials()
	if _preset_cfg.is_empty():
		_preset_cfg = get_preset_config(preset_id)

	var root_col := _preset_cfg["root_color"] as Color
	var tip_col := _preset_cfg["tip_color"] as Color
	var macro_col := _preset_cfg["macro_tint_color"] as Color
	var band_col := _preset_cfg["wind_band_color"] as Color
	var path_col := _preset_cfg["path_blend_color"] as Color

	if not _current_cel_enabled:
		_plain_mat.albedo_color = root_col.lerp(tip_col, 0.5)
		return

	var tier_cfg := _get_tier_params(_current_tier)
	var wind_band_str: float = float(_preset_cfg["wind_band_strength"]) * float(tier_cfg["wind_band_mult"])
	var eff_cloud: float = _cloud_shadow_strength if bool(tier_cfg["cloud_allowed"]) else 0.0

	_shader_mat.set_shader_parameter(&"root_color", root_col)
	_shader_mat.set_shader_parameter(&"tip_color", tip_col)
	_shader_mat.set_shader_parameter(&"macro_tint_color", macro_col)
	_shader_mat.set_shader_parameter(&"macro_variation_strength", float(_preset_cfg["macro_variation_strength"]))
	_shader_mat.set_shader_parameter(&"macro_variation_scale", 0.14)
	_shader_mat.set_shader_parameter(&"gradient_power", 0.88)
	_shader_mat.set_shader_parameter(&"root_ao_strength", 0.16)
	_shader_mat.set_shader_parameter(&"use_upward_normal", 1.0)
	_shader_mat.set_shader_parameter(&"use_global_palette", 1.0 if use_global_palette else 0.0)
	_shader_mat.set_shader_parameter(&"wind_strength", float(tier_cfg["wind"]))
	_shader_mat.set_shader_parameter(&"wind_speed", 1.75)
	_shader_mat.set_shader_parameter(&"wind_direction", flow_direction)
	_shader_mat.set_shader_parameter(&"fade_start", float(tier_cfg["fade_start"]))
	_shader_mat.set_shader_parameter(&"fade_end", float(tier_cfg["fade_end"]))
	_shader_mat.set_shader_parameter(&"shadow_color", shadow_color)
	_shader_mat.set_shader_parameter(&"shadow_threshold", 0.45)
	_shader_mat.set_shader_parameter(&"shadow_smoothness", 0.08)
	_shader_mat.set_shader_parameter(&"use_ramp_texture", float(tier_cfg["use_ramp"]))
	_shader_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	_shader_mat.set_shader_parameter(&"shadow_attenuation_weight", float(tier_cfg["shadow_atten"]))
	_shader_mat.set_shader_parameter(&"fog_blend", float(tier_cfg["fog_blend"]))
	_shader_mat.set_shader_parameter(&"fog_start", float(tier_cfg["fade_start"]))
	_shader_mat.set_shader_parameter(&"fog_end", 160.0)
	_shader_mat.set_shader_parameter(&"painterly_field_tex", StylizedGrassFieldScript.get_shared_painterly_field_texture())
	_shader_mat.set_shader_parameter(&"use_painterly_field_tex", 1.0)
	_shader_mat.set_shader_parameter(&"painterly_field_scale", painterly_field_scale)
	_shader_mat.set_shader_parameter(&"hill_normal_strength", float(_preset_cfg["hill_normal_strength"]))
	_shader_mat.set_shader_parameter(&"wind_band_color", band_col)
	_shader_mat.set_shader_parameter(&"wind_band_strength", wind_band_str)
	_shader_mat.set_shader_parameter(&"path_blend_color", path_col)
	_shader_mat.set_shader_parameter(&"blade_gradient_strength", float(_preset_cfg["blade_gradient_strength"]))
	_shader_mat.set_shader_parameter(&"static_lean_amount", float(_preset_cfg["static_lean_amount"]))
	_shader_mat.set_shader_parameter(&"tier_width_boost", float(tier_cfg["tier_width_boost"]))
	_shader_mat.set_shader_parameter(&"view_widen_amount", 0.048)
	_shader_mat.set_shader_parameter(&"cloud_shadow_tex", get_shared_cloud_shadow_texture())
	_shader_mat.set_shader_parameter(&"cloud_shadow_strength", eff_cloud)
	_shader_mat.set_shader_parameter(&"lod_fade_enable", 1.0)
	_shader_mat.set_shader_parameter(&"lod0_fade_radius", float(tier_cfg["lod0_fade_radius"]))
	_shader_mat.set_shader_parameter(&"lod1_fade_radius", float(tier_cfg["lod1_fade_radius"]))
	_shader_mat.set_shader_parameter(&"lod1_rank_cutoff", float(tier_cfg["lod1_rank_cutoff"]))
	_shader_mat.set_shader_parameter(&"lod2_rank_cutoff", float(tier_cfg["lod2_rank_cutoff"]))
	_shader_mat.next_pass = null

func get_active_chunk_count() -> int:
	return _active_chunks.size()

func get_pool_size() -> int:
	return _pool.size()

func get_active_instance_count() -> int:
	var total: int = 0
	for key in _active_chunks.keys():
		var rec: Dictionary = _active_chunks[key]
		var mi: Variant = rec.get("node", null)
		if typeof(mi) == TYPE_OBJECT and is_instance_valid(mi) and mi is MultiMeshInstance3D:
			var mmi := mi as MultiMeshInstance3D
			if mmi.visible and mmi.multimesh != null:
				if mmi.multimesh.visible_instance_count >= 0:
					total += mmi.multimesh.visible_instance_count
				else:
					total += mmi.multimesh.instance_count
	return total

func get_lod_chunk_counts() -> Dictionary:
	var counts := {0: 0, 1: 0, 2: 0}
	for key in _active_chunks.keys():
		var rec: Dictionary = _active_chunks[key]
		var l: int = int(rec.get("lod", -1))
		if counts.has(l):
			counts[l] = int(counts[l]) + 1
	return counts

func get_shader_material() -> ShaderMaterial:
	return _shader_mat

func get_lod_mesh(lod_index: int) -> ArrayMesh:
	if lod_index < 0 or lod_index >= _lod_meshes.size():
		return null
	return _lod_meshes[lod_index]

func get_all_placed_samples() -> Dictionary:
	var positions := PackedVector3Array()
	var scales := PackedVector3Array()
	for key in _active_chunks.keys():
		var rec: Dictionary = _active_chunks[key]
		var sp: PackedVector3Array = rec.get("sample_pos", PackedVector3Array())
		var ss: PackedVector3Array = rec.get("sample_scales", PackedVector3Array())
		positions.append_array(sp)
		scales.append_array(ss)
	return {"positions": positions, "scales": scales}

func get_chunk_placed_positions(ck: Vector2i) -> PackedVector3Array:
	if not _active_chunks.has(ck):
		return PackedVector3Array()
	var rec: Dictionary = _active_chunks[ck]
	var full: PackedVector3Array = rec.get("sample_pos", PackedVector3Array())
	var vis: int = full.size()
	var mi: Variant = rec.get("node", null)
	if typeof(mi) == TYPE_OBJECT and is_instance_valid(mi) and mi is MultiMeshInstance3D:
		var mmi := mi as MultiMeshInstance3D
		if mmi.multimesh != null and mmi.multimesh.visible_instance_count >= 0:
			vis = mini(vis, mmi.multimesh.visible_instance_count)
	if vis < full.size():
		var sliced := full.duplicate()
		sliced.resize(vis)
		return sliced
	return full

func get_tier_radii(tier_override: String = "") -> Dictionary:
	var tier := _current_tier if tier_override.is_empty() else _resolve_tier(tier_override)
	var cfg := _get_tier_params(tier)
	return {
		"active_radius": float(cfg["active_radius"]),
		"fade_start": float(cfg["fade_start"]),
		"fade_end": float(cfg["fade_end"]),
		"lod0_radius": float(cfg["lod0_radius"]),
		"lod1_radius": float(cfg["lod1_radius"]),
		"lod0_fade_radius": float(cfg["lod0_fade_radius"]),
		"lod1_fade_radius": float(cfg["lod1_fade_radius"]),
	}
