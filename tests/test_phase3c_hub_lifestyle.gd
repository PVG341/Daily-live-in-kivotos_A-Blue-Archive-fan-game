# tests/test_phase3c_hub_lifestyle.gd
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

	print("PASS: test_phase3c_hub_lifestyle")
	quit(0)

func _run_tests() -> void:
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var audio_mgr: Node = root.get_node_or_null("AudioManager")
	if not check(dcm != null and save_mgr != null and settings_mgr != null and audio_mgr != null, "Required autoloads including AudioManager must be present"):
		return

	# Snapshot singleton state
	var orig_master: float = float(settings_mgr.get(&"master_volume"))
	var orig_bgm: float = float(settings_mgr.get(&"bgm_volume"))
	var orig_sfx: float = float(settings_mgr.get(&"sfx_volume"))
	var orig_day: int = int(dcm.get(&"current_day"))
	var orig_hour: float = float(dcm.get(&"current_hour"))
	var orig_ap: int = int(dcm.get(&"current_ap"))
	var orig_max_ap: int = int(dcm.get(&"max_ap"))
	var orig_credits: int = int(save_mgr.get(&"credits"))
	var orig_inv: Array = (save_mgr.get(&"inventory") as Array).duplicate(true)
	var orig_owned_furn: Dictionary = (save_mgr.get(&"owned_furniture") as Dictionary).duplicate(true)
	var orig_placed_furn: Array = (save_mgr.get(&"placed_furniture") as Array).duplicate(true)
	var orig_comfort: int = int(save_mgr.get(&"office_comfort_score"))
	var orig_checkin_day: int = int(save_mgr.get(&"claimed_daily_checkin_day"))
	var orig_overflow_day: int = int(save_mgr.get(&"claimed_overflow_gift_day"))
	var orig_starter: bool = bool(save_mgr.get(&"starter_pack_claimed"))
	var orig_bonds: Dictionary = (save_mgr.get(&"bonds") as Dictionary).duplicate(true)
	var orig_bonds_exp: Dictionary = (save_mgr.get(&"bonds_exp") as Dictionary).duplicate(true)

	# 1. AudioManager BGM, temp mod scan & SettingsManager volumes + SettingsMenu sliders
	check(bool(audio_mgr.call(&"play_bgm", "Constant Moderato")), "AudioManager must play builtin Constant Moderato BGM")
	check(str(audio_mgr.get(&"current_track_id")) == "Constant Moderato", "current_track_id must update")
	check(bool(audio_mgr.get(&"is_bgm_playing")) == true, "is_bgm_playing must become true")
	check(not bool(audio_mgr.call(&"play_bgm", "NO_SUCH_TRACK")), "Unknown track ID must return false")

	var tmp_bgm_dir: String = ProjectSettings.globalize_path("res://saves/tmp_phase3c_bgm")
	DirAccess.make_dir_recursive_absolute(tmp_bgm_dir)
	var tmp_wav_path: String = tmp_bgm_dir.path_join("custom_test_theme.wav")
	var wav_file := FileAccess.open(tmp_wav_path, FileAccess.WRITE)
	if check(wav_file != null, "Temp test wav file must be writable"):
		wav_file.store_string("RIFF0000WAVEfmt ")
		wav_file.close()
	var mod_tracks_var: Variant = audio_mgr.call(&"scan_mod_bgm_tracks", tmp_bgm_dir)
	var mod_tracks: Array = mod_tracks_var if mod_tracks_var is Array else []
	check(mod_tracks.size() == 1 and str(mod_tracks[0].get("id", "")) == "mod:custom_test_theme.wav", "Mod BGM scanner must discover external audio files")
	check(bool(audio_mgr.call(&"play_bgm", "mod:custom_test_theme.wav")), "AudioManager must play discovered mod BGM track")
	audio_mgr.call(&"stop_bgm")
	check(bool(audio_mgr.get(&"is_bgm_playing")) == false, "stop_bgm must set is_bgm_playing to false")
	DirAccess.remove_absolute(tmp_wav_path)
	DirAccess.remove_absolute(tmp_bgm_dir)

	settings_mgr.call(&"apply_audio_volumes", 0.55, 1.4, -0.3)
	check(is_equal_approx(float(settings_mgr.get(&"master_volume")), 0.55), "master_volume must update")
	check(is_equal_approx(float(settings_mgr.get(&"bgm_volume")), 1.0), "bgm_volume must clamp <= 1.0")
	check(is_equal_approx(float(settings_mgr.get(&"sfx_volume")), 0.0), "sfx_volume must clamp >= 0.0")
	var sdict: Dictionary = settings_mgr.call(&"to_dict") as Dictionary
	check(sdict.has("master_volume") and sdict.has("bgm_volume") and sdict.has("sfx_volume"), "SettingsManager.to_dict must serialize audio volumes")

	var settings_packed := load("res://scenes/ui/settings_menu.tscn") as PackedScene
	var settings_inst := settings_packed.instantiate() as Control
	check(settings_inst != null, "settings_menu.tscn must instantiate")
	var vbox := settings_inst.get_node_or_null("SettingsPanel/VBoxContainer")
	check(vbox != null and vbox.get_node_or_null("MasterVolumeSlider") is HSlider, "SettingsMenu must expose MasterVolumeSlider")
	check(vbox != null and vbox.get_node_or_null("BGMVolumeSlider") is HSlider, "SettingsMenu must expose BGMVolumeSlider")
	check(vbox != null and vbox.get_node_or_null("SFXVolumeSlider") is HSlider, "SettingsMenu must expose SFXVolumeSlider")
	settings_inst.free()

	# 2. SaveManager economy, AP drink, furniture & Daily Check-in
	save_mgr.set(&"credits", 1500)
	save_mgr.set(&"inventory", [])
	save_mgr.set(&"owned_furniture", {})
	save_mgr.set(&"placed_furniture", [])
	save_mgr.set(&"office_comfort_score", 500)
	save_mgr.set(&"claimed_daily_checkin_day", 0)
	save_mgr.set(&"claimed_overflow_gift_day", 0)
	dcm.set(&"current_day", 1)
	dcm.set(&"current_hour", 7.0)
	dcm.set(&"max_ap", 100)
	dcm.set(&"current_ap", 100)

	check(not bool(save_mgr.call(&"spend_credits", 9999)), "spend_credits must fail if insufficient credits")
	check(bool(save_mgr.call(&"spend_credits", 300)) and int(save_mgr.get(&"credits")) == 1200, "spend_credits must deduct valid cost")
	save_mgr.call(&"add_inventory_item", "ap_drink", 2)
	var ap_full_res: Dictionary = save_mgr.call(&"use_ap_drink", dcm) as Dictionary
	check(not bool(ap_full_res.get("ok", true)) and str(ap_full_res.get("error", "")) == "AP_FULL", "use_ap_drink must reject when AP is already full")
	dcm.set(&"current_ap", 45)
	var ap_use_res: Dictionary = save_mgr.call(&"use_ap_drink", dcm) as Dictionary
	check(bool(ap_use_res.get("ok", false)) and int(dcm.get(&"current_ap")) == 75, "use_ap_drink must restore +30 AP")
	check(int(save_mgr.call(&"get_inventory_item_qty", "ap_drink")) == 1, "use_ap_drink must consume 1 ap_drink")

	var chk1: Dictionary = save_mgr.call(&"claim_daily_checkin", dcm) as Dictionary
	check(bool(chk1.get("ok", false)) and int(save_mgr.get(&"credits")) == 1800, "Daily Check-in must award +600 Credits on day 1")
	var chk2: Dictionary = save_mgr.call(&"claim_daily_checkin", dcm) as Dictionary
	check(not bool(chk2.get("ok", true)) and bool(chk2.get("already_claimed", false)), "Daily Check-in must allow only 1 claim per day")

	save_mgr.call(&"add_furniture_item", "potted_ficus", 2)
	var snap_state: Dictionary = save_mgr.call(&"serialize_game_state") as Dictionary
	check(snap_state.has("owned_furniture") and snap_state.has("placed_furniture") and int(snap_state.get("claimed_daily_checkin_day", 0)) == 1, "serialize_game_state must persist Phase 3C fields")
	save_mgr.set(&"owned_furniture", {})
	save_mgr.set(&"claimed_daily_checkin_day", 0)
	check(bool(save_mgr.call(&"deserialize_game_state", snap_state)), "deserialize_game_state must succeed")
	check(int(save_mgr.call(&"get_furniture_qty", "potted_ficus")) == 2 and int(save_mgr.get(&"claimed_daily_checkin_day")) == 1, "Phase 3C state must survive save/load round-trip")

	# 3. Editor 2D preview visibility check on all new UI .tscn files
	for overlay_path in [
		"res://scenes/ui/supply_shop_overlay.tscn",
		"res://scenes/ui/furniture_crafting_overlay.tscn",
		"res://scenes/ui/office_build_overlay.tscn",
		"res://scenes/ui/rest_sofa_overlay.tscn",
		"res://scenes/ui/clerk_interaction_overlay.tscn",
	]:
		var ov_packed := load(overlay_path) as PackedScene
		if check(ov_packed != null, "New UI scene must load: " + overlay_path):
			var ov_inst := ov_packed.instantiate() as Control
			check(ov_inst != null and ov_inst.visible == true, "UI .tscn root must start visible for Godot Editor 2D view: " + overlay_path)
			ov_inst.free()

	# 4. Live Schale Building Hub: 1F Angel 24 Room & Clerk Sora, Crafting (+0.5h), PhoneOS AP Drink, 12x10 Build Mode [B], Walkable Shittim Chest & Day/Night
	var building_packed := load("res://scenes/hub/zones/schale_building.tscn") as PackedScene
	if not check(building_packed != null, "schale_building.tscn must load cleanly"):
		return
	var building := building_packed.instantiate()
	root.add_child(building)
	await process_frame
	await process_frame

	check(building.find_child("Angel24StoreWing", true, false) != null, "Angel24StoreWing dedicated 1F room must exist in schale_building.tscn")
	check(building.find_child("Angel24StoreDoor", true, false) != null, "Angel24StoreDoor must exist in schale_building.tscn")
	check(building.angel24_clerk != null and building.angel24_clerk.get_interaction_type() == "ANGEL24_CLERK", "Angel24ClerkSora must spawn inside Angel24StoreWing")
	check(building.crafting_station != null and building.crafting_station.get_interaction_type() == "CRAFTING_MACHINE", "CraftingChamberStation must attach to CraftingMachine")
	check(building.rest_sofa_station != null and building.rest_sofa_station.get_interaction_type() == "REST_SOFA", "RestSofaStation must spawn in 2F Office")

	# 4a. Angel 24 Clerk Sora direct-world overlay -> Talk -> Open SupplyShopOverlay -> Buy & Farewell
	building.angel24_clerk.interact()
	var clerk_ov: Control = building.clerk_interaction_overlay
	check(clerk_ov != null and bool(clerk_ov.get(&"is_open")), "Interacting with Angel24ClerkSora must open ClerkInteractionOverlay")
	var chat_line: String = str(clerk_ov.call(&"trigger_talk"))
	check(not chat_line.is_empty(), "Clerk trigger_talk() must return Sora dialogue text")
	clerk_ov.call(&"trigger_open_shop")
	check(not bool(clerk_ov.get(&"is_open")), "trigger_open_shop() must close ClerkInteractionOverlay before opening shop")
	var shop_ov: Control = building.supply_shop_overlay
	check(shop_ov != null and bool(shop_ov.get(&"is_open")), "Clerk trigger_open_shop() must open SupplyShopOverlay")
	var cr_before_shop: int = int(save_mgr.get(&"credits"))
	var buy_wood: Dictionary = shop_ov.call(&"buy_item", "wood") as Dictionary
	var buy_fab: Dictionary = shop_ov.call(&"buy_item", "fabric") as Dictionary
	shop_ov.call(&"buy_item", "wood")
	shop_ov.call(&"buy_item", "fabric")
	shop_ov.call(&"buy_item", "fabric")
	check(bool(buy_wood.get("ok", false)) and bool(buy_fab.get("ok", false)), "Angel 24 purchase must succeed with Credits")
	check(int(save_mgr.get(&"credits")) == cr_before_shop - (90 * 2 + 100 * 3), "Credits must be deducted accurately after Angel 24 purchases")
	shop_ov.call(&"close_shop")
	check(not bool(shop_ov.get(&"is_open")), "SupplyShopOverlay must close cleanly")
	building.angel24_clerk.interact()
	clerk_ov.call(&"trigger_leave")
	check(bool(clerk_ov.get(&"is_closing_farewell")), "Clerk trigger_leave() must enter farewell state")
	clerk_ov.call(&"close_overlay")
	check(not bool(clerk_ov.get(&"is_open")), "ClerkInteractionOverlay must close cleanly")

	# 4b. Crafting Chamber (+0.5h)
	building.crafting_station.interact()
	var craft_ov: Control = building.furniture_crafting_overlay
	check(craft_ov != null and bool(craft_ov.get(&"is_open")), "Interacting with CraftingChamberStation must open FurnitureCraftingOverlay")
	var hr_before_craft: float = float(dcm.get(&"current_hour"))
	var craft_res: Dictionary = craft_ov.call(&"craft_furniture_by_id", "lounge_sofa") as Dictionary
	check(bool(craft_res.get("ok", false)), "Crafting lounge_sofa with sufficient bought materials must succeed")
	check(is_equal_approx(float(dcm.get(&"current_hour")), hr_before_craft + 0.5), "Crafting furniture must advance DayCycleManager time by +0.5h")
	check(int(save_mgr.call(&"get_furniture_qty", "lounge_sofa")) == 1, "Crafted lounge_sofa must be added to SaveManager.owned_furniture")
	craft_ov.call(&"close_crafting")

	# 4c. PhoneOS AP Drink consumption
	building.phone_os.open_tab("INVENTORY")
	await process_frame
	dcm.set(&"current_ap", 60)
	var use_ap_btn := building.phone_os.find_child("UseAPDrinkBtn", true, false) as Button
	check(use_ap_btn != null, "PhoneOS Inventory must render UseAPDrinkBtn when ap_drink is owned")
	if use_ap_btn != null:
		use_ap_btn.pressed.emit()
		await process_frame
		await process_frame
	check(int(dcm.get(&"current_ap")) == 90, "Clicking UseAPDrinkBtn on PhoneOS must restore +30 AP")
	building.phone_os.toggle()

	# 4d. Office 3D Build Mode [B]: 12x10 grid, reserve rejection, edge placement, SELECT_MOVE, store & RecallAll
	building.sensei.position = Vector3(0.0, 4.6, -12.0)
	building._handle_toggle_build_mode()
	var deco = building.decoration_controller
	var build_ov: Control = building.office_build_overlay
	check(deco != null and deco.is_build_mode_active and build_ov != null and bool(build_ov.get(&"is_open")), "Build mode [B] in 2F Office must activate OfficeDecorationController and OfficeBuildOverlay")
	check(deco.grid_width == 12 and deco.grid_height == 10, "Office Build Mode grid must cover full 12x10 office floor")
	check(deco.selected_furniture_id == "" and deco.active_tool == deco.BuildTool.SELECT_MOVE and deco._ghost_node == null, "Entering Build Mode must not auto-select furniture or spawn a ghost preview")

	deco.select_furniture("lounge_sofa")
	check(not deco.place_selected_at(Vector2i(5, 3)), "Reserved SenseiDesk cell (5,3) must reject furniture placement")
	check(not deco.place_selected_at(Vector2i(5, 9)), "Reserved doorway cell (5,9) must reject furniture placement")
	check(deco.rotate_preview() == 90, "rotate_preview() must rotate furniture by 90 degrees")
	check(deco.place_selected_at(Vector2i(0, 8)), "Placing rotated lounge_sofa at expanded 12x10 edge cell (0,8) must succeed")
	check(deco.selected_furniture_id == "" and deco.active_tool == deco.BuildTool.SELECT_MOVE and deco._ghost_node == null, "Consuming last inventory item must clear selection and switch to SELECT_MOVE with zero ghost")
	check(int(save_mgr.get(&"office_comfort_score")) == 630, "Placing +130 Comfort sofa must raise office_comfort_score from 500 to 630")
	check(building.hud.displayed_comfort == 630, "HUD ComfortLabel must sync to 630")

	var sel_btn := build_ov.find_child("SelectMoveToolButton", true, false) as Button
	if sel_btn != null:
		sel_btn.pressed.emit()
	check(deco.active_tool == deco.BuildTool.SELECT_MOVE and deco.selected_furniture_id == "" and deco._ghost_node == null, "Pressing Select/Move button when inventory is empty must keep SELECT_MOVE with zero phantom ghost")

	deco.set_build_tool(deco.BuildTool.SELECT_MOVE)
	check(deco.pick_up_placed_at(Vector2i(0, 8)), "SELECT_MOVE pick_up_placed_at(0,8) must pick up placed sofa")
	check(deco.place_selected_at(Vector2i(0, 5)), "Relocating carried sofa to (0,5) must succeed")
	check(deco.selected_furniture_id == "" and deco._ghost_node == null, "Dropping relocated sofa must clear carried ghost completely")
	check(int(save_mgr.get(&"office_comfort_score")) == 630, "Relocated sofa must keep Comfort at 630")
	check(deco.pick_up_placed_at(Vector2i(0, 5)) and deco.store_carried_to_inventory(), "store_carried_to_inventory must recall picked-up sofa to SaveManager")
	check(int(save_mgr.call(&"get_furniture_qty", "lounge_sofa")) == 1 and int(save_mgr.get(&"office_comfort_score")) == 500, "Recalled sofa must refund item and restore Comfort to 500")

	deco.select_furniture("lounge_sofa")
	check(deco.place_selected_at(Vector2i(0, 8)), "Re-placing sofa at (0,8) before RecallAll must succeed")
	check(deco.remove_all_placed() == 1, "remove_all_placed must recall 1 placed item")
	check(int(save_mgr.call(&"get_furniture_qty", "lounge_sofa")) == 1 and int(save_mgr.get(&"office_comfort_score")) == 500, "RecallAll must refund item and restore Comfort to 500")

	deco.select_furniture("lounge_sofa")
	check(deco.place_selected_at(Vector2i(0, 8)), "Re-placing sofa for save rebuild verification must succeed")
	check(deco.rebuild_from_save() == 1 and int(save_mgr.get(&"office_comfort_score")) == 630, "rebuild_from_save must restore placed furniture and comfort")
	building._handle_toggle_build_mode()
	check(not deco.is_build_mode_active, "Toggling [B] again must exit Build Mode")

	# 4e. Walkable Shittim Chest via PhoneOS button -> Arona NPC interaction, Check-in & Exit Station
	var sensei_hub_pos: Vector3 = building.sensei.position
	building.phone_os.open_tab("CONTACTS")
	building.phone_os.call(&"_on_open_shittim_pressed")
	check(building.shittim_chest.is_loaded == true and building.shittim_chest.free_walk_mode == true and not building.phone_os.is_open, "PhoneOS Shittim Chest button must close PhoneOS and load walkable ShittimChestSpace")
	check(building.sensei.position.distance_to(building.shittim_chest.get_player_spawn_position()) < 0.25, "Sensei must warp to Shittim Chest PlayerSpawn position")
	check(not bool(building.sensei.get(&"interaction_locked")), "Sensei must remain free to walk inside walkable Shittim Chest")
	check(building.shittim_chest.arona_npc != null and building.shittim_chest.plana_npc != null, "AronaNPC and PlanaNPC must spawn in walkable Shittim Chest")
	check(building.shittim_chest.checkin_station != null and building.shittim_chest.exit_station != null, "DailyCheckinStation and ShittimExitStation must spawn in walkable Shittim Chest")

	var arona_exp_before: int = int(save_mgr.call(&"get_student_bond_exp", "arona"))
	building.shittim_chest.arona_npc.interact()
	check(building.interaction_overlay != null and bool(building.interaction_overlay.get(&"is_open")) and str(building.interaction_overlay.get(&"current_student_id")) == "arona", "Interacting with AronaNPC must open StudentInteractionOverlay for arona")
	building._on_interactable_focused("[E] Trò chuyện với Arona", building.shittim_chest.arona_npc)
	check(building.hud.displayed_interaction_prompt == "", "HUD interaction prompt must remain hidden while StudentInteractionOverlay is open")
	building.interaction_overlay.call(&"enter_intimacy_closeup")
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(180.0, 0.0))
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(-180.0, 0.0))
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(180.0, 0.0))
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(-180.0, 0.0))
	building.interaction_overlay.call(&"exit_intimacy_closeup")
	building.interaction_overlay.call(&"close_overlay")
	check(int(save_mgr.call(&"get_student_bond_exp", "arona")) > arona_exp_before, "Headpatting Arona in Shittim Chest must increase Arona bond EXP")

	dcm.set(&"current_day", 2)
	var cr_pre_checkin: int = int(save_mgr.get(&"credits"))
	building.shittim_chest.checkin_station.interact()
	check(int(save_mgr.get(&"credits")) == cr_pre_checkin + 600 and int(save_mgr.get(&"claimed_daily_checkin_day")) == 2, "Interacting with DailyCheckinStation must award +600 Credits on day 2")
	var sh_chk_dup: Dictionary = building.shittim_chest.claim_daily_checkin(save_mgr, dcm) as Dictionary
	check(not bool(sh_chk_dup.get("ok", true)) and bool(sh_chk_dup.get("already_claimed", false)), "Duplicate Daily Check-in on same day must be rejected")

	building.shittim_chest.exit_station.interact()
	check(building.shittim_chest.is_loaded == false, "ShittimExitStation must unload Shittim Chest")
	check(building.sensei.position.distance_to(sensei_hub_pos) < 0.1, "Exiting walkable Shittim Chest must restore Sensei's saved Hub position")
	check(building._stashed_hub_env == false, "Exiting Shittim Chest must restore stashed Hub WorldEnvironment")

	# 4f. Lighting 4 phases, Rest Sofa (Nap +2h & Sleep Next Day), Curfew alert & action time hooks
	var lctrl = building.lighting_controller
	check(lctrl != null, "HubLightingController must be attached")
	var dir_light := building.find_child("DirectionalLight3D", true, false) as DirectionalLight3D
	lctrl.apply_time_of_day("AFTERNOON", true)
	var energy_afternoon: float = dir_light.light_energy
	lctrl.apply_time_of_day("EVENING", true)
	var color_evening: Color = dir_light.light_color
	lctrl.apply_time_of_day("NIGHT", true)
	var energy_night: float = dir_light.light_energy
	check(energy_night < energy_afternoon and color_evening.r > color_evening.b, "HubLightingController presets must shift sky/sunlight cleanly across day/night")

	building.rest_sofa_station.interact()
	check(bool(building.rest_sofa_overlay.get(&"is_open")), "RestSofaStation must open RestSofaOverlay")
	var h_pre_nap: float = float(dcm.get(&"current_hour"))
	building._on_rest_nap_requested(2.0)
	check(is_equal_approx(float(dcm.get(&"current_hour")), h_pre_nap + 2.0), "Nap +2h must advance DayCycleManager time")

	# Curfew 3:00 AM test
	dcm.set(&"current_hour", 2.0)
	dcm.call(&"advance_time", 1.5)
	check(int(dcm.get(&"current_day")) == 3 and is_equal_approx(float(dcm.get(&"current_hour")), 10.5) and int(dcm.get(&"current_ap")) == 70, "Passing 03:00 AM must trigger forced sleep to 10:30 AM with 70% AP")
	var n_panel := building.hud.find_child("NotificationPanel", true, false) as Control
	check(n_panel != null and n_panel.visible == true, "3:00 AM curfew must surface visible HUD notification")

	# Sleep to Next Day via Rest Sofa
	building.rest_sofa_station.interact()
	building._on_rest_sleep_next_day_requested()
	check(int(dcm.get(&"current_day")) == 4 and is_equal_approx(float(dcm.get(&"current_hour")), 7.0) and int(dcm.get(&"current_ap")) == 100, "Rest Sofa Sleep Next Day must advance day and restore 100% AP")

	# Cooking +0.5h and Closeup interaction +0.5h action time hooks
	var h_pre_cook: float = float(dcm.get(&"current_hour"))
	building.cooking_station.call(&"cook_selected_recipe", 0.92, save_mgr)
	check(is_equal_approx(float(dcm.get(&"current_hour")), h_pre_cook + 0.5), "Cooking a dish must advance time by +0.5h")

	var h_pre_int: float = float(dcm.get(&"current_hour"))
	building.open_student_interaction("hoshino")
	building.interaction_overlay.call(&"enter_intimacy_closeup")
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(180.0, 0.0))
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(-180.0, 0.0))
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(180.0, 0.0))
	building.interaction_overlay.call(&"perform_closeup_headpat_stroke", Vector2(-180.0, 0.0))
	building.interaction_overlay.call(&"exit_intimacy_closeup")
	check(is_equal_approx(float(dcm.get(&"current_hour")), h_pre_int + 0.5), "Completing closeup intimacy must advance time by +0.5h")
	building.interaction_overlay.call(&"close_overlay")

	# Clean teardown + orphan check
	building.get_parent().remove_child(building)
	building.free()
	await process_frame
	await process_frame

	# Restore singleton state
	settings_mgr.set(&"master_volume", orig_master)
	settings_mgr.set(&"bgm_volume", orig_bgm)
	settings_mgr.set(&"sfx_volume", orig_sfx)
	dcm.set(&"current_day", orig_day)
	dcm.set(&"current_hour", orig_hour)
	dcm.set(&"max_ap", orig_max_ap)
	dcm.set(&"current_ap", orig_ap)
	save_mgr.set(&"credits", orig_credits)
	save_mgr.set(&"inventory", orig_inv)
	save_mgr.set(&"owned_furniture", orig_owned_furn)
	save_mgr.set(&"placed_furniture", orig_placed_furn)
	save_mgr.set(&"office_comfort_score", orig_comfort)
	save_mgr.set(&"claimed_daily_checkin_day", orig_checkin_day)
	save_mgr.set(&"claimed_overflow_gift_day", orig_overflow_day)
	save_mgr.set(&"starter_pack_claimed", orig_starter)
	save_mgr.set(&"bonds", orig_bonds)
	save_mgr.set(&"bonds_exp", orig_bonds_exp)

	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Zero orphan nodes must remain after Phase 3C lifecycle")
	_completed = true
