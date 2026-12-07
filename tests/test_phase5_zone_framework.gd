# tests/test_phase5_zone_framework.gd
extends SceneTree

const TEST_TMP := "res://.test_tmp"
const TEST_MODS_DIR := "res://.test_tmp/p5_mods"
const TEST_MOD_SETTINGS := "res://.test_tmp/p5_mod_settings.json"
const TEST_SAVES_DIR := "res://.test_tmp/p5_saves"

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
	_remove_dir_recursive(TEST_TMP)
	await _flush_frames(2)
	if _failed or not _completed:
		quit(1)
		return
	print("PASS: test_phase5_zone_framework")
	quit(0)

func _flush_frames(n: int = 2) -> void:
	for _i in range(n):
		await process_frame

func _cleanup_node(n: Variant) -> void:
	if n != null and typeof(n) == TYPE_OBJECT and is_instance_valid(n) and n is Node:
		var node := n as Node
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()

func _remove_dir_recursive(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname != "." and fname != "..":
				var full := path.path_join(fname)
				if dir.current_is_dir():
					_remove_dir_recursive(full)
				else:
					dir.remove(fname)
			fname = dir.get_next()
		dir.list_dir_end()
		dir = null
	DirAccess.remove_absolute(path)

func _write_text_file(path: String, content: String) -> void:
	var dir_path := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(content)
		f.close()

func _run_tests() -> void:
	_remove_dir_recursive(TEST_TMP)

	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var ztm: Node = root.get_node_or_null("ZoneTransitionManager")
	if not check(save_mgr != null and dcm != null and settings_mgr != null and ztm != null, "Required autoloads must exist"):
		return

	var orig_settings: Dictionary = settings_mgr.call(&"to_dict") as Dictionary
	var orig_zone: String = str(save_mgr.get(&"current_zone")) if &"current_zone" in save_mgr else "schale_building"
	var orig_sync: bool = bool(ztm.get(&"force_sync_transition")) if &"force_sync_transition" in ztm else true
	var orig_hold: float = float(ztm.get(&"async_fade_hold")) if &"async_fade_hold" in ztm else 0.14
	var orig_dur: float = float(ztm.get(&"async_fade_duration")) if &"async_fade_duration" in ztm else 0.28

	var WorldMapCatalogScript := load("res://scripts/hub/WorldMapCatalog.gd") as GDScript
	var ModLoaderScript := load("res://scripts/core/ModLoader.gd") as GDScript
	var HubControllerScript := load("res://scripts/hub/HubSceneController.gd") as GDScript
	var DoorPortalScript := load("res://scripts/hub/DoorPortal.gd") as GDScript
	var SaveManagerScript := load("res://scripts/core/SaveManager.gd") as GDScript
	var DayCycleScript := load("res://scripts/core/DayCycleManager.gd") as GDScript
	if not check(WorldMapCatalogScript != null and ModLoaderScript != null and HubControllerScript != null and DoorPortalScript != null, "Core Phase 5 scripts must load"):
		return

	# ------------------------------------------------------------------
	# 1. WorldMapCatalog extended schema, crafting_chamber SUB_ZONE & caps
	# ------------------------------------------------------------------
	var craft_def: Dictionary = WorldMapCatalogScript.get_zone_def("crafting_chamber")
	if not check(
		not craft_def.is_empty()
		and str(craft_def.get("zone_kind", "")) == "SUB_ZONE"
		and bool(craft_def.get("is_office_zone", true)) == false
		and bool(craft_def.get("show_on_world_map", true)) == false
		and str(craft_def.get("parent_zone_id", "")) == "schale_office"
		and WorldMapCatalogScript.get_zone_id_for_scene("res://scenes/hub/zones/crafting_chamber.tscn") == "crafting_chamber",
		"crafting_chamber must be registered as SUB_ZONE hidden from World Map"
	):
		return

	var map_zones: Array[Dictionary] = WorldMapCatalogScript.get_world_map_zones()
	var map_ids: Array[String] = []
	for mz in map_zones:
		map_ids.append(str(mz.get("zone_id", "")))
	if not check(not map_ids.has("crafting_chamber") and map_ids.has("schale_building") and map_ids.has("abydos_academy"), "get_world_map_zones() must exclude SUB_ZONE crafting_chamber"):
		return

	settings_mgr.call(&"apply_max_active_students", 8)
	if not check(WorldMapCatalogScript.get_effective_student_cap("abydos_academy", settings_mgr) == 5, "Abydos cap must clamp Settings=8 down to 5"):
		return
	if not check(WorldMapCatalogScript.get_effective_student_cap("schale_office", settings_mgr) == 6, "SchaleOffice cap must clamp Settings=8 down to 6"):
		return
	if not check(WorldMapCatalogScript.get_effective_student_cap("crafting_chamber", settings_mgr) == 8, "Zone cap=0 must follow Settings cap"):
		return
	settings_mgr.call(&"apply_max_active_students", 3)
	if not check(WorldMapCatalogScript.get_effective_student_cap("abydos_academy", settings_mgr) == 3, "Settings=3 (LOW) must cap Abydos down to 3"):
		return

	var phone_packed := load("res://scenes/ui/phone_os.tscn") as PackedScene
	var phone := phone_packed.instantiate() as Control
	root.add_child(phone)
	await _flush_frames(1)
	phone.call(&"open_tab", "MAP")
	if not check(
		phone.find_child("MapPin_abydos_academy", true, false) != null
		and phone.find_child("MapPin_crafting_chamber", true, false) == null,
		"PhoneOS MapCanvas must hide SUB_ZONE crafting_chamber while showing world-map pins"
	):
		_cleanup_node(phone)
		return
	_cleanup_node(phone)
	await _flush_frames(1)

	# ------------------------------------------------------------------
	# 2. ModLoader zones/*.json, conflicts, errors, missing-scene lock & fallback
	# ------------------------------------------------------------------
	var mod_a := TEST_MODS_DIR.path_join("mod_alpha")
	var mod_b := TEST_MODS_DIR.path_join("mod_beta")
	_write_text_file(mod_a.path_join("mod_info.json"), '{"id":"mod_alpha","name":"Alpha Zone Mod","version":"1.0.0"}')
	_write_text_file(mod_a.path_join("zones/alpha_plaza.json"), '{"zone_id":"alpha_plaza","district_id":"PLAZA","district_name":"Quảng trường Mới","school_id":"TRINITY","title":"Quảng trường Mod Alpha","subtitle":"Khu vực mở rộng từ Mod","scene_path":"res://scenes/hub/zones/crafting_chamber.tscn","unlocked":true,"pin_position":[0.18,0.82],"accent_color":"#22AAFF","max_active_students_cap":4,"travel_hours_cross_district":1.0,"spawn_points":[{"id":"plaza_gate","label":"Cổng Plaza"}]}')
	_write_text_file(mod_a.path_join("zones/custom_plaza.json"), '{"zone_id":"custom_plaza","title":"Override Base Alpha","scene_path":"res://scenes/hub/zones/crafting_chamber.tscn"}')
	_write_text_file(mod_a.path_join("zones/schale_patch.json"), '{"zone_id":"schale_building","subtitle":"Patched by Mod Alpha","bgm_track":"Unwelcome School"}')
	_write_text_file(mod_a.path_join("zones/ghost_zone.json"), '{"zone_id":"ghost_zone","title":"Ghost Zone","scene_path":"res://scenes/does_not_exist_999.tscn","unlocked":true}')

	_write_text_file(mod_b.path_join("mod_info.json"), '{"id":"mod_beta","name":"Beta Zone Override","version":"1.0.0"}')
	_write_text_file(mod_b.path_join("zones/custom_plaza.json"), '{"zone_id":"custom_plaza","title":"Quảng trường Mod Beta","scene_path":"res://scenes/hub/zones/crafting_chamber.tscn"}')
	_write_text_file(mod_b.path_join("zones/broken.json"), '{invalid json')
	_write_text_file(mod_b.path_join("zones/bad_types.json"), '{"zone_id":"bad_zone","unlocked":"not_bool","pin_position":"invalid"}')

	var ml: Node = ModLoaderScript.new()
	ml.mod_root_dir = TEST_MODS_DIR
	ml.settings_path = TEST_MOD_SETTINGS
	var scanned: Array[Dictionary] = ml.call(&"scan_and_load_mods")
	if not check(scanned.size() == 2, "ModLoader must scan 2 zone test mods"):
		_cleanup_node(ml); return

	var loaded_z: Dictionary = ml.call(&"get_loaded_zones")
	if not check(loaded_z.has("alpha_plaza") and loaded_z.has("custom_plaza") and loaded_z.has("schale_building") and loaded_z.has("ghost_zone"), "ModLoader.get_loaded_zones() must expose valid mod zone entries"):
		_cleanup_node(ml); return

	var conflicts: Array[Dictionary] = ml.call(&"get_mod_conflicts")
	var has_zone_override: bool = false
	for cf in conflicts:
		if str(cf.get("type", "")) == "ZONE_ID_OVERRIDE" and str(cf.get("id", "")) == "custom_plaza":
			has_zone_override = true
			break
	if not check(has_zone_override, "Duplicate zone_id across mods must record ZONE_ID_OVERRIDE conflict"):
		_cleanup_node(ml); return

	var errs: Array[Dictionary] = ml.call(&"get_mod_errors")
	if not check(errs.size() >= 2, "Malformed JSON and invalid zone field types must record mod_errors (got %d)" % errs.size()):
		_cleanup_node(ml); return

	var merged_alpha: Dictionary = WorldMapCatalogScript.get_zone_def("alpha_plaza", ml)
	var merged_plaza: Dictionary = WorldMapCatalogScript.get_zone_def("custom_plaza", ml)
	if not check(
		str(merged_alpha.get("title", "")) == "Quảng trường Mod Alpha"
		and bool(merged_alpha.get("unlocked", false)) == true
		and (merged_alpha.get("pin_position") as Vector2).is_equal_approx(Vector2(0.18, 0.82))
		and (merged_alpha.get("accent_color") as Color).is_equal_approx(Color.html("#22AAFF"))
		and str(merged_plaza.get("title", "")) == "Quảng trường Mod Beta",
		"WorldMapCatalog must convert pin_position/accent_color on mod zones and respect overriding mod zone title"
	):
		_cleanup_node(ml); return

	var patched_schale: Dictionary = WorldMapCatalogScript.get_zone_def("schale_building", ml)
	if not check(
		str(patched_schale.get("subtitle", "")) == "Patched by Mod Alpha"
		and str(patched_schale.get("bgm_track", "")) == "Unwelcome School"
		and str(patched_schale.get("scene_path", "")) == "res://scenes/hub/zones/schale_building.tscn",
		"Partial zone override without scene_path must preserve built-in scene_path while updating overridden fields"
	):
		_cleanup_node(ml); return

	var ghost_def: Dictionary = WorldMapCatalogScript.get_zone_def("ghost_zone", ml)
	if not check(bool(ghost_def.get("unlocked", true)) == false and bool(ghost_def.get("scene_missing", false)) == true, "Mod zone with missing .tscn must be forced unlocked=false"):
		_cleanup_node(ml); return

	var res_ok: Dictionary = WorldMapCatalogScript.resolve_zone_or_fallback("custom_plaza", ml)
	var res_ghost: Dictionary = WorldMapCatalogScript.resolve_zone_or_fallback("ghost_zone", ml)
	var res_removed: Dictionary = WorldMapCatalogScript.resolve_zone_or_fallback("custom_plaza", null)
	if not check(
		bool(res_ok.get("was_fallback", true)) == false and str(res_ok.get("zone_id", "")) == "custom_plaza"
		and bool(res_ghost.get("was_fallback", false)) == true and str(res_ghost.get("zone_id", "")) == "schale_building"
		and bool(res_removed.get("was_fallback", false)) == true and str(res_removed.get("zone_id", "")) == "schale_building",
		"resolve_zone_or_fallback() must return valid mod zone when loaded and fall back to schale_building when missing/removed"
	):
		_cleanup_node(ml); return

	# PhoneOS MapCanvas rebuilds dynamically when mod zones are present
	var phone_mod := phone_packed.instantiate() as Control
	root.add_child(phone_mod)
	await _flush_frames(1)
	phone_mod.call(&"refresh_live_panels", dcm, save_mgr, ml)
	if not check(phone_mod.find_child("MapPin_custom_plaza", true, false) != null, "PhoneOS MapCanvas must render dynamic pin for modded zone"):
		_cleanup_node(phone_mod); _cleanup_node(ml); return
	_cleanup_node(phone_mod)
	await _flush_frames(1)

	# ------------------------------------------------------------------
	# 3. HubSceneController markers, synthetic scene "", zone cap, unlock & cross-zone save load
	# ------------------------------------------------------------------
	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")
	save_mgr.set(&"current_zone", "abydos_academy")

	# 3a. Synthetic minimal scene with no scene_file_path and no legacy nodes -> current_zone_id == ""
	var synth_hub: Node = HubControllerScript.new()
	root.add_child(synth_hub)
	await _flush_frames(1)
	if not check(
		synth_hub.current_zone_id == ""
		and str(save_mgr.get(&"current_zone")) == "abydos_academy"
		and synth_hub.get_spawned_visitors().is_empty()
		and synth_hub.decoration_controller == null,
		"Unknown synthetic HubSceneController without scene_file_path must keep current_zone_id='' and not mutate SaveManager.current_zone"
	):
		_cleanup_node(synth_hub); _cleanup_node(ml); return
	_cleanup_node(synth_hub)
	await _flush_frames(1)

	# 3b. SpawnPoints transform + yaw + fallback spawn in schale_office.tscn
	save_mgr.call(&"reset_to_new_game")
	ztm.set(&"pending_spawn_point_id", "office_desk")
	var office_packed := load("res://scenes/hub/zones/schale_office.tscn") as PackedScene
	var office := office_packed.instantiate()
	root.add_child(office)
	await _flush_frames(1)
	var sp_pos: Vector3 = office.sensei.global_position
	if not check(office.current_zone_id == "schale_office" and Vector2(sp_pos.x, sp_pos.z).is_equal_approx(Vector2(0.0, 2.0)) and sp_pos.y >= -0.05 and sp_pos.y <= 0.2, "schale_office Spawn_office_desk Marker3D must position Sensei at XZ=(0, 2), got %s" % str(sp_pos)):
		_cleanup_node(office); _cleanup_node(ml); return

	var m_desk := office.find_child("Spawn_office_desk", true, false) as Marker3D
	if m_desk != null:
		m_desk.rotation.y = PI * 0.5
		office.call(&"_register_zone_spawn_points")
		ztm.set(&"pending_spawn_point_id", "office_desk")
		office.call(&"_apply_pending_spawn_point")
		if not check(is_equal_approx(office.sensei.rotation.y, PI * 0.5), "Applying SpawnPoints Marker3D must also apply marker yaw to Sensei"):
			_cleanup_node(office); _cleanup_node(ml); return
	ztm.set(&"pending_spawn_point_id", "nonexistent_spawn_id")
	office.call(&"_apply_pending_spawn_point")
	if not check(office.sensei.global_position.is_equal_approx(Vector3(0.0, 0.1, 3.0)), "Unknown pending spawn ID must fall back to zone default_spawn_id"):
		_cleanup_node(office); _cleanup_node(ml); return
	_cleanup_node(office)
	await _flush_frames(1)

	# 3c. Abydos zone cap (Settings=8 capped to 5) + single-location schedule + unlock_students_on_visit
	save_mgr.call(&"reset_to_new_game")
	settings_mgr.call(&"apply_max_active_students", 8)
	var sched_svc: Variant = preload("res://scripts/hub/StudentScheduleService.gd").new()
	var abydos_packed := load("res://scenes/hub/zones/abydos_academy.tscn") as PackedScene
	var abydos := abydos_packed.instantiate()
	root.add_child(abydos)
	await _flush_frames(1)
	var exp_abydos: Array = sched_svc.get_zone_students("abydos_academy", 1, "MORNING", {"save_manager": save_mgr}).get("all_present", [])
	var exp_office: Array = sched_svc.get_zone_students("SCHALE_OFFICE", 1, "MORNING", {"save_manager": save_mgr}).get("all_present", [])
	var abydos_ids_live: Array = abydos.call(&"_get_active_visitor_ids")
	var no_overlap_abydos: bool = true
	for aid in abydos_ids_live:
		if exp_office.has(aid):
			no_overlap_abydos = false
			break
	if not check(
		abydos.visitor_spawner.max_active_students == 5
		and exp_abydos.size() >= 3
		and abydos.get_spawned_visitors().size() == mini(exp_abydos.size(), 5)
		and no_overlap_abydos
		and bool(save_mgr.call(&"is_hub_student_unlocked", "nonomi"))
		and bool(save_mgr.call(&"is_hub_student_unlocked", "ayane")),
		"Abydos must cap VisitorSpawner at max_active_students_cap=5, exclude students scheduled at SCHALE_OFFICE, and unlock Nonomi/Ayane via data"
	):
		_cleanup_node(abydos); _cleanup_node(ml); return
	for sid_ab in ["hoshino", "shiroko", "serika", "nonomi", "ayane"]:
		save_mgr.call(&"add_schedule_event", {
			"event_id": "test_abydos_full_%s" % sid_ab,
			"student_id": sid_ab,
			"target_location": "abydos_academy",
			"start_day": 1,
			"end_day": 1,
			"sessions": ["MORNING"],
		})
	abydos.call(&"refresh_office_visitors")
	if not check(
		abydos.visitor_spawner.max_active_students == 5
		and abydos.get_spawned_visitors().size() == 5,
		"Abydos with all 5 Abydos students present and Settings=8 must spawn all 5 under zone cap=5"
	):
		_cleanup_node(abydos); _cleanup_node(ml); return
	save_mgr.call(&"clear_schedule_events")
	_cleanup_node(abydos)
	await _flush_frames(1)

	# 3d. Cross-zone save slot loaded triggers transition when current_zone != current_zone_id
	ztm.set(&"force_sync_transition", true)
	var bldg_packed := load("res://scenes/hub/zones/schale_building.tscn") as PackedScene
	var bldg := bldg_packed.instantiate()
	root.add_child(bldg)
	await _flush_frames(1)
	save_mgr.set(&"current_zone", "abydos_academy")
	bldg.call(&"_on_hub_save_slot_loaded", 1)
	await _flush_frames(2)
	if not check(str(ztm.get(&"current_scene_path")) == "res://scenes/hub/zones/abydos_academy.tscn", "_on_hub_save_slot_loaded() must transition to saved zone when different from current_zone_id"):
		_cleanup_node(bldg); unload_current_scene(); _cleanup_node(ml); return
	_cleanup_node(bldg)
	if current_scene != null and is_instance_valid(current_scene):
		unload_current_scene()
	await _flush_frames(2)

	# ------------------------------------------------------------------
	# 4. DoorPortal target_zone_id: reject locked/missing, intra-zone 0.0h, cross-district curfew & legacy
	# ------------------------------------------------------------------
	var mod_locked := TEST_MODS_DIR.path_join("mod_locked")
	_write_text_file(mod_locked.path_join("mod_info.json"), '{"id":"mod_locked","name":"Locked Zone Mod","version":"1.0.0"}')
	_write_text_file(mod_locked.path_join("zones/locked_mod_zone.json"), '{"zone_id":"locked_mod_zone","title":"Khu vực Đang Khóa","scene_path":"res://scenes/hub/zones/crafting_chamber.tscn","unlocked":false}')
	ml.call(&"scan_and_load_mods")

	var dp_locked: Area3D = DoorPortalScript.new()
	var rejected_log: Array = []
	dp_locked.portal_rejected.connect(func(r: String, z: String) -> void: rejected_log.append([r, z]))
	dp_locked.zone_transition_manager = ztm
	dp_locked.mod_loader = ml
	dp_locked.target_zone_id = "locked_mod_zone"
	ztm.set(&"current_scene_path", "")
	if not check(bool(dp_locked.call(&"activate_portal")) == false and rejected_log.size() == 1 and str(ztm.get(&"current_scene_path")) == "", "DoorPortal to locked zone must reject without fallback"):
		_cleanup_node(dp_locked); _cleanup_node(ml); return
	dp_locked.target_zone_id = "nonexistent_zone_xyz"
	if not check(bool(dp_locked.call(&"activate_portal")) == false and rejected_log.size() == 2, "DoorPortal to nonexistent zone must reject cleanly"):
		_cleanup_node(dp_locked); _cleanup_node(ml); return
	_cleanup_node(dp_locked)

	# Intra-district portal in schale_office (schale_office -> crafting_chamber, 0.0h)
	dcm.call(&"reset_cycle")
	dcm.set(&"current_hour", 10.0)
	var office2 := office_packed.instantiate()
	root.add_child(office2)
	await _flush_frames(1)
	var portal_in_office := office2.find_child("Portal", true, false) as Area3D
	if not check(portal_in_office != null and str(portal_in_office.get(&"target_zone_id")) == "crafting_chamber", "schale_office Portal must target crafting_chamber"):
		_cleanup_node(office2); _cleanup_node(ml); return
	var ok_intra: bool = bool(portal_in_office.call(&"activate_portal"))
	await _flush_frames(2)
	if not check(
		ok_intra
		and is_equal_approx(float(dcm.get(&"current_hour")), 10.0)
		and str(ztm.get(&"current_scene_path")) == "res://scenes/hub/zones/crafting_chamber.tscn",
		"DoorPortal schale_office -> crafting_chamber must keep hour at 10.0h and transition to crafting_chamber.tscn"
	):
		_cleanup_node(office2); unload_current_scene(); _cleanup_node(ml); return
	_cleanup_node(office2)
	if current_scene != null and is_instance_valid(current_scene):
		unload_current_scene()
	await _flush_frames(2)

	# Cross-district DoorPortal curfew guard (2-interact)
	var bldg2 := bldg_packed.instantiate()
	root.add_child(bldg2)
	await _flush_frames(1)
	dcm.call(&"reset_cycle")
	dcm.set(&"current_hour", 2.6)
	var cross_portal: Area3D = DoorPortalScript.new()
	cross_portal.target_zone_id = "abydos_academy"
	bldg2.add_child(cross_portal)
	cross_portal.hub_controller = bldg2
	if not check(bool(cross_portal.call(&"activate_portal")) == false, "First cross-district DoorPortal activation near 03:00 AM curfew must warn and wait"):
		_cleanup_node(bldg2); _cleanup_node(ml); return
	var ok_cross: bool = bool(cross_portal.call(&"activate_portal"))
	await _flush_frames(2)
	if not check(ok_cross and int(dcm.get(&"current_day")) == 2 and str(ztm.get(&"current_scene_path")) == "res://scenes/hub/zones/abydos_academy.tscn", "Second cross-district DoorPortal activation must trigger curfew (+0.5h -> Day 2) and transition"):
		_cleanup_node(bldg2); unload_current_scene(); _cleanup_node(ml); return
	_cleanup_node(bldg2)
	if current_scene != null and is_instance_valid(current_scene):
		unload_current_scene()
	await _flush_frames(2)

	# ------------------------------------------------------------------
	# 5. ZoneTransitionManager Async Loading (force_sync_transition = false)
	# ------------------------------------------------------------------
	ztm.set(&"force_sync_transition", false)
	ztm.set(&"async_fade_hold", 0.0)
	ztm.set(&"async_fade_duration", 0.0)

	var failed_reasons: Array = []
	var started_async: Array = []
	var progress_vals: Array[float] = []
	var completed_async: Array = []
	var fn_fail := func(p: String, r: String) -> void: failed_reasons.append([p, r])
	var fn_start := func(p: String, s: String) -> void: started_async.append([p, s])
	var fn_prog := func(_p: String, ratio: float) -> void: progress_vals.append(ratio)
	var fn_comp := func(p: String, s: String) -> void: completed_async.append([p, s])
	ztm.connect(&"transition_failed", fn_fail)
	ztm.connect(&"transition_started", fn_start)
	ztm.connect(&"transition_progress", fn_prog)
	ztm.connect(&"transition_completed", fn_comp)

	var bad_ok: bool = bool(ztm.call(&"transition_to", "res://scenes/missing_scene_async_test.tscn", "default"))
	if not check(
		not bad_ok
		and failed_reasons.size() == 1
		and str(failed_reasons[0][1]) == "SCENE_NOT_FOUND"
		and not bool(ztm.get(&"is_transitioning"))
		and ztm.get(&"_active_loading_overlay") == null,
		"Async transition to missing scene must emit transition_failed('SCENE_NOT_FOUND') without locking"
	):
		ztm.disconnect(&"transition_failed", fn_fail)
		ztm.disconnect(&"transition_started", fn_start)
		ztm.disconnect(&"transition_progress", fn_prog)
		ztm.disconnect(&"transition_completed", fn_comp)
		_cleanup_node(ml)
		return

	var async_ok: bool = bool(ztm.call(&"transition_to", "res://scenes/hub/zones/schale_office.tscn", "office_desk", "Văn phòng Riêng Test"))
	var overlay_ref: Variant = ztm.get(&"_active_loading_overlay")
	var bg_ctrl: Control = (overlay_ref as Node).find_child("Background", true, false) as Control if (overlay_ref is Node) else null
	if not check(
		async_ok
		and bool(ztm.get(&"is_transitioning")) == true
		and overlay_ref != null
		and bg_ctrl != null
		and bg_ctrl.mouse_filter == Control.MOUSE_FILTER_STOP,
		"Async transition must lock is_transitioning and set loading Background mouse_filter = STOP"
	):
		ztm.disconnect(&"transition_failed", fn_fail)
		ztm.disconnect(&"transition_started", fn_start)
		ztm.disconnect(&"transition_progress", fn_prog)
		ztm.disconnect(&"transition_completed", fn_comp)
		_cleanup_node(ml)
		return

	var dup_ok: bool = bool(ztm.call(&"transition_to", "res://scenes/hub/zones/abydos_academy.tscn", "bus_stop"))
	if not check(not dup_ok, "Concurrent transition_to() call while is_transitioning=true must be rejected"):
		ztm.disconnect(&"transition_failed", fn_fail)
		ztm.disconnect(&"transition_started", fn_start)
		ztm.disconnect(&"transition_progress", fn_prog)
		ztm.disconnect(&"transition_completed", fn_comp)
		_cleanup_node(ml)
		return

	var guard_frames: int = 0
	while bool(ztm.get(&"is_transitioning")) and guard_frames < 240:
		await process_frame
		guard_frames += 1

	ztm.disconnect(&"transition_failed", fn_fail)
	ztm.disconnect(&"transition_started", fn_start)
	ztm.disconnect(&"transition_progress", fn_prog)
	ztm.disconnect(&"transition_completed", fn_comp)

	var async_sp_pos: Vector3 = current_scene.sensei.global_position if (current_scene != null and current_scene.sensei != null) else Vector3(999, 999, 999)
	if not check(
		not bool(ztm.get(&"is_transitioning"))
		and ztm.get(&"_active_loading_overlay") == null
		and completed_async.size() == 1
		and not progress_vals.is_empty()
		and is_equal_approx(progress_vals[progress_vals.size() - 1], 1.0)
		and current_scene != null
		and str(current_scene.get(&"current_zone_id")) == "schale_office"
		and Vector2(async_sp_pos.x, async_sp_pos.z).is_equal_approx(Vector2(0.0, 2.0))
		and async_sp_pos.y >= -0.05 and async_sp_pos.y <= 0.2,
		"Async transition must complete threaded swap, apply spawn point, emit progress=1.0 & completed, and free overlay"
	):
		if current_scene != null and is_instance_valid(current_scene):
			unload_current_scene()
		_cleanup_node(ml)
		return

	if current_scene != null and is_instance_valid(current_scene):
		unload_current_scene()
	await _flush_frames(2)
	ztm.set(&"force_sync_transition", true)

	# ------------------------------------------------------------------
	# 6. MainMenuController data-driven zone resolution + fallback
	# ------------------------------------------------------------------
	var tmp_sm: Node = SaveManagerScript.new()
	var tmp_dcm: Node = DayCycleScript.new()
	tmp_sm.save_dir = TEST_SAVES_DIR
	tmp_sm.day_cycle_manager = tmp_dcm
	tmp_sm.credits = 1500
	tmp_sm.current_zone = "custom_plaza"
	tmp_sm.save_game(1)

	var main_menu_packed := load("res://scenes/ui/main_menu.tscn") as PackedScene
	var main_menu := main_menu_packed.instantiate() as Control
	main_menu.save_manager = tmp_sm
	main_menu.mod_loader = ml
	root.add_child(main_menu)
	await _flush_frames(1)

	var info_lbl := main_menu.find_child("ContinueInfoLabel", true, false) as Label
	var mm_res: Dictionary = main_menu.call(&"resolve_zone_target_for_save", "custom_plaza")
	if not check(
		info_lbl != null
		and info_lbl.text.contains("Quảng trường Mod Beta")
		and bool(mm_res.get("was_fallback", true)) == false
		and str(mm_res.get("scene_path", "")) == "res://scenes/hub/zones/crafting_chamber.tscn",
		"MainMenuController must resolve mod zone title and scene_path dynamically via WorldMapCatalog"
	):
		_cleanup_node(main_menu); _cleanup_node(tmp_sm); _cleanup_node(tmp_dcm); _cleanup_node(ml); return

	main_menu.mod_loader = null
	var mm_fb: Dictionary = main_menu.call(&"resolve_zone_target_for_save", "custom_plaza")
	if not check(bool(mm_fb.get("was_fallback", false)) == true and str(mm_fb.get("zone_id", "")) == "schale_building", "MainMenuController must fall back to schale_building when saved mod zone is removed"):
		_cleanup_node(main_menu); _cleanup_node(tmp_sm); _cleanup_node(tmp_dcm); _cleanup_node(ml); return

	_cleanup_node(main_menu)
	_cleanup_node(tmp_sm)
	_cleanup_node(tmp_dcm)
	_cleanup_node(ml)

	# ------------------------------------------------------------------
	# 7. Restore all Autoloads & assert 0 orphan nodes
	# ------------------------------------------------------------------
	settings_mgr.call(&"from_dict", orig_settings)
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"current_zone", orig_zone)
	dcm.call(&"reset_cycle")
	ztm.call(&"clear_spawn_points")
	ztm.set(&"pending_spawn_point_id", "")
	ztm.set(&"current_scene_path", "")
	ztm.set(&"force_sync_transition", orig_sync)
	ztm.set(&"async_fade_hold", orig_hold)
	ztm.set(&"async_fade_duration", orig_dur)

	await _flush_frames(3)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "Zero orphan nodes must remain after Phase 5 Sub-project 1 test suite (got %d)" % orphans)
	_completed = true
