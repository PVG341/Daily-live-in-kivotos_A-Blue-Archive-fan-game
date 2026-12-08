# scripts/hub/DistrictClerkNPC.gd
class_name DistrictClerkNPC
extends InteractableBase

const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")

signal clerk_interacted(clerk: Node)

@export var clerk_id: String = "district_clerk"
@export var clerk_display_name: String = "Quản lý Quầy"
@export var header_title: String = "QUẦY TIẾP TẾ KHU VỰC"
@export var shop_button_text: String = "🛒 Mở Quầy Tiếp tế"
@export_enum("SHOP", "DINING") var clerk_mode: String = "SHOP"
@export var shop_or_venue_id: String = "millennium_tech_shop"
@export var quest_giver_id: String = ""
@export var nameplate_text: String = "✦ Quầy Tiếp tế ✦"
@export var primary_color: Color = Color(0.24, 0.36, 0.72, 1.0)
@export var accent_color: Color = Color(0.38, 0.80, 1.0, 1.0)
@export var halo_color: Color = Color(0.42, 0.86, 1.0, 1.0)
@export var home_rotation_y: float = 0.0
@export var greeting_morning: String = "Chào buổi sáng, Sensei! Quầy tiếp tế đã mở cửa sẵn sàng phục vụ."
@export var greeting_afternoon: String = "Chào buổi trưa, Sensei! Cần linh kiện hay đặc sản gì cứ chọn tại quầy nhé."
@export var greeting_evening: String = "Chiều tà rồi Sensei! Ghé quầy chuẩn bị tiếp tế trước khi tối muộn nhé."
@export var greeting_night: String = "Đêm muộn rồi Sensei ơi, nhớ kiểm tra giờ giới nghiêm 03:00 AM nha!"
@export var farewell_line: String = "Cảm ơn Sensei đã ghé quầy! Hẹn gặp lại thầy sau nhé!"
@export var chat_lines: PackedStringArray = PackedStringArray([
	"Các mặt hàng đặc trưng của khu vực này luôn có mức giá ưu đãi nhất ngay tại quầy.",
	"Nếu thiếu đồ chế tạo hay quà tặng cho học sinh, Sensei có thể bổ sung bất cứ lúc nào!",
	"Nhớ kiểm tra bảng nhiệm vụ khu vực để nhận thêm nguyên liệu hiếm nhé Sensei.",
])

var _home_rot_y: float = 0.0
var _visual_root: Node3D = null
var _nameplate: Label3D = null
var _chat_idx: int = 0
var _reaction_tween: Tween = null

func _ready() -> void:
	if interaction_prompt.strip_edges().is_empty() or interaction_prompt == "[E] Tương tác":
		interaction_prompt = "[E] Nói chuyện với %s" % clerk_display_name
	_home_rot_y = home_rotation_y
	rotation.y = _home_rot_y
	_ensure_collision()
	_build_visuals()
	refresh_visual_settings()

func _ensure_collision() -> void:
	for ch in get_children():
		if ch is CollisionShape3D:
			return
	var col := CollisionShape3D.new()
	col.name = "ClerkCollision"
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.45
	cyl.height = 2.0
	col.shape = cyl
	col.position = Vector3(0.0, 1.0, 0.0)
	add_child(col)

func _build_visuals() -> void:
	if _visual_root != null and is_instance_valid(_visual_root):
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var body := _make_capsule("BodyMesh", 0.25, 0.82, primary_color)
	body.position = Vector3(0.0, 0.60, 0.0)
	_visual_root.add_child(body)

	var sash := _make_box("ApronMesh", Vector3(0.36, 0.52, 0.08), accent_color)
	sash.position = Vector3(0.0, 0.58, 0.22)
	_visual_root.add_child(sash)

	var head := _make_sphere("HeadMesh", 0.23, Color(0.98, 0.90, 0.84))
	head.position = Vector3(0.0, 1.18, 0.0)
	_visual_root.add_child(head)

	var halo := MeshInstance3D.new()
	halo.name = "HaloRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.20
	torus.outer_radius = 0.25
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = halo_color
	hmat.emission_enabled = true
	hmat.emission = halo_color
	hmat.emission_energy_multiplier = 1.6
	torus.material = hmat
	halo.mesh = torus
	halo.position = Vector3(0.0, 1.56, 0.0)
	_visual_root.add_child(halo)

	_nameplate = Label3D.new()
	_nameplate.name = "NameplateLabel"
	_nameplate.text = "%s\n%s" % [clerk_display_name, nameplate_text]
	_nameplate.font_size = 32
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.modulate = accent_color.lightened(0.35)
	_nameplate.outline_modulate = Color(0.08, 0.10, 0.16, 1.0)
	_nameplate.outline_size = 6
	_nameplate.position = Vector3(0.0, 1.88, 0.0)
	_visual_root.add_child(_nameplate)

