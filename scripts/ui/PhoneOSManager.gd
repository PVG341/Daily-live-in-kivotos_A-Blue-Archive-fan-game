# scripts/ui/PhoneOSManager.gd
class_name PhoneOSManager
extends Control

const SortieDispatchServiceScript := preload("res://scripts/combat/SortieDispatchService.gd")
const ProgressionManagerScript := preload("res://scripts/core/ProgressionManager.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const StudentScheduleServiceScript := preload("res://scripts/hub/StudentScheduleService.gd")
const BondProgressTrackerScript := preload("res://scripts/intimacy/BondProgressTracker.gd")
const MissionBtnPrefab := preload("res://scenes/ui/components/mission_card_button.tscn")
const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")
const ItemRowPrefab := preload("res://scenes/ui/components/item_action_row.tscn")
const IconGiftTex := preload("res://assets/ui/icons/icon_gift.svg")
const IconCraftTex := preload("res://assets/ui/icons/icon_craft.svg")

const VALID_TABS: Array[String] = ["INVENTORY", "MAP", "CONTACTS", "MISSIONS", "BGM"]

const TAB_PANEL_NAMES: Dictionary = {
	"INVENTORY": "InventoryPanel",
	"MAP": "MapPanel",
	"CONTACTS": "ContactsPanel",
	"MISSIONS": "MissionsPanel",
	"BGM": "BGMPanel",
}

signal phone_toggled(is_open: bool)
signal tab_switched(tab_name: String)
signal skin_changed(student_id: String, skin_id: String)
signal fast_travel_requested(zone_id: String)
signal fast_travel_spawn_requested(zone_id: String, spawn_point_id: String)
signal bgm_track_selected(track_id: String)
signal sortie_launch_requested(mission_id: String, striker_ids: Array[String], special_ids: Array[String], challenge_modifiers: Array[String])
signal momotalk_replied(student_id: String, thread_id: String, reply_id: String)
signal invite_office_requested(student_id: String)
signal student_info_requested(student_id: String)
signal shittim_chest_requested()

var is_open: bool = false
var active_tab: String = "CONTACTS"
var student_skins: Dictionary = {}
var current_bgm_track: String = "Constant Moderato"
var active_office_student_ids: Array[String] = []

var _sortie_service := SortieDispatchServiceScript.new()
var _selected_mission_id: String = "schale_patrol_normal"
var current_hub_zone_id: String = "schale_building"
var _selected_map_zone_id: String = "abydos_academy"
var _pending_curfew_confirm_key: String = ""
var _map_ui_built: bool = false
var _map_zone_signature: String = ""
var _pin_buttons: Dictionary = {}
var _selected_strikers: Array[String] = ["hoshino", "shiroko", "serika", "hanae"]
var _selected_specials: Array[String] = ["hibiki", "serina"]
var _selected_modifiers: Array[String] = []

var _missions_ui_built: bool = false
var _inventory_ui_built: bool = false
var _contacts_ui_built: bool = false
var _static_buttons_wired: bool = false
var _ui_styles: Dictionary = {}
var _catalog := StudentCatalogServiceScript.new()
var _schedule_service := StudentScheduleServiceScript.new()
var _economy_service := EconomyComfortServiceScript.new()
var _zone_quest_service := ZoneQuestServiceScript.new()
var _contacts_banner_lbl: Label = null
var _today_schedule_lbl: Label = null
var _daily_invites_lbl: Label = null
var _momo_contacts_box: VBoxContainer = null
var _chat_header_lbl: Label = null
var _chat_messages_box: VBoxContainer = null
var _reply_options_box: VBoxContainer = null
var _momo_status_lbl: Label = null
var _invite_btn: Button = null
var _view_profile_btn: Button = null
var _selected_chat_student_id: String = "hoshino"
var _highlighted_student_id: String = ""

func _ready() -> void:
	visible = is_open
	_setup_tab_bar()
	_wire_static_tablet_buttons()
	_build_missions_ui()
	_build_inventory_ui()
	_build_contacts_ui()
	_build_map_ui()
	_update_tab_panels()
	refresh_live_panels()
	_queue_phone_frame_bounds()

func toggle() -> bool:
	is_open = not is_open
	visible = is_open
	if is_open:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh_live_panels()
		_queue_phone_frame_bounds()
	else:
		_pending_curfew_confirm_key = ""
	phone_toggled.emit(is_open)
	return is_open

func open_tab(tab_name: String) -> void:
	if VALID_TABS.has(tab_name):
		switch_tab(tab_name)
	if not is_open:
		toggle()
	else:
		refresh_live_panels()
		_queue_phone_frame_bounds()

func switch_tab(tab_name: String) -> bool:
	if not VALID_TABS.has(tab_name):
		return false
	active_tab = tab_name
	_update_tab_panels()
	_sync_tab_bar_selection()
	refresh_live_panels()
	_queue_phone_frame_bounds()
	tab_switched.emit(tab_name)
	return true

func set_mission_status(message: String, is_error: bool = false) -> void:
	var status_lbl := find_child("MissionStatusLabel", true, false) as Label
	if status_lbl == null:
		return
	status_lbl.text = message
	status_lbl.add_theme_color_override(
		"font_color",
		Color(0.85, 0.22, 0.22) if is_error else Color(0.08, 0.52, 0.28)
	)

func get_selected_mission_id() -> String:
	return _selected_mission_id

func get_selected_striker_ids() -> Array[String]:
	return _selected_strikers.duplicate()

func get_selected_special_ids() -> Array[String]:
	return _selected_specials.duplicate()

func get_selected_modifiers() -> Array[String]:
	return _selected_modifiers.duplicate()

func refresh_live_panels(day_cycle_override: Node = null, save_mgr_override: Node = null, mod_loader_override: Node = null) -> void:
	var dcm: Node = day_cycle_override if day_cycle_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var mod_loader: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)

	_refresh_missions_panel(dcm, save_mgr, mod_loader)
	_refresh_inventory_panel(save_mgr)
	_refresh_contacts_panel(save_mgr, mod_loader, dcm)
	_refresh_map_panel(dcm, mod_loader)
	refresh_bgm_panel()
	_queue_phone_frame_bounds()

func _wire_static_tablet_buttons() -> void:
	if _static_buttons_wired:
		return
	_static_buttons_wired = true
	var close_btn := find_child("CloseTabletButton", true, false) as Button
	if close_btn != null and not close_btn.pressed.is_connected(toggle):
		close_btn.pressed.connect(toggle)
	var shittim_btn := find_child("OpenShittimButton", true, false) as Button
	if shittim_btn != null and not shittim_btn.pressed.is_connected(_on_open_shittim_pressed):
		shittim_btn.pressed.connect(_on_open_shittim_pressed)
	var open_roster_btn := find_child("OpenRosterButton", true, false) as Button
	if open_roster_btn != null and not open_roster_btn.pressed.is_connected(_on_open_roster_pressed):
		open_roster_btn.pressed.connect(_on_open_roster_pressed)
	var travel_bldg := find_child("TravelBuildingButton", true, false) as Button
	if travel_bldg != null:
		travel_bldg.pressed.connect(func() -> void: request_fast_travel("schale_building"))
	var travel_abydos := find_child("TravelAbydosButton", true, false) as Button
	if travel_abydos != null:
		travel_abydos.pressed.connect(func() -> void: request_fast_travel("abydos_academy", "bus_stop"))
	var travel_off := find_child("TravelOfficeButton", true, false) as Button
	if travel_off != null:
		travel_off.pressed.connect(func() -> void: request_fast_travel("schale_office"))
	var t_mod := find_child("TrackModButton", true, false) as Button
	if t_mod != null:
		t_mod.pressed.connect(func() -> void: select_bgm_track("Constant Moderato"))
	var t_unw := find_child("TrackUnwelcomeButton", true, false) as Button
	if t_unw != null:
		t_unw.pressed.connect(func() -> void: select_bgm_track("Unwelcome School"))
	var t_lum := find_child("TrackLuminousButton", true, false) as Button
	if t_lum != null:
		t_lum.pressed.connect(func() -> void: select_bgm_track("Luminous Memory"))
	var stop_bgm_btn := find_child("StopBGMButton", true, false) as Button
	if stop_bgm_btn != null:
		stop_bgm_btn.pressed.connect(stop_bgm)
	var rescan_bgm_btn := find_child("RescanBGMButton", true, false) as Button
	if rescan_bgm_btn != null:
		rescan_bgm_btn.pressed.connect(_on_rescan_bgm_pressed)

