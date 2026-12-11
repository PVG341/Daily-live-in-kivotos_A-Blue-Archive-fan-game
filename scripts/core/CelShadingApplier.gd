# scripts/core/CelShadingApplier.gd
class_name CelShadingApplier
extends RefCounted

const CEL_SHADER := preload("res://shaders/cel_toon_shader.gdshader")
const CEL_DOUBLESIDED_SHADER := preload("res://shaders/cel_toon_doublesided_shader.gdshader")
const CEL_CUTOUT_SHADER := preload("res://shaders/cel_toon_cutout_shader.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/foliage_totk_shader.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline_shader.gdshader")
const TOON_RAMP := preload("res://assets/shaders/totk_toon_ramp.tres")

const _FOLIAGE_NAME_KEYWORDS: Array[String] = [
	"foliage",
	"hedgerow",
	"treeleaf",
	"bush",
	"grass",
	"ficusleaf",
]

const SKIP_MESH_NAMES: Array[String] = [
	"HaloMesh",
	"SelectionRing",
	"AttackRangeRing",
	"TargetReticle",
	"OrderStatusPillar",
	"HPBar3D",
	"HPBarBG",
	"HPBarFill",
	"FloorRing",
	"EnemyFactionRing",
	"BuildHoverTile",
	"GhostPreview",
]

const _ENV_SKIP_SUBTREE_NAMES: Array[String] = [
	"Sensei",
	"VisitingStudents",
	"DailyPickups",
	"ShittimChestSpaceManager",
	"ShittimChestRoot",
	"Angel24Clerk",
	"Angel24ClerkNPC",
	"MasterShibaNPC",
	"ShibaClerkNPC",
	"UnitsContainer",
	"EnemiesContainer",
	"EffectsContainer",
	"BuildGridOverlay",
	"GhostPreview",
	"UIContainer",
	"CombatUIOverlay",
	"CombatHUD",
]

static func _resolve_quality_tier(explicit_tier: String) -> String:
	var t := explicit_tier.strip_edges().to_upper()
	if t == "LOW" or t == "MEDIUM" or t == "HIGH":
		return t
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and is_instance_valid(sm) and &"active_preset" in sm:
			var preset := str(sm.get(&"active_preset")).strip_edges().to_upper()
			if preset == "LOW" or preset == "MEDIUM" or preset == "HIGH":
				return preset
	return "MEDIUM"

