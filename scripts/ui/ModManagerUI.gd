# scripts/ui/ModManagerUI.gd
class_name ModManagerUI
extends Control

signal back_requested()
signal mods_reloaded()

var mod_loader: Node = null
var _ui_styles: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var refresh_btn := find_child("RefreshButton", true, false) as Button
	if refresh_btn != null and not refresh_btn.pressed.is_connected(_on_refresh_pressed):
		refresh_btn.pressed.connect(_on_refresh_pressed)
	var open_btn := find_child("OpenFolderButton", true, false) as Button
	if open_btn != null and not open_btn.pressed.is_connected(_on_open_folder_pressed):
		open_btn.pressed.connect(_on_open_folder_pressed)
	var back_btn := find_child("BackButton", true, false) as Button
	if back_btn != null and not back_btn.pressed.is_connected(_on_back_pressed):
		back_btn.pressed.connect(_on_back_pressed)
	refresh_mod_list()

func refresh_mod_list() -> Array[Dictionary]:
	var loader := _get_mod_loader()
	var mods: Array[Dictionary] = []
	if loader != null and loader.has_method(&"get_loaded_mods"):
		var raw: Variant = loader.call(&"get_loaded_mods")
		if raw is Array:
			for entry in raw:
				if entry is Dictionary:
					mods.append(entry)
	var conflicts: Array[Dictionary] = []
	if loader != null and loader.has_method(&"get_mod_conflicts"):
		var raw_c: Variant = loader.call(&"get_mod_conflicts")
		if raw_c is Array:
			for c in raw_c:
				if c is Dictionary:
					conflicts.append(c)
	var errors: Array[Dictionary] = []
	if loader != null and loader.has_method(&"get_mod_errors"):
		var raw_e: Variant = loader.call(&"get_mod_errors")
		if raw_e is Array:
			for e in raw_e:
				if e is Dictionary:
					errors.append(e)

	_rebuild_mod_list_ui(mods)
	_update_summary_and_conflicts(mods, conflicts, errors)
	return mods

func toggle_mod(mod_id: String, enabled: bool) -> void:
	var loader := _get_mod_loader()
	if loader != null and loader.has_method(&"set_mod_enabled"):
		loader.call(&"set_mod_enabled", mod_id, enabled)

func _on_refresh_pressed() -> void:
	var loader := _get_mod_loader()
	if loader != null:
		if loader.has_method(&"reload_mods"):
			loader.call(&"reload_mods")
		elif loader.has_method(&"scan_and_load_mods"):
			loader.call(&"scan_and_load_mods")
	refresh_mod_list()
	mods_reloaded.emit()

func _on_open_folder_pressed() -> void:
	var loader := _get_mod_loader()
	if loader != null and loader.has_method(&"open_mods_folder_in_os"):
		loader.call(&"open_mods_folder_in_os")

func _on_back_pressed() -> void:
	back_requested.emit()

func _get_mod_loader() -> Node:
	if mod_loader != null and is_instance_valid(mod_loader):
		return mod_loader
	if is_inside_tree():
		return get_node_or_null("/root/ModLoader")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null