func _build_missions_ui() -> void:
	if _missions_ui_built:
		return
	var panel := find_child("MissionsPanel", true, false) as Control
	if panel == null:
		return
	_missions_ui_built = true

	var m_row := find_child("MissionButtonsRow", true, false) as Container
	var mod_row := find_child("ModifiersBox", true, false) as Container
	var launch_btn := find_child("LaunchSortieButton", true, false) as Button

	if m_row != null and mod_row != null and launch_btn != null:
		for ch in m_row.get_children():
			m_row.remove_child(ch)
			ch.free()
		for m in _sortie_service.get_mission_catalog():
			var mid: String = str(m.get("id", ""))
			var btn := MissionBtnPrefab.instantiate() as Button
			if btn == null:
				btn = Button.new()
			btn.name = "MissionBtn_%s" % mid
			btn.text = "%s (%d AP)" % [str(m.get("title", mid)), int(m.get("ap_cost", 20))]
			btn.pressed.connect(_on_mission_selected.bind(mid))
			m_row.add_child(btn)

		for ch in mod_row.get_children():
			mod_row.remove_child(ch)
			ch.free()
		var mod_labels: Dictionary = {
			"ENEMY_SPEED_UP": "Địch Nhanh (+15%)",
			"NO_REST_ROOMS": "Không Trạm Nghỉ (+25%)",
			"DOUBLE_BOSS_PHASE": "Boss Cuồng Nộ (+35%)",
		}
		for mod_id in ProgressionManagerScript.CHALLENGE_MODIFIER_WEIGHTS:
			var cb := CheckBox.new()
			cb.name = "ModCheck_%s" % str(mod_id)
			cb.text = str(mod_labels.get(mod_id, str(mod_id)))
			cb.toggled.connect(_on_modifier_toggled.bind(str(mod_id)))
			mod_row.add_child(cb)

		if not launch_btn.pressed.is_connected(_on_launch_sortie_pressed):
			launch_btn.pressed.connect(_on_launch_sortie_pressed)
		return

	# Fallback builder when MissionsPanel comes from an empty container
	var scroll := ScrollContainer.new()
	scroll.name = "MissionsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)

	var root_box := VBoxContainer.new()
	root_box.name = "MissionsRoot"
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", 8)
	scroll.add_child(root_box)

	var header := Label.new()
	header.name = "MissionHeaderLabel"
	header.text = "AP: 100/100 | Credits: 0 | Thưởng: 1.00x"
	root_box.add_child(header)

	var fb_m_row := HBoxContainer.new()
	fb_m_row.name = "MissionButtonsRow"
	root_box.add_child(fb_m_row)
	for m in _sortie_service.get_mission_catalog():
		var mid: String = str(m.get("id", ""))
		var btn := Button.new()
		btn.name = "MissionBtn_%s" % mid
		btn.text = "%s\n(%d AP)" % [str(m.get("title", mid)), int(m.get("ap_cost", 20))]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_mission_selected.bind(mid))
		fb_m_row.add_child(btn)

	var desc := Label.new()
	desc.name = "MissionDescLabel"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_box.add_child(desc)

	var fb_mod_row := HBoxContainer.new()
	fb_mod_row.name = "ModifiersBox"
	root_box.add_child(fb_mod_row)
	for mod_id in ProgressionManagerScript.CHALLENGE_MODIFIER_WEIGHTS:
		var cb := CheckBox.new()
		cb.name = "ModCheck_%s" % str(mod_id)
		cb.text = str(mod_id)
		cb.toggled.connect(_on_modifier_toggled.bind(str(mod_id)))
		fb_mod_row.add_child(cb)

	var st_row := HBoxContainer.new()
	st_row.name = "StrikersRow"
	root_box.add_child(st_row)

	var sp_row := HBoxContainer.new()
	sp_row.name = "SpecialsRow"
	root_box.add_child(sp_row)

	var status_lbl := Label.new()
	status_lbl.name = "MissionStatusLabel"
	root_box.add_child(status_lbl)

	var fb_launch := Button.new()
	fb_launch.name = "LaunchSortieButton"
	fb_launch.text = "XUẤT KÍCH (LAUNCH SORTIE)"
	fb_launch.pressed.connect(_on_launch_sortie_pressed)
	root_box.add_child(fb_launch)

func _build_inventory_ui() -> void:
	if _inventory_ui_built:
		return
	var panel := find_child("InventoryPanel", true, false) as Control
	if panel == null:
		return
	_inventory_ui_built = true

	if find_child("InventorySummaryLabel", true, false) != null and find_child("InventoryItemsLabel", true, false) != null:
		return

	var scroll := ScrollContainer.new()
	scroll.name = "InventoryScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)

	var root_box := VBoxContainer.new()
	root_box.name = "InventoryRoot"
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", 8)
	scroll.add_child(root_box)

	var sum_lbl := Label.new()
	sum_lbl.name = "InventorySummaryLabel"
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_box.add_child(sum_lbl)

	var items_lbl := Label.new()
	items_lbl.name = "InventoryItemsLabel"
	items_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_box.add_child(items_lbl)

func _refresh_missions_panel(dcm: Node, save_mgr: Node, mod_loader: Node) -> void:
	if not _missions_ui_built:
		_build_missions_ui()
	var header := find_child("MissionHeaderLabel", true, false) as Label
	if header != null:
		var ap_cur: int = int(dcm.get(&"current_ap")) if (dcm != null and &"current_ap" in dcm) else 100
		var ap_max: int = int(dcm.get(&"max_ap")) if (dcm != null and &"max_ap" in dcm) else 100
		var credits_val: int = int(save_mgr.get(&"credits")) if (save_mgr != null and &"credits" in save_mgr) else 0
		var mult: float = 1.0
		for mid in _selected_modifiers:
			mult += float(ProgressionManagerScript.CHALLENGE_MODIFIER_WEIGHTS.get(mid, 0.0))
		header.text = "AP: %d/%d  |  Credits: %d  |  Hệ số Thưởng: %.2fx" % [ap_cur, ap_max, credits_val, mult]

	var m_info: Dictionary = _sortie_service.get_mission_by_id(_selected_mission_id)
	var desc := find_child("MissionDescLabel", true, false) as Label
	if desc != null and not m_info.is_empty():
		var item_parts: PackedStringArray = []
		var ritems_var: Variant = m_info.get("reward_items", {})
		if ritems_var is Dictionary:
			for ikey in (ritems_var as Dictionary).keys():
				item_parts.append("%s x%d" % [str(ikey), int((ritems_var as Dictionary)[ikey])])
		var items_note: String = (" + Vật tư [%s]" % ", ".join(item_parts)) if not item_parts.is_empty() else ""
		desc.text = "%s — Phần thưởng gốc: %d Cr%s + Thẻ [%s]" % [
			str(m_info.get("description", "")),
			int(m_info.get("reward_credits", 0)),
			items_note,
			str(m_info.get("reward_card_id", "")),
		]

	for m in _sortie_service.get_mission_catalog():
		var mid: String = str(m.get("id", ""))
		var btn := find_child("MissionBtn_%s" % mid, true, false) as Button
		if btn != null:
			btn.modulate = Color(0.55, 0.92, 1.0) if mid == _selected_mission_id else Color.WHITE

	_sync_roster_checkboxes(find_child("StrikersRow", true, false) as Container, _sortie_service.get_available_strikers(mod_loader), _selected_strikers, true)
	_sync_roster_checkboxes(find_child("SpecialsRow", true, false) as Container, _sortie_service.get_available_specials(mod_loader), _selected_specials, false)
	_refresh_zone_quests_box(dcm, save_mgr, mod_loader)

func abandon_zone_quest(
	quest_id: String,
	day_cycle_override: Node = null,
	save_mgr_override: Node = null,
	mod_loader_override: Node = null
) -> Dictionary:
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var dcm: Node = day_cycle_override if day_cycle_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var res: Dictionary = _zone_quest_service.abandon_quest(quest_id, {
		"save_manager": save_mgr,
		"day_cycle": dcm,
		"mod_loader": ml,
	})
	if bool(res.get("ok", false)):
		set_mission_status("Đã hủy nhiệm vụ (vật phẩm trong kho được giữ nguyên).", false)
	else:
		set_mission_status("Không thể hủy nhiệm vụ.", true)
	refresh_live_panels(dcm, save_mgr, ml)
	return res

