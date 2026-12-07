# scripts/ui/ClerkInteractionOverlay.gd
class_name ClerkInteractionOverlay
extends Control

const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")

signal overlay_opened()
signal overlay_closed()
signal shop_requested()
signal farewell_started()
signal zone_quest_updated(quest_id: String)

var is_open: bool = false
var is_closing_farewell: bool = false
var walk_away_distance: float = 3.8
var current_clerk: Node = null
var current_sensei: Node = null
var last_clerk_type: String = "ANGEL24_CLERK"
var last_clerk_mode: String = "SHOP"
var last_shop_or_venue_id: String = "angel24"
var current_quest_giver_id: String = "angel24_sora"

var save_manager_override: Node = null
var day_cycle_override: Node = null
var mod_loader_override: Node = null
var event_bus_override: Node = null

var _quest_service := ZoneQuestServiceScript.new()
var _speaker_name: String = "Sora — Angel 24"
var _farewell_timer: float = 0.0
var _static_wired: bool = false

func _ready() -> void:
	visible = false
	_wire_buttons()

func open_for_clerk(clerk_npc: Node, sensei_ref: Node = null) -> bool:
	if clerk_npc == null or not is_instance_valid(clerk_npc):
		return false
	_wire_buttons()
	current_clerk = clerk_npc
	current_sensei = sensei_ref
	is_open = true
	is_closing_farewell = false
	_farewell_timer = 0.0
	visible = true

	last_clerk_type = str(clerk_npc.call(&"get_interaction_type")) if clerk_npc.has_method(&"get_interaction_type") else "ANGEL24_CLERK"
	if clerk_npc.has_method(&"get_clerk_mode"):
		last_clerk_mode = str(clerk_npc.call(&"get_clerk_mode")).strip_edges().to_upper()
	elif last_clerk_type == "SHIBA_RAMEN_CLERK" or last_clerk_type == "DISTRICT_DINING_CLERK":
		last_clerk_mode = "DINING"
	else:
		last_clerk_mode = "SHOP"
	if clerk_npc.has_method(&"get_shop_or_venue_id"):
		last_shop_or_venue_id = str(clerk_npc.call(&"get_shop_or_venue_id")).strip_edges().to_lower()
	elif last_clerk_type == "SHIBA_RAMEN_CLERK":
		last_shop_or_venue_id = "shiba_ramen"
	else:
		last_shop_or_venue_id = "angel24"
	if clerk_npc.has_method(&"get_quest_giver_id"):
		current_quest_giver_id = str(clerk_npc.call(&"get_quest_giver_id")).strip_edges().to_lower()
	elif last_clerk_type == "SHIBA_RAMEN_CLERK":
		current_quest_giver_id = "master_shiba"
	else:
		current_quest_giver_id = "angel24_sora"
	_speaker_name = str(clerk_npc.call(&"get_clerk_display_name")) if clerk_npc.has_method(&"get_clerk_display_name") else "Sora — Angel 24"
	var header_text: String = str(clerk_npc.call(&"get_header_title")) if clerk_npc.has_method(&"get_header_title") else "SORA  •  ANGEL 24 (TẦNG 1)"
	var shop_btn_text: String = str(clerk_npc.call(&"get_shop_button_text")) if clerk_npc.has_method(&"get_shop_button_text") else "🛒 Mua hàng (Cửa hàng Tiếp tế)"

	var header_lbl := find_child("HeaderLabel", true, false) as Label
	if header_lbl != null:
		header_lbl.text = header_text
	var shop_btn := find_child("OpenShopButton", true, false) as Button
	if shop_btn != null:
		shop_btn.text = shop_btn_text

	var tod: String = "MORNING"
	var dcm := _get_day_cycle()
	if dcm != null and dcm.has_method(&"get_time_of_day"):
		tod = str(dcm.call(&"get_time_of_day"))
	var greet: String = str(clerk_npc.call(&"get_greeting_line", tod)) if clerk_npc.has_method(&"get_greeting_line") else "Chào mừng Sensei!"
	_set_dialogue(_speaker_name, greet)
	refresh_zone_quests()
	_update_dropdown_screen_position()
	overlay_opened.emit()
	return true

