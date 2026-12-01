# scripts/ui/OfficeBuildOverlay.gd
class_name OfficeBuildOverlay
extends Control

const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")

signal furniture_selected(furniture_id: String)
signal tool_selected(tool_mode: int)
signal recall_all_requested()
signal rotate_requested()
signal exit_requested()

var is_open: bool = false
var active_tool_mode: int = 0
var _catalog := HubCatalogServiceScript.new()
var _static_wired: bool = false

func _ready() -> void:
	visible = false
	_wire_static_buttons()

func open_build_ui(selected_id: String = "", comfort_score: int = 500, save_mgr_override: Node = null, tool_mode: int = 0) -> void:
	_wire_static_buttons()
	is_open = true
	visible = true
	set_active_tool(tool_mode)
	refresh_palette(selected_id, comfort_score, save_mgr_override)

func close_build_ui() -> void:
	is_open = false
	visible = false

func set_active_tool(tool_mode: int) -> void:
	active_tool_mode = tool_mode
	var sel_btn := find_child("SelectMoveToolButton", true, false) as Button
	var rem_btn := find_child("RemoveToolButton", true, false) as Button
	if sel_btn != null:
		sel_btn.theme_type_variation = &"SchaleAccentButton" if active_tool_mode == 1 else &""
	if rem_btn != null:
		rem_btn.theme_type_variation = &"SchaleAccentButton" if active_tool_mode == 2 else &""

func set_comfort_score(score: int) -> void:
	var lbl := find_child("ComfortValueLabel", true, false) as Label
	if lbl != null:
		lbl.text = "Comfort: %d" % score

func set_status(text: String, is_error: bool = false) -> void:
	var lbl := find_child("BuildStatusLabel", true, false) as Label
	if lbl != null:
		lbl.text = text
		lbl.modulate = Color(1.0, 0.55, 0.55) if is_error else Color(0.65, 0.96, 0.78)

func refresh_palette(selected_id: String = "", comfort_score: int = -1, save_mgr_override: Node = null) -> void:
	if comfort_score >= 0:
		set_comfort_score(comfort_score)
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var box := find_child("PaletteItemsBox", true, false) as HBoxContainer
	if box == null:
		return
	for ch in box.get_children():
		box.remove_child(ch)
		ch.free()

	var owned_dict: Dictionary = {}
	if save_mgr != null and &"owned_furniture" in save_mgr:
		var raw_owned: Variant = save_mgr.get(&"owned_furniture")
		if raw_owned is Dictionary:
			owned_dict = raw_owned as Dictionary

	var any_owned: bool = false
	for def in _catalog.get_furniture_catalog():
		var fid: String = str(def.get("id", ""))
		var qty: int = int(owned_dict.get(fid, 0))
		if qty <= 0:
			continue
		any_owned = true
		var btn := Button.new()
		btn.name = "PaletteBtn_%s" % fid
		btn.custom_minimum_size = Vector2(210, 48)
		btn.text = "%s (x%d)\n+%d Comfort" % [str(def.get("name", fid)), qty, int(def.get("comfort_points", 0))]
		if fid == selected_id:
			btn.theme_type_variation = &"SchaleAccentButton"
		var cap_id: String = fid
		btn.pressed.connect(func() -> void: furniture_selected.emit(cap_id), CONNECT_DEFERRED)
		box.add_child(btn)

	if not any_owned:
		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyPaletteHintLabel"
		empty_lbl.theme_type_variation = &"SchaleLightLabel"
		empty_lbl.add_theme_color_override("font_color", Color(0.94, 0.97, 1.0))
		empty_lbl.text = "(Kho đồ đang trống — Bấm 'Chọn / Di chuyển [1]' hoặc click vào món đang đặt để di dời, hoặc bấm 'Thu hồi hết' / chuột phải để cất lại về kho!)"
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(empty_lbl)

func _wire_static_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var sel_btn := find_child("SelectMoveToolButton", true, false) as Button
	if sel_btn != null:
		sel_btn.pressed.connect(func() -> void: tool_selected.emit(1))
	var rem_btn := find_child("RemoveToolButton", true, false) as Button
	if rem_btn != null:
		rem_btn.pressed.connect(func() -> void: tool_selected.emit(2 if active_tool_mode != 2 else 1))
	var recall_btn := find_child("RecallAllButton", true, false) as Button
	if recall_btn != null:
		recall_btn.pressed.connect(func() -> void: recall_all_requested.emit())
	var rot_btn := find_child("RotateButton", true, false) as Button
	if rot_btn != null:
		rot_btn.pressed.connect(func() -> void: rotate_requested.emit())
	var exit_btn := find_child("ExitBuildButton", true, false) as Button
	if exit_btn != null:
		exit_btn.pressed.connect(func() -> void: exit_requested.emit())