static func _has_skip_cel_guard(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return true
	if node.is_in_group(&"skip_cel_applier"):
		return true
	if node is GeometryInstance3D and (node as GeometryInstance3D).material_override is ShaderMaterial:
		return true
	return false

static func apply_to_subtree(
	root_node: Node,
	cel_enabled: bool,
	outline_enabled: bool,
	quality_tier: String = ""
) -> int:
	if root_node == null or not is_instance_valid(root_node):
		return 0
	var tier := _resolve_quality_tier(quality_tier)
	var count: int = 0
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _has_skip_cel_guard(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if not _should_skip_mesh(mi):
				count += _apply_to_mesh_instance(mi, cel_enabled, outline_enabled, tier)
		for child in cur.get_children():
			stack.append(child)
	return count

static func _should_skip_mesh(mi: MeshInstance3D) -> bool:
	if _has_skip_cel_guard(mi):
		return true
	var n: String = str(mi.name)
	if n in SKIP_MESH_NAMES or n.begins_with("HPBar"):
		return true
	return false

static func _classify_surface(mi: MeshInstance3D, base_mat: BaseMaterial3D) -> String:
	var mname: String = str(mi.name).to_lower()
	var rname: String = str(base_mat.resource_name).to_lower()
	if "halo" in mname or "halo" in rname:
		return "HALO"
	if mname.begins_with("mouth_") or "eyemouth" in rname or "mouth_" in rname or "eyebrow" in rname:
		return "EYE_MOUTH"
	if "_face" in rname or rname == "face" or "face" in mname:
		return "FACE"
	if "hair" in rname or "hair" in mname:
		return "HAIR"
	return "BODY"

static func _derive_outline_color(albedo: Color) -> Color:
	var dark_tint := Color(albedo.r * 0.34, albedo.g * 0.32, albedo.b * 0.42, 1.0)
	var cool_ink := Color(0.14, 0.13, 0.22, 1.0)
	return dark_tint.lerp(cool_ink, 0.55)

static func _apply_to_mesh_instance(
	mi: MeshInstance3D,
	cel_enabled: bool,
	outline_enabled: bool,
	tier: String = "MEDIUM"
) -> int:
	if mi.mesh == null:
		return 0
	var surf_count: int = mi.mesh.get_surface_count()
	if surf_count <= 0:
		return 0

	var orig_overrides: Array = []
	var orig_cast_shadow: int = int(mi.cast_shadow)
	if mi.has_meta(&"_cel_has_orig") and bool(mi.get_meta(&"_cel_has_orig")):
		var raw_orig: Variant = mi.get_meta(&"_cel_orig_overrides", [])
		if raw_orig is Array:
			orig_overrides = raw_orig as Array
		orig_cast_shadow = int(mi.get_meta(&"_cel_orig_cast_shadow", orig_cast_shadow))
	else:
		for s in range(surf_count):
			orig_overrides.append(mi.get_surface_override_material(s))
		mi.set_meta(&"_cel_orig_overrides", orig_overrides)
		mi.set_meta(&"_cel_orig_cast_shadow", orig_cast_shadow)
		mi.set_meta(&"_cel_has_orig", true)

	var affected: int = 0
	var styled_groups: Array[String] = []
	var use_ramp: float = 1.0 if tier != "LOW" else 0.0
	var fade_enabled: float = 1.0 if tier == "HIGH" else 0.0

	for s in range(surf_count):
		var orig_ov: Material = (orig_overrides[s] as Material) if s < orig_overrides.size() and orig_overrides[s] is Material else null
		if not cel_enabled:
			mi.set_surface_override_material(s, orig_ov)
			affected += 1
			continue

		var src_mat: Material = orig_ov if orig_ov != null else mi.mesh.surface_get_material(s)
		if not (src_mat is BaseMaterial3D):
			continue
		var base_mat := src_mat as BaseMaterial3D
		if base_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			continue

		var surf_group: String = _classify_surface(mi, base_mat)
		if surf_group != "HALO" and base_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			continue

		styled_groups.append(surf_group)

		if surf_group == "HALO":
			var halo_mat := StandardMaterial3D.new()
			halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			halo_mat.disable_receive_shadows = true
			halo_mat.albedo_color = base_mat.albedo_color
			halo_mat.albedo_texture = base_mat.albedo_texture
			halo_mat.cull_mode = base_mat.cull_mode
			halo_mat.transparency = base_mat.transparency
			halo_mat.alpha_scissor_threshold = base_mat.alpha_scissor_threshold
			halo_mat.next_pass = null
			mi.set_surface_override_material(s, halo_mat)
			affected += 1
			continue

		var is_cutout: bool = base_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		var is_double_sided: bool = base_mat.cull_mode == BaseMaterial3D.CULL_DISABLED
		var cel_mat := ShaderMaterial.new()
		if is_cutout:
			cel_mat.shader = CEL_CUTOUT_SHADER
		elif is_double_sided:
			cel_mat.shader = CEL_DOUBLESIDED_SHADER
		else:
			cel_mat.shader = CEL_SHADER

		cel_mat.set_shader_parameter(&"albedo_color", base_mat.albedo_color)
		if base_mat.albedo_texture != null:
			cel_mat.set_shader_parameter(&"albedo_texture", base_mat.albedo_texture)
		var scissor: float = maxf(0.01, base_mat.alpha_scissor_threshold) if is_cutout else 0.0
		cel_mat.set_shader_parameter(&"alpha_scissor_threshold", scissor)
		cel_mat.set_shader_parameter(&"use_ramp_texture", use_ramp)
		cel_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
		cel_mat.set_shader_parameter(&"use_global_palette", 0.0)
		cel_mat.set_shader_parameter(&"rim_color", Color(1.0, 0.96, 0.86, 1.0))
		cel_mat.set_shader_parameter(&"rim_power", 2.6)
		cel_mat.set_shader_parameter(&"rim_threshold", 0.45)

		var want_outline: bool = outline_enabled
		var out_width: float = 0.0045
		var out_color: Color = _derive_outline_color(base_mat.albedo_color)

		match surf_group:
			"EYE_MOUTH":
				cel_mat.set_shader_parameter(&"face_shading_softness", 0.65)
				cel_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.08)
				cel_mat.set_shader_parameter(&"shadow_color", Color(0.62, 0.64, 0.82, 1.0))
				cel_mat.set_shader_parameter(&"shadow_threshold", 0.40)
				cel_mat.set_shader_parameter(&"shadow_smoothness", 0.14)
				cel_mat.set_shader_parameter(&"rim_strength", 0.0)
				want_outline = false
			"FACE":
				cel_mat.set_shader_parameter(&"face_shading_softness", 0.50)
				cel_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.18)
				cel_mat.set_shader_parameter(&"shadow_color", Color(0.68, 0.64, 0.80, 1.0))
				cel_mat.set_shader_parameter(&"shadow_threshold", 0.42)
				cel_mat.set_shader_parameter(&"shadow_smoothness", 0.12)
				var face_rim: float = 0.14 if tier == "HIGH" else (0.06 if tier == "MEDIUM" else 0.0)
				cel_mat.set_shader_parameter(&"rim_strength", face_rim)
				out_width = 0.0028
				out_color = _derive_outline_color(Color(0.88, 0.72, 0.68, 1.0))
			"HAIR":
				cel_mat.set_shader_parameter(&"face_shading_softness", 0.0)
				cel_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.75)
				cel_mat.set_shader_parameter(&"shadow_color", Color(0.54, 0.56, 0.78, 1.0) if tier != "LOW" else Color(0.60, 0.62, 0.80, 1.0))
				cel_mat.set_shader_parameter(&"shadow_threshold", 0.45)
				cel_mat.set_shader_parameter(&"shadow_smoothness", 0.08)
				var hair_rim: float = 0.28 if tier == "HIGH" else (0.12 if tier == "MEDIUM" else 0.0)
				cel_mat.set_shader_parameter(&"rim_strength", hair_rim)
			_:
				cel_mat.set_shader_parameter(&"face_shading_softness", 0.0)
				cel_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.85)
				cel_mat.set_shader_parameter(&"shadow_color", Color(0.54, 0.56, 0.78, 1.0) if tier != "LOW" else Color(0.60, 0.62, 0.80, 1.0))
				cel_mat.set_shader_parameter(&"shadow_threshold", 0.45)
				cel_mat.set_shader_parameter(&"shadow_smoothness", 0.08)
				var body_rim: float = 0.28 if tier == "HIGH" else (0.12 if tier == "MEDIUM" else 0.0)
				cel_mat.set_shader_parameter(&"rim_strength", body_rim)

		if want_outline:
			var out_mat := ShaderMaterial.new()
			out_mat.shader = OUTLINE_SHADER
			out_mat.set_shader_parameter(&"outline_width", out_width)
			out_mat.set_shader_parameter(&"outline_color", out_color)
			out_mat.set_shader_parameter(&"distance_fade_enabled", fade_enabled)
			out_mat.set_shader_parameter(&"fade_start_dist", 3.0)
			out_mat.set_shader_parameter(&"fade_end_dist", 22.0)
			out_mat.set_shader_parameter(&"min_width_scale", 0.20)
			cel_mat.next_pass = out_mat
		else:
			cel_mat.next_pass = null

		mi.set_surface_override_material(s, cel_mat)
		affected += 1

	if not cel_enabled:
		mi.cast_shadow = orig_cast_shadow as GeometryInstance3D.ShadowCastingSetting
	elif not styled_groups.is_empty():
		var all_shadowless: bool = true
		for g in styled_groups:
			if g != "HALO" and g != "EYE_MOUTH":
				all_shadowless = false
				break
		if all_shadowless:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = orig_cast_shadow as GeometryInstance3D.ShadowCastingSetting

	if affected > 0 and DisplayServer.get_name() == "headless" and not mi.has_meta(&"_cel_exit_wired"):
		mi.set_meta(&"_cel_exit_wired", true)
		if not mi.tree_exiting.is_connected(_on_mesh_tree_exiting):
			mi.tree_exiting.connect(_on_mesh_tree_exiting.bind(mi))

	return affected

