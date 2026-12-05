# scripts/ui/MainMenuController.gd
class_name MainMenuController
extends Control

const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const HUB_BUILDING_SCENE: String = "res://scenes/hub/zones/schale_building.tscn"

var save_manager: Node = null
var mod_loader: Node = null

var _continue_btn: Button = null
var _new_game_btn: Button = null
var _load_game_btn: Button = null
var _settings_btn: Button = null
var _mods_btn: Button = null
var _quit_btn: Button = null

var _continue_info_lbl: Label = null
var _mods_status_lbl: Label = null
var _save_load_overlay: Control = null
var _settings_menu: Control = null
var _mod_manager_menu: Control = null
var _disclaimer_overlay: Control = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if is_inside_tree():
		get_tree().paused = false
	var sm := _get_save_manager()
	if sm != null and &"track_playtime" in sm:
		sm.set(&"track_playtime", false)

	_resolve_nodes()
	_hide_sub_overlays()
	_connect_signals()
	refresh_menu_state()

	if _disclaimer_overlay != null and _disclaimer_overlay.has_method(&"show_overlay"):
		_disclaimer_overlay.call(&"show_overlay", false)

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
		if audio_mgr != null and audio_mgr.has_method(&"play_bgm") and not bool(audio_mgr.get(&"is_bgm_playing")):
			audio_mgr.call(&"play_bgm", "Constant Moderato")

func _exit_tree() -> void:
	_disconnect_signals()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var ke := event as InputEventKey
	if ke.keycode == KEY_ESCAPE:
		if _disclaimer_overlay != null and _disclaimer_overlay.visible:
			return
		if _save_load_overlay != null and _save_load_overlay.visible:
			_close_save_load_overlay()
			get_viewport().set_input_as_handled()
			return
		if _settings_menu != null and _settings_menu.visible:
			_close_settings_menu()
			get_viewport().set_input_as_handled()
			return
		if _mod_manager_menu != null and _mod_manager_menu.visible:
			_close_mod_manager_menu()
			get_viewport().set_input_as_handled()
			return

func refresh_menu_state() -> void:
	var sm := _get_save_manager()
	var latest_slot: int = -1
	var summary: Dictionary = {}
	if sm != null:
		if sm.has_method(&"get_latest_save_slot"):
			latest_slot = int(sm.call(&"get_latest_save_slot"))
		if latest_slot >= 0 and sm.has_method(&"get_slot_summary"):
			var raw_sum: Variant = sm.call(&"get_slot_summary", latest_slot)
			if raw_sum is Dictionary:
				summary = raw_sum

	if _continue_btn != null:
		_continue_btn.disabled = (latest_slot < 0)
		if latest_slot >= 0 and not summary.is_empty():
			var day_val: int = int(summary.get("day", 1))
			var slot_tag: String = "Auto-Save" if latest_slot == 0 else "Slot %d" % latest_slot
			_continue_btn.text = "Tiếp tục — Ngày %d (%s)" % [day_val, slot_tag]
		else:
			_continue_btn.text = "Tiếp tục (Chưa có Save)"

	if _continue_info_lbl != null:
		if latest_slot >= 0 and not summary.is_empty():
			var day_val: int = int(summary.get("day", 1))
			var credits_val: int = int(summary.get("credits", 0))
			var zraw: String = str(summary.get("zone", "")).strip_edges().to_lower()
			var zresolved: Dictionary = resolve_zone_target_for_save(zraw)
			var zone_str: String = str(zresolved.get("title", "Tòa nhà Schale Chính"))
			var slot_name: String = "Auto-Save (Slot 0)" if latest_slot == 0 else "Slot %d" % latest_slot
			_continue_info_lbl.text = "Bản lưu mới nhất: %s • Ngày %d • %d Credits • %s" % [
				slot_name, day_val, credits_val, zone_str
			]
		else:
			_continue_info_lbl.text = "Chưa phát hiện dữ liệu lưu. Nhấn 'Trò chơi Mới' để bắt đầu ngày đầu tiên tại Schale."

	var ml := _get_mod_loader()
	if _mods_status_lbl != null:
		if ml != null:
			var total_mods: int = 0
			var enabled_mods: int = 0
			var conflicts: int = 0
			if ml.has_method(&"get_loaded_mods"):
				var all_m: Variant = ml.call(&"get_loaded_mods")
				if all_m is Array:
					total_mods = (all_m as Array).size()
			if ml.has_method(&"get_enabled_mods"):
				var en_m: Variant = ml.call(&"get_enabled_mods")
				if en_m is Array:
					enabled_mods = (en_m as Array).size()
			if ml.has_method(&"get_mod_conflicts"):
				var conf_arr: Variant = ml.call(&"get_mod_conflicts")
				if conf_arr is Array:
					conflicts = (conf_arr as Array).size()
			var conflict_note: String = " • %d xung đột" % conflicts if conflicts > 0 else " • Sạch xung đột"
			_mods_status_lbl.text = "Mod Engine: %d/%d đang bật%s" % [enabled_mods, total_mods, conflict_note]
		else:
			_mods_status_lbl.text = "Mod Engine: Chưa phát hiện mod ngoài"

