# scripts/ui/StudentInteractionOverlay.gd
class_name StudentInteractionOverlay
extends Control

signal overlay_opened(student_id: String)
signal overlay_closed(student_id: String)
signal bond_updated(student_id: String, new_level: int, new_exp: int)
signal skin_changed(student_id: String, skin_id: String)
signal momotalk_requested(student_id: String)
signal dining_buff_granted(student_id: String, buff_data: Dictionary)
signal student_info_requested(student_id: String)
signal closeup_mode_changed(active: bool)
signal farewell_started(student_id: String)
signal zone_quest_updated(quest_id: String)

enum InteractionState {
	CLOSED,
	MENU_ROOT,
	MENU_TALK,
	MODE_INTERACT,
	CLOSING_FAREWELL,
}

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")
const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const BondProgressTrackerScript := preload("res://scripts/intimacy/BondProgressTracker.gd")
const IntimacyManagerScript := preload("res://scripts/intimacy/IntimacyManager.gd")
const ItemRowPrefab := preload("res://scenes/ui/components/item_action_row.tscn")
const IconGiftTex := preload("res://assets/ui/icons/icon_gift.svg")
const IconFoodTex := preload("res://assets/ui/icons/icon_food.svg")

const DEFAULT_WALK_AWAY_DISTANCE: float = 3.2

var current_state: int = InteractionState.CLOSED
var is_open: bool = false
var is_closeup_active: bool = false
var current_student_id: String = ""
var current_student_data: StudentData = null
var current_npc: Node = null
var current_sensei: Node = null
var walk_away_distance: float = DEFAULT_WALK_AWAY_DISTANCE
var is_office_zone_override: Variant = null

var save_manager_override: Node = null
var day_cycle_override: Node = null
var mod_loader_override: Node = null
var event_bus_override: Node = null

var _catalog := StudentCatalogServiceScript.new()
var _economy := EconomyComfortServiceScript.new()
var _zone_quest_service := ZoneQuestServiceScript.new()
var _bond_tracker := BondProgressTrackerScript.new()
var _talk_awarded_this_session: bool = false
var _talk_index: int = 0
var _ui_built: bool = false
var _gesture_dragging: bool = false
var _gesture_zone: String = "HEADPAT"
var _stroke_progress_accum: float = 0.0
var _headpat_completed_flag: bool = false
var _head_tilt_target_z: float = 0.0
var _head_tilt_target_x: float = 0.0
var _bubble_timer: float = 0.0
var _farewell_timer: float = 0.0
var _bond_drawer_open: bool = false
var _gift_drawer_open: bool = false
var _food_drawer_open: bool = false
var _had_closeup_interaction: bool = false

# UI nodes (bound from .tscn or fallback)
var _gesture_pad: Control = null
var _far_return_btn: Button = null
var _progress_hud: Control = null
var _stroke_progress_bar: ProgressBar = null
var _blendshape_lbl: Label = null
var _reaction_bubble_lbl: Label = null

var _dropdown_panel: PanelContainer = null
var _dropdown_header_lbl: Label = null
var _root_menu_box: VBoxContainer = null
var _menu_talk_btn: Button = null
var _menu_interact_btn: Button = null
var _menu_info_btn: Button = null
var _menu_leave_btn: Button = null

var _talk_menu_box: VBoxContainer = null
var _talk_daily_btn: Button = null
var _talk_greeting_btn: Button = null
var _talk_quest_toggle_btn: Button = null
var _bond_quest_drawer: ScrollContainer = null
var _quest_list_box: VBoxContainer = null
var _talk_back_btn: Button = null

var _interact_menu_box: VBoxContainer = null
var _interact_gift_toggle_btn: Button = null
var _gift_drawer: ScrollContainer = null
var _gift_list_box: VBoxContainer = null
var _interact_food_toggle_btn: Button = null
var _food_drawer: Control = null
var _food_scroll: ScrollContainer = null
var _dining_buff_lbl: Label = null
var _food_list_box: VBoxContainer = null
var _interact_back_btn: Button = null

var _dialogue_box: PanelContainer = null
var _header_title_lbl: Label = null
var _header_club_lbl: Label = null
var _bond_badge_lbl: Label = null
var _bond_progress_bar: ProgressBar = null
var _bond_exp_lbl: Label = null
var _dialogue_lbl: Label = null
var _fav_hint_lbl: Label = null
var _gate_status_lbl: Label = null

# Pure-logic 3D intimacy tracker (NO SubViewport; gestures act directly in the 3D Hub world)
var _intimacy_instance: Node = null

func _ready() -> void:
	name = "StudentInteractionOverlay"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	visible = false

func _process(delta: float) -> void:
	if _bubble_timer > 0.0:
		_bubble_timer = maxf(0.0, _bubble_timer - delta)
		if _bubble_timer <= 0.0 and _reaction_bubble_lbl != null:
			_reaction_bubble_lbl.visible = false

	if not is_open:
		return

	if current_state == InteractionState.CLOSING_FAREWELL:
		_farewell_timer -= delta
		if _farewell_timer <= 0.0:
			close_overlay()
		return

	if current_state in [InteractionState.MENU_ROOT, InteractionState.MENU_TALK]:
		if _check_walked_away():
			close_overlay()
			return

	_update_dropdown_screen_position()

func _exit_tree() -> void:
	_free_intimacy_instance()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_intimacy_instance()

func open_for_student(student_id: String, npc_ref: Node = null, sensei_ref: Node = null) -> bool:
	if student_id.is_empty():
		return false
	_build_ui()
	_free_intimacy_instance()

	current_student_id = student_id
	current_npc = npc_ref
	current_sensei = sensei_ref
	var ml: Node = _get_mod_loader()
	current_student_data = _catalog.to_student_data(student_id, ml)
	if current_student_data == null:
		return false

	_talk_awarded_this_session = false
	_talk_index = 0
	_bond_drawer_open = false
	_gift_drawer_open = false
	_food_drawer_open = false
	_gesture_dragging = false
	_farewell_timer = 0.0
	is_closeup_active = false
	current_state = InteractionState.MENU_ROOT
	is_open = true
	visible = true

	_bond_tracker.event_bus = _get_event_bus()
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and save_mgr.has_method(&"hydrate_bond_tracker"):
		save_mgr.call(&"hydrate_bond_tracker", _bond_tracker, student_id)
	else:
		_bond_tracker.seed_student_bond(student_id, 1, 0)

	var dcm: Node = _get_day_cycle()
	var tod: String = "MORNING"
	if dcm != null and dcm.has_method(&"get_time_of_day"):
		tod = str(dcm.call(&"get_time_of_day"))
	var bond_lvl: int = _bond_tracker.get_bond_level(student_id)
	if _dialogue_lbl != null:
		_dialogue_lbl.text = _catalog.get_contextual_greeting(student_id, tod, bond_lvl, ml)

	_sync_state_visibility()
	_refresh_all_panels()
	_update_dropdown_screen_position()
	overlay_opened.emit(student_id)
	return true

func close_overlay() -> void:
	if not is_open and current_state == InteractionState.CLOSED:
		_free_intimacy_instance()
		return
	var closed_id: String = current_student_id
	var was_closeup: bool = is_closeup_active
	_consume_closeup_time_if_needed()
	_free_intimacy_instance()
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"set_interaction_head_tilt"):
		current_npc.call(&"set_interaction_head_tilt", 0.0, 0.0)
	is_closeup_active = false
	is_open = false
	_gesture_dragging = false
	current_state = InteractionState.CLOSED
	visible = false
	current_npc = null
	current_sensei = null
	_sync_state_visibility()
	if was_closeup:
		closeup_mode_changed.emit(false)
	overlay_closed.emit(closed_id)

func open_talk_submenu() -> void:
	if not is_open or current_state == InteractionState.CLOSED:
		return
	if is_closeup_active:
		exit_intimacy_closeup()
	_bond_drawer_open = false
	current_state = InteractionState.MENU_TALK
	_sync_state_visibility()
	_refresh_all_panels()

func return_to_root_menu() -> void:
	if not is_open or current_state == InteractionState.CLOSED:
		return
	if is_closeup_active:
		exit_intimacy_closeup()
		return
	_bond_drawer_open = false
	_gift_drawer_open = false
	_food_drawer_open = false
	current_state = InteractionState.MENU_ROOT
	_sync_state_visibility()
	_refresh_all_panels()

func request_leave_with_farewell() -> void:
	if not is_open or current_student_id.is_empty():
		return
	_consume_closeup_time_if_needed()
	if is_closeup_active:
		_free_intimacy_instance()
		is_closeup_active = false
		closeup_mode_changed.emit(false)
	current_state = InteractionState.CLOSING_FAREWELL
	_farewell_timer = 0.85
	_gesture_dragging = false
	if _dialogue_lbl != null:
		_dialogue_lbl.text = _catalog.get_farewell_line(current_student_id, _get_mod_loader())
	_sync_state_visibility()
	farewell_started.emit(current_student_id)

func open_interact_mode() -> bool:
	return enter_intimacy_closeup()