static func _should_skip_env_subtree(node: Node) -> bool:
	if node is CharacterBody3D:
		return true
	if node.has_method(&"refresh_visual_settings"):
		return true
	if &"pickup_id" in node:
		return true
	var n: String = str(node.name)
	if n in _ENV_SKIP_SUBTREE_NAMES:
		return true
	if n.begins_with("SectorGate") or n.begins_with("StudentNPC_") or n.begins_with("DistrictClerk"):
		return true
	return false

static func _is_env_material_skippable(src_mat: Material) -> bool:
	if src_mat == null:
		return false
	if src_mat is ShaderMaterial:
		return true
	if not (src_mat is BaseMaterial3D):
		return true
	var bm := src_mat as BaseMaterial3D
	if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		return true
	if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return true
	if bm.emission_enabled:
		return true
	return false

static func _build_env_cel_material(base_mat: BaseMaterial3D, tier: String) -> ShaderMaterial:
	var albedo := Color(0.85, 0.85, 0.88, 1.0)
	var tex: Texture2D = null
	var is_cutout := false
	var is_double_sided := false
	var scissor := 0.0
	if base_mat != null:
		albedo = base_mat.albedo_color
		tex = base_mat.albedo_texture
		is_cutout = (base_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
		is_double_sided = (base_mat.cull_mode == BaseMaterial3D.CULL_DISABLED)
		scissor = maxf(0.01, base_mat.alpha_scissor_threshold) if is_cutout else 0.0

	var cel_mat := ShaderMaterial.new()
	if is_cutout:
		cel_mat.shader = CEL_CUTOUT_SHADER
	elif is_double_sided:
		cel_mat.shader = CEL_DOUBLESIDED_SHADER
	else:
		cel_mat.shader = CEL_SHADER

	cel_mat.set_shader_parameter(&"albedo_color", albedo)
	if tex != null:
		cel_mat.set_shader_parameter(&"albedo_texture", tex)
	cel_mat.set_shader_parameter(&"alpha_scissor_threshold", scissor)
	cel_mat.set_shader_parameter(&"use_ramp_texture", 1.0 if tier != "LOW" else 0.0)
	cel_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	cel_mat.set_shader_parameter(&"use_global_palette", 0.0)
	cel_mat.set_shader_parameter(&"shadow_color", Color(0.42, 0.46, 0.68, 1.0) if tier != "LOW" else Color(0.48, 0.52, 0.72, 1.0))
	cel_mat.set_shader_parameter(&"shadow_threshold", 0.45)
	cel_mat.set_shader_parameter(&"shadow_smoothness", 0.08)
	cel_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.85 if tier != "LOW" else 0.50)
	cel_mat.set_shader_parameter(&"face_shading_softness", 0.0)
	cel_mat.set_shader_parameter(&"rim_strength", 0.0)
	cel_mat.set_shader_parameter(&"rim_color", Color(1.0, 0.96, 0.86, 1.0))
	cel_mat.set_shader_parameter(&"rim_power", 2.6)
	cel_mat.set_shader_parameter(&"rim_threshold", 0.45)
	cel_mat.next_pass = null
	return cel_mat

