# tests/test_phase5_districts_balance_perf.gd
extends SceneTree

const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const StudentScheduleServiceScript := preload("res://scripts/hub/StudentScheduleService.gd")
const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")
const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")
const ModLoaderScript := preload("res://scripts/core/ModLoader.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const SortieDispatchServiceScript := preload("res://scripts/combat/SortieDispatchService.gd")
const RoguelikeCardManagerScript := preload("res://scripts/combat/RoguelikeCardManager.gd")
const ShopUIThemeApplierScript := preload("res://scripts/ui/ShopUIThemeApplier.gd")
const ProgressionManagerScript := preload("res://scripts/core/ProgressionManager.gd")

const TEMP_MOD_ROOT: String = "res://saves/_tmp_phase5_sub4_mods"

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
	print("PASS: test_phase5_districts_balance_perf")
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
	ztm: Node,
	orig_saved_state: Dictionary,
	orig_day: int,
	orig_hour: float,
	orig_ap: int,
	orig_max_ap: int,
	orig_max_students: int,
	orig_ml_root: String,
	orig_sync: bool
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
	if ztm != null:
		if &"force_sync_transition" in ztm:
			ztm.set(&"force_sync_transition", orig_sync)
		if ztm.has_method(&"clear_spawn_points"):
			ztm.call(&"clear_spawn_points")
		if &"pending_combat_config" in ztm:
			ztm.set(&"pending_combat_config", {})
		if &"pending_spawn_point_id" in ztm:
			ztm.set(&"pending_spawn_point_id", "")
		if &"current_scene_path" in ztm:
			ztm.set(&"current_scene_path", "")

func _find_descendant_by_name(root_node: Node, target_name: String) -> Node:
	if root_node == null:
		return null
	return root_node.find_child(target_name, true, false)

func _run_tests() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var mod_loader: Node = root.get_node_or_null("ModLoader")
	var ztm: Node = root.get_node_or_null("ZoneTransitionManager")
	if not check(save_mgr != null and dcm != null and settings_mgr != null and mod_loader != null and ztm != null, "Required autoloads must exist"):
		return

	await _flush_frames(2)
	var baseline_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var orig_saved_state: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	var orig_day: int = int(dcm.get(&"current_day"))
	var orig_hour: float = float(dcm.get(&"current_hour"))
	var orig_ap: int = int(dcm.get(&"current_ap"))
	var orig_max_ap: int = int(dcm.get(&"max_ap"))
	var orig_max_students: int = int(settings_mgr.get(&"max_active_students"))
	var orig_ml_root: String = str(mod_loader.get(&"mod_root_dir"))
	var orig_sync: bool = bool(ztm.get(&"force_sync_transition")) if &"force_sync_transition" in ztm else true

	var fail_cleanup := func() -> void:
		_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root, orig_sync)

	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"credits", 10000)
	dcm.set(&"current_day", 1)
	dcm.set(&"current_hour", 9.0)
	dcm.set(&"max_ap", 120)
	dcm.set(&"current_ap", 80)
	settings_mgr.call(&"apply_max_active_students", 8)
	if &"force_sync_transition" in ztm:
		ztm.set(&"force_sync_transition", true)

	# ------------------------------------------------------------------
	# 1. Three New Districts: Zone Defs, Contracts, Clerks, Unlocks, Pickups
	# ------------------------------------------------------------------
	var district_specs: Array[Dictionary] = [
		{
			"zone_id": "millennium_tower",
			"scene_path": "res://scenes/hub/zones/millennium_tower.tscn",
			"bus_node": "MillenniumBusStopStation",
			"clerk_node": "MillenniumClerkNPC",
			"taskboard_node": "MillenniumTaskboardStation",
			"expected_mode": "SHOP",
			"expected_shop_or_venue": "millennium_tech_shop",
			"expected_giver": "yuuka",
			"unlock_students": ["yuuka"],
		},
		{
			"zone_id": "trinity_campus",
			"scene_path": "res://scenes/hub/zones/trinity_campus.tscn",
			"bus_node": "TrinityBusStopStation",
			"clerk_node": "TrinitySweetsClerkNPC",
			"taskboard_node": "TrinityTaskboardStation",
			"expected_mode": "DINING",
			"expected_shop_or_venue": "trinity_sweets_cafe",
			"expected_giver": "kazusa",
			"unlock_students": ["kazusa"],
		},
		{
			"zone_id": "gehenna_district",
			"scene_path": "res://scenes/hub/zones/gehenna_district.tscn",
			"bus_node": "GehennaBusStopStation",
			"clerk_node": "GehennaGourmetClerkNPC",
			"taskboard_node": "GehennaTaskboardStation",
			"expected_mode": "DINING",
			"expected_shop_or_venue": "gehenna_gourmet_stall",
			"expected_giver": "haruna",
			"unlock_students": ["hina", "haruna"],
		},
	]

	for dspec in district_specs:
		var zid: String = str(dspec["zone_id"])
		var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(zid)
		if not check(
			not zdef.is_empty()
			and bool(zdef.get("unlocked", false))
			and int(zdef.get("max_active_students_cap", 0)) == 5
			and int(zdef.get("default_comfort_fallback", 0)) == 900
			and ResourceLoader.exists(str(zdef.get("scene_path", ""))),
			"District '%s' must be unlocked in WorldMapCatalog with cap=5, comfort=900, and valid scene" % zid
		):
			fail_cleanup.call()
			return

		var packed := load(str(dspec["scene_path"])) as PackedScene
		if not check(packed != null, "Must load %s" % str(dspec["scene_path"])):
			fail_cleanup.call()
			return
		var sc: Node = packed.instantiate()
		root.add_child(sc)
		await _flush_frames(2)

		var sp_container := _find_descendant_by_name(sc, "SpawnPoints")
		var vspots_container := _find_descendant_by_name(sc, "VisitorSpots")
		var pickups_container := _find_descendant_by_name(sc, "DailyPickups")
		if not check(sp_container != null and vspots_container != null and pickups_container != null, "%s must contain SpawnPoints, VisitorSpots, DailyPickups" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		if not check(vspots_container.get_child_count() == 5 and pickups_container.get_child_count() >= 4, "%s must have 5 VisitorSpots and >=4 DailyPickups" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		for sp_def in (zdef.get("spawn_points", []) as Array):
			if sp_def is Dictionary:
				var sp_id: String = str((sp_def as Dictionary).get("id", ""))
				if not check(sp_container.find_child("Spawn_%s" % sp_id, true, false) != null, "%s SpawnPoints missing Spawn_%s" % [zid, sp_id]):
					_cleanup_node(sc)
					fail_cleanup.call()
					return

		var spawner: Variant = sc.get(&"visitor_spawner")
		if not check(spawner != null and int(spawner.get(&"max_active_students")) == 5, "%s visitor_spawner cap must clamp to 5" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return

		for usid in (dspec["unlock_students"] as Array):
			if not check(bool(save_mgr.call(&"is_hub_student_unlocked", str(usid))), "Visiting %s must auto-unlock student '%s'" % [zid, str(usid)]):
				_cleanup_node(sc)
				fail_cleanup.call()
				return

		var bus_st := _find_descendant_by_name(sc, str(dspec["bus_node"]))
		var phone: Node = sc.get(&"phone_os") as Node
		if not check(bus_st != null and phone != null, "%s must have bus stop and phone_os" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		bus_st.call(&"interact")
		if not check(bool(phone.get(&"is_open")) and str(phone.get(&"active_tab")) == "MAP", "%s bus stop must open PhoneOS MAP tab" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		phone.call(&"toggle")

		var task_st := _find_descendant_by_name(sc, str(dspec["taskboard_node"]))
		if not check(task_st != null, "%s missing taskboard station" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		task_st.call(&"interact")
		if not check(bool(phone.get(&"is_open")), "%s taskboard must open PhoneOS" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		phone.call(&"toggle")

		var clerk := _find_descendant_by_name(sc, str(dspec["clerk_node"]))
		var clerk_ov := sc.get(&"clerk_interaction_overlay") as Node
		if not check(clerk != null and clerk_ov != null, "%s must wire DistrictClerkNPC and ClerkInteractionOverlay" % zid):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		clerk.call(&"interact")
		if not check(
			bool(clerk_ov.get(&"is_open"))
			and str(clerk_ov.get(&"last_clerk_mode")) == str(dspec["expected_mode"])
			and str(clerk_ov.get(&"last_shop_or_venue_id")) == str(dspec["expected_shop_or_venue"])
			and str(clerk_ov.get(&"current_quest_giver_id")) == str(dspec["expected_giver"]),
			"%s clerk interaction metadata mismatch" % zid
		):
			_cleanup_node(sc)
			fail_cleanup.call()
			return
		clerk_ov.emit_signal(&"shop_requested")
		await _flush_frames(1)
		if str(dspec["expected_mode"]) == "SHOP":
			var s_ov := sc.get(&"supply_shop_overlay") as Node
			if not check(s_ov != null and bool(s_ov.get(&"is_open")) and str(s_ov.get(&"active_shop_id")) == str(dspec["expected_shop_or_venue"]), "%s must open SupplyShopOverlay for %s" % [zid, str(dspec["expected_shop_or_venue"])]):
				_cleanup_node(sc)
				fail_cleanup.call()
				return
			s_ov.call(&"close_shop")
		else:
			var r_ov := sc.get(&"ramen_shop_overlay") as Node
			if not check(r_ov != null and bool(r_ov.get(&"is_open")) and str(r_ov.get(&"active_venue_id")) == str(dspec["expected_shop_or_venue"]), "%s must open RamenShopOverlay venue for %s" % [zid, str(dspec["expected_shop_or_venue"])]):
				_cleanup_node(sc)
				fail_cleanup.call()
				return
			r_ov.call(&"close_shop")

		_cleanup_node(sc)
		await _flush_frames(2)

	if not check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= baseline_orphans, "District scenes must leave 0 orphan nodes"):
		fail_cleanup.call()
		return

	# ------------------------------------------------------------------
	# 2. 12 Built-in Students, 3D Models, Yuuka Frequent Visitor & Mod Rules
	# ------------------------------------------------------------------
	if not check(
		StudentCatalogServiceScript.BUILTIN_STUDENT_IDS.size() == 12
		and StudentCatalogServiceScript.SCHALE_INITIAL_VISITOR_IDS.size() == 6
		and StudentCatalogServiceScript.BUILTIN_STUDENT_IDS.has("yuuka")
		and StudentCatalogServiceScript.BUILTIN_STUDENT_IDS.has("kazusa")
		and StudentCatalogServiceScript.BUILTIN_STUDENT_IDS.has("hina")
		and StudentCatalogServiceScript.BUILTIN_STUDENT_IDS.has("haruna")
		and not StudentCatalogServiceScript.SCHALE_INITIAL_VISITOR_IDS.has("yuuka"),
		"StudentCatalogService must expose 12 built-in students while keeping SCHALE_INITIAL_VISITOR_IDS=6"
	):
		fail_cleanup.call()
		return

	for new_sid in ["yuuka", "kazusa", "hina", "haruna"]:
		var glb_node: Node3D = ModelAssetLoaderScript.instantiate_student_model(new_sid, "default")
		if not check(glb_node != null, "ModelAssetLoader must load default GLB for '%s'" % new_sid):
			fail_cleanup.call()
			return
		_cleanup_node(glb_node)

	save_mgr.call(&"reset_to_new_game")
	var sched: Variant = StudentScheduleServiceScript.new()
	var ctx_clean := {"save_manager": save_mgr, "mod_loader": mod_loader}
	var locked_yuuka_m: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 1, "MORNING", ctx_clean)
	if not check(not (locked_yuuka_m.get("frequent", []) as Array).has("yuuka"), "Locked Yuuka must NOT be forced as Schale Office frequent visitor"):
		fail_cleanup.call()
		return

	save_mgr.call(&"unlock_hub_student", "yuuka")
	save_mgr.call(&"unlock_hub_student", "kazusa")
	save_mgr.call(&"unlock_hub_student", "hina")
	save_mgr.call(&"unlock_hub_student", "haruna")
	var unlocked_yuuka_m: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 1, "MORNING", ctx_clean)
	var unlocked_yuuka_a: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 1, "AFTERNOON", ctx_clean)
	if not check(
		(unlocked_yuuka_m.get("frequent", []) as Array).has("yuuka")
		and (unlocked_yuuka_a.get("frequent", []) as Array).has("yuuka"),
		"Unlocked Yuuka must appear as frequent Schale Office visitor in MORNING & AFTERNOON"
	):
		fail_cleanup.call()
		return

	var valid_zones := ["SCHALE_OFFICE", "abydos_academy", "millennium_tower", "trinity_campus", "gehenna_district"]
	for day_idx in range(1, 8):
		for sess in ["MORNING", "AFTERNOON", "EVENING", "NIGHT"]:
			var office_snap: Dictionary = sched.get_zone_students("SCHALE_OFFICE", day_idx, sess, ctx_clean)
			if not check((office_snap.get("all_present", []) as Array).size() <= 6, "SCHALE_OFFICE expected cap must remain <= 6"):
				fail_cleanup.call()
				return
			for bsid in StudentCatalogServiceScript.BUILTIN_STUDENT_IDS:
				var loc: String = str(sched.get_student_location(bsid, day_idx, sess, ctx_clean))
				if not check(valid_zones.has(loc), "Unlocked student '%s' must resolve to a real 3D hub zone on D%d %s, got '%s'" % [bsid, day_idx, sess, loc]):
					fail_cleanup.call()
					return

	# Mod schedule/*.json enabled:false and override_sessions
	var mod_sched_dir := TEMP_MOD_ROOT.path_join("mod_sched")
	_write_text(mod_sched_dir.path_join("mod_info.json"), '{"id":"mod_sched","name":"Sched Override","version":"1.0.0"}')
	_write_text(mod_sched_dir.path_join("schedule/yuuka.json"), '{"frequent_visitors":[{"student_id":"yuuka","enabled":false}]}')
	mod_loader.set(&"mod_root_dir", TEMP_MOD_ROOT)
	mod_loader.call(&"scan_and_load_mods")
	var disabled_y: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 1, "MORNING", ctx_clean)
	if not check(not (disabled_y.get("frequent", []) as Array).has("yuuka"), "Mod schedule/*.json enabled:false must disable Yuuka frequent office rule"):
		fail_cleanup.call()
		return

	_write_text(mod_sched_dir.path_join("schedule/yuuka.json"), '{"frequent_visitors":[{"student_id":"yuuka","enabled":true,"sessions":["NIGHT"]}]}')
	mod_loader.call(&"scan_and_load_mods")
	var ov_y_m: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 1, "MORNING", ctx_clean)
	var ov_y_n: Dictionary = sched.get_zone_students("SCHALE_OFFICE", 1, "NIGHT", ctx_clean)
	if not check(not (ov_y_m.get("frequent", []) as Array).has("yuuka") and (ov_y_n.get("frequent", []) as Array).has("yuuka"), "Mod override_sessions must move Yuuka frequent sessions strictly to NIGHT"):
		fail_cleanup.call()
		return

	_rm_dir_recursive(mod_sched_dir)
	mod_loader.call(&"scan_and_load_mods")

	# ------------------------------------------------------------------
	# 3. ShopUIThemeApplier, SupplyShop, RamenShop Generalized Venues & Bounds
	# ------------------------------------------------------------------
	if not check(
		HubCatalogServiceScript.normalize_shop_id("trinity_sweets_cafe") == "trinity_tea_sweets"
		and HubCatalogServiceScript.normalize_shop_id("gehenna_gourmet_stall") == "gehenna_spice_market"
		and HubCatalogServiceScript.normalize_venue_id("trinity_tea_sweets") == "trinity_sweets_cafe"
		and HubCatalogServiceScript.normalize_venue_id("gehenna_spice_market") == "gehenna_gourmet_stall",
		"HubCatalogService shop/venue ID alias normalization must work cleanly"
	):
		fail_cleanup.call()
		return

	var hcat: Variant = HubCatalogServiceScript.new()
	var mil_alloy: Dictionary = hcat.get_shop_item_def("rare_alloy", "millennium_tech_shop", mod_loader)
	var ang_alloy: Dictionary = hcat.get_shop_item_def("rare_alloy", "angel24", mod_loader)
	if not check(int(mil_alloy.get("price", 0)) == 180 and int(ang_alloy.get("price", 0)) == 260, "rare_alloy must cost 180 Cr at Millennium vs 260 Cr at Angel 24"):
		fail_cleanup.call()
		return

	save_mgr.set(&"credits", 5000)
	dcm.set(&"current_day", 3)
	dcm.set(&"max_ap", 120)
	dcm.set(&"current_ap", 80)

	var vp := SubViewport.new()
	vp.size = Vector2i(1152, 648)
	root.add_child(vp)

	var sup_packed := load("res://scenes/ui/supply_shop_overlay.tscn") as PackedScene
	var sup_ov: Node = sup_packed.instantiate()
	vp.add_child(sup_ov)
	await _flush_frames(2)

	sup_ov.call(&"open_shop", save_mgr, "millennium_tech_shop", mod_loader)
	await _flush_frames(1)
	var mil_theme: Dictionary = sup_ov.get(&"last_theme_result") as Dictionary
	var sup_panel := sup_ov.find_child("ShopPanel", true, false) as Control
	if not check(
		bool(mil_theme.get("applied", false))
		and bool(mil_theme.get("dark_panel", false))
		and str(mil_theme.get("badge_text", "")) == "✦ MILLENNIUM TECH SUPPLY ✦"
		and sup_panel != null
		and sup_panel.size.x <= 1152.0
		and sup_panel.size.y <= 648.0,
		"SupplyShopOverlay millennium_tech_shop must apply dark Seminar theme and stay within 1152x648"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	sup_ov.call(&"open_shop", save_mgr, "trinity_tea_sweets", mod_loader)
	await _flush_frames(1)
	var tri_theme: Dictionary = sup_ov.get(&"last_theme_result") as Dictionary
	if not check(
		bool(tri_theme.get("applied", false))
		and not bool(tri_theme.get("dark_panel", true))
		and str(tri_theme.get("badge_text", "")) == "✦ TRINITY TEA & SWEETS ✦",
		"SupplyShopOverlay trinity_tea_sweets must reset dark state and apply pastel light theme cleanly"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	sup_ov.call(&"open_shop", save_mgr, "angel24", mod_loader)
	await _flush_frames(1)
	var ang_theme: Dictionary = sup_ov.get(&"last_theme_result") as Dictionary
	if not check(
		bool(ang_theme.get("applied", false))
		and not bool(ang_theme.get("dark_panel", true))
		and str(ang_theme.get("badge_text", "")) == "✦ ANGEL 24 • SCHALE 1F ✦",
		"Switching back to angel24 must restore Angel 24 Schale theme without cross-leak"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	sup_ov.call(&"open_shop", save_mgr, "themeless_custom_shop", mod_loader)
	await _flush_frames(1)
	var none_theme: Dictionary = sup_ov.get(&"last_theme_result") as Dictionary
	var badge_after := sup_ov.find_child("ShopBadgeLabel", true, false) as Label
	if not check(not bool(none_theme.get("applied", true)) and (badge_after == null or not badge_after.visible), "Shop without ui_theme must cleanly reset theme overrides and hide badge"):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	# Mod shops/*.json with custom Theme .tres + banner PNG
	var custom_theme_path := TEMP_MOD_ROOT.path_join("custom_shop_theme.tres")
	var custom_banner_path := TEMP_MOD_ROOT.path_join("shop_banner.png")
	var custom_theme := Theme.new()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEMP_MOD_ROOT))
	ResourceSaver.save(custom_theme, custom_theme_path)
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.95, 0.55, 0.72, 1.0))
	img.save_png(ProjectSettings.globalize_path(custom_banner_path))

	var mod_shop_dir := TEMP_MOD_ROOT.path_join("mod_shop")
	_write_text(mod_shop_dir.path_join("mod_info.json"), '{"id":"mod_shop","name":"Custom Shop Theme","version":"1.0.0"}')
	_write_text(mod_shop_dir.path_join("shops/trinity_tea_sweets.json"), '{"shop_id":"trinity_tea_sweets","ui_theme":{"header_title":"TRINITY MOD TEA HOUSE","theme_resource_path":"%s","banner_texture_path":"%s","accent_color":"#FF55AA","panel_bg_color":"#FFF4FA","header_bg_color":"#4A193A","title_color":"#FFFFFF"}}' % [custom_theme_path, custom_banner_path])
	mod_loader.call(&"scan_and_load_mods")

	sup_ov.call(&"open_shop", save_mgr, "trinity_tea_sweets", mod_loader)
	await _flush_frames(1)
	var applied_mod_theme: Theme = (sup_ov as Control).theme
	var mod_tri_theme: Dictionary = sup_ov.get(&"last_theme_result") as Dictionary
	var b_rect := sup_ov.find_child("ShopBannerRect", true, false) as TextureRect
	var st_lbl := sup_ov.find_child("ShopTitleLabel", true, false) as Label
	if not check(
		bool(mod_tri_theme.get("used_theme_resource", false))
		and bool(mod_tri_theme.get("banner_loaded", false))
		and b_rect != null and b_rect.visible and b_rect.texture != null
		and st_lbl != null and st_lbl.text == "TRINITY MOD TEA HOUSE",
		"Mod shops/*.json must load custom .tres Theme, banner PNG, and title"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	sup_ov.call(&"open_shop", save_mgr, "angel24", mod_loader)
	await _flush_frames(1)
	var reset_ang_theme: Dictionary = sup_ov.get(&"last_theme_result") as Dictionary
	if not check(
		(sup_ov as Control).theme != applied_mod_theme
		and not bool(reset_ang_theme.get("used_theme_resource", true))
		and (b_rect == null or not b_rect.visible),
		"Switching back to Angel 24 must remove custom Theme .tres and hide banner"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	_rm_dir_recursive(TEMP_MOD_ROOT)
	mod_loader.call(&"scan_and_load_mods")

	# Generalized RamenShopOverlay venues & shared daily +15 AP cap
	var ram_packed := load("res://scenes/ui/ramen_shop_overlay.tscn") as PackedScene
	var ram_ov: Node = ram_packed.instantiate()
	vp.add_child(ram_ov)
	await _flush_frames(2)

	ram_ov.call(&"open_venue", "trinity_sweets_cafe", save_mgr, dcm, mod_loader)
	await _flush_frames(1)
	var ram_panel := ram_ov.find_child("RamenPanel", true, false) as Control
	var d_tri: Dictionary = ram_ov.call(&"order_dine_in", "kazusa", save_mgr, dcm, mod_loader) as Dictionary
	if not check(
		str(ram_ov.get(&"active_venue_id")) == "trinity_sweets_cafe"
		and bool(d_tri.get("ok", false))
		and int(d_tri.get("ap_restored", 0)) == 15
		and int(dcm.get(&"current_ap")) == 95
		and bool((d_tri.get("venue_bonus", {}) as Dictionary).get("matched", false))
		and ram_panel != null and ram_panel.size.x <= 1152.0 and ram_panel.size.y <= 648.0,
		"Trinity sweets cafe dine-in must restore +15 AP, match Trinity bonus for Kazusa, and stay within 1152x648"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	ram_ov.call(&"open_venue", "gehenna_gourmet_stall", save_mgr, dcm, mod_loader)
	await _flush_frames(1)
	var d_geh: Dictionary = ram_ov.call(&"order_dine_in", "haruna", save_mgr, dcm, mod_loader) as Dictionary
	if not check(
		str(ram_ov.get(&"active_venue_id")) == "gehenna_gourmet_stall"
		and bool(d_geh.get("ok", false))
		and int(d_geh.get("ap_restored", -1)) == 0
		and int(dcm.get(&"current_ap")) == 95
		and bool((d_geh.get("venue_bonus", {}) as Dictionary).get("matched", false)),
		"Same-day dine-in across different venue must enforce shared daily +15 AP cap (no double AP)"
	):
		_cleanup_node(vp)
		fail_cleanup.call()
		return

	_cleanup_node(vp)
	await _flush_frames(2)

	# ------------------------------------------------------------------
	# 4. Economy Ratio, New Zone Quests, Roguelike Caps, 4 New Combat Strikers & Orphans
	# ------------------------------------------------------------------
	var econ: Variant = EconomyComfortServiceScript.new()
	var short_prev: Dictionary = econ.preview_work_shift("short_shift", 500)
	var long_prev: Dictionary = econ.preview_work_shift("long_shift", 500)
	var short_ratio: float = float(short_prev.get("credits_reward", 0)) / maxf(1.0, float(short_prev.get("ap_cost", 15)))
	var long_ratio: float = float(long_prev.get("credits_reward", 0)) / maxf(1.0, float(long_prev.get("ap_cost", 30)))
	if not check(short_prev.get("credits_reward", 0) == 700 and long_prev.get("credits_reward", 0) == 1500 and SortieDispatchServiceScript.MISSION_CATALOG.size() == 7, "Work shifts 700/1500 Cr and 7 missions required"):
		fail_cleanup.call()
		return
	for m in SortieDispatchServiceScript.MISSION_CATALOG:
		var m_ap: float = float(m.get("ap_cost", 20))
		var m_cr: float = float(m.get("reward_credits", 0))
		var m_ritems: Variant = m.get("reward_items", {})
		if not check(
			(m_cr / m_ap) < short_ratio
			and (m_cr / m_ap) < long_ratio
			and (m_ritems is Dictionary)
			and not (m_ritems as Dictionary).is_empty(),
			"Mission '%s' Cr/AP (%.2f) must be lower than Sensei Desk work (%.2f / %.2f) and include reward_items" % [str(m.get("id", "")), m_cr / m_ap, short_ratio, long_ratio]
		):
			fail_cleanup.call()
			return

	var qsvc: Variant = ZoneQuestServiceScript.new()
	var all_qs: Array[Dictionary] = qsvc.get_all_quests(mod_loader)
	var qids: Array[String] = []
	for qd in all_qs:
		qids.append(str(qd.get("quest_id", "")))
	if not check(qids.has("millennium_lab_parts") and qids.has("trinity_sweet_delivery") and qids.has("gehenna_gourmet_patrol"), "ZoneQuestService must include the 3 new district quests"):
		fail_cleanup.call()
		return

	# RoguelikeCardManager distinct sync + caps + unpicked roll priority
	var rcm: Variant = RoguelikeCardManagerScript.new()
	var pm: Variant = ProgressionManagerScript.new()
	var all_test_unlocks: Array[String] = []
	for uk in RoguelikeCardManagerScript.UNLOCKABLE_CARD_DEFINITIONS.keys():
		all_test_unlocks.append(str(uk))
	for bsid in StudentCatalogServiceScript.BUILTIN_STUDENT_IDS:
		var prof_b: Dictionary = StudentCatalogServiceScript._BUILTIN_PROFILES[bsid]
		var bqs: Variant = prof_b.get("bond_quests", {})
		if bqs is Dictionary:
			for gl in (bqs as Dictionary).keys():
				var qcard: String = str((bqs as Dictionary)[gl].get("reward_card_id", ""))
				if not qcard.is_empty():
					all_test_unlocks.append(qcard)
	for ucid in all_test_unlocks:
		pm.unlock_horizontal_option("", "ROGUELIKE_CARD", ucid)
	rcm.sync_unlocked_cards(pm)
	if not check(rcm.card_pool.size() == 6 + all_test_unlocks.size(), "All mission + bond quest cards must sync into RoguelikeCardManager pool cleanly"):
		fail_cleanup.call()
		return

	# Verify cap enforcement
	rcm.apply_buff("millennium_overclock")
	rcm.apply_buff("millennium_overclock")
	rcm.apply_buff("millennium_overclock")
	rcm.apply_buff("cost_regen")
	rcm.apply_buff("trinity_tea_grace")
	rcm.apply_buff("trinity_tea_grace")
	rcm.apply_buff("trinity_tea_grace")
	rcm.apply_buff("abydos_sandstorm_drill")
	rcm.apply_buff("abydos_sandstorm_drill")
	rcm.apply_buff("abydos_sandstorm_drill")
	rcm.apply_buff("armor_shredder")
	rcm.apply_buff("armor_shredder")
	rcm.apply_buff("armor_shredder")
	rcm.apply_buff("gehenna_flame_barrage")
	rcm.apply_buff("gehenna_flame_barrage")
	rcm.apply_buff("gehenna_flame_barrage")
	var caps_totals: Dictionary = rcm.get_aggregated_buff_totals()
	if not check(
		is_equal_approx(float(caps_totals.get("COST_RATE", 0.0)), 0.80)
		and is_equal_approx(float(caps_totals.get("DEF_UP", 0.0)), 0.50)
		and is_equal_approx(float(caps_totals.get("HEAL_POWER", 0.0)), 0.60)
		and is_equal_approx(float(caps_totals.get("MOVE_SPEED", 0.0)), 0.40)
		and is_equal_approx(float(caps_totals.get("PENETRATION", 0.0)), 2.0)
		and is_equal_approx(float(caps_totals.get("AOE_DMG", 0.0)), 0.50),
		"RoguelikeCardManager BUFF_CAPS must hard-cap stacked buff totals"
	):
		fail_cleanup.call()
		return

	var fresh_rcm: Variant = RoguelikeCardManagerScript.new()
	fresh_rcm.apply_buff("fire_rounds")
	fresh_rcm.apply_buff("cost_regen")
	fresh_rcm.apply_buff("tank_reflect")
	var rolled: Array = fresh_rcm.roll_cards(3)
	var rolled_ids: Array[String] = []
	for rc in rolled:
		rolled_ids.append(str(rc.get("id", "")))
	if not check(rolled_ids.size() == 3 and not rolled_ids.has("fire_rounds") and not rolled_ids.has("cost_regen") and not rolled_ids.has("tank_reflect"), "roll_cards(3) must prioritize unpicked cards before repeats"):
		fail_cleanup.call()
		return

	# Live CombatArena test: 4 new Strikers, EX skills, MAX_HP draft cap, 10 Cr/kill + reward_items, 5 Cr defeat
	save_mgr.call(&"reset_to_new_game")
	dcm.set(&"current_ap", 100)
	var dispatch: Variant = SortieDispatchServiceScript.new()
	var test_strikers: Array[String] = ["yuuka", "kazusa", "hina", "haruna"]
	var test_specials: Array[String] = ["hibiki", "serina"]
	var empty_mods: Array[String] = []
	var launch_res: Dictionary = dispatch.validate_and_launch_sortie(
		"millennium_security_drill",
		test_strikers,
		test_specials,
		empty_mods,
		dcm,
		ztm,
		"res://scenes/hub/zones/millennium_tower.tscn",
		false
	)
	if not check(bool(launch_res.get("ok", false)) and str(launch_res["config"].get("return_spawn", "")) == "millennium_lab", "Launch sortie returning to millennium_tower must default return_spawn to millennium_lab"):
		fail_cleanup.call()
		return

	var arena_packed := load("res://scenes/combat/combat_arena.tscn") as PackedScene
	var arena: Node = arena_packed.instantiate()
	root.add_child(arena)
	await _flush_frames(2)

	var sq_units: Array = arena.get(&"squad_units") as Array
	if not check(sq_units.size() == 4, "CombatArena must spawn all 4 new district Strikers"):
		_cleanup_node(arena)
		fail_cleanup.call()
		return
	var spawned_ids: Array[String] = []
	var yuuka_unit: Node = null
	for su in sq_units:
		var ud: Variant = su.get(&"unit_data")
		if ud != null:
			var sid_u: String = str(ud.get(&"id"))
			spawned_ids.append(sid_u)
			if sid_u == "yuuka":
				yuuka_unit = su
	if not check(spawned_ids.has("yuuka") and spawned_ids.has("kazusa") and spawned_ids.has("hina") and spawned_ids.has("haruna") and yuuka_unit != null, "Squad must contain yuuka, kazusa, hina, haruna"):
		_cleanup_node(arena)
		fail_cleanup.call()
		return

	var ex_sys: Variant = arena.get(&"ex_skill_system")
	var reg_sk_ids: Array[String] = []
	var qed_skill: Variant = null
	for sk in (ex_sys.get(&"registered_skills") as Array):
		var skid: String = str(sk.get(&"id"))
		reg_sk_ids.append(skid)
		if skid == "ex_qed_barrier":
			qed_skill = sk
	if not check(reg_sk_ids.has("ex_qed_barrier") and reg_sk_ids.has("ex_sweet_finale") and reg_sk_ids.has("ex_ishboshet") and reg_sk_ids.has("ex_piercing_gourmet") and qed_skill != null, "All 4 new Striker EX skills must be registered"):
		_cleanup_node(arena)
		fail_cleanup.call()
		return

	# MAX_HP draft application + hard cap (+45%) without compounding
	var arena_cm: Variant = arena.get(&"card_manager")
	arena_cm.sync_unlocked_cards(pm)
	_cleanup_node(pm)
	pm = null
	var base_yuuka_hp: int = int(yuuka_unit.get(&"max_hp"))
	var bless_def: Dictionary = (RoguelikeCardManagerScript.UNLOCKABLE_CARD_DEFINITIONS["shittim_blessing"] as Dictionary).duplicate(true)
	var draft_arr: Array[Dictionary] = [bless_def]
	arena.set(&"current_draft_cards", draft_arr)
	var drafted_ok: bool = bool(arena.call(&"select_draft_card", 0))
	if not check(drafted_ok and int(yuuka_unit.get(&"max_hp")) == int(round(float(base_yuuka_hp) * 1.15)), "Drafting shittim_blessing must apply +15%% MAX_HP immediately"):
		_cleanup_node(arena)
		fail_cleanup.call()
		return
	arena_cm.apply_buff("shittim_blessing")
	arena_cm.apply_buff("shittim_blessing")
	arena_cm.apply_buff("shittim_blessing")
	arena.call(&"apply_roguelike_card_effects_to_squad")
	if not check(int(yuuka_unit.get(&"max_hp")) == int(round(float(base_yuuka_hp) * 1.45)), "Stacking 4x MAX_HP cards must cap strictly at +45%% from base without compounding"):
		_cleanup_node(arena)
		fail_cleanup.call()
		return

	# Yuuka EX self-heal & temporary DEF buff
	yuuka_unit.call(&"take_damage", 500)
	var hp_after_hit: int = int(yuuka_unit.get(&"current_hp"))
	arena.call(&"_on_ex_skill_activated", qed_skill, yuuka_unit.get(&"position"))
	if not check(int(yuuka_unit.get(&"current_hp")) == hp_after_hit + 320 and is_equal_approx(float(yuuka_unit.get(&"temp_def_mult")), 1.35), "Yuuka EX Q.E.D. Barrier must self-heal +320 HP and set temp_def_mult=1.35"):
		_cleanup_node(arena)
		fail_cleanup.call()
		return

	# Victory reward formula: reward_credits(800) + 10*10 = 900 + mission reward_items
	arena.set(&"run_enemies_killed", 10)
	arena.call(&"_finish_run", true)
	var loot_win: Dictionary = arena.get(&"run_collected_loot") as Dictionary
	if not check(
		int(arena.get(&"run_credits_earned")) == 900
		and int(loot_win.get("millennium_microchip", 0)) >= 2
		and int(loot_win.get("rare_alloy", 0)) >= 1,
		"Victory must award reward_credits + 10*kills and grant mission reward_items"
	):
		_cleanup_node(arena)
		fail_cleanup.call()
		return

	_cleanup_node(arena)
	await _flush_frames(2)

	# Defeat reward formula: 5 Cr/kill
	var d_res: Dictionary = dispatch.validate_and_launch_sortie("schale_patrol_normal", test_strikers, test_specials, empty_mods, dcm, ztm, "", false)
	if not check(bool(d_res.get("ok", false)), "Second launch must succeed"):
		fail_cleanup.call()
		return
	var arena2: Node = arena_packed.instantiate()
	root.add_child(arena2)
	await _flush_frames(2)
	arena2.set(&"run_enemies_killed", 10)
	arena2.call(&"_finish_run", false)
	if not check(int(arena2.get(&"run_credits_earned")) == 50, "Defeat must award 5 Cr per enemy killed (50 for 10 kills)"):
		_cleanup_node(arena2)
		fail_cleanup.call()
		return
	_cleanup_node(arena2)
	await _flush_frames(2)

	_restore_autoloads(save_mgr, dcm, settings_mgr, mod_loader, ztm, orig_saved_state, orig_day, orig_hour, orig_ap, orig_max_ap, orig_max_students, orig_ml_root, orig_sync)
	await _flush_frames(2)
	if not check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= baseline_orphans, "Full Sub-project 4 test suite must leave 0 orphan nodes"):
		return

	_completed = true