func _refresh_zone_quests_box(dcm: Node, save_mgr: Node, mod_loader: Node) -> void:
	var qbox := find_child("ZoneQuestsBox", true, false) as VBoxContainer
	if qbox == null:
		return
	_clear_box(qbox)
	var ctx: Dictionary = {
		"save_manager": save_mgr,
		"day_cycle": dcm,
		"mod_loader": mod_loader,
	}
	var active_qs: Array[Dictionary] = _zone_quest_service.get_active_quests_summary(ctx)
	if active_qs.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.name = "ZoneQuestsEmptyLabel"
		empty_lbl.custom_minimum_size = Vector2(200, 0)
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.text = "Chưa nhận nhiệm vụ Khu vực nào. Hãy trò chuyện với các nhân viên quầy & học sinh ở từng Quận!"
		empty_lbl.modulate = Color(0.28, 0.40, 0.54)
		qbox.add_child(empty_lbl)
		return

	for aq in active_qs:
		var qid: String = str(aq.get("quest_id", ""))
		var title: String = str(aq.get("title", qid))
		var prog: int = int(aq.get("progress", 0))
		var req: int = int(aq.get("target_count", 1))
		var ready: bool = bool(aq.get("ready", false))
		var giver_id: String = str(aq.get("giver_npc_id", ""))
		var giver_name: String = ZoneQuestServiceScript.get_npc_display_name(giver_id, _catalog, mod_loader)
		var rw: Dictionary = aq.get("rewards", {}) as Dictionary
		var cr_r: int = int(rw.get("credits", 0))
		var item_parts: PackedStringArray = []
		if cr_r > 0:
			item_parts.append("%d Cr" % cr_r)
		var ritems_var: Variant = rw.get("items", {})
		if ritems_var is Dictionary:
			for riid in (ritems_var as Dictionary).keys():
				item_parts.append("%s x%d" % [str(riid), int((ritems_var as Dictionary)[riid])])
		var bexp: int = int(rw.get("bond_exp", 0))
		if bexp > 0:
			item_parts.append("+%d Bond" % bexp)

		var card := PanelContainer.new()
		card.name = "ZoneQuestCard_%s" % qid
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hrow := HBoxContainer.new()
		hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.add_theme_constant_override(&"separation", 8)
		card.add_child(hrow)

		var info_lbl := Label.new()
		info_lbl.name = "ZoneQuestInfo_%s" % qid
		info_lbl.custom_minimum_size = Vector2(200, 0)
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var state_tag: String = "✓ Sẵn sàng trả" if ready else "Tiến độ: %d/%d" % [prog, req]
		info_lbl.text = "%s [%s] — %s\nTrả cho: %s  •  Thưởng: %s" % [title, state_tag, str(aq.get("repeatable", "DAILY")), giver_name, ", ".join(item_parts)]
		info_lbl.tooltip_text = info_lbl.text
		if ready:
			info_lbl.modulate = Color(0.08, 0.50, 0.24)
		hrow.add_child(info_lbl)

		var abandon_btn := Button.new()
		abandon_btn.name = "AbandonZoneQuestBtn_%s" % qid
		abandon_btn.custom_minimum_size = Vector2(82, 34)
		abandon_btn.text = "Hủy"
		var cap_qid: String = qid
		abandon_btn.pressed.connect(func() -> void: abandon_zone_quest(cap_qid), CONNECT_DEFERRED)
		hrow.add_child(abandon_btn)

		qbox.add_child(card)

func _sync_roster_checkboxes(container: Container, candidates: Array[Dictionary], selected_list: Array[String], is_striker: bool) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.free()
	for c in candidates:
		var cid: String = str(c.get("id", ""))
		var cb := CheckBox.new()
		cb.name = "RosterCheck_%s" % cid
		var tag: String = str(c.get("weapon_class", c.get("skill", "")))
		var mod_mark: String = "[MOD] " if bool(c.get("is_mod", false)) else ""
		cb.text = "%s%s (%s)" % [mod_mark, str(c.get("name", cid)), tag]
		cb.button_pressed = selected_list.has(cid)
		cb.toggled.connect(_on_roster_toggled.bind(cid, is_striker, cb))
		container.add_child(cb)

func _refresh_inventory_panel(save_mgr: Node) -> void:
	if not _inventory_ui_built:
		_build_inventory_ui()
	var sum_lbl := find_child("InventorySummaryLabel", true, false) as Label
	var items_lbl := find_child("InventoryItemsLabel", true, false) as Label
	if sum_lbl == null or items_lbl == null:
		return
	if save_mgr == null:
		sum_lbl.text = "Credits: 0 | Thẻ đã mở khóa: 0 | Nhiệm vụ xong: 0"
		items_lbl.text = "(Chưa kết nối SaveManager)"
		_refresh_gift_crafting_box(null)
		return
	var cr: int = int(save_mgr.get(&"credits")) if &"credits" in save_mgr else 0
	var cards: Array = save_mgr.get(&"unlocked_roguelike_cards") if &"unlocked_roguelike_cards" in save_mgr else []
	var cquests: Dictionary = save_mgr.get(&"completed_quests") if &"completed_quests" in save_mgr else {}
	var last_sum: Dictionary = save_mgr.get(&"last_combat_summary") if &"last_combat_summary" in save_mgr else {}
	var lines: PackedStringArray = [
		"Credits: %d | Thẻ Roguelike mở khóa: %d | Quest xong: %d" % [cr, cards.size(), cquests.size()],
	]
	if not cards.is_empty():
		lines.append("Thẻ mở khóa: %s" % ", ".join(cards))
	if not last_sum.is_empty():
		lines.append("Trận gần nhất: %s — %s (+%d Credits)" % [
			str(last_sum.get("mission_title", "Dungeon")),
			"THẮNG" if bool(last_sum.get("victory", false)) else "THẤT BẠI",
			int(last_sum.get("credits_earned", 0)),
		])
	sum_lbl.text = "\n".join(lines)

	var inv: Array = save_mgr.get(&"inventory") if &"inventory" in save_mgr else []
	var owned_furn: Dictionary = save_mgr.get(&"owned_furniture") if &"owned_furniture" in save_mgr else {}
	var inv_lines: PackedStringArray = []
	if inv.is_empty():
		inv_lines.append("Kho vật phẩm: (Trống)")
	else:
		inv_lines.append("Kho vật phẩm & Chiến lợi phẩm:")
		for entry in inv:
			if entry is Dictionary:
				var eid: String = str(entry.get("id", "?"))
				var meta: Dictionary = _catalog.get_item_meta(eid)
				var dname: String = str(meta.get("name", eid))
				inv_lines.append("  • %s [%s] x%d" % [dname, eid, int(entry.get("qty", 0))])
	if not owned_furn.is_empty():
		inv_lines.append("Nội thất Văn phòng chờ đặt (Bấm [B] ở tầng 2):")
		for raw_fid in owned_furn:
			var fq: int = int(owned_furn[raw_fid])
			if fq > 0:
				inv_lines.append("  • %s x%d" % [str(raw_fid), fq])
	items_lbl.text = "\n".join(inv_lines)

	var actions_box := find_child("InventoryActionsBox", true, false) as VBoxContainer
	if actions_box != null:
		_clear_box(actions_box)
		var drink_qty: int = int(save_mgr.call(&"get_inventory_item_qty", "ap_drink")) if save_mgr.has_method(&"get_inventory_item_qty") else 0
		if drink_qty > 0:
			var drink_btn := ItemRowPrefab.instantiate() as Button
			if drink_btn == null:
				drink_btn = Button.new()
			drink_btn.name = "UseAPDrinkBtn"
			drink_btn.theme_type_variation = &"SchaleAccentButton"
			drink_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			drink_btn.text = "⚡ Uống Nước Tăng Lực (+30 AP) — Còn x%d" % drink_qty
			drink_btn.pressed.connect(func() -> void: _on_use_ap_drink_pressed(), CONNECT_DEFERRED)
			actions_box.add_child(drink_btn)

	_refresh_gift_crafting_box(save_mgr)

func _on_use_ap_drink_pressed() -> void:
	var save_mgr := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr == null or not save_mgr.has_method(&"use_ap_drink"):
		return
	var res_var: Variant = save_mgr.call(&"use_ap_drink")
	var res: Dictionary = res_var if res_var is Dictionary else {}
	var status_lbl := find_child("GiftCraftingStatusLabel", true, false) as Label
	if bool(res.get("ok", false)):
		var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
		if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
			audio_mgr.call(&"play_sfx", "ap_drink")
		if status_lbl != null:
			status_lbl.text = "⚡ Đã uống Nước Tăng Lực (+%d AP -> %d AP)!" % [int(res.get("restored", 30)), int(res.get("current_ap", 100))]
			status_lbl.modulate = Color(0.08, 0.55, 0.25)
	elif status_lbl != null:
		status_lbl.text = "AP hiện đã đầy hoặc không còn Nước Tăng Lực!"
		status_lbl.modulate = Color(0.85, 0.22, 0.22)
	refresh_live_panels()

func _refresh_gift_crafting_box(save_mgr: Node) -> void:
	var craft_box := find_child("GiftCraftingBox", true, false) as VBoxContainer
	if craft_box == null:
		return
	for ch in craft_box.get_children():
		craft_box.remove_child(ch)
		ch.free()

	var status_lbl := find_child("GiftCraftingStatusLabel", true, false) as Label
	if save_mgr == null:
		if status_lbl != null:
			status_lbl.text = "(Chưa kết nối SaveManager)"
		return

	var mat_qty: int = int(save_mgr.call(&"get_inventory_item_qty", "crafting_material")) if save_mgr.has_method(&"get_inventory_item_qty") else 0
	var cr_val: int = int(save_mgr.get(&"credits")) if &"credits" in save_mgr else 0
	if status_lbl != null and status_lbl.text.begins_with("Dùng"):
		status_lbl.text = "Hiện có: %d Credits  |  %d crafting_material" % [cr_val, mat_qty]

	for recipe in _catalog.get_gift_craft_recipes():
		var gid: String = str(recipe.get("id", ""))
		var gname: String = str(recipe.get("name", gid))
		var m_cost: int = int(recipe.get("material_cost", 1))
		var c_cost: int = int(recipe.get("credit_cost", 150))
		var btn := ItemRowPrefab.instantiate() as Button
		if btn == null:
			btn = Button.new()
		btn.name = "CraftGiftBtn_%s" % gid
		btn.icon = IconGiftTex if m_cost == 0 else IconCraftTex
		btn.expand_icon = true
		var cost_text: String = "%d Cr" % c_cost if m_cost == 0 else "%d Cr + %d Mat" % [c_cost, m_cost]
		btn.text = "Chế tạo: %s (%s)" % [gname, cost_text]
		btn.disabled = (cr_val < c_cost or mat_qty < m_cost)
		var cap_id: String = gid
		var cap_m: int = m_cost
		var cap_c: int = c_cost
		var cap_name: String = gname
		btn.pressed.connect(func() -> void: _on_craft_gift_pressed(cap_id, cap_m, cap_c, cap_name), CONNECT_DEFERRED)
		craft_box.add_child(btn)

