# scripts/hub/HubStudentNPC.gd
class_name HubStudentNPC
extends InteractableBase

signal student_interacted(npc: HubStudentNPC)

const PLACEHOLDER_NORMAL_MODEL: String = "res://assets/placeholders/placeholder_normal.glb"
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const ChibiAnimScript := preload("res://scripts/combat/ChibiAnimationController.gd")
const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")

var student_id: String = ""
var display_name: String = "Học sinh"
var club_name: String = "Schale"
var current_skin_id: String = "default"
var current_bond_level: int = 1
var profile_data: Dictionary = {}

var _catalog := StudentCatalogServiceScript.new()
var _visual_root: Node3D = null
var _body_mat: StandardMaterial3D = null
var _accent_mat: StandardMaterial3D = null
var _hair_mat: StandardMaterial3D = null
var _halo_mat: StandardMaterial3D = null
var _halo_mesh: MeshInstance3D = null
var _nameplate: Label3D = null
var _collision_shape: CollisionShape3D = null
var _custom_model_instance: Node = null
var _anim_ctrl: Node = null
var _bob_phase: float = 0.0
var _active_body_color: Color = Color(0.45, 0.72, 0.95)
var _home_rotation_y: float = 0.0
var _target_rotation_y: float = 0.0
var _has_facing_override: bool = false
var _head_tilt_z: float = 0.0
var _head_tilt_x: float = 0.0
var _target_tilt_z: float = 0.0
var _target_tilt_x: float = 0.0

func _init() -> void:
	interaction_prompt = "[E] Nói chuyện"
	monitoring = true
	monitorable = true

func _ready() -> void:
	_ensure_collision()
	_ensure_visual_nodes()
	_refresh_visual_appearance()

func _process(delta: float) -> void:
	_bob_phase += delta * 2.2
	if _halo_mesh != null and is_instance_valid(_halo_mesh):
		_halo_mesh.position.y = 1.56 + sin(_bob_phase) * 0.025
		_halo_mesh.rotation.y += delta * 0.45
	if _visual_root != null and is_instance_valid(_visual_root):
		if _custom_model_instance != null and is_instance_valid(_custom_model_instance):
			_visual_root.position.y = 0.0
		else:
			_visual_root.position.y = sin(_bob_phase * 0.65) * 0.012
	var rot_target: float = _target_rotation_y if _has_facing_override else _home_rotation_y
	if _has_facing_override or absf(wrapf(rot_target - rotation.y, -PI, PI)) > 0.002:
		rotation.y = lerp_angle(rotation.y, rot_target, minf(1.0, delta * 9.0))
	_head_tilt_z = lerpf(_head_tilt_z, _target_tilt_z, minf(1.0, delta * 12.0))
	_head_tilt_x = lerpf(_head_tilt_x, _target_tilt_x, minf(1.0, delta * 12.0))
	if _custom_model_instance != null and is_instance_valid(_custom_model_instance) and _custom_model_instance is Node3D:
		var c3d := _custom_model_instance as Node3D
		c3d.rotation.z = _head_tilt_z
		c3d.rotation.x = _head_tilt_x
		c3d.scale = Vector3.ONE * 1.1
	elif _visual_root != null and is_instance_valid(_visual_root):
		var proxy_head := _visual_root.get_node_or_null("HeadMesh") as Node3D
		if proxy_head != null:
			proxy_head.rotation.z = _head_tilt_z
			proxy_head.rotation.x = _head_tilt_x
			proxy_head.scale = Vector3.ONE

func setup_student(
	p_student_id: String,
	bond_level: int = 1,
	skin_id: String = "default",
	mod_loader: Node = null
) -> void:
	student_id = p_student_id
	profile_data = _catalog.get_student_profile(student_id, mod_loader)
	display_name = str(profile_data.get("student_name", student_id.capitalize()))
	club_name = str(profile_data.get("club", "Schale"))
	current_bond_level = maxi(1, bond_level)
	current_skin_id = skin_id if not skin_id.is_empty() else "default"
	interaction_prompt = "[E] Trò chuyện với %s" % display_name
	_bob_phase = float(absi(student_id.hash()) % 100) * 0.06
	_ensure_collision()
	_ensure_visual_nodes()
	apply_skin(current_skin_id, mod_loader)
	refresh_bond_display(current_bond_level)

