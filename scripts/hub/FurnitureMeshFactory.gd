# scripts/hub/FurnitureMeshFactory.gd
class_name FurnitureMeshFactory
extends RefCounted

const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")

static func build_furniture_node(
	furniture_id: String,
	grid_size: Vector2i,
	as_ghost: bool = false,
	ghost_valid: bool = true,
	custom_model_path: String = ""
) -> Node3D:
	var root := Node3D.new()
	root.name = "Furniture_%s" % furniture_id
	var fw: float = float(maxi(1, grid_size.x))
	var fd: float = float(maxi(1, grid_size.y))

	if not as_ghost:
		var custom_path: String = custom_model_path if not custom_model_path.is_empty() else ("mods/furniture/%s.glb" % furniture_id)
		var glb_inst: Node3D = ModelAssetLoaderScript.instantiate_by_filename(custom_path, true)
		if glb_inst != null:
			root.add_child(glb_inst)
			_attach_collider(root, furniture_id, fw, fd)
			return root

	var visual := Node3D.new()
	visual.name = "VisualRoot"
	root.add_child(visual)

	var mat_primary := _make_mat(Color(0.20, 0.72, 0.94), as_ghost, ghost_valid)
	var mat_wood := _make_mat(Color(0.62, 0.44, 0.28), as_ghost, ghost_valid)
	var mat_dark := _make_mat(Color(0.14, 0.20, 0.30), as_ghost, ghost_valid)
	var mat_light := _make_mat(Color(0.94, 0.97, 1.0), as_ghost, ghost_valid)
	var mat_leaf := _make_mat(Color(0.24, 0.68, 0.38), as_ghost, ghost_valid)
	var mat_glow := _make_mat(Color(0.28, 0.88, 1.0), as_ghost, ghost_valid, true)

	match furniture_id:
		"potted_ficus":
			_add_box(visual, Vector3(0.46, 0.42, 0.46), Vector3(0.0, 0.21, 0.0), mat_light)
			_add_box(visual, Vector3(0.14, 0.55, 0.14), Vector3(0.0, 0.68, 0.0), mat_wood)
			var leaf_main := _add_sphere(visual, 0.38, Vector3(0.0, 1.08, 0.0), mat_leaf)
			leaf_main.name = "FicusLeaf_Main"
			var leaf_side := _add_sphere(visual, 0.26, Vector3(0.18, 0.96, 0.10), mat_leaf)
			leaf_side.name = "FicusLeaf_Side"
			if not as_ghost:
				leaf_main.add_to_group(&"foliage")
				leaf_main.set_meta(&"is_foliage", true)
				leaf_side.add_to_group(&"foliage")
				leaf_side.set_meta(&"is_foliage", true)
		"coffee_table":
			_add_box(visual, Vector3(fw * 0.86, 0.08, fd * 0.74), Vector3(0.0, 0.46, 0.0), mat_glow)
			for sx in [-0.34 * fw, 0.34 * fw]:
				for sz in [-0.26 * fd, 0.26 * fd]:
					_add_box(visual, Vector3(0.08, 0.44, 0.08), Vector3(sx, 0.22, sz), mat_dark)
		"schale_bookshelf":
			_add_box(visual, Vector3(fw * 0.90, 1.65, 0.10), Vector3(0.0, 0.825, -0.22), mat_wood)
			for sy in [0.12, 0.62, 1.12, 1.62]:
				_add_box(visual, Vector3(fw * 0.90, 0.07, 0.48), Vector3(0.0, sy, 0.0), mat_wood)
			_add_box(visual, Vector3(0.08, 1.65, 0.48), Vector3(-fw * 0.42, 0.825, 0.0), mat_wood)
			_add_box(visual, Vector3(0.08, 1.65, 0.48), Vector3(fw * 0.42, 0.825, 0.0), mat_wood)
			_add_box(visual, Vector3(fw * 0.60, 0.30, 0.26), Vector3(-0.18, 0.80, 0.02), mat_primary)
			_add_box(visual, Vector3(fw * 0.48, 0.28, 0.26), Vector3(0.24, 1.30, 0.02), mat_glow)
		"whiteboard_tactical":
			_add_box(visual, Vector3(fw * 0.86, 1.15, 0.08), Vector3(0.0, 1.25, 0.0), mat_light)
			_add_box(visual, Vector3(fw * 0.90, 0.08, 0.14), Vector3(0.0, 0.66, 0.0), mat_dark)
			for sx in [-fw * 0.38, fw * 0.38]:
				_add_box(visual, Vector3(0.08, 1.72, 0.34), Vector3(sx, 0.86, 0.0), mat_dark)
			_add_box(visual, Vector3(fw * 0.55, 0.16, 0.09), Vector3(0.0, 1.35, 0.01), mat_glow)
		"cat_plush_rug":
			_add_box(visual, Vector3(fw * 0.92, 0.04, fd * 0.92), Vector3(0.0, 0.02, 0.0), mat_light)
			_add_box(visual, Vector3(fw * 0.68, 0.05, fd * 0.68), Vector3(0.0, 0.025, 0.0), mat_primary)
		"lounge_sofa":
			_add_box(visual, Vector3(fw * 0.90, 0.36, fd * 0.78), Vector3(0.0, 0.22, 0.04), mat_primary)
			_add_box(visual, Vector3(fw * 0.90, 0.58, 0.22), Vector3(0.0, 0.54, -fd * 0.28), mat_primary)
			_add_box(visual, Vector3(0.18, 0.48, fd * 0.76), Vector3(-fw * 0.38, 0.40, 0.02), mat_dark)
			_add_box(visual, Vector3(0.18, 0.48, fd * 0.76), Vector3(fw * 0.38, 0.40, 0.02), mat_dark)
		"snack_vending":
			_add_box(visual, Vector3(0.84, 1.78, 0.72), Vector3(0.0, 0.89, 0.0), mat_primary)
			_add_box(visual, Vector3(0.62, 0.95, 0.08), Vector3(0.0, 1.15, 0.34), mat_glow)
			_add_box(visual, Vector3(0.56, 0.24, 0.10), Vector3(0.0, 0.35, 0.34), mat_dark)
		"arcade_cabinet":
			_add_box(visual, Vector3(0.76, 1.65, 0.74), Vector3(0.0, 0.825, -0.04), mat_dark)
			_add_box(visual, Vector3(0.64, 0.52, 0.10), Vector3(0.0, 1.24, 0.28), mat_glow)
			_add_box(visual, Vector3(0.76, 0.16, 0.34), Vector3(0.0, 0.86, 0.24), mat_primary)
		"display_trophy_case":
			_add_box(visual, Vector3(fw * 0.88, 0.56, 0.54), Vector3(0.0, 0.28, 0.0), mat_dark)
			_add_box(visual, Vector3(fw * 0.84, 1.08, 0.48), Vector3(0.0, 1.10, 0.0), mat_glow)
			_add_sphere(visual, 0.22, Vector3(0.0, 0.95, 0.0), mat_light)
		_:
			_add_box(visual, Vector3(fw * 0.82, 0.72, fd * 0.82), Vector3(0.0, 0.36, 0.0), mat_primary)

	if not as_ghost:
		_attach_collider(root, furniture_id, fw, fd)

	return root

static func _make_mat(base_color: Color, as_ghost: bool, ghost_valid: bool, emissive: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if as_ghost:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.18, 0.92, 0.54, 0.46) if ghost_valid else Color(0.96, 0.25, 0.25, 0.48)
		return mat
	mat.albedo_color = base_color
	mat.roughness = 0.55
	if emissive:
		mat.emission_enabled = true
		mat.emission = base_color
		mat.emission_energy_multiplier = 0.55
	return mat

static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	parent.add_child(mi)

static func _add_sphere(parent: Node3D, radius: float, pos: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.material = mat
	mi.mesh = sph
	mi.position = pos
	parent.add_child(mi)
	return mi

static func _attach_collider(root: Node3D, furniture_id: String, fw: float, fd: float) -> void:
	if furniture_id == "cat_plush_rug":
		return
	var body := StaticBody3D.new()
	body.name = "FurnitureCollider"
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var h: float = 1.4 if furniture_id in ["schale_bookshelf", "whiteboard_tactical", "snack_vending", "arcade_cabinet", "display_trophy_case"] else 0.72
	shape.size = Vector3(fw * 0.84, h, fd * 0.78)
	col.shape = shape
	col.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(col)
	root.add_child(body)
