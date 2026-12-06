# scripts/ui/StudentRosterUI.gd
class_name StudentRosterUI
extends Control

signal roster_opened
signal roster_closed
signal skin_changed(student_id: String, skin_id: String)
signal momotalk_requested(student_id: String)
signal bond_quest_unlocked(student_id: String, gate_level: int)
signal terminal_return_requested

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const BondProgressTrackerScript := preload("res://scripts/intimacy/BondProgressTracker.gd")
const ItemRowPrefab := preload("res://scenes/ui/components/item_action_row.tscn")
const IconSkinTex := preload("res://assets/ui/icons/icon_skin.svg")

var is_open: bool = false
var selected_student_id: String = ""
var active_office_student_ids: Array[String] = []

var save_manager_override: Node = null
var mod_loader_override: Node = null
var event_bus_override: Node = null

var _catalog := StudentCatalogServiceScript.new()
var _bond_tracker := BondProgressTrackerScript.new()
var _ui_built: bool = false

var _back_terminal_btn: Button = null
var _close_btn: Button = null
var _momo_btn: Button = null
var _roster_list_box: VBoxContainer = null
var _full_name_lbl: Label = null
var _meta_lbl: Label = null
var _combat_stats_lbl: Label = null
var _ex_skill_lbl: Label = null
var _skin_buttons_box: Container = null
var _bond_status_lbl: Label = null
var _bond_bar: ProgressBar = null
var _fav_pref_lbl: Label = null
var _quest_list_box: VBoxContainer = null
var _status_lbl: Label = null

func _ready() -> void:
	name = "StudentRosterMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false

func open_roster(preselect_student_id: String = "", office_ids: Array = []) -> void:
	_build_ui()
	active_office_student_ids.clear()
	for raw_oid in office_ids:
		active_office_student_ids.append(str(raw_oid))
	var ids: Array[String] = _catalog.get_all_student_ids(_get_mod_loader())
	if not preselect_student_id.is_empty() and ids.has(preselect_student_id):
		selected_student_id = preselect_student_id
	elif selected_student_id.is_empty() or not ids.has(selected_student_id):
		selected_student_id = ids[0] if not ids.is_empty() else ""

	is_open = true
	visible = true
	if _status_lbl != null:
		_status_lbl.text = ""
	refresh_roster()
	roster_opened.emit()

func close_roster() -> void:
	if not is_open:
		visible = false
		return
	is_open = false
	visible = false
	roster_closed.emit()

func select_student(student_id: String) -> void:
	if student_id.is_empty():
		return
	selected_student_id = student_id
	if _status_lbl != null:
		_status_lbl.text = ""
	refresh_roster()

func select_skin(skin_id: String) -> bool:
	if selected_student_id.is_empty() or skin_id.is_empty():
		return false
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and save_mgr.has_method(&"set_student_skin"):
		save_mgr.call(&"set_student_skin", selected_student_id, skin_id)
	if _status_lbl != null:
		var skin_def: Dictionary = _catalog.get_skin_definition(selected_student_id, skin_id, _get_mod_loader())
		_status_lbl.text = "✓ Đã đổi trang phục sang: %s" % str(skin_def.get("label", skin_id))
		_status_lbl.modulate = Color(0.08, 0.55, 0.25)
	skin_changed.emit(selected_student_id, skin_id)
	refresh_roster()
	return true

func unlock_bond_quest(gate_level: int) -> Dictionary:
	if selected_student_id.is_empty():
		return {"success": false, "reason": "NO_STUDENT"}
	var save_mgr: Node = _get_save_manager()
	var ml: Node = _get_mod_loader()
	_hydrate_tracker(save_mgr, selected_student_id)
	var cur_lvl: int = _bond_tracker.get_bond_level(selected_student_id)
	if cur_lvl < gate_level:
		return {"success": false, "reason": "LEVEL_TOO_LOW"}
	if save_mgr != null and save_mgr.has_method(&"is_bond_gate_completed") and bool(save_mgr.call(&"is_bond_gate_completed", selected_student_id, gate_level)):
		return {"success": false, "reason": "ALREADY_COMPLETED"}

	_bond_tracker.complete_bond_quest_gate(selected_student_id, gate_level)
	var quest_def: Dictionary = _catalog.get_bond_quest_definition(selected_student_id, gate_level, ml)
	var card_id: String = str(quest_def.get("reward_card_id", ""))
	var credits_reward: int = 250 * maxi(1, int(round(float(gate_level) / 5.0)))

	if save_mgr != null:
		if save_mgr.has_method(&"mark_bond_gate_completed"):
			save_mgr.call(&"mark_bond_gate_completed", selected_student_id, gate_level)
		if save_mgr.has_method(&"sync_from_bond_tracker"):
			save_mgr.call(&"sync_from_bond_tracker", _bond_tracker, selected_student_id)
		if save_mgr.has_method(&"add_credits"):
			save_mgr.call(&"add_credits", credits_reward)
		if not card_id.is_empty() and &"unlocked_roguelike_cards" in save_mgr:
			var cards_var: Variant = save_mgr.get(&"unlocked_roguelike_cards")
			if cards_var is Array and not (cards_var as Array).has(card_id):
				(cards_var as Array).append(card_id)

	if _status_lbl != null:
		_status_lbl.text = "★ Hoàn thành Bond Quest Lv.%d: +%d Credits & Mở thẻ %s" % [
			gate_level, credits_reward, str(quest_def.get("reward_card_name", card_id))
		]
		_status_lbl.modulate = Color(0.08, 0.55, 0.25)
	bond_quest_unlocked.emit(selected_student_id, gate_level)
	refresh_roster()
	return {"success": true, "gate_level": gate_level, "reward_card_id": card_id, "credits": credits_reward}

