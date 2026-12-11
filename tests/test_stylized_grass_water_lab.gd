# tests/test_stylized_grass_water_lab.gd
extends SceneTree

const HubLightingControllerScript := preload("res://scripts/hub/HubLightingController.gd")
const CelApplierScript := preload("res://scripts/core/CelShadingApplier.gd")
const GrassFieldScript := preload("res://scripts/hub/StylizedGrassField.gd")
const ChunkedFoliageScript := preload("res://scripts/hub/ChunkedFoliageField.gd")
const UnderwaterVolumeScript := preload("res://scripts/hub/UnderwaterVolume.gd")
const StylizedLightFixtureScript := preload("res://scripts/hub/StylizedLightFixture.gd")
const PreviewStageScene := preload("res://scenes/tools/shader_preview_stage.tscn")

var _failed: int = 0
var _ran: bool = false

func check(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: ", msg)
		_failed += 1

func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for ch in node.get_children():
		var found := _find_first_mesh_instance(ch)
		if found != null:
			return found
	return null

func _find_all_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for ch in node.get_children():
		_find_all_mesh_instances(ch, out)

func _cleanup_node(node: Node) -> void:
	if node != null and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false

func _run_all() -> void:
	await process_frame
	var baseline_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# ------------------------------------------------------------------
	# 1. [shader_globals] registration in project.godot / ProjectSettings
	# ------------------------------------------------------------------
	var globals_list := RenderingServer.global_shader_parameter_get_list()
	var gmap: Dictionary = {}
	for g in globals_list:
		gmap[str(g)] = true
	for req_global in ["global_shadow_color", "global_fog_color", "global_warm_light_color", "global_wind_strength"]:
		check(ProjectSettings.has_setting("shader_globals/" + req_global), "Missing project.godot shader_globals/%s" % req_global)
		if not gmap.is_empty():
			check(gmap.has(req_global), "Missing RenderingServer global uniform: %s" % req_global)

	# ------------------------------------------------------------------
	# 2. HubLightingController updates all 4 global uniforms, DAWN & tier wind lock
	# ------------------------------------------------------------------
	var light_ctrl := HubLightingControllerScript.new()
	root.add_child(light_ctrl)
	await process_frame

	for req_tod in ["DAWN", "MORNING", "AFTERNOON", "EVENING", "NIGHT"]:
		check(HubLightingControllerScript.LIGHTING_PRESETS.has(req_tod), "HubLightingController.LIGHTING_PRESETS missing %s" % req_tod)

	light_ctrl.call(&"set_quality_tier", "HIGH", true)
	var shadows_by_tod: Dictionary = {}
	var fogs_by_tod: Dictionary = {}
	var warm_by_tod: Dictionary = {}
	for tod in ["DAWN", "MORNING", "AFTERNOON", "EVENING", "NIGHT"]:
		light_ctrl.apply_time_of_day(tod, true)
		var pal: Dictionary = light_ctrl.call(&"get_active_global_palette")
		var g_sh := pal.get("shadow_color", Color.BLACK) as Color
		var g_fog := pal.get("fog_color", Color.BLACK) as Color
		var g_warm := pal.get("warm_light_color", Color.BLACK) as Color
		var g_wind: float = float(pal.get("wind_strength", 0.0))
		var rs_sh: Variant = RenderingServer.global_shader_parameter_get(&"global_shadow_color")
		if rs_sh is Color:
			check((rs_sh as Color).is_equal_approx(g_sh), "RenderingServer global_shadow_color must match controller")
		shadows_by_tod[tod] = g_sh
		fogs_by_tod[tod] = g_fog
		warm_by_tod[tod] = g_warm
		check(g_wind > 0.04, "HIGH global_wind_strength must stay positive in %s" % tod)

	check(not (shadows_by_tod["MORNING"] as Color).is_equal_approx(shadows_by_tod["EVENING"] as Color), "MORNING vs EVENING global_shadow_color must differ")
	check(not (shadows_by_tod["EVENING"] as Color).is_equal_approx(shadows_by_tod["NIGHT"] as Color), "EVENING vs NIGHT global_shadow_color must differ")
	check(not (fogs_by_tod["MORNING"] as Color).is_equal_approx(fogs_by_tod["NIGHT"] as Color), "MORNING vs NIGHT global_fog_color must differ")
	check(not (warm_by_tod["MORNING"] as Color).is_equal_approx(warm_by_tod["NIGHT"] as Color), "MORNING vs NIGHT global_warm_light_color must differ")
	check(not (shadows_by_tod["DAWN"] as Color).is_equal_approx(shadows_by_tod["MORNING"] as Color) and not (shadows_by_tod["DAWN"] as Color).is_equal_approx(shadows_by_tod["EVENING"] as Color), "DAWN global_shadow_color must differ from MORNING and EVENING")
	check(not (fogs_by_tod["DAWN"] as Color).is_equal_approx(fogs_by_tod["MORNING"] as Color) and not (fogs_by_tod["DAWN"] as Color).is_equal_approx(fogs_by_tod["EVENING"] as Color), "DAWN global_fog_color must differ from MORNING and EVENING")
	check(not (warm_by_tod["DAWN"] as Color).is_equal_approx(warm_by_tod["MORNING"] as Color) and not (warm_by_tod["DAWN"] as Color).is_equal_approx(warm_by_tod["EVENING"] as Color), "DAWN global_warm_light_color must differ from MORNING and EVENING")

	# LOW tier must clamp global_wind_strength == 0.0 across TOD switches including DAWN
	light_ctrl.call(&"set_quality_tier", "LOW", true)
	check(is_equal_approx(float((light_ctrl.call(&"get_active_global_palette") as Dictionary).get("wind_strength", -1.0)), 0.0), "LOW wind must be 0.0")
	for lock_tod in ["DAWN", "EVENING", "AFTERNOON"]:
		light_ctrl.apply_time_of_day(lock_tod, true)
		check(is_equal_approx(float((light_ctrl.call(&"get_active_global_palette") as Dictionary).get("wind_strength", -1.0)), 0.0), "LOW wind must remain 0.0 after switching to %s" % lock_tod)
	light_ctrl.call(&"set_quality_tier", "HIGH", true)
	light_ctrl.apply_time_of_day("MORNING", true)
	_cleanup_node(light_ctrl)

	# ------------------------------------------------------------------
	# 3. CelShadingApplier skips ShaderMaterial, skip_cel_applier, isolates prod
	# ------------------------------------------------------------------
	var guard_root := Node3D.new()
	root.add_child(guard_root)

	var custom_mi := MeshInstance3D.new()
	var custom_box := BoxMesh.new()
	var custom_shader_mat := ShaderMaterial.new()
	custom_shader_mat.shader = preload("res://shaders/stylized_sand.gdshader")
	custom_box.material = custom_shader_mat
	custom_mi.mesh = custom_box
	guard_root.add_child(custom_mi)

	var tagged_mi := MeshInstance3D.new()
	var tagged_box := BoxMesh.new()
	var tagged_std := StandardMaterial3D.new()
	tagged_box.material = tagged_std
	tagged_mi.mesh = tagged_box
	tagged_mi.add_to_group(&"skip_cel_applier")
	guard_root.add_child(tagged_mi)

	var char_mi := MeshInstance3D.new()
	char_mi.name = "BodyMesh"
	var char_box := BoxMesh.new()
	var char_std := StandardMaterial3D.new()
	char_box.material = char_std
	char_mi.mesh = char_box
	guard_root.add_child(char_mi)

	CelApplierScript.apply_to_environment_subtree(guard_root, true, "HIGH")
	check(custom_mi.get_surface_override_material(0) == null, "Env applier must skip existing ShaderMaterial mesh")
	check(tagged_mi.get_surface_override_material(0) == null, "Env applier must skip skip_cel_applier group")

	CelApplierScript.apply_to_subtree(guard_root, true, true, "HIGH")
	check(tagged_mi.get_surface_override_material(0) == null, "Character applier must skip skip_cel_applier group")
	var char_cel := char_mi.get_surface_override_material(0) as ShaderMaterial
	check(char_cel != null and is_equal_approx(float(char_cel.get_shader_parameter(&"use_global_palette")), 0.0), "Production CelShadingApplier must leave use_global_palette == 0.0")
	CelApplierScript.apply_to_subtree(guard_root, false, false, "HIGH")
	_cleanup_node(guard_root)

	# ------------------------------------------------------------------
	# 4. stylized_water_low.gdshader omits depth/screen texture hints + Step 1C data textures omit : source_color
	# ------------------------------------------------------------------
	var low_water_file := FileAccess.open("res://shaders/stylized_water_low.gdshader", FileAccess.READ)
	var low_water_src: String = low_water_file.get_as_text() if low_water_file != null else ""
	if low_water_file != null:
		low_water_file.close()
	check(not low_water_src.is_empty(), "stylized_water_low.gdshader must exist")
	check(not ("hint_depth_texture" in low_water_src) and not ("hint_screen_texture" in low_water_src) and not ("planar_reflection_tex" in low_water_src) and not ("cloud_shadow_tex" in low_water_src), "stylized_water_low.gdshader must NOT declare hint_depth_texture, hint_screen_texture, planar_reflection_tex, or cloud_shadow_tex")
	check(("cull_disabled" in low_water_src) and ("!FRONT_FACING" in low_water_src), "stylized_water_low.gdshader must enable cull_disabled and !FRONT_FACING underside branch")

	var hi_water_file := FileAccess.open("res://shaders/stylized_water.gdshader", FileAccess.READ)
	var hi_water_src: String = hi_water_file.get_as_text() if hi_water_file != null else ""
	if hi_water_file != null:
		hi_water_file.close()
	var idx_front: int = hi_water_src.find("!FRONT_FACING")
	var idx_depth: int = hi_water_src.find("texture(depth_tex, SCREEN_UV)")
	check(("cull_disabled" in hi_water_src) and idx_front != -1 and idx_depth != -1 and idx_front < idx_depth, "stylized_water.gdshader must handle !FRONT_FACING before depth_tex read")
	check("night_factor" in hi_water_src, "stylized_water.gdshader must expose night_factor uniform")

	var sky_file := FileAccess.open("res://shaders/stylized_sky.gdshader", FileAccess.READ)
	var sky_src: String = sky_file.get_as_text() if sky_file != null else ""
	if sky_file != null:
		sky_file.close()
	check(("shader_type sky;" in sky_src) and ("moon_color" in sky_src) and ("night_factor" in sky_src), "stylized_sky.gdshader must declare shader_type sky with moon_color and night_factor")

	for step1e_sh_path in [
		"res://shaders/stylized_sky.gdshader",
		"res://shaders/underwater_overlay.gdshader",
		"res://shaders/underwater_post.gdshader",
		"res://shaders/underwater_kelp.gdshader",
		"res://shaders/underwater_godray.gdshader",
		"res://shaders/stylized_light_halo.gdshader",
	]:
		var sh_res := load(step1e_sh_path) as Shader
		check(sh_res != null and sh_res.get_shader_uniform_list() != null, "Underwater/lighting shader must load cleanly: %s" % step1e_sh_path)

	var godray_file := FileAccess.open("res://shaders/underwater_godray.gdshader", FileAccess.READ)
	var godray_src: String = godray_file.get_as_text() if godray_file != null else ""
	if godray_file != null:
		godray_file.close()
	check(("fog_disabled" in godray_src) and ("void vertex()" in godray_src) and ("sway_speed" in godray_src) and ("sway_amplitude" in godray_src) and ("ripple_distortion" in godray_src) and not ("ALPHA = 1.0" in godray_src) and not ("ALPHA=1.0" in godray_src), "underwater_godray.gdshader must declare void vertex(), sway/ripple uniforms, fog_disabled, and smooth ALPHA output")

	var post_file := FileAccess.open("res://shaders/underwater_post.gdshader", FileAccess.READ)
	var post_src: String = post_file.get_as_text() if post_file != null else ""
	if post_file != null:
		post_file.close()
	check(("POSITION = vec4(VERTEX.xy, 1.0, 1.0)" in post_src) and ("depth_test_disabled" in post_src) and ("fog_disabled" in post_src) and ("INV_PROJECTION_MATRIX" in post_src) and ("absorption_coeffs" in post_src), "underwater_post.gdshader must use spatial Reverse-Z fullscreen quad with Beer-Lambert absorption")

	var cel_file := FileAccess.open("res://shaders/cel_toon_shader.gdshader", FileAccess.READ)
	var cel_src: String = cel_file.get_as_text() if cel_file != null else ""
	if cel_file != null:
		cel_file.close()
	check(("underwater_caustics_strength : hint_range(0.0, 1.5) = 0.0" in cel_src) and not ("ALPHA =" in cel_src) and not ("ALPHA_SCISSOR_THRESHOLD" in cel_src), "cel_toon_shader must default underwater_caustics_strength == 0.0 and never write ALPHA")

	for data_sh_path in [
		"res://shaders/stylized_grass.gdshader",
		"res://shaders/stylized_ground.gdshader",
		"res://shaders/stylized_sand.gdshader",
		"res://shaders/stylized_water.gdshader",
		"res://shaders/cel_toon_shader.gdshader",
		"res://shaders/underwater_kelp.gdshader",
	]:
		var f := FileAccess.open(data_sh_path, FileAccess.READ)
		var src: String = f.get_as_text() if f != null else ""
		if f != null:
			f.close()
		check(not src.is_empty(), "Shader must exist: %s" % data_sh_path)
		for line in src.split("\n"):
			if "painterly_field_tex" in line or "path_mask_tex" in line or "cloud_shadow_tex" in line or "water_normal_tex" in line or "planar_reflection_tex" in line or "caustics_tex" in line:
				check(not (": source_color" in line), "Data/normal/reflection/caustics texture uniform must NOT use : source_color in %s -> %s" % [data_sh_path, line.strip_edges()])

	var caust_tex1: ImageTexture = UnderwaterVolumeScript.get_shared_caustics_texture()
	var caust_tex2: ImageTexture = UnderwaterVolumeScript.get_shared_caustics_texture()
	check(caust_tex1 != null and caust_tex1 == caust_tex2 and caust_tex1.get_width() == 128 and caust_tex1.get_height() == 128, "UnderwaterVolume.get_shared_caustics_texture must return cached 128x128 ImageTexture")

	var pf_tex1: ImageTexture = GrassFieldScript.get_shared_painterly_field_texture()
	var pf_tex2: ImageTexture = GrassFieldScript.get_shared_painterly_field_texture()
	check(pf_tex1 != null and pf_tex1 == pf_tex2, "get_shared_painterly_field_texture must return cached non-null ImageTexture")
	if pf_tex1 != null:
		check(pf_tex1.get_width() == 256 and pf_tex1.get_height() == 256, "painterly_field_tex must be 256x256")

	var cs_tex1: ImageTexture = ChunkedFoliageScript.get_shared_cloud_shadow_texture()
	var cs_tex2: ImageTexture = ChunkedFoliageScript.get_shared_cloud_shadow_texture()
	check(cs_tex1 != null and cs_tex1 == cs_tex2, "get_shared_cloud_shadow_texture must return cached non-null ImageTexture")
	if cs_tex1 != null:
		check(cs_tex1.get_width() == 128 and cs_tex1.get_height() == 128, "cloud_shadow_tex must be 128x128")

	# ------------------------------------------------------------------
	# 5. StylizedGrassField SettingsManager density/fade/shore exclusion
	# ------------------------------------------------------------------
	var sm := root.get_node_or_null("SettingsManager")
	var saved_preset: String = str(sm.get(&"active_preset")) if sm != null else "MEDIUM"
	var grass := GrassFieldScript.new()
	grass.auto_sync_settings = true
	grass.min_spawn_y = 0.25
	grass.height_sampler = func(wx: float, _wz: float) -> float:
		return 0.5 if wx >= 0.0 else -0.2
	root.add_child(grass)
	await process_frame

	if sm != null:
		sm.call(&"apply_graphics_preset", "LOW")
		var fade_low := grass.call(&"get_fade_range") as Vector2
		check(int(grass.call(&"get_active_instance_count")) == 300, "SettingsManager LOW -> 300 grass tufts")
		check(is_equal_approx(fade_low.x, 14.0) and is_equal_approx(fade_low.y, 24.0), "LOW fade range must be 14..24m")
		check(is_equal_approx(grass.visibility_range_end, 26.0), "LOW visibility_range_end must match fade_end + 2")

		sm.call(&"apply_graphics_preset", "MEDIUM")
		var fade_med := grass.call(&"get_fade_range") as Vector2
		check(int(grass.call(&"get_active_instance_count")) == 1500, "SettingsManager MEDIUM -> 1500 grass tufts")
		check(fade_med.x >= 23.9 and fade_med.y <= 44.1, "MEDIUM fade range expected 24..<=44m")

		sm.call(&"apply_graphics_preset", "HIGH")
		var fade_high := grass.call(&"get_fade_range") as Vector2
		check(int(grass.call(&"get_active_instance_count")) == 4000, "SettingsManager HIGH -> 4000 grass tufts")
		check(fade_high.x >= 33.9 and fade_high.y <= 65.1, "HIGH fade range expected 34..<=65m")
		sm.call(&"apply_graphics_preset", saved_preset)

	var placed: PackedVector3Array = grass.call(&"get_placed_positions")
	var shore_ok: bool = not placed.is_empty()
	for p3 in placed:
		if p3.y < 0.25:
			shore_ok = false
			break
	check(shore_ok and grass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "StylizedGrassField must enforce min_spawn_y shoreline exclusion and cast_shadow OFF")

	check(grass.multimesh != null and grass.multimesh.use_custom_data, "StylizedGrassField multimesh must enable use_custom_data")
	if grass.multimesh != null and grass.multimesh.mesh != null:
		var m_arrays := grass.multimesh.mesh.surface_get_arrays(0)
		var m_normals: PackedVector3Array = m_arrays[Mesh.ARRAY_NORMAL]
		var normals_up: bool = not m_normals.is_empty()
		for n in m_normals:
			if n.distance_to(Vector3.UP) > 0.001:
				normals_up = false
				break
		check(normals_up, "Step 1C tuft mesh must keep all vertex normals == Vector3.UP")

	var expected_boosts := {"LOW": 1.32, "MEDIUM": 1.15, "HIGH": 1.0}
	var expected_wind_bands := {"LOW": 0.0, "MEDIUM": 0.20, "HIGH": 0.28}
	for tier_key in ["LOW", "MEDIUM", "HIGH"]:
		grass.call(&"apply_quality_tier", tier_key, true)
		var gmat_t := grass.call(&"get_grass_shader_material") as ShaderMaterial
		var lod_fade_v: Variant = gmat_t.get_shader_parameter(&"lod_fade_enable") if gmat_t != null else null
		check(gmat_t != null and (lod_fade_v == null or is_equal_approx(float(lod_fade_v), 0.0)), "Legacy StylizedGrassField must keep lod_fade_enable == 0.0 (or shader default) on %s" % tier_key)
		check(gmat_t != null and is_equal_approx(float(gmat_t.get_shader_parameter(&"use_painterly_field_tex")), 1.0), "use_painterly_field_tex must be 1.0 on tier %s" % tier_key)
		check(gmat_t != null and is_equal_approx(float(gmat_t.get_shader_parameter(&"tier_width_boost")), float(expected_boosts[tier_key])), "tier_width_boost mismatch on %s" % tier_key)
		check(gmat_t != null and is_equal_approx(float(gmat_t.get_shader_parameter(&"wind_band_strength")), float(expected_wind_bands[tier_key])), "wind_band_strength mismatch on %s" % tier_key)

	var grass_masked := GrassFieldScript.new()
	grass_masked.auto_sync_settings = false
	grass_masked.field_size = Vector2(20.0, 20.0)
	grass_masked.density_low = 200
	grass_masked.density_medium = 400
	grass_masked.density_high = 600
	grass_masked.edge_mask_sampler = func(wx: float, _wz: float) -> float:
		if wx < -2.0:
			return 0.02
		if wx < 1.0:
			return 0.25
		return 1.0
	root.add_child(grass_masked)
	await process_frame

	var m_pos: PackedVector3Array = grass_masked.call(&"get_placed_positions")
	var m_scales: PackedFloat32Array = grass_masked.call(&"get_placed_height_scales")
	var m_scales_v3: PackedVector3Array = grass_masked.call(&"get_placed_scales")
	var m_cdata: PackedColorArray = grass_masked.call(&"get_placed_custom_data")
	var excluded_respected: bool = not m_pos.is_empty() and m_pos.size() == m_scales.size() and m_pos.size() == m_scales_v3.size() and m_pos.size() == m_cdata.size()
	var saw_transition: bool = false
	var saw_interior: bool = false
	var transition_ok: bool = true
	var interior_ok: bool = true
	for i in range(m_pos.size()):
		var px: float = m_pos[i].x
		var h_sc: float = m_scales[i]
		var s3: Vector3 = m_scales_v3[i]
		var e_blend: float = m_cdata[i].r
		if s3.x <= 0.001 or (s3.y / s3.x) < 0.35:
			transition_ok = false
		if px < -2.0:
			excluded_respected = false
		elif px < 1.0:
			saw_transition = true
			if h_sc > 0.35 or e_blend < 0.65:
				transition_ok = false
		else:
			saw_interior = true
			if not is_equal_approx(h_sc, 1.0) or not is_equal_approx(e_blend, 0.0):
				interior_ok = false
	check(excluded_respected, "edge_mask_sampler must exclude points with mask < 0.08")
	check(saw_transition and transition_ok, "edge_mask_sampler transition zone must uniformly taper 3 axes (sy/sx>=0.35) and raise edge_blend")
	check(saw_interior and interior_ok, "edge_mask_sampler interior zone must keep full height_scale=1.0 and edge_blend=0.0")
	_cleanup_node(grass_masked)
	_cleanup_node(grass)

	# ------------------------------------------------------------------
	# 5B. ChunkedFoliageField LOD meshes, streaming pool & presets
	# ------------------------------------------------------------------
	var chunked := ChunkedFoliageScript.new()
	chunked.auto_sync_settings = false
	chunked.world_bounds = Rect2(-100.0, -100.0, 200.0, 200.0)
	root.add_child(chunked)
	await process_frame

	for p_id in ["MEADOW_GRASS", "RICE_FIELD"]:
		chunked.call(&"set_preset", p_id)
		for lod_i in range(3):
			var lmesh := chunked.call(&"get_lod_mesh", lod_i) as ArrayMesh
			check(lmesh != null and lmesh.get_surface_count() > 0, "ChunkedFoliageField LOD%d mesh must exist for %s" % [lod_i, p_id])
			if lmesh != null and lmesh.get_surface_count() > 0:
				var arr := lmesh.surface_get_arrays(0)
				var l_norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var l_cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
				var all_lod_up: bool = not l_norms.is_empty() and l_cols.size() == l_norms.size()
				for n in l_norms:
					if n.distance_to(Vector3.UP) > 0.001:
						all_lod_up = false
						break
				check(all_lod_up, "ChunkedFoliageField %s LOD%d must keep ARRAY_NORMAL==UP and ARRAY_COLOR" % [p_id, lod_i])

	chunked.call(&"set_preset", "MEADOW_GRASS")
	chunked.call(&"update_camera_position", Vector3.ZERO, true)

	chunked.call(&"apply_quality_tier", "LOW", true)
	var lod_low: Dictionary = chunked.call(&"get_lod_chunk_counts")
	check(int(lod_low.get(1, 0)) > 0 and int(lod_low.get(0, 0)) == 0 and int(lod_low.get(2, 0)) == 0, "Chunked LOW must use LOD1 only")

	chunked.call(&"apply_quality_tier", "MEDIUM", true)
	var lod_med: Dictionary = chunked.call(&"get_lod_chunk_counts")
	check(int(lod_med.get(0, 0)) > 0 and int(lod_med.get(1, 0)) > 0 and int(lod_med.get(2, 0)) == 0, "Chunked MEDIUM must use LOD0 + LOD1 only")

	chunked.call(&"apply_quality_tier", "HIGH", true)
	var lod_high: Dictionary = chunked.call(&"get_lod_chunk_counts")
	check(int(lod_high.get(0, 0)) > 0 and int(lod_high.get(1, 0)) > 0 and int(lod_high.get(2, 0)) > 0, "Chunked HIGH must populate LOD0 + LOD1 + LOD2")

	# Streaming + Object Pool check across 45m camera translation
	chunked.call(&"apply_quality_tier", "MEDIUM", true)
	chunked.call(&"update_camera_position", Vector3.ZERO, true)
	var initial_chunks: int = int(chunked.call(&"get_active_chunk_count"))
	check(initial_chunks > 0, "Chunked MEDIUM at origin must activate chunks")
	chunked.call(&"update_camera_position", Vector3(45.0, 2.0, 0.0), true)
	check(int(chunked.call(&"get_pool_size")) > 0, "Moving camera +45m must reclaim distant chunks into Object Pool")
	check(int(chunked.call(&"get_active_chunk_count")) > 0, "Moving camera +45m must activate new ahead chunks")
	var valid_custom_data: bool = true
	for ch in chunked.get_children():
		if ch is MultiMeshInstance3D:
			var mmi := ch as MultiMeshInstance3D
			if mmi.visible and (mmi.multimesh == null or not mmi.multimesh.use_custom_data):
				valid_custom_data = false
				break
	check(valid_custom_data, "All active chunk MultiMeshes must enable use_custom_data")

	chunked.call(&"set_preset", "RICE_FIELD")
	var rice_mat := chunked.call(&"get_shader_material") as ShaderMaterial
	check(str(chunked.call(&"get_preset")) == "RICE_FIELD" and rice_mat != null and (rice_mat.get_shader_parameter(&"tip_color") as Color).r > 0.80, "RICE_FIELD preset must update shader tip_color to golden")

	# Step 1F Part 1: Anti-Pop-In prefix grid consistency across LOD2 -> LOD1 -> LOD0 & active_radius buffer
	chunked.call(&"set_preset", "MEADOW_GRASS")
	chunked.call(&"apply_quality_tier", "HIGH", true)
	var cmat_hi := chunked.call(&"get_shader_material") as ShaderMaterial
	check(cmat_hi != null and is_equal_approx(float(cmat_hi.get_shader_parameter(&"lod_fade_enable")), 1.0), "ChunkedFoliageField must enable lod_fade_enable == 1.0")
	for t_r in ["LOW", "MEDIUM", "HIGH"]:
		var tr_dict: Dictionary = chunked.call(&"get_tier_radii", t_r)
		check(float(tr_dict["active_radius"]) >= float(tr_dict["fade_end"]) + chunked.chunk_size * 0.75 - 0.001, "Tier %s active_radius must satisfy >= fade_end + chunk_size * 0.75" % t_r)

	chunked.call(&"invalidate_all_chunks", false)
	chunked.call(&"update_camera_position", Vector3(54.0, 2.0, 6.0), true)
	var pos_lod2: PackedVector3Array = chunked.call(&"get_chunk_placed_positions", Vector2i(0, 0))
	check(pos_lod2.size() == 360, "Chunk (0,0) at 48m in HIGH must spawn at LOD2 (360), got %d" % pos_lod2.size())
	chunked.call(&"update_camera_position", Vector3(32.0, 2.0, 6.0), true)
	var pos_lod1: PackedVector3Array = chunked.call(&"get_chunk_placed_positions", Vector2i(0, 0))
	check(pos_lod1.size() == 864, "Chunk (0,0) at 26m in HIGH must upgrade to LOD1 (864), got %d" % pos_lod1.size())
	var prefix_21_ok: bool = (pos_lod2.size() == 360 and pos_lod1.size() >= 360)
	if prefix_21_ok:
		for k in range(pos_lod2.size()):
			if pos_lod1[k].distance_to(pos_lod2[k]) > 0.001:
				prefix_21_ok = false
				break
	check(prefix_21_ok, "Upgrading LOD2 -> LOD1 must keep 100% identical prefix positions 0..359")

	chunked.call(&"update_camera_position", Vector3(6.0, 2.0, 6.0), true)
	var pos_lod0: PackedVector3Array = chunked.call(&"get_chunk_placed_positions", Vector2i(0, 0))
	check(pos_lod0.size() == 2160, "Chunk (0,0) at 0m in HIGH must upgrade to LOD0 (2160), got %d" % pos_lod0.size())
	var prefix_10_ok: bool = (pos_lod1.size() == 864 and pos_lod0.size() >= 864)
	if prefix_10_ok:
		for k in range(pos_lod1.size()):
			if pos_lod0[k].distance_to(pos_lod1[k]) > 0.001:
				prefix_10_ok = false
				break
	check(prefix_10_ok, "Upgrading LOD1 -> LOD0 must keep 100% identical prefix positions 0..863")

	# Post-Step 1F polish: AABB edge distance, strict anti-pop inequality & 1-LOD0-per-frame throttle
	check(is_equal_approx(float(chunked.call(&"_chunk_edge_dist_sq", Vector2i(0, 0), 12.0, Vector3(6.0, 2.0, 6.0))), 0.0), "_chunk_edge_dist_sq inside chunk must be 0.0")
	check(is_equal_approx(float(chunked.call(&"_chunk_edge_dist_sq", Vector2i(0, 0), 12.0, Vector3(32.0, 2.0, 6.0))), 400.0), "_chunk_edge_dist_sq outside chunk edge must be 400.0")
	check(is_equal_approx(float(chunked.call(&"_chunk_edge_dist_sq", Vector2i(0, 0), 12.0, Vector3(-3.0, 0.0, -4.0))), 25.0), "_chunk_edge_dist_sq from corner (-3,-4) must be 25.0")

	var med_r: Dictionary = chunked.call(&"get_tier_radii", "MEDIUM")
	check((float(med_r["lod0_radius"]) - 1.5) > (float(med_r["lod0_fade_radius"]) + 4.7), "MEDIUM must preserve anti-pop margin (lod0_radius - 1.5) > (lod0_fade_radius + 4.7)")
	var hi_r: Dictionary = chunked.call(&"get_tier_radii", "HIGH")
	check((float(hi_r["lod0_radius"]) - 1.5) > (float(hi_r["lod0_fade_radius"]) + 4.7) and (float(hi_r["lod1_radius"]) - 1.5) > (float(hi_r["lod1_fade_radius"]) + 6.0), "HIGH must preserve anti-pop margins for both LOD0 and LOD1")

	chunked.call(&"invalidate_all_chunks", false)
	chunked.max_chunks_per_frame = 2
	chunked.call(&"update_camera_position", Vector3(35.0, 2.0, 0.0), true)
	check(chunked.call(&"get_chunk_placed_positions", Vector2i(0, 0)).size() == 864 and chunked.call(&"get_chunk_placed_positions", Vector2i(0, -1)).size() == 864, "Chunks (0,0) and (0,-1) at 23m edge_dist must start at LOD1 (864)")
	chunked.call(&"update_camera_position", Vector3(29.0, 2.0, 0.0), false)
	var lod0_f1: int = int(chunked.call(&"get_chunk_placed_positions", Vector2i(0, 0)).size() == 2160) + int(chunked.call(&"get_chunk_placed_positions", Vector2i(0, -1)).size() == 2160)
	check(lod0_f1 == 1, "Non-instant frame 1 with edge_dist=17m (>16m) must upgrade at most 1 heavy LOD0 chunk (got %d)" % lod0_f1)
	chunked.call(&"update_camera_position", Vector3(29.0, 2.0, 0.0), false)
	var lod0_f2: int = int(chunked.call(&"get_chunk_placed_positions", Vector2i(0, 0)).size() == 2160) + int(chunked.call(&"get_chunk_placed_positions", Vector2i(0, -1)).size() == 2160)
	check(lod0_f2 == 2, "Non-instant frame 2 must finish upgrading the second LOD0 chunk (got %d)" % lod0_f2)
	_cleanup_node(chunked)

	# ------------------------------------------------------------------
	# 5C. StylizedLightFixture 3 presets, zero OmniLight shadows & halo visibility
	# ------------------------------------------------------------------
	for fix_preset in ["WARM_YELLOW", "NEON_RED", "KIVOTOS_BLUE"]:
		var fix := StylizedLightFixtureScript.new()
		fix.preset_id = fix_preset
		root.add_child(fix)
		await process_frame
		var omni := fix.call(&"get_omni_light") as OmniLight3D
		var halo := fix.call(&"get_halo_mesh") as MeshInstance3D
		var emitter := fix.call(&"get_emitter_mesh") as MeshInstance3D
		check(omni != null and not omni.shadow_enabled, "StylizedLightFixture %s must keep OmniLight3D.shadow_enabled == false" % fix_preset)
		check(halo != null and halo.is_in_group(&"skip_cel_applier"), "StylizedLightFixture %s HaloMesh must have skip_cel_applier group" % fix_preset)
		check(emitter != null and emitter.is_in_group(&"skip_cel_applier"), "StylizedLightFixture %s EmitterMesh must have skip_cel_applier group" % fix_preset)
		for tier_l in ["LOW", "MEDIUM", "HIGH"]:
			fix.call(&"apply_state", tier_l, "NIGHT", true)
			check(halo.visible and omni.visible, "StylizedLightFixture %s halo & omni must remain visible on %s" % [fix_preset, tier_l])
		var mult_t0: float = float(fix.call(&"get_pulse_multiplier"))
		fix.call(&"step_animation", 0.45)
		var mult_t1: float = float(fix.call(&"get_pulse_multiplier"))
		if fix_preset == "WARM_YELLOW":
			check(is_equal_approx(mult_t0, 1.0) and is_equal_approx(mult_t1, 1.0), "WARM_YELLOW STATIC multiplier must stay 1.0")
		else:
			check(not is_equal_approx(mult_t0, mult_t1), "Animated preset %s must modulate pulse multiplier across time" % fix_preset)
		fix.call(&"apply_state", "LOW", "NIGHT", false)
		check(not halo.visible and not omni.visible, "Disabled StylizedLightFixture must hide halo and omni")
		_cleanup_node(fix)

	# ------------------------------------------------------------------
	# 6. ShaderPreviewStage NATURE mode, water swap, Chibi global palette, 0 orphans
	# ------------------------------------------------------------------
	var stage := PreviewStageScene.instantiate()
	stage.set(&"skip_external_assets", true)
	root.add_child(stage)
	await process_frame

	check(str(stage.get(&"view_mode")) == "NATURE", "ShaderPreviewStage must default to NATURE mode")
	check(str(stage.get(&"current_tod")) == "MORNING", "ShaderPreviewStage must start at MORNING default")
	var pond_center_y: float = float(stage.call(&"_sample_nature_height", 4.2, -2.4))
	check(pond_center_y < -2.6, "NATURE pond basin must be deepened to ~3m below water level (got %.2f)" % pond_center_y)
	var water_mi := stage.get(&"water_mesh") as MeshInstance3D
	var sand_mi := stage.get(&"sand_shore_mesh") as MeshInstance3D
	var ground_mi := stage.get(&"meadow_ground_mesh") as MeshInstance3D
	var rocks_root := stage.get(&"shore_rocks_root") as Node3D
	check(water_mi != null and sand_mi != null and ground_mi != null and rocks_root != null, "NATURE mode nodes must all exist")
	check(rocks_root.get_child_count() >= 5, "Expected >= 5 shore/submerged boulders")
	var w_plane := water_mi.mesh as PlaneMesh
	check(w_plane != null and w_plane.subdivide_width >= 20 and w_plane.subdivide_depth >= 20, "WaterSurfaceMesh must use >= 20x20 subdivisions for calm Gerstner waves")

	var water_shader_res := preload("res://shaders/stylized_water.gdshader")
	var w_uniforms: Dictionary = {}
	for u in water_shader_res.get_shader_uniform_list():
		w_uniforms[str((u as Dictionary).get("name", ""))] = true
	for req_u in [
		"noise_tex", "refract_strength", "caustic_strength", "fog_blend", "depth_absorb",
		"foam_width", "foam_scale", "foam_cutoff", "wave_height",
		"wave_peak_color", "wave_peak_strength", "surface_foam_strength", "underwater_foam_opacity",
		"specular_size", "specular_hardness", "specular_strength", "fresnel_power", "fresnel_strength", "water_shadow_opacity",
		"water_normal_tex", "use_water_normal_tex", "planar_reflection_tex", "use_planar_reflection", "reflection_strength", "reflection_distortion"
	]:
		check(w_uniforms.has(req_u), "stylized_water.gdshader missing required uniform: %s" % req_u)

	var stage_grass := stage.get(&"grass_field") as MultiMeshInstance3D
	var stage_chunked := stage.get(&"chunked_foliage") as Node3D
	var refl_vp := stage.get(&"reflection_viewport") as SubViewport
	var refl_cam := stage.get(&"reflection_camera") as Camera3D
	var preview_cam_ref := stage.get(&"preview_camera") as Camera3D
	var w_norm_tex := stage.get(&"_water_normal_tex") as ImageTexture
	check(w_norm_tex != null and w_norm_tex.get_width() == 128 and w_norm_tex.get_height() == 128, "ShaderPreviewStage must generate 128x128 water_normal_tex")
	check(refl_vp != null and refl_vp.size == Vector2i(320, 180) and refl_cam != null and refl_cam.cull_mask == 1, "PlanarReflection SubViewport must be 320x180 with ReflectionCamera cull_mask == 1")
	check(preview_cam_ref != null and preview_cam_ref.cull_mask == 15, "PreviewCamera must keep all layers 1|2|4|8 (cull_mask == 15)")
	check(water_mi.layers == 4 and sand_mi.layers == 8, "WaterSurfaceMesh must use layers == 4 and SandShoreMesh layers == 8")
	check(stage_grass != null and stage_grass.layers == 2 and not stage_grass.visible, "ShaderPreviewStage NATURE must put legacy grass on layer 2 and keep hidden")
	check(stage_chunked != null and stage_chunked.visible, "ShaderPreviewStage NATURE must activate ChunkedFoliageField")

	var gground_mat := ground_mi.material_override as ShaderMaterial
	var ssand_mat := sand_mi.material_override as ShaderMaterial
	check(gground_mat != null and ssand_mat != null, "Ground and Sand materials must exist")

	for tier in ["LOW", "MEDIUM", "HIGH"]:
		stage.call(&"apply_preview_state", tier, "MORNING", true, 0.0)
		var cmat := stage_chunked.call(&"get_shader_material") as ShaderMaterial if stage_chunked != null else null
		var wmat := water_mi.material_override as ShaderMaterial
		check(wmat != null, "WaterSurfaceMesh must hold ShaderMaterial in tier %s" % tier)
		if tier == "LOW":
			check(wmat.shader.resource_path.ends_with("stylized_water_low.gdshader"), "LOW must use stylized_water_low.gdshader")
			check(refl_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "PlanarReflection must disable UPDATE on LOW")
			if cmat != null:
				check(is_equal_approx(float(cmat.get_shader_parameter(&"cloud_shadow_strength")), 0.0), "LOW must disable cloud_shadow_strength on foliage")
			if gground_mat != null:
				check(is_equal_approx(float(gground_mat.get_shader_parameter(&"cloud_shadow_strength")), 0.0), "LOW must disable cloud_shadow_strength on ground")
			if ssand_mat != null:
				check(is_equal_approx(float(ssand_mat.get_shader_parameter(&"cloud_shadow_strength")), 0.0), "LOW must disable cloud_shadow_strength on sand")
			var lctrl := stage.get(&"lighting_controller") as Object
			var lpal: Dictionary = lctrl.call(&"get_active_global_palette") if lctrl != null else {}
			check(is_equal_approx(float(lpal.get("wind_strength", -1.0)), 0.0), "Stage LOW must lock wind_strength = 0.0")
			var rs_w: Variant = RenderingServer.global_shader_parameter_get(&"global_wind_strength")
			if rs_w is float or rs_w is int:
				check(is_equal_approx(float(rs_w), 0.0), "RenderingServer LOW global_wind_strength must be 0.0")
		elif tier == "MEDIUM":
			check(wmat.shader.resource_path.ends_with("stylized_water.gdshader"), "MEDIUM must use stylized_water.gdshader")
			check(refl_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and is_equal_approx(float(wmat.get_shader_parameter(&"use_planar_reflection")), 0.0), "PlanarReflection must disable UPDATE on MEDIUM")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"use_water_normal_tex")), 1.0) and (wmat.get_shader_parameter(&"shallow_color") as Color).is_equal_approx(Color(0.435, 0.839, 0.769, 1.0)) and (wmat.get_shader_parameter(&"deep_color") as Color).is_equal_approx(Color(0.122, 0.435, 0.588, 1.0)), "MEDIUM water must use #6FD6C4/#1F6F96 and water_normal_tex")
			check(float(wmat.get_shader_parameter(&"cloud_shadow_strength")) > 0.0, "MEDIUM must enable cloud_shadow_strength on water")
			if cmat != null:
				check(float(cmat.get_shader_parameter(&"cloud_shadow_strength")) > 0.0, "MEDIUM must enable cloud_shadow_strength on foliage")
			if gground_mat != null:
				check(float(gground_mat.get_shader_parameter(&"cloud_shadow_strength")) > 0.0, "MEDIUM must enable cloud_shadow_strength on ground")
			if ssand_mat != null:
				check(float(ssand_mat.get_shader_parameter(&"cloud_shadow_strength")) > 0.0, "MEDIUM must enable cloud_shadow_strength on sand")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"refract_strength")), 0.0), "MEDIUM refract_strength must be 0.0")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"caustic_strength")), 0.16), "MEDIUM caustic_strength must be 0.16")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"wave_height")), 0.006), "MEDIUM wave_height must be 0.006")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"surface_foam_strength")), 0.0), "MEDIUM must disable surface foam")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"underwater_foam_opacity")), 0.0), "MEDIUM must disable underwater parallax foam")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"specular_strength")), 0.18), "MEDIUM specular_strength must be 0.18")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"fresnel_strength")), 0.12), "MEDIUM fresnel_strength must be 0.12")
		else:
			check(wmat.shader.resource_path.ends_with("stylized_water.gdshader"), "HIGH must use stylized_water.gdshader")
			check(refl_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS and is_equal_approx(float(wmat.get_shader_parameter(&"use_planar_reflection")), 1.0), "PlanarReflection must enable UPDATE_ALWAYS on HIGH above water")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"use_water_normal_tex")), 1.0) and (wmat.get_shader_parameter(&"shallow_color") as Color).is_equal_approx(Color(0.435, 0.839, 0.769, 1.0)) and (wmat.get_shader_parameter(&"deep_color") as Color).is_equal_approx(Color(0.122, 0.435, 0.588, 1.0)), "HIGH water must use #6FD6C4/#1F6F96 and water_normal_tex")
			check(float(wmat.get_shader_parameter(&"cloud_shadow_strength")) > 0.0, "HIGH must enable cloud_shadow_strength on water")
			if cmat != null:
				check(float(cmat.get_shader_parameter(&"cloud_shadow_strength")) > 0.0, "HIGH must enable cloud_shadow_strength on foliage")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"refract_strength")), 0.006), "HIGH refract_strength must be 0.006")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"caustic_strength")), 0.26), "HIGH caustic_strength must be 0.26")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"wave_height")), 0.012), "HIGH wave_height must be 0.012")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"surface_foam_strength")), 0.0), "HIGH default surface_foam_strength must be 0.0 for calm pond")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"underwater_foam_opacity")), 0.0), "HIGH default underwater_foam_opacity must be 0.0 for calm pond")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"specular_strength")), 0.35), "HIGH specular_strength must be 0.35")
			check(is_equal_approx(float(wmat.get_shader_parameter(&"fresnel_strength")), 0.22), "HIGH fresnel_strength must be 0.22")

		var char_root := stage.get(&"character_root") as Node3D
		var char_meshes: Array[MeshInstance3D] = []
		_find_all_mesh_instances(char_root, char_meshes)
		check(not char_meshes.is_empty(), "Stage character must have at least 1 MeshInstance3D")
		var saw_palette_enabled: bool = false
		for cm in char_meshes:
			var ov := cm.get_surface_override_material(0) as ShaderMaterial
			if ov != null and float(ov.get_shader_parameter(&"use_global_palette")) > 0.35:
				saw_palette_enabled = true
				break
		check(saw_palette_enabled, "Stage preview Chibi must enable use_global_palette on tier %s" % tier)

	# Verify path exclusion (_nature_path_sdf >= 1.30) and 3-axis balanced scale across active chunk samples
	var samples: Dictionary = stage_chunked.call(&"get_all_placed_samples")
	var s_pos: PackedVector3Array = samples.get("positions", PackedVector3Array())
	var s_sc: PackedVector3Array = samples.get("scales", PackedVector3Array())
	check(not s_pos.is_empty() and s_pos.size() == s_sc.size(), "ChunkedFoliageField in NATURE HIGH must yield active placed samples")
	var path_clean: bool = true
	var scale_balanced: bool = true
	for i in range(s_pos.size()):
		var p3: Vector3 = s_pos[i]
		var sc3: Vector3 = s_sc[i]
		if float(stage.call(&"_nature_path_sdf", p3.x, p3.z)) < 1.30:
			path_clean = false
			break
		if sc3.x <= 0.001 or (sc3.y / sc3.x) < 0.35:
			scale_balanced = false
			break
	check(path_clean, "ALL placed NATURE tufts must stay outside brown dirt path core (_nature_path_sdf >= 1.30)")
	check(scale_balanced, "ALL placed NATURE tufts must maintain balanced 3-axis scale (sy / sx >= 0.35)")

	# Verify MEADOW_GRASS <-> RICE_FIELD preset switching syncs chunked_foliage & ground material
	stage.call(&"set_foliage_preset", "RICE_FIELD")
	check(str(stage_chunked.call(&"get_preset")) == "RICE_FIELD", "Stage preset switch must update chunked_foliage to RICE_FIELD")
	if gground_mat != null:
		var r_col := gground_mat.get_shader_parameter(&"ground_light_color") as Color
		check(r_col.r > 0.70 and float(gground_mat.get_shader_parameter(&"wind_band_strength")) > 0.2, "RICE_FIELD must update ground palette and wind bands")
	stage.call(&"set_foliage_preset", "MEADOW_GRASS")
	check(str(stage_chunked.call(&"get_preset")) == "MEADOW_GRASS", "Stage preset switch must restore MEADOW_GRASS")

	for tod in ["DAWN", "MORNING", "AFTERNOON", "EVENING", "NIGHT"]:
		stage.call(&"apply_preview_state", "HIGH", tod, true, 0.0)

	# Verify 3 demo light fixtures on stage and toggle_demo_lights()
	var stage_lights: Array = stage.get(&"_light_fixtures")
	check(stage_lights.size() == 3, "ShaderPreviewStage must mount 3 demo light fixtures (Yellow/Red/Blue)")
	for sfix in stage_lights:
		var somni := sfix.call(&"get_omni_light") as OmniLight3D
		var shalo := sfix.call(&"get_halo_mesh") as MeshInstance3D
		check(somni != null and not somni.shadow_enabled and shalo != null and shalo.visible, "Stage demo fixture must have visible halo and shadow_enabled == false")
	stage.call(&"toggle_demo_lights")
	check(not bool(stage.get(&"demo_lights_enabled")) and not (stage_lights[0].call(&"get_halo_mesh") as MeshInstance3D).visible, "toggle_demo_lights() must disable stage fixtures")
	stage.call(&"toggle_demo_lights")
	check(bool(stage.get(&"demo_lights_enabled")) and (stage_lights[0].call(&"get_halo_mesh") as MeshInstance3D).visible, "Second toggle_demo_lights() must restore stage fixtures")

	# Verify UnderwaterVolume Part 2 (post QuadMesh, GPUParticles3D, Kelp, GodRays, Caustics, Day Lighting)
	var uw := stage.get(&"underwater_volume") as Node3D
	var wenv := stage.get(&"world_env") as WorldEnvironment
	var dlight := stage.get(&"dir_light") as DirectionalLight3D
	check(uw != null and wenv != null and wenv.environment != null and dlight != null, "ShaderPreviewStage must initialize UnderwaterVolume, WorldEnvironment, and DirectionalLight3D")
	stage.call(&"apply_preview_state", "HIGH", "MORNING", true, 0.0)
	check(dlight.light_color.is_equal_approx(Color(0.910, 1.0, 0.949)), "NATURE daytime directional light must use #E8FFF2")
	check(wenv.environment.adjustment_enabled and is_equal_approx(wenv.environment.adjustment_saturation, 1.12), "NATURE HIGH must enable saturation adjustment 1.12")

	var orig_fog_enabled: bool = wenv.environment.fog_enabled
	var orig_fog_begin: float = wenv.environment.fog_depth_begin
	var orig_fog_end: float = wenv.environment.fog_depth_end
	var orig_fog_col: Color = wenv.environment.fog_light_color
	var orig_amb_col: Color = wenv.environment.ambient_light_color
	var ov_layer := uw.call(&"get_overlay_layer") as CanvasLayer
	var ov_rect := uw.call(&"get_overlay_rect") as ColorRect
	var post_mesh := uw.call(&"get_post_mesh") as MeshInstance3D
	var post_mat := uw.call(&"get_post_material") as ShaderMaterial
	var dust_gp := uw.call(&"get_dust_particles") as GPUParticles3D
	var kelp_mi := uw.call(&"get_kelp_field") as MultiMeshInstance3D
	var kelp_mat := uw.call(&"get_kelp_material") as ShaderMaterial

	check(ov_layer != null and ov_layer.layer == 0 and ov_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "UnderwaterVolume overlay must use CanvasLayer layer=0 and MOUSE_FILTER_IGNORE")
	check(post_mesh != null and post_mesh.extra_cull_margin >= 16384.0 and post_mesh.layers == 8 and post_mat != null and post_mat.render_priority == 10, "UnderwaterPostMesh must use QuadMesh extra_cull_margin>=16384, layers==8, render_priority==10")
	check(dust_gp != null and dust_gp is GPUParticles3D and dust_gp.layers == 8, "UnderwaterDustParticles must be GPUParticles3D on layer 8")
	check(kelp_mi != null and kelp_mi is MultiMeshInstance3D and kelp_mi.layers == 8 and kelp_mi.multimesh != null and kelp_mi.multimesh.use_custom_data and kelp_mat != null and kelp_mat.shader.resource_path.ends_with("underwater_kelp.gdshader"), "UnderwaterKelpField must use layers==8, use_custom_data==true, and underwater_kelp.gdshader")

	check(not bool(uw.call(&"is_camera_submerged")) and not ov_rect.visible and not post_mesh.visible and not dust_gp.emitting and not dust_gp.visible and int(uw.call(&"get_active_godray_count")) == 0 and int(uw.call(&"get_active_mote_count")) == 0, "Above water must hide overlay, post_mesh, dust particles, and god-rays")
	check(kelp_mi.visible and int(uw.call(&"get_active_kelp_count")) == 120 and (water_mi.material_override as ShaderMaterial).render_priority == 0, "Above water HIGH must still show 120 underwater kelp tufts and keep water render_priority == 0")

	stage.call(&"toggle_underwater_view")
	check(bool(stage.get(&"is_underwater_view")) and bool(uw.call(&"is_camera_submerged")), "toggle_underwater_view() must submerge camera into pond")
	check(refl_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and is_equal_approx(float((water_mi.material_override as ShaderMaterial).get_shader_parameter(&"use_planar_reflection")), 0.0), "PlanarReflection must switch to UPDATE_DISABLED when camera is submerged")
	check((water_mi.material_override as ShaderMaterial).render_priority == 11, "Submerged HIGH WaterSurfaceMesh must use render_priority == 11 above post pass")
	check(wenv.environment.fog_enabled and wenv.environment.fog_depth_begin < 5.0, "Submerged camera must switch WorldEnvironment fog to underwater fog")
	check(post_mesh.visible and not ov_rect.visible and dust_gp.visible and dust_gp.emitting and dust_gp.amount == 64 and int(uw.call(&"get_active_mote_count")) == 64 and int(uw.call(&"get_active_godray_count")) >= 4 and int(uw.call(&"get_active_kelp_count")) == 120, "Underwater HIGH must show post_mesh, 64 GPUParticles3D, >=4 god-rays, and 120 kelp tufts")
	var ray_meshes: Array = uw.get(&"_godray_meshes") as Array
	var ray_mats: Array = uw.get(&"_godray_mats") as Array
	var godray_anim_ok: bool = ray_meshes.size() == 6 and ray_mats.size() == 6
	for gi in range(mini(ray_meshes.size(), ray_mats.size())):
		var rmi := ray_meshes[gi] as MeshInstance3D
		var rmat := ray_mats[gi] as ShaderMaterial
		var rquad := rmi.mesh as QuadMesh if rmi != null else null
		if rquad == null or not rquad.size.is_equal_approx(Vector2(2.1, 3.2)) or rquad.subdivide_width != 2 or rquad.subdivide_depth != 8:
			godray_anim_ok = false
			break
		if rmat == null or not is_equal_approx(float(rmat.get_shader_parameter(&"ray_phase")), float(gi) * 1.18) or not is_equal_approx(float(rmat.get_shader_parameter(&"scroll_speed")), 0.85 + 0.14 * float(gi % 3)):
			godray_anim_ok = false
			break
	check(godray_anim_ok, "UnderwaterGodRays must use subdivided 2.1x3.2 (2x8) QuadMesh and staggered ray_phase/scroll_speed")
	check(float(ssand_mat.get_shader_parameter(&"underwater_caustics_strength")) > 0.5 and float(kelp_mat.get_shader_parameter(&"underwater_caustics_strength")) > 0.5, "HIGH must activate world caustics on sand and kelp")

	var rock_caust_ok: bool = false
	for rch in rocks_root.get_children():
		if rch is MeshInstance3D:
			var r_ov := (rch as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
			if r_ov != null and float(r_ov.get_shader_parameter(&"underwater_caustics_strength")) > 0.5:
				rock_caust_ok = true
				break
	check(rock_caust_ok, "HIGH must activate world caustics on shore/submerged rocks in preview stage")

	var stage_char_root := stage.get(&"character_root") as Node3D
	var stage_char_meshes: Array[MeshInstance3D] = []
	_find_all_mesh_instances(stage_char_root, stage_char_meshes)
	var char_caust_clean: bool = not stage_char_meshes.is_empty()
	for scm in stage_char_meshes:
		var cov := scm.get_surface_override_material(0) as ShaderMaterial
		if cov != null:
			var cv: Variant = cov.get_shader_parameter(&"underwater_caustics_strength")
			if cv != null and float(cv) > 0.001:
				char_caust_clean = false
				break
	check(char_caust_clean, "Chibi character meshes must keep underwater_caustics_strength == 0.0")

	stage.call(&"apply_preview_state", "MEDIUM", "DAWN", true, 0.0)
	check(bool(uw.call(&"is_camera_submerged")) and post_mesh.visible and not ov_rect.visible and dust_gp.visible and dust_gp.emitting and dust_gp.amount == 32 and int(uw.call(&"get_active_mote_count")) == 32 and int(uw.call(&"get_active_godray_count")) == 0 and int(uw.call(&"get_active_kelp_count")) == 64, "Underwater MEDIUM must show post_mesh, 32 GPUParticles3D, 0 god-rays, and 64 kelp tufts")
	check(wenv.environment.adjustment_enabled, "NATURE MEDIUM must keep adjustment_enabled == true")

	stage.call(&"apply_preview_state", "LOW", "MORNING", true, 0.0)
	check(bool(uw.call(&"is_camera_submerged")) and not post_mesh.visible and ov_rect.visible and ov_rect.material == null and not dust_gp.emitting and not dust_gp.visible and int(uw.call(&"get_active_mote_count")) == 0 and int(uw.call(&"get_active_godray_count")) == 0 and int(uw.call(&"get_active_kelp_count")) == 24, "Underwater LOW must use flat tint (material == null), hide post_mesh & dust particles, 0 god-rays, and 24 kelp tufts")
	check(not wenv.environment.adjustment_enabled, "NATURE LOW must disable adjustment_enabled")

	stage.call(&"apply_preview_state", "HIGH", "MORNING", true, 0.0)
	stage.call(&"toggle_underwater_view")
	check(not bool(stage.get(&"is_underwater_view")) and not bool(uw.call(&"is_camera_submerged")) and not ov_rect.visible and not post_mesh.visible and not dust_gp.emitting, "Second toggle_underwater_view() must exit water cleanly")
	check((water_mi.material_override as ShaderMaterial).render_priority == 0, "Surfacing must restore WaterSurfaceMesh render_priority == 0")
	check(wenv.environment.fog_enabled == orig_fog_enabled and is_equal_approx(wenv.environment.fog_depth_begin, orig_fog_begin) and is_equal_approx(wenv.environment.fog_depth_end, orig_fog_end) and wenv.environment.fog_light_color.is_equal_approx(orig_fog_col) and wenv.environment.ambient_light_color.is_equal_approx(orig_amb_col), "Surfacing must restore exact original WorldEnvironment fog and ambient settings")

	# Verify fog slider sync while on shore + exiting NATURE while submerged restores fog
	stage.call(&"set_tuning_param", "fog_depth_begin", 52.0)
	stage.call(&"toggle_underwater_view")
	check(bool(uw.call(&"is_camera_submerged")) and wenv.environment.fog_depth_begin < 5.0, "Re-submerging must apply underwater fog")
	stage.call(&"set_view_mode", "DIORAMA")
	check(not bool(stage.get(&"is_underwater_view")) and not bool(uw.call(&"is_camera_submerged")) and is_equal_approx(wenv.environment.fog_depth_begin, 52.0), "Leaving NATURE while submerged must restore synced shore fog cleanly")
	stage.call(&"set_view_mode", "NATURE")
	stage.call(&"apply_preview_state", "HIGH", "MORNING", true, 0.0)

	check(gground_mat != null, "MeadowGroundMesh must hold ShaderMaterial")
	if gground_mat != null:
		check(is_equal_approx(float(gground_mat.get_shader_parameter(&"use_painterly_field_tex")), 1.0), "Ground mat must enable use_painterly_field_tex")
		check(is_equal_approx(float(gground_mat.get_shader_parameter(&"use_path_mask")), 1.0), "Ground mat must enable use_path_mask")
		check(gground_mat.get_shader_parameter(&"path_mask_tex") != null, "Ground mat must bind path_mask_tex")

	var preview_cam := stage.get(&"preview_camera") as Camera3D
	check(preview_cam != null and preview_cam.position.y < 5.0 and not bool(stage.get(&"is_overhead_view")), "NATURE camera must start at default eye-level")
	stage.call(&"toggle_overhead_view")
	check(preview_cam != null and preview_cam.position.y > 10.0 and bool(stage.get(&"is_overhead_view")), "toggle_overhead_view must move camera up to Bird's-Eye view")
	stage.call(&"toggle_overhead_view")
	check(preview_cam != null and preview_cam.position.y < 5.0 and not bool(stage.get(&"is_overhead_view")), "Second toggle_overhead_view must restore default camera")

	# Verify Step 1F Part 3 (stylized_sky, dock + #FFA640 lantern, continuous time_of_day_value, night water, plankton, <= 6% caustics/godrays)
	var sky_mat := stage.call(&"get_sky_material") as ShaderMaterial
	check(wenv.environment.sky != null and wenv.environment.sky.sky_material is ShaderMaterial and sky_mat != null and sky_mat.shader.resource_path.ends_with("stylized_sky.gdshader"), "WorldEnvironment.sky must bind stylized_sky.gdshader")
	var dock_root := stage.get(&"pond_dock_root") as Node3D
	check(dock_root != null and dock_root.get_child_count() >= 5, "ShaderPreviewStage must build PondLanternDock in NATURE mode")
	var dock_mesh := _find_first_mesh_instance(dock_root)
	check(dock_mesh != null and dock_mesh.layers == 1, "PondLanternDock meshes must stay on Visual Layer 1 for PlanarReflection")
	var lantern_fix := stage_lights[0] as Object
	var lantern_omni := lantern_fix.call(&"get_omni_light") as OmniLight3D
	check(lantern_omni != null and not lantern_omni.shadow_enabled and lantern_omni.light_color.is_equal_approx(Color(1.0, 0.651, 0.251)), "WarmLanternFixture must use #FFA640 with shadow_enabled == false")

	var plank_gp := uw.call(&"get_plankton_particles") as GPUParticles3D
	check(plank_gp != null and plank_gp is GPUParticles3D and plank_gp.layers == 8, "BioluminescentPlanktonParticles must be GPUParticles3D on layer 8")

	stage.call(&"set_time_of_day_normalized", 0.36)
	check(float(uw.call(&"get_night_factor")) <= 0.01 and not plank_gp.emitting and int(uw.call(&"get_active_plankton_count")) == 0, "Daytime time_of_day=0.36 must disable plankton and night_factor")

	stage.call(&"set_time_of_day_normalized", 0.84)
	var nf_dusk: float = float(uw.call(&"get_night_factor"))
	var wmat_dusk := water_mi.material_override as ShaderMaterial
	var dusk_sh := wmat_dusk.get_shader_parameter(&"shallow_color") as Color
	check(nf_dusk > 0.20 and nf_dusk < 0.90 and not dusk_sh.is_equal_approx(Color(0.435, 0.839, 0.769, 1.0)) and not dusk_sh.is_equal_approx(Color(0.071, 0.200, 0.239, 1.0)), "Twilight time_of_day=0.84 must smoothly interpolate night_factor and water colors")

	for night_t in [0.96, 0.0]:
		stage.call(&"set_time_of_day_normalized", night_t)
		var wmat_n := water_mi.material_override as ShaderMaterial
		check(is_equal_approx(float(uw.call(&"get_night_factor")), 1.0) and is_equal_approx(float(sky_mat.get_shader_parameter(&"night_factor")), 1.0), "Night time_of_day=%.2f must drive night_factor == 1.0" % night_t)
		check((wmat_n.get_shader_parameter(&"shallow_color") as Color).is_equal_approx(Color(0.071, 0.200, 0.239, 1.0)) and (wmat_n.get_shader_parameter(&"deep_color") as Color).is_equal_approx(Color(0.027, 0.075, 0.122, 1.0)), "Night water must use #12333D -> #07131F")
		check(float(wmat_n.get_shader_parameter(&"reflection_strength")) >= 0.85 and float(wmat_n.get_shader_parameter(&"deep_alpha")) <= 0.80, "Night HIGH water must boost reflection_strength >= 0.85 and keep deep_alpha <= 0.80")
		check(dlight.light_color.is_equal_approx(Color(0.498, 0.612, 0.839)) and dlight.light_energy <= 0.40, "Night directional moon light must use #7F9CD6 at low intensity")
		check(float(wmat_n.get_shader_parameter(&"caustic_strength")) <= 0.02 and float(ssand_mat.get_shader_parameter(&"underwater_caustics_strength")) <= 0.08 and float(kelp_mat.get_shader_parameter(&"underwater_caustics_strength")) <= 0.08, "Nighttime must reduce water/sand/kelp caustics <= 6%% (~0.08 abs)")
		check(plank_gp.emitting and plank_gp.visible and int(uw.call(&"get_active_plankton_count")) == 60, "Night HIGH must emit 60 bioluminescent plankton even from above water")

	stage.call(&"toggle_underwater_view")
	check(plank_gp.emitting and int(uw.call(&"get_active_plankton_count")) == 60 and float(uw.call(&"get_effective_godray_intensity")) <= 0.05, "Underwater NIGHT HIGH must keep 60 plankton and dim god rays <= 0.05")
	stage.call(&"apply_preview_state", "MEDIUM", "NIGHT", true, 0.0)
	check(plank_gp.emitting and int(uw.call(&"get_active_plankton_count")) == 32, "Night MEDIUM must emit 32 bioluminescent plankton")
	stage.call(&"apply_preview_state", "LOW", "NIGHT", true, 0.0)
	check(plank_gp.emitting and int(uw.call(&"get_active_plankton_count")) == 12 and int(uw.call(&"get_active_mote_count")) == 0, "Night LOW must emit 12 plankton while keeping 0 dust motes")

	stage.call(&"toggle_underwater_view")
	stage.call(&"apply_preview_state", "HIGH", "MORNING", true, 0.0)
	check(not plank_gp.emitting and is_equal_approx(float(stage.get(&"time_of_day_value")), 0.36), "Restoring MORNING must disable plankton and reset time_of_day_value to 0.36")

	stage.call(&"set_view_mode", "DIORAMA")
	check(str(stage.get(&"view_mode")) == "DIORAMA", "Should switch to DIORAMA mode")
	check(refl_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "PlanarReflection must disable UPDATE outside NATURE mode")
	if stage_grass != null:
		check(stage_grass.visible and int(stage_grass.get(&"density_low")) == 300 and int(stage_grass.get(&"density_medium")) == 1500 and int(stage_grass.get(&"density_high")) == 4000, "DIORAMA must show legacy grass_field with 300/1500/4000 densities")
	stage.call(&"set_view_mode", "SINGLE")
	check(str(stage.get(&"view_mode")) == "SINGLE", "Should switch to SINGLE mode")
	stage.call(&"set_view_mode", "NATURE")
	check(str(stage.get(&"view_mode")) == "NATURE", "Should switch back to NATURE mode")
	if stage_grass != null:
		check(not stage_grass.visible, "Switching back to NATURE must keep legacy grass_field hidden")

	_cleanup_node(stage)
	await process_frame

	var end_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(end_orphans <= baseline_orphans, "Expected 0 leaked orphans (baseline=%d, end=%d)" % [baseline_orphans, end_orphans])

	if _failed > 0:
		quit(1)
		return

	print("PASS: test_stylized_grass_water_lab")
	quit(0)
