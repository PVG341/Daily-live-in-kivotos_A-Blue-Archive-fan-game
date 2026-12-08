# scripts/hub/OfficeDecorationController.gd
class_name OfficeDecorationController
extends Node3D

const OfficeDecoratorScript := preload("res://scripts/hub/OfficeDecorator.gd")
const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")
const FurnitureMeshFactoryScript := preload("res://scripts/hub/FurnitureMeshFactory.gd")
const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")

enum BuildTool { PLACE, SELECT_MOVE, REMOVE }

signal build_mode_changed(active: bool)
signal layout_changed(total_comfort: int, placed_count: int)
signal status_message(text: String, is_error: bool)
signal tool_changed(tool_mode: int)
signal carrying_changed(furniture_id: String)

var grid_width: int = 12
var grid_height: int = 10
var cell_size: float = 1.0
var grid_origin: Vector3 = Vector3(-6.0, 4.5, -19.0)
var reserved_cells: Array[Vector2i] = []

var decorator: OfficeDecoratorScript = null
var catalog := HubCatalogServiceScript.new()

var is_build_mode_active: bool = false
var active_tool: int = BuildTool.PLACE
var selected_furniture_id: String = ""
var preview_rotation_deg: int = 0
var hovered_cell: Vector2i = Vector2i(1, 1)

var _placed_root: Node3D = null
var _placed_nodes_by_origin: Dictionary = {} # Vector2i -> Node3D
var _grid_overlay: Node3D = null
var _ghost_node: Node3D = null
var _hover_tile_mesh: MeshInstance3D = null
var _build_camera: Camera3D = null
var _prev_cam: Camera3D = null
var _hover_valid: bool = false
var _carrying_placed_id: String = ""
var _carrying_orig_cell: Vector2i = Vector2i(-1, -1)
var _carrying_orig_rot: int = 0

func _ready() -> void:
	_ensure_decorator()
	_ensure_placed_root()

func _exit_tree() -> void:
	_clear_ghost()
	_clear_hover_tile()
	_clear_grid_overlay()
	_clear_placed_nodes()
	if _build_camera != null and is_instance_valid(_build_camera):
		if _build_camera.get_parent() != null:
			_build_camera.get_parent().remove_child(_build_camera)
		_build_camera.free()
	_build_camera = null
	_prev_cam = null

func _ensure_decorator() -> void:
	if decorator == null or decorator.grid_width != grid_width or decorator.grid_height != grid_height:
		decorator = OfficeDecoratorScript.new(grid_width, grid_height)

func _ensure_placed_root() -> void:
	if _placed_root == null or not is_instance_valid(_placed_root):
		_placed_root = Node3D.new()
		_placed_root.name = "PlacedFurnitureRoot"
		add_child(_placed_root)

func configure_for_scene(scene_root: Node) -> void:
	var has_floor2: bool = scene_root != null and scene_root.find_child("Floor2_OfficeFloor", true, false) != null
	grid_width = 12
	grid_height = 10
	if has_floor2:
		grid_origin = Vector3(-6.0, 4.5, -19.0)
		reserved_cells = [
			Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3), Vector2i(7, 3),
			Vector2i(5, 4), Vector2i(6, 4), Vector2i(5, 5), Vector2i(6, 5),
			Vector2i(1, 2), Vector2i(2, 2), Vector2i(1, 3), Vector2i(2, 3),
			Vector2i(5, 9), Vector2i(6, 9),
			Vector2i(9, 4), Vector2i(10, 4), Vector2i(9, 5), Vector2i(10, 5), Vector2i(9, 6), Vector2i(10, 6),
		]
	else:
		grid_origin = Vector3(-6.0, 0.0, -5.5)
		reserved_cells = [
			Vector2i(4, 1), Vector2i(5, 1), Vector2i(6, 1), Vector2i(7, 1),
			Vector2i(5, 2), Vector2i(6, 2), Vector2i(5, 3), Vector2i(6, 3),
			Vector2i(0, 1), Vector2i(1, 1),
			Vector2i(10, 7), Vector2i(10, 8),
		]
	_ensure_decorator()

