# scripts/ui/SaveLoadOverlay.gd
class_name SaveLoadOverlay
extends Control

const MODE_LOAD: String = "LOAD"
const MODE_SAVE: String = "SAVE"

signal slot_saved(slot: int)
signal slot_loaded(slot: int)
signal slot_deleted(slot: int)
signal closed()

var is_open: bool = false
var current_mode: String = MODE_LOAD
var save_manager: Node = null

var _pending_overwrite_slot: int = -1
var _pending_delete_slot: int = -1
var _ui_styles: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = is_open
	var close_btn := find_child("CloseButton", true, false) as Button
	if close_btn != null and not close_btn.pressed.is_connected(close_overlay):
		close_btn.pressed.connect(close_overlay)
	refresh_slots()

func open_overlay(mode: String = MODE_LOAD) -> void:
	var normalized: String = mode.strip_edges().to_upper()
	current_mode = MODE_SAVE if normalized == MODE_SAVE else MODE_LOAD
	_pending_overwrite_slot = -1
	_pending_delete_slot = -1
	is_open = true
	visible = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_status("")
	refresh_slots()

func close_overlay() -> void:
	is_open = false
	visible = false
	_pending_overwrite_slot = -1
	_pending_delete_slot = -1
	closed.emit()

func refresh_slots() -> void:
	var title_lbl := find_child("TitleLabel", true, false) as Label
	if title_lbl != null:
		title_lbl.text = "LƯU TRÒ CHƠI (CHỌN SLOT)" if current_mode == MODE_SAVE else "TẢI TRÒ CHƠI (CHỌN SLOT)"

	var container := find_child("SlotListContainer", true, false) as VBoxContainer
	if container == null:
		return

	for child in container.get_children():
		container.remove_child(child)
		child.free()

	var mgr := _get_save_manager()
	var summaries_by_slot: Dictionary = {}
	var active_slot: int = 1
	if mgr != null:
		if mgr.has_method(&"get_save_slots"):
			var raw_slots: Variant = mgr.call(&"get_save_slots")
			if raw_slots is Array:
				for entry in raw_slots:
					if entry is Dictionary:
						summaries_by_slot[int(entry.get("slot", -1))] = entry
		if &"current_slot" in mgr:
			active_slot = int(mgr.get(&"current_slot"))

	var slot_ids: Array[int] = [0, 1, 2, 3]
	for slot_id in slot_ids:
		var summary: Dictionary = summaries_by_slot.get(slot_id, {})
		container.add_child(_build_slot_card(slot_id, summary, active_slot))