func _on_craft_gift_pressed(item_id: String, mat_cost: int, credit_cost: int, display_name: String) -> void:
	var save_mgr := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr == null or not save_mgr.has_method(&"craft_gift_item"):
		return
	var res_var: Variant = save_mgr.call(&"craft_gift_item", item_id, mat_cost, credit_cost)
	var res: Dictionary = res_var if res_var is Dictionary else {}
	var status_lbl := find_child("GiftCraftingStatusLabel", true, false) as Label
	if status_lbl != null:
		if bool(res.get("ok", false)):
			status_lbl.text = "✓ Đã chế tạo +1 %s! Còn %d Credits." % [display_name, int(res.get("credits", 0))]
			status_lbl.modulate = Color(0.08, 0.52, 0.25)
		else:
			status_lbl.text = str(res.get("error", "Không thể chế tạo"))
			status_lbl.modulate = Color(0.85, 0.22, 0.22)
	refresh_live_panels()

func select_mission(mission_id: String) -> void:
	_on_mission_selected(mission_id)

func _on_mission_selected(mission_id: String) -> void:
	_selected_mission_id = mission_id
	refresh_live_panels()

func _on_modifier_toggled(pressed: bool, mod_id: String) -> void:
	if pressed:
		if not _selected_modifiers.has(mod_id):
			_selected_modifiers.append(mod_id)
	else:
		_selected_modifiers.erase(mod_id)
	refresh_live_panels()

func _on_roster_toggled(pressed: bool, unit_id: String, is_striker: bool, cb: CheckBox) -> void:
	var target_list: Array[String] = _selected_strikers if is_striker else _selected_specials
	var max_count: int = 4 if is_striker else 2
	if pressed:
		if not target_list.has(unit_id):
			if target_list.size() >= max_count:
				cb.set_pressed_no_signal(false)
				set_mission_status("Tối đa %d thành viên ở vị trí này!" % max_count, true)
				return
			target_list.append(unit_id)
	else:
		if target_list.size() <= 1:
			cb.set_pressed_no_signal(true)
			set_mission_status("Phải có ít nhất 1 thành viên trong đội hình!", true)
			return
		target_list.erase(unit_id)

func _on_launch_sortie_pressed() -> void:
	sortie_launch_requested.emit(
		_selected_mission_id,
		_selected_strikers.duplicate(),
		_selected_specials.duplicate(),
		_selected_modifiers.duplicate()
	)

func set_student_skin(student_id: String, skin_id: String) -> void:
	if student_id.is_empty():
		return
	var clean_skin: String = skin_id if not skin_id.is_empty() else "default"
	student_skins[student_id] = clean_skin
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and save_mgr.has_method(&"set_student_skin"):
		save_mgr.call(&"set_student_skin", student_id, clean_skin)
	skin_changed.emit(student_id, clean_skin)
	if _contacts_ui_built:
		var ml: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
		_refresh_contacts_panel(save_mgr, ml)

func get_student_skin(student_id: String) -> String:
	if student_skins.has(student_id):
		return str(student_skins[student_id])
	if is_inside_tree():
		var save_mgr: Node = get_node_or_null("/root/SaveManager")
		if save_mgr != null and save_mgr.has_method(&"get_student_skin"):
			return str(save_mgr.call(&"get_student_skin", student_id))
	return "default"

func set_active_office_students(office_ids: Array) -> void:
	active_office_student_ids.clear()
	for raw_oid in office_ids:
		active_office_student_ids.append(str(raw_oid))
	if _contacts_ui_built:
		var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
		var ml: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
		_refresh_contacts_panel(save_mgr, ml)

func select_momotalk_student(student_id: String) -> void:
	if student_id.is_empty():
		return
	_selected_chat_student_id = student_id
	_highlighted_student_id = student_id
	if _momo_status_lbl != null:
		_momo_status_lbl.text = ""
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var ml: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	_refresh_contacts_panel(save_mgr, ml)

func send_momotalk_reply(
	student_id: String,
	thread_id: String,
	reply_id: String,
	save_mgr_override: Node = null,
	mod_loader_override: Node = null
) -> Dictionary:
	if student_id.is_empty() or thread_id.is_empty() or reply_id.is_empty():
		return {"success": false, "reason": "INVALID_ARGS"}
	var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var threads: Array[Dictionary] = _catalog.get_momotalk_threads(student_id, ml)
	var chosen_reply: Dictionary = {}
	for t in threads:
		if str(t.get("id", "")) == thread_id:
			var reps_var: Variant = t.get("replies", [])
			if reps_var is Array:
				for r in (reps_var as Array):
					if r is Dictionary and str((r as Dictionary).get("id", "")) == reply_id:
						chosen_reply = (r as Dictionary).duplicate(true)
						break
			break
	if chosen_reply.is_empty():
		return {"success": false, "reason": "REPLY_NOT_FOUND"}

	var is_first: bool = true
	if save_mgr != null and save_mgr.has_method(&"record_momotalk_reply"):
		is_first = bool(save_mgr.call(&"record_momotalk_reply", student_id, thread_id, reply_id))

	var exp_gain: int = 0
	var base_exp: int = int(chosen_reply.get("bond_exp", 15))
	var gated: bool = false
	if is_first and base_exp > 0 and save_mgr != null:
		var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
		var b_res: Dictionary = _economy_service.award_bond_exp(student_id, base_exp, "HUB_MOMOTALK", {
			"save_manager": save_mgr,
			"event_bus": bus,
			"is_office_zone": true,
		})
		gated = bool(b_res.get("locked_by_gate", false))
		exp_gain = 0 if gated else int(b_res.get("awarded_exp", base_exp))

	if _momo_status_lbl != null:
		if not is_first:
			_momo_status_lbl.text = "✓ Đã lưu câu trả lời."
			_momo_status_lbl.modulate = Color(0.24, 0.36, 0.50)
		elif gated:
			_momo_status_lbl.text = "✓ Đã trả lời (Bond đang tạm khóa Gate — Hãy mở Bond Quest!)."
			_momo_status_lbl.modulate = Color(0.86, 0.42, 0.12)
		else:
			_momo_status_lbl.text = "♥ Đã gửi tin nhắn MomoTalk! (+%d Bond EXP)" % exp_gain
			_momo_status_lbl.modulate = Color(0.08, 0.55, 0.25)

	momotalk_replied.emit(student_id, thread_id, reply_id)
	_refresh_contacts_panel(save_mgr, ml)
	return {
		"success": true,
		"is_first": is_first,
		"exp_gain": exp_gain,
		"gated": gated,
		"student_reply": str(chosen_reply.get("student_reply", "")),
	}

func _resolve_contacts_day_and_tod(dcm_override: Node = null) -> Dictionary:
	var dcm: Node = dcm_override if dcm_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var cur_day: int = 1
	var cur_tod: String = "MORNING"
	if dcm != null and typeof(dcm) == TYPE_OBJECT and is_instance_valid(dcm):
		if &"current_day" in dcm:
			cur_day = maxi(1, int(dcm.get(&"current_day")))
		if dcm.has_method(&"get_time_of_day"):
			cur_tod = StudentScheduleServiceScript.normalize_session(str(dcm.call(&"get_time_of_day")))
	return {"day": cur_day, "tod": cur_tod}

func _format_names_csv(sids: Array, mod_loader: Node) -> String:
	if sids.is_empty():
		return "Trống"
	var names: Array[String] = []
	for raw_id in sids:
		var sid: String = str(raw_id).strip_edges().to_lower()
		if sid.is_empty():
			continue
		var prof: Dictionary = _catalog.get_student_profile(sid, mod_loader)
		names.append(str(prof.get("student_name", sid.capitalize())))
	return ", ".join(names) if not names.is_empty() else "Trống"

