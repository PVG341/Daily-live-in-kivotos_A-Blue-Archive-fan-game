# scripts/hub/Angel24ClerkNPC.gd
class_name Angel24ClerkNPC
extends InteractableBase

signal clerk_interacted(clerk: Node)

const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")

var clerk_id: String = "sora"
var display_name: String = "Sora"
var role_title: String = "Nhân viên Cửa hàng Angel 24"

var _visual_root: Node3D = null
var _custom_model_instance: Node = null
var _nameplate: Label3D = null
var _halo_mesh: MeshInstance3D = null
var _collision_shape: CollisionShape3D = null
var _bob_phase: float = 0.0
var _home_rotation_y: float = 0.0
var _target_rotation_y: float = 0.0
var _has_facing_override: bool = false
var _chat_idx: int = 0
var _react_timer: float = 0.0

const GREETINGS: Dictionary = {
	"MORNING": "Chào buổi sáng, Sensei! Angel 24 vừa nhập lô nguyên liệu và nước tăng lực mới đó ạ!",
	"AFTERNOON": "Xin chào Sensei~ Hôm nay cửa hàng vẫn mở cửa 24/7, Sensei cần mua tiếp tế gì không?",
	"EVENING": "Chào buổi tối, Sensei! Trời tối rồi mà Sensei vẫn ghé qua... có muốn mua cà phê lon không ạ?",
	"NIGHT": "Khuya lắm rồi đó Sensei! Mua nhanh đồ cần dùng rồi về văn phòng nghỉ sớm kẻo quá 3 giờ sáng nhé ạ!",
}

const CHAT_LINES: Array[String] = [
	"Các bạn học sinh hay ghé Angel 24 mua bánh ngọt và nước tăng lực trước giờ xuất kích lắm ạ!",
	"Nếu thiếu gỗ hay vải để đóng nội thất tầng 2, Sensei cứ ghé quầy em lúc nào cũng có sẵn hàng nhé!",
	"Em luôn sắp xếp lại kệ hàng gọn gàng để Sensei chỉ cần nhìn là tìm thấy món mình cần ngay.",
	"Cảm ơn Sensei lúc nào cũng ủng hộ chi nhánh Angel 24 tại Tòa nhà Schale ạ!",
]

func _init() -> void:
	interaction_prompt = "[E] Nói chuyện với Sora (Angel 24)"
	monitoring = true
	monitorable = true

func _ready() -> void:
	_home_rotation_y = rotation.y
	_ensure_collision()
	_ensure_visual_nodes()

func _process(delta: float) -> void:
	_bob_phase += delta * 2.1
	if _halo_mesh != null and is_instance_valid(_halo_mesh):
		_halo_mesh.position.y = 1.56 + sin(_bob_phase) * 0.025
		_halo_mesh.rotation.y += delta * 0.4
	if _react_timer > 0.0:
		_react_timer = maxf(0.0, _react_timer - delta * 3.0)
	if _visual_root != null and is_instance_valid(_visual_root):
		var pop: float = sin(_react_timer * PI) * 0.08 if _react_timer > 0.0 else 0.0
		_visual_root.position.y = pop + (0.0 if _custom_model_instance != null else sin(_bob_phase * 0.6) * 0.01)
	var rot_target: float = _target_rotation_y if _has_facing_override else _home_rotation_y
	if _has_facing_override or absf(wrapf(rot_target - rotation.y, -PI, PI)) > 0.002:
		rotation.y = lerp_angle(rotation.y, rot_target, minf(1.0, delta * 9.0))

func get_interaction_type() -> String:
	return "ANGEL24_CLERK"

func get_quest_giver_id() -> String:
	return "angel24_sora"

func interact() -> void:
	clerk_interacted.emit(self)

func set_home_rotation(yaw_rad: float) -> void:
	_home_rotation_y = yaw_rad
	rotation.y = yaw_rad

func face_world_position(world_pos: Vector3) -> void:
	var origin: Vector3 = global_position if is_inside_tree() else position
	var dx: float = world_pos.x - origin.x
	var dz: float = world_pos.z - origin.z
	if dx * dx + dz * dz > 0.001:
		_target_rotation_y = atan2(dx, dz)
		_has_facing_override = true

func restore_home_facing() -> void:
	_has_facing_override = false

func set_nameplate_visible(p_visible: bool) -> void:
	if _nameplate != null and is_instance_valid(_nameplate):
		_nameplate.visible = p_visible

