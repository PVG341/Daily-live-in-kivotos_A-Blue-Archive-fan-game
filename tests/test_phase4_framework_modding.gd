# tests/test_phase4_framework_modding.gd
extends SceneTree

const TEST_TMP := "res://.test_tmp"
const TEST_SAVES_DIR := "res://.test_tmp/p4_saves"
const TEST_MODS_DIR := "res://.test_tmp/p4_mods"
const TEST_MOD_SETTINGS := "res://.test_tmp/p4_mod_settings.json"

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

func _run_all() -> void:
	await _run_tests()
	_remove_dir_recursive(TEST_TMP)
	await _flush_deferred()

	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "Expected 0 orphan nodes at end of Phase 4 test, got %d" % orphans)

	if _failed or not _completed:
		quit(1)
		return

	print("PASS: test_phase4_framework_modding")
	quit(0)

func _count_node3d_recursive(node: Node) -> int:
	var cnt: int = 1 if (node is Node3D) else 0
	for ch in node.get_children():
		cnt += _count_node3d_recursive(ch)
	return cnt

func _run_tests() -> void:
	_remove_dir_recursive(TEST_TMP)

	# 1. SaveManager Multi-Slot + Auto-Save + Reset + SaveLoadOverlay
	var save_script: GDScript = load("res://scripts/core/SaveManager.gd")
	var day_script: GDScript = load("res://scripts/core/DayCycleManager.gd")
	var sm: Node = save_script.new()
	var dcm: Node = day_script.new()
	sm.save_dir = TEST_SAVES_DIR
	sm.day_cycle_manager = dcm

	dcm.current_day = 3
	dcm.current_hour = 15.5
	sm.credits = 2400
	sm.office_comfort_score = 720
	sm.current_zone = "schale_office"
	sm.current_slot = 1

	check(sm.autosave() == true, "autosave() must succeed")
	check(sm.current_slot == 1, "autosave() must not overwrite active manual current_slot")
	var slot0: Dictionary = sm.get_slot_summary(0)
	check(not slot0.is_empty() and bool(slot0.get("is_autosave", false)) == true, "Slot 0 summary must record is_autosave=true")
	check(int(slot0.get("day", 0)) == 3 and int(slot0.get("credits", 0)) == 2400 and int(slot0.get("comfort", 0)) == 720, "Rich metadata must match saved state")
	check(str(slot0.get("zone", "")) == "schale_office", "Metadata must record zone")

	dcm.current_day = 5
	sm.credits = 5500
	check(sm.save_game(2) == true, "Manual save_game(2) must succeed")
	check(sm.current_slot == 2, "Manual save_game(2) must update current_slot to 2")
	check(sm.get_latest_save_slot() == 2, "get_latest_save_slot() must resolve slot 2")

	var save_ov_scene: PackedScene = load("res://scenes/ui/save_load_overlay.tscn")
	if not check(save_ov_scene != null, "save_load_overlay.tscn must load"):
		sm.free(); dcm.free(); return
	var save_ov: Control = save_ov_scene.instantiate() as Control
	save_ov.save_manager = sm
	root.add_child(save_ov)

	var saved_events: Array[int] = []
	var deleted_events: Array[int] = []
	var loaded_events: Array[int] = []
	save_ov.slot_saved.connect(func(s: int) -> void: saved_events.append(s))
	save_ov.slot_deleted.connect(func(s: int) -> void: deleted_events.append(s))
	save_ov.slot_loaded.connect(func(s: int) -> void: loaded_events.append(s))

	save_ov.open_overlay("SAVE")
	var btn_save3 := save_ov.find_child("SaveSlotBtn_3", true, false) as Button
	check(btn_save3 != null, "SaveLoadOverlay must expose SaveSlotBtn_3 in SAVE mode")
	btn_save3.pressed.emit()
	await _flush_deferred()
	check(saved_events == [3], "Clicking empty SaveSlotBtn_3 must save slot 3 cleanly via CONNECT_DEFERRED")

	# Two-click overwrite confirm on occupied slot 3
	var btn_over3 := save_ov.find_child("SaveSlotBtn_3", true, false) as Button
	check(btn_over3 != null and btn_over3.text == "Ghi đè", "Occupied slot 3 save button must show overwrite label")
	btn_over3.pressed.emit()
	await _flush_deferred()
	check(saved_events.size() == 1, "First overwrite click must request confirmation")
	var btn_confirm_over3 := save_ov.find_child("SaveSlotBtn_3", true, false) as Button
	check(btn_confirm_over3 != null and btn_confirm_over3.text.contains("Xác nhận"), "Second step button must ask confirmation")
	btn_confirm_over3.pressed.emit()
	await _flush_deferred()
	check(saved_events == [3, 3], "Second click must execute overwrite cleanly")

	# Two-click delete confirm on slot 3
	var btn_del3 := save_ov.find_child("DeleteSlotBtn_3", true, false) as Button
	btn_del3.pressed.emit()
	await _flush_deferred()
	check(deleted_events.is_empty(), "First delete click must request confirmation")
	var btn_del3_confirm := save_ov.find_child("DeleteSlotBtn_3", true, false) as Button
	btn_del3_confirm.pressed.emit()
	await _flush_deferred()
	check(deleted_events == [3] and sm.get_slot_summary(3).is_empty(), "Second delete click must delete slot 3")

	# Reset to new game then load slot 0 via LOAD mode
	sm.reset_to_new_game()
	check(dcm.current_day == 1 and sm.credits == 0 and sm.current_zone == "schale_building", "reset_to_new_game() must restore Day 1 defaults")
	save_ov.open_overlay("LOAD")
	var btn_load0 := save_ov.find_child("LoadSlotBtn_0", true, false) as Button
	check(btn_load0 != null and not btn_load0.disabled, "LoadSlotBtn_0 must be enabled when Auto-Save exists")
	btn_load0.pressed.emit()
	await _flush_deferred()
	check(loaded_events == [0] and sm.credits == 2400 and dcm.current_day == 3, "Loading Slot 0 must restore saved state")
	root.remove_child(save_ov)
	save_ov.free()

	# 2. Pure 2D MainMenu & project.godot main_scene
	var pg_file := FileAccess.open("res://project.godot", FileAccess.READ)
	check(pg_file != null, "project.godot must be readable")
	var pg_text: String = pg_file.get_as_text() if pg_file != null else ""
	if pg_file != null:
		pg_file.close()
	check(pg_text.contains('run/main_scene="res://scenes/ui/main_menu.tscn"'), "project.godot run/main_scene must point to main_menu.tscn")

	var main_menu_scene: PackedScene = load("res://scenes/ui/main_menu.tscn")
	if not check(main_menu_scene != null, "scenes/ui/main_menu.tscn must load"):
		sm.free(); dcm.free(); return
	var main_menu: Control = main_menu_scene.instantiate() as Control
	check(_count_node3d_recursive(main_menu) == 0, "MainMenu must be pure 2D with 0 Node3D instances for instant iGPU startup")
	main_menu.save_manager = sm
	root.add_child(main_menu)
	main_menu.refresh_menu_state()
	var cont_btn := main_menu.find_child("ContinueButton", true, false) as Button
	check(cont_btn != null and not cont_btn.disabled and cont_btn.text.contains("Ngày 5"), "ContinueButton must enable and show latest save (Slot 2, Day 5)")
	sm.delete_save(0)
	sm.delete_save(2)
	main_menu.refresh_menu_state()
	check(cont_btn.disabled == true, "ContinueButton must disable when no saves remain")
	root.remove_child(main_menu)
	main_menu.free()
	sm.free()
	dcm.free()

	# 3. PauseMenu Phase 4 Buttons & Signals
	var pause_scene: PackedScene = load("res://scenes/ui/pause_menu.tscn")
	var pause_inst: Control = pause_scene.instantiate() as Control
	root.add_child(pause_inst)
	check(pause_inst.find_child("ModsButton", true, false) is Button, "PauseMenu must contain ModsButton")
	check(pause_inst.find_child("TitleScreenButton", true, false) is Button, "PauseMenu must contain TitleScreenButton")
	var p_flags := [0, 0, 0, 0]
	pause_inst.save_menu_requested.connect(func() -> void: p_flags[0] += 1)
	pause_inst.load_menu_requested.connect(func() -> void: p_flags[1] += 1)
	pause_inst.mods_requested.connect(func() -> void: p_flags[2] += 1)
	pause_inst.title_screen_requested.connect(func() -> void: p_flags[3] += 1)
	(pause_inst.find_child("SaveButton", true, false) as Button).pressed.emit()
	(pause_inst.find_child("LoadButton", true, false) as Button).pressed.emit()
	(pause_inst.find_child("ModsButton", true, false) as Button).pressed.emit()
	(pause_inst.find_child("TitleScreenButton", true, false) as Button).pressed.emit()
	check(p_flags == [1, 1, 1, 1], "PauseMenu must emit save_menu_requested, load_menu_requested, mods_requested, title_screen_requested")
	root.remove_child(pause_inst)
	pause_inst.free()

	# 4. Extended ModLoader, Conflicts, Student/Furniture Services & ModManagerUI
	var mod_alpha_dir := TEST_MODS_DIR.path_join("mod_alpha")
	var mod_beta_dir := TEST_MODS_DIR.path_join("mod_beta")
	_write_text_file(mod_alpha_dir.path_join("mod_info.json"), '{"id":"mod_alpha","name":"Alpha Mod","version":"1.2.0","author":"Tester","description":"Base test mod"}')
	_write_text_file(mod_alpha_dir.path_join("students/aria.json"), '{"id":"aria","student_name":"Aria Custom","club":"Alpha Custom Club","role":"HEALER","squad_slot":"STRIKER","body_color":"#4FA8E8","greetings":{"MORNING":"Aria morning Sensei!"},"talk_lines":["Aria custom line"],"bond_quests":{"5":{"level":5,"title":"Aria Q5","description":"Desc","reward_card_id":"c5","reward_card_name":"Card 5"}}}')
	_write_text_file(mod_alpha_dir.path_join("students/elena.json"), '{"id":"elena","student_name":"Elena Alpha","role":"DAMAGE_DEALER","squad_slot":"STRIKER"}')
	_write_text_file(mod_alpha_dir.path_join("furniture/cyber_lamp.json"), '{"id":"cyber_lamp","name":"Cyber Lamp","grid_size":[1,2],"comfort_points":110,"price":420,"craft_materials":{"steel":2}}')
	_write_text_file(mod_alpha_dir.path_join("audio/bgm/alpha_theme.wav"), "RIFF")

	_write_text_file(mod_beta_dir.path_join("mod_info.json"), '{"id":"mod_beta","name":"Beta Override Mod","version":"0.9.0","author":"Tester2","description":"Override test"}')
	_write_text_file(mod_beta_dir.path_join("students/elena.json"), '{"id":"elena","student_name":"Elena Beta"}')
	_write_text_file(mod_beta_dir.path_join("students/broken.json"), '{invalid json')
	_write_text_file(mod_beta_dir.path_join("furniture/cyber_lamp.json"), '{"id":"cyber_lamp","name":"Beta Lamp"}')

	var ml_script: GDScript = load("res://scripts/core/ModLoader.gd")
	var ml: Node = ml_script.new()
	ml.mod_root_dir = TEST_MODS_DIR
	ml.settings_path = TEST_MOD_SETTINGS
	var scanned: Array[Dictionary] = ml.scan_and_load_mods()
	check(scanned.size() == 2, "ModLoader must load 2 test mods, got %d" % scanned.size())
	check(ml.loaded_students.has("elena"), "ModLoader must load student 'elena'")
	check(ml.get_loaded_furniture().has("cyber_lamp"), "ModLoader must load furniture 'cyber_lamp'")
	check(ml.get_mod_bgm_dirs().size() == 1, "ModLoader must discover audio/bgm directory from mod_alpha")
	check(ml.get_mod_conflicts().size() >= 2, "ModLoader must detect student and furniture ID override conflicts")
	check(ml.get_mod_errors().size() >= 1, "ModLoader must record broken student JSON in mod_errors")

	var stud_svc = preload("res://scripts/hub/StudentCatalogService.gd").new()
	var aria_prof: Dictionary = stud_svc.get_student_profile("aria", ml)
	check(str(aria_prof.get("club", "")) == "Alpha Custom Club", "StudentCatalogService must merge custom club from mod extra")
	check(str((aria_prof.get("greetings", {}) as Dictionary).get("MORNING", "")) == "Aria morning Sensei!", "StudentCatalogService must merge custom greetings from mod extra")
	var aria_q5: Dictionary = stud_svc.get_bond_quest_definition("aria", 5, ml)
	check(str(aria_q5.get("title", "")) == "Aria Q5", "StudentCatalogService must merge JSON string bond_quests key '5' cleanly")
	var elena_prof: Dictionary = stud_svc.get_student_profile("elena", ml)
	check(str(elena_prof.get("student_name", "")) == "Elena Beta", "Overriding mod must replace overridden student_name")

	var hub_svc = preload("res://scripts/hub/HubCatalogService.gd").new()
	var lamp_data: FurnitureData = hub_svc.create_furniture_data("cyber_lamp", ml)
	check(lamp_data != null and lamp_data.id == "cyber_lamp", "HubCatalogService must construct FurnitureData from modded furniture JSON")

	var mod_ui_scene: PackedScene = load("res://scenes/ui/mod_manager_menu.tscn")
	var mod_ui: Control = mod_ui_scene.instantiate() as Control
	mod_ui.mod_loader = ml
	root.add_child(mod_ui)
	var list_c := mod_ui.find_child("ModListContainer", true, false) as Container
	var conf_banner := mod_ui.find_child("ConflictBanner", true, false) as Control
	var empty_lbl := mod_ui.find_child("EmptyModsLabel", true, false) as Control
	check(list_c != null and list_c.get_child_count() == 2, "ModManagerUI ModListContainer must contain 1 card per mod (2)")
	check(conf_banner != null and conf_banner.visible == true, "ModManagerUI ConflictBanner must display when conflicts/errors exist")
	check(empty_lbl != null and empty_lbl.visible == false, "EmptyModsLabel must stay hidden when mods exist")
	root.remove_child(mod_ui)
	mod_ui.free()
	ml.free()

	# 5. CelShadingApplier, SettingsManager Presets, Environment & FPSLabel
	var cel_applier = preload("res://scripts/core/CelShadingApplier.gd")
	var dummy_root := Node3D.new()
	var body_mi := MeshInstance3D.new()
	body_mi.name = "BodyMesh"
	var bm := BoxMesh.new()
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.2, 0.6, 0.9)
	bm.material = bmat
	body_mi.mesh = bm
	dummy_root.add_child(body_mi)

	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "GlassMesh"
	var gm := BoxMesh.new()
	var gmat := StandardMaterial3D.new()
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.material = gmat
	glass_mi.mesh = gm
	dummy_root.add_child(glass_mi)

	var halo_mi := MeshInstance3D.new()
	halo_mi.name = "HaloMesh"
	var hm := TorusMesh.new()
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.material = hmat
	halo_mi.mesh = hm
	dummy_root.add_child(halo_mi)

	var styled_cnt: int = cel_applier.apply_to_subtree(dummy_root, true, true)
	check(styled_cnt == 1, "CelShadingApplier must style opaque BodyMesh and skip transparent GlassMesh & HaloMesh")
	var ov_mat := body_mi.get_surface_override_material(0) as ShaderMaterial
	check(ov_mat != null and ov_mat.next_pass is ShaderMaterial, "CelShadingApplier must attach outline next_pass when outline=true")
	check(glass_mi.get_surface_override_material(0) == null and halo_mi.get_surface_override_material(0) == null, "GlassMesh and HaloMesh must preserve null override")

	cel_applier.apply_to_subtree(dummy_root, true, false)
	var ov_no_out := body_mi.get_surface_override_material(0) as ShaderMaterial
	check(ov_no_out != null and ov_no_out.next_pass == null, "CelShadingApplier must drop outline next_pass when outline=false")

	cel_applier.apply_to_subtree(dummy_root, false, false)
	check(body_mi.get_surface_override_material(0) == null, "CelShadingApplier must restore original material when cel=false")

	var test_env := WorldEnvironment.new()
	test_env.environment = Environment.new()
	var test_light := DirectionalLight3D.new()
	var autoload_sm: Node = root.get_node_or_null("SettingsManager")
	check(autoload_sm != null, "SettingsManager autoload must exist")
	var orig_settings: Dictionary = autoload_sm.to_dict()

	autoload_sm.apply_graphics_preset("LOW")
	check(autoload_sm.active_preset == "LOW" and autoload_sm.shadow_tier == 0 and autoload_sm.max_active_students == 3, "LOW preset must update settings correctly")
	cel_applier.apply_environment_settings(test_env, test_light, autoload_sm)
	check(test_env.environment.glow_enabled == false and test_light.shadow_enabled == false, "apply_environment_settings must disable glow & shadow on LOW")

	autoload_sm.apply_graphics_preset("HIGH")
	check(autoload_sm.active_preset == "HIGH" and autoload_sm.dof_enabled == true and autoload_sm.shadow_tier == 3, "HIGH preset must update settings correctly")
	cel_applier.apply_environment_settings(test_env, test_light, autoload_sm)
	check(test_env.environment.glow_enabled == true and test_light.shadow_enabled == true and (test_env.camera_attributes is CameraAttributesPractical) and test_env.camera_attributes.dof_blur_far_enabled == true, "apply_environment_settings must enable glow, shadows, and DOF on HIGH")

	test_light.free()
	test_env.free()
	dummy_root.free()

	# FPSLabel toggle on HUD & CombatHUD + expanded SettingsMenu nodes
	var set_scene: PackedScene = load("res://scenes/ui/settings_menu.tscn")
	var set_inst: Control = set_scene.instantiate() as Control
	for cname in ["PresetLowButton", "PresetMediumButton", "PresetHighButton", "CelShadingCheckBox", "OutlineCheckBox", "ShowFPSCheckBox"]:
		check(set_inst.find_child(cname, true, false) != null, "settings_menu.tscn must contain %s" % cname)
	set_inst.free()

	var hud_inst: CanvasLayer = load("res://scenes/ui/hud.tscn").instantiate() as CanvasLayer
	var chud_inst: CanvasLayer = load("res://scenes/ui/combat_hud.tscn").instantiate() as CanvasLayer
	root.add_child(hud_inst)
	root.add_child(chud_inst)
	autoload_sm.apply_show_fps_counter(true)
	check((hud_inst.find_child("FPSLabel", true, false) as Control).visible == true, "HUD FPSLabel must become visible when show_fps_counter=true")
	check((chud_inst.find_child("FPSLabel", true, false) as Control).visible == true, "CombatHUD FPSLabel must become visible when show_fps_counter=true")
	autoload_sm.apply_show_fps_counter(false)
	check((hud_inst.find_child("FPSLabel", true, false) as Control).visible == false, "HUD FPSLabel must hide when show_fps_counter=false")
	root.remove_child(chud_inst)
	root.remove_child(hud_inst)
	chud_inst.free()
	hud_inst.free()

	autoload_sm.from_dict(orig_settings)

	# 6. Export preset, .gitignore & Modding docs/template
	check(FileAccess.file_exists("res://export_presets.cfg"), "export_presets.cfg must exist")
	var ep_f := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	var ep_txt: String = ep_f.get_as_text() if ep_f != null else ""
	if ep_f != null:
		ep_f.close()
	check(ep_txt.contains("mods/*") and ep_txt.contains("saves/*") and ep_txt.contains("binary_format/embed_pck=false"), "export_presets.cfg must configure portable exclusions without embedded PCK")

	var gi_f := FileAccess.open("res://.gitignore", FileAccess.READ)
	var gi_txt: String = gi_f.get_as_text() if gi_f != null else ""
	if gi_f != null:
		gi_f.close()
	check(gi_txt.contains("build/"), ".gitignore must exclude build/")

	check(FileAccess.file_exists("res://docs/MODDING_GUIDE.md"), "docs/MODDING_GUIDE.md must exist")
	for tmpl in [
		"res://docs/mod_template/sample_custom_mod/mod_info.json",
		"res://docs/mod_template/sample_custom_mod/students/example_student.json",
		"res://docs/mod_template/sample_custom_mod/furniture/example_lamp.json",
	]:
		check(FileAccess.file_exists(tmpl), "Mod template file must exist: %s" % tmpl)
		var tf := FileAccess.open(tmpl, FileAccess.READ)
		var j := JSON.new()
		var ok_parse: bool = (tf != null and j.parse(tf.get_as_text()) == OK and j.data is Dictionary)
		if tf != null:
			tf.close()
		check(ok_parse, "Template JSON must parse cleanly: %s" % tmpl)

	_completed = true
