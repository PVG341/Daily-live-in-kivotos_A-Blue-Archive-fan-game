# scripts/hub/ShibaClerkNPC.gd
class_name ShibaClerkNPC
extends InteractableBase

const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")

signal clerk_interacted(clerk: Node)

@export var shop_id: String = "shiba_seki_ramen"
@export var home_rotation_y: float = 0.0

var _home_rot_y: float = 0.0
var _visual_root: Node3D = null
var _head_pivot: Node3D = null
var _nameplate: Label3D = null
var _chat_idx: int = 0
var _reaction_tween: Tween = null

const CHAT_LINES: Array[String] = [
	"Gâu! Nước dùng xương hầm 12 tiếng hôm nay đậm đà lắm đó Sensei!",
	"Serika làm thêm ở đây chăm chỉ cực kỳ, dù hay càu nhàu về mấy món nợ của Abydos...",
	"Ăn một tô Ramen Chashu nóng hổi trước khi ra sa mạc sẽ giúp cả đội sung sức hơn nhiều đấy!",
	"Tiệm Shiba Seki luôn mở cửa chào đón Sensei và các học sinh Foreclosure Task Force!",
]

func _ready() -> void:
	interaction_prompt = "[E] Trò chuyện / Ăn mì cùng Master Shiba"
	_home_rot_y = home_rotation_y
	rotation.y = _home_rot_y
	_ensure_collision()
	_build_visuals()
	refresh_visual_settings()

func _ensure_collision() -> void:
	var has_col := false
	for ch in get_children():
		if ch is CollisionShape3D:
			has_col = true
			break
	if not has_col:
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

	var fur_col := Color(0.86, 0.62, 0.30)
	var belly_col := Color(0.96, 0.91, 0.80)
	var apron_col := Color(0.14, 0.22, 0.38)
	var bandana_col := Color(0.86, 0.20, 0.18)

	# Torso + navy chef apron
	var body := _make_capsule_mesh("ChefTorso", 0.28, 0.85, apron_col)
	body.position = Vector3(0.0, 0.62, 0.0)
	_visual_root.add_child(body)

	var bib := _make_box_mesh("ApronFront", Vector3(0.38, 0.56, 0.08), Color(0.96, 0.94, 0.88))
	bib.position = Vector3(0.0, 0.62, 0.24)
	_visual_root.add_child(bib)

	# Head pivot
	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 1.24, 0.0)
	_visual_root.add_child(_head_pivot)

	var head := _make_sphere_mesh("ShibaHead", 0.28, fur_col)
	_head_pivot.add_child(head)

	var muzzle := _make_box_mesh("ShibaMuzzle", Vector3(0.22, 0.14, 0.18), belly_col)
	muzzle.position = Vector3(0.0, -0.05, 0.22)
	_head_pivot.add_child(muzzle)

	var nose := _make_sphere_mesh("ShibaNose", 0.045, Color(0.12, 0.10, 0.10))
	nose.position = Vector3(0.0, -0.01, 0.31)
	_head_pivot.add_child(nose)

	# Pointed Shiba ears
	for side in [-1.0, 1.0]:
		var ear := _make_box_mesh("Ear_%s" % ("L" if side < 0 else "R"), Vector3(0.11, 0.18, 0.08), fur_col)
		ear.position = Vector3(side * 0.18, 0.24, 0.0)
		ear.rotation.z = side * -0.22
		_head_pivot.add_child(ear)

	# Red hachimaki chef headband
	var band := _make_box_mesh("Hachimaki", Vector3(0.56, 0.08, 0.56), bandana_col)
	band.position = Vector3(0.0, 0.12, 0.0)
	_head_pivot.add_child(band)

	# Floating nameplate
	_nameplate = Label3D.new()
	_nameplate.name = "NameplateLabel"
	_nameplate.text = "Master Shiba\n✦ Shiba Seki Ramen ✦"
	_nameplate.font_size = 34
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.modulate = Color(1.0, 0.90, 0.62, 1.0)
	_nameplate.outline_modulate = Color(0.12, 0.08, 0.05, 1.0)
	_nameplate.outline_size = 6
	_nameplate.position = Vector3(0.0, 1.88, 0.0)
	_visual_root.add_child(_nameplate)

func _make_capsule_mesh(node_name: String, rad: float, ht: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CapsuleMesh.new()
	mesh.radius = rad
	mesh.height = ht
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mesh.material = mat
	mi.mesh = mesh
	return mi

func _make_sphere_mesh(node_name: String, rad: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = rad
	mesh.height = rad * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mesh.material = mat
	mi.mesh = mesh
	return mi

func _make_box_mesh(node_name: String, sz: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mesh.material = mat
	mi.mesh = mesh
	return mi

func get_interaction_type() -> String:
	return "SHIBA_RAMEN_CLERK"

func get_quest_giver_id() -> String:
	return "master_shiba"

func get_clerk_display_name() -> String:
	return "Master Shiba — Shiba Seki Ramen"

func get_header_title() -> String:
	return "MASTER SHIBA  •  SHIBA SEKI RAMEN"

func get_shop_button_text() -> String:
	return "🍜 Ăn mì tại quán / Mua mang về"

func interact(_interactor: Node = null) -> void:
	clerk_interacted.emit(self)

func get_greeting_line(time_of_day: String = "MORNING") -> String:
	match time_of_day.to_upper():
		"MORNING":
			return "Chào buổi sáng, Sensei! Làm một tô Ramen nóng lấy sức cho cả ngày nào!"
		"AFTERNOON":
			return "Nắng sa mạc trưa gắt quá ha Sensei? Ngồi xuống làm tô Ramen Chashu mát bụng đi!"
		"EVENING":
			return "Chiều tà rồi đó Sensei! Hương nước dùng thơm phức đang chờ ông đây."
		"NIGHT":
			return "Khuya rồi mà Sensei vẫn ghé quán à? Đêm sa mạc lạnh lắm, ăn tô mì cho ấm nhé!"
	return "Gâu! Chào mừng Sensei đến với Tiệm Ramen Shiba Seki!"

func get_next_chat_line() -> String:
	var line: String = CHAT_LINES[_chat_idx % CHAT_LINES.size()]
	_chat_idx += 1
	return line

func get_farewell_line() -> String:
	return "Đi cẩn thận nhé Sensei! Khi nào đói cứ ghé Shiba Seki!"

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
		"head": base + Vector3(0.0, 1.32, 0.0),
		"torso": base + Vector3(0.0, 0.92, 0.0),
		"talk_focus": base + Vector3(0.0, 1.05, 0.0),
		"closeup_focus": base + Vector3(0.0, 1.25, 0.0),
		"forward": fwd,
	}