func _update_invite_and_schedule_ui(cur_day: int, cur_tod: String, save_mgr: Node, mod_loader: Node) -> void:
	var ctx: Dictionary = {
		"save_manager": save_mgr,
		"mod_loader": mod_loader,
		"catalog": _catalog,
		"current_day": cur_day,
	}
	if _today_schedule_lbl != null:
		var day_sched: Dictionary = _schedule_service.get_day_office_schedule(cur_day, ctx)
		var m_txt: String = _format_names_csv(day_sched.get("MORNING", []), mod_loader)
		var a_txt: String = _format_names_csv(day_sched.get("AFTERNOON", []), mod_loader)
		var e_txt: String = _format_names_csv(day_sched.get("EVENING", []), mod_loader)
		_today_schedule_lbl.text = "Lịch trực hôm nay — Sáng: %s • Chiều: %s • Tối: %s" % [m_txt, a_txt, e_txt]
		_today_schedule_lbl.tooltip_text = _today_schedule_lbl.text
	if _daily_invites_lbl != null:
		var rem_inv: int = StudentScheduleServiceScript.DAILY_INVITE_LIMIT
		if save_mgr != null and typeof(save_mgr) == TYPE_OBJECT and is_instance_valid(save_mgr) and save_mgr.has_method(&"get_remaining_daily_invites"):
			rem_inv = int(save_mgr.call(&"get_remaining_daily_invites", cur_day, StudentScheduleServiceScript.DAILY_INVITE_LIMIT))
		_daily_invites_lbl.text = "Lượt mời hôm nay: %d/%d" % [rem_inv, StudentScheduleServiceScript.DAILY_INVITE_LIMIT]
		_daily_invites_lbl.modulate = Color(0.08, 0.48, 0.85) if rem_inv > 0 else Color(0.82, 0.36, 0.16)
	if _invite_btn != null and not _selected_chat_student_id.is_empty():
		if save_mgr != null and typeof(save_mgr) == TYPE_OBJECT and is_instance_valid(save_mgr):
			var chk: Dictionary = _schedule_service.can_invite_student(_selected_chat_student_id, cur_day, cur_tod, ctx)
			var reason: String = str(chk.get("reason", "OK"))
			match reason:
				"ALREADY_AT_OFFICE":
					_invite_btn.disabled = true
					_invite_btn.text = "Đang ở Văn phòng"
				"EN_ROUTE":
					var secs: int = maxi(1, int(ceil(float(chk.get("remaining_seconds", 1.0)))))
					_invite_btn.disabled = true
					_invite_btn.text = "Đang tới (~%ds)" % secs
				"DAILY_LIMIT_REACHED":
					_invite_btn.disabled = true
					_invite_btn.text = "Hết lượt mời hôm nay"
				_:
					_invite_btn.disabled = false
					_invite_btn.text = "Mời ghé Văn phòng"
		else:
			var sel_here: bool = active_office_student_ids.has(_selected_chat_student_id)
			_invite_btn.disabled = sel_here
			_invite_btn.text = "Đang ở Văn phòng" if sel_here else "Mời ghé Văn phòng"
		_invite_btn.tooltip_text = _invite_btn.text

func refresh_invite_status_ui(
	dcm_override: Node = null,
	save_mgr_override: Node = null,
	mod_loader_override: Node = null
) -> void:
	if not _contacts_ui_built:
		return
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var mod_loader: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var dt: Dictionary = _resolve_contacts_day_and_tod(dcm_override)
	_update_invite_and_schedule_ui(int(dt["day"]), str(dt["tod"]), save_mgr, mod_loader)

func request_invite_student(
	student_id: String,
	dcm_override: Node = null,
	save_mgr_override: Node = null,
	mod_loader_override: Node = null
) -> void:
	if student_id.is_empty():
		return
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var mod_loader: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var dt: Dictionary = _resolve_contacts_day_and_tod(dcm_override)
	var cur_day: int = int(dt["day"])
	var cur_tod: String = str(dt["tod"])
	var prof: Dictionary = _catalog.get_student_profile(student_id, mod_loader)
	var sname: String = str(prof.get("student_name", student_id))

	if save_mgr != null and typeof(save_mgr) == TYPE_OBJECT and is_instance_valid(save_mgr):
		var ctx: Dictionary = {
			"save_manager": save_mgr,
			"mod_loader": mod_loader,
			"catalog": _catalog,
			"current_day": cur_day,
		}
		var chk: Dictionary = _schedule_service.can_invite_student(student_id, cur_day, cur_tod, ctx)
		if not bool(chk.get("ok", false)):
			var reason: String = str(chk.get("reason", ""))
			if _momo_status_lbl != null:
				match reason:
					"ALREADY_AT_OFFICE":
						_momo_status_lbl.text = "%s hiện đang ở Văn phòng Schale." % sname
						_momo_status_lbl.modulate = Color(0.08, 0.48, 0.85)
					"EN_ROUTE":
						var secs: int = maxi(1, int(ceil(float(chk.get("remaining_seconds", 1.0)))))
						_momo_status_lbl.text = "%s đang di chuyển tới Văn phòng (~%ds)..." % [sname, secs]
						_momo_status_lbl.modulate = Color(0.08, 0.48, 0.85)
					"DAILY_LIMIT_REACHED":
						_momo_status_lbl.text = "⚠ Đã hết lượt mời hôm nay (tối đa %d/%d)." % [StudentScheduleServiceScript.DAILY_INVITE_LIMIT, StudentScheduleServiceScript.DAILY_INVITE_LIMIT]
						_momo_status_lbl.modulate = Color(0.86, 0.36, 0.14)
					_:
						_momo_status_lbl.text = "Không thể mời %s lúc này." % sname
						_momo_status_lbl.modulate = Color(0.82, 0.25, 0.22)
			_update_invite_and_schedule_ui(cur_day, cur_tod, save_mgr, mod_loader)
			return

	if _momo_status_lbl != null:
		_momo_status_lbl.text = "📩 Đã gửi lời mời %s ghé Văn phòng Schale (~10 giây)!" % sname
		_momo_status_lbl.modulate = Color(0.08, 0.48, 0.85)
	invite_office_requested.emit(student_id)

func _on_open_roster_pressed() -> void:
	student_info_requested.emit("")
	if is_open:
		toggle()

func _on_open_shittim_pressed() -> void:
	if is_open:
		toggle()
	shittim_chest_requested.emit()

func _on_view_profile_pressed() -> void:
	var target_sid: String = _selected_chat_student_id
	student_info_requested.emit(target_sid)
	if is_open:
		toggle()

func _on_invite_office_pressed() -> void:
	request_invite_student(_selected_chat_student_id)

func open_contacts_for_student(student_id: String, save_mgr_override: Node = null, mod_loader_override: Node = null) -> void:
	if not student_id.is_empty():
		_selected_chat_student_id = student_id
		_highlighted_student_id = student_id
	open_tab("CONTACTS")
	if save_mgr_override != null or mod_loader_override != null:
		var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
		var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
		_refresh_contacts_panel(save_mgr, ml)

func select_bgm_track(track_id: String) -> void:
	current_bgm_track = track_id
	var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	var display_name: String = track_id
	if audio_mgr != null:
		if audio_mgr.has_method(&"play_bgm"):
			audio_mgr.call(&"play_bgm", track_id)
		if audio_mgr.has_method(&"get_track_display_title"):
			display_name = str(audio_mgr.call(&"get_track_display_title", track_id))
	var cur_lbl := find_child("CurrentTrackLabel", true, false) as Label
	if cur_lbl != null:
		cur_lbl.text = "Đang phát: %s" % display_name
	bgm_track_selected.emit(track_id)

func stop_bgm() -> void:
	var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio_mgr != null and audio_mgr.has_method(&"stop_bgm"):
		audio_mgr.call(&"stop_bgm")
	var cur_lbl := find_child("CurrentTrackLabel", true, false) as Label
	if cur_lbl != null:
		cur_lbl.text = "Đang tạm dừng (%s)" % current_bgm_track

func _on_rescan_bgm_pressed() -> void:
	var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio_mgr != null and audio_mgr.has_method(&"scan_mod_bgm_tracks"):
		audio_mgr.call(&"scan_mod_bgm_tracks")
	refresh_bgm_panel(audio_mgr)

func refresh_bgm_panel(audio_override: Node = null) -> void:
	var audio_mgr: Node = audio_override if audio_override != null else (get_node_or_null("/root/AudioManager") if is_inside_tree() else null)
	var mod_box := find_child("ModBGMBox", true, false) as VBoxContainer
	if mod_box == null:
		return
	_clear_box(mod_box)
	var mod_tracks: Array = []
	if audio_mgr != null and &"discovered_mod_tracks" in audio_mgr:
		var raw_t: Variant = audio_mgr.get(&"discovered_mod_tracks")
		if raw_t is Array:
			mod_tracks = raw_t as Array
	if mod_tracks.is_empty():
		var hint := Label.new()
		hint.text = "(Chưa có file nhạc trong mods/audio/bgm/ — Hãy chép .ogg / .mp3 / .wav vào đó rồi bấm Quét!)"
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.modulate = Color(0.32, 0.42, 0.55)
		mod_box.add_child(hint)
		return
	for raw_entry in mod_tracks:
		if not (raw_entry is Dictionary):
			continue
		var entry := raw_entry as Dictionary
		var tid: String = str(entry.get("id", ""))
		var title: String = str(entry.get("title", tid))
		var btn := ItemRowPrefab.instantiate() as Button
		if btn == null:
			btn = Button.new()
		btn.name = "ModBGMBtn_%s" % title
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.text = "♪ [Mod] %s" % title
		if tid == current_bgm_track:
			btn.theme_type_variation = &"SchaleAccentButton"
		var cap_tid: String = tid
		btn.pressed.connect(func() -> void: select_bgm_track(cap_tid), CONNECT_DEFERRED)
		mod_box.add_child(btn)

func _resolve_map_mod_loader(mod_loader_override: Node = null) -> Node:
	if mod_loader_override != null and typeof(mod_loader_override) == TYPE_OBJECT and is_instance_valid(mod_loader_override):
		return mod_loader_override
	if is_inside_tree():
		return get_node_or_null("/root/ModLoader")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null