func continue_latest_save() -> bool:
	var sm := _get_save_manager()
	if sm == null or not sm.has_method(&"get_latest_save_slot") or not sm.has_method(&"load_game"):
		return false
	var latest_slot: int = int(sm.call(&"get_latest_save_slot"))
	if latest_slot < 0:
		return false
	if bool(sm.call(&"load_game", latest_slot)):
		_enter_hub_for_current_zone()
		return true
	return false

func start_new_game() -> void:
	var sm := _get_save_manager()
	if sm != null and sm.has_method(&"reset_to_new_game"):
		sm.call(&"reset_to_new_game")
	var start_zone: Dictionary = resolve_zone_target_for_save("schale_building")
	var target: String = str(start_zone.get("scene_path", HUB_BUILDING_SCENE))
	var spawn_id: String = str(start_zone.get("default_spawn_id", "default"))
	var zone_title: String = str(start_zone.get("title", ""))
	_transition_to_scene(target, spawn_id, zone_title)

func _on_continue_pressed() -> void:
	continue_latest_save()

func _on_new_game_pressed() -> void:
	start_new_game()

func _on_load_game_pressed() -> void:
	if _save_load_overlay != null and _save_load_overlay.has_method(&"open_overlay"):
		_save_load_overlay.set(&"save_manager", _get_save_manager())
		_save_load_overlay.call(&"open_overlay", "LOAD")

func _on_settings_pressed() -> void:
	if _settings_menu != null:
		if _settings_menu.has_method(&"_sync_from_manager"):
			_settings_menu.call(&"_sync_from_manager")
		_settings_menu.visible = true

func _on_mods_pressed() -> void:
	if _mod_manager_menu != null:
		if _mod_manager_menu.has_method(&"refresh_mod_list"):
			_mod_manager_menu.call(&"refresh_mod_list")
		_mod_manager_menu.visible = true

func _on_quit_pressed() -> void:
	if is_inside_tree():
		get_tree().quit()

func _on_save_slot_loaded(_slot: int) -> void:
	_close_save_load_overlay()
	_enter_hub_for_current_zone()

func _on_save_slot_deleted(_slot: int) -> void:
	refresh_menu_state()

func _close_save_load_overlay() -> void:
	if _save_load_overlay != null:
		if _save_load_overlay.has_method(&"close_overlay"):
			if bool(_save_load_overlay.get(&"is_open")):
				_save_load_overlay.set(&"is_open", false)
		_save_load_overlay.visible = false
	refresh_menu_state()

func _close_settings_menu() -> void:
	if _settings_menu != null:
		_settings_menu.visible = false

func _close_mod_manager_menu() -> void:
	if _mod_manager_menu != null:
		_mod_manager_menu.visible = false
	refresh_menu_state()

func _on_mods_reloaded() -> void:
	refresh_menu_state()

func _on_disclaimer_accepted() -> void:
	refresh_menu_state()

func resolve_zone_target_for_save(zone_id: String) -> Dictionary:
	return WorldMapCatalogScript.resolve_zone_or_fallback(zone_id, _get_mod_loader())

func _enter_hub_for_current_zone() -> void:
	var sm := _get_save_manager()
	var zone_id: String = str(sm.get(&"current_zone")) if (sm != null and &"current_zone" in sm) else "schale_building"
	var resolved: Dictionary = resolve_zone_target_for_save(zone_id)
	var target: String = str(resolved.get("scene_path", HUB_BUILDING_SCENE))
	var spawn_id: String = str(resolved.get("default_spawn_id", "default"))
	var zone_title: String = str(resolved.get("title", ""))
	if bool(resolved.get("was_fallback", false)) and sm != null and &"current_zone" in sm:
		sm.set(&"current_zone", str(resolved.get("zone_id", "schale_building")))
	_transition_to_scene(target, spawn_id, zone_title)