func _make_capsule(n: String, r: float, h: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	m.material = mat
	mi.mesh = m
	return mi

func _make_sphere(n: String, r: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	m.material = mat
	mi.mesh = m
	return mi

func _make_box(n: String, s: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var m := BoxMesh.new()
	m.size = s
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	m.material = mat
	mi.mesh = m
	return mi

func get_interaction_type() -> String:
	return "DISTRICT_DINING_CLERK" if clerk_mode == "DINING" else "DISTRICT_SHOP_CLERK"

func get_clerk_mode() -> String:
	return clerk_mode.strip_edges().to_upper()

func get_shop_or_venue_id() -> String:
	return shop_or_venue_id.strip_edges().to_lower()

func get_quest_giver_id() -> String:
	return quest_giver_id.strip_edges().to_lower() if not quest_giver_id.strip_edges().is_empty() else clerk_id.strip_edges().to_lower()

func get_clerk_display_name() -> String:
	return clerk_display_name

func get_header_title() -> String:
	return header_title

func get_shop_button_text() -> String:
	return shop_button_text

func interact(_interactor: Node = null) -> void:
	clerk_interacted.emit(self)

func get_greeting_line(time_of_day: String = "MORNING") -> String:
	match time_of_day.strip_edges().to_upper():
		"AFTERNOON":
			return greeting_afternoon
		"EVENING":
			return greeting_evening
		"NIGHT":
			return greeting_night
		_:
			return greeting_morning

func get_next_chat_line() -> String:
	if chat_lines.is_empty():
		return greeting_morning
	var line: String = chat_lines[_chat_idx % chat_lines.size()]
	_chat_idx += 1
	return line

func get_farewell_line() -> String:
	return farewell_line

func play_reaction() -> void:
	if _visual_root == null or not is_instance_valid(_visual_root) or not is_inside_tree():
		return
	if _reaction_tween != null and is_instance_valid(_reaction_tween):
		_reaction_tween.kill()
	_reaction_tween = create_tween()
	_reaction_tween.tween_property(_visual_root, "position:y", 0.14, 0.12)
	_reaction_tween.tween_property(_visual_root, "position:y", 0.0, 0.16)

func set_home_rotation(rot_y: float) -> void:
	_home_rot_y = rot_y
	home_rotation_y = rot_y
	rotation.y = rot_y

func face_world_position(world_pos: Vector3) -> void:
	var my_pos: Vector3 = global_position if is_inside_tree() else position
	var dx: float = world_pos.x - my_pos.x
	var dz: float = world_pos.z - my_pos.z
	if Vector2(dx, dz).length() > 0.05:
		rotation.y = atan2(dx, dz)

func restore_home_facing() -> void:
	rotation.y = _home_rot_y

func set_nameplate_visible(visible_flag: bool) -> void:
	if _nameplate != null and is_instance_valid(_nameplate):
		_nameplate.visible = visible_flag

func refresh_visual_settings(settings_override: Node = null) -> void:
	if _visual_root == null or not is_instance_valid(_visual_root):
		return
	var sm: Node = settings_override if settings_override != null else (get_node_or_null("/root/SettingsManager") if is_inside_tree() else null)
	var cel_on: bool = bool(sm.get(&"cel_shading_enabled")) if (sm != null and &"cel_shading_enabled" in sm) else true
	var out_on: bool = bool(sm.get(&"outline_enabled")) if (sm != null and &"outline_enabled" in sm) else true
	var tier: String = str(sm.get(&"active_preset")) if (sm != null and &"active_preset" in sm) else ""
	CelShadingApplierScript.apply_to_subtree(_visual_root, cel_on, out_on, tier)

func get_world_anchor_positions() -> Dictionary:
	var base: Vector3 = global_position if is_inside_tree() else position
	var fwd: Vector3 = transform.basis.z.normalized()
	return {
		"head": base + Vector3(0.0, 1.24, 0.0),
		"torso": base + Vector3(0.0, 0.85, 0.0),
		"talk_focus": base + Vector3(0.0, 1.00, 0.0),
		"closeup_focus": base + Vector3(0.0, 1.18, 0.0),
		"forward": fwd,
	}