func _compute_map_zone_signature(zones: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for z in zones:
		var pp: Vector2 = z.get("pin_position", Vector2(0.5, 0.5)) as Vector2
		parts.append("%s:%s:%.3f,%.3f" % [str(z.get("zone_id", "")), str(z.get("title", "")), pp.x, pp.y])
	return "|".join(parts)

func set_current_hub_zone(zone_id: String, mod_loader_override: Node = null) -> void:
	var clean_id: String = zone_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return
	current_hub_zone_id = clean_id
	_pending_curfew_confirm_key = ""
	if _selected_map_zone_id.is_empty() or _selected_map_zone_id == current_hub_zone_id:
		_selected_map_zone_id = "abydos_academy" if current_hub_zone_id != "abydos_academy" else "schale_building"
	_refresh_map_panel(null, mod_loader_override)

func select_map_zone(zone_id: String, dcm_override: Node = null, mod_loader_override: Node = null) -> void:
	var ml: Node = _resolve_map_mod_loader(mod_loader_override)
	var clean_id: String = zone_id.strip_edges().to_lower()
	if WorldMapCatalogScript.get_zone_def(clean_id, ml).is_empty():
		return
	_selected_map_zone_id = clean_id
	_pending_curfew_confirm_key = ""
	_refresh_map_panel(dcm_override, ml)

func _build_map_ui(mod_loader_override: Node = null) -> void:
	if _map_ui_built:
		return
	var map_panel := find_child("MapPanel", true, false) as Control
	if map_panel == null:
		return
	_map_ui_built = true

	var canvas := find_child("MapCanvas", true, false) as Control
	if canvas == null:
		return

	_clear_box(canvas)
	_pin_buttons.clear()

	# Stylized transit map backdrop + dashed district connector lines
	var bg := ColorRect.new()
	bg.name = "MapBackdrop"
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = Color(0.90, 0.96, 1.0, 1.0)
	canvas.add_child(bg)

	var grid_lbl := Label.new()
	grid_lbl.name = "MapWatermark"
	grid_lbl.text = "KIVOTOS INTER-ACADEMY RAIL & BUS NETWORK"
	grid_lbl.position = Vector2(10.0, 6.0)
	grid_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid_lbl.add_theme_font_size_override(&"font_size", 11)
	grid_lbl.modulate = Color(0.24, 0.48, 0.72, 0.55)
	canvas.add_child(grid_lbl)

	# Route rail line visual connecting Schale Center <-> Abydos District
	var rail := Line2D.new()
	rail.name = "TransitRailLines"
	rail.width = 3.0
	rail.default_color = Color(0.14, 0.62, 0.92, 0.50)
	rail.points = PackedVector2Array([
		Vector2(150.0, 125.0),
		Vector2(215.0, 145.0),
		Vector2(355.0, 210.0),
	])
	canvas.add_child(rail)

	var ml: Node = _resolve_map_mod_loader(mod_loader_override)
	var map_zones: Array[Dictionary] = WorldMapCatalogScript.get_world_map_zones(ml)
	_map_zone_signature = _compute_map_zone_signature(map_zones)
	for zdef in map_zones:
		var zid: String = str(zdef.get("zone_id", ""))
		var ztitle: String = str(zdef.get("title", zid))
		var pin_pos: Vector2 = zdef.get("pin_position", Vector2(0.5, 0.5)) as Vector2
		var btn := Button.new()
		btn.name = "MapPin_%s" % zid
		btn.anchor_left = pin_pos.x
		btn.anchor_right = pin_pos.x
		btn.anchor_top = pin_pos.y
		btn.anchor_bottom = pin_pos.y
		btn.offset_left = -74.0
		btn.offset_right = 74.0
		btn.offset_top = -17.0
		btn.offset_bottom = 17.0
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.text = ztitle
		var cap_zid: String = zid
		btn.pressed.connect(func() -> void: select_map_zone(cap_zid), CONNECT_DEFERRED)
		canvas.add_child(btn)
		_pin_buttons[zid] = btn

func _refresh_map_panel(dcm_override: Node = null, mod_loader_override: Node = null) -> void:
	var ml: Node = _resolve_map_mod_loader(mod_loader_override)
	var map_zones: Array[Dictionary] = WorldMapCatalogScript.get_world_map_zones(ml)
	var cur_sig: String = _compute_map_zone_signature(map_zones)
	if not _map_ui_built or cur_sig != _map_zone_signature:
		_map_ui_built = false
		_build_map_ui(ml)

	var dcm: Node = dcm_override if dcm_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var cur_hour: float = float(dcm.get(&"current_hour")) if (dcm != null and &"current_hour" in dcm) else 7.0

	var sel_def: Dictionary = WorldMapCatalogScript.get_zone_def(_selected_map_zone_id, ml)
	if sel_def.is_empty():
		_selected_map_zone_id = "abydos_academy" if current_hub_zone_id != "abydos_academy" else "schale_building"
		sel_def = WorldMapCatalogScript.get_zone_def(_selected_map_zone_id, ml)

	for zid in _pin_buttons.keys():
		var pbtn := _pin_buttons[zid] as Button
		if pbtn == null or not is_instance_valid(pbtn):
			continue
		var zd: Dictionary = WorldMapCatalogScript.get_zone_def(zid, ml)
		var is_unlocked: bool = bool(zd.get("unlocked", false))
		var is_here: bool = (zid == current_hub_zone_id)
		var is_sel: bool = (zid == _selected_map_zone_id)
		var short_name: String = str(zd.get("title", zid))
		if short_name.length() > 18:
			short_name = "%s..." % short_name.substr(0, 15)
		if is_here:
			pbtn.text = "★ %s" % short_name
		elif not is_unlocked:
			pbtn.text = "🔒 %s" % short_name
		else:
			pbtn.text = "📍 %s" % short_name
		if is_sel:
			pbtn.theme_type_variation = &"SchaleAccentButton"
		else:
			pbtn.theme_type_variation = &""
		pbtn.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_unlocked else Color(0.68, 0.72, 0.78, 0.90)

	var is_unlocked: bool = bool(sel_def.get("unlocked", false))
	var travel_hrs: float = WorldMapCatalogScript.get_travel_hours(current_hub_zone_id, _selected_map_zone_id, ml)
	var curfew_hit: bool = is_unlocked and WorldMapCatalogScript.would_trigger_curfew(cur_hour, travel_hrs)

	var name_lbl := find_child("MapZoneNameLabel", true, false) as Label
	if name_lbl != null:
		var suffix: String = "  (Vị trí hiện tại)" if _selected_map_zone_id == current_hub_zone_id else ""
		name_lbl.text = "%s%s" % [str(sel_def.get("title", _selected_map_zone_id)), suffix]

	var dist_lbl := find_child("MapDistrictBadgeLabel", true, false) as Label
	if dist_lbl != null:
		var state_txt: String = "Đã mở khóa" if is_unlocked else ("Thiếu scene (.tscn)" if bool(sel_def.get("scene_missing", false)) else "Khóa (Dự kiến Phase 5B)")
		dist_lbl.text = "%s • %s" % [str(sel_def.get("district_name", "")), state_txt]
		dist_lbl.modulate = Color(0.08, 0.45, 0.72) if is_unlocked else Color(0.55, 0.40, 0.25)

	var desc_lbl := find_child("MapZoneDescLabel", true, false) as Label
	if desc_lbl != null:
		desc_lbl.text = str(sel_def.get("subtitle", ""))

	var cost_lbl := find_child("MapTravelCostLabel", true, false) as Label
	if cost_lbl != null:
		if not is_unlocked:
			cost_lbl.text = "Tuyến xe chưa hoạt động ở phiên bản hiện tại."
			cost_lbl.modulate = Color(0.55, 0.35, 0.25)
		elif travel_hrs <= 0.0:
			cost_lbl.text = "Thời gian: 0.0 giờ (Cùng đặc khu) • Chi phí: 0 AP"
			cost_lbl.modulate = Color(0.08, 0.55, 0.28)
		else:
			cost_lbl.text = "Thời gian: +%.1f giờ (Liên quận) • Chi phí: 0 AP" % travel_hrs
			cost_lbl.modulate = Color(0.10, 0.42, 0.76)

	var warn_lbl := find_child("MapWarningLabel", true, false) as Label
	if warn_lbl != null:
		if curfew_hit:
			warn_lbl.visible = true
			if _pending_curfew_confirm_key.begins_with(_selected_map_zone_id + ":"):
				warn_lbl.text = "⚠ CẢNH BÁO GIỚI NGHIÊM 03:00 AM! Bấm lại điểm dừng để xác nhận di chuyển (sẽ ép ngủ qua hôm sau, 70% AP)!"
				warn_lbl.modulate = Color(0.88, 0.18, 0.16)
			else:
				warn_lbl.text = "⚠ Sắp tới 03:00 AM — Đi xe buýt (+%.1fh) sẽ kích hoạt giới nghiêm ngủ gục!" % travel_hrs
				warn_lbl.modulate = Color(0.82, 0.45, 0.05)
		else:
			warn_lbl.visible = false
			warn_lbl.text = ""

	var spawn_box := find_child("MapSpawnButtonsBox", true, false) as VBoxContainer
	if spawn_box == null:
		return
	_clear_box(spawn_box)

	if not is_unlocked:
		var locked_lbl := Label.new()
		locked_lbl.text = "Khu vực này hiện đang phong tỏa theo cốt truyện Phase 5B."
		locked_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		spawn_box.add_child(locked_lbl)
		return

	var spawns: Array[Dictionary] = WorldMapCatalogScript.get_spawn_points_for_zone(_selected_map_zone_id, ml)
	for sp in spawns:
		var sid: String = str(sp.get("id", "default"))
		var slabel: String = str(sp.get("label", sid))
		var sbtn := ItemRowPrefab.instantiate() as Button
		if sbtn == null:
			sbtn = Button.new()
		sbtn.name = "SpawnBtn_%s" % sid
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.custom_minimum_size = Vector2(0, 36)
		sbtn.clip_text = true
		sbtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var tag_cost: String = "0.0h" if travel_hrs <= 0.0 else "+%.1fh" % travel_hrs
		sbtn.text = "🚌 %s (%s)" % [slabel, tag_cost]
		var cap_zid: String = _selected_map_zone_id
		var cap_sid: String = sid
		sbtn.pressed.connect(func() -> void: request_fast_travel(cap_zid, cap_sid), CONNECT_DEFERRED)
		spawn_box.add_child(sbtn)

func request_fast_travel(zone_id: String, spawn_point_id: String = "", dcm_override: Node = null, mod_loader_override: Node = null) -> bool:
	var ml: Node = _resolve_map_mod_loader(mod_loader_override)
	var clean_zid: String = zone_id.strip_edges().to_lower()
	var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(clean_zid, ml)
	if zdef.is_empty() or not bool(zdef.get("unlocked", false)):
		return false
	var resolved_spawn: String = spawn_point_id.strip_edges()
	if resolved_spawn.is_empty():
		resolved_spawn = WorldMapCatalogScript.get_default_spawn_for_zone(clean_zid, ml)

	var dcm: Node = dcm_override if dcm_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var cur_hour: float = float(dcm.get(&"current_hour")) if (dcm != null and &"current_hour" in dcm) else 7.0
	var travel_hrs: float = WorldMapCatalogScript.get_travel_hours(current_hub_zone_id, clean_zid, ml)

	if travel_hrs > 0.0 and WorldMapCatalogScript.would_trigger_curfew(cur_hour, travel_hrs):
		var confirm_key: String = "%s:%s" % [clean_zid, resolved_spawn]
		if _pending_curfew_confirm_key != confirm_key:
			_pending_curfew_confirm_key = confirm_key
			_selected_map_zone_id = clean_zid
			_refresh_map_panel(dcm, ml)
			return false

	_pending_curfew_confirm_key = ""
	fast_travel_requested.emit(clean_zid)
	fast_travel_spawn_requested.emit(clean_zid, resolved_spawn)
	return true

func _build_contacts_ui() -> void:
	if _contacts_ui_built:
		return
	var contacts_panel := find_child("ContactsPanel", true, false) as PanelContainer
	if contacts_panel == null:
		return
	_contacts_ui_built = true

	var existing_momo_list := contacts_panel.find_child("MomoContactsListBox", true, false) as VBoxContainer
	var existing_chat_msgs := contacts_panel.find_child("ChatMessagesBox", true, false) as VBoxContainer
	var existing_replies := contacts_panel.find_child("ReplyOptionsBox", true, false) as VBoxContainer
	if existing_momo_list != null and existing_chat_msgs != null and existing_replies != null:
		_contacts_banner_lbl = contacts_panel.find_child("ContactsDiningBuffBanner", true, false) as Label
		_today_schedule_lbl = contacts_panel.find_child("TodayScheduleLabel", true, false) as Label
		_daily_invites_lbl = contacts_panel.find_child("DailyInvitesLabel", true, false) as Label
		_momo_contacts_box = existing_momo_list
		_chat_header_lbl = contacts_panel.find_child("ChatStudentTitleLabel", true, false) as Label
		_chat_messages_box = existing_chat_msgs
		_reply_options_box = existing_replies
		_momo_status_lbl = contacts_panel.find_child("MomoStatusLabel", true, false) as Label
		_invite_btn = contacts_panel.find_child("InviteOfficeButton", true, false) as Button
		_view_profile_btn = contacts_panel.find_child("ViewProfileButton", true, false) as Button
		if _invite_btn != null and not _invite_btn.pressed.is_connected(_on_invite_office_pressed):
			_invite_btn.pressed.connect(_on_invite_office_pressed)
		if _view_profile_btn != null and not _view_profile_btn.pressed.is_connected(_on_view_profile_pressed):
			_view_profile_btn.pressed.connect(_on_view_profile_pressed)
		return

	var root_vbox := VBoxContainer.new()
	root_vbox.name = "ContactsRoot"
	root_vbox.add_theme_constant_override("separation", 8)
	contacts_panel.add_child(root_vbox)

	_contacts_banner_lbl = Label.new()
	_contacts_banner_lbl.name = "ContactsDiningBuffBanner"
	root_vbox.add_child(_contacts_banner_lbl)

	var sched_bar := HBoxContainer.new()
	sched_bar.name = "ScheduleSummaryBar"
	root_vbox.add_child(sched_bar)
	_today_schedule_lbl = Label.new()
	_today_schedule_lbl.name = "TodayScheduleLabel"
	_daily_invites_lbl = Label.new()
	_daily_invites_lbl.name = "DailyInvitesLabel"
	sched_bar.add_child(_today_schedule_lbl)
	sched_bar.add_child(_daily_invites_lbl)

	var cols := HBoxContainer.new()
	root_vbox.add_child(cols)
	_momo_contacts_box = VBoxContainer.new()
	_momo_contacts_box.name = "MomoContactsListBox"
	cols.add_child(_momo_contacts_box)

	var right_col := VBoxContainer.new()
	cols.add_child(right_col)
	_chat_header_lbl = Label.new()
	_chat_header_lbl.name = "ChatStudentTitleLabel"
	_invite_btn = Button.new()
	_invite_btn.name = "InviteOfficeButton"
	_invite_btn.pressed.connect(_on_invite_office_pressed)
	_view_profile_btn = Button.new()
	_view_profile_btn.name = "ViewProfileButton"
	_view_profile_btn.pressed.connect(_on_view_profile_pressed)
	_chat_messages_box = VBoxContainer.new()
	_chat_messages_box.name = "ChatMessagesBox"
	_momo_status_lbl = Label.new()
	_momo_status_lbl.name = "MomoStatusLabel"
	_reply_options_box = VBoxContainer.new()
	_reply_options_box.name = "ReplyOptionsBox"
	for n in [_chat_header_lbl, _invite_btn, _view_profile_btn, _chat_messages_box, _momo_status_lbl, _reply_options_box]:
		right_col.add_child(n)

func _refresh_contacts_panel(save_mgr: Node, mod_loader: Node, dcm_override: Node = null) -> void:
	if not _contacts_ui_built:
		_build_contacts_ui()
	if not _contacts_ui_built:
		return

	var dt: Dictionary = _resolve_contacts_day_and_tod(dcm_override)
	var cur_day: int = int(dt["day"])
	var cur_tod: String = str(dt["tod"])

	if save_mgr != null and &"student_skins" in save_mgr:
		var saved_skins_var: Variant = save_mgr.get(&"student_skins")
		if saved_skins_var is Dictionary:
			for k in (saved_skins_var as Dictionary).keys():
				student_skins[str(k)] = str((saved_skins_var as Dictionary)[k])

	if _contacts_banner_lbl != null:
		if save_mgr != null and save_mgr.has_method(&"get_dining_buff"):
			var buff_var: Variant = save_mgr.call(&"get_dining_buff", "")
			if buff_var is Dictionary and bool((buff_var as Dictionary).get("active", false)):
				_contacts_banner_lbl.text = "Dining Buff (1 trận): %s" % str((buff_var as Dictionary).get("label", ""))
				_contacts_banner_lbl.modulate = Color(0.08, 0.55, 0.25)
			else:
				_contacts_banner_lbl.text = "Dining Buff: Chưa kích hoạt"
				_contacts_banner_lbl.modulate = Color(0.24, 0.36, 0.50)
		else:
			_contacts_banner_lbl.text = "MomoTalk — Kênh liên lạc Học sinh"
		_contacts_banner_lbl.tooltip_text = _contacts_banner_lbl.text

	var office_ids_live: Array[String] = active_office_student_ids.duplicate()
	var en_route_ids_live: Array[String] = []
	if save_mgr != null and typeof(save_mgr) == TYPE_OBJECT and is_instance_valid(save_mgr):
		var sched_ctx: Dictionary = {
			"save_manager": save_mgr,
			"mod_loader": mod_loader,
			"catalog": _catalog,
			"current_day": cur_day,
		}
		var o_res: Dictionary = _schedule_service.get_zone_students(StudentScheduleServiceScript.OFFICE_LOCATION_ID, cur_day, cur_tod, sched_ctx)
		var pres_var: Variant = o_res.get("all_present", [])
		if pres_var is Array:
			office_ids_live.clear()
			for rs in (pres_var as Array):
				office_ids_live.append(str(rs))
		var en_var: Variant = o_res.get("en_route", [])
		if en_var is Array:
			for er in (en_var as Array):
				if er is Dictionary:
					en_route_ids_live.append(str((er as Dictionary).get("student_id", "")))

	var tracker := BondProgressTrackerScript.new()
	var ids: Array[String] = _catalog.get_all_student_ids(mod_loader)
	if _selected_chat_student_id.is_empty() or not ids.has(_selected_chat_student_id):
		if not ids.is_empty():
			_selected_chat_student_id = ids[0]

	_clear_box(_momo_contacts_box)
	if _momo_contacts_box != null:
		for sid in ids:
			var prof: Dictionary = _catalog.get_student_profile(sid, mod_loader)
			var lvl: int = _hydrate_student_level(tracker, save_mgr, sid)
			var threads: Array[Dictionary] = _catalog.get_momotalk_threads(sid, mod_loader)
			var has_unread: bool = false
			for t in threads:
				if int(t.get("unlock_bond_level", 1)) <= lvl:
					var tid: String = str(t.get("id", ""))
					var ans: String = str(save_mgr.call(&"get_momotalk_reply", sid, tid)) if (save_mgr != null and save_mgr.has_method(&"get_momotalk_reply")) else ""
					if ans.is_empty():
						has_unread = true
						break
			var btn := ItemRowPrefab.instantiate() as Button
			if btn == null:
				btn = Button.new()
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.name = "MomoContactBtn_%s" % sid
			if sid == _selected_chat_student_id:
				btn.theme_type_variation = &"SchaleAccentButton"
			var unread_tag: String = "● " if has_unread else ""
			var here_tag: String = " [VP]" if office_ids_live.has(sid) else (" [Đang tới]" if en_route_ids_live.has(sid) else "")
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.clip_text = true
			btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			btn.text = "%s%s (Lv.%d)%s" % [unread_tag, str(prof.get("student_name", sid)), lvl, here_tag]
			btn.tooltip_text = btn.text
			var cap_sid: String = sid
			btn.pressed.connect(func() -> void: select_momotalk_student(cap_sid), CONNECT_DEFERRED)
			_momo_contacts_box.add_child(btn)

	_update_invite_and_schedule_ui(cur_day, cur_tod, save_mgr, mod_loader)

	if _selected_chat_student_id.is_empty():
		_queue_phone_frame_bounds()
		return

	var sel_prof: Dictionary = _catalog.get_student_profile(_selected_chat_student_id, mod_loader)
	var sel_lvl: int = _hydrate_student_level(tracker, save_mgr, _selected_chat_student_id)
	if _chat_header_lbl != null:
		_chat_header_lbl.text = "%s (%s)  •  Bond Lv.%d" % [
			str(sel_prof.get("full_name", _selected_chat_student_id)),
			str(sel_prof.get("club", "Schale")),
			sel_lvl,
		]
		_chat_header_lbl.tooltip_text = _chat_header_lbl.text

	_clear_box(_chat_messages_box)
	_clear_box(_reply_options_box)
	var pending_thread: Dictionary = {}
	var sel_threads: Array[Dictionary] = _catalog.get_momotalk_threads(_selected_chat_student_id, mod_loader)
	var s_short: String = str(sel_prof.get("student_name", _selected_chat_student_id))

	if _chat_messages_box != null:
		for t in sel_threads:
			var req_lvl: int = int(t.get("unlock_bond_level", 1))
			if req_lvl > sel_lvl:
				continue
			var tid: String = str(t.get("id", ""))
			_add_chat_bubble(_chat_messages_box, s_short, str(t.get("student_message", "")), false)
			var saved_rep_id: String = str(save_mgr.call(&"get_momotalk_reply", _selected_chat_student_id, tid)) if (save_mgr != null and save_mgr.has_method(&"get_momotalk_reply")) else ""
			if not saved_rep_id.is_empty():
				var reps_var: Variant = t.get("replies", [])
				if reps_var is Array:
					for r in (reps_var as Array):
						if r is Dictionary and str((r as Dictionary).get("id", "")) == saved_rep_id:
							_add_chat_bubble(_chat_messages_box, "Sensei", str((r as Dictionary).get("text", "")), true)
							var s_follow: String = str((r as Dictionary).get("student_reply", ""))
							if not s_follow.is_empty():
								_add_chat_bubble(_chat_messages_box, s_short, s_follow, false)
							break
			elif pending_thread.is_empty():
				pending_thread = t

	if _reply_options_box != null:
		if not pending_thread.is_empty():
			var ptid: String = str(pending_thread.get("id", ""))
			var p_reps_var: Variant = pending_thread.get("replies", [])
			if p_reps_var is Array:
				for r in (p_reps_var as Array):
					if r is Dictionary:
						var rep := r as Dictionary
						var rid: String = str(rep.get("id", ""))
						var rbtn := ItemRowPrefab.instantiate() as Button
						if rbtn == null:
							rbtn = Button.new()
							rbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
						rbtn.name = "MomoReplyBtn_%s" % rid
						rbtn.theme_type_variation = &"SchaleAccentButton"
						rbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
						rbtn.clip_text = true
						rbtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
						rbtn.text = "Trả lời: %s (+%d EXP)" % [str(rep.get("text", "")), int(rep.get("bond_exp", 15))]
						rbtn.tooltip_text = rbtn.text
						var cap_s: String = _selected_chat_student_id
						var cap_t: String = ptid
						var cap_r: String = rid
						rbtn.pressed.connect(func() -> void: send_momotalk_reply(cap_s, cap_t, cap_r), CONNECT_DEFERRED)
						_reply_options_box.add_child(rbtn)
		else:
			var done_lbl := Label.new()
			done_lbl.text = "✓ Đã trả lời toàn bộ tin nhắn đã mở khóa — Nâng Bond để mở câu chuyện mới!"
			done_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			done_lbl.modulate = Color(0.28, 0.40, 0.54)
			_reply_options_box.add_child(done_lbl)
	_queue_phone_frame_bounds()

func _hydrate_student_level(tracker: Object, save_mgr: Node, sid: String) -> int:
	if save_mgr != null and save_mgr.has_method(&"hydrate_bond_tracker"):
		save_mgr.call(&"hydrate_bond_tracker", tracker, sid)
		return int(tracker.call(&"get_bond_level", sid))
	tracker.call(&"seed_student_bond", sid, 1, 0)
	return 1

func _add_chat_bubble(parent_box: VBoxContainer, speaker: String, message_text: String, is_sensei: bool) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.84, 0.94, 1.0, 0.98) if is_sensei else Color(0.98, 0.99, 1.0, 0.98)
	sb.border_color = Color(0.09, 0.58, 0.96, 0.85) if is_sensei else Color(0.70, 0.80, 0.90, 0.90)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.custom_minimum_size = Vector2(40, 0)
	lbl.text = "%s: %s" % [speaker, message_text]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(lbl)
	parent_box.add_child(panel)