func _transition_to_scene(scene_path: String, spawn_id: String = "default", zone_title: String = "") -> void:
	if not is_inside_tree():
		return
	var ztm := get_node_or_null("/root/ZoneTransitionManager")
	if ztm != null and ztm.has_method(&"transition_to"):
		ztm.call(&"transition_to", scene_path, spawn_id, zone_title)
	elif ResourceLoader.exists(scene_path):
		get_tree().change_scene_to_file(scene_path)

func _resolve_nodes() -> void:
	_continue_btn = find_child("ContinueButton", true, false) as Button
	_new_game_btn = find_child("NewGameButton", true, false) as Button
	_load_game_btn = find_child("LoadGameButton", true, false) as Button
	_settings_btn = find_child("SettingsButton", true, false) as Button
	_mods_btn = find_child("ModManagerButton", true, false) as Button
	_quit_btn = find_child("QuitButton", true, false) as Button
	_continue_info_lbl = find_child("ContinueInfoLabel", true, false) as Label
	_mods_status_lbl = find_child("ModsStatusLabel", true, false) as Label
	_save_load_overlay = find_child("SaveLoadOverlay", true, false) as Control
	_settings_menu = find_child("SettingsMenu", true, false) as Control
	_mod_manager_menu = find_child("ModManagerMenu", true, false) as Control
	_disclaimer_overlay = find_child("DisclaimerOverlay", true, false) as Control

func _hide_sub_overlays() -> void:
	if _save_load_overlay != null:
		_save_load_overlay.visible = false
	if _settings_menu != null:
		_settings_menu.visible = false
	if _mod_manager_menu != null:
		_mod_manager_menu.visible = false

func _connect_signals() -> void:
	if _continue_btn != null and not _continue_btn.pressed.is_connected(_on_continue_pressed):
		_continue_btn.pressed.connect(_on_continue_pressed)
	if _new_game_btn != null and not _new_game_btn.pressed.is_connected(_on_new_game_pressed):
		_new_game_btn.pressed.connect(_on_new_game_pressed)
	if _load_game_btn != null and not _load_game_btn.pressed.is_connected(_on_load_game_pressed):
		_load_game_btn.pressed.connect(_on_load_game_pressed)
	if _settings_btn != null and not _settings_btn.pressed.is_connected(_on_settings_pressed):
		_settings_btn.pressed.connect(_on_settings_pressed)
	if _mods_btn != null and not _mods_btn.pressed.is_connected(_on_mods_pressed):
		_mods_btn.pressed.connect(_on_mods_pressed)
	if _quit_btn != null and not _quit_btn.pressed.is_connected(_on_quit_pressed):
		_quit_btn.pressed.connect(_on_quit_pressed)

	if _save_load_overlay != null:
		if _save_load_overlay.has_signal(&"closed") and not _save_load_overlay.is_connected(&"closed", _close_save_load_overlay):
			_save_load_overlay.connect(&"closed", _close_save_load_overlay)
		if _save_load_overlay.has_signal(&"slot_loaded") and not _save_load_overlay.is_connected(&"slot_loaded", _on_save_slot_loaded):
			_save_load_overlay.connect(&"slot_loaded", _on_save_slot_loaded)
		if _save_load_overlay.has_signal(&"slot_deleted") and not _save_load_overlay.is_connected(&"slot_deleted", _on_save_slot_deleted):
			_save_load_overlay.connect(&"slot_deleted", _on_save_slot_deleted)

	if _settings_menu != null and _settings_menu.has_signal(&"back_requested"):
		if not _settings_menu.is_connected(&"back_requested", _close_settings_menu):
			_settings_menu.connect(&"back_requested", _close_settings_menu)

	if _mod_manager_menu != null:
		if _mod_manager_menu.has_signal(&"back_requested") and not _mod_manager_menu.is_connected(&"back_requested", _close_mod_manager_menu):
			_mod_manager_menu.connect(&"back_requested", _close_mod_manager_menu)
		if _mod_manager_menu.has_signal(&"mods_reloaded") and not _mod_manager_menu.is_connected(&"mods_reloaded", _on_mods_reloaded):
			_mod_manager_menu.connect(&"mods_reloaded", _on_mods_reloaded)

	if _disclaimer_overlay != null and _disclaimer_overlay.has_signal(&"disclaimer_accepted"):
		if not _disclaimer_overlay.is_connected(&"disclaimer_accepted", _on_disclaimer_accepted):
			_disclaimer_overlay.connect(&"disclaimer_accepted", _on_disclaimer_accepted)

