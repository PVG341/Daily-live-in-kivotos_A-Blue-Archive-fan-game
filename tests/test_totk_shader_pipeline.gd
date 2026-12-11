# tests/test_totk_shader_pipeline.gd
extends SceneTree

const CelApplierScript := preload("res://scripts/core/CelShadingApplier.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const HubLightingControllerScript := preload("res://scripts/hub/HubLightingController.gd")
const DestructibleWallScript := preload("res://scripts/combat/DestructibleWall3D.gd")

var _failed: bool = false
var _ran: bool = false

func check(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true
		quit(1)
		return false
	return true

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false

func _make_box_surface_mesh(surf_specs: Array[Dictionary]) -> ArrayMesh:
	var box := BoxMesh.new()
	var arrays := box.get_mesh_arrays()
	var am := ArrayMesh.new()
	for i in range(surf_specs.size()):
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var spec: Dictionary = surf_specs[i]
		var mat := StandardMaterial3D.new()
		mat.resource_name = str(spec.get("mat_name", "Mat_%d" % i))
		mat.albedo_color = spec.get("color", Color(0.85, 0.85, 0.90))
		if bool(spec.get("double_sided", false)):
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if bool(spec.get("scissor", false)):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.5
		if bool(spec.get("alpha_blend", false)):
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		am.surface_set_material(i, mat)
	return am

func _read_shader_src(res_path: String) -> String:
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	return txt

func _get_uniform_names(shader_res: Shader) -> Array[String]:
	var out: Array[String] = []
	for u in shader_res.get_shader_uniform_list():
		out.append(str(u.get("name", "")))
	return out

func _cleanup_node(node: Node) -> void:
	if node != null and typeof(node) == TYPE_OBJECT and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()

func _find_mi(root_node: Node, name_substr: String) -> MeshInstance3D:
	var needle := name_substr.to_lower()
	var st: Array[Node] = [root_node]
	while not st.is_empty():
		var cur: Node = st.pop_back()
		if cur is MeshInstance3D and needle in str(cur.name).to_lower():
			return cur as MeshInstance3D
		for ch in cur.get_children():
			st.append(ch)
	return null

func _run_all() -> void:
	await process_frame
	var baseline_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# ------------------------------------------------------------------
	# 1. Verify Shader Sources & Resource Compilation
	# ------------------------------------------------------------------
	var cel_src := _read_shader_src("res://shaders/cel_toon_shader.gdshader")
	var ds_src := _read_shader_src("res://shaders/cel_toon_doublesided_shader.gdshader")
	var cut_src := _read_shader_src("res://shaders/cel_toon_cutout_shader.gdshader")
	var out_src := _read_shader_src("res://shaders/outline_shader.gdshader")

	if not check(not cel_src.is_empty() and not ("ALPHA =" in cel_src) and not ("ALPHA=" in cel_src) and not ("ALPHA_SCISSOR_THRESHOLD" in cel_src), "Opaque cel_toon_shader must NEVER write ALPHA or ALPHA_SCISSOR_THRESHOLD"):
		return
	if not check(not ds_src.is_empty() and ("cull_disabled" in ds_src) and not ("ALPHA =" in ds_src) and not ("ALPHA_SCISSOR_THRESHOLD" in ds_src), "cel_toon_doublesided_shader must use cull_disabled and NEVER write ALPHA"):
		return
	if not check(not cut_src.is_empty() and ("cull_disabled" in cut_src) and ("ALPHA =" in cut_src) and ("ALPHA_SCISSOR_THRESHOLD" in cut_src), "cel_toon_cutout_shader must use cull_disabled and write ALPHA + ALPHA_SCISSOR_THRESHOLD"):
		return
	if not check(not out_src.is_empty() and ("distance_fade_enabled" in out_src) and ("MODELVIEW_MATRIX" in out_src), "outline_shader must support view-space distance fade"):
		return

	var ramp_tex := load("res://assets/shaders/totk_toon_ramp.tres") as GradientTexture1D
	if not check(ramp_tex != null and ramp_tex.gradient != null and ramp_tex.width == 128, "totk_toon_ramp.tres must load as 128px GradientTexture1D"):
		return

	var cel_sh := load("res://shaders/cel_toon_shader.gdshader") as Shader
	var ds_sh := load("res://shaders/cel_toon_doublesided_shader.gdshader") as Shader
	var cut_sh := load("res://shaders/cel_toon_cutout_shader.gdshader") as Shader
	var out_sh := load("res://shaders/outline_shader.gdshader") as Shader
	if not check(cel_sh != null and ds_sh != null and cut_sh != null and out_sh != null, "All 4 Tier 1 shaders must load"):
		return

	var cel_u := _get_uniform_names(cel_sh)
	for req_u in [
		"albedo_color", "albedo_texture", "shadow_color", "shadow_threshold", "shadow_smoothness",
		"alpha_scissor_threshold", "use_ramp_texture", "toon_ramp", "shadow_attenuation_weight",
		"face_shading_softness", "rim_color", "rim_strength", "rim_power", "rim_threshold",
	]:
		if not check(req_u in cel_u, "cel_toon_shader missing uniform: %s" % req_u):
			return

	var out_u := _get_uniform_names(out_sh)
	for req_o in ["outline_color", "outline_width", "distance_fade_enabled", "fade_start_dist", "fade_end_dist", "min_width_scale"]:
		if not check(req_o in out_u, "outline_shader missing uniform: %s" % req_o):
			return

	# ------------------------------------------------------------------
	# 2. Mock Hoshino.glb Surface Classification & Restore
	# ------------------------------------------------------------------
	var mock_root := Node3D.new()
	mock_root.name = "MockHoshinoGLB"

	var mouth_mi := MeshInstance3D.new()
	mouth_mi.name = "Mouth_401"
	mouth_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mouth_mi.mesh = _make_box_surface_mesh([
		{"mat_name": "Hoshino_Original_EyeMouth_Mouth_401", "double_sided": true, "scissor": true}
	])
	mock_root.add_child(mouth_mi)

	var halo_glb_mi := MeshInstance3D.new()
	halo_glb_mi.name = "Hoshino_Origina_Halo"
	halo_glb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	halo_glb_mi.mesh = _make_box_surface_mesh([
		{"mat_name": "Hoshino_Original_Halo", "double_sided": true, "color": Color(1.0, 0.55, 0.8)}
	])
	mock_root.add_child(halo_glb_mi)

	var halo_proxy_mi := MeshInstance3D.new()
	halo_proxy_mi.name = "HaloMesh"
	halo_proxy_mi.mesh = _make_box_surface_mesh([{"mat_name": "ProxyHalo"}])
	mock_root.add_child(halo_proxy_mi)

	var body_mi := MeshInstance3D.new()
	body_mi.name = "Hoshino_Original_Body"
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body_mi.mesh = _make_box_surface_mesh([
		{"mat_name": "Hoshino_Original_Face", "double_sided": true, "color": Color(1.0, 0.9, 0.85)},
		{"mat_name": "Hoshino_Original_Eyebrow", "double_sided": true, "color": Color(0.9, 0.6, 0.7)},
		{"mat_name": "Hoshino_Original_EyeMouth", "double_sided": true, "scissor": true},
		{"mat_name": "Hoshino_Original_Body", "double_sided": true, "color": Color(0.92, 0.94, 0.98)},
		{"mat_name": "Hoshino_Original_Hair", "double_sided": true, "color": Color(0.98, 0.78, 0.86)},
	])
	mock_root.add_child(body_mi)

	var weapon_mi := MeshInstance3D.new()
	weapon_mi.name = "Hoshino_Original_Weapon"
	weapon_mi.mesh = _make_box_surface_mesh([
		{"mat_name": "Hoshino_Original_Weapon", "double_sided": false, "color": Color(0.25, 0.28, 0.35)}
	])
	mock_root.add_child(weapon_mi)

	root.add_child(mock_root)

	# HIGH preset
	var styled_high: int = CelApplierScript.apply_to_subtree(mock_root, true, true, "HIGH")
	if not check(styled_high == 8, "Expected 8 styled surfaces on MockHoshinoGLB, got %d" % styled_high):
		_cleanup_node(mock_root)
		return
	if not check(halo_proxy_mi.get_surface_override_material(0) == null, "HaloMesh in SKIP_MESH_NAMES must remain skipped"):
		_cleanup_node(mock_root)
		return

	# Mouth_401 checks
	var mouth_mat := mouth_mi.get_surface_override_material(0) as ShaderMaterial
	if not check(
		mouth_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and mouth_mat != null
		and mouth_mat.shader == cut_sh
		and mouth_mat.next_pass == null
		and float(mouth_mat.get_shader_parameter(&"shadow_attenuation_weight")) < 0.15
		and float(mouth_mat.get_shader_parameter(&"face_shading_softness")) >= 0.60,
		"Mouth_401 must disable shadow casting, use cutout shader, drop outline, and minimize hair shadow contamination"
	):
		_cleanup_node(mock_root)
		return

	# Hoshino_Origina_Halo checks
	var halo_ov := halo_glb_mi.get_surface_override_material(0) as StandardMaterial3D
	if not check(
		halo_glb_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and halo_ov != null
		and halo_ov.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		and halo_ov.next_pass == null,
		"GLB Halo mesh must disable shadows, become unshaded, and have no outline"
	):
		_cleanup_node(mock_root)
		return

	# Body multi-surface checks
	if not check(body_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Multi-surface Hoshino_Original_Body must KEEP cast_shadow ON"):
		_cleanup_node(mock_root)
		return

	var face_mat := body_mi.get_surface_override_material(0) as ShaderMaterial
	var eyebrow_mat := body_mi.get_surface_override_material(1) as ShaderMaterial
	var eyemouth_mat := body_mi.get_surface_override_material(2) as ShaderMaterial
	var body_mat := body_mi.get_surface_override_material(3) as ShaderMaterial
	var hair_mat := body_mi.get_surface_override_material(4) as ShaderMaterial
	var weapon_mat := weapon_mi.get_surface_override_material(0) as ShaderMaterial

	if not check(
		face_mat != null and face_mat.shader == ds_sh
		and float(face_mat.get_shader_parameter(&"face_shading_softness")) >= 0.45
		and float(face_mat.get_shader_parameter(&"shadow_attenuation_weight")) < 0.25
		and face_mat.next_pass is ShaderMaterial
		and eyebrow_mat != null and eyebrow_mat.next_pass == null
		and eyemouth_mat != null and eyemouth_mat.shader == cut_sh and eyemouth_mat.next_pass == null
		and body_mat != null and body_mat.shader == ds_sh and body_mat.next_pass is ShaderMaterial
		and hair_mat != null and hair_mat.shader == ds_sh and hair_mat.next_pass is ShaderMaterial
		and weapon_mat != null and weapon_mat.shader == cel_sh and weapon_mat.next_pass is ShaderMaterial,
		"Multi-surface GLB classification mismatch across Face/Eyebrow/EyeMouth/Body/Hair/Weapon"
	):
		_cleanup_node(mock_root)
		return

	var body_out_high := body_mat.next_pass as ShaderMaterial
	if not check(
		is_equal_approx(float(body_mat.get_shader_parameter(&"rim_strength")), 0.28)
		and is_equal_approx(float(body_mat.get_shader_parameter(&"use_ramp_texture")), 1.0)
		and is_equal_approx(float(body_out_high.get_shader_parameter(&"distance_fade_enabled")), 1.0),
		"HIGH tier must enable full rim_strength, toon ramp, and outline distance fade"
	):
		_cleanup_node(mock_root)
		return

	# MEDIUM tier
	CelApplierScript.apply_to_subtree(mock_root, true, true, "MEDIUM")
	var body_mat_med := body_mi.get_surface_override_material(3) as ShaderMaterial
	var body_out_med := body_mat_med.next_pass as ShaderMaterial
	if not check(
		is_equal_approx(float(body_mat_med.get_shader_parameter(&"rim_strength")), 0.12)
		and is_equal_approx(float(body_mat_med.get_shader_parameter(&"use_ramp_texture")), 1.0)
		and is_equal_approx(float(body_out_med.get_shader_parameter(&"distance_fade_enabled")), 0.0),
		"MEDIUM tier must use ramp + subtle rim and fixed-width outline (distance_fade_enabled=0)"
	):
		_cleanup_node(mock_root)
		return

	# LOW tier
	CelApplierScript.apply_to_subtree(mock_root, true, false, "LOW")
	var body_mat_low := body_mi.get_surface_override_material(3) as ShaderMaterial
	if not check(
		is_equal_approx(float(body_mat_low.get_shader_parameter(&"rim_strength")), 0.0)
		and is_equal_approx(float(body_mat_low.get_shader_parameter(&"use_ramp_texture")), 0.0)
		and body_mat_low.next_pass == null,
		"LOW tier must disable rim_strength, ramp texture, and outline when outline=false"
	):
		_cleanup_node(mock_root)
		return

	# Clean restore
	CelApplierScript.apply_to_subtree(mock_root, false, false, "MEDIUM")
	if not check(
		mouth_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		and halo_glb_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		and mouth_mi.get_surface_override_material(0) == null
		and halo_glb_mi.get_surface_override_material(0) == null
		and body_mi.get_surface_override_material(0) == null
		and body_mi.get_surface_override_material(4) == null,
		"Disabling cel shading must cleanly restore both cast_shadow and surface overrides"
	):
		_cleanup_node(mock_root)
		return

	_cleanup_node(mock_root)
	await process_frame

	# ------------------------------------------------------------------
	# 3. Real Hoshino.glb Integration Check (if local model exists)
	# ------------------------------------------------------------------
	var real_hoshino := ModelAssetLoaderScript.instantiate_student_model("hoshino", "default", "Hoshino")
	if real_hoshino != null:
		root.add_child(real_hoshino)
		var styled_real: int = CelApplierScript.apply_to_subtree(real_hoshino, true, true, "HIGH")
		if not check(styled_real > 5, "Real Hoshino.glb must have >5 styled surfaces, got %d" % styled_real):
			_cleanup_node(real_hoshino)
			return
		var mouth_real := _find_mi(real_hoshino, "Mouth_401")
		var body_real := _find_mi(real_hoshino, "Original_Body")
		var halo_real := _find_mi(real_hoshino, "Halo")
		if not check(
			mouth_real != null and mouth_real.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and body_real != null and body_real.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			and halo_real != null and halo_real.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Real Hoshino.glb shadow casting rules failed"
		):
			_cleanup_node(real_hoshino)
			return
		CelApplierScript.apply_to_subtree(real_hoshino, false, false, "HIGH")
		if not check(mouth_real.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and halo_real.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Real Hoshino.glb restore failed"):
			_cleanup_node(real_hoshino)
			return
		_cleanup_node(real_hoshino)
		await process_frame

	# ------------------------------------------------------------------
	# 4. Tier 2: Environment No-Outline Cel-Shading & Skips/Restore
	# ------------------------------------------------------------------
	var env_root := Node3D.new()
	env_root.name = "MockEnvRoot"

	var opaque_mi := MeshInstance3D.new()
	opaque_mi.name = "LobbyFloorMesh"
	opaque_mi.mesh = _make_box_surface_mesh([{"mat_name": "LobbyFloorMat", "color": Color(0.80, 0.82, 0.86)}])
	env_root.add_child(opaque_mi)

	var csg_mat := CSGBox3D.new()
	csg_mat.name = "SandDuneBox"
	var std_sand := StandardMaterial3D.new()
	std_sand.albedo_color = Color(0.90, 0.79, 0.58)
	csg_mat.material = std_sand
	env_root.add_child(csg_mat)

	var csg_null := CSGBox3D.new()
	csg_null.name = "DefaultArenaBox"
	csg_null.material = null
	env_root.add_child(csg_null)

	var water_csg := CSGBox3D.new()
	water_csg.name = "WaterSurface"
	var water_mat := StandardMaterial3D.new()
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.albedo_color = Color(0.15, 0.52, 0.85, 0.65)
	water_csg.material = water_mat
	env_root.add_child(water_csg)

	var unshaded_mi := MeshInstance3D.new()
	unshaded_mi.name = "UnshadedProp"
	var unsh_am := _make_box_surface_mesh([{"mat_name": "UnshMat"}])
	(unsh_am.surface_get_material(0) as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	unshaded_mi.mesh = unsh_am
	env_root.add_child(unshaded_mi)

	var emissive_mi := MeshInstance3D.new()
	emissive_mi.name = "NeonSign"
	var em_am := _make_box_surface_mesh([{"mat_name": "EmMat"}])
	(em_am.surface_get_material(0) as StandardMaterial3D).emission_enabled = true
	emissive_mi.mesh = em_am
	env_root.add_child(emissive_mi)

	var char_body := CharacterBody3D.new()
	char_body.name = "MockSenseiBody"
	var char_mi := MeshInstance3D.new()
	char_mi.name = "SenseiBodyMesh"
	char_mi.mesh = _make_box_surface_mesh([{"mat_name": "CharBody"}])
	char_body.add_child(char_mi)
	env_root.add_child(char_body)

	var npc_node := Node3D.new()
	npc_node.name = "CustomModVisitor"
	var npc_script := GDScript.new()
	npc_script.source_code = "extends Node3D\nfunc refresh_visual_settings(_sm = null) -> void:\n\tpass\n"
	npc_script.reload()
	npc_node.set_script(npc_script)
	var npc_mi := MeshInstance3D.new()
	npc_mi.name = "VisitorMesh"
	npc_mi.mesh = _make_box_surface_mesh([{"mat_name": "VisitorMat"}])
	npc_node.add_child(npc_mi)
	env_root.add_child(npc_node)

	var gate_node := Node3D.new()
	gate_node.name = "SectorGate_0"
	var gate_mi := MeshInstance3D.new()
	gate_mi.name = "GateBeam"
	gate_mi.mesh = _make_box_surface_mesh([{"mat_name": "GateMat"}])
	gate_node.add_child(gate_mi)
	env_root.add_child(gate_node)

	root.add_child(env_root)

	var env_styled_high: int = CelApplierScript.apply_to_environment_subtree(env_root, true, "HIGH")
	if not check(env_styled_high == 3, "Expected 3 styled environment surfaces (Mesh + CSG + NullCSG), got %d" % env_styled_high):
		_cleanup_node(env_root)
		return

	var ov_mi := opaque_mi.get_surface_override_material(0) as ShaderMaterial
	var ov_csg_mat := csg_mat.material as ShaderMaterial
	var ov_csg_null := csg_null.material as ShaderMaterial
	if not check(
		ov_mi != null and ov_mi.shader == cel_sh and ov_mi.next_pass == null
		and is_equal_approx(float(ov_mi.get_shader_parameter(&"use_ramp_texture")), 1.0)
		and is_equal_approx(float(ov_mi.get_shader_parameter(&"rim_strength")), 0.0)
		and ov_csg_mat != null and ov_csg_mat.shader == cel_sh and ov_csg_mat.next_pass == null
		and ov_csg_null != null and ov_csg_null.shader == cel_sh and ov_csg_null.next_pass == null,
		"Environment MeshInstance3D + CSGBox3D must receive no-outline cel shader with ramp on HIGH"
	):
		_cleanup_node(env_root)
		return

	if not check(
		water_csg.material == water_mat
		and unshaded_mi.get_surface_override_material(0) == null
		and emissive_mi.get_surface_override_material(0) == null
		and char_mi.get_surface_override_material(0) == null
		and npc_mi.get_surface_override_material(0) == null
		and gate_mi.get_surface_override_material(0) == null,
		"Environment cel-shading must skip alpha water, unshaded, emissive, characters, NPCs, and SectorGates"
	):
		_cleanup_node(env_root)
		return

	CelApplierScript.apply_to_environment_subtree(env_root, true, "LOW")
	var ov_mi_low := opaque_mi.get_surface_override_material(0) as ShaderMaterial
	if not check(ov_mi_low != null and is_equal_approx(float(ov_mi_low.get_shader_parameter(&"use_ramp_texture")), 0.0), "Environment LOW tier must disable ramp texture"):
		_cleanup_node(env_root)
		return

	CelApplierScript.apply_to_environment_subtree(env_root, false, "HIGH")
	if not check(
		opaque_mi.get_surface_override_material(0) == null
		and csg_mat.material == std_sand
		and csg_null.material == null,
		"Disabling environment cel-shading must restore MeshInstance3D override and CSG original/null materials"
	):
		_cleanup_node(env_root)
		return

	_cleanup_node(env_root)
	await process_frame

	# ------------------------------------------------------------------
	# 5. Tier 2: apply_environment_settings (Tonemap, Bloom, Fog, Bias)
	# ------------------------------------------------------------------
	var sm_node := root.get_node_or_null("SettingsManager")
	if not check(sm_node != null and sm_node.has_method(&"apply_graphics_preset"), "SettingsManager autoload must exist"):
		return
	var orig_sm: Dictionary = sm_node.call(&"to_dict") as Dictionary

	var test_world_env := WorldEnvironment.new()
	var test_env_res := Environment.new()
	var test_sky := Sky.new()
	test_sky.sky_material = ProceduralSkyMaterial.new()
	test_env_res.background_mode = Environment.BG_SKY
	test_env_res.sky = test_sky
	test_world_env.environment = test_env_res
	var test_dir_light := DirectionalLight3D.new()
	root.add_child(test_world_env)
	root.add_child(test_dir_light)

	sm_node.call(&"apply_graphics_preset", "LOW")
	CelApplierScript.apply_environment_settings(test_world_env, test_dir_light, sm_node, false)
	if not check(
		test_env_res.tonemap_mode == Environment.TONE_MAPPER_LINEAR
		and test_env_res.fog_enabled == false
		and test_env_res.glow_enabled == false
		and test_dir_light.shadow_enabled == false,
		"LOW preset must use Linear tonemap and disable fog, glow, and shadows"
	):
		_cleanup_node(test_world_env)
		_cleanup_node(test_dir_light)
		return

	sm_node.call(&"apply_graphics_preset", "MEDIUM")
	CelApplierScript.apply_environment_settings(test_world_env, test_dir_light, sm_node, false)
	if not check(
		test_env_res.tonemap_mode == Environment.TONE_MAPPER_FILMIC
		and test_env_res.fog_enabled == false
		and test_env_res.glow_enabled == true
		and is_equal_approx(test_env_res.glow_bloom, 0.06)
		and is_equal_approx(test_env_res.glow_hdr_threshold, 1.45)
		and test_dir_light.shadow_enabled == true
		and is_equal_approx(test_dir_light.shadow_bias, 0.04)
		and is_equal_approx(test_dir_light.shadow_normal_bias, 1.6),
		"MEDIUM preset must configure Filmic tonemap, mild bloom, no fog, and clean shadow bias"
	):
		_cleanup_node(test_world_env)
		_cleanup_node(test_dir_light)
		return

	sm_node.call(&"apply_graphics_preset", "HIGH")
	var custom_fog := Color(0.91, 0.52, 0.38)
	test_env_res.fog_light_color = custom_fog
	CelApplierScript.apply_environment_settings(test_world_env, test_dir_light, sm_node, false)
	if not check(
		test_env_res.tonemap_mode == Environment.TONE_MAPPER_FILMIC
		and test_env_res.fog_enabled == true
		and test_env_res.fog_mode == Environment.FOG_MODE_DEPTH
		and is_equal_approx(test_env_res.fog_depth_begin, 45.0)
		and is_equal_approx(test_env_res.fog_depth_end, 195.0)
		and is_equal_approx(test_env_res.fog_sky_affect, 0.18)
		and is_equal_approx(test_env_res.glow_bloom, 0.12)
		and is_equal_approx(test_env_res.glow_hdr_threshold, 1.35)
		and test_env_res.fog_light_color.is_equal_approx(custom_fog),
		"HIGH Hub preset must enable depth fog (45..195m), Filmic warm bloom, and preserve HubLightingController fog_light_color"
	):
		_cleanup_node(test_world_env)
		_cleanup_node(test_dir_light)
		return

	CelApplierScript.apply_environment_settings(test_world_env, test_dir_light, sm_node, true)
	if not check(
		test_env_res.fog_enabled == true
		and is_equal_approx(test_env_res.fog_depth_begin, 58.0)
		and is_equal_approx(test_env_res.fog_depth_end, 220.0)
		and is_equal_approx(test_env_res.fog_density, 0.36)
		and is_equal_approx(test_env_res.fog_sky_affect, 0.15)
		and test_env_res.fog_light_color.is_equal_approx(Color(0.72, 0.86, 0.98)),
		"HIGH Combat preset must push depth fog to 58..220m with cool-sky haze"
	):
		_cleanup_node(test_world_env)
		_cleanup_node(test_dir_light)
		return

	# ------------------------------------------------------------------
	# 6. Tier 2: HubLightingController Fog Color per Time of Day
	# ------------------------------------------------------------------
	var lc_stage := Node3D.new()
	lc_stage.name = "MockLightingStage"
	lc_stage.add_child(test_world_env.duplicate())
	lc_stage.add_child(test_dir_light.duplicate())
	var lc := HubLightingControllerScript.new()
	lc_stage.add_child(lc)
	root.add_child(lc_stage)
	lc.bind_scene(lc_stage)
	var lc_env: Environment = (lc_stage.get_child(0) as WorldEnvironment).environment

	lc.apply_time_of_day("EVENING", true)
	if not check(lc_env.fog_light_color.is_equal_approx(Color(0.95, 0.64, 0.46)), "EVENING fog_light_color must be warm peach"):
		_cleanup_node(lc_stage)
		_cleanup_node(test_world_env)
		_cleanup_node(test_dir_light)
		return
	lc.apply_time_of_day("NIGHT", true)
	if not check(lc_env.fog_light_color.is_equal_approx(Color(0.11, 0.16, 0.30)), "NIGHT fog_light_color must be deep night blue"):
		_cleanup_node(lc_stage)
		_cleanup_node(test_world_env)
		_cleanup_node(test_dir_light)
		return

	_cleanup_node(lc_stage)
	_cleanup_node(test_world_env)
	_cleanup_node(test_dir_light)
	sm_node.call(&"from_dict", orig_sm)

	# ------------------------------------------------------------------
	# 7. Tier 2: DestructibleWall3D Damage Tint under Cel-Shading
	# ------------------------------------------------------------------
	var dwall := DestructibleWallScript.new()
	dwall.name = "CelDamageWall"
	root.add_child(dwall)
	var wall_base := Color(0.75, 0.68, 0.60)
	dwall.setup_wall(Vector3(2.6, 3.0, 0.5), 2, 100, wall_base, true)
	CelApplierScript.apply_to_environment_subtree(dwall, true, "HIGH")
	dwall.take_structural_damage(40, 2)
	var wall_ov := dwall.wall_mesh_inst.get_surface_override_material(0) as ShaderMaterial
	var damaged_col: Variant = wall_ov.get_shader_parameter(&"albedo_color") if wall_ov != null else wall_base
	if not check(wall_ov != null and (damaged_col is Color) and not (damaged_col as Color).is_equal_approx(wall_base), "DestructibleWall3D damage tint must update ShaderMaterial albedo_color"):
		_cleanup_node(dwall)
		return
	CelApplierScript.apply_to_environment_subtree(dwall, false, "HIGH")
	_cleanup_node(dwall)

	# ------------------------------------------------------------------
	# 8. Tier 3: Foliage Shader, potted_ficus, HedgeRow vs Canopy & PreviewStage
	# ------------------------------------------------------------------
	var fol_src := _read_shader_src("res://shaders/foliage_totk_shader.gdshader")
	if not check(
		not fol_src.is_empty()
		and ("cull_disabled" in fol_src)
		and not ("ALPHA =" in fol_src)
		and not ("ALPHA=" in fol_src)
		and not ("ALPHA_SCISSOR_THRESHOLD" in fol_src),
		"foliage_totk_shader must use cull_disabled and NEVER write ALPHA or ALPHA_SCISSOR_THRESHOLD"
	):
		return

	var fol_sh := load("res://shaders/foliage_totk_shader.gdshader") as Shader
	if not check(fol_sh != null, "foliage_totk_shader must load cleanly"):
		return
	var fol_u := _get_uniform_names(fol_sh)
	for req_f in [
		"root_color", "tip_color", "gradient_min_y", "gradient_max_y", "gradient_power",
		"albedo_texture", "use_albedo_texture", "wind_strength", "wind_speed", "wind_direction",
		"shadow_color", "shadow_threshold", "shadow_smoothness", "toon_ramp", "use_ramp_texture",
	]:
		if not check(req_f in fol_u, "foliage_totk_shader missing uniform: %s" % req_f):
			return

	var FMF := load("res://scripts/hub/FurnitureMeshFactory.gd")
	var ficus: Node3D = FMF.call(&"build_furniture_node", "potted_ficus", Vector2i(1, 1), false)
	if not check(ficus != null, "FurnitureMeshFactory must build potted_ficus"):
		return
	root.add_child(ficus)

	var leaf_main := ficus.find_child("FicusLeaf_Main", true, false) as MeshInstance3D
	var leaf_side := ficus.find_child("FicusLeaf_Side", true, false) as MeshInstance3D
	if not check(
		leaf_main != null and leaf_main.is_in_group(&"foliage")
		and leaf_side != null and leaf_side.is_in_group(&"foliage"),
		"potted_ficus leaf spheres must belong to 'foliage' group"
	):
		_cleanup_node(ficus)
		return

	CelApplierScript.apply_to_environment_subtree(ficus, true, "HIGH")
	var leaf_mat_high := leaf_main.get_surface_override_material(0) as ShaderMaterial
	var visual_node := ficus.get_node_or_null("VisualRoot")
	var pot_mi: MeshInstance3D = visual_node.get_child(0) as MeshInstance3D if visual_node != null else null
	var pot_mat := pot_mi.get_surface_override_material(0) as ShaderMaterial if pot_mi != null else null
	if not check(
		leaf_mat_high != null and leaf_mat_high.shader == fol_sh and leaf_mat_high.next_pass == null
		and float(leaf_mat_high.get_shader_parameter(&"gradient_min_y")) < 0.0
		and float(leaf_mat_high.get_shader_parameter(&"gradient_max_y")) > 0.0
		and is_equal_approx(float(leaf_mat_high.get_shader_parameter(&"wind_strength")), 0.09)
		and pot_mat != null and pot_mat.shader == cel_sh and pot_mat.next_pass == null,
		"potted_ficus HIGH must apply foliage_totk_shader to leaves and cel_toon_shader to pot/trunk"
	):
		_cleanup_node(ficus)
		return

	CelApplierScript.apply_to_environment_subtree(ficus, true, "MEDIUM")
	var leaf_mat_med := leaf_main.get_surface_override_material(0) as ShaderMaterial
	if not check(leaf_mat_med != null and is_equal_approx(float(leaf_mat_med.get_shader_parameter(&"wind_strength")), 0.04), "potted_ficus MEDIUM must use wind_strength=0.04"):
		_cleanup_node(ficus)
		return

	CelApplierScript.apply_to_environment_subtree(ficus, true, "LOW")
	var leaf_mat_low := leaf_main.get_surface_override_material(0) as ShaderMaterial
	if not check(
		leaf_mat_low != null
		and is_equal_approx(float(leaf_mat_low.get_shader_parameter(&"wind_strength")), 0.0)
		and is_equal_approx(float(leaf_mat_low.get_shader_parameter(&"use_ramp_texture")), 0.0),
		"potted_ficus LOW must disable wind_strength and toon ramp"
	):
		_cleanup_node(ficus)
		return

	CelApplierScript.apply_to_environment_subtree(ficus, false, "HIGH")
	if not check(leaf_main.get_surface_override_material(0) == null and pot_mi.get_surface_override_material(0) == null, "potted_ficus disable cel must restore all surface overrides"):
		_cleanup_node(ficus)
		return
	_cleanup_node(ficus)

	# Naming guard: HedgeRow_West is foliage, BusStop Canopy is NOT foliage
	var guard_root := Node3D.new()
	guard_root.name = "FoliageGuardRoot"
	var hedge_csg := CSGBox3D.new()
	hedge_csg.name = "HedgeRow_West"
	hedge_csg.size = Vector3(2.2, 1.5, 18.0)
	var hedge_std := StandardMaterial3D.new()
	hedge_std.albedo_color = Color(0.24, 0.48, 0.26)
	hedge_csg.material = hedge_std
	guard_root.add_child(hedge_csg)

	var canopy_csg := CSGBox3D.new()
	canopy_csg.name = "Canopy"
	canopy_csg.size = Vector3(3.6, 0.16, 1.8)
	var canopy_std := StandardMaterial3D.new()
	canopy_std.albedo_color = Color(0.85, 0.65, 0.20)
	canopy_csg.material = canopy_std
	guard_root.add_child(canopy_csg)
	root.add_child(guard_root)

	CelApplierScript.apply_to_environment_subtree(guard_root, true, "HIGH")
	var hedge_mat := hedge_csg.material as ShaderMaterial
	var canopy_mat := canopy_csg.material as ShaderMaterial
	if not check(
		hedge_mat != null and hedge_mat.shader == fol_sh and hedge_mat.next_pass == null
		and is_equal_approx(float(hedge_mat.get_shader_parameter(&"gradient_min_y")), -0.75)
		and is_equal_approx(float(hedge_mat.get_shader_parameter(&"gradient_max_y")), 0.75)
		and canopy_mat != null and canopy_mat.shader == cel_sh and canopy_mat.next_pass == null,
		"HedgeRow_West must receive foliage_totk_shader while BusStop Canopy must stay non-foliage cel_toon_shader"
	):
		_cleanup_node(guard_root)
		return

	CelApplierScript.apply_to_environment_subtree(guard_root, false, "HIGH")
	if not check(hedge_csg.material == hedge_std and canopy_csg.material == canopy_std, "HedgeRow & Canopy CSG materials must restore cleanly"):
		_cleanup_node(guard_root)
		return
	_cleanup_node(guard_root)

	# ShaderPreviewStage load + state switching + clean free
	var preview_packed := load("res://scenes/tools/shader_preview_stage.tscn") as PackedScene
	if not check(preview_packed != null, "shader_preview_stage.tscn must load cleanly"):
		return
	var preview_inst := preview_packed.instantiate()
	if not check(preview_inst != null, "shader_preview_stage.tscn must instantiate"):
		return
	root.add_child(preview_inst)
	await process_frame
	preview_inst.call(&"apply_preview_state", "HIGH", "EVENING", true, 1.5)
	preview_inst.call(&"play_chibi_animation", "Cafe_Reaction", 0.3)
	preview_inst.call(&"set_tuning_param", "shadow_threshold", 0.52)
	preview_inst.call(&"set_view_mode", "SINGLE")
	preview_inst.call(&"set_view_mode", "DIORAMA")
	preview_inst.call(&"toggle_hud_visible")
	var report_txt := str(preview_inst.call(&"format_current_tuning_report"))
	if not check("shadow_threshold = 0.520" in report_txt, "ShaderPreviewStage tuning report must reflect updated shadow_threshold"):
		_cleanup_node(preview_inst)
		return
	preview_inst.call(&"apply_preview_state", "LOW", "MORNING", false, 0.0)
	_cleanup_node(preview_inst)

	# ------------------------------------------------------------------
	# 9. StylizedGrassField & PreviewAssetScanner
	# ------------------------------------------------------------------
	var GrassFieldScript := preload("res://scripts/hub/StylizedGrassField.gd")
	var grass := GrassFieldScript.new()
	grass.name = "TestGrassField"
	grass.auto_sync_settings = false
	var init_excl: Array[Rect2] = [Rect2(-2.0, -2.0, 4.0, 4.0)]
	grass.exclusion_rects = init_excl
	root.add_child(grass)
	await process_frame

	if not check(
		grass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and grass.multimesh != null
		and grass.multimesh.mesh != null,
		"StylizedGrassField must be MultiMeshInstance3D with cast_shadow = OFF"
	):
		_cleanup_node(grass)
		return

	var arrays := grass.multimesh.mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var all_up: bool = not normals.is_empty()
	for n in normals:
		if n.distance_to(Vector3.UP) > 0.001:
			all_up = false
			break
	if not check(all_up, "All grass blade vertex normals must point strictly Vector3.UP"):
		_cleanup_node(grass)
		return

	grass.call(&"apply_quality_tier", "LOW", true)
	var gmat_low := grass.call(&"get_grass_shader_material") as ShaderMaterial
	if not check(
		int(grass.call(&"get_active_instance_count")) == 300
		and gmat_low != null
		and is_equal_approx(float(gmat_low.get_shader_parameter(&"wind_strength")), 0.0)
		and is_equal_approx(float(gmat_low.get_shader_parameter(&"use_ramp_texture")), 0.0),
		"StylizedGrassField LOW must show 300 instances with wind=0 and ramp=0"
	):
		_cleanup_node(grass)
		return

	grass.call(&"apply_quality_tier", "MEDIUM", true)
	var gmat_med := grass.call(&"get_grass_shader_material") as ShaderMaterial
	if not check(
		int(grass.call(&"get_active_instance_count")) == 1500
		and float(gmat_med.get_shader_parameter(&"wind_strength")) > 0.03,
		"StylizedGrassField MEDIUM must show 1500 instances with mild wind"
	):
		_cleanup_node(grass)
		return

	grass.call(&"apply_quality_tier", "HIGH", true)
	var gmat_high := grass.call(&"get_grass_shader_material") as ShaderMaterial
	if not check(
		int(grass.call(&"get_active_instance_count")) == 4000
		and float(gmat_high.get_shader_parameter(&"wind_strength")) > 0.08
		and is_equal_approx(float(gmat_high.get_shader_parameter(&"use_upward_normal")), 1.0)
		and gmat_high.next_pass == null,
		"StylizedGrassField HIGH must show 4000 instances with full wind, upward normal, and no outline"
	):
		_cleanup_node(grass)
		return

	var ex_rect := Rect2(-2.0, -2.0, 4.0, 4.0)
	var excl_ok: bool = true
	var placed_pts: PackedVector3Array = grass.call(&"get_placed_positions")
	if placed_pts.size() != 4000:
		excl_ok = false
	for pt3 in placed_pts:
		if ex_rect.has_point(Vector2(pt3.x, pt3.z)):
			excl_ok = false
			break
	if not check(excl_ok, "StylizedGrassField exclusion_rects must leave excluded region grass-free"):
		_cleanup_node(grass)
		return
	_cleanup_node(grass)

	var Scanner := load("res://scripts/tools/PreviewAssetScanner.gd")
	if not check(
		not bool(Scanner.call(&"is_path_allowed", "_MX/Cafe/Hotsprings/gachamachine/Effect/Prefab/FX_a.glb"))
		and not bool(Scanner.call(&"is_path_allowed", "_MX/Cafe/Hotsprings/wall/FBX/OL_wall.glb"))
		and not bool(Scanner.call(&"is_path_allowed", "_MX/Cafe/Hotsprings/chair/FX_chair.glb"))
		and bool(Scanner.call(&"is_path_allowed", "_MX/Cafe/Hotsprings/wall/Prefab/my_hotsprings_01_wall_left.glb")),
		"PreviewAssetScanner filter must reject /Effect/, OL_*, and FX_*"
	):
		return

	var dev_dir: String = str(Scanner.get(&"DEFAULT_DEV_ASSETS_DIR"))
	if DirAccess.dir_exists_absolute(dev_dir):
		var entries: Array = Scanner.call(&"scan_dev_assets", dev_dir, true)
		if not check(entries.size() >= 15, "Expected >= 15 deduplicated valid dev GLBs, got %d" % entries.size()):
			return
		var found_bathtub: String = ""
		var has_forbidden: bool = false
		for e in entries:
			var rpath: String = str((e as Dictionary).get("rel_path", ""))
			var fname: String = str((e as Dictionary).get("name", "")).to_lower()
			if "/effect/" in rpath.to_lower() or fname.begins_with("ol_") or fname.begins_with("fx_"):
				has_forbidden = true
			if fname == "my_hotsprings_woodenbathtub.glb":
				found_bathtub = str((e as Dictionary).get("path", ""))
		if not check(not has_forbidden and not found_bathtub.is_empty(), "Dev GLB scan must omit forbidden assets and prefer textured FBX woodenbathtub"):
			return

		var tub_inst := Scanner.call(&"load_glb_instance", found_bathtub, true) as Node3D
		if not check(tub_inst != null, "Must load real woodenbathtub GLB cleanly"):
			return
		root.add_child(tub_inst)
		var aligned_aabb: AABB = Scanner.call(&"align_node_to_ground", tub_inst, false, true, 0.0)
		if not check(absf(aligned_aabb.position.y) < 0.02, "Ground alignment must place bottom at y=0.0, got %.3f" % aligned_aabb.position.y):
			_cleanup_node(tub_inst)
			return
		CelApplierScript.apply_to_environment_subtree(tub_inst, true, "HIGH")
		var tub_mi := _find_mi(tub_inst, "woodenbathtub")
		var tub_ov := tub_mi.get_surface_override_material(0) as ShaderMaterial if tub_mi != null else null
		if not check(
			tub_ov != null and tub_ov.shader == cel_sh and tub_ov.next_pass == null
			and tub_ov.get_shader_parameter(&"albedo_texture") != null,
			"Dev GLB environment cel-shading must keep albedo_texture and never add outlines"
		):
			_cleanup_node(tub_inst)
			return
		CelApplierScript.apply_to_environment_subtree(tub_inst, false, "HIGH")
		_cleanup_node(tub_inst)

	await process_frame
	if not check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= baseline_orphans, "test_totk_shader_pipeline must leave 0 orphan nodes"):
		return

	print("PASS: test_totk_shader_pipeline")
	quit(0)