func _build_slot_card(slot_id: int, summary: Dictionary, active_slot: int) -> PanelContainer:
	var occupied: bool = not summary.is_empty()
	var is_autosave: bool = (slot_id == 0)

	var card := PanelContainer.new()
	card.name = "SlotCard_%d" % slot_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 82)
	card.add_theme_stylebox_override("panel", _get_card_style(occupied, is_autosave, slot_id == active_slot))

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 12)
	card.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var header_lbl := Label.new()
	header_lbl.name = "SlotTitle_%d" % slot_id
	var title_text: String = "AUTO-SAVE (Slot 0)" if is_autosave else "SLOT %d" % slot_id
	if not is_autosave and slot_id == active_slot:
		title_text += "  •  Đang hoạt động"
	header_lbl.text = title_text
	header_lbl.add_theme_font_size_override("font_size", 15)
	header_lbl.add_theme_color_override("font_color", Color(0.08, 0.35, 0.68) if occupied else Color(0.32, 0.40, 0.50))
	info_vbox.add_child(header_lbl)

	var detail_lbl := Label.new()
	detail_lbl.name = "SlotDetail_%d" % slot_id
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_lbl.add_theme_font_size_override("font_size", 12)
	if occupied:
		var day_val: int = int(summary.get("day", 1))
		var hour_val: float = float(summary.get("hour", 7.0))
		var credits_val: int = int(summary.get("credits", 0))
		var comfort_val: int = int(summary.get("comfort", 500))
		var zone_name: String = _format_zone_name(str(summary.get("zone", "schale_building")))
		var play_str: String = _format_playtime(float(summary.get("playtime", 0.0)))
		var hh: int = int(floor(fposmod(hour_val, 24.0))) % 24
		var mm: int = int(round((hour_val - floor(hour_val)) * 60.0)) % 60
		detail_lbl.text = "Ngày %d • %02d:%02d  |  %d Credits  |  Comfort %d\n%s  •  Thời gian chơi: %s" % [
			day_val, hh, mm, credits_val, comfort_val, zone_name, play_str
		]
		detail_lbl.add_theme_color_override("font_color", Color(0.14, 0.22, 0.34))
	else:
		detail_lbl.text = "(Trống — Chưa có dữ liệu lưu)"
		detail_lbl.add_theme_color_override("font_color", Color(0.45, 0.52, 0.60))
	info_vbox.add_child(detail_lbl)

	var actions_hbox := HBoxContainer.new()
	actions_hbox.alignment = BoxContainer.ALIGNMENT_END
	actions_hbox.add_theme_constant_override("separation", 8)
	hbox.add_child(actions_hbox)

	if current_mode == MODE_SAVE:
		if is_autosave:
			var auto_btn := Button.new()
			auto_btn.name = "AutoReadonlyBtn_%d" % slot_id
			auto_btn.text = "Tự động lưu"
			auto_btn.disabled = true
			auto_btn.custom_minimum_size = Vector2(126, 36)
			actions_hbox.add_child(auto_btn)
		else:
			var save_btn := Button.new()
			save_btn.name = "SaveSlotBtn_%d" % slot_id
			save_btn.custom_minimum_size = Vector2(126, 36)
			if not occupied:
				save_btn.text = "Lưu vào đây"
			elif _pending_overwrite_slot == slot_id:
				save_btn.text = "Xác nhận ghi đè?"
				save_btn.add_theme_color_override("font_color", Color(1.0, 0.68, 0.28))
			else:
				save_btn.text = "Ghi đè"
			save_btn.pressed.connect(_on_save_slot_pressed.bind(slot_id, occupied), Object.CONNECT_DEFERRED)
			actions_hbox.add_child(save_btn)
	else:
		var load_btn := Button.new()
		load_btn.name = "LoadSlotBtn_%d" % slot_id
		load_btn.custom_minimum_size = Vector2(110, 36)
		load_btn.text = "Tải"
		load_btn.disabled = not occupied
		load_btn.pressed.connect(_on_load_slot_pressed.bind(slot_id), Object.CONNECT_DEFERRED)
		actions_hbox.add_child(load_btn)

	if occupied:
		var del_btn := Button.new()
		del_btn.name = "DeleteSlotBtn_%d" % slot_id
		del_btn.custom_minimum_size = Vector2(96, 36)
		del_btn.text = "Xác nhận xóa?" if _pending_delete_slot == slot_id else "Xóa"
		if _pending_delete_slot == slot_id:
			del_btn.add_theme_color_override("font_color", Color(1.0, 0.52, 0.52))
		del_btn.pressed.connect(_on_delete_slot_pressed.bind(slot_id), Object.CONNECT_DEFERRED)
		actions_hbox.add_child(del_btn)

	return card

func _on_save_slot_pressed(slot_id: int, occupied: bool) -> void:
	_pending_delete_slot = -1
	if occupied and _pending_overwrite_slot != slot_id:
		_pending_overwrite_slot = slot_id
		_set_status("Nhấn lại 'Xác nhận ghi đè?' để lưu đè lên Slot %d." % slot_id, false)
		refresh_slots()
		return
	_pending_overwrite_slot = -1
	var mgr := _get_save_manager()
	if mgr != null and mgr.has_method(&"save_game"):
		var ok: bool = bool(mgr.call(&"save_game", slot_id))
		if ok:
			_set_status("Đã lưu dữ liệu vào Slot %d!" % slot_id, false)
			refresh_slots()
			slot_saved.emit(slot_id)
		else:
			_set_status("Không thể lưu vào Slot %d!" % slot_id, true)