func refresh_roster(office_ids: Array = []) -> void:
	_build_ui()
	if not office_ids.is_empty():
		active_office_student_ids.clear()
		for raw_oid in office_ids:
			active_office_student_ids.append(str(raw_oid))
	var ml: Node = _get_mod_loader()
	var save_mgr: Node = _get_save_manager()
	var ids: Array[String] = _catalog.get_all_student_ids(ml)
	if selected_student_id.is_empty() and not ids.is_empty():
		selected_student_id = ids[0]

	_rebuild_student_list(ids, save_mgr, ml)
	_refresh_detail_panel(save_mgr, ml)
	_queue_roster_card_bounds()

func _rebuild_student_list(ids: Array[String], save_mgr: Node, ml: Node) -> void:
	_clear_container(_roster_list_box)
	if _roster_list_box == null:
		return
	for sid in ids:
		var prof: Dictionary = _catalog.get_student_profile(sid, ml)
		_hydrate_tracker(save_mgr, sid)
		var lvl: int = _bond_tracker.get_bond_level(sid)
		var is_here: bool = active_office_student_ids.has(sid)
		var btn := ItemRowPrefab.instantiate() as Button
		if btn == null:
			btn = Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.name = "RosterStudentBtn_%s" % sid
		if sid == selected_student_id:
			btn.theme_type_variation = &"SchaleAccentButton"
		var here_tag: String = " [Đang ở VP]" if is_here else ""
		btn.text = "%s (Lv.%d)%s" % [str(prof.get("student_name", sid)), lvl, here_tag]
		var target_sid: String = sid
		btn.pressed.connect(func() -> void: select_student(target_sid), CONNECT_DEFERRED)
		_roster_list_box.add_child(btn)