func apply_skin(skin_id: String, mod_loader: Node = null) -> void:
	current_skin_id = skin_id if not skin_id.is_empty() else "default"
	var skin_def: Dictionary = _catalog.get_skin_definition(student_id, current_skin_id, mod_loader)
	_active_body_color = skin_def.get("body_color", profile_data.get("body_color", Color(0.45, 0.72, 0.95)))
	var accent_col: Color = skin_def.get("accent_color", profile_data.get("accent_color", Color(0.24, 0.30, 0.44)))
	var halo_col: Color = skin_def.get("halo_color", profile_data.get("halo_color", Color(0.55, 0.92, 1.0)))

	_ensure_visual_nodes()
	if _body_mat != null:
		_body_mat.albedo_color = _active_body_color
	if _accent_mat != null:
		_accent_mat.albedo_color = accent_col
	if _hair_mat != null:
		var base_body: Color = profile_data.get("body_color", _active_body_color)
		_hair_mat.albedo_color = base_body.lerp(Color(0.18, 0.20, 0.28), 0.25)
	if _halo_mat != null:
		_halo_mat.albedo_color = halo_col

	_try_load_custom_model()
	_refresh_visual_appearance()
	refresh_visual_settings()

func refresh_visual_settings(settings_override: Node = null) -> void:
	var sm: Node = settings_override
	if sm == null and is_inside_tree():
		sm = get_node_or_null("/root/SettingsManager")
	var cel_on: bool = true
	var outline_on: bool = true
	var tier: String = ""
	if sm != null and is_instance_valid(sm):
		if &"cel_shading_enabled" in sm:
			cel_on = bool(sm.get(&"cel_shading_enabled"))
		if &"outline_enabled" in sm:
			outline_on = bool(sm.get(&"outline_enabled"))
		if &"active_preset" in sm:
			tier = str(sm.get(&"active_preset"))
	if _visual_root != null and is_instance_valid(_visual_root):
		CelShadingApplierScript.apply_to_subtree(_visual_root, cel_on, outline_on, tier)

func refresh_bond_display(bond_level: int) -> void:
	current_bond_level = maxi(1, bond_level)
	_ensure_visual_nodes()
	if _nameplate != null:
		_nameplate.text = "%s\n★ Bond Lv.%d" % [display_name, current_bond_level]
		if current_skin_id != "default":
			var skin_def: Dictionary = _catalog.get_skin_definition(student_id, current_skin_id)
			_nameplate.text += "\n[%s]" % str(skin_def.get("label", current_skin_id))

func set_nameplate_visible(p_visible: bool) -> void:
	if _nameplate != null and is_instance_valid(_nameplate):
		_nameplate.visible = p_visible

func get_primary_body_color() -> Color:
	return _active_body_color

func get_interaction_type() -> String:
	return "STUDENT_INTERACT"

func interact() -> void:
	student_interacted.emit(self)

func _ensure_collision() -> void:
	if _collision_shape != null and is_instance_valid(_collision_shape):
		return
	var existing := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if existing != null:
		_collision_shape = existing
		return
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.48
	cap.height = 1.65
	_collision_shape.shape = cap
	_collision_shape.position = Vector3(0.0, 0.85, 0.0)
	add_child(_collision_shape)

