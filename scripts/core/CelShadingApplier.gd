# scripts/core/CelShadingApplier.gd
class_name CelShadingApplier
extends RefCounted

const CEL_SHADER := preload("res://shaders/cel_toon_shader.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline_shader.gdshader")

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

static func apply_to_subtree(root_node: Node, cel_enabled: bool, outline_enabled: bool) -> int:
	if root_node == null or not is_instance_valid(root_node):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if not _should_skip_mesh(mi):
				count += _apply_to_mesh_instance(mi, cel_enabled, outline_enabled)
		for child in cur.get_children():
			stack.append(child)
	return count

static func _should_skip_mesh(mi: MeshInstance3D) -> bool:
	var n: String = str(mi.name)
	if n in SKIP_MESH_NAMES or n.begins_with("HPBar"):
		return true
	return false

static func _apply_to_mesh_instance(mi: MeshInstance3D, cel_enabled: bool, outline_enabled: bool) -> int:
	if mi.mesh == null:
		return 0
	var surf_count: int = mi.mesh.get_surface_count()
	if surf_count <= 0:
		return 0

	var orig_overrides: Array = []
	if mi.has_meta(&"_cel_has_orig") and bool(mi.get_meta(&"_cel_has_orig")):
		var raw_orig: Variant = mi.get_meta(&"_cel_orig_overrides", [])
		if raw_orig is Array:
			orig_overrides = raw_orig as Array
	else:
		for s in range(surf_count):
			orig_overrides.append(mi.get_surface_override_material(s))
		mi.set_meta(&"_cel_orig_overrides", orig_overrides)
		mi.set_meta(&"_cel_has_orig", true)

	var affected: int = 0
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
		if base_mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			continue
		if base_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			continue

		var cel_mat := ShaderMaterial.new()
		cel_mat.shader = CEL_SHADER
		cel_mat.set_shader_parameter(&"albedo_color", base_mat.albedo_color)
		if base_mat.albedo_texture != null:
			cel_mat.set_shader_parameter(&"albedo_texture", base_mat.albedo_texture)
		var scissor: float = 0.0
		if base_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			scissor = maxf(0.01, base_mat.alpha_scissor_threshold)
		cel_mat.set_shader_parameter(&"alpha_scissor_threshold", scissor)

		if outline_enabled:
			var out_mat := ShaderMaterial.new()
			out_mat.shader = OUTLINE_SHADER
			out_mat.set_shader_parameter(&"outline_width", 0.006)
			out_mat.set_shader_parameter(&"outline_color", Color(0.12, 0.12, 0.16, 1.0))
			cel_mat.next_pass = out_mat
		else:
			cel_mat.next_pass = null

		mi.set_surface_override_material(s, cel_mat)
		affected += 1

	if affected > 0 and DisplayServer.get_name() == "headless" and not mi.has_meta(&"_cel_exit_wired"):
		mi.set_meta(&"_cel_exit_wired", true)
		if not mi.tree_exiting.is_connected(_on_mesh_tree_exiting):
			mi.tree_exiting.connect(_on_mesh_tree_exiting.bind(mi))

	return affected

static func _on_mesh_tree_exiting(mi: MeshInstance3D) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	_apply_to_mesh_instance(mi, false, false)

static func apply_environment_settings(world_env: WorldEnvironment, dir_light: DirectionalLight3D, settings_mgr: Node) -> void:
	var bloom_on: bool = true
	var dof_on: bool = false
	var shadow_val: int = 2
	if settings_mgr != null and is_instance_valid(settings_mgr):
		if &"bloom_enabled" in settings_mgr:
			bloom_on = bool(settings_mgr.get(&"bloom_enabled"))
		if &"dof_enabled" in settings_mgr:
			dof_on = bool(settings_mgr.get(&"dof_enabled"))
		if &"shadow_tier" in settings_mgr:
			shadow_val = int(settings_mgr.get(&"shadow_tier"))

	if world_env != null and is_instance_valid(world_env):
		if world_env.environment != null:
			world_env.environment.glow_enabled = bloom_on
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