func enter_build_mode(sensei_node: Node = null, save_mgr_override: Node = null) -> bool:
	_ensure_decorator()
	_ensure_placed_root()
	if is_build_mode_active:
		return true
	is_build_mode_active = true
	_carrying_placed_id = ""
	_carrying_orig_cell = Vector2i(-1, -1)

	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	selected_furniture_id = ""
	active_tool = BuildTool.SELECT_MOVE

	if _build_camera == null or not is_instance_valid(_build_camera):
		_build_camera = Camera3D.new()
		_build_camera.name = "OfficeBuildCamera3D"
		_build_camera.fov = 54.0
		add_child(_build_camera)

	var center := grid_origin + Vector3(float(grid_width) * cell_size * 0.5, 0.0, float(grid_height) * cell_size * 0.5)
	var cam_pos := center + Vector3(0.0, 9.2, 7.6)
	var cam_xf := Transform3D(Basis.looking_at((center - cam_pos).normalized(), Vector3.UP), cam_pos)
	if _build_camera.is_inside_tree():
		_build_camera.global_transform = cam_xf
	else:
		_build_camera.transform = cam_xf

	if sensei_node != null and is_instance_valid(sensei_node):
		if sensei_node.has_method(&"get_active_camera"):
			_prev_cam = sensei_node.call(&"get_active_camera") as Camera3D
		if sensei_node.has_method(&"set_cameras_current"):
			sensei_node.call(&"set_cameras_current", false)
	_build_camera.current = true

	_rebuild_grid_overlay()
	_rebuild_ghost_preview()
	tool_changed.emit(active_tool)
	build_mode_changed.emit(true)
	return true

func exit_build_mode(sensei_node: Node = null, save_mgr_override: Node = null) -> void:
	if not is_build_mode_active:
		return
	cancel_carry(save_mgr_override)
	is_build_mode_active = false
	_clear_ghost()
	_clear_hover_tile()
	_clear_grid_overlay()
	if _build_camera != null and is_instance_valid(_build_camera):
		_build_camera.current = false
	if sensei_node != null and is_instance_valid(sensei_node):
		if sensei_node.has_method(&"set_cameras_current"):
			sensei_node.call(&"set_cameras_current", true)
	if _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	_prev_cam = null
	build_mode_changed.emit(false)

func set_build_tool(tool_mode: int, save_mgr_override: Node = null) -> void:
	var clamped: int = clampi(tool_mode, BuildTool.PLACE, BuildTool.REMOVE)
	if clamped == BuildTool.REMOVE and not _carrying_placed_id.is_empty():
		cancel_carry(save_mgr_override)
	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	if clamped == BuildTool.SELECT_MOVE or clamped == BuildTool.REMOVE:
		selected_furniture_id = ""
	elif clamped == BuildTool.PLACE:
		if selected_furniture_id.is_empty() or (save_mgr != null and _get_owned_qty(save_mgr, selected_furniture_id) <= 0):
			selected_furniture_id = ""
			clamped = BuildTool.SELECT_MOVE
	active_tool = clamped
	_rebuild_ghost_preview()
	tool_changed.emit(active_tool)
	match active_tool:
		BuildTool.PLACE:
			status_message.emit("Chế độ Đặt đồ: Click trái để đặt, [R] xoay 90°, hoặc click đồ có sẵn khi tay trống để di chuyển.", false)
		BuildTool.SELECT_MOVE:
			status_message.emit("Chế độ Chọn / Di chuyển: Click trái vào món đã đặt để nhấc lên và dời vị trí ([R] xoay, click phải thu về kho).", false)
		BuildTool.REMOVE:
			status_message.emit("Chế độ Thu hồi: Click trái vào món nội thất bất kỳ trên sàn để thu hồi về kho!", false)

func select_furniture(furniture_id: String, save_mgr_override: Node = null) -> void:
	if not _carrying_placed_id.is_empty():
		cancel_carry(save_mgr_override)
	selected_furniture_id = furniture_id.strip_edges()
	if not selected_furniture_id.is_empty():
		active_tool = BuildTool.PLACE
		tool_changed.emit(active_tool)
	elif active_tool == BuildTool.PLACE:
		active_tool = BuildTool.SELECT_MOVE
		tool_changed.emit(active_tool)
	_rebuild_ghost_preview()

func rotate_preview() -> int:
	preview_rotation_deg = (preview_rotation_deg + 90) % 360
	_rebuild_ghost_preview()
	_play_sfx("rotate")
	return preview_rotation_deg

