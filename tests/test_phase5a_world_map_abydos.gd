# tests/test_phase5a_world_map_abydos.gd
extends SceneTree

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
	print("PASS: test_phase5a_world_map_abydos")
	quit(0)

func _cleanup_node(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	n.free()

func _run_tests() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var ztm: Node = root.get_node_or_null("ZoneTransitionManager")
	if not check(save_mgr != null and dcm != null and settings_mgr != null and ztm != null, "Required autoloads must be present"):
		return

	var orig_max_students: int = int(settings_mgr.get(&"max_active_students"))
	var orig_zone_id: String = str(save_mgr.get(&"current_zone")) if &"current_zone" in save_mgr else "schale_building"

	# 1. StudentCatalogService + HubCatalogService + SaveManager state
	var cat_script := load("res://scripts/hub/StudentCatalogService.gd") as GDScript
	var hub_cat_script := load("res://scripts/hub/HubCatalogService.gd") as GDScript
	var world_cat_script := load("res://scripts/hub/WorldMapCatalog.gd") as GDScript
	var sortie_script := load("res://scripts/combat/SortieDispatchService.gd") as GDScript
	var cu_script := load("res://scripts/combat/CombatUnit.gd") as GDScript
	if not check(cat_script != null and hub_cat_script != null and world_cat_script != null and sortie_script != null and cu_script != null, "Phase 5A core scripts must load"):
		return

	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")

	var catalog = cat_script.new()
	var abydos_ids: Array[String] = catalog.get_school_student_ids("ABYDOS", null)
	if not check(abydos_ids.size() == 5 and abydos_ids.has("nonomi") and abydos_ids.has("ayane") and abydos_ids.has("hoshino"), "ABYDOS school must contain 5 Foreclosure students incl. Nonomi & Ayane"):
		return

	var schale_init_ids: Array[String] = catalog.get_schale_office_visitor_ids(save_mgr, null)
	if not check(schale_init_ids.size() == 6 and not schale_init_ids.has("nonomi") and not schale_init_ids.has("ayane"), "Initial Schale visitor pool must stay at 6 students before Abydos unlock"):
		return

	save_mgr.call(&"unlock_hub_student", "nonomi")
	var schale_after_unlock: Array[String] = catalog.get_schale_office_visitor_ids(save_mgr, null)
	if not check(schale_after_unlock.size() == 7 and schale_after_unlock.has("nonomi"), "unlock_hub_student('nonomi') must add Nonomi to Schale Office rotation"):
		return

	var hub_cat = hub_cat_script.new()
	var gc_shop: Dictionary = hub_cat.get_shop_item_def("gold_card")
	var at_shop: Dictionary = hub_cat.get_shop_item_def("antique_teacup")
	if not check(not gc_shop.is_empty() and not at_shop.is_empty(), "Angel 24 shop must stock gold_card and antique_teacup"):
		return
	if not check(not catalog.get_item_meta("jumbo_chashu_ramen").is_empty() and not catalog.get_item_meta("desert_relic").is_empty(), "Item catalog must include jumbo_chashu_ramen and desert_relic"):
		return

	# Reset before scene/combat tests
	save_mgr.call(&"reset_to_new_game")

	# 2. CombatUnit temporary ATK/DEF buffs + Nonomi/Ayane EX skills + Sortie abydos_desert_defense
	var test_unit: Node3D = cu_script.new()
	var td := StudentData.new()
	td.id = "test_unit"
	td.base_hp = 1000
	td.base_atk = 100
	td.base_def = 100
	test_unit.call(&"setup", td)
	test_unit.call(&"apply_temporary_buff", 1.20, 1.25, 2.0)
	if not check(test_unit.call(&"get_effective_atk") == 120 and test_unit.call(&"get_effective_def") == 125, "Temporary buff must boost effective ATK/DEF"):
		_cleanup_node(test_unit)
		return
	test_unit.call(&"tick_temporary_buff", 2.5)
	if not check(test_unit.call(&"get_effective_atk") == 100 and test_unit.call(&"get_effective_def") == 100, "Temporary buff must expire cleanly after duration"):
		_cleanup_node(test_unit)
		return
	_cleanup_node(test_unit)

	var sortie_svc = sortie_script.new()
	var desert_mission: Dictionary = sortie_svc.get_mission_by_id("abydos_desert_defense")
	if not check(not desert_mission.is_empty() and int(desert_mission.get("ap_cost", 0)) == 25, "abydos_desert_defense mission must exist with 25 AP cost"):
		return

	ztm.pending_combat_config = {
		"mission_id": "abydos_desert_defense",
		"striker_ids": ["hoshino", "shiroko", "serika", "nonomi"],
		"special_ids": ["hanae", "ayane"],
		"challenge_modifiers": [],
		"return_scene": "res://scenes/hub/zones/abydos_academy.tscn",
		"return_spawn": "abydos_clubroom",
	}
	var arena_packed := load("res://scenes/combat/combat_arena.tscn") as PackedScene
	var arena := arena_packed.instantiate()
	root.add_child(arena)
	await process_frame

	var nonomi_unit: CombatUnit = null
	for su in arena.squad_units:
		if su.unit_data != null and su.unit_data.id == "nonomi":
			nonomi_unit = su
			break
	if not check(nonomi_unit != null and nonomi_unit.weapon_class == "MG", "Arena must spawn Nonomi with MG weapon_class"):
		_cleanup_node(arena)
		return

	var ayane_skill: SkillData = null
	var nonomi_skill: SkillData = null
	for sk in arena.ex_skill_system.registered_skills:
		if sk.caster_id == "ayane":
			ayane_skill = sk
		elif sk.caster_id == "nonomi":
			nonomi_skill = sk
	if not check(ayane_skill != null and ayane_skill.effect_type == "HEAL_BUFF" and nonomi_skill != null and nonomi_skill.aoe_shape == "CONE", "Ayane HEAL_BUFF & Nonomi CONE skills must be registered"):
		_cleanup_node(arena)
		return

	nonomi_unit.current_hp = maxi(1, nonomi_unit.max_hp - 400)
	var hp_before_ayane: int = nonomi_unit.current_hp
	arena._on_ex_skill_activated(ayane_skill, nonomi_unit.position)
	if not check(nonomi_unit.current_hp > hp_before_ayane and float(nonomi_unit.temp_atk_mult) > 1.0 and float(nonomi_unit.temp_def_mult) > 1.0, "Ayane Air-Drop Supply must heal strikers and grant temporary ATK/DEF buffs"):
		_cleanup_node(arena)
		return
	if not check(str(arena.active_run_config.get("return_spawn", "")) == "abydos_clubroom", "Arena must preserve abydos_clubroom return_spawn"):
		_cleanup_node(arena)
		return
	_cleanup_node(arena)
	await process_frame

	# 3. WorldMapCatalog + PhoneOS 2D Map + 2-click curfew guard
	if not check(is_equal_approx(world_cat_script.get_travel_hours("schale_building", "schale_office"), 0.0), "Intra-Schale travel must cost 0.0h"):
		return
	if not check(is_equal_approx(world_cat_script.get_travel_hours("schale_building", "abydos_academy"), 0.5), "Cross-district travel Schale <-> Abydos must cost +0.5h"):
		return
	if not check(bool(world_cat_script.get_zone_def("gehenna_district").get("unlocked", false)), "Gehenna district must be unlocked in Sub-project 4"):
		return

	var phone_packed := load("res://scenes/ui/phone_os.tscn") as PackedScene
	var phone := phone_packed.instantiate() as PhoneOSManager
	root.add_child(phone)
	await process_frame

	phone.open_tab("MAP")
	phone.set_current_hub_zone("schale_building")
	if not check(phone.find_child("MapPin_abydos_academy", true, false) != null and phone.find_child("MapPin_gehenna_district", true, false) != null, "PhoneOS MapCanvas must populate 2D pin buttons"):
		_cleanup_node(phone)
		return
	phone.select_map_zone("locked_unknown_zone", dcm)
	if not check(not phone.request_fast_travel("locked_unknown_zone", "", dcm), "Locked/unknown district must reject fast travel"):
		_cleanup_node(phone)
		return

	var travel_log: Array = []
	phone.fast_travel_spawn_requested.connect(func(zid: String, sid: String) -> void: travel_log.append([zid, sid]))
	dcm.set(&"current_hour", 2.6)
	var first_try: bool = phone.request_fast_travel("abydos_academy", "ramen_stall", dcm)
	if not check(not first_try and travel_log.is_empty(), "First travel attempt near 03:00 AM curfew must warn and wait for confirmation click"):
		_cleanup_node(phone)
		return
	var second_try: bool = phone.request_fast_travel("abydos_academy", "ramen_stall", dcm)
	if not check(second_try and travel_log.size() == 1 and travel_log[0][0] == "abydos_academy" and travel_log[0][1] == "ramen_stall", "Second travel click must confirm fast travel with spawn point ID"):
		_cleanup_node(phone)
		return
	_cleanup_node(phone)
	await process_frame

	# 4. Abydos Academy Scene, Visitor Cap, Bus Stop, Taskboard, Master Shiba, RamenShopOverlay & DailyPickups
	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")
	save_mgr.set(&"credits", 1000)
	dcm.set(&"current_ap", 60)
	settings_mgr.set(&"max_active_students", 3)

	var abydos_packed := load("res://scenes/hub/zones/abydos_academy.tscn") as PackedScene
	var abydos := abydos_packed.instantiate() as HubSceneController
	root.add_child(abydos)
	await process_frame

	if not check(abydos.current_zone_id == "abydos_academy" and str(save_mgr.get(&"current_zone")) == "abydos_academy", "Loading abydos_academy.tscn must register zone and SaveManager.current_zone"):
		_cleanup_node(abydos)
		return
	if not check(bool(save_mgr.call(&"is_hub_student_unlocked", "nonomi")) and bool(save_mgr.call(&"is_hub_student_unlocked", "ayane")), "Visiting Abydos must unlock Nonomi and Ayane for Schale"):
		_cleanup_node(abydos)
		return

	var sched_svc: Variant = preload("res://scripts/hub/StudentScheduleService.gd").new()
	var office_duty_ids: Array = sched_svc.get_zone_students("SCHALE_OFFICE", 1, "MORNING", {"save_manager": save_mgr}).get("all_present", [])
	var spawned: Array[Node] = abydos.get_spawned_visitors()
	if not check(spawned.size() == 3, "Abydos visitor spawn count must respect SettingsManager.max_active_students cap (3)"):
		_cleanup_node(abydos)
		return
	for npc in spawned:
		var sid: String = str(npc.get(&"student_id"))
		var prof: Dictionary = catalog.get_student_profile(sid, null)
		if not check(str(prof.get("school", "")) == "ABYDOS", "Abydos zone must only spawn ABYDOS school students, found: " + sid):
			_cleanup_node(abydos)
			return
		if not check(not office_duty_ids.has(sid), "Abydos visitor '%s' must not simultaneously appear in SCHALE_OFFICE" % sid):
			_cleanup_node(abydos)
			return

	# Bus Stop & Taskboard
	abydos.bus_stop_station.call(&"interact")
	if not check(abydos.phone_os.is_open and abydos.phone_os.active_tab == "MAP", "Abydos BUS_STOP must open PhoneOS MAP tab"):
		_cleanup_node(abydos)
		return
	abydos.phone_os.toggle()

	abydos.abydos_taskboard_station.call(&"interact")
	if not check(abydos.phone_os.is_open and abydos.phone_os.active_tab == "MISSIONS" and abydos.phone_os.get_selected_mission_id() == "abydos_desert_defense", "ABYDOS_TASKBOARD must select abydos_desert_defense and open MISSIONS tab"):
		_cleanup_node(abydos)
		return
	abydos.phone_os.toggle()

	# Master Shiba -> ClerkInteractionOverlay -> RamenShopOverlay
	abydos.shiba_clerk.call(&"interact")
	if not check(abydos.clerk_interaction_overlay.is_open and abydos.clerk_interaction_overlay.last_clerk_type == "SHIBA_RAMEN_CLERK", "Interacting with Master Shiba must open ClerkInteractionOverlay with SHIBA_RAMEN_CLERK type"):
		_cleanup_node(abydos)
		return
	abydos.clerk_interaction_overlay.call(&"trigger_open_shop")
	if not check(abydos.ramen_shop_overlay != null and abydos.ramen_shop_overlay.is_open, "Opening Master Shiba shop must launch RamenShopOverlay"):
		_cleanup_node(abydos)
		return

	var cr_before_ramen: int = int(save_mgr.get(&"credits"))
	var meal1: Dictionary = abydos.ramen_shop_overlay.call(&"order_dine_in_ramen", "serika")
	if not check(bool(meal1.get("ok", false)) and int(save_mgr.get(&"credits")) == cr_before_ramen - 280, "Dine-in Ramen must succeed and spend exactly 280 Cr"):
		_cleanup_node(abydos)
		return
	if not check(int(meal1.get("ap_restored", 0)) == 15 and int(dcm.get(&"current_ap")) == 75, "Dine-in Ramen must restore +15 AP first time today"):
		_cleanup_node(abydos)
		return
	if not check(int(meal1.get("bond_exp_gained", 0)) > 0 and bool(save_mgr.call(&"has_active_dining_buff")), "Dine-in Ramen must grant Bond EXP and activate Dining Buff"):
		_cleanup_node(abydos)
		return
	var meal2: Dictionary = abydos.ramen_shop_overlay.call(&"order_dine_in_ramen", "nonomi")
	if not check(bool(meal2.get("ok", false)) and int(meal2.get("ap_restored", -1)) == 0 and int(dcm.get(&"current_ap")) == 75, "2nd Ramen dine-in same day must not grant +15 AP twice"):
		_cleanup_node(abydos)
		return
	var takeout_res: Dictionary = abydos.ramen_shop_overlay.call(&"buy_takeout_item", "jumbo_chashu_ramen")
	if not check(bool(takeout_res.get("ok", false)) and int(save_mgr.call(&"get_inventory_item_qty", "jumbo_chashu_ramen")) == 1, "Takeout buy_takeout_item must add jumbo_chashu_ramen to SaveManager inventory"):
		_cleanup_node(abydos)
		return
	abydos.ramen_shop_overlay.call(&"close_shop")

	# DailyPickupItem collect + same-day block + next-day respawn
	var wood_pickup := abydos.find_child("Pickup_Wood1", true, false) as Area3D
	if not check(wood_pickup != null, "Abydos must contain Pickup_Wood1"):
		_cleanup_node(abydos)
		return
	var wood_before: int = int(save_mgr.call(&"get_inventory_item_qty", "wood"))
	var p_res1: Dictionary = wood_pickup.call(&"collect_pickup") as Dictionary
	var wood_after: int = int(save_mgr.call(&"get_inventory_item_qty", "wood"))
	if not check(bool(p_res1.get("ok", false)) and wood_after == wood_before + 2 and not wood_pickup.visible and not wood_pickup.monitoring, "Collecting DailyPickupItem must grant quantity, hide node and disable monitoring"):
		_cleanup_node(abydos)
		return
	var p_res2: Dictionary = wood_pickup.call(&"collect_pickup") as Dictionary
	if not check(not bool(p_res2.get("ok", true)) and str(p_res2.get("error", "")) == "ALREADY_COLLECTED", "Cannot recollect same DailyPickupItem on same day"):
		_cleanup_node(abydos)
		return
	dcm.call(&"advance_day")
	await process_frame
	if not check(wood_pickup.visible and wood_pickup.monitoring, "DailyPickupItem must automatically respawn on DayCycleManager.advance_day()"):
		_cleanup_node(abydos)
		return

	# Intra-zone teleport in Abydos
	var tp_ok: bool = abydos.perform_fast_travel("abydos_academy", "abydos_clubroom")
	if not check(tp_ok and abydos.sensei.position.z < -5.0, "Intra-zone fast travel to abydos_clubroom must relocate Sensei inside Clubroom"):
		_cleanup_node(abydos)
		return

	_cleanup_node(abydos)
	await process_frame

	# 5. Save/Load JSON round-trip for new Phase 5A fields + ZoneTransitionManager API check
	var snap: Dictionary = save_mgr.call(&"serialize_game_state")
	save_mgr.call(&"reset_to_new_game")
	save_mgr.call(&"deserialize_game_state", snap)
	if not check(
		str(save_mgr.get(&"current_zone")) == "abydos_academy"
		and bool(save_mgr.call(&"is_hub_student_unlocked", "nonomi"))
		and bool(save_mgr.call(&"is_daily_pickup_collected", "abydos_wood_1", 1))
		and int(save_mgr.get(&"claimed_daily_ramen_ap_day")) == 1,
		"SaveManager serialize/deserialize must preserve Phase 5A zone, unlocked students, pickups & daily ramen AP day"
	):
		return

	var ztm_script := load("res://scripts/hub/ZoneTransitionManager.gd") as GDScript
	var ztm_local: Node = ztm_script.new()
	ztm_local.call(&"transition_to", "res://scenes/hub/zones/abydos_academy.tscn", "ramen_stall")
	var consumed_sp: String = str(ztm_local.call(&"consume_pending_spawn_point_id"))
	ztm_local.free()
	if not check(consumed_sp == "ramen_stall", "ZoneTransitionManager must track and consume pending spawn_point_id"):
		return

	# Restore autoload singletons & verify zero orphans
	settings_mgr.set(&"max_active_students", orig_max_students)
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"current_zone", orig_zone_id)
	dcm.call(&"reset_cycle")
	ztm.call(&"clear_spawn_points")
	ztm.set(&"pending_spawn_point_id", "")
	ztm.set(&"current_scene_path", "")

	await process_frame
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Zero orphan nodes must remain after Phase 5A test suite")
	_completed = true
