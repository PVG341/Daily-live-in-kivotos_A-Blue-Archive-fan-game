# tests/test_phase5_student_schedule.gd
extends SceneTree

const ModLoaderScript := preload("res://scripts/core/ModLoader.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const StudentScheduleServiceScript := preload("res://scripts/hub/StudentScheduleService.gd")
const VisitorSpawnerScript := preload("res://scripts/hub/VisitorSpawner.gd")
const TempModRoot := "res://.test_tmp_sched_mods"

var _failed: bool = false
var _ran: bool = false

func check(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("FAIL: " + msg)
		_failed = true
		return false
	return true

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false

func _flush_frames(count: int = 2) -> void:
	for _i in range(count):
		await process_frame

func _cleanup_node(node: Node) -> void:
	if node != null and typeof(node) == TYPE_OBJECT and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()

func _write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()

func _rm_dir_recursive(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for fn in d.get_files():
		DirAccess.remove_absolute(dir_path.path_join(fn))
	for sd in d.get_directories():
		_rm_dir_recursive(dir_path.path_join(sd))
	DirAccess.remove_absolute(dir_path)

func _run_all() -> void:
	await _run_tests()
	_rm_dir_recursive(TempModRoot)
	await _flush_frames(2)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "Zero orphan nodes must remain after Sub-project 2 test suite (found %d)" % orphans)
	if _failed:
		quit(1)
		return
	print("PASS: test_phase5_student_schedule")
	quit(0)

func _run_tests() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var mod_loader: Node = root.get_node_or_null("ModLoader")
	var ztm: Node = root.get_node_or_null("ZoneTransitionManager")
	if not check(save_mgr != null and dcm != null and settings_mgr != null and mod_loader != null and ztm != null, "Required autoloads must exist"):
		return

	# Snapshot autoloads
	var orig_save_state: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	var orig_day: int = int(dcm.get(&"current_day"))
	var orig_hour: float = float(dcm.get(&"current_hour"))
	var orig_ap: int = int(dcm.get(&"current_ap"))
	var orig_max_ap: int = int(dcm.get(&"max_ap"))
	var orig_max_students: int = int(settings_mgr.get(&"max_active_students"))
	var orig_sync: bool = bool(ztm.get(&"force_sync_transition"))
	var orig_ml_root: String = str(mod_loader.get(&"mod_root_dir"))

	var catalog := StudentCatalogServiceScript.new()
	var sched: Variant = StudentScheduleServiceScript.new()
	var all_builtin: Array[String] = StudentCatalogServiceScript.BUILTIN_STUDENT_IDS

	# ------------------------------------------------------------------
	# 1. Single-location invariant across all 8 built-in students x 7 days x 4 sessions
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 202612)
	save_mgr.call(&"unlock_hub_student", "nonomi")
	save_mgr.call(&"unlock_hub_student", "ayane")
	var ctx_base: Dictionary = {"save_manager": save_mgr, "catalog": catalog, "mod_loader": null}

	for day in range(1, 8):
		for sess in ["MORNING", "AFTERNOON", "EVENING", "NIGHT"]:
			var office_res: Dictionary = sched.get_zone_students("SCHALE_OFFICE", day, sess, ctx_base)
			var bldg_res: Dictionary = sched.get_zone_students("schale_building", day, sess, ctx_base)
			var off_res: Dictionary = sched.get_zone_students("schale_office", day, sess, ctx_base)
			var aby_res: Dictionary = sched.get_zone_students("abydos_academy", day, sess, ctx_base)
			var off_list: Array = office_res.get("all_present", [])
			var aby_list: Array = aby_res.get("all_present", [])
			if not check(bldg_res.get("all_present", []) == off_list and off_res.get("all_present", []) == off_list, "schale_building and schale_office must share SCHALE_OFFICE presence on day %d %s" % [day, sess]):
				_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
				return
			if not check(not off_list.has("arona") and not off_list.has("plana") and not aby_list.has("arona") and not aby_list.has("plana"), "Mascots arona/plana must be excluded from office/zone schedule"):
				_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
				return
			for sid_off in off_list:
				if not check(not aby_list.has(sid_off), "Student '%s' appeared in BOTH SCHALE_OFFICE and abydos_academy on day %d %s" % [str(sid_off), day, sess]):
					_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
					return
			if sess == "NIGHT":
				if not check(off_list.is_empty(), "NIGHT session must have 0 background scheduled students at SCHALE_OFFICE"):
					_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
					return
			else:
				if not check(off_list.size() == 2, "Daytime session must schedule exact 2 students at SCHALE_OFFICE (got %d on day %d %s)" % [off_list.size(), day, sess]):
					_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
					return
			for sid in all_builtin:
				var loc: String = str(sched.get_student_location(sid, day, sess, ctx_base))
				var valid_loc: bool = loc == "SCHALE_OFFICE" or loc == "abydos_academy" or loc == "millennium_tower" or loc == "trinity_campus" or loc == "gehenna_district" or loc == "HOME_CAMPUS:TRINITY" or loc == "HOME_CAMPUS:MILLENNIUM"
				if not check(valid_loc, "Student '%s' must resolve to a single valid location, got '%s'" % [sid, loc]):
					_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
					return

	# ------------------------------------------------------------------
	# 2. Seed determinism across Save/Load, mid-week snapshot freeze, & legacy save fallback
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 774411)
	var w0_before: Array = sched.get_weekly_base_table(0, ctx_base)
	var saved_snap: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	save_mgr.call(&"reset_to_new_game")
	save_mgr.call(&"deserialize_game_state", saved_snap)
	var w0_after_load: Array = sched.get_weekly_base_table(0, ctx_base)
	if not check(w0_after_load == w0_before, "Weekly base table must stay 100% deterministic across Save/Load"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Unlock Nonomi & Ayane mid-week (Week 0 snapshot already frozen with 6 students)
	save_mgr.call(&"unlock_hub_student", "nonomi")
	save_mgr.call(&"unlock_hub_student", "ayane")
	var w0_midweek: Array = sched.get_weekly_base_table(0, ctx_base)
	if not check(w0_midweek == w0_before, "Mid-week student unlock must NOT scramble running Week 0 schedule snapshot"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	var w1_expanded: Array = sched.get_weekly_base_table(1, ctx_base)
	var w1_seen: Dictionary = {}
	for slot_arr in w1_expanded:
		for rs in slot_arr:
			w1_seen[str(rs)] = true
	if not check(w1_seen.has("nonomi") and w1_seen.has("ayane"), "Newly unlocked students must enter natural rotation in Week 1 without disturbing Week 0 snapshot"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Legacy save JSON fallback (Phase 4 / 5A save missing new fields)
	var legacy_save: Dictionary = {
		"day": 3,
		"hour": 14.5,
		"credits": 1200,
		"current_zone": "schale_building",
	}
	save_mgr.call(&"deserialize_game_state", legacy_save)
	if not check(
		int(save_mgr.get(&"schedule_seed")) == 10001
		and int(save_mgr.get(&"schedule_last_day")) == 3
		and str(save_mgr.get(&"schedule_last_tod")) == "AFTERNOON",
		"Legacy save without schedule fields must initialize safe defaults cleanly"
	):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# ------------------------------------------------------------------
	# 3. Anti-repeat consecutive weeks, small-pool fill & absent-Sensei fairness
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 551199)
	save_mgr.call(&"unlock_hub_student", "nonomi")
	save_mgr.call(&"unlock_hub_student", "ayane")
	# Mark 2 students as met in Week 0; Group A has 6 >= 4 unmet students -> met students skipped in Week 1
	save_mgr.set(&"office_met_last_week", {"hoshino": 0, "shiroko": 0})
	save_mgr.set(&"weekly_pool_snapshot", {})
	var w1_anti: Array = sched.get_weekly_base_table(1, ctx_base)
	var w1_has_met: bool = false
	for sl in w1_anti:
		if (sl as Array).has("hoshino") or (sl as Array).has("shiroko"):
			w1_has_met = true
			break
	if not check(not w1_has_met, "Week 1 must skip students met in Week 0 when Group A has >= 4 unmet students"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Small-pool edge case: 6 students, 4 met -> Group A has 2, Group B has 4 -> fills all 21 slots of size 2 cleanly
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 551199)
	save_mgr.set(&"office_met_last_week", {"hoshino": 0, "shiroko": 0, "serika": 0, "hanae": 0})
	var w1_small: Array = sched.get_weekly_base_table(1, ctx_base)
	var all_slots_filled: bool = w1_small.size() == 21
	for sl in w1_small:
		if (sl as Array).size() != 2:
			all_slots_filled = false
			break
	if not check(all_slots_filled, "Small pool where Group A < 4 must still fill 2 students per daytime slot using Group B"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Absent-Sensei fairness & missed_shift_notes (spending session outside Schale Office creates notes; voluntary RestSofa/curfew do not spam)
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 202612)
	dcm.set(&"current_day", 1)
	dcm.set(&"current_hour", 8.0)
	save_mgr.set(&"schedule_last_day", 1)
	save_mgr.set(&"schedule_last_tod", "MORNING")
	var abydos_packed := load("res://scenes/hub/zones/abydos_academy.tscn") as PackedScene
	var abydos := abydos_packed.instantiate()
	root.add_child(abydos)
	await _flush_frames(1)
	# Advance MORNING -> AFTERNOON while Sensei is in Abydos (MORNING never attended at SCHALE_OFFICE)
	dcm.call(&"advance_time", 5.0)
	await _flush_frames(1)
	var missed_notes: Array = save_mgr.get(&"missed_shift_notes") as Array
	if not check(missed_notes.size() == 2, "Missing a daytime shift while outside Office must create missed_shift_notes for scheduled students (got %d)" % missed_notes.size()):
		_cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	var met_cur_students: Array = (save_mgr.get(&"office_met_current_week") as Dictionary).get("students", [])
	if not check(met_cur_students.is_empty(), "Students whose shift Sensei missed must NOT be locked in office_met_current_week"):
		_cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Returning to Schale Office consumes unread missed_shift_notes once cleanly; RestSofa nap/sleep does not spam
	var bldg_packed := load("res://scenes/hub/zones/schale_building.tscn") as PackedScene
	var bldg_missed := bldg_packed.instantiate()
	root.add_child(bldg_missed)
	await _flush_frames(1)
	var unread_after_visit: Array = save_mgr.call(&"consume_unread_missed_shift_notes") as Array
	if not check(unread_after_visit.is_empty() and str(bldg_missed.get(&"last_missed_shift_notification")).contains("Lời nhắn để lại bàn làm việc"), "Entering Schale Office must consume missed_shift_notes and emit desk digest notification"):
		_cleanup_node(bldg_missed); _cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	_cleanup_node(bldg_missed)
	(save_mgr.get(&"missed_shift_notes") as Array).clear()
	save_mgr.set(&"office_attended_sessions", {"day": 1, "sessions": []})
	# Voluntary nap via Abydos RestSofa while unattended -> must NOT generate missed_shift_notes
	abydos.call(&"_on_rest_nap_requested", 6.0)
	await _flush_frames(1)
	if not check((save_mgr.get(&"missed_shift_notes") as Array).is_empty(), "Voluntary RestSofa nap must NOT spam missed_shift_notes (found %d)" % (save_mgr.get(&"missed_shift_notes") as Array).size()):
		_cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	# 3AM forced sleep curfew must NOT spam missed_shift_notes either
	dcm.call(&"advance_time", 12.0)
	await _flush_frames(1)
	if not check((save_mgr.get(&"missed_shift_notes") as Array).is_empty(), "3AM curfew forced sleep must NOT spam missed_shift_notes"):
		_cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	_cleanup_node(abydos)
	await _flush_frames(1)

	# ------------------------------------------------------------------
	# 4. ModLoader schedule/*.json + students/*.json + VisitorSpawner.apply_schedule_cap priority
	# ------------------------------------------------------------------
	_rm_dir_recursive(TempModRoot)
	var mroot: String = TempModRoot.path_join("sched_test_mod")
	_write_text(mroot.path_join("mod_info.json"), '{"id":"sched_test_mod","name":"Schedule Test Mod","version":"1.0.0"}')
	_write_text(mroot.path_join("students/alice_freq.json"), '{"id":"alice_freq","student_name":"AliceFreq","school":"MILLENNIUM","frequent_office_visitor":true,"frequent_sessions":["MORNING","EVENING"]}')
	_write_text(mroot.path_join("schedule/office_rules.json"), '{"frequent_visitors":[{"student_id":"hoshino","sessions":["MORNING","AFTERNOON","EVENING"]},{"sessions":["MORNING"]}],"schedule_events":[{"event_id":"ev_serika_audit","student_id":"serika","target_location":"SCHALE_OFFICE","start_day":2,"end_day":4,"sessions":["MORNING"]},{"student_id":"shiroko","start_day":-5}]}')
	_write_text(mroot.path_join("schedule/broken.json"), '{not_valid_json')

	var local_ml: Node = ModLoaderScript.new()
	local_ml.set(&"mod_root_dir", TempModRoot)
	local_ml.call(&"scan_and_load_mods")
	var ml_errors: Array = local_ml.call(&"get_mod_errors") as Array
	var ml_rules: Array = local_ml.call(&"get_loaded_schedule_rules") as Array
	if not check(ml_errors.size() >= 3 and ml_rules.size() == 2, "ModLoader must parse valid schedule/*.json rules (got %d) while logging malformed JSON/entries (got %d errors)" % [ml_rules.size(), ml_errors.size()]):
		_cleanup_node(local_ml)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 334455)
	var ctx_mod: Dictionary = {"save_manager": save_mgr, "catalog": catalog, "mod_loader": local_ml}
	var w0_mod: Array = sched.get_weekly_base_table(0, ctx_mod)
	var hoshino_in_rotating: bool = false
	for sl in w0_mod:
		if (sl as Array).has("hoshino"):
			hoshino_in_rotating = true
			break
	var d3_office: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 3, "MORNING", ctx_mod)
	var d3_aby: Dictionary = sched.get_zone_students("abydos_academy", 3, "MORNING", ctx_mod)
	if not check(
		not hoshino_in_rotating
		and (d3_office.get("frequent", []) as Array).has("hoshino")
		and (d3_office.get("frequent", []) as Array).has("alice_freq")
		and (d3_office.get("event_locked", []) as Array).has("serika")
		and not (d3_aby.get("all_present", []) as Array).has("serika")
		and not (d3_aby.get("all_present", []) as Array).has("hoshino"),
		"3-layer mod overrides must exclude all-daytime frequent from rotating pool and pull frequent/event students from Abydos"
	):
		_cleanup_node(local_ml)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	var spawner := VisitorSpawnerScript.new()
	spawner.max_active_students = 3
	var cap_res: Dictionary = spawner.apply_schedule_cap({
		"invited_arrived": ["ayane"],
		"event_locked": ["serika"],
		"frequent": ["hoshino", "alice_freq"],
		"scheduled": ["hanae", "hibiki"],
	})
	if not check(
		cap_res.get("active_spawns", []) == ["ayane", "serika", "hoshino"]
		and cap_res.get("overflow_queue", []) == ["alice_freq", "hanae", "hibiki"]
		and is_equal_approx(float(cap_res.get("bonus_gift_multiplier", 0.0)), 1.0),
		"VisitorSpawner.apply_schedule_cap must prioritize invited_arrived > event_locked > frequent > scheduled"
	):
		_cleanup_node(local_ml)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	_cleanup_node(local_ml)

	# ------------------------------------------------------------------
	# 5. MomoTalk 2/day limit, 10s countdown pause/save/load/arrival, Abydos departure & PhoneOS UI
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 202612)
	dcm.set(&"current_day", 1)
	dcm.set(&"current_hour", 8.0)
	settings_mgr.call(&"apply_max_active_students", 8)

	var abydos2 := abydos_packed.instantiate()
	root.add_child(abydos2)
	await _flush_frames(2)

	var target_sid: String = ""
	for cand in abydos2.get_spawned_visitors():
		target_sid = str(cand.get(&"student_id"))
		if not target_sid.is_empty():
			break
	if not check(not target_sid.is_empty(), "Abydos must have at least 1 spawned student to test cross-zone invite"):
		_cleanup_node(abydos2)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Check PhoneOS CONTACTS UI schedule summary, invite counter & PhoneFrame locked size
	abydos2.phone_os.open_tab("CONTACTS")
	abydos2.phone_os.select_momotalk_student(target_sid)
	await _flush_frames(2)
	var pframe := abydos2.phone_os.find_child("PhoneFrame", true, false) as Control
	var cpanel := abydos2.phone_os.find_child("ContactsPanel", true, false) as Control
	var tsched_lbl := abydos2.phone_os.find_child("TodayScheduleLabel", true, false) as Label
	var dinv_lbl := abydos2.phone_os.find_child("DailyInvitesLabel", true, false) as Label
	var inv_btn := abydos2.phone_os.find_child("InviteOfficeButton", true, false) as Button
	if not check(
		tsched_lbl != null and tsched_lbl.text.contains("Lịch trực hôm nay")
		and dinv_lbl != null and dinv_lbl.text.contains("2/2")
		and inv_btn != null and not inv_btn.disabled and inv_btn.text == "Mời ghé Văn phòng"
		and cpanel != null and cpanel.get_combined_minimum_size().x <= 940.0
		and pframe != null and pframe.size.x <= 985.0 and pframe.size.y <= 595.0,
		"PhoneOS CONTACTS must display TodayScheduleLabel, 2/2 invites, and keep PhoneFrame <= (985, 595)"
	):
		_cleanup_node(abydos2)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Submit 1st invite while Sensei is in Abydos -> student immediately leaves Abydos and is EN_ROUTE (10s)
	abydos2.phone_os.request_invite_student(target_sid)
	await _flush_frames(1)
	if not check(
		abydos2.get_visitor_npc(target_sid) == null
		and str(sched.get_student_location(target_sid, 1, "MORNING", ctx_base)) == "EN_ROUTE:SCHALE_OFFICE"
		and int(save_mgr.call(&"get_remaining_daily_invites", 1)) == 1
		and dinv_lbl.text.contains("1/2")
		and inv_btn.disabled and inv_btn.text.begins_with("Đang tới"),
		"Invited EN_ROUTE student must vanish immediately from Abydos and disable InviteOfficeButton as 'Đang tới'"
	):
		_cleanup_node(abydos2)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	# Duplicate invite while EN_ROUTE must not consume 2nd invite
	abydos2.phone_os.request_invite_student(target_sid)
	if not check(int(save_mgr.call(&"get_remaining_daily_invites", 1)) == 1, "Re-inviting EN_ROUTE student must be ignored without spending daily invite"):
		_cleanup_node(abydos2)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	_cleanup_node(abydos2)
	await _flush_frames(1)

	# Enter Schale Office -> EN_ROUTE student not spawned yet; modal pauses countdown; Save/Load preserves remaining_seconds
	var bldg := bldg_packed.instantiate()
	root.add_child(bldg)
	await _flush_frames(1)
	if not check(bldg.get_visitor_npc(target_sid) == null, "EN_ROUTE student must not spawn at Office before 10s finishes"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	bldg.open_student_roster("")
	var rem_before_pause: float = float((save_mgr.get(&"pending_office_invites") as Array)[0].get("remaining_seconds", -1.0))
	bldg.step_invite_timers(4.0)
	var rem_paused: float = float((save_mgr.get(&"pending_office_invites") as Array)[0].get("remaining_seconds", -1.0))
	if not check(rem_before_pause > 8.0 and is_equal_approx(rem_paused, rem_before_pause), "10s countdown must freeze when _is_blocking_modal_open() == true (before=%.2f, after=%.2f)" % [rem_before_pause, rem_paused]):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	bldg.student_roster.call(&"close_roster")

	bldg.step_invite_timers(4.0)
	var rem_expected_saved: float = float((save_mgr.get(&"pending_office_invites") as Array)[0].get("remaining_seconds", -1.0))
	var mid_snap: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	save_mgr.call(&"reset_to_new_game")
	save_mgr.call(&"deserialize_game_state", mid_snap)
	var rem_loaded: float = float((save_mgr.get(&"pending_office_invites") as Array)[0].get("remaining_seconds", -1.0))
	if not check(is_equal_approx(rem_loaded, rem_paused - 4.0) and is_equal_approx(rem_loaded, rem_expected_saved), "Save/Load must preserve remaining_seconds after 4s step (expected=%.2f, loaded=%.2f)" % [rem_expected_saved, rem_loaded]):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	bldg.step_invite_timers(rem_loaded + 0.1)
	await _flush_frames(1)
	if not check(bldg.get_visitor_npc(target_sid) != null and not str(bldg.last_shift_notification).is_empty(), "Finishing 10s countdown must spawn invited student at Office and trigger arrival notice"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Use 2nd invite & verify 3rd is blocked until next day
	var second_sid: String = ""
	var third_sid: String = ""
	for sid_c in all_builtin:
		if bldg.get_visitor_npc(sid_c) == null:
			if second_sid.is_empty():
				second_sid = sid_c
			elif third_sid.is_empty():
				third_sid = sid_c
				break
	if not check(not second_sid.is_empty() and not third_sid.is_empty(), "Need 2 non-office students to verify 2/day limit"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	bldg.phone_os.request_invite_student(second_sid)
	bldg.phone_os.select_momotalk_student(third_sid)
	await _flush_frames(1)
	var inv_btn_limit := bldg.phone_os.find_child("InviteOfficeButton", true, false) as Button
	bldg.phone_os.request_invite_student(third_sid)
	if not check(
		(save_mgr.get(&"pending_office_invites") as Array).size() == 2
		and inv_btn_limit != null and inv_btn_limit.disabled and inv_btn_limit.text == "Hết lượt mời hôm nay",
		"3rd MomoTalk invite in same day must be rejected and disable InviteOfficeButton as 'Hết lượt mời hôm nay'"
	):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# ------------------------------------------------------------------
	# 6. Live shift swaps (MORNING -> AFTERNOON -> EVENING -> NIGHT) & deferred dialogue swap
	# ------------------------------------------------------------------
	bldg.last_shift_notification = ""
	dcm.call(&"advance_time", 5.0) # MORNING -> AFTERNOON
	await _flush_frames(1)
	var after_msg: String = bldg.last_shift_notification
	var afternoon_ids: Array = bldg.call(&"_get_active_visitor_ids")
	if not check(afternoon_ids.size() == 2 and after_msg.contains("Hết ca:") and after_msg.contains("đã ra về"), "Session change must swap 3D visitors and set HUD notification naming departed student(s): '%s'" % after_msg):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# While dialogue is open, shift swap defers cleanly until closed
	var talk_sid: String = str(afternoon_ids[0])
	var talk_npc: Node = bldg.get_visitor_npc(talk_sid)
	if talk_npc != null and bldg.sensei != null:
		bldg.sensei.global_position = (talk_npc as Node3D).global_position + Vector3(0.0, 0.0, 1.5)
	bldg.open_student_interaction(talk_sid)
	dcm.call(&"advance_time", 6.0) # AFTERNOON -> EVENING
	await _flush_frames(1)
	if not check(bool(bldg.get(&"_pending_shift_refresh")) == true and bldg.get_visitor_npc(talk_sid) != null, "Shift change while dialogue open must defer NPC swap without freeing active speaker"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return
	bldg.interaction_overlay.call(&"close_overlay")
	await _flush_frames(1)
	var evening_ids: Array = bldg.call(&"_get_active_visitor_ids")
	if not check(bool(bldg.get(&"_pending_shift_refresh")) == false and evening_ids.size() == 2 and evening_ids != afternoon_ids, "Closing dialogue must execute deferred EVENING shift swap immediately"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# EVENING -> NIGHT leaves 0 office students and sets farewell shift notice
	dcm.call(&"advance_time", 4.0) # ~23:00 NIGHT
	await _flush_frames(1)
	if not check(bldg.get_spawned_visitors().is_empty() and str(bldg.last_shift_notification).contains("Hết ca:"), "NIGHT shift must despawn rotating visitors (0) and emit departure notification"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# Next morning resets daily invite quota back to 2/2
	dcm.call(&"advance_day")
	await _flush_frames(1)
	if not check(int(save_mgr.call(&"get_remaining_daily_invites", int(dcm.get(&"current_day")))) == 2, "Advancing to next day must reset remaining daily invites back to 2"):
		_cleanup_node(bldg)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	_cleanup_node(bldg)

	# ------------------------------------------------------------------
	# 7. Academy-perspective shift notifications in abydos_academy.tscn
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"schedule_seed", 202612)
	dcm.set(&"current_day", 1)
	dcm.set(&"current_hour", 8.0) # Day 1 MORNING
	settings_mgr.call(&"apply_max_active_students", 8)
	save_mgr.call(&"add_schedule_event", {"event_id": "s7_m_hoshino", "student_id": "hoshino", "target_location": "SCHALE_OFFICE", "start_day": 1, "end_day": 1, "sessions": ["MORNING"]})
	for aby_s in ["shiroko", "serika", "nonomi", "ayane"]:
		save_mgr.call(&"add_schedule_event", {"event_id": "s7_m_%s" % aby_s, "student_id": aby_s, "target_location": "abydos_academy", "start_day": 1, "end_day": 1, "sessions": ["MORNING"]})
	for aby_s in ["hoshino", "shiroko", "serika", "nonomi", "ayane"]:
		save_mgr.call(&"add_schedule_event", {"event_id": "s7_a_%s" % aby_s, "student_id": aby_s, "target_location": "abydos_academy", "start_day": 1, "end_day": 1, "sessions": ["AFTERNOON"]})
	save_mgr.call(&"add_schedule_event", {"event_id": "s7_e_shiroko", "student_id": "shiroko", "target_location": "SCHALE_OFFICE", "start_day": 1, "end_day": 1, "sessions": ["EVENING"]})
	for aby_s in ["hoshino", "serika", "nonomi", "ayane"]:
		save_mgr.call(&"add_schedule_event", {"event_id": "s7_e_%s" % aby_s, "student_id": aby_s, "target_location": "abydos_academy", "start_day": 1, "end_day": 1, "sessions": ["EVENING"]})
	save_mgr.call(&"add_schedule_event", {"event_id": "s7_d2_serika", "student_id": "serika", "target_location": "SCHALE_OFFICE", "start_day": 2, "end_day": 2, "sessions": ["MORNING"]})
	for aby_s in ["hoshino", "shiroko", "nonomi", "ayane"]:
		save_mgr.call(&"add_schedule_event", {"event_id": "s7_d2_%s" % aby_s, "student_id": aby_s, "target_location": "abydos_academy", "start_day": 2, "end_day": 2, "sessions": ["MORNING"]})

	var abydos3 := abydos_packed.instantiate()
	root.add_child(abydos3)
	await _flush_frames(1)

	# 7a. Pure return: Hoshino returns from Schale -> Abydos
	abydos3.last_shift_notification = ""
	dcm.call(&"advance_time", 5.0) # MORNING -> AFTERNOON
	await _flush_frames(1)
	var ret_msg: String = str(abydos3.last_shift_notification)
	if not check(ret_msg.contains("Hoshino") and ret_msg.contains("trở về trường") and not ret_msg.contains("tới trực Văn phòng"), "Abydos return notification must state returning from Schale to school, got: '%s'" % ret_msg):
		save_mgr.call(&"clear_schedule_events")
		_cleanup_node(abydos3)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# 7b. Pure departure: Shiroko leaves Abydos -> Schale EVENING shift
	abydos3.last_shift_notification = ""
	dcm.call(&"advance_time", 6.0) # AFTERNOON -> EVENING
	await _flush_frames(1)
	var dep_msg: String = str(abydos3.last_shift_notification)
	if not check(dep_msg.contains("Shiroko") and dep_msg.contains("rời trường lên Văn phòng Schale") and not dep_msg.contains("kết thúc ca trực"), "Abydos departure notification must state leaving school for Schale, got: '%s'" % dep_msg):
		save_mgr.call(&"clear_schedule_events")
		_cleanup_node(abydos3)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# 7c. Bidirectional swap: Shiroko returns to Abydos & Serika leaves for Schale Day 2 MORNING
	abydos3.last_shift_notification = ""
	dcm.call(&"advance_day")
	await _flush_frames(1)
	var swap_msg: String = str(abydos3.last_shift_notification)
	if not check(
		swap_msg.contains("Shiroko") and swap_msg.contains("trở về trường")
		and swap_msg.contains("Serika") and swap_msg.contains("rời trường lên Văn phòng Schale")
		and not swap_msg.contains("kết thúc ca trực"),
		"Abydos bidirectional shift notice must clarify both return and Schale departure, got: '%s'" % swap_msg
	):
		save_mgr.call(&"clear_schedule_events")
		_cleanup_node(abydos3)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	# 7d. Cross-zone MomoTalk invite from Abydos emits clear academy-side departure toast
	abydos3.last_shift_notification = ""
	abydos3.phone_os.request_invite_student("nonomi")
	await _flush_frames(1)
	var inv_dep_msg: String = str(abydos3.last_shift_notification)
	if not check(inv_dep_msg.contains("Nonomi") and inv_dep_msg.contains("rời trường tới Văn phòng Schale") and not inv_dep_msg.contains("kết thúc ca trực"), "Academy MomoTalk invite departure notice must use academy-side wording, got: '%s'" % inv_dep_msg):
		save_mgr.call(&"clear_schedule_events")
		_cleanup_node(abydos3)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)
		return

	save_mgr.call(&"clear_schedule_events")
	_cleanup_node(abydos3)
	_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_save_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_sync, orig_ml_root)

func _restore_autoloads(
	save_mgr: Node,
	dcm: Node,
	settings_mgr: Node,
	mod_loader: Node,
	ztm: Node,
	orig_save_state: Dictionary,
	orig_day: int,
	orig_hour: float,
	orig_ap: int,
	orig_max_ap: int,
	orig_max_students: int,
	orig_sync: bool,
	orig_ml_root: String
) -> void:
	if save_mgr != null:
		save_mgr.call(&"deserialize_game_state", orig_save_state)
	if dcm != null:
		dcm.set(&"current_day", orig_day)
		dcm.set(&"current_hour", orig_hour)
		dcm.set(&"current_ap", orig_ap)
		dcm.set(&"max_ap", orig_max_ap)
	if settings_mgr != null:
		settings_mgr.call(&"apply_max_active_students", orig_max_students)
	if ztm != null:
		ztm.set(&"force_sync_transition", orig_sync)
	if mod_loader != null:
		mod_loader.set(&"mod_root_dir", orig_ml_root)
		mod_loader.call(&"scan_and_load_mods")