func _clear_box(box: Control) -> void:
	if box == null:
		return
	for ch in box.get_children():
		box.remove_child(ch)
		ch.free()

func _setup_tab_bar() -> void:
	var tab_bar := find_child("TabBar", true, false) as TabBar
	if tab_bar == null:
		return
	if tab_bar.tab_count == 0:
		for tab_name in VALID_TABS:
			tab_bar.add_tab(tab_name)
	if not tab_bar.tab_changed.is_connected(_on_tab_bar_changed):
		tab_bar.tab_changed.connect(_on_tab_bar_changed)
	_sync_tab_bar_selection()

func _sync_tab_bar_selection() -> void:
	var tab_bar := find_child("TabBar", true, false) as TabBar
	if tab_bar == null:
		return
	var idx := VALID_TABS.find(active_tab)
	if idx >= 0 and idx < tab_bar.tab_count and tab_bar.current_tab != idx:
		tab_bar.current_tab = idx

func _on_tab_bar_changed(tab_index: int) -> void:
	if tab_index >= 0 and tab_index < VALID_TABS.size():
		var target_tab: String = VALID_TABS[tab_index]
		if target_tab != active_tab:
			switch_tab(target_tab)

func _update_tab_panels() -> void:
	for tab_key in TAB_PANEL_NAMES:
		var panel_name: String = TAB_PANEL_NAMES[tab_key]
		var panel := find_child(panel_name, true, false) as Control
		if panel != null:
			panel.visible = (tab_key == active_tab)
	_enforce_phone_frame_bounds()

func _queue_phone_frame_bounds() -> void:
	_enforce_phone_frame_bounds()
	if is_inside_tree():
		call_deferred(&"_enforce_phone_frame_bounds")

func _enforce_phone_frame_bounds() -> void:
	var phone_frame := find_child("PhoneFrame", true, false) as Control
	if phone_frame == null:
		return
	phone_frame.clip_contents = true
	phone_frame.custom_minimum_size = Vector2(960.0, 580.0)
	phone_frame.offset_left = -480.0
	phone_frame.offset_top = -290.0
	phone_frame.offset_right = 480.0
	phone_frame.offset_bottom = 290.0
	phone_frame.size = Vector2(960.0, 580.0)