func refresh_zone_quests() -> void:
	var qbox := find_child("ZoneQuestButtonsBox", true, false) as VBoxContainer
	if qbox == null:
		return
	for ch in qbox.get_children():
		qbox.remove_child(ch)
		ch.free()
	var ctx: Dictionary = {
		"save_manager": _get_save_manager(),
		"day_cycle": _get_day_cycle(),
		"mod_loader": _get_mod_loader(),
		"event_bus": _get_event_bus(),
	}
	var active_list: Array[Dictionary] = _quest_service.get_turn_in_quests_for_npc(current_quest_giver_id, ctx)
	for aq in active_list:
		var qid: String = str(aq.get("quest_id", ""))
		var title: String = str(aq.get("title", qid))
		var prog: int = int(aq.get("progress", 0))
		var req: int = int(aq.get("target_count", 1))
		var ready: bool = bool(aq.get("ready", false))
		var btn := Button.new()
		btn.name = "ClerkQuestBtn_%s" % qid
		btn.custom_minimum_size = Vector2(260, 38)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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

	var avail_list: Array[Dictionary] = _quest_service.get_available_quests_for_npc(current_quest_giver_id, ctx)
	for nq in avail_list:
		var qid2: String = str(nq.get("quest_id", ""))
		var title2: String = str(nq.get("title", qid2))
		var btn2 := Button.new()
		btn2.name = "ClerkQuestBtn_%s" % qid2
		btn2.custom_minimum_size = Vector2(260, 38)
		btn2.clip_text = true
		btn2.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn2.text = "! Nhận NV: %s" % title2
		btn2.tooltip_text = "%s\n%s" % [title2, str(nq.get("description", ""))]
		var cap_qid2: String = qid2
		btn2.pressed.connect(func() -> void: accept_zone_quest(cap_qid2), CONNECT_DEFERRED)
		qbox.add_child(btn2)

	qbox.visible = qbox.get_child_count() > 0
	var panel := find_child("DropdownAnchorPanel", true, false) as PanelContainer
	if panel != null:
		panel.reset_size()
	if is_inside_tree() and is_open:
		call_deferred(&"_update_dropdown_screen_position")

func accept_zone_quest(quest_id: String) -> Dictionary:
	var ctx: Dictionary = {
		"save_manager": _get_save_manager(),
		"day_cycle": _get_day_cycle(),
		"mod_loader": _get_mod_loader(),
		"event_bus": _get_event_bus(),
	}
	var res: Dictionary = _quest_service.accept_quest(quest_id, ctx)
	if bool(res.get("ok", false)):
		var qdef: Dictionary = res.get("quest", {}) as Dictionary
		_set_dialogue(_speaker_name, "✦ Đã nhận nhiệm vụ: %s\n%s" % [str(qdef.get("title", quest_id)), str(qdef.get("description", ""))])
		zone_quest_updated.emit(quest_id)
	refresh_zone_quests()
	return res

func turn_in_zone_quest(quest_id: String) -> Dictionary:
	var ctx: Dictionary = {
		"save_manager": _get_save_manager(),
		"day_cycle": _get_day_cycle(),
		"mod_loader": _get_mod_loader(),
		"event_bus": _get_event_bus(),
	}
	var res: Dictionary = _quest_service.turn_in_quest(quest_id, ctx)
	if bool(res.get("ok", false)):
		var parts: PackedStringArray = []
		var cr: int = int(res.get("credits", 0))
		if cr > 0:
			parts.append("+%d Credits" % cr)
		var items_var: Variant = res.get("items", {})
		if items_var is Dictionary:
			for iid in (items_var as Dictionary).keys():
				parts.append("%s x%d" % [str(iid), int((items_var as Dictionary)[iid])])
		_set_dialogue(_speaker_name, "✓ Hoàn thành nhiệm vụ: %s!\nPhần thưởng: %s" % [str(res.get("title", quest_id)), ", ".join(parts)])
		if current_clerk != null and is_instance_valid(current_clerk) and current_clerk.has_method(&"play_reaction"):
			current_clerk.call(&"play_reaction")
		zone_quest_updated.emit(quest_id)
	refresh_zone_quests()
	return res

func _get_save_manager() -> Node:
	if save_manager_override != null and typeof(save_manager_override) == TYPE_OBJECT and is_instance_valid(save_manager_override):
		return save_manager_override
	return get_node_or_null("/root/SaveManager") if is_inside_tree() else null

func _get_day_cycle() -> Node:
	if day_cycle_override != null and typeof(day_cycle_override) == TYPE_OBJECT and is_instance_valid(day_cycle_override):
		return day_cycle_override
	return get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null