func perform_talk() -> String:
	if not is_open or current_student_id.is_empty():
		return ""
	var ml: Node = _get_mod_loader()
	var lvl_before: int = _bond_tracker.get_bond_level(current_student_id)
	var line: String = _catalog.get_talk_line(current_student_id, lvl_before, _talk_index, ml)
	_talk_index += 1
	if not _talk_awarded_this_session:
		_talk_awarded_this_session = true
		var res: Dictionary = _apply_bond_exp(current_student_id, 10, "HUB_TALK")
		_commit_bond_change(current_student_id, res)
		if bool(res.get("locked_by_gate", false)):
			line += "\n[+0 EXP — Cần mở khóa Bond Quest Lv.%d]" % int(res.get("gate_level", lvl_before))
		else:
			line += "\n(+%d Bond EXP)" % int(res.get("awarded_exp", 10))
	var q_updated: Array[String] = _zone_quest_service.record_event("TALK_TO_NPC", current_student_id, 1, {
		"save_manager": _get_save_manager(),
		"mod_loader": ml,
	})
	if not q_updated.is_empty():
		zone_quest_updated.emit(q_updated[0])
	if _dialogue_lbl != null:
		_dialogue_lbl.text = line
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_reaction"):
		current_npc.call(&"play_reaction")
	_refresh_all_panels()
	return line

func perform_time_greeting() -> String:
	if not is_open or current_student_id.is_empty():
		return ""
	var dcm: Node = _get_day_cycle()
	var tod: String = "MORNING"
	if dcm != null and dcm.has_method(&"get_time_of_day"):
		tod = str(dcm.call(&"get_time_of_day"))
	var line: String = _catalog.get_time_of_day_dialogue(current_student_id, tod, _get_mod_loader())
	if _dialogue_lbl != null:
		_dialogue_lbl.text = line
	_refresh_all_panels()
	return line

func give_gift(item_id: String) -> Dictionary:
	if not is_open or current_student_id.is_empty() or item_id.is_empty():
		return {"success": false, "reason": "OVERLAY_CLOSED"}
	var save_mgr: Node = _get_save_manager()
	if save_mgr == null or not save_mgr.has_method(&"consume_inventory_item"):
		return {"success": false, "reason": "NO_SAVE_MANAGER"}
	if not bool(save_mgr.call(&"consume_inventory_item", item_id, 1)):
		return {"success": false, "reason": "INSUFFICIENT_ITEM"}

	var ml: Node = _get_mod_loader()
	if is_closeup_active:
		_had_closeup_interaction = true
	var prof: Dictionary = _catalog.get_student_profile(current_student_id, ml)
	var meta: Dictionary = _catalog.get_item_meta(item_id)
	var base_bonus: int = maxi(10, int(meta.get("bond_bonus", 20)))
	var fav_gift: String = str(prof.get("favorite_gift", ""))
	var is_fav: bool = (item_id == fav_gift)
	var exp_gain: int = int(round(float(base_bonus) * (1.5 if is_fav else 1.0)))
	var res: Dictionary = _apply_bond_exp(current_student_id, exp_gain, "HUB_GIFT")
	_commit_bond_change(current_student_id, res)
	var awarded_exp: int = int(res.get("awarded_exp", exp_gain)) if not bool(res.get("locked_by_gate", false)) else 0

	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_reaction"):
		current_npc.call(&"play_reaction")

	var react_text: String = _catalog.get_gift_reaction_line(current_student_id, item_id, is_fav, ml)
	if is_fav:
		react_text = "★ [Quà Yêu Thích] " + react_text
		_show_reaction_bubble("♥ Đúng món thích! +%d EXP" % awarded_exp)
	else:
		_show_reaction_bubble("🎁 +%d EXP" % awarded_exp)

	if bool(res.get("locked_by_gate", false)):
		react_text += "\n[Bond Lv.%d tạm khóa — Hãy hoàn thành Bond Quest!]" % int(res.get("gate_level", 5))
	else:
		react_text += "\n(+%d Bond EXP%s)" % [awarded_exp, " | Ưa thích x1.5!" if is_fav else ""]
	if _dialogue_lbl != null:
		_dialogue_lbl.text = react_text
	_refresh_all_panels()
	return {"success": true, "favorite": is_fav, "exp_gain": awarded_exp, "bond_result": res}

func feed_student_quick(item_id: String) -> Dictionary:
	if not is_open or current_student_id.is_empty() or item_id.is_empty():
		return {"success": false, "reason": "OVERLAY_CLOSED"}
	var save_mgr: Node = _get_save_manager()
	if save_mgr == null or not save_mgr.has_method(&"consume_inventory_item"):
		return {"success": false, "reason": "NO_SAVE_MANAGER"}
	var item_data: ItemData = _catalog.get_item_data(item_id)
	if item_data == null or item_data.type != ItemData.ItemType.FOOD:
		return {"success": false, "reason": "NOT_FOOD_ITEM"}
	if not bool(save_mgr.call(&"consume_inventory_item", item_id, 1)):
		return {"success": false, "reason": "INSUFFICIENT_FOOD"}

	var ml: Node = _get_mod_loader()
	if is_closeup_active:
		_had_closeup_interaction = true
	var prof: Dictionary = _catalog.get_student_profile(current_student_id, ml)
	var is_fav: bool = (item_id == str(prof.get("favorite_food", "")))
	var exp_gain: int = int(round(float(item_data.bond_bonus) * (1.5 if is_fav else 1.0)))
	var res: Dictionary = _apply_bond_exp(current_student_id, exp_gain, "HUB_FOOD_OFFICE")
	_commit_bond_change(current_student_id, res)
	var awarded_exp: int = int(res.get("awarded_exp", exp_gain)) if not bool(res.get("locked_by_gate", false)) else 0

	var buff: Dictionary = _build_dining_buff_payload(item_id, prof, is_fav)
	if save_mgr.has_method(&"set_dining_buff"):
		save_mgr.call(&"set_dining_buff", "global", buff)
	dining_buff_granted.emit(current_student_id, buff)

	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_reaction"):
		current_npc.call(&"play_reaction")

	var react_dict: Variant = prof.get("feed_reactions", {})
	var react_line: String = "Món ăn ngon lắm!"
	if react_dict is Dictionary:
		react_line = str((react_dict as Dictionary).get("favorite" if is_fav else "normal", react_line))
	_show_reaction_bubble("♪ Ngon quá!" if not is_fav else "★ Ngon tuyệt!")
	if _dialogue_lbl != null:
		_dialogue_lbl.text = "%s\n(+%d Bond EXP | Dining Buff 1 trận: %s)" % [react_line, awarded_exp, str(buff.get("label", ""))]
	_refresh_all_panels()
	return {"success": true, "favorite": is_fav, "exp_awarded": awarded_exp, "buff": buff, "bond_result": res}

func select_skin(skin_id: String) -> bool:
	if current_student_id.is_empty() or skin_id.is_empty():
		return false
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and save_mgr.has_method(&"set_student_skin"):
		save_mgr.call(&"set_student_skin", current_student_id, skin_id)
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"apply_skin"):
		current_npc.call(&"apply_skin", skin_id, _get_mod_loader())
	skin_changed.emit(current_student_id, skin_id)
	_refresh_all_panels()
	return true

func unlock_bond_quest(gate_level: int) -> Dictionary:
	if current_student_id.is_empty():
		return {"success": false, "reason": "NO_STUDENT"}
	var cur_lvl: int = _bond_tracker.get_bond_level(current_student_id)
	if cur_lvl < gate_level:
		return {"success": false, "reason": "LEVEL_TOO_LOW"}
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and save_mgr.has_method(&"is_bond_gate_completed") and bool(save_mgr.call(&"is_bond_gate_completed", current_student_id, gate_level)):
		return {"success": false, "reason": "ALREADY_COMPLETED"}

	_bond_tracker.complete_bond_quest_gate(current_student_id, gate_level)
	var quest_def: Dictionary = _catalog.get_bond_quest_definition(current_student_id, gate_level, _get_mod_loader())
	var card_id: String = str(quest_def.get("reward_card_id", ""))
	var credits_reward: int = 250 * maxi(1, int(round(float(gate_level) / 5.0)))

	if save_mgr != null:
		if save_mgr.has_method(&"mark_bond_gate_completed"):
			save_mgr.call(&"mark_bond_gate_completed", current_student_id, gate_level)
		if save_mgr.has_method(&"sync_from_bond_tracker"):
			save_mgr.call(&"sync_from_bond_tracker", _bond_tracker, current_student_id)
		if save_mgr.has_method(&"add_credits"):
			save_mgr.call(&"add_credits", credits_reward)
		if not card_id.is_empty() and &"unlocked_roguelike_cards" in save_mgr:
			var cards_var: Variant = save_mgr.get(&"unlocked_roguelike_cards")
			if cards_var is Array and not (cards_var as Array).has(card_id):
				(cards_var as Array).append(card_id)

	var card_label: String = str(quest_def.get("reward_card_name", card_id))
	var new_lvl: int = _bond_tracker.get_bond_level(current_student_id)
	var new_exp: int = _bond_tracker.get_bond_exp(current_student_id)
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"refresh_bond_display"):
		current_npc.call(&"refresh_bond_display", new_lvl)
	bond_updated.emit(current_student_id, new_lvl, new_exp)

	var story_msg: String = "★ Hoàn thành Bond Quest Lv.%d: %s\n%s\nNhận +%d Credits & Mở khóa Thẻ Roguelike: %s" % [
		gate_level,
		str(quest_def.get("title", "")),
		str(quest_def.get("description", "")),
		credits_reward,
		card_label,
	]
	if _dialogue_lbl != null:
		_dialogue_lbl.text = story_msg
	_refresh_all_panels()
	return {"success": true, "gate_level": gate_level, "reward_card_id": card_id, "credits": credits_reward, "new_level": new_lvl, "new_exp": new_exp}

