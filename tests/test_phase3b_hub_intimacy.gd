# tests/test_phase3b_hub_intimacy.gd
extends SceneTree

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")

var _failed: bool = false
var _completed: bool = false
var _ran: bool = false

func check(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true
		quit(1)
		return false
	return true

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false

func _run_all() -> void:
	await _run_tests()

	if _failed or not _completed:
		quit(1)
		return

	print("PASS: test_phase3b_hub_intimacy")
	quit(0)

func _run_tests() -> void:
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	if not check(dcm != null and save_mgr != null and settings_mgr != null, "Required autoloads (DayCycleManager, SaveManager, SettingsManager) must be present"):
		return

	# Snapshot autoload state so singletons stay pristine after test
	var orig_max_students: int = int(settings_mgr.get(&"max_active_students"))
	var orig_day: int = int(dcm.get(&"current_day"))
	var orig_hour: float = float(dcm.get(&"current_hour"))
	var orig_ap: int = int(dcm.get(&"current_ap"))
	var orig_max_ap: int = int(dcm.get(&"max_ap"))
	var orig_credits: int = int(save_mgr.get(&"credits"))
	var orig_bonds: Dictionary = (save_mgr.get(&"bonds") as Dictionary).duplicate(true)
	var orig_bonds_exp: Dictionary = (save_mgr.get(&"bonds_exp") as Dictionary).duplicate(true)
	var orig_inv: Array = (save_mgr.get(&"inventory") as Array).duplicate(true)
	var orig_cards: Array = (save_mgr.get(&"unlocked_roguelike_cards") as Array).duplicate()
	var orig_variants: Dictionary = (save_mgr.get(&"unlocked_skill_variants") as Dictionary).duplicate(true)
	var orig_quests: Dictionary = (save_mgr.get(&"completed_quests") as Dictionary).duplicate(true)
	var orig_qprog: Dictionary = (save_mgr.get(&"quest_progress") as Dictionary).duplicate(true)
	var orig_summary: Dictionary = (save_mgr.get(&"last_combat_summary") as Dictionary).duplicate(true)
	var orig_gates: Dictionary = (save_mgr.get(&"unlocked_bond_gates") as Dictionary).duplicate(true)
	var orig_skins: Dictionary = (save_mgr.get(&"student_skins") as Dictionary).duplicate(true)
	var orig_buffs: Dictionary = (save_mgr.get(&"active_dining_buffs") as Dictionary).duplicate(true)
	var orig_comfort: int = int(save_mgr.get(&"office_comfort_score"))
	var orig_overflow_day: int = int(save_mgr.get(&"claimed_overflow_gift_day"))
	var orig_momotalk: Dictionary = (save_mgr.get(&"momotalk_history") as Dictionary).duplicate(true)
	var orig_invited: Array = (save_mgr.get(&"invited_office_students") as Array).duplicate()

	var catalog := StudentCatalogServiceScript.new()

	# Clean state for deterministic Phase 3B test
	save_mgr.set(&"credits", 1000)
	save_mgr.set(&"bonds", {})
	save_mgr.set(&"bonds_exp", {})
	save_mgr.set(&"inventory", [])
	save_mgr.set(&"unlocked_roguelike_cards", [])
	save_mgr.set(&"unlocked_bond_gates", {})
	save_mgr.set(&"student_skins", {})
	save_mgr.set(&"active_dining_buffs", {})
	save_mgr.set(&"momotalk_history", {})
	save_mgr.call(&"clear_invited_office_students")
	save_mgr.set(&"office_comfort_score", 2000)
	save_mgr.set(&"claimed_overflow_gift_day", 0)
	dcm.set(&"current_day", 1)
	dcm.set(&"current_hour", 8.0)
	settings_mgr.call(&"apply_max_active_students", 3)

	# 1. VisitorSpawner in schale_building.tscn (cap, overflow gift idempotency, settings resize, day rotation, non-overlap)
	var building_packed := load("res://scenes/hub/zones/schale_building.tscn") as PackedScene
	var office_packed := load("res://scenes/hub/zones/schale_office.tscn") as PackedScene
	if not check(building_packed != null and office_packed != null, "Hub zone scenes must load cleanly"):
		return

	var building := building_packed.instantiate()
	root.add_child(building)
	await process_frame

	var visitors_day1: Array[Node] = building.get_spawned_visitors()
	check(visitors_day1.size() == 3, "VisitorSpawner must respect SettingsManager.max_active_students=3 (got %d)" % visitors_day1.size())
	var overflow1: Variant = building.last_visitor_result.get("overflow_queue", [])
	check(overflow1 is Array and (overflow1 as Array).size() == 3, "With 6 students & high comfort, overflow_queue must contain 3 students")
	check(int(save_mgr.call(&"get_inventory_item_qty", "gift_flower_bouquet")) == 3, "Daily overflow gift must award gift_flower_bouquet x3 on first visit of day 1")
	check(int(save_mgr.get(&"claimed_overflow_gift_day")) == 1, "claimed_overflow_gift_day must advance to 1")
	var credits_after_overflow: int = int(save_mgr.get(&"credits"))
	check(credits_after_overflow > 1000, "Daily overflow bonus must also award bonus credits")

	# Re-refreshing on same day must NOT duplicate overflow gift
	building.refresh_office_visitors()
	check(int(save_mgr.call(&"get_inventory_item_qty", "gift_flower_bouquet")) == 3, "Refreshing visitors on same day must not double-grant overflow gift")
	check(int(save_mgr.get(&"credits")) == credits_after_overflow, "Refreshing visitors on same day must not double-grant bonus credits")

	# Non-overlap check against office Chair and MissionTerminal
	var office_chair := building.find_child("Chair", true, false) as Node3D
	for npc in building.get_spawned_visitors():
		var npc_pos: Vector3 = (npc as Node3D).global_position
		if office_chair != null:
			check(npc_pos.distance_to(office_chair.global_position) >= 1.5, "Visitor %s must not overlap office Chair" % npc.name)
		if building.mission_terminal != null:
			check(npc_pos.distance_to(building.mission_terminal.global_position) >= 1.5, "Visitor %s must not overlap MissionTerminal" % npc.name)

	# Changing max_active_students via SettingsManager refreshes spawned count dynamically
	settings_mgr.call(&"apply_max_active_students", 5)
	await process_frame
	check(building.get_spawned_visitors().size() == 5, "Raising max_active_students to 5 must dynamically spawn 5 visitors")

	var day1_first_id: String = str(building.get_spawned_visitors()[0].get(&"student_id"))
	dcm.call(&"advance_day")
	await process_frame
	var day2_visitors: Array[Node] = building.get_spawned_visitors()
	check(day2_visitors.size() == 5, "Day 2 must still spawn 5 capped visitors")
	var day2_first_id: String = str(day2_visitors[0].get(&"student_id"))
	check(day2_first_id != day1_first_id, "Advancing day must rotate daily visitors (%s -> %s)" % [day1_first_id, day2_first_id])
	check(int(save_mgr.get(&"claimed_overflow_gift_day")) == 2, "Day 2 must grant new daily overflow gift")

	# Check schale_office.tscn visitor spawning as well
	var office := office_packed.instantiate()
	root.add_child(office)
	await process_frame
	check(office.get_spawned_visitors().size() == 5, "schale_office.tscn must also spawn visiting students")
	var office_chair2 := office.find_child("Chair", true, false) as Node3D
	for onpc in office.get_spawned_visitors():
		if office_chair2 != null:
			check((onpc as Node3D).global_position.distance_to(office_chair2.global_position) >= 1.5, "schale_office visitor must not overlap Chair")
	root.remove_child(office)
	office.free()
	office = null

	# 2. In-world Dropdown menu, soft-lock walk-away, 3D Interaction Camera, submenus & farewell
	settings_mgr.call(&"apply_max_active_students", 6)
	await process_frame
	check(building.get_spawned_visitors().size() == 6, "Raising max_active_students to 6 must spawn all 6 students")
	var overflow_cap6: Variant = building.last_visitor_result.get("overflow_queue", [])
	check(overflow_cap6 is Array and (overflow_cap6 as Array).is_empty(), "With cap=6 for 6 students, overflow_queue must be empty")

	var hoshino_npc: Node = building.get_visitor_npc("hoshino")
	if not check(hoshino_npc != null, "hoshino must be among active 6 visitors"):
		return
	if building.sensei != null:
		building.sensei.position = (hoshino_npc as Node3D).position + Vector3(0.0, 0.0, 1.5)
	hoshino_npc.call(&"interact")
	var overlay: Control = building.interaction_overlay
	check(overlay != null and bool(overlay.get(&"is_open")) == true, "Interacting with student NPC must open in-world StudentInteractionOverlay")
	check(building.sensei != null and bool(building.sensei.get(&"camera_look_locked")) == true and bool(building.sensei.get(&"interaction_locked")) == false, "Level-1 dropdown must soft-lock look while leaving WASD walk-away unlocked")
	var inter_cam: Camera3D = building.get(&"_interaction_cam") as Camera3D
	check(inter_cam != null and inter_cam.current == true, "Opening in-world interaction must activate InWorldInteractionCamera")
	var hoshino_nameplate := hoshino_npc.get_node_or_null("VisualRoot/NameplateLabel") as Label3D
	check(hoshino_nameplate != null and hoshino_nameplate.visible == false, "Interacting with student must hide 3D NameplateLabel")
	var root_menu_box := overlay.find_child("RootMenuBox", true, false) as Control
	var talk_menu_box := overlay.find_child("TalkMenuBox", true, false) as Control
	var dlg_lbl := overlay.find_child("DialogueLabel", true, false) as Label
	check(root_menu_box != null and root_menu_box.visible == true, "Dropdown must start in MENU_ROOT showing RootMenuBox")

	# Walk-away auto-close (>3.2m)
	if building.sensei != null:
		building.sensei.position = (hoshino_npc as Node3D).position + Vector3(0.0, 0.0, 4.5)
		await process_frame
		check(bool(overlay.get(&"is_open")) == false, "Walking >3.2m away from student must auto-close level-1 dropdown")
		check(bool(building.sensei.get(&"camera_look_locked")) == false, "Walk-away auto-close must unlock Sensei camera look")
		check(inter_cam.current == false, "Walk-away auto-close must release InWorldInteractionCamera")
		check(hoshino_nameplate != null and hoshino_nameplate.visible == true, "Closing interaction must restore 3D NameplateLabel")
		building.sensei.position = (hoshino_npc as Node3D).position + Vector3(0.0, 0.0, 1.5)

	# Submenus + ESC + Farewell flow
	hoshino_npc.call(&"interact")
	overlay.call(&"open_talk_submenu")
	check(root_menu_box.visible == false and talk_menu_box != null and talk_menu_box.visible == true, "open_talk_submenu() must hide RootMenuBox and show TalkMenuBox")
	var tod_line: String = str(overlay.call(&"perform_time_greeting"))
	check(not tod_line.is_empty() and dlg_lbl != null and dlg_lbl.text == tod_line, "perform_time_greeting() must display time-of-day dialogue in bottom DialogueBox")
	overlay.call(&"return_to_root_menu")
	check(root_menu_box.visible == true and talk_menu_box.visible == false, "return_to_root_menu() must restore RootMenuBox")
	overlay.call(&"request_leave_with_farewell")
	check(dlg_lbl != null and dlg_lbl.text == catalog.get_farewell_line("hoshino"), "request_leave_with_farewell() must display Hoshino farewell line")
	building._handle_escape()
	check(bool(overlay.get(&"is_open")) == false, "_handle_escape() must close StudentInteractionOverlay")

	# 3. Talk submenu (+10 once/session) and Favorite Gift (1.5x + special dialogue)
	hoshino_npc.call(&"interact")
	overlay.call(&"open_talk_submenu")
	overlay.call(&"perform_talk")
	check(int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == 10, "First perform_talk() in session must award +10 Bond EXP")
	overlay.call(&"perform_talk")
	check(int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == 10, "Second perform_talk() in same session must not re-award EXP")

	save_mgr.call(&"add_inventory_item", "whale_plushie", 1)
	var gift_res: Dictionary = overlay.call(&"give_gift", "whale_plushie")
	check(bool(gift_res.get("success", false)) == true and bool(gift_res.get("favorite", false)) == true, "Giving favorite gift whale_plushie must succeed with favorite=true")
	check(int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie")) == 0, "Giving gift must consume 1 item from SaveManager.inventory")
	check(int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == 70, "Favorite gift (40 * 1.5 = +60 EXP) must raise Hoshino EXP from 10 to 70")
	check(dlg_lbl != null and dlg_lbl.text.contains("Quà Yêu Thích"), "Favorite gift must show special favorite dialogue line")

	# 4. Bond Quest Gate Lv.5 unlocking + horizontal Roguelike card unlock + Save/Load roundtrip
	overlay.call(&"close_overlay")
	save_mgr.call(&"set_student_bond", "hoshino", 5, 600)
	check(building.open_student_interaction("hoshino") == true, "Re-opening Hoshino overlay after seeding Lv.5 must succeed")
	overlay.call(&"perform_talk")
	check(int(save_mgr.call(&"get_student_bond_level", "hoshino")) == 5, "While Bond Quest Lv.5 gate is locked, perform_talk must keep level at 5")

	var quest_res: Dictionary = overlay.call(&"unlock_bond_quest", 5)
	check(bool(quest_res.get("success", false)) == true, "unlock_bond_quest(5) must succeed at Bond Lv.5")
	check(bool(save_mgr.call(&"is_bond_gate_completed", "hoshino", 5)) == true, "SaveManager must record completed gate Lv.5")
	check(int(save_mgr.call(&"get_student_bond_level", "hoshino")) >= 6, "Completing gate Lv.5 with 600 banked EXP must level up Hoshino to >= Lv.6")
	check((save_mgr.get(&"unlocked_roguelike_cards") as Array).has("hoshino_iron_bastion"), "Completing Hoshino Bond Quest Lv.5 must unlock card 'hoshino_iron_bastion'")

	# 5. Direct 3D Close-Up Intimacy (NO SubViewport: hard lock, hide/restore menu on drag, headpat +25, cheek pinch, Dining Buff)
	check(bool(overlay.call(&"enter_intimacy_closeup")) == true, "enter_intimacy_closeup() must open MODE_INTERACT in 3D world")
	check(bool(overlay.get(&"is_closeup_active")) == true, "is_closeup_active must be true in MODE_INTERACT")
	check(building.sensei != null and bool(building.sensei.get(&"interaction_locked")) == true, "Entering direct 3D close-up must hard-lock Sensei movement")
	check(overlay.find_child("SubViewport", true, false) == null, "In-world MODE_INTERACT must NOT instantiate a separate SubViewport")
	var far_ret := overlay.find_child("FarReturnButton", true, false) as Control
	var gesture_pad := overlay.find_child("InWorldGesturePad", true, false) as Control
	var dropdown_panel := overlay.find_child("DropdownAnchorPanel", true, false) as Control
	var interact_box := overlay.find_child("InteractMenuBox", true, false) as Control
	var dlg_box := overlay.find_child("DialogueBox", true, false) as Control
	check(far_ret != null and far_ret.visible == true, "FarReturnButton must be visible in MODE_INTERACT")
	check(gesture_pad != null and gesture_pad.visible == true, "InWorldGesturePad must be visible in MODE_INTERACT")
	var im_inst: Node = overlay.call(&"get_intimacy_instance")
	check(im_inst != null and is_instance_valid(im_inst), "Close-Up mode must allocate logic IntimacyManager")

	# Holding LMB hides side dropdown while keeping DialogueBox visible; releasing LMB restores InteractMenuBox
	var mb_down := InputEventMouseButton.new()
	mb_down.button_index = MOUSE_BUTTON_LEFT
	mb_down.pressed = true
	mb_down.position = Vector2(560, 220)
	overlay.call(&"_on_gesture_pad_gui_input", mb_down)
	check(dropdown_panel != null and dropdown_panel.visible == false and dlg_box != null and dlg_box.visible == true, "Pressing LMB on InWorldGesturePad must hide side dropdown while keeping DialogueBox visible")
	var mb_up := InputEventMouseButton.new()
	mb_up.button_index = MOUSE_BUTTON_LEFT
	mb_up.pressed = false
	mb_up.position = Vector2(560, 220)
	overlay.call(&"_on_gesture_pad_gui_input", mb_up)
	check(dropdown_panel.visible == true and interact_box != null and interact_box.visible == true, "Releasing LMB must restore InteractMenuBox (Tặng quà / Mời ăn / Quay về)")

	var exp_before_pat: int = int(save_mgr.call(&"get_student_bond_exp", "hoshino"))
	var pat_completed: bool = false
	for step_idx in range(10):
		var delta_vec := Vector2(110.0, 0.0) if (step_idx % 2 == 0) else Vector2(-110.0, 0.0)
		var pat_res: Dictionary = overlay.call(&"perform_closeup_headpat_stroke", delta_vec)
		if bool(pat_res.get("completed", false)):
			pat_completed = true
			break
	check(pat_completed, "Alternating horizontal headpat strokes must complete a headpat cycle")
	check(int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == exp_before_pat + 25, "Completed headpat cycle must persist +25 Bond EXP")
	var weights: Dictionary = im_inst.get(&"blendshape_weights")
	check(float(weights.get("eye_smile", 0.0)) > 0.0 and float(weights.get("blush", 0.0)) > 0.0, "Headpat must drive eye_smile and blush weights > 0")

	var pinch_res: Dictionary = overlay.call(&"perform_closeup_cheek_pinch", Vector2(45.0, 4.0))
	check(bool(pinch_res.get("pinched", false)) == true, "Cheek pinch input must register positive pinch")
	weights = im_inst.get(&"blendshape_weights")
	check(float(weights.get("cheek_puff", 0.0)) > 0.0, "Cheek pinch must drive cheek_puff weight > 0")

	save_mgr.call(&"add_inventory_item", "parfait", 1)
	var feed_res: Dictionary = overlay.call(&"perform_closeup_feed", "parfait")
	check(bool(feed_res.get("success", false)) == true and bool(feed_res.get("favorite", false)) == true, "Feeding favorite food 'parfait' must succeed with favorite=true")
	check(int(save_mgr.call(&"get_inventory_item_qty", "parfait")) == 0, "Feeding food must consume 1 item from SaveManager.inventory")
	check(bool(save_mgr.call(&"has_active_dining_buff")) == true, "Feeding food in Close-Up must activate 1-run dining buff")
	var active_buff: Dictionary = save_mgr.call(&"get_dining_buff", "hoshino")
	check(float(active_buff.get("atk_mult", 1.0)) > 1.0 and float(active_buff.get("hp_mult", 1.0)) > 1.0, "Active dining buff must boost atk_mult and hp_mult above 1.0")

	overlay.call(&"exit_intimacy_closeup")
	check(bool(overlay.get(&"is_closeup_active")) == false, "exit_intimacy_closeup() must leave MODE_INTERACT")
	check(overlay.call(&"get_intimacy_instance") == null, "exit_intimacy_closeup() must immediately free IntimacyManager instance")

	# 6. Mở thông tin -> StudentRosterUI + 2-Way MomoTalk + Save/Load + Priority Office Invite
	overlay.call(&"_on_open_info_pressed")
	check(bool(overlay.get(&"is_open")) == false, "Opening Student Roster must close in-world dropdown")
	check(building.student_roster != null and bool(building.student_roster.get(&"is_open")) == true, "StudentRosterUI must open from 'Mở thông tin'")
	check(str(building.student_roster.get(&"selected_student_id")) == "hoshino", "StudentRosterUI must preselect student 'hoshino'")
	check(building.sensei != null and bool(building.sensei.get(&"interaction_locked")) == true, "StudentRosterUI open must hard-lock Sensei controls")
	var roster_stats := building.student_roster.find_child("CombatStatsLabel", true, false) as Label
	check(roster_stats != null and roster_stats.text.contains("2200"), "StudentRosterUI must display Hoshino combat stats (HP 2200)")

	check(bool(building.student_roster.call(&"select_skin", "tactical")) == true, "StudentRosterUI.select_skin('tactical') must succeed")
	check(str(save_mgr.call(&"get_student_skin", "hoshino")) == "tactical", "StudentRosterUI skin change must persist in SaveManager")
	if hoshino_npc != null:
		check(str(hoshino_npc.get(&"current_skin_id")) == "tactical", "StudentRosterUI skin change must update HubStudentNPC live")

	building.student_roster.call(&"_on_momotalk_pressed")
	check(bool(building.student_roster.get(&"is_open")) == false, "Opening MomoTalk from StudentRosterUI must close Roster")
	check(building.phone_os.is_open == true and building.phone_os.active_tab == "CONTACTS", "MomoTalk launch must open PhoneOS CONTACTS (MOMOTALK) tab")
	check(building.phone_os.find_child("MomoContactBtn_hoshino", true, false) != null, "MomoTalk tab must render MomoContactBtn_hoshino")
	var chat_msgs := building.phone_os.find_child("ChatMessagesBox", true, false) as VBoxContainer
	check(chat_msgs != null and chat_msgs.get_child_count() >= 1, "MomoTalk must render message bubbles for selected student")

	var exp_before_momo: int = int(save_mgr.call(&"get_student_bond_exp", "hoshino"))
	var momo_res: Dictionary = building.phone_os.call(&"send_momotalk_reply", "hoshino", "hoshino_momo_1", "r1")
	check(bool(momo_res.get("success", false)) == true and bool(momo_res.get("is_first", false)) == true, "First 2-way MomoTalk reply must succeed")
	check(int(momo_res.get("exp_gain", 0)) == 15, "First MomoTalk reply must grant +15 Bond EXP")
	check(int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == exp_before_momo + 15, "SaveManager must record MomoTalk Bond EXP gain")
	check(str(save_mgr.call(&"get_momotalk_reply", "hoshino", "hoshino_momo_1")) == "r1", "SaveManager must store MomoTalk reply history")

	var saved_state: Dictionary = save_mgr.call(&"serialize_game_state")
	save_mgr.set(&"momotalk_history", {})
	save_mgr.call(&"deserialize_game_state", saved_state)
	check(bool(save_mgr.call(&"is_bond_gate_completed", "hoshino", 5)) == true, "Save/Load roundtrip must preserve unlocked_bond_gates")
	check(str(save_mgr.call(&"get_student_skin", "hoshino")) == "tactical", "Save/Load roundtrip must preserve student_skins")
	check(str(save_mgr.call(&"get_momotalk_reply", "hoshino", "hoshino_momo_1")) == "r1", "Save/Load roundtrip must preserve momotalk_history")

	# Priority Office Invite respecting max_active_students cap
	settings_mgr.call(&"apply_max_active_students", 2)
	await process_frame
	var absent_sid: String = ""
	for cand_sid in catalog.get_all_student_ids():
		if building.get_visitor_npc(cand_sid) == null:
			absent_sid = cand_sid
			break
	check(not absent_sid.is_empty(), "With cap=2 out of 6 students, at least 1 student must be absent for MomoTalk invite test")
	building.phone_os.call(&"request_invite_student", absent_sid)
	await process_frame
	check(building.get_spawned_visitors().size() == 2, "Priority MomoTalk invite must keep visitor count capped at max_active_students=2")
	check(building.get_visitor_npc(absent_sid) != null, "Invited student '%s' must appear immediately in office visitors" % absent_sid)

	# Terminal <-> Roster return flow (MISSIONS -> Học sinh [U] -> BackToTerminalButton -> MISSIONS)
	building.phone_os.open_tab("MISSIONS")
	var open_roster_btn := building.phone_os.find_child("OpenRosterButton", true, false) as Button
	check(open_roster_btn != null, "PhoneOS must contain OpenRosterButton")
	if open_roster_btn != null:
		open_roster_btn.pressed.emit()
	check(building.student_roster != null and bool(building.student_roster.get(&"is_open")) == true, "OpenRosterButton must open StudentRosterMenu")
	check(building.phone_os.is_open == false, "OpenRosterButton must hide PhoneOS while viewing Roster")
	var back_term_btn := building.student_roster.find_child("BackToTerminalButton", true, false) as Button
	check(back_term_btn != null, "StudentRosterMenu must contain BackToTerminalButton")
	if back_term_btn != null:
		back_term_btn.pressed.emit()
	check(bool(building.student_roster.get(&"is_open")) == false, "BackToTerminalButton must close StudentRosterMenu")
	check(building.phone_os.is_open == true and building.phone_os.active_tab == "MISSIONS", "BackToTerminalButton must re-open PhoneOS on previous tab 'MISSIONS'")
	if building.phone_os.is_open:
		building.phone_os.toggle()

	# Smooth in-world camera exit blend (_step_inworld_camera_exit)
	var sensei_active_cam: Camera3D = building.sensei.get_active_camera() if building.sensei != null else null
	if inter_cam != null and sensei_active_cam != null:
		inter_cam.fov = 48.0
		building.sensei.set_cameras_current(false)
		inter_cam.current = true
		building.set(&"_cam_exit_start_xf", inter_cam.global_transform)
		building.set(&"_cam_exit_start_fov", 48.0)
		building.set(&"_cam_exit_elapsed", 0.0)
		building.set(&"_cam_exit_duration", 0.34)
		building.set(&"_is_exiting_inworld_cam", true)
		building.call(&"_step_inworld_camera_exit", 0.17)
		check(inter_cam.current == true and bool(building.get(&"_is_exiting_inworld_cam")) == true, "Midway through _step_inworld_camera_exit, InWorldInteractionCamera must remain active")
		check(absf(inter_cam.fov - 48.0) > 0.5 and absf(inter_cam.fov - sensei_active_cam.fov) > 0.5, "Midway FOV (%.2f) must smoothly interpolate between 48.0 and Sensei FOV (%.2f)" % [inter_cam.fov, sensei_active_cam.fov])
		building.call(&"_step_inworld_camera_exit", 0.20)
		check(inter_cam.current == false and bool(building.get(&"_is_exiting_inworld_cam")) == false, "Completing _step_inworld_camera_exit must release InWorldInteractionCamera")
		check(sensei_active_cam.current == true, "Completing _step_inworld_camera_exit must restore Sensei active camera")

	root.remove_child(building)
	building.free()
	building = null
	hoshino_npc = null
	overlay = null
	await process_frame

	# 7. Combat Integration: Dining Buff applied in CombatArenaController, consumed on finish, +15 Victory Bond EXP respecting gate
	var arena_packed := load("res://scenes/combat/combat_arena.tscn") as PackedScene
	if not check(arena_packed != null, "combat_arena.tscn must load cleanly"):
		return

	# 7a. Baseline run without dining buff
	save_mgr.call(&"consume_dining_buffs")
	save_mgr.call(&"set_student_bond", "hoshino", 1, 0)
	var arena_base := arena_packed.instantiate()
	root.add_child(arena_base)
	await process_frame
	var base_hoshino: Node = null
	for u in arena_base.squad_units:
		if u != null and u.unit_data != null and u.unit_data.id == "hoshino":
			base_hoshino = u
			break
	if not check(base_hoshino != null, "Baseline combat run must spawn Hoshino striker"):
		return
	var base_hp: int = int(base_hoshino.get(&"max_hp"))
	var base_atk: int = int(base_hoshino.get(&"atk"))
	var base_def: int = int(base_hoshino.get(&"def"))
	root.remove_child(arena_base)
	arena_base.free()
	arena_base = null
	base_hoshino = null
	await process_frame

	# 7b. Dining-buffed combat run + Victory Bond EXP award respecting Lv.5 gate
	var parfait_buff: Dictionary = catalog.get_food_combat_buff("parfait")
	save_mgr.call(&"set_dining_buff", "global", parfait_buff)
	save_mgr.call(&"set_student_bond", "hoshino", 1, 0)
	save_mgr.call(&"set_student_bond", "shiroko", 5, 550) # Locked at Lv.5 gate!

	var arena_buff := arena_packed.instantiate()
	root.add_child(arena_buff)
	await process_frame
	var buffed_hoshino: Node = null
	for u in arena_buff.squad_units:
		if u != null and u.unit_data != null and u.unit_data.id == "hoshino":
			buffed_hoshino = u
			break
	if not check(buffed_hoshino != null, "Buffed combat run must spawn Hoshino striker"):
		return
	check(int(buffed_hoshino.get(&"max_hp")) > base_hp, "Dining buff must increase Hoshino max_hp (%d -> %d)" % [base_hp, int(buffed_hoshino.get(&"max_hp"))])
	check(int(buffed_hoshino.get(&"atk")) > base_atk, "Dining buff must increase Hoshino atk (%d -> %d)" % [base_atk, int(buffed_hoshino.get(&"atk"))])
	check(int(buffed_hoshino.get(&"def")) > base_def, "Dining buff must increase Hoshino def (%d -> %d)" % [base_def, int(buffed_hoshino.get(&"def"))])

	arena_buff._finish_run(true)
	check(bool(save_mgr.call(&"has_active_dining_buff")) == false, "_finish_run(true) must consume 1-run dining buff")
	check(int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == 15, "Victory must award +15 Bond EXP to participating student Hoshino")
	check(int(save_mgr.call(&"get_student_bond_level", "shiroko")) == 5, "Victory Bond EXP must respect locked Bond Quest gate Lv.5 on Shiroko")

	var sum_lbl := arena_buff.result_panel.find_child("RewardSummaryLabel", true, false) as Label if arena_buff.result_panel != null else null
	check(sum_lbl != null and sum_lbl.text.contains("Dining Buff") and sum_lbl.text.contains("Thân mật"), "ResultPanel RewardSummaryLabel must show Dining Buff and Bond EXP awards")

	root.remove_child(arena_buff)
	arena_buff.free()
	arena_buff = null
	buffed_hoshino = null

	# 8. Restore autoloads & assert 0 orphan nodes
	settings_mgr.call(&"apply_max_active_students", orig_max_students)
	dcm.set(&"current_day", orig_day)
	dcm.set(&"current_hour", orig_hour)
	dcm.set(&"current_ap", orig_ap)
	dcm.set(&"max_ap", orig_max_ap)
	save_mgr.set(&"credits", orig_credits)
	save_mgr.set(&"bonds", orig_bonds)
	save_mgr.set(&"bonds_exp", orig_bonds_exp)
	save_mgr.set(&"inventory", orig_inv)
	save_mgr.set(&"unlocked_roguelike_cards", orig_cards)
	save_mgr.set(&"unlocked_skill_variants", orig_variants)
	save_mgr.set(&"completed_quests", orig_quests)
	save_mgr.set(&"quest_progress", orig_qprog)
	save_mgr.set(&"last_combat_summary", orig_summary)
	save_mgr.set(&"unlocked_bond_gates", orig_gates)
	save_mgr.set(&"student_skins", orig_skins)
	save_mgr.set(&"active_dining_buffs", orig_buffs)
	save_mgr.set(&"office_comfort_score", orig_comfort)
	save_mgr.set(&"claimed_overflow_gift_day", orig_overflow_day)
	save_mgr.set(&"momotalk_history", orig_momotalk)
	save_mgr.call(&"clear_invited_office_students")
	for raw_inv in orig_invited:
		save_mgr.call(&"invite_student_to_office", str(raw_inv))

	await process_frame
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "Zero orphan nodes must remain after Phase 3B end-to-end test (found %d)" % orphans)
	_completed = true