func play_reaction() -> void:
	_react_timer = 1.0

func get_greeting_line(tod: String = "MORNING") -> String:
	return str(GREETINGS.get(tod.strip_edges().to_upper(), GREETINGS["MORNING"]))

func get_next_chat_line() -> String:
	var line: String = CHAT_LINES[_chat_idx % CHAT_LINES.size()]
	_chat_idx += 1
	return line

func get_farewell_line() -> String:
	return "Cảm ơn Sensei đã ghé Angel 24! Chúc Sensei một ngày làm việc thật tốt ạ~"

func get_world_anchor_positions() -> Dictionary:
	var origin: Vector3 = global_position if is_inside_tree() else position
	return {
		"root": origin,
		"talk_focus": origin + Vector3(0.0, 0.85, 0.0),
		"closeup_focus": origin + Vector3(0.0, 0.92, 0.0),
		"head_center": origin + Vector3(0.0, 1.05, 0.0),
	}

func _ensure_collision() -> void:
	if _collision_shape != null and is_instance_valid(_collision_shape):
		return
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "ClerkHitbox"
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.0, 2.6)
	_collision_shape.shape = box
	# Extended slightly forward so Sensei standing on customer side of CheckoutCounter easily focuses Sora
	_collision_shape.position = Vector3(0.0, 1.0, 0.85)
	add_child(_collision_shape)

func _ensure_visual_nodes() -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if not ModelAssetLoaderScript.simulate_clean_repo:
		var glb_inst: Node3D = ModelAssetLoaderScript.instantiate_by_filename("Sora.glb", true)
		if glb_inst != null:
			_custom_model_instance = glb_inst
			_visual_root.add_child(glb_inst)

	if _custom_model_instance == null:
		_build_clerk_proxy(_visual_root)

	_nameplate = Label3D.new()
	_nameplate.name = "NameplateLabel"
	_nameplate.position = Vector3(0.0, 1.88, 0.0)
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.font_size = 34
	_nameplate.modulate = Color(0.82, 0.96, 1.0)
	_nameplate.outline_modulate = Color(0.05, 0.12, 0.25)
	_nameplate.outline_size = 8
	_nameplate.text = "Sora\n✦ Angel 24"
	_visual_root.add_child(_nameplate)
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

func _build_clerk_proxy(parent: Node3D) -> void:
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(1.0, 0.90, 0.84)
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color(0.24, 0.66, 0.96)
	var shirt_mat := StandardMaterial3D.new()
	shirt_mat.albedo_color = Color(0.95, 0.97, 1.0)
	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.76, 0.78, 0.88)
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.42, 0.90, 1.0)
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.42, 0.90, 1.0)
	halo_mat.emission_energy_multiplier = 1.2

	var body := MeshInstance3D.new()
	var bmesh := CapsuleMesh.new()
	bmesh.radius = 0.22
	bmesh.height = 0.90
	bmesh.material = apron_mat
	body.mesh = bmesh
	body.position = Vector3(0.0, 0.56, 0.0)
	parent.add_child(body)

	var collar := MeshInstance3D.new()
	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(0.32, 0.16, 0.26)
	cmesh.material = shirt_mat
	collar.mesh = cmesh
	collar.position = Vector3(0.0, 0.88, 0.02)
	parent.add_child(collar)

	var head := MeshInstance3D.new()
	var hmesh := SphereMesh.new()
	hmesh.radius = 0.23
	hmesh.height = 0.44
	hmesh.material = skin_mat
	head.mesh = hmesh
	head.position = Vector3(0.0, 1.18, 0.0)
	parent.add_child(head)

	var hair := MeshInstance3D.new()
	var hrmesh := SphereMesh.new()
	hrmesh.radius = 0.25
	hrmesh.height = 0.45
	hrmesh.material = hair_mat
	hair.mesh = hrmesh
	hair.position = Vector3(0.0, 1.22, -0.04)
	parent.add_child(hair)

	_halo_mesh = MeshInstance3D.new()
	var tmesh := TorusMesh.new()
	tmesh.inner_radius = 0.16
	tmesh.outer_radius = 0.22
	tmesh.material = halo_mat
	_halo_mesh.mesh = tmesh
	_halo_mesh.position = Vector3(0.0, 1.56, -0.02)
	_halo_mesh.rotation.x = deg_to_rad(14.0)
	parent.add_child(_halo_mesh)