func enter_intimacy_closeup() -> bool:
	if not is_open or current_student_data == null:
		return false
	_free_intimacy_instance()
	_intimacy_instance = IntimacyManagerScript.new()
	_intimacy_instance.name = "DirectWorldIntimacyLogic"
	_intimacy_instance.set(&"external_bond_award", true)
	add_child(_intimacy_instance)

	is_closeup_active = true
	_had_closeup_interaction = false
	_gesture_dragging = false
	_gift_drawer_open = false
	_food_drawer_open = false
	_stroke_progress_accum = 0.0
	_headpat_completed_flag = false
	_head_tilt_target_z = 0.0
	_head_tilt_target_x = 0.0
	current_state = InteractionState.MODE_INTERACT
	if _reaction_bubble_lbl != null:
		_reaction_bubble_lbl.visible = false

	_intimacy_instance.call("start_session", current_student_data)
	if &"gesture_receiver" in _intimacy_instance:
		var gr: Object = _intimacy_instance.get(&"gesture_receiver") as Object
		if gr != null and gr.has_signal(&"headpat_completed") and not gr.is_connected(&"headpat_completed", _on_intimacy_headpat_completed):
			gr.connect(&"headpat_completed", _on_intimacy_headpat_completed)

	var save_mgr: Node = _get_save_manager()
	var tracker_obj: Object = _intimacy_instance.get(&"bond_tracker") as Object
	if tracker_obj != null:
		tracker_obj.set("event_bus", _get_event_bus())
		if save_mgr != null and save_mgr.has_method(&"hydrate_bond_tracker"):
			save_mgr.call(&"hydrate_bond_tracker", tracker_obj, current_student_id)
		else:
			tracker_obj.call("seed_student_bond", current_student_id, _bond_tracker.get_bond_level(current_student_id), _bond_tracker.get_bond_exp(current_student_id))

	if _dialogue_lbl != null:
		_dialogue_lbl.text = "Cận cảnh 3D cùng %s — Kéo chuột lên đỉnh đầu để Xoa đầu, vùng má để Véo má, hoặc chọn Tặng quà / Mời ăn." % current_student_data.student_name
	_sync_state_visibility()
	_refresh_closeup_ui()
	_refresh_all_panels()
	closeup_mode_changed.emit(true)
	return true

func exit_intimacy_closeup() -> void:
	var was_active: bool = is_closeup_active
	_consume_closeup_time_if_needed()
	_sync_from_intimacy_tracker()
	_free_intimacy_instance()
	is_closeup_active = false
	_gesture_dragging = false
	_gift_drawer_open = false
	_food_drawer_open = false
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"set_interaction_head_tilt"):
		current_npc.call(&"set_interaction_head_tilt", 0.0, 0.0)
	if is_open:
		current_state = InteractionState.MENU_ROOT
	else:
		current_state = InteractionState.CLOSED
	_sync_state_visibility()
	if was_active:
		closeup_mode_changed.emit(false)
	if is_open:
		_refresh_all_panels()

func perform_closeup_headpat_stroke(delta: Vector2) -> Dictionary:
	if not is_closeup_active or _intimacy_instance == null or not is_instance_valid(_intimacy_instance):
		return {"completed": false, "satisfaction": 0.0, "reason": "NOT_IN_CLOSEUP"}
	_headpat_completed_flag = false
	var satisfaction: float = float(_intimacy_instance.call("apply_headpat_input", delta))
	_stroke_progress_accum = clampf(satisfaction, 0.0, 1.0)
	_head_tilt_target_z = clampf(-delta.x * 0.0025, -0.10, 0.10)
	_head_tilt_target_x = 0.05
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"set_interaction_head_tilt"):
		current_npc.call(&"set_interaction_head_tilt", _head_tilt_target_z, _head_tilt_target_x)

	if _headpat_completed_flag:
		_headpat_completed_flag = false
		_had_closeup_interaction = true
		_play_sfx("headpat")
		var pat_res: Dictionary = _apply_bond_exp(current_student_id, IntimacyManagerScript.HEADPAT_COMPLETION_EXP, "HUB_HEADPAT")
		_commit_bond_change(current_student_id, pat_res)
		_sync_tracker_to_intimacy_instance()
		var new_lvl: int = _bond_tracker.get_bond_level(current_student_id)
		var new_exp: int = _bond_tracker.get_bond_exp(current_student_id)
		var gated: bool = bool(pat_res.get("locked_by_gate", false))
		var awarded_pat_exp: int = int(pat_res.get("awarded_exp", 25)) if not gated else 0
		var prof: Dictionary = _catalog.get_student_profile(current_student_id, _get_mod_loader())
		var lines: Variant = prof.get("headpat_reactions", [])
		var react: String = "Đầu được xoa dịu nhẹ..."
		if lines is Array and not (lines as Array).is_empty():
			react = str((lines as Array)[_talk_index % (lines as Array).size()])
			_talk_index += 1
		if _dialogue_lbl != null:
			if gated:
				_dialogue_lbl.text = "%s\n[Cấp %d tạm khóa — Cần hoàn thành Bond Quest]" % [react, new_lvl]
			else:
				_dialogue_lbl.text = "%s\n(+%d Bond EXP)" % [react, awarded_pat_exp]
		_show_reaction_bubble("♥ +%d EXP" % awarded_pat_exp)
		if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_reaction"):
			current_npc.call(&"play_reaction")
		_refresh_all_panels()
		_refresh_closeup_ui()
		return {
			"completed": true,
			"satisfaction": satisfaction,
			"awarded_exp": awarded_pat_exp,
			"new_level": new_lvl,
			"new_exp": new_exp,
		}
	if _dialogue_lbl != null:
		_dialogue_lbl.text = "Đang xoa đầu %s... (%d%%)" % [current_student_data.student_name, int(round(_stroke_progress_accum * 100.0))]
	_refresh_closeup_ui()
	return {"completed": false, "satisfaction": satisfaction}

func perform_closeup_cheek_pinch(delta: Vector2) -> Dictionary:
	if not is_closeup_active or _intimacy_instance == null or not is_instance_valid(_intimacy_instance):
		return {"offset": 0.0, "pinched": false, "reason": "NOT_IN_CLOSEUP"}
	var offset: float = float(_intimacy_instance.call("apply_cheek_pinch_input", delta))
	_head_tilt_target_z = clampf(-delta.x * 0.004, -0.14, 0.14)
	_head_tilt_target_x = clampf(delta.y * 0.002, -0.06, 0.06)
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"set_interaction_head_tilt"):
		current_npc.call(&"set_interaction_head_tilt", _head_tilt_target_z, _head_tilt_target_x)

	var prof: Dictionary = _catalog.get_student_profile(current_student_id, _get_mod_loader())
	var lines: Variant = prof.get("cheek_pinch_reactions", [])
	if offset >= 0.35:
		_had_closeup_interaction = true
		_play_sfx("cheek_pinch")
		_show_reaction_bubble(">< Ái chà!")
		if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_pinch_reaction"):
			current_npc.call(&"play_pinch_reaction")
		if _dialogue_lbl != null:
			var react: String = "Má đỏ ửng lên..."
			if lines is Array and not (lines as Array).is_empty():
				react = str((lines as Array)[0])
			_dialogue_lbl.text = react
	_refresh_closeup_ui()
	return {"offset": offset, "pinched": offset > 0.0}