func _on_load_slot_pressed(slot_id: int) -> void:
	_pending_overwrite_slot = -1
	_pending_delete_slot = -1
	var mgr := _get_save_manager()
	if mgr != null and mgr.has_method(&"load_game"):
		var ok: bool = bool(mgr.call(&"load_game", slot_id))
		if ok:
			_set_status("Đã tải dữ liệu từ Slot %d!" % slot_id, false)
			slot_loaded.emit(slot_id)
		else:
			_set_status("Tải dữ liệu Slot %d thất bại!" % slot_id, true)
			refresh_slots()

func _on_delete_slot_pressed(slot_id: int) -> void:
	_pending_overwrite_slot = -1
	if _pending_delete_slot != slot_id:
		_pending_delete_slot = slot_id
		_set_status("Nhấn lại 'Xác nhận xóa?' để xóa dữ liệu Slot %d." % slot_id, false)
		refresh_slots()
		return
	_pending_delete_slot = -1
	var mgr := _get_save_manager()
	if mgr != null and mgr.has_method(&"delete_save"):
		var ok: bool = bool(mgr.call(&"delete_save", slot_id))
		if ok:
			_set_status("Đã xóa bản lưu Slot %d." % slot_id, false)
			refresh_slots()
			slot_deleted.emit(slot_id)
		else:
			_set_status("Không thể xóa Slot %d!" % slot_id, true)

func _set_status(msg: String, is_error: bool = false) -> void:
	var status_lbl := find_child("StatusLabel", true, false) as Label
	if status_lbl == null:
		return
	status_lbl.text = msg
	status_lbl.add_theme_color_override(
		"font_color",
		Color(0.85, 0.20, 0.22) if is_error else Color(0.08, 0.50, 0.30)
	)

func _get_card_style(occupied: bool, is_autosave: bool, is_active: bool) -> StyleBoxFlat:
	var key: String = "%s_%s_%s" % [str(occupied), str(is_autosave), str(is_active)]
	if _ui_styles.has(key):
		return _ui_styles[key]
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = 14.0
	sb.content_margin_top = 10.0
	sb.content_margin_right = 14.0
	sb.content_margin_bottom = 10.0
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_right = 8
	sb.corner_radius_bottom_left = 8
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	if is_active:
		sb.bg_color = Color(0.90, 0.96, 1.0, 0.98)
		sb.border_color = Color(0.10, 0.60, 0.96, 1.0)
	elif is_autosave and occupied:
		sb.bg_color = Color(0.92, 0.98, 0.97, 0.98)
		sb.border_color = Color(0.14, 0.72, 0.62, 0.95)
	elif occupied:
		sb.bg_color = Color(0.96, 0.98, 1.0, 0.96)
		sb.border_color = Color(0.54, 0.74, 0.92, 0.95)
	else:
		sb.bg_color = Color(0.93, 0.95, 0.97, 0.85)
		sb.border_color = Color(0.76, 0.82, 0.88, 0.85)
	_ui_styles[key] = sb
	return sb

func _format_zone_name(zone_id: String) -> String:
	match zone_id.strip_edges().to_lower():
		"schale_building":
			return "Tòa nhà Schale"
		"schale_office":
			return "Văn phòng Sensei"
		_:
			return zone_id if not zone_id.is_empty() else "Tòa nhà Schale"

func _format_playtime(seconds: float) -> String:
	var total_sec: int = maxi(0, int(round(seconds)))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	var hrs: int = mins / 60
	mins = mins % 60
	if hrs > 0:
		return "%02d:%02d:%02d" % [hrs, mins, secs]
	return "%02d:%02d" % [mins, secs]

func _get_save_manager() -> Node:
	if save_manager != null and is_instance_valid(save_manager):
		return save_manager
	if is_inside_tree():
		return get_node_or_null("/root/SaveManager")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("SaveManager")
	return null
