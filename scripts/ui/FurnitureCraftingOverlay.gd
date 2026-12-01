# scripts/ui/FurnitureCraftingOverlay.gd
class_name FurnitureCraftingOverlay
extends Control

const CraftingChamberManagerScript := preload("res://scripts/hub/CraftingChamberManager.gd")
const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")
const ItemRowPrefab := preload("res://scenes/ui/components/item_action_row.tscn")

signal crafting_closed()
signal furniture_crafted(furniture_id: String)

var is_open: bool = false
var crafting_manager := CraftingChamberManagerScript.new()
var _catalog := HubCatalogServiceScript.new()
var _static_wired: bool = false

func _ready() -> void:
	visible = false
	_wire_static_buttons()

func open_crafting(save_mgr_override: Node = null) -> void:
	_wire_static_buttons()
	is_open = true
	visible = true
	var title_lbl := find_child("CraftingTitleLabel", true, false) as Label
	if title_lbl != null:
		title_lbl.text = "%s  //  CHẾ TẠO NỘI THẤT VĂN PHÒNG (TẦNG 1)" % crafting_manager.facility_display_name.to_upper()
	var status_lbl := find_child("CraftingStatusLabel", true, false) as Label
	if status_lbl != null:
		status_lbl.text = "Chế tạo nội thất mất +0.5h. Lên tầng 2 bấm [B] để bài trí vào Văn phòng!"
		status_lbl.modulate = Color(0.18, 0.34, 0.52)
	refresh_crafting(save_mgr_override)

func close_crafting() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	crafting_closed.emit()

func craft_furniture_by_id(
	furniture_id: String,
	save_mgr_override: Node = null,
	day_cycle_override: Node = null
) -> Dictionary:
	var data := _catalog.create_furniture_data(furniture_id)
	if data == null:
		return {"ok": false, "error": "INVALID_FURNITURE"}
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr == null:
		return {"ok": false, "error": "NO_SAVE_MANAGER"}

	var counts: Dictionary = save_mgr.call(&"get_inventory_counts_dict") if save_mgr.has_method(&"get_inventory_counts_dict") else {}
	var status_lbl := find_child("CraftingStatusLabel", true, false) as Label
	if not crafting_manager.craft_furniture(data, counts):
		if status_lbl != null:
			status_lbl.text = "Thiếu nguyên liệu để chế tạo %s!" % data.name
			status_lbl.modulate = Color(0.85, 0.22, 0.22)
		return {"ok": false, "error": "INSUFFICIENT_MATERIALS"}

	if save_mgr.has_method(&"apply_inventory_counts_dict"):
		save_mgr.call(&"apply_inventory_counts_dict", counts)
	if save_mgr.has_method(&"add_furniture_item"):
		save_mgr.call(&"add_furniture_item", data.id, 1)

	var dcm: Node = day_cycle_override if day_cycle_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	if dcm != null and dcm.has_method(&"advance_time"):
		dcm.call(&"advance_time", 0.5)

	if status_lbl != null:
		status_lbl.text = "✓ Đã chế tạo +1 %s (+%d Comfort, +0.5h)! Lên tầng 2 bấm [B] để đặt." % [data.name, data.comfort_points]
		status_lbl.modulate = Color(0.08, 0.55, 0.25)

	_play_sfx("craft")
	refresh_crafting(save_mgr)
	furniture_crafted.emit(data.id)
	return {"ok": true, "furniture_id": data.id, "comfort_points": data.comfort_points}

func refresh_crafting(save_mgr_override: Node = null) -> void:
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var counts: Dictionary = save_mgr.call(&"get_inventory_counts_dict") if (save_mgr != null and save_mgr.has_method(&"get_inventory_counts_dict")) else {}

	var mat_lbl := find_child("CraftingMaterialsLabel", true, false) as Label
	if mat_lbl != null:
		mat_lbl.text = "Kho vật liệu: Gỗ x%d  |  Vải x%d  |  Thép x%d  |  Hợp kim x%d  |  Linh kiện x%d" % [
			int(counts.get("wood", 0)),
			int(counts.get("fabric", 0)),
			int(counts.get("steel", 0)),
			int(counts.get("rare_alloy", 0)),
			int(counts.get("crafting_material", 0)),
		]

	var list_box := find_child("CraftingRecipesBox", true, false) as VBoxContainer
	if list_box == null:
		return
	for ch in list_box.get_children():
		list_box.remove_child(ch)
		ch.free()

	for def in _catalog.get_furniture_catalog():
		var fid: String = str(def.get("id", ""))
		var fdata := _catalog.create_furniture_data(fid)
		if fdata == null:
			continue
		var can_make: bool = crafting_manager.can_craft_furniture(fdata, counts)
		var owned_qty: int = int(save_mgr.call(&"get_furniture_qty", fid)) if (save_mgr != null and save_mgr.has_method(&"get_furniture_qty")) else 0

		var req_parts: PackedStringArray = []
		for mk in fdata.craft_materials:
			req_parts.append("%s x%d" % [str(mk), int(fdata.craft_materials[mk])])

		var btn := ItemRowPrefab.instantiate() as Button
		if btn == null:
			btn = Button.new()
		btn.name = "CraftFurnBtn_%s" % fid
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.text = "%s (%dx%d | +%d Comfort)  |  Đang có: %d  |  Cần: %s" % [
			fdata.name,
			fdata.grid_size.x,
			fdata.grid_size.y,
			fdata.comfort_points,
			owned_qty,
			", ".join(req_parts),
		]
		btn.tooltip_text = "%s\n%s" % [fdata.name, str(def.get("description", ""))]
		btn.disabled = not can_make
		if can_make:
			btn.theme_type_variation = &"SchaleAccentButton"
		var cap_id: String = fid
		btn.pressed.connect(func() -> void: craft_furniture_by_id(cap_id), CONNECT_DEFERRED)
		list_box.add_child(btn)

func _wire_static_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var close_btn := find_child("CloseCraftingButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.connect(close_crafting)

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)