static func _is_foliage_node(node: Node) -> bool:
	if node.is_in_group(&"foliage"):
		return true
	if node.has_meta(&"is_foliage") and bool(node.get_meta(&"is_foliage")):
		return true
	var low_name: String = str(node.name).to_lower()
	for kw in _FOLIAGE_NAME_KEYWORDS:
		if kw in low_name:
			return true
	return false

static func _get_node_local_y_bounds(node: Node) -> Vector2:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb: AABB = mi.mesh.get_aabb()
			return Vector2(aabb.position.y, aabb.position.y + maxf(0.01, aabb.size.y))
	elif node is CSGBox3D:
		var hy: float = maxf(0.005, (node as CSGBox3D).size.y * 0.5)
		return Vector2(-hy, hy)
	elif node is CSGCylinder3D:
		var hy: float = maxf(0.005, (node as CSGCylinder3D).height * 0.5)
		return Vector2(-hy, hy)
	elif node is CSGSphere3D:
		var r: float = maxf(0.005, (node as CSGSphere3D).radius)
		return Vector2(-r, r)
	elif node is VisualInstance3D:
		var aabb_v: AABB = (node as VisualInstance3D).get_aabb()
		return Vector2(aabb_v.position.y, aabb_v.position.y + maxf(0.01, aabb_v.size.y))
	return Vector2(0.0, 1.5)