func _disconnect_signals() -> void:
	if _continue_btn != null and is_instance_valid(_continue_btn) and _continue_btn.pressed.is_connected(_on_continue_pressed):
		_continue_btn.pressed.disconnect(_on_continue_pressed)
	if _new_game_btn != null and is_instance_valid(_new_game_btn) and _new_game_btn.pressed.is_connected(_on_new_game_pressed):
		_new_game_btn.pressed.disconnect(_on_new_game_pressed)
	if _load_game_btn != null and is_instance_valid(_load_game_btn) and _load_game_btn.pressed.is_connected(_on_load_game_pressed):
		_load_game_btn.pressed.disconnect(_on_load_game_pressed)
	if _settings_btn != null and is_instance_valid(_settings_btn) and _settings_btn.pressed.is_connected(_on_settings_pressed):
		_settings_btn.pressed.disconnect(_on_settings_pressed)
	if _mods_btn != null and is_instance_valid(_mods_btn) and _mods_btn.pressed.is_connected(_on_mods_pressed):
		_mods_btn.pressed.disconnect(_on_mods_pressed)
	if _quit_btn != null and is_instance_valid(_quit_btn) and _quit_btn.pressed.is_connected(_on_quit_pressed):
		_quit_btn.pressed.disconnect(_on_quit_pressed)

	if _save_load_overlay != null and is_instance_valid(_save_load_overlay):
		if _save_load_overlay.has_signal(&"closed") and _save_load_overlay.is_connected(&"closed", _close_save_load_overlay):
			_save_load_overlay.disconnect(&"closed", _close_save_load_overlay)
		if _save_load_overlay.has_signal(&"slot_loaded") and _save_load_overlay.is_connected(&"slot_loaded", _on_save_slot_loaded):
			_save_load_overlay.disconnect(&"slot_loaded", _on_save_slot_loaded)
		if _save_load_overlay.has_signal(&"slot_deleted") and _save_load_overlay.is_connected(&"slot_deleted", _on_save_slot_deleted):
			_save_load_overlay.disconnect(&"slot_deleted", _on_save_slot_deleted)

	if _settings_menu != null and is_instance_valid(_settings_menu) and _settings_menu.has_signal(&"back_requested"):
		if _settings_menu.is_connected(&"back_requested", _close_settings_menu):
			_settings_menu.disconnect(&"back_requested", _close_settings_menu)

	if _mod_manager_menu != null and is_instance_valid(_mod_manager_menu):
		if _mod_manager_menu.has_signal(&"back_requested") and _mod_manager_menu.is_connected(&"back_requested", _close_mod_manager_menu):
			_mod_manager_menu.disconnect(&"back_requested", _close_mod_manager_menu)
		if _mod_manager_menu.has_signal(&"mods_reloaded") and _mod_manager_menu.is_connected(&"mods_reloaded", _on_mods_reloaded):
			_mod_manager_menu.disconnect(&"mods_reloaded", _on_mods_reloaded)

	if _disclaimer_overlay != null and is_instance_valid(_disclaimer_overlay) and _disclaimer_overlay.has_signal(&"disclaimer_accepted"):
		if _disclaimer_overlay.is_connected(&"disclaimer_accepted", _on_disclaimer_accepted):
			_disclaimer_overlay.disconnect(&"disclaimer_accepted", _on_disclaimer_accepted)

func _get_save_manager() -> Node:
	if save_manager != null and is_instance_valid(save_manager):
		return save_manager
	if is_inside_tree():
		return get_node_or_null("/root/SaveManager")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("SaveManager")
	return null

func _get_mod_loader() -> Node:
	if mod_loader != null and is_instance_valid(mod_loader):
		return mod_loader
	if is_inside_tree():
		return get_node_or_null("/root/ModLoader")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null
