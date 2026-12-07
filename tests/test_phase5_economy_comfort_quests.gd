# tests/test_phase5_economy_comfort_quests.gd
extends SceneTree

const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")
const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const ModLoaderScript := preload("res://scripts/core/ModLoader.gd")

const TEMP_MOD_ROOT: String = "res://saves/_tmp_phase5_sub3_mods"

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
	_rm_dir_recursive(TEMP_MOD_ROOT)
	if _failed or not _completed:
		quit(1)
		return
	print("PASS: test_phase5_economy_comfort_quests")
	quit(0)

func _flush_frames(count: int = 2) -> void:
	for _i in range(count):
		await process_frame

func _cleanup_node(node: Node) -> void:
	if node != null and typeof(node) == TYPE_OBJECT and is_instance_valid(node):
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()

func _write_text(abs_or_res_path: String, text: String) -> void:
	var gpath: String = ProjectSettings.globalize_path(abs_or_res_path) if abs_or_res_path.begins_with("res://") or abs_or_res_path.begins_with("user://") else abs_or_res_path
	var dir_path: String = gpath.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var f := FileAccess.open(gpath, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()

func _rm_dir_recursive(abs_or_res_path: String) -> void:
	var gpath: String = ProjectSettings.globalize_path(abs_or_res_path) if abs_or_res_path.begins_with("res://") or abs_or_res_path.begins_with("user://") else abs_or_res_path
	if not DirAccess.dir_exists_absolute(gpath):
		return
	var d := DirAccess.open(gpath)
	if d == null:
		return
	for sub in d.get_directories():
		_rm_dir_recursive(gpath.path_join(sub))
	for f in d.get_files():
		DirAccess.remove_absolute(gpath.path_join(f))
	DirAccess.remove_absolute(gpath)

func _restore_autoloads(
	save_mgr: Node,
	dcm: Node,
	settings_mgr: Node,
	mod_loader: Node,
	orig_saved_state: Dictionary,
	orig_day: int,
	orig_hour: float,
	orig_ap: int,
	orig_max_ap: int,
	orig_max_students: int,
	orig_ml_root: String
) -> void:
	_rm_dir_recursive(TEMP_MOD_ROOT)
	if mod_loader != null and typeof(mod_loader) == TYPE_OBJECT and is_instance_valid(mod_loader):
		mod_loader.set(&"mod_root_dir", orig_ml_root)
		mod_loader.call(&"scan_and_load_mods")
	if save_mgr != null:
		save_mgr.call(&"deserialize_game_state", orig_saved_state)
	if dcm != null:
		dcm.set(&"current_day", orig_day)
		dcm.set(&"current_hour", orig_hour)
		dcm.set(&"current_ap", orig_ap)
		dcm.set(&"max_ap", orig_max_ap)
	if settings_mgr != null:
		settings_mgr.call(&"apply_max_active_students", orig_max_students)

func _run_tests() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var mod_loader: Node = root.get_node_or_null("ModLoader")
	if not check(save_mgr != null and dcm != null and settings_mgr != null and mod_loader != null, "Required autoloads must be present"):
		return

	var orig_saved_state: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	var orig_day: int = int(dcm.get(&"current_day"))
	var orig_hour: float = float(dcm.get(&"current_hour"))
	var orig_ap: int = int(dcm.get(&"current_ap"))
	var orig_max_ap: int = int(dcm.get(&"max_ap"))
	var orig_max_students: int = int(settings_mgr.get(&"max_active_students"))
	var orig_ml_root: String = str(mod_loader.get(&"mod_root_dir"))

	var econ: Variant = EconomyComfortServiceScript.new()
	var qsvc: Variant = ZoneQuestServiceScript.new()
	var hub_cat: Variant = HubCatalogServiceScript.new()
	var st_cat: Variant = StudentCatalogServiceScript.new()

	# Isolate ModLoader to empty temp root for deterministic baseline
	_rm_dir_recursive(TEMP_MOD_ROOT)
	mod_loader.set(&"mod_root_dir", ProjectSettings.globalize_path(TEMP_MOD_ROOT))
	mod_loader.call(&"scan_and_load_mods")

	# ------------------------------------------------------------------
	# 1. Capped Comfort Multipliers & Unified award_bond_exp() Routing
	# ------------------------------------------------------------------
	if not check(
		is_equal_approx(float(EconomyComfortServiceScript.get_work_credits_multiplier(500)), 1.0)
		and is_equal_approx(float(EconomyComfortServiceScript.get_bond_exp_multiplier(500)), 1.0)
		and is_equal_approx(float(EconomyComfortServiceScript.get_work_credits_multiplier(1250)), 1.25)
		and is_equal_approx(float(EconomyComfortServiceScript.get_bond_exp_multiplier(1250)), 1.125)
		and is_equal_approx(float(EconomyComfortServiceScript.get_work_credits_multiplier(2000)), 1.50)
		and is_equal_approx(float(EconomyComfortServiceScript.get_bond_exp_multiplier(2000)), 1.25)
		and is_equal_approx(float(EconomyComfortServiceScript.get_work_credits_multiplier(5000)), 1.50)
		and is_equal_approx(float(EconomyComfortServiceScript.get_bond_exp_multiplier(5000)), 1.25),
		"Comfort multipliers must scale smoothly 500..2000 and cap strictly at Work 1.50x / Bond 1.25x"
	):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"office_comfort_score", 2000)

	# Office Hub interaction sources get 1.25x only when is_office_zone == true
	save_mgr.call(&"set_student_bond", "hoshino", 1, 0)
	var b_talk_off: Dictionary = econ.call(&"award_bond_exp", "hoshino", 10, "HUB_TALK", {"save_manager": save_mgr, "is_office_zone": true}) as Dictionary
	var b_head_off: Dictionary = econ.call(&"award_bond_exp", "hoshino", 25, "HUB_HEADPAT", {"save_manager": save_mgr, "is_office_zone": true}) as Dictionary
	var b_momo: Dictionary = econ.call(&"award_bond_exp", "hoshino", 15, "HUB_MOMOTALK", {"save_manager": save_mgr, "is_office_zone": false}) as Dictionary
	var b_talk_aby: Dictionary = econ.call(&"award_bond_exp", "shiroko", 10, "HUB_TALK", {"save_manager": save_mgr, "is_office_zone": false}) as Dictionary
	var b_combat: Dictionary = econ.call(&"award_bond_exp", "shiroko", 15, "COMBAT_CLEAR", {"save_manager": save_mgr, "is_office_zone": true}) as Dictionary
	var b_quest: Dictionary = econ.call(&"award_bond_exp", "ayane", 20, "ZONE_QUEST", {"save_manager": save_mgr, "is_office_zone": true}) as Dictionary
	if not check(
		int(b_talk_off.get("awarded_exp", 0)) == 13
		and int(b_head_off.get("awarded_exp", 0)) == 31
		and int(b_momo.get("awarded_exp", 0)) == 19
		and int(b_talk_aby.get("awarded_exp", 0)) == 10
		and int(b_combat.get("awarded_exp", 0)) == 15
		and int(b_quest.get("awarded_exp", 0)) == 20,
		"award_bond_exp must scale HUB_TALK/HEADPAT in office (13, 31) and HUB_MOMOTALK (19), keeping outside-office talk (10), COMBAT_CLEAR (15) & ZONE_QUEST (20) at 1.0x"
	):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Gate lock check
	save_mgr.call(&"set_student_bond", "serika", 5, 550)
	var b_locked: Dictionary = econ.call(&"award_bond_exp", "serika", 40, "HUB_GIFT", {"save_manager": save_mgr, "is_office_zone": true}) as Dictionary
	if not check(bool(b_locked.get("locked_by_gate", false)) and int(b_locked.get("awarded_exp", -1)) == 0, "award_bond_exp must respect Bond Lv.5 gate lock"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Live UI Bond routing: PhoneOS MomoTalk + StudentInteractionOverlay (office vs abydos) + CombatArenaController
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"office_comfort_score", 2000)
	save_mgr.call(&"set_student_bond", "hoshino", 1, 0)
	save_mgr.call(&"set_student_bond", "nonomi", 1, 0)

	var phone_packed := load("res://scenes/ui/phone_os.tscn") as PackedScene
	var phone_inst := phone_packed.instantiate() as Control
	root.add_child(phone_inst)
	var momo_res: Dictionary = phone_inst.call(&"send_momotalk_reply", "hoshino", "hoshino_momo_1", "r1") as Dictionary
	if not check(bool(momo_res.get("success", false)) and int(momo_res.get("exp_gain", 0)) == 19, "PhoneOS send_momotalk_reply at Comfort 2000 must award +19 Bond EXP (15 * 1.25)"):
		_cleanup_node(phone_inst)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	_cleanup_node(phone_inst)

	var st_ov_packed := load("res://scenes/ui/student_interaction_overlay.tscn") as PackedScene
	var st_ov := st_ov_packed.instantiate() as Control
	root.add_child(st_ov)
	st_ov.set(&"is_office_zone_override", true)
	st_ov.call(&"open_for_student", "hoshino", null, null)
	var talk_off_line: String = str(st_ov.call(&"perform_talk"))
	if not check(talk_off_line.contains("+13 Bond EXP") and int(save_mgr.call(&"get_student_bond_exp", "hoshino")) == 32, "StudentInteractionOverlay in office at Comfort 2000 must award +13 EXP on talk (19+13=32)"):
		_cleanup_node(st_ov)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	st_ov.call(&"close_overlay")

	st_ov.set(&"is_office_zone_override", false)
	st_ov.call(&"open_for_student", "nonomi", null, null)
	var talk_aby_line: String = str(st_ov.call(&"perform_talk"))
	if not check(talk_aby_line.contains("+10 Bond EXP") and int(save_mgr.call(&"get_student_bond_exp", "nonomi")) == 10, "StudentInteractionOverlay outside office (is_office_zone=false) must award 1.0x (+10 EXP) even at Comfort 2000"):
		_cleanup_node(st_ov)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	st_ov.call(&"close_overlay")
	_cleanup_node(st_ov)

	# ------------------------------------------------------------------
	# 2. Sensei Desk Work (WorkDeskStation, SenseiWorkOverlay), Weekly Quota, Penalty & Mod Enforcer
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")
	save_mgr.set(&"credits", 0)
	save_mgr.set(&"office_comfort_score", 500)
	settings_mgr.call(&"apply_max_active_students", 2)

	var building_packed := load("res://scenes/hub/zones/schale_building.tscn") as PackedScene
	var office_packed := load("res://scenes/hub/zones/schale_office.tscn") as PackedScene
	var building := building_packed.instantiate()
	root.add_child(building)
	await _flush_frames(2)

	var wd_b := building.get(&"work_desk_station") as Node3D
	var mt_b := building.get(&"mission_terminal") as Node3D
	var coffee_b := building.find_child("CoffeeItem", true, false) as Node3D
	var light_b := building.find_child("DeskLight", true, false) as Node3D
	if not check(
		wd_b != null and mt_b != null
		and wd_b.global_position.distance_to(mt_b.global_position) >= 0.45
		and (coffee_b == null or wd_b.global_position.distance_to(coffee_b.global_position) >= 0.45)
		and (light_b == null or wd_b.global_position.distance_to(light_b.global_position) >= 0.45),
		"WorkDeskStation in schale_building.tscn must exist on SenseiDesk and not overlap MissionTerminal, CoffeeItem, or DeskLight"
	):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Verify schale_office.tscn also gets non-overlapping WorkDeskStation
	var office_only := office_packed.instantiate()
	root.add_child(office_only)
	await _flush_frames(1)
	var wd_o := office_only.get(&"work_desk_station") as Node3D
	var mt_o := office_only.get(&"mission_terminal") as Node3D
	var item_o := office_only.find_child("ItemTest", true, false) as Node3D
	if not check(
		wd_o != null and mt_o != null
		and wd_o.global_position.distance_to(mt_o.global_position) >= 0.45
		and (item_o == null or wd_o.global_position.distance_to(item_o.global_position) >= 0.45),
		"WorkDeskStation in schale_office.tscn must exist on SenseiDesk without overlapping MissionTerminal or ItemTest"
	):
		_cleanup_node(office_only)
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	_cleanup_node(office_only)

	# Interact with WorkDeskStation -> opens SenseiWorkOverlay & perform shifts (0 materials!)
	wd_b.call(&"interact")
	var work_ov := building.get(&"sensei_work_overlay") as Control
	if not check(work_ov != null and bool(work_ov.get(&"is_open")), "Interacting with WorkDeskStation must open SenseiWorkOverlay"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	var inv_snap_before: Array = (save_mgr.get(&"inventory") as Array).duplicate(true)
	var w1: Dictionary = work_ov.call(&"trigger_work_shift", "short_shift") as Dictionary
	if not check(
		bool(w1.get("ok", false))
		and int(dcm.get(&"current_ap")) == 85
		and is_equal_approx(float(dcm.get(&"current_hour")), 8.0)
		and is_equal_approx(float(save_mgr.get(&"weekly_work_hours")), 1.0)
		and int(save_mgr.get(&"credits")) == 700
		and (save_mgr.get(&"inventory") as Array) == inv_snap_before,
		"short_shift at Comfort 500 must spend 15 AP, +1.0h, grant +700 Cr, +1.0 weekly hours and 0 materials"
	):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	save_mgr.set(&"office_comfort_score", 2000)
	var w2: Dictionary = work_ov.call(&"trigger_work_shift", "long_shift") as Dictionary
	if not check(
		bool(w2.get("ok", false))
		and int(dcm.get(&"current_ap")) == 55
		and is_equal_approx(float(dcm.get(&"current_hour")), 10.5)
		and is_equal_approx(float(save_mgr.get(&"weekly_work_hours")), 3.5)
		and int(save_mgr.get(&"credits")) == 2950
		and (save_mgr.get(&"inventory") as Array) == inv_snap_before,
		"long_shift at Comfort 2000 must grant +2250 Cr (1500 * 1.5), +2.5h and 0 materials"
	):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Curfew 2-click guard check on SenseiWorkOverlay
	dcm.set(&"current_hour", 1.5)
	var cw1: Dictionary = work_ov.call(&"trigger_work_shift", "long_shift") as Dictionary
	if not check(not bool(cw1.get("ok", true)) and bool(cw1.get("curfew_warning", false)) and int(save_mgr.get(&"credits")) == 2950, "First shift click near 03:00 AM curfew must warn without spending AP/credits"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	var cw2: Dictionary = work_ov.call(&"trigger_work_shift", "long_shift") as Dictionary
	if not check(bool(cw2.get("ok", false)) and int(dcm.get(&"current_day")) == 2 and is_equal_approx(float(save_mgr.get(&"weekly_work_hours")), 0.0) == false and float(save_mgr.get(&"weekly_work_hours")) >= 5.9, "Second shift click confirms work crossing 03:00 AM curfew"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	work_ov.call(&"close_work_menu")

	# Week rollover WITH quota met (>= 6.0h) -> no penalty, resets weekly_work_hours to 0.0
	save_mgr.set(&"weekly_work_hours", 6.5)
	save_mgr.set(&"weekly_work_week", 0)
	save_mgr.set(&"last_weekly_penalty_week", -1)
	save_mgr.set(&"credits", 1000)
	dcm.set(&"current_day", 8)
	building.call(&"sync_schedule_clock", 8, "MORNING", true, false)
	if not check(int(save_mgr.get(&"credits")) == 1000 and is_equal_approx(float(save_mgr.get(&"weekly_work_hours")), 0.0) and int(save_mgr.get(&"weekly_work_week")) == 1, "Meeting >=6.0h quota across Week 0 -> 1 must incur 0 penalty and reset hours to 0.0"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Week rollover WITH missed quota (< 6.0h) & sufficient credits -> -400 Cr, Yuuka notice, idempotent on Save/Load
	save_mgr.set(&"weekly_work_hours", 2.5)
	save_mgr.set(&"weekly_work_week", 1)
	save_mgr.set(&"last_weekly_penalty_week", 0)
	save_mgr.set(&"credits", 600)
	dcm.set(&"current_day", 15)
	building.call(&"sync_schedule_clock", 15, "MORNING", true, false)
	if not check(
		int(save_mgr.get(&"credits")) == 200
		and str(building.get(&"last_weekly_penalty_notification")).contains("Yuuka")
		and str(building.get(&"last_weekly_penalty_notification")).contains("400 Credits")
		and (save_mgr.get(&"pending_weekly_penalty_notice") as Dictionary).is_empty(),
		"Missing weekly quota must deduct 400 Cr and show Yuuka notice"
	):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	var snap_after_pen: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	save_mgr.call(&"reset_to_new_game")
	save_mgr.call(&"deserialize_game_state", snap_after_pen)
	building.call(&"sync_schedule_clock", 15, "MORNING", true, false)
	if not check(int(save_mgr.get(&"credits")) == 200, "Reloading saved state on Day 15 must NOT double-penalize weekly quota"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Missed quota with insufficient credits (100 Cr < 400 Cr) & AP = 40 -> drains credits to 0 and clamps AP >= 30
	save_mgr.set(&"weekly_work_hours", 1.0)
	save_mgr.set(&"weekly_work_week", 2)
	save_mgr.set(&"last_weekly_penalty_week", 1)
	save_mgr.set(&"credits", 100)
	dcm.set(&"current_day", 22)
	dcm.set(&"current_ap", 40)
	building.call(&"sync_schedule_clock", 22, "MORNING", true, false)
	if not check(int(save_mgr.get(&"credits")) == 0 and int(dcm.get(&"current_ap")) == 30, "Insufficient credits penalty must drain credits to 0 and reduce AP clamped >= 30 (40->30, got %d)" % int(dcm.get(&"current_ap"))):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Legacy Save compatibility (Day 10 save missing weekly_work_week / last_weekly_penalty_week -> 0 retroactive penalty)
	var legacy_state: Dictionary = {"day": 10, "hour": 9.0, "ap": 100, "max_ap": 100, "credits": 999}
	save_mgr.call(&"deserialize_game_state", legacy_state)
	building.call(&"sync_schedule_clock", 10, "MORNING", true, false)
	if not check(int(save_mgr.get(&"credits")) == 999, "Legacy Day 10 save missing weekly_work_week must suffer 0 retroactive penalty"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Moddable penalty_enforcer override via economy/*.json + error logging for broken JSON
	var test_mod_dir: String = TEMP_MOD_ROOT.path_join("sub3_mod")
	_write_text(test_mod_dir.path_join("mod_info.json"), '{"id":"sub3_mod","name":"Sub3 Test Mod","version":"1.0.0"}')
	_write_text(test_mod_dir.path_join("economy/enforcer.json"), '{"penalty_enforcer":{"student_id":"hoshino","display_name":"Hoshino (Oji-san Kiểm toán)","penalty_message":"Uwaa~ Sensei chỉ làm %.1f/%.1f giờ nên bị phạt %s rồi đó~"}}')
	_write_text(test_mod_dir.path_join("economy/broken_econ.json"), '{bad_json')
	_write_text(test_mod_dir.path_join("shops/custom_shop.json"), '{"shop_id":"angel24","items":[{"id":"custom_snack","name":"Bánh quy Mod","category":"FOOD","price":75,"exclusive_school":""}]}')
	_write_text(test_mod_dir.path_join("shops/broken_shop.json"), '{"shop_id":"angel24","items":[{"id":"bad_item","price":-10}]}')
	_write_text(test_mod_dir.path_join("quests/mod_quests.json"), '{"quest_id":"mod_cook_parfait","zone_id":"schale_building","giver_npc_id":"hoshino","title":"Pha Parfait cho Hoshino","description":"Nấu 1 Matcha Parfait","repeatable":"ONCE","objective_type":"COOK_DISH","target_id":"parfait","target_count":1,"rewards":{"credits":200,"items":{"whale_plushie":1},"bond_student_id":"hoshino","bond_exp":25}}')
	_write_text(test_mod_dir.path_join("quests/broken_quest.json"), '{"quest_id":"bad_q","giver_npc_id":"hoshino","title":"Bad","objective_type":"UNKNOWN_OBJ"}')

	mod_loader.call(&"scan_and_load_mods")
	var ml_errs: Array = mod_loader.call(&"get_mod_errors") as Array
	if not check(ml_errs.size() >= 3, "ModLoader must log errors for malformed economy, shops, and quests JSON (got %d)" % ml_errs.size()):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	save_mgr.set(&"weekly_work_hours", 0.5)
	save_mgr.set(&"weekly_work_week", 1)
	save_mgr.set(&"last_weekly_penalty_week", 0)
	save_mgr.set(&"credits", 500)
	dcm.set(&"current_day", 15)
	building.call(&"sync_schedule_clock", 15, "MORNING", true, false)
	if not check(str(building.get(&"last_weekly_penalty_notification")).contains("Hoshino (Oji-san Kiểm toán)") and str(building.get(&"last_weekly_penalty_notification")).contains("Uwaa~"), "Mod penalty_enforcer must override Yuuka with modded student name & message"):
		_cleanup_node(building)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	_cleanup_node(building)
	await _flush_frames(1)

	# ------------------------------------------------------------------
	# 3. Dining Venue Affinity (shiba_ramen & trinity_sweets_cafe)
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")
	save_mgr.set(&"credits", 3000)
	save_mgr.call(&"set_student_bond", "hoshino", 1, 0)
	save_mgr.call(&"set_student_bond", "hibiki", 1, 0)

	var ramen_packed := load("res://scenes/ui/ramen_shop_overlay.tscn") as PackedScene
	var ramen_ov := ramen_packed.instantiate() as Control
	root.add_child(ramen_ov)
	ramen_ov.call(&"open_shop", save_mgr, dcm, mod_loader)
	await _flush_frames(1)

	var comp_box := ramen_ov.find_child("CompanionButtonsBox", true, false) as Container
	if not check(comp_box != null and comp_box.get_child_count() >= 8 and ramen_ov.find_child("CompBtn_hibiki", true, false) != null, "RamenShopOverlay must list all roster students in CompanionButtonsBox"):
		_cleanup_node(ramen_ov)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	var m_abydos: Dictionary = ramen_ov.call(&"order_dine_in_ramen", "hoshino", save_mgr, dcm, mod_loader) as Dictionary
	var buff_hoshino: Dictionary = save_mgr.call(&"get_dining_buff", "hoshino") as Dictionary
	var m_millennium: Dictionary = ramen_ov.call(&"order_dine_in_ramen", "hibiki", save_mgr, dcm, mod_loader) as Dictionary
	var buff_hibiki: Dictionary = save_mgr.call(&"get_dining_buff", "hibiki") as Dictionary
	if not check(
		bool(m_abydos.get("ok", false))
		and bool(m_millennium.get("ok", false))
		and int(m_abydos.get("bond_exp_gained", 0)) == int(m_millennium.get("bond_exp_gained", 0)) + 15
		and float(buff_hoshino.get("atk_mult", 1.0)) > float(buff_hibiki.get("atk_mult", 1.0)) + 0.03
		and float(buff_hoshino.get("hp_mult", 1.0)) > float(buff_hibiki.get("hp_mult", 1.0)) + 0.03,
		"Eating at shiba_ramen must award +15 extra Bond EXP and +4% ATK/HP buff to Abydos student (hoshino) over non-Abydos student (hibiki)"
	):
		_cleanup_node(ramen_ov)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	ramen_ov.call(&"close_shop")
	_cleanup_node(ramen_ov)

	var v_trinity: Dictionary = econ.call(&"resolve_dining_venue_bonus", "trinity_sweets_cafe", "serina", "parfait", {"catalog": st_cat, "mod_loader": mod_loader}) as Dictionary
	if not check(bool(v_trinity.get("matched", false)) and int(v_trinity.get("bonus_bond_exp", 0)) == 15, "trinity_sweets_cafe must match TRINITY student serina"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# ------------------------------------------------------------------
	# 4. Zone-Exclusive Shops & Mod shops/*.json
	# ------------------------------------------------------------------
	var a24_ids: Array[String] = []
	for it in (hub_cat.call(&"get_shop_catalog", "ALL") as Array):
		a24_ids.append(str((it as Dictionary).get("id", "")))
	var shiba_ids: Array[String] = []
	for it in (hub_cat.call(&"get_shop_catalog_for_shop", "shiba_ramen", "ALL", mod_loader) as Array):
		shiba_ids.append(str((it as Dictionary).get("id", "")))
	var mil_def: Dictionary = hub_cat.call(&"get_shop_item_def", "rare_alloy", "millennium_tech_shop", mod_loader) as Dictionary
	var a24_alloy: Dictionary = hub_cat.call(&"get_shop_item_def", "rare_alloy", "angel24", mod_loader) as Dictionary
	var tri_ids: Array[String] = []
	for it in (hub_cat.call(&"get_shop_catalog_for_shop", "trinity_tea_sweets", "ALL", mod_loader) as Array):
		tri_ids.append(str((it as Dictionary).get("id", "")))
	var geh_ids: Array[String] = []
	for it in (hub_cat.call(&"get_shop_catalog_for_shop", "gehenna_spice_market", "ALL", mod_loader) as Array):
		geh_ids.append(str((it as Dictionary).get("id", "")))

	if not check(
		a24_ids.has("wood") and not a24_ids.has("abydos_spice_pack")
		and shiba_ids.has("abydos_spice_pack") and shiba_ids.has("desert_relic") and shiba_ids.has("jumbo_chashu_ramen") and not shiba_ids.has("whale_plushie")
		and int(mil_def.get("price", 999)) < int(a24_alloy.get("price", 0))
		and tri_ids.has("trinity_black_tea") and tri_ids.has("trinity_sweets_box")
		and geh_ids.has("gehenna_hot_spice"),
		"Zone shops must cleanly isolate exclusive regional items and Millennium rare_alloy discount"
	):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	var shop_packed := load("res://scenes/ui/supply_shop_overlay.tscn") as PackedScene
	var shop_ov := shop_packed.instantiate() as Control
	root.add_child(shop_ov)
	save_mgr.set(&"credits", 1000)
	shop_ov.call(&"open_shop", save_mgr, "millennium_tech_shop", mod_loader)
	var buy_chip: Dictionary = shop_ov.call(&"buy_item", "millennium_microchip", save_mgr, mod_loader) as Dictionary
	var buy_wrong: Dictionary = shop_ov.call(&"buy_item", "whale_plushie", save_mgr, mod_loader) as Dictionary
	var chip_btn := shop_ov.find_child("ShopBuyBtn_millennium_microchip", true, false) as Button
	if not check(
		bool(buy_chip.get("ok", false))
		and not bool(buy_wrong.get("ok", true))
		and chip_btn != null and chip_btn.text.contains("[Độc quyền]")
		and int(save_mgr.get(&"credits")) == 790
		and int(save_mgr.call(&"get_inventory_item_qty", "millennium_microchip")) == 1,
		"SupplyShopOverlay with shop_id='millennium_tech_shop' must sell Millennium exclusives and reject Angel 24 exclusives"
	):
		_cleanup_node(shop_ov)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	shop_ov.call(&"open_shop", save_mgr, "angel24", mod_loader)
	if not check(shop_ov.find_child("ShopBuyBtn_custom_snack", true, false) != null, "ModLoader shops/*.json must inject custom_snack into Angel 24"):
		_cleanup_node(shop_ov)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	shop_ov.call(&"close_shop")
	_cleanup_node(shop_ov)

	# ------------------------------------------------------------------
	# 5. Zone NPC Quests Full Lifecycle & Mod quests/*.json
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")
	save_mgr.set(&"credits", 100)
	save_mgr.set(&"office_comfort_score", 2000)
	save_mgr.call(&"add_inventory_item", "wood", 2)

	# 5a. DAILY DELIVER_ITEM via ClerkInteractionOverlay (Sora) + PhoneOS MISSIONS abandon without item loss
	var clerk_packed := load("res://scenes/ui/clerk_interaction_overlay.tscn") as PackedScene
	var clerk_ov := clerk_packed.instantiate() as Control
	var sora_npc: Node = preload("res://scripts/hub/Angel24ClerkNPC.gd").new()
	root.add_child(sora_npc)
	root.add_child(clerk_ov)
	clerk_ov.set(&"mod_loader_override", mod_loader)
	clerk_ov.call(&"open_for_clerk", sora_npc)
	var acc_sora: Dictionary = clerk_ov.call(&"accept_zone_quest", "schale_angel24_restock") as Dictionary
	if not check(bool(acc_sora.get("ok", false)) and bool(qsvc.call(&"is_quest_ready", "schale_angel24_restock", {"save_manager": save_mgr})), "Accepting Sora restock quest with 2 wood in bag must immediately show ready=true"):
		_cleanup_node(clerk_ov)
		_cleanup_node(sora_npc)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# PhoneOS MISSIONS panel size & ZoneQuestsBox + Abandon without losing wood
	var phone_m := phone_packed.instantiate() as Control
	root.add_child(phone_m)
	phone_m.call(&"open_tab", "MISSIONS")
	await _flush_frames(2)
	var pf_m := phone_m.find_child("PhoneFrame", true, false) as Control
	var q_card := phone_m.find_child("ZoneQuestCard_schale_angel24_restock", true, false) as Control
	if not check(
		q_card != null
		and pf_m != null and pf_m.size.x <= 985.0 and pf_m.size.y <= 595.0,
		"PhoneOS MISSIONS tab must show ZoneQuestCard while keeping PhoneFrame <= (985, 595)"
	):
		_cleanup_node(phone_m)
		_cleanup_node(clerk_ov)
		_cleanup_node(sora_npc)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	var ab_res: Dictionary = phone_m.call(&"abandon_zone_quest", "schale_angel24_restock") as Dictionary
	if not check(bool(ab_res.get("ok", false)) and int(save_mgr.call(&"get_inventory_item_qty", "wood")) == 2, "Abandoning DELIVER_ITEM quest must NEVER delete wood from inventory"):
		_cleanup_node(phone_m)
		_cleanup_node(clerk_ov)
		_cleanup_node(sora_npc)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	_cleanup_node(phone_m)

	clerk_ov.call(&"accept_zone_quest", "schale_angel24_restock")
	var ti_sora: Dictionary = clerk_ov.call(&"turn_in_zone_quest", "schale_angel24_restock") as Dictionary
	if not check(
		bool(ti_sora.get("ok", false))
		and int(save_mgr.call(&"get_inventory_item_qty", "wood")) == 0
		and int(save_mgr.call(&"get_inventory_item_qty", "crafting_material")) == 2
		and int(save_mgr.get(&"credits")) == 380
		and (qsvc.call(&"get_available_quests_for_npc", "angel24_sora", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Array).is_empty(),
		"Turning in schale_angel24_restock must consume 2 wood, grant 280 Cr + 2 crafting_material, and lock for rest of Day 1"
	):
		_cleanup_node(clerk_ov)
		_cleanup_node(sora_npc)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	clerk_ov.call(&"close_overlay")
	_cleanup_node(clerk_ov)
	_cleanup_node(sora_npc)

	# Next day unlocks DAILY quest again!
	dcm.call(&"advance_day")
	var d2_sora_avail: Array = qsvc.call(&"get_available_quests_for_npc", "angel24_sora", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Array
	if not check(d2_sora_avail.size() == 1, "DAILY quest must become available again on Day 2"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# 5b. DAILY COLLECT_PICKUP (Master Shiba + Abydos DailyPickupItems)
	dcm.set(&"current_day", 1)
	var abydos_packed := load("res://scenes/hub/zones/abydos_academy.tscn") as PackedScene
	var abydos := abydos_packed.instantiate()
	root.add_child(abydos)
	await _flush_frames(2)

	qsvc.call(&"accept_quest", "abydos_shiba_supplies", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader})
	var p1 := abydos.find_child("Pickup_Wood1", true, false)
	var p2 := abydos.find_child("Pickup_Steel1", true, false)
	p1.call(&"collect_pickup")
	p2.call(&"collect_pickup")
	if not check(bool(qsvc.call(&"is_quest_ready", "abydos_shiba_supplies", {"save_manager": save_mgr})), "Collecting 2 Abydos DailyPickupItems must complete abydos_shiba_supplies objective"):
		_cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	var ti_shiba: Dictionary = qsvc.call(&"turn_in_quest", "abydos_shiba_supplies", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Dictionary
	if not check(
		bool(ti_shiba.get("ok", false))
		and int(save_mgr.call(&"get_inventory_item_qty", "abydos_spice_pack")) == 2
		and int(save_mgr.call(&"get_inventory_item_qty", "desert_relic")) == 1,
		"Turning in abydos_shiba_supplies must grant abydos_spice_pack x2 and desert_relic x1"
	):
		_cleanup_node(abydos)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	_cleanup_node(abydos)

	# 5c. WEEKLY CLEAR_DUNGEON (Ayane accepts/turns in anywhere, Bond 1.0x unaffected by Comfort 2000, unlocks next week) + Mod ONCE COOK_DISH quest
	save_mgr.call(&"set_student_bond", "ayane", 1, 0)
	var st_ayane: Control = st_ov_packed.instantiate() as Control
	root.add_child(st_ayane)
	st_ayane.set(&"mod_loader_override", mod_loader)
	st_ayane.set(&"is_office_zone_override", true) # Even standing in Schale Office!
	st_ayane.call(&"open_for_student", "ayane", null, null)
	if not check(st_ayane.find_child("StudentZoneQuestBtn_abydos_weekly_patrol", true, false) != null, "Ayane must offer abydos_weekly_patrol even while Sensei is in Schale Office"):
		_cleanup_node(st_ayane)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	st_ayane.call(&"accept_zone_quest", "abydos_weekly_patrol")
	qsvc.call(&"record_event", "CLEAR_DUNGEON", "abydos_desert_defense", 1, {"save_manager": save_mgr, "mod_loader": mod_loader})
	var ti_ayane: Dictionary = st_ayane.call(&"turn_in_zone_quest", "abydos_weekly_patrol") as Dictionary
	if not check(
		bool(ti_ayane.get("ok", false))
		and int(save_mgr.call(&"get_student_bond_exp", "ayane")) == 20
		and int(save_mgr.call(&"get_inventory_item_qty", "rare_alloy")) >= 1,
		"Turning in abydos_weekly_patrol must award exact +20 Bond EXP (1.0x even at Comfort 2000) & rare_alloy"
	):
		_cleanup_node(st_ayane)
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	st_ayane.call(&"close_overlay")
	_cleanup_node(st_ayane)

	# Locked on Day 2 (Week 0), re-opens on Day 8 (Week 1)
	dcm.set(&"current_day", 2)
	if not check((qsvc.call(&"get_available_quests_for_npc", "ayane", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Array).is_empty(), "WEEKLY quest must stay locked on Day 2 (Week 0)"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return
	dcm.set(&"current_day", 8)
	if not check((qsvc.call(&"get_available_quests_for_npc", "ayane", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Array).size() == 1, "WEEKLY quest must re-open in Week 1 (Day 8)"):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# Mod ONCE quest + COOK_DISH event from CookingStation
	qsvc.call(&"accept_quest", "mod_cook_parfait", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader})
	var cook_scene := load("res://scenes/minigames/cooking_station.tscn") as PackedScene
	var cook_inst := cook_scene.instantiate()
	root.add_child(cook_inst)
	cook_inst.call(&"select_recipe", "parfait")
	cook_inst.call(&"cook_selected_recipe", 0.92, save_mgr)
	_cleanup_node(cook_inst)
	var ti_mod: Dictionary = qsvc.call(&"turn_in_quest", "mod_cook_parfait", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Dictionary
	dcm.set(&"current_day", 30)
	if not check(
		bool(ti_mod.get("ok", false))
		and (qsvc.call(&"get_available_quests_for_npc", "hoshino", {"save_manager": save_mgr, "day_cycle": dcm, "mod_loader": mod_loader}) as Array).is_empty(),
		"Mod ONCE quest must complete via CookingStation and never repeat in future weeks"
	):
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
		return

	# ------------------------------------------------------------------
	# 6. Restore Autoloads & Assert OBJECT_ORPHAN_NODE_COUNT == 0
	# ------------------------------------------------------------------
	_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root)
	await _flush_frames(3)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "Zero orphan nodes must remain after Sub-project 3 test suite (found %d)" % orphans)
	_completed = true