static func _build_foliage_cel_material(node: Node, base_mat: BaseMaterial3D, tier: String) -> ShaderMaterial:
	var root_col := Color(0.18, 0.44, 0.26, 1.0)
	var tip_col := Color(0.56, 0.82, 0.36, 1.0)
	if base_mat != null:
		var c: Color = base_mat.albedo_color
		root_col = Color(c.r * 0.58, c.g * 0.68, c.b * 0.72, 1.0)
		tip_col = Color(minf(1.0, c.r * 1.45 + 0.16), minf(1.0, c.g * 1.28 + 0.14), minf(1.0, c.b * 0.92 + 0.04), 1.0)
	if node.has_meta(&"foliage_root_color") and node.get_meta(&"foliage_root_color") is Color:
		root_col = node.get_meta(&"foliage_root_color") as Color
	if node.has_meta(&"foliage_tip_color") and node.get_meta(&"foliage_tip_color") is Color:
		tip_col = node.get_meta(&"foliage_tip_color") as Color

	var bounds: Vector2 = _get_node_local_y_bounds(node)
	var wind_val: float = 0.0 if tier == "LOW" else (0.09 if tier == "HIGH" else 0.04)

	var fol_mat := ShaderMaterial.new()
	fol_mat.shader = FOLIAGE_SHADER
	fol_mat.set_shader_parameter(&"root_color", root_col)
	fol_mat.set_shader_parameter(&"tip_color", tip_col)
	fol_mat.set_shader_parameter(&"gradient_min_y", bounds.x)
	fol_mat.set_shader_parameter(&"gradient_max_y", bounds.y)
	fol_mat.set_shader_parameter(&"gradient_power", 0.95)
	if base_mat != null and base_mat.albedo_texture != null:
		fol_mat.set_shader_parameter(&"albedo_texture", base_mat.albedo_texture)
		fol_mat.set_shader_parameter(&"use_albedo_texture", 1.0)
	else:
		fol_mat.set_shader_parameter(&"use_albedo_texture", 0.0)
	fol_mat.set_shader_parameter(&"wind_strength", wind_val)
	fol_mat.set_shader_parameter(&"wind_speed", 1.8)
	fol_mat.set_shader_parameter(&"wind_direction", Vector2(1.0, 0.45))
	fol_mat.set_shader_parameter(&"wind_time_offset", 0.0)
	fol_mat.set_shader_parameter(&"shadow_color", Color(0.42, 0.46, 0.68, 1.0) if tier != "LOW" else Color(0.48, 0.52, 0.72, 1.0))
	fol_mat.set_shader_parameter(&"shadow_threshold", 0.45)
	fol_mat.set_shader_parameter(&"shadow_smoothness", 0.08)
	fol_mat.set_shader_parameter(&"use_ramp_texture", 1.0 if tier != "LOW" else 0.0)
	fol_mat.set_shader_parameter(&"toon_ramp", TOON_RAMP)
	fol_mat.set_shader_parameter(&"shadow_attenuation_weight", 0.80 if tier != "LOW" else 0.50)
	fol_mat.next_pass = null
	return fol_mat