func get_placed_furniture_at(cell: Vector2i) -> Dictionary:
	_ensure_decorator()
	for entry in decorator.placed_items:
		var occ: Array = entry.get("occupied_cells", [])
		if occ.has(cell):
			return entry
	return {}

func pick_up_placed_at(cell: Vector2i, save_mgr_override: Node = null) -> bool:
	_ensure_decorator()
	if not _carrying_placed_id.is_empty():
		return false
	var target_entry: Dictionary = get_placed_furniture_at(cell)
	if target_entry.is_empty():
		status_message.emit("Không có món nội thất nào tại ô (%d, %d)!" % [cell.x, cell.y], true)
		return false
	var orig_cell: Vector2i = target_entry.get("origin", cell)
	var orig_rot: int = int(target_entry.get("rotation_deg", 0))
	var removed := decorator.remove_furniture(cell)
	if removed == null:
		return false
	if _placed_nodes_by_origin.has(orig_cell):
		var node: Variant = _placed_nodes_by_origin[orig_cell]
		_placed_nodes_by_origin.erase(orig_cell)
		if node is Node and is_instance_valid(node):
			var n := node as Node
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_carrying_placed_id = removed.id
	_carrying_orig_cell = orig_cell
	_carrying_orig_rot = orig_rot
	selected_furniture_id = ""
	preview_rotation_deg = orig_rot
	_sync_to_save(_resolve_save_manager(save_mgr_override))
	_play_sfx("rotate")
	_rebuild_ghost_preview()
	carrying_changed.emit(_carrying_placed_id)
	status_message.emit("Đang cầm %s — Click trái để đặt chỗ mới, [R] xoay 90°, hoặc click phải / [X] cất về kho." % removed.name, false)
	return true

func store_carried_to_inventory(save_mgr_override: Node = null) -> bool:
	if _carrying_placed_id.is_empty():
		return false
	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	var fid: String = _carrying_placed_id
	_carrying_placed_id = ""
	_carrying_orig_cell = Vector2i(-1, -1)
	_carrying_orig_rot = 0
	if save_mgr != null and save_mgr.has_method(&"add_furniture_item"):
		save_mgr.call(&"add_furniture_item", fid, 1)
	selected_furniture_id = ""
	_sync_to_save(save_mgr)
	_play_sfx("remove_furniture")
	_rebuild_ghost_preview()
	carrying_changed.emit("")
	status_message.emit("✓ Đã thu hồi món đang chọn về kho đồ!", false)
	layout_changed.emit(get_office_comfort_score(), decorator.placed_items.size())
	return true

func cancel_carry(save_mgr_override: Node = null) -> void:
	if _carrying_placed_id.is_empty():
		return
	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	var fid: String = _carrying_placed_id
	var restore_cell: Vector2i = _carrying_orig_cell
	var restore_rot: int = _carrying_orig_rot
	_carrying_placed_id = ""
	_carrying_orig_cell = Vector2i(-1, -1)
	_carrying_orig_rot = 0
	var data := catalog.create_furniture_data(fid)
	if data != null and can_place_at(fid, restore_cell, restore_rot) and decorator.place_furniture(data, restore_cell, restore_rot):
		_spawn_placed_node(data, restore_cell, restore_rot)
	elif save_mgr != null and save_mgr.has_method(&"add_furniture_item"):
		save_mgr.call(&"add_furniture_item", fid, 1)
	_sync_to_save(save_mgr)
	carrying_changed.emit("")
	layout_changed.emit(get_office_comfort_score(), decorator.placed_items.size())

func remove_all_placed(save_mgr_override: Node = null) -> int:
	_ensure_decorator()
	var recalled: int = 0
	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	if not _carrying_placed_id.is_empty():
		if save_mgr != null and save_mgr.has_method(&"add_furniture_item"):
			save_mgr.call(&"add_furniture_item", _carrying_placed_id, 1)
		_carrying_placed_id = ""
		_carrying_orig_cell = Vector2i(-1, -1)
		_carrying_orig_rot = 0
		carrying_changed.emit("")
		recalled += 1

	for entry in decorator.placed_items:
		var f: Variant = entry.get("furniture", null)
		if f is FurnitureData:
			if save_mgr != null and save_mgr.has_method(&"add_furniture_item"):
				save_mgr.call(&"add_furniture_item", (f as FurnitureData).id, 1)
			recalled += 1

	decorator.placed_items.clear()
	_clear_placed_nodes()
	_sync_to_save(save_mgr)
	selected_furniture_id = ""
	if active_tool == BuildTool.PLACE:
		active_tool = BuildTool.SELECT_MOVE
		tool_changed.emit(active_tool)
	if recalled > 0:
		_play_sfx("remove_furniture")
		status_message.emit("✓ Đã thu hồi toàn bộ %d món nội thất về kho đồ!" % recalled, false)
	else:
		status_message.emit("Văn phòng hiện chưa có món nội thất nào được đặt.", true)
	_rebuild_ghost_preview()
	layout_changed.emit(get_office_comfort_score(), 0)
	return recalled