func perform_closeup_feed(item_id: String) -> Dictionary:
	if not is_closeup_active or _intimacy_instance == null or not is_instance_valid(_intimacy_instance):
		return {"success": false, "reason": "NOT_IN_CLOSEUP"}
	if item_id.is_empty():
		return {"success": false, "reason": "INVALID_ITEM"}
	var save_mgr: Node = _get_save_manager()
	if save_mgr == null or not save_mgr.has_method(&"consume_inventory_item"):
		return {"success": false, "reason": "NO_SAVE_MANAGER"}

	var item_data: ItemData = _catalog.get_item_data(item_id)
	if item_data == null or item_data.type != ItemData.ItemType.FOOD:
		return {"success": false, "reason": "NOT_FOOD_ITEM"}
	if not bool(save_mgr.call(&"consume_inventory_item", item_id, 1)):
		return {"success": false, "reason": "INSUFFICIENT_FOOD"}

	var feed_res_var: Variant = _intimacy_instance.call("feed_student", item_data)
	var feed_res: Dictionary = feed_res_var if feed_res_var is Dictionary else {}
	var base_feed_exp: int = int(feed_res.get("bond_bonus", item_data.bond_bonus))
	var bond_res: Dictionary = _apply_bond_exp(current_student_id, base_feed_exp, "HUB_FOOD_OFFICE")
	_commit_bond_change(current_student_id, bond_res)
	_sync_tracker_to_intimacy_instance()
	_had_closeup_interaction = true
	_play_sfx("buy")

	var ml: Node = _get_mod_loader()
	var prof: Dictionary = _catalog.get_student_profile(current_student_id, ml)
	var is_fav: bool = (item_id == str(prof.get("favorite_food", "")))
	var buff: Dictionary = _build_dining_buff_payload(item_id, prof, is_fav)

	if save_mgr.has_method(&"set_dining_buff"):
		save_mgr.call(&"set_dining_buff", "global", buff)
	dining_buff_granted.emit(current_student_id, buff)

	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_reaction"):
		current_npc.call(&"play_reaction")
	_show_reaction_bubble("♪ Ngon quá!" if not is_fav else "★ Ngon tuyệt!")

	var react_dict: Variant = prof.get("feed_reactions", {})
	var react_line: String = "Món ăn ngon lắm!"
	if react_dict is Dictionary:
		react_line = str((react_dict as Dictionary).get("favorite" if is_fav else "normal", react_line))
	var exp_awarded: int = int(bond_res.get("awarded_exp", base_feed_exp)) if not bool(bond_res.get("locked_by_gate", false)) else 0
	if _dialogue_lbl != null:
		_dialogue_lbl.text = "%s\n(+%d Bond EXP | Dining Buff 1 trận đã kích hoạt: %s)" % [react_line, exp_awarded, str(buff.get("label", ""))]

	_refresh_closeup_ui()
	_refresh_all_panels()
	return {"success": true, "feed_result": feed_res, "buff": buff, "favorite": is_fav, "exp_awarded": exp_awarded, "bond_result": bond_res}

func accept_zone_quest(quest_id: String) -> Dictionary:
	if current_student_id.is_empty():
		return {"ok": false, "error": "NO_STUDENT"}
	var res: Dictionary = _zone_quest_service.accept_quest(quest_id, {
		"save_manager": _get_save_manager(),
		"day_cycle": _get_day_cycle(),
		"mod_loader": _get_mod_loader(),
		"event_bus": _get_event_bus(),
	})
	if bool(res.get("ok", false)):
		var qdef: Dictionary = res.get("quest", {}) as Dictionary
		if _dialogue_lbl != null:
			_dialogue_lbl.text = "✦ Đã nhận nhiệm vụ từ %s: %s\n%s" % [
				str(_catalog.get_student_profile(current_student_id, _get_mod_loader()).get("student_name", current_student_id)),
				str(qdef.get("title", quest_id)),
				str(qdef.get("description", "")),
			]
		zone_quest_updated.emit(quest_id)
	_refresh_all_panels()
	return res

func turn_in_zone_quest(quest_id: String) -> Dictionary:
	if current_student_id.is_empty():
		return {"ok": false, "error": "NO_STUDENT"}
	var save_mgr: Node = _get_save_manager()
	var res: Dictionary = _zone_quest_service.turn_in_quest(quest_id, {
		"save_manager": save_mgr,
		"day_cycle": _get_day_cycle(),
		"mod_loader": _get_mod_loader(),
		"event_bus": _get_event_bus(),
	})
	if bool(res.get("ok", false)):
		if save_mgr != null and save_mgr.has_method(&"hydrate_bond_tracker"):
			save_mgr.call(&"hydrate_bond_tracker", _bond_tracker, current_student_id)
		var new_lvl: int = _bond_tracker.get_bond_level(current_student_id)
		var new_exp: int = _bond_tracker.get_bond_exp(current_student_id)
		if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"refresh_bond_display"):
			current_npc.call(&"refresh_bond_display", new_lvl)
		bond_updated.emit(current_student_id, new_lvl, new_exp)
		var parts: PackedStringArray = []
		var cr: int = int(res.get("credits", 0))
		if cr > 0:
			parts.append("+%d Credits" % cr)
		var items_var: Variant = res.get("items", {})
		if items_var is Dictionary:
			for iid in (items_var as Dictionary).keys():
				parts.append("%s x%d" % [str(iid), int((items_var as Dictionary)[iid])])
		var b_res_var: Variant = res.get("bond_result", {})
		if b_res_var is Dictionary and int((b_res_var as Dictionary).get("awarded_exp", 0)) > 0:
			parts.append("+%d Bond EXP" % int((b_res_var as Dictionary).get("awarded_exp", 0)))
		if _dialogue_lbl != null:
			_dialogue_lbl.text = "✓ Hoàn thành nhiệm vụ: %s!\nPhần thưởng: %s" % [str(res.get("title", quest_id)), ", ".join(parts)]
		if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"play_reaction"):
			current_npc.call(&"play_reaction")
		zone_quest_updated.emit(quest_id)
	_refresh_all_panels()
	return res

func get_intimacy_instance() -> Node:
	return _intimacy_instance

func _consume_closeup_time_if_needed() -> void:
	if not _had_closeup_interaction:
		return
	_had_closeup_interaction = false
	var dcm: Node = _get_day_cycle()
	if dcm != null and dcm.has_method(&"advance_time"):
		dcm.call(&"advance_time", 0.5)

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)

func _build_dining_buff_payload(item_id: String, prof: Dictionary, is_fav: bool) -> Dictionary:
	var buff: Dictionary = _catalog.get_food_combat_buff(item_id)
	if is_fav:
		buff["hp_mult"] = float(buff.get("hp_mult", 1.0)) + 0.03
		buff["atk_mult"] = float(buff.get("atk_mult", 1.0)) + 0.03
		buff["label"] = "%s (+3%% Fav Bonus!)" % str(buff.get("label", ""))
	buff["fed_student_id"] = current_student_id
	buff["fed_student_name"] = str(prof.get("student_name", current_student_id))
	return buff

func _show_reaction_bubble(text_val: String) -> void:
	if _reaction_bubble_lbl == null:
		return
	_reaction_bubble_lbl.text = text_val
	_reaction_bubble_lbl.visible = true
	_bubble_timer = 1.6

func _free_intimacy_instance() -> void:
	if _intimacy_instance != null and is_instance_valid(_intimacy_instance):
		if &"gesture_receiver" in _intimacy_instance:
			var gr: Object = _intimacy_instance.get(&"gesture_receiver") as Object
			if gr != null and gr.has_signal(&"headpat_completed") and gr.is_connected(&"headpat_completed", _on_intimacy_headpat_completed):
				gr.disconnect(&"headpat_completed", _on_intimacy_headpat_completed)
		_intimacy_instance.call("end_session")
		if _intimacy_instance.get_parent() != null:
			_intimacy_instance.get_parent().remove_child(_intimacy_instance)
		_intimacy_instance.free()
	_intimacy_instance = null

func _on_intimacy_headpat_completed(_satisfaction: float) -> void:
	_headpat_completed_flag = true

func _sync_from_intimacy_tracker() -> void:
	if _intimacy_instance == null or not is_instance_valid(_intimacy_instance) or current_student_id.is_empty():
		return
	var tracker_obj: Object = _intimacy_instance.get(&"bond_tracker") as Object
	if tracker_obj == null:
		return
	var lvl: int = int(tracker_obj.call("get_bond_level", current_student_id))
	var exp_val: int = int(tracker_obj.call("get_bond_exp", current_student_id))
	_bond_tracker.seed_student_bond(current_student_id, lvl, exp_val)
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and save_mgr.has_method(&"sync_from_bond_tracker"):
		save_mgr.call(&"sync_from_bond_tracker", _bond_tracker, current_student_id)
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"refresh_bond_display"):
		current_npc.call(&"refresh_bond_display", lvl)
	bond_updated.emit(current_student_id, lvl, exp_val)

func _sync_tracker_to_intimacy_instance() -> void:
	if _intimacy_instance == null or not is_instance_valid(_intimacy_instance) or current_student_id.is_empty():
		return
	var lvl: int = _bond_tracker.get_bond_level(current_student_id)
	var exp_val: int = _bond_tracker.get_bond_exp(current_student_id)
	var tracker_obj: Object = _intimacy_instance.get(&"bond_tracker") as Object
	if tracker_obj != null and tracker_obj.has_method(&"seed_student_bond"):
		tracker_obj.call(&"seed_student_bond", current_student_id, lvl, exp_val)
	if current_student_data != null:
		current_student_data.bond_level = lvl
		current_student_data.bond_exp = exp_val

func _commit_bond_change(student_id: String, res: Dictionary) -> void:
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and save_mgr.has_method(&"sync_from_bond_tracker"):
		save_mgr.call(&"sync_from_bond_tracker", _bond_tracker, student_id)
	var new_lvl: int = int(res.get("new_level", _bond_tracker.get_bond_level(student_id)))
	var new_exp: int = int(res.get("new_exp", _bond_tracker.get_bond_exp(student_id)))
	if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"refresh_bond_display"):
		current_npc.call(&"refresh_bond_display", new_lvl)
	bond_updated.emit(student_id, new_lvl, new_exp)

func _is_in_office_zone() -> bool:
	if is_office_zone_override is bool:
		return bool(is_office_zone_override)
	var save_mgr: Node = _get_save_manager()
	if save_mgr != null and &"current_zone" in save_mgr:
		var zid: String = str(save_mgr.get(&"current_zone")).strip_edges().to_lower()
		if not zid.is_empty():
			var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(zid, _get_mod_loader())
			if not zdef.is_empty():
				return bool(zdef.get("is_office_zone", false))
	return true