static func apply_to_environment_subtree(
	root_node: Node,
	cel_enabled: bool,
	quality_tier: String = ""
) -> int:
	if root_node == null or not is_instance_valid(root_node):
		return 0
	var tier := _resolve_quality_tier(quality_tier)
	var count: int = 0
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _has_skip_cel_guard(cur):
			continue
		if cur != root_node and _should_skip_env_subtree(cur):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if not _should_skip_mesh(mi):
				count += _apply_env_to_mesh_instance(mi, cel_enabled, tier)
		elif cur is CSGPrimitive3D:
			count += _apply_env_to_csg(cur as CSGPrimitive3D, cel_enabled, tier)
		for child in cur.get_children():
			stack.append(child)
	return count

static func _apply_env_to_mesh_instance(
	mi: MeshInstance3D,
	cel_enabled: bool,
	tier: String = "MEDIUM"
) -> int:
	if _has_skip_cel_guard(mi):
		return 0
	if mi.mesh == null:
		return 0
	var surf_count: int = mi.mesh.get_surface_count()
	if surf_count <= 0:
		return 0

	var orig_overrides: Array = []
	var orig_cast_shadow: int = int(mi.cast_shadow)
	if mi.has_meta(&"_cel_has_orig") and bool(mi.get_meta(&"_cel_has_orig")):
		var raw_orig: Variant = mi.get_meta(&"_cel_orig_overrides", [])
		if raw_orig is Array:
			orig_overrides = raw_orig as Array
		orig_cast_shadow = int(mi.get_meta(&"_cel_orig_cast_shadow", orig_cast_shadow))
	else:
		for s in range(surf_count):
			orig_overrides.append(mi.get_surface_override_material(s))
		mi.set_meta(&"_cel_orig_overrides", orig_overrides)
		mi.set_meta(&"_cel_orig_cast_shadow", orig_cast_shadow)
		mi.set_meta(&"_cel_has_orig", true)

	var is_foliage: bool = _is_foliage_node(mi)
	var affected: int = 0
	for s in range(surf_count):
		var orig_ov: Material = (orig_overrides[s] as Material) if s < orig_overrides.size() and orig_overrides[s] is Material else null
		if not cel_enabled:
			mi.set_surface_override_material(s, orig_ov)
			affected += 1
			continue

		var src_mat: Material = orig_ov if orig_ov != null else mi.mesh.surface_get_material(s)
		if _is_env_material_skippable(src_mat):
			continue

		var cel_mat: ShaderMaterial = _build_foliage_cel_material(mi, src_mat as BaseMaterial3D, tier) if is_foliage else _build_env_cel_material(src_mat as BaseMaterial3D, tier)
		mi.set_surface_override_material(s, cel_mat)
		affected += 1

	if affected > 0 and DisplayServer.get_name() == "headless" and not mi.has_meta(&"_cel_exit_wired"):
		mi.set_meta(&"_cel_exit_wired", true)
		if not mi.tree_exiting.is_connected(_on_mesh_tree_exiting):
			mi.tree_exiting.connect(_on_mesh_tree_exiting.bind(mi))

	return affected

static func _apply_env_to_csg(
	csg: CSGPrimitive3D,
	cel_enabled: bool,
	tier: String = "MEDIUM"
) -> int:
	if _has_skip_cel_guard(csg):
		return 0
	var orig_mat: Material = null
	if csg.has_meta(&"_cel_has_orig_csg") and bool(csg.get_meta(&"_cel_has_orig_csg")):
		var raw_orig: Variant = csg.get_meta(&"_cel_orig_csg_mat", null)
		if raw_orig is Material:
			orig_mat = raw_orig as Material
	else:
		orig_mat = csg.material
		csg.set_meta(&"_cel_orig_csg_mat", orig_mat)
		csg.set_meta(&"_cel_has_orig_csg", true)

	if not cel_enabled:
		csg.material = orig_mat
		return 1

	if _is_env_material_skippable(orig_mat):
		return 0

	if _is_foliage_node(csg):
		csg.material = _build_foliage_cel_material(csg, orig_mat as BaseMaterial3D, tier)
	else:
		csg.material = _build_env_cel_material(orig_mat as BaseMaterial3D, tier)

	if DisplayServer.get_name() == "headless" and not csg.has_meta(&"_cel_csg_exit_wired"):
		csg.set_meta(&"_cel_csg_exit_wired", true)
		if not csg.tree_exiting.is_connected(_on_csg_tree_exiting):
			csg.tree_exiting.connect(_on_csg_tree_exiting.bind(csg))

	return 1