func can_place_at(furniture_id: String, cell: Vector2i, rot_deg: int) -> bool:
	_ensure_decorator()
	var data := catalog.create_furniture_data(furniture_id)
	if data == null:
		return false
	if not decorator.can_place_furniture(data, cell, rot_deg):
		return false
	var footprint: Vector2i = decorator.get_footprint_size(data.grid_size, rot_deg)
	for dx in range(footprint.x):
		for dy in range(footprint.y):
			var c := Vector2i(cell.x + dx, cell.y + dy)
			if reserved_cells.has(c):
				return false
	return true

func place_selected_at(cell: Vector2i, save_mgr_override: Node = null) -> bool:
	_ensure_decorator()
	_ensure_placed_root()
	var is_carrying: bool = not _carrying_placed_id.is_empty()
	var target_id: String = _carrying_placed_id if is_carrying else selected_furniture_id
	if target_id.is_empty():
		status_message.emit("Chưa có món nội thất nào được chọn trong kho!", true)
		return false
	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	if not is_carrying and save_mgr != null and _get_owned_qty(save_mgr, target_id) <= 0:
		status_message.emit("Bạn đã hết món nội thất này trong kho!", true)
		return false
	if not can_place_at(target_id, cell, preview_rotation_deg):
		status_message.emit("Không thể đặt tại ô (%d, %d) — vướng đồ cố định hoặc hết chỗ!" % [cell.x, cell.y], true)
		return false
	var data := catalog.create_furniture_data(target_id)
	if data == null or not decorator.place_furniture(data, cell, preview_rotation_deg):
		return false
	var switch_to_select: bool = false
	if is_carrying:
		_carrying_placed_id = ""
		_carrying_orig_cell = Vector2i(-1, -1)
		_carrying_orig_rot = 0
		selected_furniture_id = ""
		switch_to_select = (active_tool == BuildTool.PLACE)
		carrying_changed.emit("")
	else:
		if save_mgr != null and save_mgr.has_method(&"consume_furniture_item"):
			save_mgr.call(&"consume_furniture_item", target_id, 1)
		if save_mgr != null and _get_owned_qty(save_mgr, target_id) <= 0:
			selected_furniture_id = ""
			switch_to_select = (active_tool == BuildTool.PLACE)

	_spawn_placed_node(data, cell, preview_rotation_deg)
	_sync_to_save(save_mgr)
	_play_sfx("place_furniture")
	status_message.emit("✓ Đã đặt %s (+%d Comfort)" % [data.name, data.comfort_points], false)

	if switch_to_select:
		active_tool = BuildTool.SELECT_MOVE
		tool_changed.emit(active_tool)
	_rebuild_ghost_preview()
	layout_changed.emit(get_office_comfort_score(), decorator.placed_items.size())
	return true

func remove_at(cell: Vector2i, save_mgr_override: Node = null) -> bool:
	_ensure_decorator()
	var removed_origin := _find_origin_occupying(cell)
	var removed := decorator.remove_furniture(cell)
	if removed == null:
		return false
	if _placed_nodes_by_origin.has(removed_origin):
		var node: Variant = _placed_nodes_by_origin[removed_origin]
		_placed_nodes_by_origin.erase(removed_origin)
		if node is Node and is_instance_valid(node):
			var n := node as Node
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	if save_mgr != null and save_mgr.has_method(&"add_furniture_item"):
		save_mgr.call(&"add_furniture_item", removed.id, 1)
	_sync_to_save(save_mgr)
	_play_sfx("remove_furniture")
	_rebuild_ghost_preview()
	status_message.emit("Đã thu hồi %s về kho đồ" % removed.name, false)
	layout_changed.emit(get_office_comfort_score(), decorator.placed_items.size())
	return true