func _apply_bond_exp(student_id: String, exp_amount: int, source: String = "HUB_TALK") -> Dictionary:
	return _economy.award_bond_exp(student_id, exp_amount, source, {
		"save_manager": _get_save_manager(),
		"event_bus": _get_event_bus(),
		"bond_tracker": _bond_tracker,
		"skip_hydrate": true,
		"is_office_zone": _is_in_office_zone(),
	})

func _check_walked_away() -> bool:
	if current_sensei == null or not is_instance_valid(current_sensei):
		return false
	if current_npc == null or not is_instance_valid(current_npc):
		return false
	if not (current_sensei is Node3D) or not (current_npc is Node3D):
		return false
	var s_node := current_sensei as Node3D
	var n_node := current_npc as Node3D
	var s_pos: Vector3 = s_node.global_position if s_node.is_inside_tree() else s_node.position
	var n_pos: Vector3 = n_node.global_position if n_node.is_inside_tree() else n_node.position
	var xz_dist: float = Vector2(s_pos.x - n_pos.x, s_pos.z - n_pos.z).length()
	return xz_dist > walk_away_distance

func _get_upper_zone_cutoff_y() -> float:
	if current_npc != null and is_instance_valid(current_npc) and current_npc.is_inside_tree() and current_npc.has_method(&"get_world_anchor_positions"):
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp != null else null
		if cam != null:
			var anchors_var: Variant = current_npc.call(&"get_world_anchor_positions")
			if anchors_var is Dictionary:
				var head_pos: Vector3 = (anchors_var as Dictionary).get("head_center", Vector3.ZERO)
				if not cam.is_position_behind(head_pos):
					return cam.unproject_position(head_pos).y + 24.0
	var pad_h: float = _gesture_pad.size.y if (_gesture_pad != null and _gesture_pad.size.y > 0.0) else 648.0
	return pad_h * 0.50

func _on_gesture_pad_gui_input(event: InputEvent) -> void:
	if not is_closeup_active or current_state != InteractionState.MODE_INTERACT:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_gesture_dragging = true
				_gesture_zone = "HEADPAT" if mb.position.y <= _get_upper_zone_cutoff_y() else "CHEEK_PINCH"
				_sync_state_visibility()
			else:
				_gesture_dragging = false
				_head_tilt_target_z = 0.0
				_head_tilt_target_x = 0.0
				if current_npc != null and is_instance_valid(current_npc) and current_npc.has_method(&"set_interaction_head_tilt"):
					current_npc.call(&"set_interaction_head_tilt", 0.0, 0.0)
				_sync_state_visibility()
				_update_dropdown_screen_position()
	elif event is InputEventMouseMotion and _gesture_dragging:
		var mm := event as InputEventMouseMotion
		if _gesture_zone == "HEADPAT":
			perform_closeup_headpat_stroke(mm.relative)
		else:
			perform_closeup_cheek_pinch(mm.relative)

func _on_open_info_pressed() -> void:
	var sid: String = current_student_id
	close_overlay()
	student_info_requested.emit(sid)

func _on_momotalk_pressed() -> void:
	var sid: String = current_student_id
	close_overlay()
	momotalk_requested.emit(sid)

func _on_toggle_bond_drawer() -> void:
	_bond_drawer_open = not _bond_drawer_open
	_sync_state_visibility()
	_update_dropdown_screen_position()

func _on_toggle_gift_drawer() -> void:
	_gift_drawer_open = not _gift_drawer_open
	if _gift_drawer_open:
		_food_drawer_open = false
	_sync_state_visibility()
	_update_dropdown_screen_position()

func _on_toggle_food_drawer() -> void:
	_food_drawer_open = not _food_drawer_open
	if _food_drawer_open:
		_gift_drawer_open = false
	_sync_state_visibility()
	_update_dropdown_screen_position()

func _fit_drawer_scroll_height(scroll: ScrollContainer, list_box: VBoxContainer, max_height: float = 168.0) -> void:
	if scroll == null or list_box == null:
		return
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var sep: int = list_box.get_theme_constant(&"separation")
	if sep <= 0:
		sep = 4
	var total_h: float = 0.0
	var count: int = 0
	for child in list_box.get_children():
		if child is Control:
			var c := child as Control
			if not c.visible:
				continue
			var min_sz: Vector2 = c.get_combined_minimum_size()
			var ch: float = maxf(c.custom_minimum_size.y, min_sz.y)
			if c is Label:
				ch = maxf(ch, 38.0)
			elif c is Button:
				ch = maxf(ch, 36.0)
			total_h += ch
			count += 1
	if count > 1:
		total_h += float(sep * (count - 1))
	var clamped_h: float = clampf(total_h + 2.0, 36.0, max_height)
	var w: float = scroll.custom_minimum_size.x
	if w < 10.0:
		w = 288.0
	scroll.custom_minimum_size = Vector2(w, clamped_h)

func _resize_dropdown_snug() -> void:
	_fit_drawer_scroll_height(_gift_drawer, _gift_list_box, 168.0)
	_fit_drawer_scroll_height(_food_scroll, _food_list_box, 168.0)
	_fit_drawer_scroll_height(_bond_quest_drawer, _quest_list_box, 168.0)
	if _dropdown_panel != null:
		_dropdown_panel.reset_size()
	if is_inside_tree() and is_open:
		call_deferred(&"_refresh_dropdown_layout_deferred")

func _refresh_dropdown_layout_deferred() -> void:
	if not is_inside_tree() or not is_open:
		return
	if _dropdown_panel != null and _dropdown_panel.visible:
		_dropdown_panel.reset_size()
		_update_dropdown_screen_position()

func _sync_state_visibility() -> void:
	if _gesture_pad != null:
		_gesture_pad.visible = (is_open and current_state == InteractionState.MODE_INTERACT)
	if _far_return_btn != null:
		_far_return_btn.visible = (is_open and current_state == InteractionState.MODE_INTERACT)
	if _progress_hud != null:
		_progress_hud.visible = (is_open and current_state == InteractionState.MODE_INTERACT)
	if _dialogue_box != null:
		_dialogue_box.visible = is_open

	var show_dropdown: bool = is_open and (
		current_state == InteractionState.MENU_ROOT
		or current_state == InteractionState.MENU_TALK
		or (current_state == InteractionState.MODE_INTERACT and not _gesture_dragging)
	)
	if _dropdown_panel != null:
		_dropdown_panel.visible = show_dropdown
	if _root_menu_box != null:
		_root_menu_box.visible = (current_state == InteractionState.MENU_ROOT)
	if _talk_menu_box != null:
		_talk_menu_box.visible = (current_state == InteractionState.MENU_TALK)
	if _bond_quest_drawer != null:
		_bond_quest_drawer.visible = (current_state == InteractionState.MENU_TALK and _bond_drawer_open)
	if _interact_menu_box != null:
		_interact_menu_box.visible = (current_state == InteractionState.MODE_INTERACT and not _gesture_dragging)
	if _gift_drawer != null:
		_gift_drawer.visible = (current_state == InteractionState.MODE_INTERACT and not _gesture_dragging and _gift_drawer_open)
	if _food_drawer != null:
		_food_drawer.visible = (current_state == InteractionState.MODE_INTERACT and not _gesture_dragging and _food_drawer_open)

	if _talk_quest_toggle_btn != null:
		_talk_quest_toggle_btn.text = "★ Sự kiện Bond Quest %s" % ("▴" if _bond_drawer_open else "▾")
	if _interact_gift_toggle_btn != null:
		_interact_gift_toggle_btn.text = "Tặng quà %s" % ("▴" if _gift_drawer_open else "▾")
	if _interact_food_toggle_btn != null:
		_interact_food_toggle_btn.text = "Mời ăn %s" % ("▴" if _food_drawer_open else "▾")

	_resize_dropdown_snug()

func _update_dropdown_screen_position() -> void:
	if _dropdown_panel == null or not _dropdown_panel.visible:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.x <= 10.0 or vp_size.y <= 10.0:
		return
	var min_sz: Vector2 = _dropdown_panel.get_combined_minimum_size()
	var panel_size := Vector2(maxf(min_sz.x, 300.0), maxf(min_sz.y, 44.0))
	if not _dropdown_panel.size.is_equal_approx(panel_size):
		_dropdown_panel.size = panel_size
	var cam := vp.get_camera_3d()
	var target_pos := Vector2(vp_size.x - panel_size.x - 42.0, 120.0)
	if cam != null and current_npc != null and is_instance_valid(current_npc) and current_npc.is_inside_tree():
		var world_pt: Vector3 = (current_npc as Node3D).global_position + Vector3(0.0, 0.70, 0.0)
		if current_npc.has_method(&"get_world_anchor_positions"):
			var anchors: Dictionary = current_npc.call(&"get_world_anchor_positions")
			world_pt = anchors.get("closeup_focus" if is_closeup_active else "talk_focus", world_pt)
		if not cam.is_position_behind(world_pt):
			var scr: Vector2 = cam.unproject_position(world_pt)
			var offset_x: float = 125.0 if not is_closeup_active else 160.0
			target_pos = Vector2(scr.x + offset_x, scr.y - panel_size.y * 0.35)

	var max_x: float = maxf(24.0, vp_size.x - panel_size.x - 24.0)
	var dialogue_top: float = _dialogue_box.position.y if (_dialogue_box != null and _dialogue_box.position.y > 120.0) else (vp_size.y * 0.74)
	var max_y: float = maxf(24.0, dialogue_top - panel_size.y - 14.0)
	var min_y: float = 84.0 if max_y >= 84.0 else 24.0
	_dropdown_panel.position = Vector2(
		clampf(target_pos.x, 24.0, max_x),
		clampf(target_pos.y, min_y, max_y)
	)

