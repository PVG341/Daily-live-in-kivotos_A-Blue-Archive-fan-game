# tests/test_ui_disclaimer_and_chibi.gd
extends SceneTree

const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const HubStudentNPCScript := preload("res://scripts/hub/HubStudentNPC.gd")
const DisclaimerOverlayScript := preload("res://scripts/ui/DisclaimerOverlay.gd")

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

func _flush_deferred() -> void:
	await process_frame
	await process_frame

func _run_all() -> void:
	await _run_tests()

	if _failed or not _completed:
		quit(1)
		return

	print("PASS: test_ui_disclaimer_and_chibi")
	quit(0)

func _run_tests() -> void:
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	if not check(save_mgr != null, "SaveManager autoload must be present"):
		return

	# Snapshot autoload state so subsequent suites remain clean
	var orig_credits: int = int(save_mgr.get(&"credits"))
	var orig_inv: Array = (save_mgr.get(&"inventory") as Array).duplicate(true)
	var orig_bonds: Dictionary = (save_mgr.get(&"bonds") as Dictionary).duplicate(true)
	var orig_bonds_exp: Dictionary = (save_mgr.get(&"bonds_exp") as Dictionary).duplicate(true)
	var orig_buffs: Dictionary = (save_mgr.get(&"active_dining_buffs") as Dictionary).duplicate(true)
	var orig_skins: Dictionary = (save_mgr.get(&"student_skins") as Dictionary).duplicate(true)
	var orig_starter_claimed: bool = bool(save_mgr.get(&"starter_pack_claimed"))
	var orig_momotalk: Dictionary = (save_mgr.get(&"momotalk_history") as Dictionary).duplicate(true)
	var orig_invited: Array = (save_mgr.get(&"invited_office_students") as Array).duplicate()
	var orig_disclaimer_ack: bool = DisclaimerOverlayScript.session_acknowledged

	# 1. Clean GitHub Repo (.gitignore) & Legal Non-Commercial Copy
	var gi_file := FileAccess.open("res://.gitignore", FileAccess.READ)
	check(gi_file != null, ".gitignore must exist at repo root")
	var gi_text: String = gi_file.get_as_text() if gi_file != null else ""
	if gi_file != null:
		gi_file.close()
	for pattern in ["mods/", "*.pck", "assets/extracted/", "assets/raw_models/"]:
		check(gi_text.contains(pattern), ".gitignore must block external/proprietary pattern '%s'" % pattern)

	var disc_packed := load("res://scenes/ui/disclaimer_overlay.tscn") as PackedScene
	check(disc_packed != null, "disclaimer_overlay.tscn must load")
	var disc := disc_packed.instantiate() as Control
	root.add_child(disc)
	var vi_lbl := disc.find_child("DisclaimerTextVI", true, false) as Label
	var en_lbl := disc.find_child("DisclaimerTextEN", true, false) as Label
	check(vi_lbl != null and vi_lbl.text.to_upper().contains("PHI LỢI NHUẬN"), "Disclaimer must display Vietnamese non-commercial notice")
	check(en_lbl != null and en_lbl.text.to_upper().contains("NON-COMMERCIAL"), "Disclaimer must display English non-commercial notice")
	var combined_disc: String = ((vi_lbl.text if vi_lbl else "") + " " + (en_lbl.text if en_lbl else "")).to_lower()
	check(not combined_disc.contains("http") and not combined_disc.contains("patreon") and not combined_disc.contains("ko-fi"), "Disclaimer must contain zero donation links or ads")

	# 2. Disclaimer Overlay Headless Auto-Skip & Interactive Accept Flow
	DisclaimerOverlayScript.session_acknowledged = false
	check(bool(disc.call(&"should_show_on_boot", false)) == false, "Disclaimer must auto-skip under headless DisplayServer")
	check(bool(disc.call(&"show_overlay", false)) == false and disc.visible == false, "show_overlay(false) must remain hidden in headless")
	check(bool(disc.call(&"show_overlay", true)) == true and disc.visible == true and bool(disc.get(&"is_open")) == true, "show_overlay(true) must open disclaimer for verification")
	var accepted_flag: Array[bool] = [false]
	disc.connect(&"disclaimer_accepted", func() -> void: accepted_flag[0] = true)
	var accept_btn := disc.find_child("AcceptButton", true, false) as Button
	check(accept_btn != null, "Disclaimer must include AcceptButton")
	accept_btn.pressed.emit()
	check(accepted_flag[0] == true and disc.visible == false and bool(disc.get(&"is_open")) == false, "AcceptButton must emit disclaimer_accepted and close overlay")
	root.remove_child(disc)
	disc.free()

	# 3. Schale Clean-Tech Theme & Visual .tscn Refactored Scenes
	var clean_theme := ResourceLoader.load("res://assets/ui/ba_clean_theme.tres") as Theme
	check(clean_theme != null and clean_theme.default_font != null, "ba_clean_theme.tres must load with bundled Unicode font")
	var editor_visible_scenes: Array[String] = [
		"res://scenes/ui/student_interaction_overlay.tscn",
		"res://scenes/ui/student_roster_menu.tscn",
		"res://scenes/ui/phone_os.tscn",
		"res://scenes/ui/disclaimer_overlay.tscn",
		"res://scenes/ui/pause_menu.tscn",
	]
	for scene_path in [
		"res://scenes/ui/student_interaction_overlay.tscn",
		"res://scenes/ui/student_roster_menu.tscn",
		"res://scenes/ui/phone_os.tscn",
		"res://scenes/ui/disclaimer_overlay.tscn",
		"res://scenes/ui/hud.tscn",
		"res://scenes/ui/combat_hud.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/settings_menu.tscn",
		"res://scenes/ui/mod_manager_menu.tscn",
	]:
		var ps := load(scene_path) as PackedScene
		check(ps != null, "%s must load cleanly" % scene_path)
		if ps != null:
			var ui_inst := ps.instantiate()
			check(ui_inst != null, "%s must instantiate" % scene_path)
			if ui_inst is Control:
				check((ui_inst as Control).theme != null, "%s root Control must bind Schale Theme" % scene_path)
			if editor_visible_scenes.has(scene_path):
				check((ui_inst as Control).visible == true, "%s root Control must be visible before _ready() for Godot Editor 2D view" % scene_path)
				root.add_child(ui_inst)
				check((ui_inst as Control).visible == false, "%s root Control must auto-hide in _ready() at runtime" % scene_path)
				root.remove_child(ui_inst)
			if scene_path == "res://scenes/ui/phone_os.tscn":
				check(ui_inst.find_child("InventoryPanel", true, false) != null, "phone_os.tscn must include InventoryPanel subscene")
				check(ui_inst.find_child("ContactsPanel", true, false) != null, "phone_os.tscn must include ContactsPanel subscene")
				check(ui_inst.find_child("MissionsPanel", true, false) != null, "phone_os.tscn must include MissionsPanel subscene")
			ui_inst.free()

	# 4. Fixes: Starter Pack, canned_coffee FOOD, CookingStation, Gift Crafting, Quick Feed & Cheek Pinch
	save_mgr.set(&"inventory", [])
	save_mgr.set(&"starter_pack_claimed", false)
	check(bool(save_mgr.call(&"grant_starter_pack_if_needed")) == true, "grant_starter_pack_if_needed() must grant starter pack on fresh save")
	check(bool(save_mgr.get(&"starter_pack_claimed")) == true, "starter_pack_claimed must flip true after grant")
	check(bool(save_mgr.call(&"grant_starter_pack_if_needed")) == false, "grant_starter_pack_if_needed() must be idempotent")
	check(int(save_mgr.call(&"get_inventory_item_qty", "parfait")) >= 2 and int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie")) >= 1 and int(save_mgr.call(&"get_inventory_item_qty", "gift_flower_bouquet")) >= 2, "Starter pack must include gifts, parfait, and materials")

	var catalog := StudentCatalogServiceScript.new()
	var coffee_meta: Dictionary = catalog.get_item_meta("canned_coffee")
	check(str(coffee_meta.get("category", "")) == "FOOD", "canned_coffee category must be FOOD")
	var coffee_data: ItemData = catalog.get_item_data("canned_coffee")
	check(coffee_data != null and coffee_data.type == ItemData.ItemType.FOOD, "canned_coffee ItemData.type must be FOOD")
	save_mgr.call(&"add_inventory_item", "canned_coffee", 1)

	var cook_scene := load("res://scenes/minigames/cooking_station.tscn") as PackedScene
	check(cook_scene != null, "cooking_station.tscn must load")
	var station := cook_scene.instantiate()
	root.add_child(station)
	var before_parfait: int = int(save_mgr.call(&"get_inventory_item_qty", "parfait"))
	station.call(&"select_recipe", "parfait")
	var cooked_dish: Variant = station.call(&"cook_selected_recipe", 0.92, save_mgr)
	check(cooked_dish is ItemData and (cooked_dish as ItemData).id == "parfait", "CookingStation must cook selected recipe 'parfait'")
	check(int(save_mgr.call(&"get_inventory_item_qty", "parfait")) == before_parfait + 1, "CookingStation must store cooked parfait in SaveManager.inventory")
	root.remove_child(station)
	station.free()

	save_mgr.set(&"credits", 1000)
	save_mgr.call(&"add_inventory_item", "crafting_material", 2)
	var mat_before: int = int(save_mgr.call(&"get_inventory_item_qty", "crafting_material"))
	var plush_before: int = int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie"))
	var craft_res_var: Variant = save_mgr.call(&"craft_gift_item", "whale_plushie", 1, 150)
	var craft_res: Dictionary = craft_res_var if craft_res_var is Dictionary else {}
	check(bool(craft_res.get("ok", false)) == true, "craft_gift_item('whale_plushie') must succeed with enough credits and material")
	check(int(save_mgr.get(&"credits")) == 850, "craft_gift_item must deduct credit_cost (1000 -> 850)")
	check(int(save_mgr.call(&"get_inventory_item_qty", "crafting_material")) == mat_before - 1, "craft_gift_item must consume 1 crafting_material")
	check(int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie")) == plush_before + 1, "craft_gift_item must add 1 whale_plushie")

	save_mgr.set(&"momotalk_history", {})
	save_mgr.call(&"set_student_bond", "hoshino", 1, 0)
	var phone_scene := load("res://scenes/ui/phone_os.tscn") as PackedScene
	var phone_ui := phone_scene.instantiate() as Control
	root.add_child(phone_ui)
	phone_ui.call(&"refresh_live_panels")
	var craft_btn := phone_ui.find_child("CraftGiftBtn_whale_plushie", true, false) as Button
	check(craft_btn != null, "PhoneOS InventoryCraftingPanel must build CraftGiftBtn_whale_plushie")
	var plush_before_click: int = int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie"))
	if craft_btn != null:
		craft_btn.pressed.emit()
		await _flush_deferred()
	check(int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie")) == plush_before_click + 1, "Deferred click on CraftGiftBtn must craft item without 'Object is locked' error")

	var long_buff: Dictionary = catalog.get_food_combat_buff("parfait")
	long_buff["label"] = "%s (+3%% Fav Bonus!)" % str(long_buff.get("label", ""))
	save_mgr.call(&"set_dining_buff", "global", long_buff)
	phone_ui.call(&"switch_tab", "CONTACTS")
	await process_frame
	var contacts_panel := phone_ui.find_child("ContactsPanel", true, false) as Control
	var phone_frame := phone_ui.find_child("PhoneFrame", true, false) as Control
	check(contacts_panel != null and contacts_panel.get_combined_minimum_size().x <= 940.0, "ContactsPanel min width must fit inside PhoneFrame (<= 940, got %.1f)" % (contacts_panel.get_combined_minimum_size().x if contacts_panel else -1.0))
	for tab_key in ["INVENTORY", "MAP", "CONTACTS", "MISSIONS", "BGM"]:
		phone_ui.call(&"switch_tab", tab_key)
		await process_frame
		await process_frame
		check(phone_frame != null and phone_frame.size.x <= 985.0, "PhoneFrame width must stay locked (<= 985) on tab %s (got %.1f)" % [tab_key, phone_frame.size.x if phone_frame else -1.0])
		check(phone_frame != null and phone_frame.size.y <= 595.0, "PhoneFrame height must stay locked (<= 595) on tab %s (got %.1f)" % [tab_key, phone_frame.size.y if phone_frame else -1.0])
	phone_ui.call(&"switch_tab", "CONTACTS")
	var reply_btn := phone_ui.find_child("MomoReplyBtn_r1", true, false) as Button
	check(reply_btn != null, "PhoneOS MomoTalk must render MomoReplyBtn_r1 for Hoshino")
	if reply_btn != null:
		reply_btn.pressed.emit()
		await _flush_deferred()
	check(str(save_mgr.call(&"get_momotalk_reply", "hoshino", "hoshino_momo_1")) == "r1", "Deferred click on MomoReplyBtn_r1 must save reply cleanly without 'Object is locked' error")
	root.remove_child(phone_ui)
	phone_ui.free()

	var roster_scene := load("res://scenes/ui/student_roster_menu.tscn") as PackedScene
	check(roster_scene != null, "student_roster_menu.tscn must load")
	var roster_ui := roster_scene.instantiate() as Control
	root.add_child(roster_ui)
	var roster_card := roster_ui.find_child("RosterCard", true, false) as Control
	var office_list: Array[String] = ["hoshino", "shiroko", "nonomi"]
	roster_ui.call(&"open_roster", "hoshino", office_list)
	for sid in catalog.get_all_student_ids(null):
		roster_ui.call(&"select_student", sid)
		await process_frame
		await process_frame
		check(roster_card != null and roster_card.size.x <= 990.0, "RosterCard width must stay uniform (<= 990) for %s (got %.1f)" % [sid, roster_card.size.x if roster_card else -1.0])
		check(roster_card != null and roster_card.size.y <= 635.0, "RosterCard height must stay uniform (<= 635) for %s (got %.1f)" % [sid, roster_card.size.y if roster_card else -1.0])
	roster_ui.call(&"select_student", "hoshino")
	var skin_btn := roster_ui.find_child("RosterSkinBtn_casual", true, false) as Button
	check(skin_btn != null, "StudentRosterUI must build RosterSkinBtn_casual")
	if skin_btn != null:
		skin_btn.pressed.emit()
		await _flush_deferred()
	check(str(save_mgr.call(&"get_student_skin", "hoshino")) == "casual", "Deferred click on RosterSkinBtn_casual must update skin without 'Object is locked' error")
	root.remove_child(roster_ui)
	roster_ui.free()

	save_mgr.call(&"set_student_skin", "hoshino", "default")
	var npc_pinch := HubStudentNPCScript.new()
	root.add_child(npc_pinch)
	npc_pinch.call(&"setup_student", "hoshino", 1, "default")

	var overlay_scene := load("res://scenes/ui/student_interaction_overlay.tscn") as PackedScene
	var overlay := overlay_scene.instantiate() as Control
	root.add_child(overlay)
	check(bool(overlay.call(&"open_for_student", "hoshino", npc_pinch)) == true, "StudentInteractionOverlay.tscn must open directly on 3D NPC for hoshino")
	var dd_panel := overlay.find_child("DropdownAnchorPanel", true, false) as PanelContainer
	var dlg_panel := overlay.find_child("DialogueBox", true, false) as PanelContainer
	var dd_sb := dd_panel.get_theme_stylebox("panel") as StyleBoxFlat if dd_panel != null else null
	var dlg_sb := dlg_panel.get_theme_stylebox("panel") as StyleBoxFlat if dlg_panel != null else null
	check(dd_sb != null and dd_sb.bg_color.a <= 0.05, "DropdownAnchorPanel must have transparent background (alpha <= 0.05)")
	check(dlg_sb != null and dlg_sb.bg_color.a < 0.65, "DialogueBox must have translucent glass background (alpha < 0.65)")
	var quick_feed_res: Dictionary = overlay.call(&"feed_student_quick", "canned_coffee")
	check(bool(quick_feed_res.get("success", false)) == true, "Quick feed with canned_coffee must succeed")
	check(bool(save_mgr.call(&"has_active_dining_buff")) == true, "Quick feed must activate Dining Buff in SaveManager")

	# Temporarily test exact 2-gift and 2-food snug drawer sizing (70..110px instead of fixed 150/130px)
	var inv_before_snug: Array = (save_mgr.get(&"inventory") as Array).duplicate(true)
	save_mgr.set(&"inventory", [
		{"id": "whale_plushie", "qty": 2},
		{"id": "gift_flower_bouquet", "qty": 1},
		{"id": "parfait", "qty": 2},
		{"id": "ramen", "qty": 1},
	])
	check(bool(overlay.call(&"enter_intimacy_closeup")) == true, "In-world enter_intimacy_closeup() must succeed")
	check(overlay.find_child("SubViewport", true, false) == null and bool(overlay.get(&"is_closeup_active")) == true, "Direct 3D interaction must NOT create any SubViewport")

	overlay.call(&"_on_toggle_gift_drawer")
	var gift_drawer := overlay.find_child("GiftDrawer", true, false) as ScrollContainer
	check(gift_drawer != null and gift_drawer.custom_minimum_size.y >= 70.0 and gift_drawer.custom_minimum_size.y <= 110.0, "GiftDrawer with 2 gifts must shrink snugly (70..110px, got %.1f)" % (gift_drawer.custom_minimum_size.y if gift_drawer else -1.0))

	overlay.call(&"_on_toggle_food_drawer")
	var food_scroll := overlay.find_child("FoodScroll", true, false) as ScrollContainer
	check(food_scroll != null and food_scroll.custom_minimum_size.y >= 70.0 and food_scroll.custom_minimum_size.y <= 110.0, "FoodScroll with 2 foods must shrink snugly (70..110px, got %.1f)" % (food_scroll.custom_minimum_size.y if food_scroll else -1.0))
	save_mgr.set(&"inventory", inv_before_snug)
	overlay.call(&"_refresh_all_panels")

	save_mgr.call(&"consume_dining_buffs")
	var plush_before_gift: int = int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie"))
	var gift_btn := overlay.find_child("GiftRowBtn_whale_plushie", true, false) as Button
	check(gift_btn != null, "GiftListBox must contain GiftRowBtn_whale_plushie")
	if gift_btn != null:
		gift_btn.pressed.emit()
		await _flush_deferred()
	check(int(save_mgr.call(&"get_inventory_item_qty", "whale_plushie")) == plush_before_gift - 1, "Deferred click on GiftRowBtn_whale_plushie must consume gift cleanly without 'Object is locked' error")
	var dlg_lbl := overlay.find_child("DialogueLabel", true, false) as Label
	check(dlg_lbl != null and dlg_lbl.text.contains("Quà Yêu Thích"), "Favorite gift click must display special favorite reaction line")

	var food_btn := overlay.find_child("FoodRowBtn_parfait", true, false) as Button
	check(food_btn != null, "FoodListBox must contain FoodRowBtn_parfait")
	if food_btn != null:
		food_btn.pressed.emit()
		await _flush_deferred()
	check(bool(save_mgr.call(&"has_active_dining_buff")) == true, "Deferred click on FoodRowBtn_parfait must feed student & activate Dining Buff without 'Object is locked' error")

	var pinch_res: Dictionary = overlay.call(&"perform_closeup_cheek_pinch", Vector2(140.0, 10.0))
	await process_frame
	await process_frame
	check(bool(pinch_res.get("pinched", false)) == true, "Cheek pinch input must register positive pinch offset")
	var custom_pinch_model := npc_pinch.get_node_or_null("VisualRoot/CustomChibiModel") as Node3D
	var proxy_pinch_head := npc_pinch.get_node_or_null("VisualRoot/HeadMesh") as Node3D
	if custom_pinch_model != null:
		check(custom_pinch_model.scale.is_equal_approx(Vector3.ONE * 1.1), "Cheek pinch must NOT horizontally balloon CustomChibiModel scale (got %s)" % str(custom_pinch_model.scale))
	elif proxy_pinch_head != null:
		check(proxy_pinch_head.scale.is_equal_approx(Vector3.ONE), "Cheek pinch must NOT horizontally balloon Proxy HeadMesh scale (got %s)" % str(proxy_pinch_head.scale))
	check(absf(float(overlay.get(&"_head_tilt_target_z"))) > 0.01, "Cheek pinch must drive elastic head tilt Z")
	var bubble_lbl := overlay.get(&"_reaction_bubble_lbl") as Label
	check(bubble_lbl != null and bubble_lbl.visible == true, "Cheek pinch must reveal ReactionBubbleLabel")
	overlay.call(&"exit_intimacy_closeup")
	check(overlay.get(&"_intimacy_instance") == null, "exit_intimacy_closeup() must immediately free IntimacyManager logic node")
	root.remove_child(overlay)
	overlay.free()
	root.remove_child(npc_pinch)
	npc_pinch.free()

	# 5. ModelAssetLoader 4 Optimization Locks + Clean-Repo Fallback + Hub & Combat Chibi Integration
	# Lock #3: Editor D:/ probe disabled must still resolve res://mods/ba_chibi_pack/
	ModelAssetLoaderScript.simulate_clean_repo = false
	ModelAssetLoaderScript.allow_editor_dev_dir = false
	var mod_resolved: String = ModelAssetLoaderScript.resolve_glb_path("Hoshino.glb")
	check(mod_resolved == "res://mods/ba_chibi_pack/models/Hoshino.glb", "Lock #3: allow_editor_dev_dir=false must resolve bundled mod path (got '%s')" % mod_resolved)
	ModelAssetLoaderScript.allow_editor_dev_dir = true

	# Lock #1 & #2: Pre-warm + RAM cache reuse
	ModelAssetLoaderScript.clear_cache()
	var warmed: int = ModelAssetLoaderScript.prewarm_combat_models(["hoshino", "shiroko"], ["hibiki"], true, save_mgr)
	check(warmed == 10 and ModelAssetLoaderScript.get_cache_size() == 10, "Lock #2: prewarm_combat_models must warm 10 GLBs into cache, got warmed=%d cache=%d" % [warmed, ModelAssetLoaderScript.get_cache_size()])
	check(ModelAssetLoaderScript.is_filename_cached("Hoshino.glb") and ModelAssetLoaderScript.is_filename_cached("Shiroko＊Terror.glb"), "Prewarmed cache must contain Hoshino and Shiroko＊Terror")
	var cached_inst: Node3D = ModelAssetLoaderScript.instantiate_student_model("hoshino", "default")
	check(cached_inst != null and ModelAssetLoaderScript.get_cache_size() == 10, "Lock #1: Subsequent instantiate must reuse RAM cache without growing cache size")
	if cached_inst != null:
		cached_inst.free()

	# Clean-Repo Proxy Fallback (simulate_clean_repo = true)
	ModelAssetLoaderScript.simulate_clean_repo = true
	var npc_proxy := HubStudentNPCScript.new()
	root.add_child(npc_proxy)
	npc_proxy.call(&"setup_student", "hoshino", 1, "default")
	var proxy_body := npc_proxy.get_node_or_null("VisualRoot/BodyMesh") as Node3D
	check(npc_proxy.get_node_or_null("VisualRoot/CustomChibiModel") == null, "Clean-repo fallback must NOT attach CustomChibiModel in Hub")
	check(proxy_body != null and proxy_body.visible == true, "Clean-repo fallback must keep Proxy BodyMesh visible in Hub")
	root.remove_child(npc_proxy)
	npc_proxy.free()

	var arena_scene := load("res://scenes/combat/combat_arena.tscn") as PackedScene
	check(arena_scene != null, "combat_arena.tscn must load")
	var arena_clean := arena_scene.instantiate()
	root.add_child(arena_clean)
	var clean_hoshino: Node = arena_clean.squad_units[0] if not arena_clean.squad_units.is_empty() else null
	check(clean_hoshino != null, "Clean-repo combat must spawn Strikers")
	check(clean_hoshino.find_child("CustomChibiModel", true, false) == null, "Clean-repo combat must NOT attach CustomChibiModel")
	var clean_body := clean_hoshino.get_node_or_null("VisualRoot/BodyMesh") as Node3D
	check(clean_body != null and clean_body.visible == true, "Clean-repo combat must show Proxy BodyMesh")
	root.remove_child(arena_clean)
	arena_clean.free()

	# Active Chibi .glb Mode (simulate_clean_repo = false)
	ModelAssetLoaderScript.simulate_clean_repo = false
	var npc_glb := HubStudentNPCScript.new()
	root.add_child(npc_glb)
	npc_glb.call(&"setup_student", "hoshino", 3, "default")
	var hub_custom := npc_glb.get_node_or_null("VisualRoot/CustomChibiModel") as Node3D
	var hub_anim := npc_glb.get_node_or_null("VisualRoot/CustomChibiModel/ChibiAnimCtrl")
	var hub_proxy_body := npc_glb.get_node_or_null("VisualRoot/BodyMesh") as Node3D
	var hub_proxy_halo := npc_glb.get_node_or_null("VisualRoot/HaloMesh") as Node3D
	check(hub_custom != null and hub_anim != null, "Hub NPC must attach CustomChibiModel + ChibiAnimCtrl when .glb is present")
	check(hub_anim != null and str(hub_anim.call(&"get_current_clip")) == "Cafe_Idle", "Hub Chibi NPC must start playing Cafe_Idle")
	check(hub_proxy_body != null and hub_proxy_body.visible == false, "Hub NPC must hide Proxy BodyMesh when .glb is attached")
	check(hub_proxy_halo != null and hub_proxy_halo.visible == false, "Hub NPC must hide Proxy HaloMesh when .glb is attached")
	root.remove_child(npc_glb)
	npc_glb.free()

	var arena_glb := arena_scene.instantiate()
	root.add_child(arena_glb)
	var glb_hoshino: Node = arena_glb.squad_units[0] if not arena_glb.squad_units.is_empty() else null
	check(glb_hoshino != null, "CombatArena with Chibi .glb must spawn Hoshino")
	var striker_chibi := glb_hoshino.get_node_or_null("VisualRoot/FacingPivot/CustomChibiModel") as Node3D
	var striker_ctrl := glb_hoshino.get_node_or_null("VisualRoot/FacingPivot/CustomChibiModel/ChibiAnimCtrl")
	var striker_shield := glb_hoshino.get_node_or_null("VisualRoot/FacingPivot/FrontShieldMesh") as Node3D
	var striker_pbody := glb_hoshino.get_node_or_null("VisualRoot/BodyMesh") as Node3D
	check(striker_chibi != null and striker_ctrl != null, "Combat Striker must attach CustomChibiModel + ChibiAnimCtrl under VisualRoot/FacingPivot")
	check(striker_shield != null and striker_shield.visible == false, "Hoshino FrontShieldMesh must stay in tree for regression compatibility with visible=false")
	check(striker_pbody != null and striker_pbody.visible == false, "Combat Striker must hide Proxy BodyMesh when .glb is attached")

	var first_enemy: Node = arena_glb.enemy_units[0] if not arena_glb.enemy_units.is_empty() else null
	check(first_enemy != null, "CombatArena must spawn enemies in Sector 0")
	check(first_enemy.get_node_or_null("VisualRoot/FacingPivot/CustomChibiModel/ChibiAnimCtrl") != null, "Enemy unit must attach stand-in Chibi .glb + ChibiAnimCtrl")
	check(first_enemy.get_node_or_null("VisualRoot/EnemyFactionRing") != null, "Enemy unit with Chibi .glb must receive EnemyFactionRing indicator")
	root.remove_child(arena_glb)
	arena_glb.free()

	# 6. Restore SaveManager & Global Flags + Orphan Node Check
	save_mgr.set(&"credits", orig_credits)
	save_mgr.set(&"inventory", orig_inv)
	save_mgr.set(&"bonds", orig_bonds)
	save_mgr.set(&"bonds_exp", orig_bonds_exp)
	save_mgr.set(&"active_dining_buffs", orig_buffs)
	save_mgr.set(&"student_skins", orig_skins)
	save_mgr.set(&"starter_pack_claimed", orig_starter_claimed)
	save_mgr.set(&"momotalk_history", orig_momotalk)
	save_mgr.call(&"clear_invited_office_students")
	for raw_inv in orig_invited:
		save_mgr.call(&"invite_student_to_office", str(raw_inv))
	DisclaimerOverlayScript.session_acknowledged = orig_disclaimer_ack
	ModelAssetLoaderScript.allow_editor_dev_dir = true
	ModelAssetLoaderScript.simulate_clean_repo = false
	ModelAssetLoaderScript.clear_cache()

	await process_frame
	await process_frame
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "OBJECT_ORPHAN_NODE_COUNT must be 0 after test_ui_disclaimer_and_chibi cleanup, got %d" % orphans)

	_completed = true