static func _on_csg_tree_exiting(csg: CSGPrimitive3D) -> void:
	if csg == null or not is_instance_valid(csg):
		return
	_apply_env_to_csg(csg, false, "MEDIUM")

static func _on_mesh_tree_exiting(mi: MeshInstance3D) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	_apply_to_mesh_instance(mi, false, false, "MEDIUM")

static func apply_environment_settings(
	world_env: WorldEnvironment,
	dir_light: DirectionalLight3D,
	settings_mgr: Node,
	is_combat: bool = false
) -> void:
	var bloom_on: bool = true
	var dof_on: bool = false
	var shadow_val: int = 2
	var tier: String = ""
	if settings_mgr != null and is_instance_valid(settings_mgr):
		if &"bloom_enabled" in settings_mgr:
			bloom_on = bool(settings_mgr.get(&"bloom_enabled"))
		if &"dof_enabled" in settings_mgr:
			dof_on = bool(settings_mgr.get(&"dof_enabled"))
		if &"shadow_tier" in settings_mgr:
			shadow_val = int(settings_mgr.get(&"shadow_tier"))
		if &"active_preset" in settings_mgr:
			tier = str(settings_mgr.get(&"active_preset")).strip_edges().to_upper()
	if tier != "LOW" and tier != "MEDIUM" and tier != "HIGH":
		if shadow_val <= 0:
			tier = "LOW"
		elif shadow_val >= 3:
			tier = "HIGH"
		else:
			tier = "MEDIUM"

	if world_env != null and is_instance_valid(world_env):
		if world_env.environment != null:
			var env: Environment = world_env.environment
			match tier:
				"LOW":
					env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
					env.tonemap_exposure = 1.0
					env.glow_enabled = bloom_on
				"HIGH":
					env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
					env.tonemap_exposure = 1.0
					env.tonemap_white = 4.0
					env.glow_enabled = bloom_on
					env.glow_intensity = 0.50
					env.glow_bloom = 0.12
					env.glow_hdr_threshold = 1.35
				_:
					env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
					env.tonemap_exposure = 1.0
					env.tonemap_white = 4.0
					env.glow_enabled = bloom_on
					env.glow_intensity = 0.32
					env.glow_bloom = 0.06
					env.glow_hdr_threshold = 1.45

			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_depth_curve = 1.25
			if is_combat:
				env.fog_depth_begin = 58.0
				env.fog_depth_end = 220.0
				env.fog_density = 0.36
				env.fog_sky_affect = 0.15
				env.fog_light_color = Color(0.72, 0.86, 0.98)
			else:
				env.fog_depth_begin = 45.0
				env.fog_depth_end = 195.0
				env.fog_density = 0.48
				env.fog_sky_affect = 0.18
			env.fog_enabled = (tier == "HIGH")

		if dof_on:
			var cam_attr := world_env.camera_attributes as CameraAttributesPractical
			if cam_attr == null:
				cam_attr = CameraAttributesPractical.new()
				world_env.camera_attributes = cam_attr
			cam_attr.dof_blur_far_enabled = true
			cam_attr.dof_blur_far_distance = 32.0
			cam_attr.dof_blur_amount = 0.08
		elif world_env.camera_attributes is CameraAttributesPractical:
			(world_env.camera_attributes as CameraAttributesPractical).dof_blur_far_enabled = false

	if dir_light != null and is_instance_valid(dir_light):
		dir_light.shadow_enabled = (shadow_val > 0)
		if dir_light.shadow_enabled:
			dir_light.shadow_bias = 0.04
			dir_light.shadow_normal_bias = 1.6