func _refresh_all_panels() -> void:
	if current_student_id.is_empty():
		return
	var ml: Node = _get_mod_loader()
	var save_mgr: Node = _get_save_manager()
	var prof: Dictionary = _catalog.get_student_profile(current_student_id, ml)

	var cur_lvl: int = _bond_tracker.get_bond_level(current_student_id)
	var cur_exp: int = _bond_tracker.get_bond_exp(current_student_id)
	var needed_exp: int = _bond_tracker.get_level_up_threshold(cur_lvl)
	var is_locked: bool = _bond_tracker.is_bond_gate_locked(current_student_id)

	if _header_title_lbl != null:
		_header_title_lbl.text = str(prof.get("full_name", current_student_id))
	if _header_club_lbl != null:
		_header_club_lbl.text = str(prof.get("club", "Schale"))
	if _dropdown_header_lbl != null:
		_dropdown_header_lbl.text = "%s  •  BOND LV.%d" % [str(prof.get("student_name", current_student_id)).to_upper(), cur_lvl]
	if _bond_badge_lbl != null:
		_bond_badge_lbl.text = "★ BOND LV.%d" % cur_lvl
	if _bond_exp_lbl != null:
		_bond_exp_lbl.text = "%d / %d EXP" % [cur_exp, needed_exp]
	if _bond_progress_bar != null:
		_bond_progress_bar.max_value = float(maxi(1, needed_exp))
		_bond_progress_bar.value = float(mini(cur_exp, needed_exp))
	if _gate_status_lbl != null:
		_gate_status_lbl.modulate = Color.WHITE
		if is_locked:
			_gate_status_lbl.text = "⚠ Cấp %d tạm khóa — Hãy hoàn thành Bond Quest!" % cur_lvl
			_gate_status_lbl.add_theme_color_override(&"font_color", Color(1.0, 0.56, 0.44))
		else:
			_gate_status_lbl.text = "✓ Trạng thái Thân mật tốt"
			_gate_status_lbl.add_theme_color_override(&"font_color", Color(0.42, 0.98, 0.68))

	var fav_gift_id: String = str(prof.get("favorite_gift", ""))
	var fav_food_id: String = str(prof.get("favorite_food", ""))
	if _fav_hint_lbl != null:
		var gift_meta: Dictionary = _catalog.get_item_meta(fav_gift_id)
		var food_meta: Dictionary = _catalog.get_item_meta(fav_food_id)
		_fav_hint_lbl.text = "Quà thích: %s  |  Món thích: %s" % [
			str(gift_meta.get("name", fav_gift_id)),
			str(food_meta.get("name", fav_food_id)),
		]

	if _talk_daily_btn != null:
		var talk_preview: int = 10
		if _is_in_office_zone() and save_mgr != null and &"office_comfort_score" in save_mgr:
			talk_preview = maxi(10, int(round(10.0 * EconomyComfortServiceScript.get_bond_exp_multiplier(int(save_mgr.get(&"office_comfort_score"))))))
		_talk_daily_btn.text = "Nói chuyện hằng ngày %s" % ("(Đã nhận EXP)" if _talk_awarded_this_session else ("(+%d EXP)" % talk_preview))

	_rebuild_gift_list(save_mgr, fav_gift_id)
	_rebuild_quest_list(save_mgr, cur_lvl, ml)
	_rebuild_food_list_into(_food_list_box, save_mgr, fav_food_id)
	_rebuild_zone_quest_buttons(save_mgr, ml)
	_refresh_closeup_ui()
	_resize_dropdown_snug()

func _rebuild_zone_quest_buttons(save_mgr: Node, ml: Node) -> void:
	var qbox := find_child("ZoneQuestButtonsBox", true, false) as VBoxContainer
	if qbox == null and _root_menu_box != null:
		qbox = VBoxContainer.new()
		qbox.name = "ZoneQuestButtonsBox"
		qbox.add_theme_constant_override(&"separation", 5)
		_root_menu_box.add_child(qbox)
		if _menu_leave_btn != null and _menu_leave_btn.get_parent() == _root_menu_box:
			_root_menu_box.move_child(qbox, _menu_leave_btn.get_index())
	_clear_container(qbox)
	if qbox == null or current_student_id.is_empty():
		return
	var ctx: Dictionary = {
		"save_manager": save_mgr,
		"day_cycle": _get_day_cycle(),
		"mod_loader": ml,
		"event_bus": _get_event_bus(),
	}
	var active_qs: Array[Dictionary] = _zone_quest_service.get_turn_in_quests_for_npc(current_student_id, ctx)
	for aq in active_qs:
		var qid: String = str(aq.get("quest_id", ""))
		var title: String = str(aq.get("title", qid))
		var prog: int = int(aq.get("progress", 0))
		var req: int = int(aq.get("target_count", 1))
		var ready: bool = bool(aq.get("ready", false))
		var btn: Button = _make_row_button()
		btn.name = "StudentZoneQuestBtn_%s" % qid
		btn.custom_minimum_size = Vector2(288, 36)
		if ready:
			btn.theme_type_variation = &"SchaleAccentButton"
			btn.text = "✓ Trả NV: %s" % title
			var cap_qid: String = qid
			btn.pressed.connect(func() -> void: turn_in_zone_quest(cap_qid), CONNECT_DEFERRED)
		else:
			btn.text = "⏳ %s (%d/%d)" % [title, prog, req]
			btn.disabled = true
		btn.tooltip_text = "%s\n%s" % [title, str(aq.get("description", ""))]
		qbox.add_child(btn)

	var avail_qs: Array[Dictionary] = _zone_quest_service.get_available_quests_for_npc(current_student_id, ctx)
	for nq in avail_qs:
		var qid2: String = str(nq.get("quest_id", ""))
		var title2: String = str(nq.get("title", qid2))
		var btn2: Button = _make_row_button()
		btn2.name = "StudentZoneQuestBtn_%s" % qid2
		btn2.custom_minimum_size = Vector2(288, 36)
		btn2.text = "! Nhận NV: %s" % title2
		btn2.tooltip_text = "%s\n%s" % [title2, str(nq.get("description", ""))]
		var cap_qid2: String = qid2
		btn2.pressed.connect(func() -> void: accept_zone_quest(cap_qid2), CONNECT_DEFERRED)
		qbox.add_child(btn2)
	qbox.visible = qbox.get_child_count() > 0

func _make_row_button(icon_tex: Texture2D = null) -> Button:
	var btn := ItemRowPrefab.instantiate() as Button
	if btn == null:
		btn = Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if icon_tex != null:
		btn.icon = icon_tex
		btn.expand_icon = true
	return btn

func _rebuild_gift_list(save_mgr: Node, fav_gift_id: String) -> void:
	_clear_container(_gift_list_box)
	if _gift_list_box == null:
		return
	var shown: int = 0
	var gift_ids: Array[String] = _catalog.get_all_gift_ids()
	if save_mgr != null and &"inventory" in save_mgr:
		var inv_var: Variant = save_mgr.get(&"inventory")
		if inv_var is Array:
			for entry in (inv_var as Array):
				if entry is Dictionary:
					var eid: String = str((entry as Dictionary).get("id", ""))
					if _catalog.is_gift_item(eid) and not gift_ids.has(eid):
						gift_ids.append(eid)

	for gid in gift_ids:
		var qty: int = int(save_mgr.call(&"get_inventory_item_qty", gid)) if (save_mgr != null and save_mgr.has_method(&"get_inventory_item_qty")) else 0
		if qty <= 0:
			continue
		shown += 1
		var meta: Dictionary = _catalog.get_item_meta(gid)
		var btn: Button = _make_row_button(IconGiftTex)
		btn.name = "GiftRowBtn_%s" % gid
		var fav_mark: String = " ★1.5x" if gid == fav_gift_id else ""
		var full_desc: String = "%s (x%d) — +%d EXP%s" % [str(meta.get("name", gid)), qty, int(meta.get("bond_bonus", 20)), fav_mark]
		btn.text = "%s (x%d) +%d EXP%s" % [str(meta.get("name", gid)), qty, int(meta.get("bond_bonus", 20)), fav_mark]
		btn.tooltip_text = full_desc
		var target_gid: String = gid
		btn.pressed.connect(func() -> void: give_gift(target_gid), CONNECT_DEFERRED)
		_gift_list_box.add_child(btn)

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = "Kho chưa có quà (Chế tạo ở tab INVENTORY trên MomoTalk)."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override(&"font_color", Color(0.90, 0.95, 1.0, 1))
		empty_lbl.add_theme_color_override(&"font_outline_color", Color(0.03, 0.08, 0.16, 0.92))
		empty_lbl.add_theme_constant_override(&"outline_size", 3)
		_gift_list_box.add_child(empty_lbl)
	_fit_drawer_scroll_height(_gift_drawer, _gift_list_box, 168.0)