func _get_mod_loader() -> Node:
	if mod_loader_override != null and typeof(mod_loader_override) == TYPE_OBJECT and is_instance_valid(mod_loader_override):
		return mod_loader_override
	return get_node_or_null("/root/ModLoader") if is_inside_tree() else null

func _get_event_bus() -> Node:
	if event_bus_override != null and typeof(event_bus_override) == TYPE_OBJECT and is_instance_valid(event_bus_override):
		return event_bus_override
	return get_node_or_null("/root/EventBus") if is_inside_tree() else null

func close_overlay() -> void:
	if not is_open:
		return
	is_open = false
	is_closing_farewell = false
	visible = false
	current_clerk = null
	current_sensei = null
	overlay_closed.emit()

func trigger_talk() -> String:
	if not is_open or current_clerk == null or not is_instance_valid(current_clerk):
		return ""
	var line: String = str(current_clerk.call(&"get_next_chat_line")) if current_clerk.has_method(&"get_next_chat_line") else "Hôm nay có nhiều món mới lắm ạ!"
	if current_clerk.has_method(&"play_reaction"):
		current_clerk.call(&"play_reaction")
	_set_dialogue(_speaker_name, line)
	return line

func trigger_open_shop() -> void:
	if not is_open:
		return
	close_overlay()
	shop_requested.emit()

func trigger_leave() -> void:
	if not is_open or is_closing_farewell:
		return
	is_closing_farewell = true
	_farewell_timer = 0.72
	var bye: String = str(current_clerk.call(&"get_farewell_line")) if (current_clerk != null and is_instance_valid(current_clerk) and current_clerk.has_method(&"get_farewell_line")) else "Hẹn gặp lại Sensei!"
	_set_dialogue(_speaker_name, bye)
	var panel := find_child("DropdownAnchorPanel", true, false) as Control
	if panel != null:
		panel.visible = false
	farewell_started.emit()

func _process(delta: float) -> void:
	if not is_open:
		return
	if is_closing_farewell:
		_farewell_timer -= delta
		if _farewell_timer <= 0.0:
			close_overlay()
		return
	_update_dropdown_screen_position()
	if current_sensei != null and is_instance_valid(current_sensei) and current_clerk != null and is_instance_valid(current_clerk):
		var s3 := current_sensei as Node3D
		var c3 := current_clerk as Node3D
		if s3 != null and c3 != null:
			var sp: Vector3 = s3.global_position if s3.is_inside_tree() else s3.position
			var cp: Vector3 = c3.global_position if c3.is_inside_tree() else c3.position
			if Vector2(sp.x - cp.x, sp.z - cp.z).length() > walk_away_distance:
				close_overlay()

func _set_dialogue(speaker: String, line: String) -> void:
	var spk := find_child("ClerkNameLabel", true, false) as Label
	var txt := find_child("DialogueTextLabel", true, false) as Label
	if spk != null:
		spk.text = speaker
	if txt != null:
		txt.text = line

func _update_dropdown_screen_position() -> void:
	var panel := find_child("DropdownAnchorPanel", true, false) as PanelContainer
	if panel == null:
		return
	panel.visible = not is_closing_farewell
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null and current_clerk != null and is_instance_valid(current_clerk) and current_clerk is Node3D and vp != null:
		var c3 := current_clerk as Node3D
		var anchor: Vector3 = (c3.global_position if c3.is_inside_tree() else c3.position) + Vector3(0.0, 1.05, 0.0)
		var cam_fwd: Vector3 = -cam.global_transform.basis.z
		if (anchor - cam.global_position).dot(cam_fwd) > 0.1:
			var sp: Vector2 = cam.unproject_position(anchor)
			var vp_rect := vp.get_visible_rect().size
			var psize := panel.size
			if psize.x < 180.0:
				psize = Vector2(280.0, 210.0)
			panel.position = Vector2(
				clampf(sp.x + 84.0, 16.0, maxf(16.0, vp_rect.x - psize.x - 20.0)),
				clampf(sp.y - 70.0, 16.0, maxf(16.0, vp_rect.y - psize.y - 160.0))
			)

func _wire_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var talk_btn := find_child("TalkClerkButton", true, false) as Button
	if talk_btn != null:
		talk_btn.pressed.connect(trigger_talk)
	var shop_btn := find_child("OpenShopButton", true, false) as Button
	if shop_btn != null:
		shop_btn.pressed.connect(trigger_open_shop)
	var leave_btn := find_child("LeaveClerkButton", true, false) as Button
	if leave_btn != null:
		leave_btn.pressed.connect(trigger_leave)