func _ensure_visual_nodes() -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		return
	var existing := get_node_or_null("VisualRoot") as Node3D
	if existing != null:
		_visual_root = existing
		_halo_mesh = _visual_root.get_node_or_null("HaloMesh") as MeshInstance3D
		_nameplate = _visual_root.get_node_or_null("NameplateLabel") as Label3D
		return

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = _active_body_color
	_body_mat.roughness = 0.65

	_accent_mat = StandardMaterial3D.new()
	_accent_mat.albedo_color = Color(0.24, 0.30, 0.44)
	_accent_mat.roughness = 0.7

	_hair_mat = StandardMaterial3D.new()
	_hair_mat.albedo_color = Color(0.75, 0.80, 0.90)
	_hair_mat.roughness = 0.55

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.99, 0.91, 0.86)
	skin_mat.roughness = 0.65

	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.albedo_color = Color(0.55, 0.92, 1.0)

	# Skirt / lower outfit
	var skirt_inst := MeshInstance3D.new()
	skirt_inst.name = "SkirtMesh"
	var skirt_mesh := CylinderMesh.new()
	skirt_mesh.top_radius = 0.16
	skirt_mesh.bottom_radius = 0.26
	skirt_mesh.height = 0.34
	skirt_mesh.material = _accent_mat
	skirt_inst.mesh = skirt_mesh
	skirt_inst.position = Vector3(0.0, 0.50, 0.0)
	_visual_root.add_child(skirt_inst)

	# Legs
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.055
	leg_mesh.height = 0.42
	leg_mesh.material = skin_mat
	for side_idx in [-1, 1]:
		var leg_inst := MeshInstance3D.new()
		leg_inst.name = "Leg_%s" % ("L" if side_idx < 0 else "R")
		leg_inst.mesh = leg_mesh
		leg_inst.position = Vector3(float(side_idx) * 0.085, 0.21, 0.0)
		_visual_root.add_child(leg_inst)

	# Torso / Coat
	var body_inst := MeshInstance3D.new()
	body_inst.name = "BodyMesh"
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.17
	body_mesh.height = 0.52
	body_mesh.material = _body_mat
	body_inst.mesh = body_mesh
	body_inst.position = Vector3(0.0, 0.82, 0.0)
	_visual_root.add_child(body_inst)

	# Collar / Scarf Ribbon accent
	var ribbon_inst := MeshInstance3D.new()
	ribbon_inst.name = "RibbonMesh"
	var ribbon_mesh := BoxMesh.new()
	ribbon_mesh.size = Vector3(0.18, 0.09, 0.24)
	ribbon_mesh.material = _accent_mat
	ribbon_inst.mesh = ribbon_mesh
	ribbon_inst.position = Vector3(0.0, 0.97, 0.06)
	_visual_root.add_child(ribbon_inst)

	# Head
	var head_inst := MeshInstance3D.new()
	head_inst.name = "HeadMesh"
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.175
	head_mesh.height = 0.35
	head_mesh.material = skin_mat
	head_inst.mesh = head_mesh
	head_inst.position = Vector3(0.0, 1.24, 0.0)
	_visual_root.add_child(head_inst)

	# Hair crown + back hair
	var hair_inst := MeshInstance3D.new()
	hair_inst.name = "HairMesh"
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.19
	hair_mesh.height = 0.34
	hair_mesh.material = _hair_mat
	hair_inst.mesh = hair_mesh
	hair_inst.position = Vector3(0.0, 1.28, -0.025)
	_visual_root.add_child(hair_inst)

	# Halo
	_halo_mesh = MeshInstance3D.new()
	_halo_mesh.name = "HaloMesh"
	var halo_torus := TorusMesh.new()
	halo_torus.inner_radius = 0.14
	halo_torus.outer_radius = 0.185
	halo_torus.material = _halo_mat
	_halo_mesh.mesh = halo_torus
	_halo_mesh.position = Vector3(0.0, 1.56, 0.0)
	_halo_mesh.rotation_degrees = Vector3(14.0, 0.0, 8.0)
	_visual_root.add_child(_halo_mesh)

	# Ground ring marker
	var ring_inst := MeshInstance3D.new()
	ring_inst.name = "FloorRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.34
	ring_mesh.outer_radius = 0.39
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.45)
	ring_mesh.material = ring_mat
	ring_inst.mesh = ring_mesh
	ring_inst.position = Vector3(0.0, 0.03, 0.0)
	_visual_root.add_child(ring_inst)

	# Nameplate
	_nameplate = Label3D.new()
	_nameplate.name = "NameplateLabel"
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.font_size = 34
	_nameplate.outline_size = 8
	_nameplate.modulate = Color(0.96, 0.99, 1.0)
	_nameplate.outline_modulate = Color(0.06, 0.14, 0.28)
	_nameplate.position = Vector3(0.0, 1.85, 0.0)
	_nameplate.text = display_name
	_visual_root.add_child(_nameplate)