func rebuild_from_save(save_mgr_override: Node = null) -> int:
	_ensure_decorator()
	_ensure_placed_root()
	_clear_placed_nodes()
	decorator.placed_items.clear()

	var save_mgr: Node = _resolve_save_manager(save_mgr_override)
	if save_mgr == null or not (&"placed_furniture" in save_mgr):
		return 0
	var saved_arr: Variant = save_mgr.get(&"placed_furniture")
	if not (saved_arr is Array):
		return 0

	var count: int = 0
	for raw_entry in (saved_arr as Array):
		if not (raw_entry is Dictionary):
			continue
		var entry := raw_entry as Dictionary
		var fid: String = str(entry.get("id", ""))
		var origin_var: Variant = entry.get("origin", [0, 0])
		var cell := Vector2i.ZERO
		if origin_var is Array and (origin_var as Array).size() >= 2:
			cell = Vector2i(int((origin_var as Array)[0]), int((origin_var as Array)[1]))
		elif origin_var is Vector2i:
			cell = origin_var as Vector2i
		var rot_deg: int = int(entry.get("rotation_deg", 0))
		if not can_place_at(fid, cell, rot_deg):
			continue
		var data := catalog.create_furniture_data(fid)
		if data != null and decorator.place_furniture(data, cell, rot_deg):
			_spawn_placed_node(data, cell, rot_deg)
			count += 1

	if not (saved_arr as Array).is_empty() and save_mgr != null and &"office_comfort_score" in save_mgr:
		save_mgr.set(&"office_comfort_score", get_office_comfort_score())
	var display_comfort: int = int(save_mgr.get(&"office_comfort_score")) if (save_mgr != null and &"office_comfort_score" in save_mgr) else get_office_comfort_score()
	layout_changed.emit(display_comfort, count)
	return count

func get_office_comfort_score() -> int:
	_ensure_decorator()
	return HubCatalogServiceScript.BASE_OFFICE_COMFORT + decorator.get_total_comfort()