func _refresh_detail_panel(save_mgr: Node, ml: Node) -> void:
	if selected_student_id.is_empty():
		return
	var prof: Dictionary = _catalog.get_student_profile(selected_student_id, ml)
	_hydrate_tracker(save_mgr, selected_student_id)
	var cur_lvl: int = _bond_tracker.get_bond_level(selected_student_id)
	var cur_exp: int = _bond_tracker.get_bond_exp(selected_student_id)
	var needed_exp: int = _bond_tracker.get_level_up_threshold(cur_lvl)
	var is_locked: bool = _bond_tracker.is_bond_gate_locked(selected_student_id)

	var role_names: Dictionary = {
		StudentData.CombatRole.TANKER: "TANKER",
		StudentData.CombatRole.DAMAGE_DEALER: "DAMAGE DEALER",
		StudentData.CombatRole.HEALER: "HEALER",
		StudentData.CombatRole.BUFFER: "SUPPORT",
	}
	var slot_label: String = "STRIKER" if int(prof.get("squad_slot", StudentData.SquadSlot.STRIKER)) == StudentData.SquadSlot.STRIKER else "SPECIAL"
	var role_label: String = str(role_names.get(int(prof.get("role", StudentData.CombatRole.DAMAGE_DEALER)), "STRIKER"))

	if _full_name_lbl != null:
		_full_name_lbl.text = str(prof.get("full_name", selected_student_id))
		_full_name_lbl.tooltip_text = _full_name_lbl.text
	if _meta_lbl != null:
		var pres_text: String = "  |  ✓ Đang có mặt tại Văn phòng" if active_office_student_ids.has(selected_student_id) else "  |  Ngoài khu vực"
		_meta_lbl.text = "%s  •  %s (%s)  •  Vũ khí: %s%s" % [
			str(prof.get("club", "Schale")),
			slot_label,
			role_label,
			str(prof.get("weapon_class", "AR")),
			pres_text,
		]
		_meta_lbl.tooltip_text = _meta_lbl.text

	var stats: Dictionary = _catalog.get_student_combat_stats(selected_student_id, ml)
	if _combat_stats_lbl != null:
		_combat_stats_lbl.text = "HP: %d   |   ATK: %d   |   DEF: %d   |   Tốc chạy: %.1f   |   Tầm bắn: %.1fm" % [
			int(stats.get("hp", 1200)),
			int(stats.get("atk", 150)),
			int(stats.get("def", 60)),
			float(stats.get("speed", 4.5)),
			float(stats.get("range", 10.0)),
		]
	if _ex_skill_lbl != null:
		_ex_skill_lbl.text = "EX Skill: %s (Cost %d) — %s" % [
			str(stats.get("ex_skill_name", "EX Skill")),
			int(stats.get("ex_skill_cost", 3)),
			str(stats.get("ex_skill_desc", "")),
		]

	if _bond_status_lbl != null:
		var lock_txt: String = "  [⚠ Tạm khóa Gate Lv.%d]" % cur_lvl if is_locked else ""
		_bond_status_lbl.text = "★ BOND LV.%d (%d / %d EXP)%s" % [cur_lvl, cur_exp, needed_exp, lock_txt]
		_bond_status_lbl.tooltip_text = _bond_status_lbl.text
	if _bond_bar != null:
		_bond_bar.max_value = float(maxi(1, needed_exp))
		_bond_bar.value = float(mini(cur_exp, needed_exp))

	if _fav_pref_lbl != null:
		var gift_meta: Dictionary = _catalog.get_item_meta(str(prof.get("favorite_gift", "")))
		var food_meta: Dictionary = _catalog.get_item_meta(str(prof.get("favorite_food", "")))
		_fav_pref_lbl.text = "Quà yêu thích: %s (x1.5 EXP)   |   Món yêu thích: %s" % [
			str(gift_meta.get("name", "")),
			str(food_meta.get("name", "")),
		]

	var active_skin: String = "default"
	if save_mgr != null and save_mgr.has_method(&"get_student_skin"):
		active_skin = str(save_mgr.call(&"get_student_skin", selected_student_id))

	_clear_container(_skin_buttons_box)
	if _skin_buttons_box != null:
		for sdef in _catalog.get_skin_list(selected_student_id, ml):
			var sid_key: String = str(sdef.get("id", "default"))
			var sbtn := Button.new()
			sbtn.name = "RosterSkinBtn_%s" % sid_key
			sbtn.custom_minimum_size = Vector2(0, 34)
			sbtn.icon = IconSkinTex
			sbtn.expand_icon = true
			sbtn.text = "%s %s" % ["✓" if sid_key == active_skin else "Mặc:", str(sdef.get("label", sid_key))]
			sbtn.tooltip_text = sbtn.text
			sbtn.disabled = (sid_key == active_skin)
			if sid_key == active_skin:
				sbtn.theme_type_variation = &"SchaleAccentButton"
			var cap_skin: String = sid_key
			sbtn.pressed.connect(func() -> void: select_skin(cap_skin), CONNECT_DEFERRED)
			_skin_buttons_box.add_child(sbtn)

	_clear_container(_quest_list_box)
	if _quest_list_box != null:
		for qdef in _catalog.get_all_bond_quests(selected_student_id, ml):
			var glvl: int = int(qdef.get("level", 5))
			var title: String = str(qdef.get("title", "Bond Quest"))
			var card_name: String = str(qdef.get("reward_card_name", ""))
			var done: bool = bool(save_mgr.call(&"is_bond_gate_completed", selected_student_id, glvl)) if (save_mgr != null and save_mgr.has_method(&"is_bond_gate_completed")) else false
			var qbtn := ItemRowPrefab.instantiate() as Button
			if qbtn == null:
				qbtn = Button.new()
				qbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			qbtn.name = "RosterQuestBtn_%d" % glvl
			if done:
				qbtn.text = "✓ [Đã mở khóa] Lv.%d: %s (%s)" % [glvl, title, card_name]
				qbtn.disabled = true
			elif cur_lvl >= glvl:
				qbtn.text = "★ [MỞ KHÓA] Lv.%d: %s -> %s" % [glvl, title, card_name]
				qbtn.disabled = false
			else:
				qbtn.text = "🔒 [Cần Bond Lv.%d] %s" % [glvl, title]
				qbtn.disabled = true
			var cap_lvl: int = glvl
			qbtn.pressed.connect(func() -> void: unlock_bond_quest(cap_lvl), CONNECT_DEFERRED)
			_quest_list_box.add_child(qbtn)

func _on_momotalk_pressed() -> void:
	var sid: String = selected_student_id
	momotalk_requested.emit(sid)
	close_roster()