func _rebuild_quest_list(save_mgr: Node, cur_lvl: int, ml: Node) -> void:
	_clear_container(_quest_list_box)
	if _quest_list_box == null:
		return
	var quests: Array[Dictionary] = _catalog.get_all_bond_quests(current_student_id, ml)
	for qdef in quests:
		var glvl: int = int(qdef.get("level", 5))
		var title: String = str(qdef.get("title", "Bond Quest"))
		var card_name: String = str(qdef.get("reward_card_name", ""))
		var done: bool = bool(save_mgr.call(&"is_bond_gate_completed", current_student_id, glvl)) if (save_mgr != null and save_mgr.has_method(&"is_bond_gate_completed")) else false
		var btn: Button = _make_row_button()
		btn.name = "BondQuestRowBtn_%d" % glvl
		if done:
			btn.text = "✓ [Đã mở] Lv.%d: %s" % [glvl, title]
			btn.disabled = true
		elif cur_lvl >= glvl:
			btn.text = "★ [MỞ NGAY] Lv.%d: %s -> %s" % [glvl, title, card_name]
			btn.disabled = false
		else:
			btn.text = "🔒 [Bond Lv.%d] %s" % [glvl, title]
			btn.disabled = true
		btn.tooltip_text = btn.text
		var target_lvl: int = glvl
		btn.pressed.connect(func() -> void: unlock_bond_quest(target_lvl), CONNECT_DEFERRED)
		_quest_list_box.add_child(btn)
	_fit_drawer_scroll_height(_bond_quest_drawer, _quest_list_box, 168.0)

func _rebuild_food_list_into(target_box: VBoxContainer, save_mgr: Node, fav_food_id: String) -> void:
	if target_box == null:
		return
	_clear_container(target_box)
	var food_ids: Array[String] = _catalog.get_all_food_ids()
	if save_mgr != null and &"inventory" in save_mgr:
		var inv_var: Variant = save_mgr.get(&"inventory")
		if inv_var is Array:
			for entry in (inv_var as Array):
				if entry is Dictionary:
					var eid: String = str((entry as Dictionary).get("id", ""))
					if _catalog.is_food_item(eid) and not food_ids.has(eid):
						food_ids.append(eid)

	var shown: int = 0
	for fid in food_ids:
		var qty: int = int(save_mgr.call(&"get_inventory_item_qty", fid)) if (save_mgr != null and save_mgr.has_method(&"get_inventory_item_qty")) else 0
		if qty <= 0:
			continue
		shown += 1
		var meta: Dictionary = _catalog.get_item_meta(fid)
		var buff: Dictionary = _catalog.get_food_combat_buff(fid)
		var btn: Button = _make_row_button(IconFoodTex)
		btn.name = "FoodRowBtn_%s" % fid
		var fav_mark: String = " ★1.5x" if fid == fav_food_id else ""
		var full_food_desc: String = "%s (x%d)%s — %s" % [str(meta.get("name", fid)), qty, fav_mark, str(buff.get("label", ""))]
		btn.text = full_food_desc
		btn.tooltip_text = full_food_desc
		var target_fid: String = fid
		btn.pressed.connect(func() -> void: perform_closeup_feed(target_fid), CONNECT_DEFERRED)
		target_box.add_child(btn)

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = "Chưa có món ăn (Hãy nấu ở Bếp Schale hoặc nhặt Cà phê)."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override(&"font_color", Color(0.90, 0.95, 1.0, 1))
		empty_lbl.add_theme_color_override(&"font_outline_color", Color(0.03, 0.08, 0.16, 0.92))
		empty_lbl.add_theme_constant_override(&"outline_size", 3)
		target_box.add_child(empty_lbl)
	_fit_drawer_scroll_height(_food_scroll, target_box, 168.0)

func _refresh_closeup_ui() -> void:
	if not is_closeup_active or _intimacy_instance == null or not is_instance_valid(_intimacy_instance):
		return
	var weights_var: Variant = _intimacy_instance.get(&"blendshape_weights")
	var weights: Dictionary = weights_var if weights_var is Dictionary else {}
	var eye_s: float = float(weights.get("eye_smile", 0.0))
	var blush: float = float(weights.get("blush", 0.0))
	var puff: float = float(weights.get("cheek_puff", 0.0))

	if _blendshape_lbl != null:
		_blendshape_lbl.text = "Nửa TRÊN: Xoa đầu | Vùng MÁ: Véo má (Smile %.0f%% | Blush %.0f%% | Puff %.0f%%)" % [
			eye_s * 100.0, blush * 100.0, puff * 100.0
		]
	if _stroke_progress_bar != null:
		_stroke_progress_bar.value = _stroke_progress_accum * 100.0

	var save_mgr: Node = _get_save_manager()
	if _dining_buff_lbl != null and save_mgr != null and save_mgr.has_method(&"get_dining_buff"):
		_dining_buff_lbl.modulate = Color.WHITE
		var binfo: Variant = save_mgr.call(&"get_dining_buff", "")
		if binfo is Dictionary and bool((binfo as Dictionary).get("active", false)):
			_dining_buff_lbl.text = "Dining Buff (1 trận): %s" % str((binfo as Dictionary).get("label", ""))
			_dining_buff_lbl.add_theme_color_override(&"font_color", Color(0.45, 1.0, 0.72))
		else:
			_dining_buff_lbl.text = "Dining Buff: Chưa có (Hãy mời món ăn!)"
			_dining_buff_lbl.add_theme_color_override(&"font_color", Color(0.86, 0.93, 1.0))

func _build_ui() -> void:
	if _ui_built:
		return
	var scene_dropdown := find_child("DropdownAnchorPanel", true, false) as PanelContainer
	if scene_dropdown != null:
		_bind_scene_nodes(scene_dropdown)
		_ui_built = true
		return
	_build_ui_fallback()
	_ui_built = true

func _bind_scene_nodes(scene_dropdown: PanelContainer) -> void:
	_gesture_pad = find_child("InWorldGesturePad", true, false) as Control
	_far_return_btn = find_child("FarReturnButton", true, false) as Button
	_progress_hud = find_child("InteractProgressHud", true, false) as Control
	_stroke_progress_bar = find_child("StrokeProgressBar", true, false) as ProgressBar
	_blendshape_lbl = find_child("BlendshapeStatusLabel", true, false) as Label
	_reaction_bubble_lbl = find_child("ReactionBubbleLabel", true, false) as Label

	_dropdown_panel = scene_dropdown
	_dropdown_header_lbl = find_child("DropdownHeaderLabel", true, false) as Label
	_root_menu_box = find_child("RootMenuBox", true, false) as VBoxContainer
	_menu_talk_btn = find_child("MenuTalkButton", true, false) as Button
	_menu_interact_btn = find_child("MenuInteractButton", true, false) as Button
	_menu_info_btn = find_child("MenuInfoButton", true, false) as Button
	_menu_leave_btn = find_child("MenuLeaveButton", true, false) as Button

	_talk_menu_box = find_child("TalkMenuBox", true, false) as VBoxContainer
	_talk_daily_btn = find_child("TalkDailyButton", true, false) as Button
	_talk_greeting_btn = find_child("TalkGreetingButton", true, false) as Button
	_talk_quest_toggle_btn = find_child("TalkQuestToggleButton", true, false) as Button
	_bond_quest_drawer = find_child("BondQuestDrawer", true, false) as ScrollContainer
	_quest_list_box = find_child("BondQuestListBox", true, false) as VBoxContainer
	_talk_back_btn = find_child("TalkBackButton", true, false) as Button

	_interact_menu_box = find_child("InteractMenuBox", true, false) as VBoxContainer
	_interact_gift_toggle_btn = find_child("InteractGiftToggleButton", true, false) as Button
	_gift_drawer = find_child("GiftDrawer", true, false) as ScrollContainer
	_gift_list_box = find_child("GiftListBox", true, false) as VBoxContainer
	_interact_food_toggle_btn = find_child("InteractFoodToggleButton", true, false) as Button
	_food_drawer = find_child("FoodDrawer", true, false) as Control
	_food_scroll = find_child("FoodScroll", true, false) as ScrollContainer
	_dining_buff_lbl = find_child("DiningBuffLabel", true, false) as Label
	_food_list_box = find_child("FoodListBox", true, false) as VBoxContainer
	_interact_back_btn = find_child("InteractBackButton", true, false) as Button

	_dialogue_box = find_child("DialogueBox", true, false) as PanelContainer
	_header_title_lbl = find_child("StudentTitleLabel", true, false) as Label
	_header_club_lbl = find_child("StudentClubLabel", true, false) as Label
	_bond_badge_lbl = find_child("BondBadgeLabel", true, false) as Label
	_bond_progress_bar = find_child("BondProgressBar", true, false) as ProgressBar
	_bond_exp_lbl = find_child("BondExpLabel", true, false) as Label
	_dialogue_lbl = find_child("DialogueLabel", true, false) as Label
	_fav_hint_lbl = find_child("FavHintLabel", true, false) as Label
	_gate_status_lbl = find_child("GateStatusLabel", true, false) as Label

	_wire_static_signals()