func play_reaction() -> void:
	if _anim_ctrl != null and is_instance_valid(_anim_ctrl) and _anim_ctrl.has_method(&"play_reaction"):
		_anim_ctrl.call(&"play_reaction")

func play_pinch_reaction() -> void:
	if _anim_ctrl != null and is_instance_valid(_anim_ctrl) and _anim_ctrl.has_method(&"play_pinch_reaction"):
		_anim_ctrl.call(&"play_pinch_reaction")

func set_home_rotation(rot_y: float) -> void:
	_home_rotation_y = rot_y
	_target_rotation_y = rot_y
	rotation.y = rot_y
	_has_facing_override = false

func face_world_position(world_pos: Vector3) -> void:
	var my_pos: Vector3 = global_position if is_inside_tree() else position
	var dx: float = world_pos.x - my_pos.x
	var dz: float = world_pos.z - my_pos.z
	if dx * dx + dz * dz > 0.0025:
		_target_rotation_y = atan2(dx, dz)
		_has_facing_override = true

func restore_home_facing() -> void:
	_has_facing_override = false
	_target_rotation_y = _home_rotation_y
	_target_tilt_z = 0.0
	_target_tilt_x = 0.0

func set_interaction_head_tilt(tilt_z: float, tilt_x: float) -> void:
	_target_tilt_z = clampf(tilt_z, -0.22, 0.22)
	_target_tilt_x = clampf(tilt_x, -0.14, 0.14)

func get_world_anchor_positions() -> Dictionary:
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var use_custom: bool = _custom_model_instance != null and is_instance_valid(_custom_model_instance)
	var head_h: float = 0.86 if use_custom else 1.28
	var talk_h: float = 0.68 if use_custom else 0.98
	var close_h: float = 0.72 if use_custom else 1.15
	var right_hint: Vector3 = (global_transform.basis.x if is_inside_tree() else Vector3.RIGHT)
	return {
		"head_center": base_pos + Vector3(0.0, head_h, 0.0),
		"talk_focus": base_pos + Vector3(0.0, talk_h, 0.0),
		"closeup_focus": base_pos + Vector3(0.0, close_h, 0.0),
		"dropdown_anchor": base_pos + Vector3(0.0, head_h + 0.05, 0.0) + right_hint * 0.42,
		"is_chibi": use_custom,
	}

func _try_load_custom_model() -> void:
	_anim_ctrl = null
	if _custom_model_instance != null and is_instance_valid(_custom_model_instance):
		if _custom_model_instance.get_parent() != null:
			_custom_model_instance.get_parent().remove_child(_custom_model_instance)
		_custom_model_instance.free()
		_custom_model_instance = null

	if _visual_root == null or not is_instance_valid(_visual_root):
		return

	var model_path: String = str(profile_data.get("normal_model_path", "")).strip_edges()
	var explicit_path: String = "" if (model_path.is_empty() or model_path == PLACEHOLDER_NORMAL_MODEL) else model_path
	var inst: Node3D = ModelAssetLoaderScript.instantiate_student_model(student_id, current_skin_id, display_name, explicit_path)
	if inst == null:
		return

	inst.name = "CustomChibiModel"
	inst.scale = Vector3.ONE * 1.1
	_custom_model_instance = inst
	_visual_root.add_child(_custom_model_instance)

	var ctrl := ChibiAnimScript.new()
	ctrl.name = "ChibiAnimCtrl"
	_custom_model_instance.add_child(ctrl)
	_anim_ctrl = ctrl
	ctrl.play_hub_idle()

func _refresh_visual_appearance() -> void:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return
	var use_custom: bool = _custom_model_instance != null and is_instance_valid(_custom_model_instance)
	for child_name in ["SkirtMesh", "Leg_L", "Leg_R", "BodyMesh", "RibbonMesh", "HeadMesh", "HairMesh", "HaloMesh"]:
		var n := _visual_root.get_node_or_null(child_name) as Node3D
		if n != null:
			n.visible = not use_custom
	if _halo_mesh != null and is_instance_valid(_halo_mesh):
		_halo_mesh.visible = not use_custom
	if _nameplate != null and is_instance_valid(_nameplate):
		_nameplate.position.y = 1.42 if use_custom else 1.85