func _on_back_to_terminal_pressed() -> void:
	terminal_return_requested.emit()
	close_roster()

func _hydrate_tracker(save_mgr: Node, student_id: String) -> void:
	_bond_tracker.event_bus = _get_event_bus()
	if save_mgr != null and save_mgr.has_method(&"hydrate_bond_tracker"):
		save_mgr.call(&"hydrate_bond_tracker", _bond_tracker, student_id)
	else:
		_bond_tracker.seed_student_bond(student_id, 1, 0)

func _build_ui() -> void:
	if _ui_built:
		return
	var card := find_child("RosterCard", true, false) as PanelContainer
	if card != null:
		_back_terminal_btn = find_child("BackToTerminalButton", true, false) as Button
		_close_btn = find_child("CloseRosterButton", true, false) as Button
		_momo_btn = find_child("OpenMomoTalkButton", true, false) as Button
		_roster_list_box = find_child("RosterListBox", true, false) as VBoxContainer
		_full_name_lbl = find_child("StudentFullNameLabel", true, false) as Label
		_meta_lbl = find_child("StudentMetaLabel", true, false) as Label
		_combat_stats_lbl = find_child("CombatStatsLabel", true, false) as Label
		_ex_skill_lbl = find_child("ExSkillLabel", true, false) as Label
		_skin_buttons_box = find_child("SkinButtonsBox", true, false) as Container
		_bond_status_lbl = find_child("BondStatusLabel", true, false) as Label
		_bond_bar = find_child("BondProgressBar", true, false) as ProgressBar
		_fav_pref_lbl = find_child("FavPreferencesLabel", true, false) as Label
		_quest_list_box = find_child("RosterQuestListBox", true, false) as VBoxContainer
		_status_lbl = find_child("RosterStatusLabel", true, false) as Label
		_wire_buttons()
		_ui_built = true
		return

	_roster_list_box = VBoxContainer.new()
	_full_name_lbl = Label.new()
	_meta_lbl = Label.new()
	_combat_stats_lbl = Label.new()
	_ex_skill_lbl = Label.new()
	_skin_buttons_box = HFlowContainer.new()
	_bond_status_lbl = Label.new()
	_bond_bar = ProgressBar.new()
	_fav_pref_lbl = Label.new()
	_quest_list_box = VBoxContainer.new()
	_status_lbl = Label.new()
	_back_terminal_btn = Button.new()
	_back_terminal_btn.name = "BackToTerminalButton"
	_back_terminal_btn.text = "← Quay về Terminal"
	_close_btn = Button.new()
	_momo_btn = Button.new()
	for n in [_roster_list_box, _full_name_lbl, _meta_lbl, _combat_stats_lbl, _ex_skill_lbl, _skin_buttons_box, _bond_status_lbl, _bond_bar, _fav_pref_lbl, _quest_list_box, _status_lbl, _back_terminal_btn, _close_btn, _momo_btn]:
		add_child(n)
	_wire_buttons()
	_ui_built = true

func _wire_buttons() -> void:
	if _back_terminal_btn != null and not _back_terminal_btn.pressed.is_connected(_on_back_to_terminal_pressed):
		_back_terminal_btn.pressed.connect(_on_back_to_terminal_pressed)
	if _close_btn != null and not _close_btn.pressed.is_connected(close_roster):
		_close_btn.pressed.connect(close_roster)
	if _momo_btn != null and not _momo_btn.pressed.is_connected(_on_momotalk_pressed):
		_momo_btn.pressed.connect(_on_momotalk_pressed)

func _queue_roster_card_bounds() -> void:
	_enforce_roster_card_bounds()
	if is_inside_tree():
		call_deferred(&"_enforce_roster_card_bounds")

func _enforce_roster_card_bounds() -> void:
	var card := find_child("RosterCard", true, false) as Control
	if card == null:
		return
	card.clip_contents = true
	card.custom_minimum_size = Vector2(980.0, 620.0)
	card.size = Vector2(980.0, 620.0)

func _clear_container(box: Container) -> void:
	if box == null:
		return
	for ch in box.get_children():
		box.remove_child(ch)
		ch.free()

func _get_save_manager() -> Node:
	if save_manager_override != null and is_instance_valid(save_manager_override):
		return save_manager_override
	return get_node_or_null("/root/SaveManager") if is_inside_tree() else null

func _get_mod_loader() -> Node:
	if mod_loader_override != null and is_instance_valid(mod_loader_override):
		return mod_loader_override
	return get_node_or_null("/root/ModLoader") if is_inside_tree() else null

func _get_event_bus() -> Node:
	if event_bus_override != null and is_instance_valid(event_bus_override):
		return event_bus_override
	return get_node_or_null("/root/EventBus") if is_inside_tree() else null