func _rebuild_mod_list_ui(mods: Array[Dictionary]) -> void:
	var container := find_child("ModListContainer", true, false) as Container
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.free()

	var empty_lbl := find_child("EmptyModsLabel", true, false) as Control
	if empty_lbl != null:
		empty_lbl.visible = mods.is_empty()

	for mod_entry in mods:
		var mod_id: String = str(mod_entry.get("id", ""))
		var mod_name: String = str(mod_entry.get("name", mod_id))
		var mod_version: String = str(mod_entry.get("version", ""))
		var mod_author: String = str(mod_entry.get("author", ""))
		var mod_desc: String = str(mod_entry.get("description", ""))
		var enabled: bool = bool(mod_entry.get("enabled", true))
		var students_arr: Array = mod_entry.get("students", []) if mod_entry.get("students", []) is Array else []
		var furn_arr: Array = mod_entry.get("furniture", []) if mod_entry.get("furniture", []) is Array else []
		var zones_arr: Array = mod_entry.get("zones", []) if mod_entry.get("zones", []) is Array else []
		var sched_arr: Array = mod_entry.get("schedule_rules", []) if mod_entry.get("schedule_rules", []) is Array else []
		var econ_arr: Array = mod_entry.get("economy", []) if mod_entry.get("economy", []) is Array else []
		var shops_arr: Array = mod_entry.get("shops", []) if mod_entry.get("shops", []) is Array else []
		var quests_arr: Array = mod_entry.get("quests", []) if mod_entry.get("quests", []) is Array else []
		var pck_arr: Array = mod_entry.get("packages", []) if mod_entry.get("packages", []) is Array else []
		var local_errors: Array = mod_entry.get("errors", []) if mod_entry.get("errors", []) is Array else []
		var local_conflicts: Array = mod_entry.get("conflicts", []) if mod_entry.get("conflicts", []) is Array else []

		var card := PanelContainer.new()
		card.name = "ModCard_%s" % mod_id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _get_mod_card_style(enabled, not local_errors.is_empty() or not local_conflicts.is_empty()))

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_theme_constant_override("separation", 4)
		card.add_child(vbox)

		var top_row := HBoxContainer.new()
		top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_child(top_row)

		var check_box := CheckBox.new()
		check_box.name = "ModCheck_%s" % mod_id
		check_box.text = "%s (%s)" % [mod_name, mod_version] if not mod_version.is_empty() else mod_name
		check_box.button_pressed = enabled
		check_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check_box.add_theme_color_override("font_color", Color(0.08, 0.22, 0.42))
		check_box.toggled.connect(func(pressed: bool) -> void:
			toggle_mod(mod_id, pressed)
		, Object.CONNECT_DEFERRED)
		top_row.add_child(check_box)

		if not mod_author.is_empty():
			var author_lbl := Label.new()
			author_lbl.text = "by %s" % mod_author
			author_lbl.add_theme_font_size_override("font_size", 12)
			author_lbl.add_theme_color_override("font_color", Color(0.32, 0.44, 0.58))
			top_row.add_child(author_lbl)

		var detail_parts: PackedStringArray = []
		if not students_arr.is_empty():
			detail_parts.append("%d Học sinh" % students_arr.size())
		if not furn_arr.is_empty():
			detail_parts.append("%d Nội thất" % furn_arr.size())
		if not zones_arr.is_empty():
			detail_parts.append("%d Khu vực" % zones_arr.size())
		if not sched_arr.is_empty():
			detail_parts.append("%d Lịch trình" % sched_arr.size())
		if not econ_arr.is_empty():
			detail_parts.append("%d Kinh tế" % econ_arr.size())
		if not shops_arr.is_empty():
			detail_parts.append("%d Cửa hàng" % shops_arr.size())
		if not quests_arr.is_empty():
			detail_parts.append("%d Nhiệm vụ" % quests_arr.size())
		if not pck_arr.is_empty():
			detail_parts.append("%d Gói .pck" % pck_arr.size())
		if not local_conflicts.is_empty():
			detail_parts.append("%d xung đột" % local_conflicts.size())
		if not local_errors.is_empty():
			detail_parts.append("%d lỗi JSON" % local_errors.size())

		if not mod_desc.is_empty() or not detail_parts.is_empty():
			var sub_lbl := Label.new()
			var summary_str: String = " • ".join(detail_parts)
			sub_lbl.text = "%s%s" % [
				mod_desc + (" — " if not mod_desc.is_empty() and not summary_str.is_empty() else ""),
				summary_str
			]
			sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub_lbl.add_theme_font_size_override("font_size", 12)
			sub_lbl.add_theme_color_override(
				"font_color",
				Color(0.75, 0.22, 0.18) if (not local_errors.is_empty() or not local_conflicts.is_empty()) else Color(0.24, 0.34, 0.46)
			)
			vbox.add_child(sub_lbl)

		container.add_child(card)

func _update_summary_and_conflicts(mods: Array[Dictionary], conflicts: Array[Dictionary], errors: Array[Dictionary]) -> void:
	var enabled_count: int = 0
	for m in mods:
		if bool(m.get("enabled", true)):
			enabled_count += 1
	var summary_lbl := find_child("StatusSummaryLabel", true, false) as Label
	if summary_lbl != null:
		summary_lbl.text = "Đã quét %d mod (%d đang bật)  •  %d xung đột  •  %d lỗi JSON" % [
			mods.size(), enabled_count, conflicts.size(), errors.size()
		]

	var banner := find_child("ConflictBanner", true, false) as Control
	var conflict_lbl := find_child("ConflictLabel", true, false) as Label
	var has_issues: bool = not conflicts.is_empty() or not errors.is_empty()
	if banner != null:
		banner.visible = has_issues
	if conflict_lbl != null:
		if not has_issues:
			conflict_lbl.text = ""
		else:
			var lines: PackedStringArray = []
			for c in conflicts:
				lines.append("⚠ [%s] %s (%s -> %s)" % [
					str(c.get("type", "CONFLICT")),
					str(c.get("id", "")),
					str(c.get("existing_mod", c.get("existing_path", "?"))),
					str(c.get("overriding_mod", c.get("path", "?")))
				])
			for e in errors:
				lines.append("✖ [%s] %s: %s" % [
					str(e.get("mod_id", "?")),
					str(e.get("file", "?")),
					str(e.get("reason", "Lỗi không xác định"))
				])
			conflict_lbl.text = "\n".join(lines)

func _get_mod_card_style(enabled: bool, has_issue: bool) -> StyleBoxFlat:
	var key: String = "%s_%s" % [str(enabled), str(has_issue)]
	if _ui_styles.has(key):
		return _ui_styles[key]
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 8.0
	sb.corner_radius_top_left = 7
	sb.corner_radius_top_right = 7
	sb.corner_radius_bottom_right = 7
	sb.corner_radius_bottom_left = 7
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	if has_issue:
		sb.bg_color = Color(1.0, 0.94, 0.92, 0.98)
		sb.border_color = Color(0.88, 0.34, 0.22, 0.95)
	elif enabled:
		sb.bg_color = Color(0.95, 0.98, 1.0, 0.98)
		sb.border_color = Color(0.14, 0.62, 0.96, 0.95)
	else:
		sb.bg_color = Color(0.92, 0.94, 0.96, 0.85)
		sb.border_color = Color(0.70, 0.76, 0.82, 0.85)
	_ui_styles[key] = sb
	return sb