func _input(event: InputEvent) -> void:
	if not is_build_mode_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = (event as InputEventKey).keycode
		if kc == KEY_R:
			rotate_preview()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		elif kc == KEY_1:
			set_build_tool(BuildTool.SELECT_MOVE)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		elif kc == KEY_X or kc == KEY_DELETE:
			if not _carrying_placed_id.is_empty():
				store_carried_to_inventory()
			else:
				set_build_tool(BuildTool.SELECT_MOVE if active_tool == BuildTool.REMOVE else BuildTool.REMOVE)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		_update_hover_from_mouse((event as InputEventMouseMotion).position)
		return
	if event is InputEventMouseButton and event.pressed:
		if get_viewport() != null and get_viewport().gui_get_hovered_control() != null:
			return
		var mb := event as InputEventMouseButton
		_update_hover_from_mouse(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if active_tool == BuildTool.REMOVE:
				if not remove_at(hovered_cell):
					status_message.emit("Không có món nội thất nào tại ô (%d, %d) để thu hồi." % [hovered_cell.x, hovered_cell.y], true)
			elif active_tool == BuildTool.SELECT_MOVE:
				if not _carrying_placed_id.is_empty():
					place_selected_at(hovered_cell)
				else:
					pick_up_placed_at(hovered_cell)
			else:
				if not _carrying_placed_id.is_empty():
					place_selected_at(hovered_cell)
				elif selected_furniture_id.is_empty() and not get_placed_furniture_at(hovered_cell).is_empty():
					pick_up_placed_at(hovered_cell)
				else:
					place_selected_at(hovered_cell)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not _carrying_placed_id.is_empty():
				store_carried_to_inventory()
			else:
				remove_at(hovered_cell)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()

func _update_hover_from_mouse(screen_pos: Vector2) -> void:
	if _build_camera == null or not is_instance_valid(_build_camera) or not _build_camera.current:
		return
	var ray_orig: Vector3 = _build_camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = _build_camera.project_ray_normal(screen_pos)
	var floor_plane := Plane(Vector3.UP, grid_origin.y)
	var hit: Variant = floor_plane.intersects_ray(ray_orig, ray_dir)
	if hit is Vector3:
		var hit_pos: Vector3 = hit as Vector3
		var gx: int = clampi(int(floor((hit_pos.x - grid_origin.x) / cell_size)), 0, grid_width - 1)
		var gz: int = clampi(int(floor((hit_pos.z - grid_origin.z) / cell_size)), 0, grid_height - 1)
		var new_cell := Vector2i(gx, gz)
		if new_cell != hovered_cell:
			hovered_cell = new_cell
			_rebuild_ghost_preview()

func _cell_footprint_center(cell: Vector2i, grid_size: Vector2i, rot_deg: int) -> Vector3:
	_ensure_decorator()
	var fp: Vector2i = decorator.get_footprint_size(grid_size, rot_deg)
	var wx: float = grid_origin.x + (float(cell.x) + float(fp.x) * 0.5) * cell_size
	var wz: float = grid_origin.z + (float(cell.y) + float(fp.y) * 0.5) * cell_size
	return Vector3(wx, grid_origin.y, wz)

func _spawn_placed_node(data: FurnitureData, cell: Vector2i, rot_deg: int) -> void:
	var f_node: Node3D = FurnitureMeshFactoryScript.build_furniture_node(data.id, data.grid_size, false, true, data.model_path)
	f_node.position = _cell_footprint_center(cell, data.grid_size, rot_deg)
	f_node.rotation_degrees.y = float(-rot_deg)
	_placed_root.add_child(f_node)
	_placed_nodes_by_origin[cell] = f_node
	var sm: Node = get_node_or_null("/root/SettingsManager") if is_inside_tree() else null
	var cel_on: bool = true
	var tier: String = "MEDIUM"
	if sm != null and is_instance_valid(sm):
		if &"cel_shading_enabled" in sm:
			cel_on = bool(sm.get(&"cel_shading_enabled"))
		if &"active_preset" in sm:
			tier = str(sm.get(&"active_preset"))
	CelShadingApplierScript.apply_to_environment_subtree(f_node, cel_on, tier)

func _rebuild_ghost_preview() -> void:
	_clear_ghost()
	_update_hover_tile()
	if not is_build_mode_active:
		return
	var is_carrying: bool = not _carrying_placed_id.is_empty()
	if not is_carrying and active_tool != BuildTool.PLACE:
		return
	var target_id: String = _carrying_placed_id if is_carrying else selected_furniture_id
	if target_id.is_empty():
		return
	if not is_carrying:
		var save_mgr: Node = _resolve_save_manager(null)
		if save_mgr != null and _get_owned_qty(save_mgr, target_id) <= 0:
			return
	var data := catalog.create_furniture_data(target_id)
	if data == null:
		return
	_hover_valid = can_place_at(target_id, hovered_cell, preview_rotation_deg)
	_ghost_node = FurnitureMeshFactoryScript.build_furniture_node(data.id, data.grid_size, true, _hover_valid)
	_ghost_node.position = _cell_footprint_center(hovered_cell, data.grid_size, preview_rotation_deg)
	_ghost_node.rotation_degrees.y = float(-preview_rotation_deg)
	add_child(_ghost_node)

func _update_hover_tile() -> void:
	_clear_hover_tile()
	if not is_build_mode_active:
		return
	var tile := MeshInstance3D.new()
	tile.name = "BuildHoverTile"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(cell_size * 0.94, 0.025, cell_size * 0.94)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var has_item: bool = not get_placed_furniture_at(hovered_cell).is_empty()
	if active_tool == BuildTool.REMOVE:
		mat.albedo_color = Color(0.98, 0.25, 0.25, 0.65) if has_item else Color(0.95, 0.55, 0.25, 0.35)
	elif active_tool == BuildTool.SELECT_MOVE and _carrying_placed_id.is_empty():
		mat.albedo_color = Color(0.25, 0.95, 0.55, 0.65) if has_item else Color(0.85, 0.92, 1.0, 0.30)
	else:
		mat.albedo_color = Color(0.95, 0.28, 0.28, 0.45) if reserved_cells.has(hovered_cell) else Color(0.22, 0.88, 1.0, 0.48)
	mesh.material = mat
	tile.mesh = mesh
	tile.position = grid_origin + Vector3((float(hovered_cell.x) + 0.5) * cell_size, 0.025, (float(hovered_cell.y) + 0.5) * cell_size)
	add_child(tile)
	_hover_tile_mesh = tile

func _clear_hover_tile() -> void:
	if _hover_tile_mesh != null and is_instance_valid(_hover_tile_mesh):
		if _hover_tile_mesh.get_parent() != null:
			_hover_tile_mesh.get_parent().remove_child(_hover_tile_mesh)
		_hover_tile_mesh.free()
	_hover_tile_mesh = null

func _rebuild_grid_overlay() -> void:
	_clear_grid_overlay()
	_grid_overlay = Node3D.new()
	_grid_overlay.name = "BuildGridOverlay"
	add_child(_grid_overlay)

	var mat_free := StandardMaterial3D.new()
	mat_free.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_free.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_free.albedo_color = Color(0.18, 0.78, 0.98, 0.24)

	var mat_reserved := StandardMaterial3D.new()
	mat_reserved.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_reserved.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_reserved.albedo_color = Color(0.92, 0.34, 0.34, 0.24)

	var tile_mesh_free := BoxMesh.new()
	tile_mesh_free.size = Vector3(cell_size * 0.90, 0.015, cell_size * 0.90)
	tile_mesh_free.material = mat_free

	var tile_mesh_res := BoxMesh.new()
	tile_mesh_res.size = Vector3(cell_size * 0.90, 0.015, cell_size * 0.90)
	tile_mesh_res.material = mat_reserved

	for gx in range(grid_width):
		for gz in range(grid_height):
			var c := Vector2i(gx, gz)
			var tile := MeshInstance3D.new()
			tile.mesh = tile_mesh_res if reserved_cells.has(c) else tile_mesh_free
			tile.position = grid_origin + Vector3((float(gx) + 0.5) * cell_size, 0.015, (float(gz) + 0.5) * cell_size)
			_grid_overlay.add_child(tile)

func _clear_ghost() -> void:
	if _ghost_node != null and is_instance_valid(_ghost_node):
		if _ghost_node.get_parent() != null:
			_ghost_node.get_parent().remove_child(_ghost_node)
		_ghost_node.free()
	_ghost_node = null

func _clear_grid_overlay() -> void:
	if _grid_overlay != null and is_instance_valid(_grid_overlay):
		if _grid_overlay.get_parent() != null:
			_grid_overlay.get_parent().remove_child(_grid_overlay)
		_grid_overlay.free()
	_grid_overlay = null

func _clear_placed_nodes() -> void:
	for k in _placed_nodes_by_origin.keys():
		var node: Variant = _placed_nodes_by_origin[k]
		if node is Node and is_instance_valid(node):
			var n := node as Node
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_placed_nodes_by_origin.clear()

func _find_origin_occupying(cell: Vector2i) -> Vector2i:
	for entry in decorator.placed_items:
		var occ: Array = entry.get("occupied_cells", [])
		if occ.has(cell):
			return entry.get("origin", cell)
	return cell

func _sync_to_save(save_mgr: Node) -> void:
	if save_mgr == null:
		return
	var saved_list: Array = []
	for entry in decorator.placed_items:
		var f: Variant = entry.get("furniture", null)
		var origin: Vector2i = entry.get("origin", Vector2i.ZERO)
		if f is FurnitureData:
			saved_list.append({
				"id": (f as FurnitureData).id,
				"origin": [origin.x, origin.y],
				"rotation_deg": int(entry.get("rotation_deg", 0)),
			})
	if &"placed_furniture" in save_mgr:
		save_mgr.set(&"placed_furniture", saved_list)
	if &"office_comfort_score" in save_mgr:
		save_mgr.set(&"office_comfort_score", get_office_comfort_score())

func _resolve_save_manager(override: Node) -> Node:
	if override != null:
		return override
	return get_node_or_null("/root/SaveManager") if is_inside_tree() else null

func _get_owned_qty(save_mgr: Node, furniture_id: String) -> int:
	if save_mgr != null and save_mgr.has_method(&"get_furniture_qty"):
		return int(save_mgr.call(&"get_furniture_qty", furniture_id))
	return 0

func _find_first_owned_furniture(save_mgr: Node) -> String:
	if save_mgr == null or not (&"owned_furniture" in save_mgr):
		return ""
	var owned_var: Variant = save_mgr.get(&"owned_furniture")
	if not (owned_var is Dictionary):
		return ""
	for raw_fid in (owned_var as Dictionary):
		if int((owned_var as Dictionary)[raw_fid]) > 0:
			return str(raw_fid)
	return ""

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)