func _wire_static_signals() -> void:
	if _gesture_pad != null and not _gesture_pad.gui_input.is_connected(_on_gesture_pad_gui_input):
		_gesture_pad.gui_input.connect(_on_gesture_pad_gui_input)
	if _far_return_btn != null and not _far_return_btn.pressed.is_connected(exit_intimacy_closeup):
		_far_return_btn.pressed.connect(exit_intimacy_closeup)
	if _menu_talk_btn != null and not _menu_talk_btn.pressed.is_connected(open_talk_submenu):
		_menu_talk_btn.pressed.connect(open_talk_submenu)
	if _menu_interact_btn != null and not _menu_interact_btn.pressed.is_connected(enter_intimacy_closeup):
		_menu_interact_btn.pressed.connect(enter_intimacy_closeup)
	if _menu_info_btn != null and not _menu_info_btn.pressed.is_connected(_on_open_info_pressed):
		_menu_info_btn.pressed.connect(_on_open_info_pressed)
	if _menu_leave_btn != null and not _menu_leave_btn.pressed.is_connected(request_leave_with_farewell):
		_menu_leave_btn.pressed.connect(request_leave_with_farewell)
	if _talk_daily_btn != null and not _talk_daily_btn.pressed.is_connected(perform_talk):
		_talk_daily_btn.pressed.connect(perform_talk)
	if _talk_greeting_btn != null and not _talk_greeting_btn.pressed.is_connected(perform_time_greeting):
		_talk_greeting_btn.pressed.connect(perform_time_greeting)
	if _talk_quest_toggle_btn != null and not _talk_quest_toggle_btn.pressed.is_connected(_on_toggle_bond_drawer):
		_talk_quest_toggle_btn.pressed.connect(_on_toggle_bond_drawer)
	if _talk_back_btn != null and not _talk_back_btn.pressed.is_connected(return_to_root_menu):
		_talk_back_btn.pressed.connect(return_to_root_menu)
	if _interact_gift_toggle_btn != null and not _interact_gift_toggle_btn.pressed.is_connected(_on_toggle_gift_drawer):
		_interact_gift_toggle_btn.pressed.connect(_on_toggle_gift_drawer)
	if _interact_food_toggle_btn != null and not _interact_food_toggle_btn.pressed.is_connected(_on_toggle_food_drawer):
		_interact_food_toggle_btn.pressed.connect(_on_toggle_food_drawer)
	if _interact_back_btn != null and not _interact_back_btn.pressed.is_connected(exit_intimacy_closeup):
		_interact_back_btn.pressed.connect(exit_intimacy_closeup)

func _build_ui_fallback() -> void:
	_gesture_pad = Control.new()
	_gesture_pad.name = "InWorldGesturePad"
	_gesture_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gesture_pad.visible = false
	add_child(_gesture_pad)

	_far_return_btn = Button.new()
	_far_return_btn.name = "FarReturnButton"
	_far_return_btn.text = "← Quay về"
	_far_return_btn.position = Vector2(24, 24)
	_far_return_btn.visible = false
	add_child(_far_return_btn)

	_progress_hud = PanelContainer.new()
	_progress_hud.name = "InteractProgressHud"
	_progress_hud.visible = false
	add_child(_progress_hud)
	var ph_vbox := VBoxContainer.new()
	_progress_hud.add_child(ph_vbox)
	_blendshape_lbl = Label.new()
	_reaction_bubble_lbl = Label.new()
	_stroke_progress_bar = ProgressBar.new()
	ph_vbox.add_child(_blendshape_lbl)
	ph_vbox.add_child(_reaction_bubble_lbl)
	ph_vbox.add_child(_stroke_progress_bar)

	_dropdown_panel = PanelContainer.new()
	_dropdown_panel.name = "DropdownAnchorPanel"
	_dropdown_panel.custom_minimum_size = Vector2(300, 0)
	var dd_sb := StyleBoxFlat.new()
	dd_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	dd_sb.set_content_margin_all(4.0)
	_dropdown_panel.add_theme_stylebox_override(&"panel", dd_sb)
	add_child(_dropdown_panel)
	var dv := VBoxContainer.new()
	_dropdown_panel.add_child(dv)
	_dropdown_header_lbl = Label.new()
	dv.add_child(_dropdown_header_lbl)

	_root_menu_box = VBoxContainer.new()
	_root_menu_box.name = "RootMenuBox"
	dv.add_child(_root_menu_box)
	_menu_talk_btn = Button.new()
	_menu_interact_btn = Button.new()
	_menu_info_btn = Button.new()
	_menu_leave_btn = Button.new()
	for b in [_menu_talk_btn, _menu_interact_btn, _menu_info_btn, _menu_leave_btn]:
		_root_menu_box.add_child(b)

	_talk_menu_box = VBoxContainer.new()
	_talk_menu_box.name = "TalkMenuBox"
	_talk_menu_box.visible = false
	dv.add_child(_talk_menu_box)
	_talk_daily_btn = Button.new()
	_talk_greeting_btn = Button.new()
	_talk_quest_toggle_btn = Button.new()
	_bond_quest_drawer = ScrollContainer.new()
	_bond_quest_drawer.name = "BondQuestDrawer"
	_bond_quest_drawer.custom_minimum_size = Vector2(288, 0)
	_bond_quest_drawer.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_quest_list_box = VBoxContainer.new()
	_quest_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bond_quest_drawer.add_child(_quest_list_box)
	_talk_back_btn = Button.new()
	for n in [_talk_daily_btn, _talk_greeting_btn, _talk_quest_toggle_btn, _bond_quest_drawer, _talk_back_btn]:
		_talk_menu_box.add_child(n)

	_interact_menu_box = VBoxContainer.new()
	_interact_menu_box.name = "InteractMenuBox"
	_interact_menu_box.visible = false
	dv.add_child(_interact_menu_box)
	_interact_gift_toggle_btn = Button.new()
	_gift_drawer = ScrollContainer.new()
	_gift_drawer.name = "GiftDrawer"
	_gift_drawer.custom_minimum_size = Vector2(288, 0)
	_gift_drawer.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gift_list_box = VBoxContainer.new()
	_gift_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gift_drawer.add_child(_gift_list_box)
	_interact_food_toggle_btn = Button.new()
	_food_drawer = VBoxContainer.new()
	_dining_buff_lbl = Label.new()
	_food_scroll = ScrollContainer.new()
	_food_scroll.name = "FoodScroll"
	_food_scroll.custom_minimum_size = Vector2(288, 0)
	_food_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_food_list_box = VBoxContainer.new()
	_food_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_food_scroll.add_child(_food_list_box)
	_food_drawer.add_child(_dining_buff_lbl)
	_food_drawer.add_child(_food_scroll)
	_interact_back_btn = Button.new()
	for n in [_interact_gift_toggle_btn, _gift_drawer, _interact_food_toggle_btn, _food_drawer, _interact_back_btn]:
		_interact_menu_box.add_child(n)

	_dialogue_box = PanelContainer.new()
	_dialogue_box.name = "DialogueBox"
	var dlg_sb := StyleBoxFlat.new()
	dlg_sb.bg_color = Color(0.04, 0.09, 0.17, 0.38)
	dlg_sb.border_color = Color(0.24, 0.78, 1.0, 0.72)
	dlg_sb.set_border_width_all(1)
	dlg_sb.border_width_top = 2
	dlg_sb.set_corner_radius_all(10)
	_dialogue_box.add_theme_stylebox_override(&"panel", dlg_sb)
	add_child(_dialogue_box)
	var dbv := VBoxContainer.new()
	_dialogue_box.add_child(dbv)
	_header_title_lbl = Label.new()
	_header_club_lbl = Label.new()
	_bond_badge_lbl = Label.new()
	_bond_progress_bar = ProgressBar.new()
	_bond_exp_lbl = Label.new()
	_dialogue_lbl = Label.new()
	_fav_hint_lbl = Label.new()
	_gate_status_lbl = Label.new()
	for n in [_header_title_lbl, _header_club_lbl, _bond_badge_lbl, _bond_progress_bar, _bond_exp_lbl, _dialogue_lbl, _fav_hint_lbl, _gate_status_lbl]:
		dbv.add_child(n)

	_wire_static_signals()

func _clear_container(box: Control) -> void:
	if box == null:
		return
	for ch in box.get_children():
		box.remove_child(ch)
		ch.free()

func _get_save_manager() -> Node:
	if save_manager_override != null and is_instance_valid(save_manager_override):
		return save_manager_override
	return get_node_or_null("/root/SaveManager") if is_inside_tree() else null

func _get_day_cycle() -> Node:
	if day_cycle_override != null and is_instance_valid(day_cycle_override):
		return day_cycle_override
	return get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null

func _get_mod_loader() -> Node:
	if mod_loader_override != null and is_instance_valid(mod_loader_override):
		return mod_loader_override
	return get_node_or_null("/root/ModLoader") if is_inside_tree() else null

func _get_event_bus() -> Node:
	if event_bus_override != null and is_instance_valid(event_bus_override):
		return event_bus_override
	return get_node_or_null("/root/EventBus") if is_inside_tree() else null
