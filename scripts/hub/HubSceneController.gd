# scripts/hub/HubSceneController.gd
class_name HubSceneController
extends Node3D

const MissionTerminalScript := preload("res://scripts/hub/MissionTerminal.gd")
const SortieDispatchServiceScript := preload("res://scripts/combat/SortieDispatchService.gd")
const VisitorSpawnerScript := preload("res://scripts/hub/VisitorSpawner.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const HubStudentNPCScript := preload("res://scripts/hub/HubStudentNPC.gd")
const StudentInteractionOverlayScript := preload("res://scripts/ui/StudentInteractionOverlay.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const DisclaimerOverlayScene := preload("res://scenes/ui/disclaimer_overlay.tscn")
const InteractionOverlayScene := preload("res://scenes/ui/student_interaction_overlay.tscn")
const StudentRosterScene := preload("res://scenes/ui/student_roster_menu.tscn")
const HubStationInteractableScript := preload("res://scripts/hub/HubStationInteractable.gd")
const HubLightingControllerScript := preload("res://scripts/hub/HubLightingController.gd")
const OfficeDecorationControllerScript := preload("res://scripts/hub/OfficeDecorationController.gd")
const FurnitureMeshFactoryScript := preload("res://scripts/hub/FurnitureMeshFactory.gd")
const SupplyShopScene := preload("res://scenes/ui/supply_shop_overlay.tscn")
const FurnitureCraftingScene := preload("res://scenes/ui/furniture_crafting_overlay.tscn")
const OfficeBuildScene := preload("res://scenes/ui/office_build_overlay.tscn")
const RestSofaScene := preload("res://scenes/ui/rest_sofa_overlay.tscn")
const Angel24ClerkNPCScript := preload("res://scripts/hub/Angel24ClerkNPC.gd")
const ClerkInteractionOverlayScene := preload("res://scenes/ui/clerk_interaction_overlay.tscn")
const SaveLoadOverlayScene := preload("res://scenes/ui/save_load_overlay.tscn")
const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")
const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const ShibaClerkNPCScript := preload("res://scripts/hub/ShibaClerkNPC.gd")
const RamenShopScene := preload("res://scenes/ui/ramen_shop_overlay.tscn")
const SenseiWorkScene := preload("res://scenes/ui/sensei_work_overlay.tscn")
const DailyPickupItemScript := preload("res://scripts/hub/DailyPickupItem.gd")
const StudentScheduleServiceScript := preload("res://scripts/hub/StudentScheduleService.gd")
const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")
const TITLE_SCREEN_SCENE: String = "res://scenes/ui/main_menu.tscn"

@export var hud_path: NodePath
@export var sensei_path: NodePath
@export var phone_os_path: NodePath
@export var pause_menu_path: NodePath
@export var settings_menu_path: NodePath
@export var mod_manager_path: NodePath
@export var shittim_chest_path: NodePath
@export var zone_id_override: String = ""

var hud: HUDManager = null
var sensei: SenseiController = null
var phone_os: PhoneOSManager = null
var pause_menu: PauseMenuManager = null
var settings_menu: Control = null
var mod_manager: ModManagerUI = null
var shittim_chest: ShittimChestSpaceManager = null
var mission_terminal: InteractableBase = null
var interaction_overlay: Control = null
var student_roster: Control = null
var disclaimer_overlay: Control = null
var supply_shop_overlay: Control = null
var furniture_crafting_overlay: Control = null
var office_build_overlay: Control = null
var rest_sofa_overlay: Control = null
var ramen_shop_overlay: Control = null
var sensei_work_overlay: Control = null
var clerk_interaction_overlay: Control = null
var save_load_overlay: Control = null
var cooking_station: Node = null
var lighting_controller: HubLightingControllerScript = null
var decoration_controller: OfficeDecorationControllerScript = null
var shop_station: InteractableBase = null
var angel24_clerk: InteractableBase = null
var shiba_clerk: InteractableBase = null
var crafting_station: InteractableBase = null
var rest_sofa_station: InteractableBase = null
var work_desk_station: InteractableBase = null
var bus_stop_station: InteractableBase = null
var abydos_taskboard_station: InteractableBase = null
var current_zone_id: String = ""
var _zone_def: Dictionary = {}
var _connected_stations: Array[Node] = []
var _connected_clerks: Array[Node] = []
var _connected_portals: Array[Node] = []
var _pending_portal_curfew_key: String = ""
var visitor_spawner := VisitorSpawnerScript.new()
var _sortie_service := SortieDispatchServiceScript.new()
var _catalog := StudentCatalogServiceScript.new()
var _schedule_service := StudentScheduleServiceScript.new()
var _economy_service := EconomyComfortServiceScript.new()
var _zone_quest_service := ZoneQuestServiceScript.new()
var invite_arrival_delay_override: float = -1.0
var last_shift_notification: String = ""
var last_missed_shift_notification: String = ""
var last_weekly_penalty_notification: String = ""
var _pending_shift_refresh: bool = false
var _pending_shift_reason: String = ""
var _pending_arrived_names: Array[String] = []
var _suppress_missed_shift_once: bool = false
var _last_invite_ui_tick: float = 0.0
var _visitors_container: Node3D = null
var _spawned_visitors: Array[Node] = []
var last_visitor_result: Dictionary = {}
var _overlay_layer: CanvasLayer = null
var _roster_layer: CanvasLayer = null
var _disclaimer_layer: CanvasLayer = null
var _shop_layer: CanvasLayer = null
var _crafting_layer: CanvasLayer = null
var _build_layer: CanvasLayer = null
var _rest_layer: CanvasLayer = null
var _ramen_layer: CanvasLayer = null
var _work_layer: CanvasLayer = null
var _clerk_layer: CanvasLayer = null
var _save_load_layer: CanvasLayer = null
var _saved_hub_pos: Vector3 = Vector3.ZERO
var _saved_hub_rot_y: float = 0.0
var _has_saved_hub_transform: bool = false
var _saved_hub_world_env: Environment = null
var _stashed_hub_env: bool = false
var _shittim_signals_connected: bool = false
var _interaction_cam: Camera3D = null
var _cam_tween: Tween = null
var _active_interact_npc: Node = null
var _last_phone_tab_before_roster: String = ""
var _inworld_base_xf: Transform3D = Transform3D.IDENTITY
var _inworld_target_fov: float = 56.0
var _inworld_closeup_active: bool = false
var _is_exiting_inworld_cam: bool = false
var _cam_exit_elapsed: float = 0.0
var _cam_exit_duration: float = 0.34
var _cam_exit_start_xf: Transform3D = Transform3D.IDENTITY
var _cam_exit_start_fov: float = 56.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_resolve_nodes()
	var mod_loader_node: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	current_zone_id = _detect_current_zone_id(mod_loader_node)
	_zone_def = WorldMapCatalogScript.get_zone_def(current_zone_id, mod_loader_node) if not current_zone_id.is_empty() else {}
	_ensure_mission_terminal()
	_ensure_work_desk_station()
	_ensure_lighting_controller()
	_ensure_decoration_controller()
	_ensure_hub_stations()
	_ensure_interaction_overlay()
	_ensure_student_roster()
	_ensure_phase3c_overlays()
	_ensure_disclaimer_overlay()
	_ensure_save_load_overlay()
	var save_mgr_node: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr_node != null:
		if &"track_playtime" in save_mgr_node:
			save_mgr_node.set(&"track_playtime", true)
		if &"current_zone" in save_mgr_node and not current_zone_id.is_empty():
			save_mgr_node.set(&"current_zone", current_zone_id)
		if save_mgr_node.has_method(&"unlock_hub_student") and not _zone_def.is_empty():
			var unlock_var: Variant = _zone_def.get("unlock_students_on_visit", [])
			if unlock_var is Array:
				for raw_usid in (unlock_var as Array):
					var usid: String = str(raw_usid).strip_edges()
					if not usid.is_empty():
						save_mgr_node.call(&"unlock_hub_student", usid)
	if not current_zone_id.is_empty() and phone_os != null and is_instance_valid(phone_os) and phone_os.has_method(&"set_current_hub_zone"):
		phone_os.call(&"set_current_hub_zone", current_zone_id)
	_register_zone_spawn_points()
	_apply_pending_spawn_point()
	if DisplayServer.get_name() != "headless":
		if save_mgr_node != null and save_mgr_node.has_method(&"grant_starter_pack_if_needed"):
			save_mgr_node.call(&"grant_starter_pack_if_needed")
	if decoration_controller != null:
		decoration_controller.rebuild_from_save()
	var init_dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if init_dcm != null and not _resolve_effective_zone_id().is_empty():
		var init_day: int = maxi(1, int(init_dcm.get(&"current_day")))
		var init_tod: String = str(init_dcm.call(&"get_time_of_day")) if init_dcm.has_method(&"get_time_of_day") else "MORNING"
		sync_schedule_clock(init_day, init_tod, false, false)
	refresh_office_visitors()
	_schedule_unread_missed_shift_notes()
	_schedule_pending_weekly_penalty_notice()
	_refresh_daily_pickups()
	_sync_lighting_and_clock(true)
	_apply_graphics_settings_to_hub()
	_connect_signals()
	if settings_menu != null:
		settings_menu.visible = false
	if mod_manager != null:
		mod_manager.visible = false
	_sync_mouse_mode()
	if DisplayServer.get_name() != "headless":
		var audio_mgr := get_node_or_null("/root/AudioManager")
		if audio_mgr != null and audio_mgr.has_method(&"play_bgm"):
			var zone_bgm: String = str(_zone_def.get("bgm_track", "")).strip_edges()
			if not zone_bgm.is_empty():
				audio_mgr.call(&"play_bgm", zone_bgm)
				if phone_os != null and is_instance_valid(phone_os) and &"current_bgm_track" in phone_os:
					phone_os.set(&"current_bgm_track", zone_bgm)
			elif not bool(audio_mgr.get(&"is_bgm_playing")):
				var initial_track: String = phone_os.current_bgm_track if phone_os != null else "Constant Moderato"
				audio_mgr.call(&"play_bgm", initial_track)

func _process(delta: float) -> void:
	step_invite_timers(delta)
	if _is_exiting_inworld_cam:
		_step_inworld_camera_exit(delta)
		return
	var student_talk_open: bool = (interaction_overlay != null and is_instance_valid(interaction_overlay) and bool(interaction_overlay.get(&"is_open")))
	var clerk_talk_open: bool = (clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay) and bool(clerk_interaction_overlay.get(&"is_open")))
	if (
		_interaction_cam != null
		and is_instance_valid(_interaction_cam)
		and _interaction_cam.current
		and not _inworld_closeup_active
		and (_cam_tween == null or not is_instance_valid(_cam_tween) or not _cam_tween.is_running())
		and (student_talk_open or clerk_talk_open)
		and _active_interact_npc != null
		and is_instance_valid(_active_interact_npc)
		and sensei != null
		and is_instance_valid(sensei)
	):
		var s_pos: Vector3 = sensei.global_position if sensei.is_inside_tree() else sensei.position
		var n3 := _active_interact_npc as Node3D
		if n3 != null:
			var n_pos: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
			var xz_dist: float = Vector2(s_pos.x - n_pos.x, s_pos.z - n_pos.z).length()
			var active_ov: Control = interaction_overlay if student_talk_open else clerk_interaction_overlay
			var walk_away_dist: float = float(active_ov.get(&"walk_away_distance")) if &"walk_away_distance" in active_ov else 3.2
			var retreat_t: float = clampf((xz_dist - 1.85) / maxf(0.4, walk_away_dist - 1.85), 0.0, 1.0)
			var src_cam: Camera3D = sensei.get_active_camera() if sensei.has_method(&"get_active_camera") else null
			if src_cam != null and is_instance_valid(src_cam) and src_cam.is_inside_tree() and _interaction_cam.is_inside_tree():
				var blend_target_xf: Transform3D = _inworld_base_xf.interpolate_with(src_cam.global_transform, retreat_t * 0.55)
				var blend_target_fov: float = lerpf(_inworld_target_fov, src_cam.fov, retreat_t * 0.55)
				var weight: float = 1.0 - exp(-10.0 * delta)
				_interaction_cam.global_transform = _interaction_cam.global_transform.interpolate_with(blend_target_xf, weight)
				_interaction_cam.fov = lerpf(_interaction_cam.fov, blend_target_fov, weight)

func _exit_tree() -> void:
	var save_mgr_node: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr_node != null and &"track_playtime" in save_mgr_node:
		save_mgr_node.set(&"track_playtime", false)
	_restore_hub_environment()
	if decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active:
		decoration_controller.exit_build_mode(sensei)
	_exit_inworld_camera(true)
	_disconnect_signals()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key_event := event as InputEventKey
	match key_event.keycode:
		KEY_ESCAPE:
			_handle_escape()
		KEY_TAB, KEY_P:
			_handle_toggle_phone()
		KEY_U:
			_handle_toggle_student_roster()
		KEY_B:
			_handle_toggle_build_mode()
		KEY_F1:
			_handle_toggle_shittim_chest()

func _handle_escape() -> void:
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible:
		return
	if settings_menu != null and settings_menu.visible:
		_close_settings_menu()
		return
	if save_load_overlay != null and is_instance_valid(save_load_overlay) and bool(save_load_overlay.get(&"is_open")):
		save_load_overlay.call(&"close_overlay")
		return
	if mod_manager != null and mod_manager.visible:
		_close_mod_manager()
		return
	if decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active:
		_exit_build_mode_and_ui()
		return
	if supply_shop_overlay != null and is_instance_valid(supply_shop_overlay) and bool(supply_shop_overlay.get(&"is_open")):
		supply_shop_overlay.call(&"close_shop")
		_sync_mouse_mode()
		return
	if ramen_shop_overlay != null and is_instance_valid(ramen_shop_overlay) and bool(ramen_shop_overlay.get(&"is_open")):
		ramen_shop_overlay.call(&"close_shop")
		_sync_mouse_mode()
		return
	if furniture_crafting_overlay != null and is_instance_valid(furniture_crafting_overlay) and bool(furniture_crafting_overlay.get(&"is_open")):
		furniture_crafting_overlay.call(&"close_crafting")
		_sync_mouse_mode()
		return
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay) and bool(rest_sofa_overlay.get(&"is_open")):
		rest_sofa_overlay.call(&"close_rest_menu")
		_sync_mouse_mode()
		return
	if sensei_work_overlay != null and is_instance_valid(sensei_work_overlay) and bool(sensei_work_overlay.get(&"is_open")):
		sensei_work_overlay.call(&"close_work_menu")
		_sync_mouse_mode()
		return
	if cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true):
		if cooking_station.has_method(&"close_cooking"):
			cooking_station.call(&"close_cooking")
		_sync_mouse_mode()
		return
	if student_roster != null and is_instance_valid(student_roster) and (&"is_open" in student_roster and student_roster.get(&"is_open") == true):
		if student_roster.has_method(&"close_roster"):
			student_roster.call(&"close_roster")
		_sync_mouse_mode()
		return
	if interaction_overlay != null and bool(interaction_overlay.get(&"is_open")):
		if bool(interaction_overlay.get(&"is_closeup_active")) and interaction_overlay.has_method(&"exit_intimacy_closeup"):
			interaction_overlay.call(&"exit_intimacy_closeup")
		elif interaction_overlay.has_method(&"close_overlay"):
			interaction_overlay.call(&"close_overlay")
		_sync_mouse_mode()
		return
	if clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay) and bool(clerk_interaction_overlay.get(&"is_open")):
		clerk_interaction_overlay.call(&"close_overlay")
		_sync_mouse_mode()
		return
	if phone_os != null and phone_os.is_open:
		phone_os.toggle()
		_sync_mouse_mode()
		return
	if shittim_chest != null and shittim_chest.is_loaded:
		shittim_chest.exit_space()
		_sync_mouse_mode()
		return
	if pause_menu != null:
		pause_menu.toggle_pause()
		_sync_mouse_mode()

func _is_blocking_modal_open() -> bool:
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible:
		return true
	if pause_menu != null and pause_menu.is_paused:
		return true
	if settings_menu != null and settings_menu.visible:
		return true
	if save_load_overlay != null and is_instance_valid(save_load_overlay) and bool(save_load_overlay.get(&"is_open")):
		return true
	if mod_manager != null and mod_manager.visible:
		return true
	if cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true):
		return true
	if student_roster != null and is_instance_valid(student_roster) and (&"is_open" in student_roster and student_roster.get(&"is_open") == true):
		return true
	if interaction_overlay != null and bool(interaction_overlay.get(&"is_open")):
		return true
	if clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay) and bool(clerk_interaction_overlay.get(&"is_open")):
		return true
	if supply_shop_overlay != null and is_instance_valid(supply_shop_overlay) and bool(supply_shop_overlay.get(&"is_open")):
		return true
	if ramen_shop_overlay != null and is_instance_valid(ramen_shop_overlay) and bool(ramen_shop_overlay.get(&"is_open")):
		return true
	if furniture_crafting_overlay != null and is_instance_valid(furniture_crafting_overlay) and bool(furniture_crafting_overlay.get(&"is_open")):
		return true
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay) and bool(rest_sofa_overlay.get(&"is_open")):
		return true
	if sensei_work_overlay != null and is_instance_valid(sensei_work_overlay) and bool(sensei_work_overlay.get(&"is_open")):
		return true
	return false

func _handle_toggle_phone() -> void:
	if _is_blocking_modal_open():
		return
	if shittim_chest != null and shittim_chest.is_loaded and not shittim_chest.free_walk_mode:
		return
	if decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active:
		return
	if phone_os != null:
		phone_os.toggle()
		_sync_mouse_mode()

func _handle_toggle_student_roster() -> void:
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible:
		return
	if cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true):
		return
	if pause_menu != null and pause_menu.is_paused:
		return
	if shittim_chest != null and shittim_chest.is_loaded and not shittim_chest.free_walk_mode:
		return
	if decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active:
		return
	if supply_shop_overlay != null and is_instance_valid(supply_shop_overlay) and bool(supply_shop_overlay.get(&"is_open")):
		return
	if ramen_shop_overlay != null and is_instance_valid(ramen_shop_overlay) and bool(ramen_shop_overlay.get(&"is_open")):
		return
	if furniture_crafting_overlay != null and is_instance_valid(furniture_crafting_overlay) and bool(furniture_crafting_overlay.get(&"is_open")):
		return
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay) and bool(rest_sofa_overlay.get(&"is_open")):
		return
	if sensei_work_overlay != null and is_instance_valid(sensei_work_overlay) and bool(sensei_work_overlay.get(&"is_open")):
		return
	if clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay) and bool(clerk_interaction_overlay.get(&"is_open")):
		return
	if interaction_overlay != null and bool(interaction_overlay.get(&"is_open")) and bool(interaction_overlay.get(&"is_closeup_active")):
		return
	_ensure_student_roster()
	if student_roster == null:
		return
	if &"is_open" in student_roster and student_roster.get(&"is_open") == true:
		student_roster.call(&"close_roster")
	else:
		if interaction_overlay != null and bool(interaction_overlay.get(&"is_open")) and interaction_overlay.has_method(&"close_overlay"):
			interaction_overlay.call(&"close_overlay")
		if phone_os != null and phone_os.is_open:
			_last_phone_tab_before_roster = phone_os.active_tab
			phone_os.toggle()
		var ids := _get_active_visitor_ids()
		if shittim_chest != null and shittim_chest.is_loaded and shittim_chest.free_walk_mode:
			for mid in ["arona", "plana"]:
				if not ids.has(mid):
					ids.append(mid)
		student_roster.call(&"open_roster", "", ids)
	_sync_mouse_mode()

func _handle_toggle_build_mode() -> void:
	if _is_blocking_modal_open():
		return
	if shittim_chest != null and shittim_chest.is_loaded:
		return
	if phone_os != null and phone_os.is_open:
		return
	_ensure_decoration_controller()
	_ensure_phase3c_overlays()
	if decoration_controller == null:
		return
	if decoration_controller.is_build_mode_active:
		_exit_build_mode_and_ui()
		return
	var has_floor2: bool = find_child("Floor2_OfficeFloor", true, false) != null
	if has_floor2 and sensei != null and is_instance_valid(sensei):
		var sy: float = sensei.global_position.y if sensei.is_inside_tree() else sensei.position.y
		if sy < 3.5:
			if hud != null and hud.has_method(&"show_notification"):
				hud.call(&"show_notification", "Hãy lên Văn phòng Tầng 2 rồi bấm [B] để trang trí nội thất!", 3.2)
			return
	if decoration_controller.enter_build_mode(sensei):
		if hud != null:
			hud.update_interaction_prompt("")
		if office_build_overlay != null and office_build_overlay.has_method(&"open_build_ui"):
			office_build_overlay.call(&"open_build_ui", decoration_controller.selected_furniture_id, decoration_controller.get_office_comfort_score(), null, decoration_controller.active_tool)
	_sync_mouse_mode()

func _exit_build_mode_and_ui() -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.exit_build_mode(sensei)
	if office_build_overlay != null and is_instance_valid(office_build_overlay) and office_build_overlay.has_method(&"close_build_ui"):
		office_build_overlay.call(&"close_build_ui")
	if sensei != null and is_instance_valid(sensei) and sensei.has_method(&"_update_interactable_focus"):
		sensei.call(&"_update_interactable_focus")
	_sync_mouse_mode()

func _handle_toggle_shittim_chest() -> void:
	if _is_blocking_modal_open():
		return
	if decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active:
		return
	if shittim_chest == null:
		return
	if shittim_chest.is_loaded:
		shittim_chest.exit_space()
	else:
		if phone_os != null and phone_os.is_open:
			phone_os.toggle()
		if sensei != null and is_instance_valid(sensei):
			if &"is_sitting" in sensei and bool(sensei.get(&"is_sitting")) and sensei.has_method(&"stand_up"):
				sensei.call(&"stand_up")
			_saved_hub_pos = sensei.global_position if sensei.is_inside_tree() else sensei.position
			_saved_hub_rot_y = sensei.rotation.y
			_has_saved_hub_transform = true
		_stash_hub_environment()
		var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
		if shittim_chest.enter_walkable_space(Vector3(0.0, 120.0, 0.0), save_mgr):
			_wire_walkable_shittim_actors()
			if sensei != null and is_instance_valid(sensei):
				var spawn_pos: Vector3 = shittim_chest.get_player_spawn_position()
				if sensei.is_inside_tree():
					sensei.global_position = spawn_pos
				else:
					sensei.position = spawn_pos
				sensei.rotation.y = 0.0
				if sensei.has_method(&"set_cameras_current"):
					sensei.call(&"set_cameras_current", true)
		else:
			_restore_hub_environment()
	_sync_mouse_mode()

func _on_settings_requested() -> void:
	if settings_menu != null:
		settings_menu.visible = true
	if pause_menu != null:
		pause_menu.visible = false
	_sync_mouse_mode()

func _close_settings_menu() -> void:
	if settings_menu != null:
		settings_menu.visible = false
	if pause_menu != null and pause_menu.is_paused:
		pause_menu.visible = true
	_sync_mouse_mode()

func _open_save_load_overlay(mode: String) -> void:
	_ensure_save_load_overlay()
	if save_load_overlay != null and is_instance_valid(save_load_overlay):
		if save_load_overlay.has_method(&"open_overlay"):
			save_load_overlay.call(&"open_overlay", mode)
	if pause_menu != null:
		pause_menu.visible = false
	_sync_mouse_mode()

func _on_save_menu_requested() -> void:
	_open_save_load_overlay("SAVE")

func _on_load_menu_requested() -> void:
	_open_save_load_overlay("LOAD")

func _close_save_load_overlay() -> void:
	if save_load_overlay != null and is_instance_valid(save_load_overlay):
		if bool(save_load_overlay.get(&"is_open")) and save_load_overlay.has_method(&"close_overlay"):
			save_load_overlay.set(&"is_open", false)
		save_load_overlay.visible = false
	if pause_menu != null and pause_menu.is_paused:
		pause_menu.visible = true
	_sync_mouse_mode()

func _on_hub_save_slot_loaded(_slot: int) -> void:
	if save_load_overlay != null and is_instance_valid(save_load_overlay):
		save_load_overlay.set(&"is_open", false)
		save_load_overlay.visible = false
	if pause_menu != null and pause_menu.is_paused:
		pause_menu.toggle_pause()
	if is_inside_tree():
		get_tree().paused = false
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	var saved_zone: String = str(save_mgr.get(&"current_zone")).strip_edges().to_lower() if (save_mgr != null and &"current_zone" in save_mgr) else ""
	if not saved_zone.is_empty():
		var resolved: Dictionary = WorldMapCatalogScript.resolve_zone_or_fallback(saved_zone, mod_loader)
		var target_zid: String = str(resolved.get("zone_id", "")).strip_edges().to_lower()
		var target_scene: String = str(resolved.get("scene_path", "")).strip_edges()
		if bool(resolved.get("was_fallback", false)) and save_mgr != null and &"current_zone" in save_mgr:
			save_mgr.set(&"current_zone", target_zid)
		if not target_zid.is_empty() and target_zid != current_zone_id and not target_scene.is_empty():
			var spawn_id: String = str(resolved.get("default_spawn_id", "default"))
			var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
			if ztm != null and ztm.has_method(&"transition_to"):
				ztm.call(&"transition_to", target_scene, spawn_id, str(resolved.get("title", "")))
				return
			elif is_inside_tree() and ResourceLoader.exists(target_scene):
				get_tree().change_scene_to_file(target_scene)
				return
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.rebuild_from_save()
	_sync_lighting_and_clock(true)
	var load_dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if load_dcm != null and not _resolve_effective_zone_id().is_empty():
		var lday: int = maxi(1, int(load_dcm.get(&"current_day")))
		var ltod: String = str(load_dcm.call(&"get_time_of_day")) if load_dcm.has_method(&"get_time_of_day") else "MORNING"
		sync_schedule_clock(lday, ltod, false, false)
	refresh_office_visitors()
	_refresh_daily_pickups()
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	if hud != null and is_instance_valid(hud):
		if hud.has_method(&"_sync_initial_state"):
			hud.call(&"_sync_initial_state")
		if hud.has_method(&"_refresh_labels"):
			hud.call(&"_refresh_labels")
	_sync_mouse_mode()

func _on_mods_requested() -> void:
	if mod_manager != null and is_instance_valid(mod_manager):
		mod_manager.refresh_mod_list()
		mod_manager.visible = true
	if pause_menu != null:
		pause_menu.visible = false
	_sync_mouse_mode()

func _close_mod_manager() -> void:
	if mod_manager != null and is_instance_valid(mod_manager):
		mod_manager.visible = false
	if pause_menu != null and pause_menu.is_paused:
		pause_menu.visible = true
	_sync_mouse_mode()

func _on_mods_reloaded() -> void:
	refresh_office_visitors()
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.rebuild_from_save()
		if office_build_overlay != null and is_instance_valid(office_build_overlay) and bool(office_build_overlay.get(&"is_open")):
			office_build_overlay.call(&"refresh_palette", decoration_controller.selected_furniture_id, decoration_controller.get_office_comfort_score())
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _on_title_screen_requested() -> void:
	var save_mgr_node: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr_node != null and &"track_playtime" in save_mgr_node:
		save_mgr_node.set(&"track_playtime", false)
	if pause_menu != null and pause_menu.is_paused:
		pause_menu.toggle_pause()
	if is_inside_tree():
		get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var ztm := get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	if ztm != null and ztm.has_method(&"transition_to"):
		ztm.call(&"transition_to", TITLE_SCREEN_SCENE, "default")
	elif is_inside_tree() and ResourceLoader.exists(TITLE_SCREEN_SCENE):
		get_tree().change_scene_to_file(TITLE_SCREEN_SCENE)

func _should_hide_hud_prompt() -> bool:
	if _is_blocking_modal_open():
		return true
	if shittim_chest != null and shittim_chest.is_loaded and not shittim_chest.free_walk_mode:
		return true
	if decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active:
		return true
	return false

func _on_interactable_focused(prompt_text: String, _target: Object) -> void:
	if hud != null:
		if _should_hide_hud_prompt():
			hud.update_interaction_prompt("")
			return
		hud.update_interaction_prompt(prompt_text)

func _on_pause_toggled(_is_paused: bool) -> void:
	_sync_mouse_mode()

func _on_phone_toggled(_is_open: bool) -> void:
	_sync_mouse_mode()

func _on_disclaimer_accepted() -> void:
	_sync_mouse_mode()

func _on_cooking_state_changed(_active: bool) -> void:
	_sync_mouse_mode()

func _on_roster_state_changed() -> void:
	_sync_mouse_mode()

func _sync_mouse_mode() -> void:
	var overlay_open: bool = (interaction_overlay != null and is_instance_valid(interaction_overlay) and bool(interaction_overlay.get(&"is_open")))
	var overlay_farewell: bool = overlay_open and (&"current_state" in interaction_overlay and int(interaction_overlay.get(&"current_state")) == StudentInteractionOverlayScript.InteractionState.CLOSING_FAREWELL)
	var overlay_closeup: bool = overlay_open and not overlay_farewell and bool(interaction_overlay.get(&"is_closeup_active"))
	var clerk_open: bool = (clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay) and bool(clerk_interaction_overlay.get(&"is_open")))
	var clerk_farewell: bool = clerk_open and (&"is_closing_farewell" in clerk_interaction_overlay and bool(clerk_interaction_overlay.get(&"is_closing_farewell")))
	var roster_open: bool = (student_roster != null and is_instance_valid(student_roster) and (&"is_open" in student_roster and student_roster.get(&"is_open") == true))
	var shittim_locked: bool = (shittim_chest != null and shittim_chest.is_loaded and not shittim_chest.free_walk_mode)
	var hard_lock: bool = (
		(disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible)
		or (cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true))
		or (pause_menu != null and pause_menu.is_paused)
		or (phone_os != null and phone_os.is_open)
		or roster_open
		or (settings_menu != null and settings_menu.visible)
		or (save_load_overlay != null and is_instance_valid(save_load_overlay) and bool(save_load_overlay.get(&"is_open")))
		or (mod_manager != null and mod_manager.visible)
		or shittim_locked
		or (supply_shop_overlay != null and is_instance_valid(supply_shop_overlay) and bool(supply_shop_overlay.get(&"is_open")))
		or (ramen_shop_overlay != null and is_instance_valid(ramen_shop_overlay) and bool(ramen_shop_overlay.get(&"is_open")))
		or (furniture_crafting_overlay != null and is_instance_valid(furniture_crafting_overlay) and bool(furniture_crafting_overlay.get(&"is_open")))
		or (rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay) and bool(rest_sofa_overlay.get(&"is_open")))
		or (sensei_work_overlay != null and is_instance_valid(sensei_work_overlay) and bool(sensei_work_overlay.get(&"is_open")))
		or (decoration_controller != null and is_instance_valid(decoration_controller) and decoration_controller.is_build_mode_active)
		or overlay_closeup
	)
	var look_locked: bool = hard_lock or (overlay_open and not overlay_farewell) or (clerk_open and not clerk_farewell)
	if sensei != null and is_instance_valid(sensei):
		if &"interaction_locked" in sensei:
			sensei.set(&"interaction_locked", hard_lock)
		if &"camera_look_locked" in sensei:
			sensei.set(&"camera_look_locked", look_locked)
	if hud != null and is_instance_valid(hud):
		if _should_hide_hud_prompt():
			hud.update_interaction_prompt("")
		elif sensei != null and is_instance_valid(sensei) and &"_current_prompt" in sensei:
			hud.update_interaction_prompt(str(sensei.get(&"_current_prompt")))
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if look_locked else Input.MOUSE_MODE_CAPTURED

func _resolve_nodes() -> void:
	hud = _find_typed_node(hud_path, HUDManager) as HUDManager
	sensei = _find_typed_node(sensei_path, SenseiController) as SenseiController
	phone_os = _find_typed_node(phone_os_path, PhoneOSManager) as PhoneOSManager
	pause_menu = _find_typed_node(pause_menu_path, PauseMenuManager) as PauseMenuManager
	mod_manager = _find_typed_node(mod_manager_path, ModManagerUI) as ModManagerUI
	shittim_chest = _find_typed_node(shittim_chest_path, ShittimChestSpaceManager) as ShittimChestSpaceManager
	cooking_station = find_child("CookingStation", true, false)

	if not settings_menu_path.is_empty():
		settings_menu = get_node_or_null(settings_menu_path) as Control
	if settings_menu == null:
		settings_menu = find_child("SettingsMenu", true, false) as Control

func _find_typed_node(explicit_path: NodePath, target_type: Variant) -> Node:
	if not explicit_path.is_empty():
		var direct := get_node_or_null(explicit_path)
		if direct != null and is_instance_of(direct, target_type):
			return direct
	return _search_children_by_type(self, target_type)

func _search_children_by_type(parent: Node, target_type: Variant) -> Node:
	for child in parent.get_children():
		if is_instance_of(child, target_type):
			return child
		var found := _search_children_by_type(child, target_type)
		if found != null:
			return found
	return null

func _ensure_mission_terminal() -> void:
	var existing := _search_children_by_type(self, MissionTerminalScript) as InteractableBase
	if existing != null:
		mission_terminal = existing
		return
	var desk := find_child("SenseiDesk", true, false) as Node3D
	if desk == null:
		return
	var term := MissionTerminalScript.new()
	term.name = "MissionTerminal"
	term.position = Vector3(0.0, 0.65, 0.0)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 0.55, 0.45)
	col.shape = box
	term.add_child(col)

	var screen := MeshInstance3D.new()
	screen.name = "TerminalScreenMesh"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.60, 0.36, 0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.78, 0.98)
	mat.emission_enabled = true
	mat.emission = Color(0.16, 0.82, 1.0)
	mat.emission_energy_multiplier = 1.4
	mesh.material = mat
	screen.mesh = mesh
	screen.rotation.x = deg_to_rad(-18.0)
	term.add_child(screen)

	desk.add_child(term)
	mission_terminal = term

func _ensure_work_desk_station() -> void:
	if work_desk_station != null and is_instance_valid(work_desk_station):
		return
	var existing := find_child("WorkDeskStation", true, false) as InteractableBase
	if existing != null:
		work_desk_station = existing
		return
	var desk := find_child("SenseiDesk", true, false) as Node3D
	if desk == null:
		return
	var wd := HubStationInteractableScript.new()
	wd.name = "WorkDeskStation"
	wd.station_type = "SENSEI_WORK"
	wd.interaction_prompt = "[E] Hồ sơ Hành chính (Làm việc kiếm Credits)"
	wd.position = Vector3(-0.46, 0.54, 0.36)

	var col := CollisionShape3D.new()
	col.name = "WorkCollision"
	var box := BoxShape3D.new()
	box.size = Vector3(0.38, 0.28, 0.24)
	col.shape = box
	wd.add_child(col)

	var stack := MeshInstance3D.new()
	stack.name = "PaperworkStackMesh"
	var pmesh := BoxMesh.new()
	pmesh.size = Vector3(0.28, 0.055, 0.20)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.95, 0.97, 1.0)
	pmesh.material = pmat
	stack.mesh = pmesh
	stack.position = Vector3(0.0, -0.11, 0.0)
	wd.add_child(stack)

	var top_folder := MeshInstance3D.new()
	top_folder.name = "SchaleFolderMesh"
	var fmesh := BoxMesh.new()
	fmesh.size = Vector3(0.25, 0.018, 0.17)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.14, 0.65, 0.96)
	fmat.emission_enabled = true
	fmat.emission = Color(0.14, 0.65, 0.96)
	fmat.emission_energy_multiplier = 0.45
	fmesh.material = fmat
	top_folder.mesh = fmesh
	top_folder.position = Vector3(0.0, -0.072, 0.0)
	top_folder.rotation_degrees.y = 8.0
	wd.add_child(top_folder)

	desk.add_child(wd)
	work_desk_station = wd

func _on_mission_terminal_activated(_terminal: Node) -> void:
	if phone_os != null:
		phone_os.open_tab("MISSIONS")
		_sync_mouse_mode()

func _on_sortie_launch_requested(
	mission_id: String,
	striker_ids: Array[String],
	special_ids: Array[String],
	challenge_modifiers: Array[String]
) -> void:
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	var cur_scene: String = scene_file_path if not scene_file_path.is_empty() else "res://scenes/hub/zones/schale_building.tscn"
	var res: Dictionary = _sortie_service.validate_and_launch_sortie(
		mission_id,
		striker_ids,
		special_ids,
		challenge_modifiers,
		dcm,
		ztm,
		cur_scene,
		true
	)
	if not bool(res.get("ok", false)):
		if phone_os != null:
			phone_os.set_mission_status(str(res.get("error", "Không thể xuất kích!")), true)
	elif phone_os != null:
		phone_os.set_mission_status("Đang xuất kích...", false)
		phone_os.refresh_live_panels()

func _ensure_interaction_overlay() -> void:
	if interaction_overlay != null and is_instance_valid(interaction_overlay):
		return
	var existing := find_child("StudentInteractionOverlay", true, false) as Control
	if existing != null:
		interaction_overlay = existing
		return
	var overlay: Control = null
	if InteractionOverlayScene != null:
		overlay = InteractionOverlayScene.instantiate() as Control
	if overlay == null:
		overlay = StudentInteractionOverlayScript.new()
	if _overlay_layer == null or not is_instance_valid(_overlay_layer):
		_overlay_layer = CanvasLayer.new()
		_overlay_layer.name = "InteractionOverlayLayer"
		_overlay_layer.layer = 30
		add_child(_overlay_layer)
	_overlay_layer.add_child(overlay)
	interaction_overlay = overlay

func _ensure_disclaimer_overlay() -> void:
	if disclaimer_overlay == null or not is_instance_valid(disclaimer_overlay):
		var existing := find_child("DisclaimerOverlay", true, false) as Control
		if existing != null:
			disclaimer_overlay = existing
		elif DisclaimerOverlayScene != null:
			var inst := DisclaimerOverlayScene.instantiate() as Control
			if inst != null:
				if _disclaimer_layer == null or not is_instance_valid(_disclaimer_layer):
					_disclaimer_layer = CanvasLayer.new()
					_disclaimer_layer.name = "DisclaimerLayer"
					_disclaimer_layer.layer = 50
					add_child(_disclaimer_layer)
				_disclaimer_layer.add_child(inst)
				disclaimer_overlay = inst
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.has_method(&"show_overlay"):
		disclaimer_overlay.call(&"show_overlay", false)

func _ensure_save_load_overlay() -> void:
	if save_load_overlay != null and is_instance_valid(save_load_overlay):
		return
	var existing := find_child("SaveLoadOverlay", true, false) as Control
	if existing != null:
		save_load_overlay = existing
		return
	if SaveLoadOverlayScene == null:
		return
	var inst := SaveLoadOverlayScene.instantiate() as Control
	if inst == null:
		return
	if _save_load_layer == null or not is_instance_valid(_save_load_layer):
		_save_load_layer = CanvasLayer.new()
		_save_load_layer.name = "SaveLoadLayer"
		_save_load_layer.layer = 40
		add_child(_save_load_layer)
	_save_load_layer.add_child(inst)
	save_load_overlay = inst

func _ensure_student_roster() -> void:
	if student_roster != null and is_instance_valid(student_roster):
		return
	var existing := find_child("StudentRosterMenu", true, false) as Control
	if existing != null:
		student_roster = existing
		return
	if StudentRosterScene == null:
		return
	var inst := StudentRosterScene.instantiate() as Control
	if inst == null:
		return
	if _roster_layer == null or not is_instance_valid(_roster_layer):
		_roster_layer = CanvasLayer.new()
		_roster_layer.name = "StudentRosterLayer"
		_roster_layer.layer = 35
		add_child(_roster_layer)
	_roster_layer.add_child(inst)
	student_roster = inst

func _ensure_lighting_controller() -> void:
	if lighting_controller != null and is_instance_valid(lighting_controller):
		return
	lighting_controller = HubLightingControllerScript.new()
	lighting_controller.name = "HubLightingController"
	add_child(lighting_controller)
	lighting_controller.bind_scene(self)

func _ensure_decoration_controller() -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		return
	var is_office: bool = false
	if not _zone_def.is_empty():
		is_office = bool(_zone_def.get("is_office_zone", false))
	else:
		var has_floor2: bool = find_child("Floor2_OfficeFloor", true, false) != null
		var has_desk: bool = find_child("SenseiDesk", true, false) != null
		is_office = has_floor2 or has_desk
	if not is_office:
		return
	decoration_controller = OfficeDecorationControllerScript.new()
	decoration_controller.name = "OfficeDecorationController"
	decoration_controller.configure_for_scene(self)
	add_child(decoration_controller)

func _ensure_hub_stations() -> void:
	# 1. Angel 24 Store Clerk NPC (Sora) behind 1F CheckoutCounter (or fallback kiosk)
	if angel24_clerk == null or not is_instance_valid(angel24_clerk):
		var store_wing := find_child("Angel24StoreWing", true, false) as Node3D
		if store_wing != null:
			var existing_clerk := store_wing.find_child("Angel24ClerkSora", true, false) as InteractableBase
			if existing_clerk != null:
				angel24_clerk = existing_clerk
				shop_station = existing_clerk
			else:
				var clerk := Angel24ClerkNPCScript.new()
				clerk.name = "Angel24ClerkSora"
				clerk.position = Vector3(0.0, 0.0, -17.0)
				clerk.set_home_rotation(0.0)
				store_wing.add_child(clerk)
				angel24_clerk = clerk
				shop_station = clerk
		elif shop_station == null or not is_instance_valid(shop_station):
			var existing_shop := find_child("Angel24ShopStation", true, false) as InteractableBase
			if existing_shop != null:
				shop_station = existing_shop
			else:
				var desk := find_child("LobbyReceptionDesk", true, false) as Node3D
				if desk != null:
					var st := HubStationInteractableScript.new()
					st.name = "Angel24ShopStation"
					st.station_type = "ANGEL24_SHOP"
					st.interaction_prompt = "[E] Quầy Tiếp tế Angel 24 (Mua đồ)"
					st.position = Vector3(0.0, 0.45, 0.0)
					var col := CollisionShape3D.new()
					var box := BoxShape3D.new()
					box.size = Vector3(4.2, 1.4, 1.8)
					col.shape = box
					st.add_child(col)
					desk.add_child(st)
					shop_station = st

	# 2. Crafting Chamber Station at 1F CraftingMachine
	if crafting_station == null or not is_instance_valid(crafting_station):
		var existing_craft := find_child("CraftingChamberStation", true, false) as InteractableBase
		if existing_craft != null:
			crafting_station = existing_craft
		else:
			var machine := find_child("CraftingMachine", true, false) as Node3D
			if machine != null:
				var st := HubStationInteractableScript.new()
				st.name = "CraftingChamberStation"
				st.station_type = "CRAFTING_MACHINE"
				st.interaction_prompt = "[E] Máy Chế tạo Nội thất (Crafting Chamber)"
				var col := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 1.55
				cyl.height = 2.0
				col.shape = cyl
				st.add_child(col)
				var ring := MeshInstance3D.new()
				var tmesh := TorusMesh.new()
				tmesh.inner_radius = 1.08
				tmesh.outer_radius = 1.24
				var rmat := StandardMaterial3D.new()
				rmat.albedo_color = Color(0.18, 0.85, 1.0)
				rmat.emission_enabled = true
				rmat.emission = Color(0.18, 0.85, 1.0)
				rmat.emission_energy_multiplier = 1.2
				tmesh.material = rmat
				ring.mesh = tmesh
				ring.position = Vector3(0.0, 0.86, 0.0)
				st.add_child(ring)
				machine.add_child(st)
				crafting_station = st

	# 3. Rest Sofa Station in 2F Office (or SchaleOffice / Abydos)
	if rest_sofa_station == null or not is_instance_valid(rest_sofa_station):
		var ex_abydos_sofa := find_child("AbydosRestSofaStation", true, false) as InteractableBase
		if ex_abydos_sofa != null:
			rest_sofa_station = ex_abydos_sofa
		else:
			var existing_sofa := find_child("RestSofaStation", true, false) as InteractableBase
			if existing_sofa != null:
				rest_sofa_station = existing_sofa
			else:
				var floor2 := find_child("Floor2_SenseiOffice", true, false) as Node3D
				var has_desk: bool = find_child("SenseiDesk", true, false) != null
				if floor2 != null or has_desk:
					var st := HubStationInteractableScript.new()
					st.name = "RestSofaStation"
					st.station_type = "REST_SOFA"
					st.interaction_prompt = "[E] Ghế Sofa Nghỉ ngơi (Chợp mắt / Qua ngày)"
					st.position = Vector3(4.3, 4.5, -13.8) if floor2 != null else Vector3(4.5, 0.0, 2.5)
					st.rotation_degrees.y = -90.0
					var col := CollisionShape3D.new()
					var box := BoxShape3D.new()
					box.size = Vector3(2.2, 1.4, 1.4)
					col.shape = box
					col.position = Vector3(0.0, 0.65, 0.0)
					st.add_child(col)
					var sofa_mesh: Node3D = FurnitureMeshFactoryScript.build_furniture_node("lounge_sofa", Vector2i(2, 1), false, true)
					st.add_child(sofa_mesh)
					if floor2 != null:
						floor2.add_child(st)
					else:
						add_child(st)
					rest_sofa_station = st

	# 4. World Map Bus Stop Station (Abydos pre-placed OR Schale 1F lobby kiosk)
	if bus_stop_station == null or not is_instance_valid(bus_stop_station):
		var ex_abydos_bus := find_child("AbydosBusStopStation", true, false) as InteractableBase
		if ex_abydos_bus != null:
			bus_stop_station = ex_abydos_bus
		else:
			var ex_schale_bus := find_child("SchaleBusStopStation", true, false) as InteractableBase
			if ex_schale_bus != null:
				bus_stop_station = ex_schale_bus
			else:
				var lobby1 := find_child("Floor1_Lobby", true, false) as Node3D
				if lobby1 != null:
					var bst := HubStationInteractableScript.new()
					bst.name = "SchaleBusStopStation"
					bst.station_type = "BUS_STOP"
					bst.interaction_prompt = "[E] Trạm Xe buýt Schale (Bản đồ Thế giới Kivotos)"
					bst.position = Vector3(-5.8, 0.0, 7.2)
					var bcol := CollisionShape3D.new()
					var bbox := BoxShape3D.new()
					bbox.size = Vector3(2.2, 2.0, 1.8)
					bcol.shape = bbox
					bcol.position = Vector3(0.0, 1.0, 0.0)
					bst.add_child(bcol)
					var kpost := MeshInstance3D.new()
					kpost.name = "TransitPillarMesh"
					var kmesh := BoxMesh.new()
					kmesh.size = Vector3(0.55, 1.9, 0.40)
					var kmat := StandardMaterial3D.new()
					kmat.albedo_color = Color(0.14, 0.65, 0.94)
					kmat.emission_enabled = true
					kmat.emission = Color(0.14, 0.65, 0.94)
					kmat.emission_energy_multiplier = 0.65
					kmesh.material = kmat
					kpost.mesh = kmesh
					kpost.position = Vector3(0.0, 0.95, 0.0)
					bst.add_child(kpost)
					lobby1.add_child(bst)
					bus_stop_station = bst

	# 5. Abydos Taskboard & Master Shiba Ramen Clerk
	if abydos_taskboard_station == null or not is_instance_valid(abydos_taskboard_station):
		abydos_taskboard_station = find_child("AbydosTaskboardStation", true, false) as InteractableBase
	if shiba_clerk == null or not is_instance_valid(shiba_clerk):
		shiba_clerk = find_child("MasterShibaNPC", true, false) as InteractableBase

func _ensure_phase3c_overlays() -> void:
	if supply_shop_overlay == null or not is_instance_valid(supply_shop_overlay):
		var ex_shop := find_child("SupplyShopOverlay", true, false) as Control
		if ex_shop != null:
			supply_shop_overlay = ex_shop
		elif SupplyShopScene != null:
			var inst := SupplyShopScene.instantiate() as Control
			if inst != null:
				if _shop_layer == null or not is_instance_valid(_shop_layer):
					_shop_layer = CanvasLayer.new()
					_shop_layer.name = "SupplyShopLayer"
					_shop_layer.layer = 32
					add_child(_shop_layer)
				_shop_layer.add_child(inst)
				supply_shop_overlay = inst

	if furniture_crafting_overlay == null or not is_instance_valid(furniture_crafting_overlay):
		var ex_craft := find_child("FurnitureCraftingOverlay", true, false) as Control
		if ex_craft != null:
			furniture_crafting_overlay = ex_craft
		elif FurnitureCraftingScene != null:
			var inst := FurnitureCraftingScene.instantiate() as Control
			if inst != null:
				if _crafting_layer == null or not is_instance_valid(_crafting_layer):
					_crafting_layer = CanvasLayer.new()
					_crafting_layer.name = "FurnitureCraftingLayer"
					_crafting_layer.layer = 32
					add_child(_crafting_layer)
				_crafting_layer.add_child(inst)
				furniture_crafting_overlay = inst

	if office_build_overlay == null or not is_instance_valid(office_build_overlay):
		var ex_build := find_child("OfficeBuildOverlay", true, false) as Control
		if ex_build != null:
			office_build_overlay = ex_build
		elif OfficeBuildScene != null:
			var inst := OfficeBuildScene.instantiate() as Control
			if inst != null:
				if _build_layer == null or not is_instance_valid(_build_layer):
					_build_layer = CanvasLayer.new()
					_build_layer.name = "OfficeBuildLayer"
					_build_layer.layer = 28
					add_child(_build_layer)
				_build_layer.add_child(inst)
				office_build_overlay = inst

	if rest_sofa_overlay == null or not is_instance_valid(rest_sofa_overlay):
		var ex_rest := find_child("RestSofaOverlay", true, false) as Control
		if ex_rest != null:
			rest_sofa_overlay = ex_rest
		elif RestSofaScene != null:
			var inst := RestSofaScene.instantiate() as Control
			if inst != null:
				if _rest_layer == null or not is_instance_valid(_rest_layer):
					_rest_layer = CanvasLayer.new()
					_rest_layer.name = "RestSofaLayer"
					_rest_layer.layer = 32
					add_child(_rest_layer)
				_rest_layer.add_child(inst)
				rest_sofa_overlay = inst

	if ramen_shop_overlay == null or not is_instance_valid(ramen_shop_overlay):
		var ex_ramen := find_child("RamenShopOverlay", true, false) as Control
		if ex_ramen != null:
			ramen_shop_overlay = ex_ramen
		elif RamenShopScene != null:
			var inst := RamenShopScene.instantiate() as Control
			if inst != null:
				if _ramen_layer == null or not is_instance_valid(_ramen_layer):
					_ramen_layer = CanvasLayer.new()
					_ramen_layer.name = "RamenShopLayer"
					_ramen_layer.layer = 32
					add_child(_ramen_layer)
				_ramen_layer.add_child(inst)
				ramen_shop_overlay = inst

	if sensei_work_overlay == null or not is_instance_valid(sensei_work_overlay):
		var ex_work := find_child("SenseiWorkOverlay", true, false) as Control
		if ex_work != null:
			sensei_work_overlay = ex_work
		elif SenseiWorkScene != null:
			var inst := SenseiWorkScene.instantiate() as Control
			if inst != null:
				if _work_layer == null or not is_instance_valid(_work_layer):
					_work_layer = CanvasLayer.new()
					_work_layer.name = "SenseiWorkLayer"
					_work_layer.layer = 32
					add_child(_work_layer)
				_work_layer.add_child(inst)
				sensei_work_overlay = inst

	if clerk_interaction_overlay == null or not is_instance_valid(clerk_interaction_overlay):
		var ex_clerk := find_child("ClerkInteractionOverlay", true, false) as Control
		if ex_clerk != null:
			clerk_interaction_overlay = ex_clerk
		elif ClerkInteractionOverlayScene != null:
			var inst := ClerkInteractionOverlayScene.instantiate() as Control
			if inst != null:
				if _clerk_layer == null or not is_instance_valid(_clerk_layer):
					_clerk_layer = CanvasLayer.new()
					_clerk_layer.name = "ClerkInteractionLayer"
					_clerk_layer.layer = 31
					add_child(_clerk_layer)
				_clerk_layer.add_child(inst)
				clerk_interaction_overlay = inst

func _sync_lighting_and_clock(instant: bool = false) -> void:
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var tod: String = "MORNING"
	var hr: float = 7.0
	if dcm != null:
		if dcm.has_method(&"get_time_of_day"):
			tod = str(dcm.call(&"get_time_of_day"))
		if &"current_hour" in dcm:
			hr = float(dcm.get(&"current_hour"))
	if lighting_controller != null and is_instance_valid(lighting_controller):
		lighting_controller.apply_time_of_day(tod, instant)
	if hud != null and hud.has_method(&"update_clock"):
		hud.call(&"update_clock", hr, tod)

func _resolve_effective_zone_id(zone_def: Dictionary = {}) -> String:
	if not zone_def.is_empty():
		var zid: String = str(zone_def.get("zone_id", "")).strip_edges().to_lower()
		if not zid.is_empty():
			return zid
	if not current_zone_id.is_empty():
		return current_zone_id
	if find_child("AbydosSchoolBuilding", true, false) != null:
		return "abydos_academy"
	if find_child("Floor2_OfficeFloor", true, false) != null:
		return "schale_building"
	if find_child("SenseiDesk", true, false) != null:
		return "schale_office"
	return ""

func _is_office_zone_ctx(mod_loader_override: Node = null) -> bool:
	var zdef: Dictionary = _zone_def
	if zdef.is_empty() and not current_zone_id.is_empty():
		var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
		zdef = WorldMapCatalogScript.get_zone_def(current_zone_id, ml)
	if not zdef.is_empty():
		return bool(zdef.get("is_office_zone", false))
	return find_child("Floor2_OfficeFloor", true, false) != null or find_child("SenseiDesk", true, false) != null

func _is_dialogue_overlay_open() -> bool:
	var st_open: bool = interaction_overlay != null and typeof(interaction_overlay) == TYPE_OBJECT and is_instance_valid(interaction_overlay) and bool(interaction_overlay.get(&"is_open"))
	var cl_open: bool = clerk_interaction_overlay != null and typeof(clerk_interaction_overlay) == TYPE_OBJECT and is_instance_valid(clerk_interaction_overlay) and bool(clerk_interaction_overlay.get(&"is_open"))
	return st_open or cl_open

func _session_label_vn(tod: String) -> String:
	match StudentScheduleServiceScript.normalize_session(tod):
		"MORNING":
			return "Sáng"
		"AFTERNOON":
			return "Chiều"
		"EVENING":
			return "Tối"
		"NIGHT":
			return "Khuya"
	return "Sáng"

func resolve_zone_visitor_ids(
	zone_def: Dictionary,
	current_day: int,
	time_of_day: String,
	save_mgr: Node,
	mod_loader: Node
) -> Array[String]:
	var eff_zid: String = _resolve_effective_zone_id(zone_def)
	if eff_zid.is_empty():
		return []
	var ctx: Dictionary = {
		"save_manager": save_mgr,
		"mod_loader": mod_loader,
		"catalog": _catalog,
		"current_day": current_day,
	}
	var zres: Dictionary = _schedule_service.get_zone_students(eff_zid, current_day, time_of_day, ctx)
	var out: Array[String] = []
	var raw_var: Variant = zres.get("all_present", [])
	if raw_var is Array:
		for raw_s in (raw_var as Array):
			var sid: String = str(raw_s).strip_edges().to_lower()
			if not sid.is_empty() and not out.has(sid):
				out.append(sid)
	return out

func _resolve_zone_student_cap(zone_def: Dictionary, settings_mgr: Node) -> int:
	return WorldMapCatalogScript.get_effective_student_cap(zone_def, settings_mgr)

func refresh_office_visitors(
	day_override: int = -1,
	comfort_override: int = -1,
	settings_override: Node = null,
	save_override: Node = null,
	mod_loader_override: Node = null
) -> Dictionary:
	_clear_visitors()

	var settings_mgr: Node = settings_override if settings_override != null else (get_node_or_null("/root/SettingsManager") if is_inside_tree() else null)
	var save_mgr: Node = save_override if save_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var mod_loader: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)

	var zdef: Dictionary = _zone_def
	if (zdef.is_empty() or mod_loader_override != null) and not current_zone_id.is_empty():
		zdef = WorldMapCatalogScript.get_zone_def(current_zone_id, mod_loader)

	var has_floor2: bool = find_child("Floor2_OfficeFloor", true, false) != null
	var has_desk: bool = find_child("SenseiDesk", true, false) != null
	var is_abydos_legacy: bool = (find_child("AbydosSchoolBuilding", true, false) != null)
	var eff_zid: String = _resolve_effective_zone_id(zdef)
	if eff_zid.is_empty():
		last_visitor_result = {}
		return {}

	var current_day: int = day_override if day_override > 0 else (int(dcm.get(&"current_day")) if dcm != null and &"current_day" in dcm else 1)
	var time_of_day: String = str(dcm.call(&"get_time_of_day")) if (dcm != null and dcm.has_method(&"get_time_of_day")) else "MORNING"
	var sched_ctx: Dictionary = {
		"save_manager": save_mgr,
		"mod_loader": mod_loader,
		"catalog": _catalog,
		"current_day": current_day,
	}
	var zone_students: Dictionary = _schedule_service.get_zone_students(eff_zid, current_day, time_of_day, sched_ctx)

	var is_office: bool = bool(zdef.get("is_office_zone", false)) if not zdef.is_empty() else (has_floor2 or has_desk)
	var default_comfort: int = int(zdef.get("default_comfort_fallback", 500)) if not zdef.is_empty() else (900 if is_abydos_legacy else 500)
	var comfort: int = comfort_override if comfort_override >= 0 else (int(save_mgr.get(&"office_comfort_score")) if (is_office and save_mgr != null and &"office_comfort_score" in save_mgr) else default_comfort)

	var zone_cap: int = int(zdef.get("max_active_students_cap", 0)) if not zdef.is_empty() else 0
	visitor_spawner.sync_from_settings(settings_mgr, zone_cap)
	var vres: Dictionary = visitor_spawner.apply_schedule_cap(zone_students)
	last_visitor_result = vres

	if _visitors_container == null or not is_instance_valid(_visitors_container):
		_visitors_container = find_child("VisitingStudents", true, false) as Node3D
		if _visitors_container == null:
			_visitors_container = Node3D.new()
			_visitors_container.name = "VisitingStudents"
			add_child(_visitors_container)

	var spot_entries: Array[Dictionary] = []
	var spots_root := find_child("VisitorSpots", true, false) as Node3D
	if spots_root != null:
		for ch in spots_root.get_children():
			if ch is Marker3D:
				var m3 := ch as Marker3D
				var mpos: Vector3 = m3.global_position if m3.is_inside_tree() else m3.position
				var myaw: float = m3.global_rotation.y if m3.is_inside_tree() else m3.rotation.y
				var mright: Vector3 = m3.global_transform.basis.x if m3.is_inside_tree() else m3.transform.basis.x
				spot_entries.append({"pos": mpos, "yaw": myaw, "right": mright})

	if spot_entries.is_empty():
		var fallback_spots: Array[Vector3] = []
		if is_abydos_legacy:
			fallback_spots = [
				Vector3(-2.8, 0.0, -9.8),
				Vector3(2.8, 0.0, -9.8),
				Vector3(-3.4, 0.0, -14.0),
				Vector3(-3.6, 0.0, 3.2),
				Vector3(3.6, 0.0, 3.2),
			]
		elif has_floor2:
			fallback_spots = [
				Vector3(-3.6, 4.5, -11.6),
				Vector3(3.6, 4.5, -11.8),
				Vector3(3.8, 4.5, -16.4),
				Vector3(-4.0, 0.0, 2.2),
				Vector3(4.0, 0.0, 2.2),
				Vector3(-4.0, 0.0, -5.2),
				Vector3(3.6, 0.0, -5.2),
				Vector3(-3.2, 0.0, 5.0),
			]
		else:
			fallback_spots = [
				Vector3(-4.0, 0.0, -0.5),
				Vector3(4.0, 0.0, -0.5),
				Vector3(4.5, 0.0, -4.5),
				Vector3(-4.2, 0.0, 3.0),
				Vector3(4.2, 0.0, 3.0),
				Vector3(0.0, 0.0, 4.8),
			]
		for fpos in fallback_spots:
			var look_target_z: float = (-11.8 if fpos.z < -4.0 else 3.2) if is_abydos_legacy else (-14.0 if fpos.y >= 4.0 else 0.0)
			var fyaw: float = atan2(-fpos.x, look_target_z - fpos.z)
			spot_entries.append({"pos": fpos, "yaw": fyaw, "right": Vector3(cos(fyaw), 0.0, -sin(fyaw))})

	var active_spawns_var: Variant = vres.get("active_spawns", [])
	var active_spawns: Array = active_spawns_var if active_spawns_var is Array else []
	ModelAssetLoaderScript.prewarm_student_list(active_spawns, save_mgr)
	for i in range(active_spawns.size()):
		var sid: String = str(active_spawns[i])
		if sid.is_empty() or spot_entries.is_empty():
			continue
		var npc := HubStudentNPCScript.new()
		npc.name = "Visitor_%s" % sid
		var base_pos: Vector3
		var home_yaw: float
		if i < spot_entries.size():
			var se: Dictionary = spot_entries[i]
			base_pos = se["pos"] as Vector3
			home_yaw = float(se["yaw"])
		else:
			var last_se: Dictionary = spot_entries[spot_entries.size() - 1]
			var extra_idx: int = i - spot_entries.size() + 1
			var right_dir: Vector3 = (last_se["right"] as Vector3).normalized()
			if right_dir.length_squared() < 0.001:
				right_dir = Vector3.RIGHT
			base_pos = (last_se["pos"] as Vector3) + right_dir * (1.4 * float(extra_idx))
			home_yaw = float(last_se["yaw"])
		npc.position = base_pos
		npc.set_home_rotation(home_yaw)

		var bond_lvl: int = int(save_mgr.call(&"get_student_bond_level", sid)) if (save_mgr != null and save_mgr.has_method(&"get_student_bond_level")) else 1
		var skin_id: String = "default"
		if save_mgr != null and save_mgr.has_method(&"get_student_skin"):
			skin_id = str(save_mgr.call(&"get_student_skin", sid))
		elif phone_os != null and phone_os.has_method(&"get_student_skin"):
			skin_id = str(phone_os.call(&"get_student_skin", sid))
		npc.setup_student(sid, bond_lvl, skin_id, mod_loader)
		if not npc.student_interacted.is_connected(_on_student_npc_interacted):
			npc.student_interacted.connect(_on_student_npc_interacted)
		_visitors_container.add_child(npc)
		_spawned_visitors.append(npc)

	if is_office and save_mgr != null and typeof(save_mgr) == TYPE_OBJECT and is_instance_valid(save_mgr):
		if save_mgr.has_method(&"record_office_session_attended"):
			save_mgr.call(&"record_office_session_attended", current_day, time_of_day)
		var met_scheduled: Array[String] = []
		var sched_var: Variant = zone_students.get("scheduled", [])
		if sched_var is Array:
			for raw_s in (sched_var as Array):
				var s_sid: String = str(raw_s).strip_edges().to_lower()
				if not s_sid.is_empty() and active_spawns.has(s_sid) and not met_scheduled.has(s_sid):
					met_scheduled.append(s_sid)
		if save_mgr.has_method(&"record_office_met_students"):
			save_mgr.call(&"record_office_met_students", StudentScheduleServiceScript.get_week_index(current_day), met_scheduled)

	var office_all_present: Array[String] = []
	if is_office:
		var oap_var: Variant = zone_students.get("all_present", [])
		if oap_var is Array:
			for rs in (oap_var as Array):
				office_all_present.append(str(rs))
	else:
		var office_res: Dictionary = _schedule_service.get_zone_students(StudentScheduleServiceScript.OFFICE_LOCATION_ID, current_day, time_of_day, sched_ctx)
		var oap2_var: Variant = office_res.get("all_present", [])
		if oap2_var is Array:
			for rs2 in (oap2_var as Array):
				office_all_present.append(str(rs2))
	if phone_os != null and is_instance_valid(phone_os) and phone_os.has_method(&"set_active_office_students"):
		phone_os.call(&"set_active_office_students", office_all_present)
	var active_str_ids: Array[String] = _get_active_visitor_ids()
	if student_roster != null and is_instance_valid(student_roster) and bool(student_roster.get(&"is_open")) and student_roster.has_method(&"refresh_roster"):
		student_roster.call(&"refresh_roster", active_str_ids)

	if hud != null and hud.has_method(&"update_comfort"):
		hud.call(&"update_comfort", comfort)
	return vres

func sync_schedule_clock(
	cur_day: int,
	cur_tod: String,
	is_voluntary_sleep_or_curfew: bool = false,
	announce_shift: bool = true
) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	if save_mgr == null or typeof(save_mgr) != TYPE_OBJECT or not is_instance_valid(save_mgr):
		return
	var clean_day: int = maxi(1, cur_day)
	var clean_tod: String = StudentScheduleServiceScript.normalize_session(cur_tod)
	var cur_week: int = StudentScheduleServiceScript.get_week_index(clean_day)

	if save_mgr.has_method(&"rollover_met_week_if_needed"):
		save_mgr.call(&"rollover_met_week_if_needed", cur_week)
	if _economy_service != null:
		var dcm_eval: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
		var pen_res: Dictionary = _economy_service.evaluate_weekly_work_quota(clean_day, {
			"save_manager": save_mgr,
			"day_cycle": dcm_eval,
			"mod_loader": mod_loader,
		})
		if bool(pen_res.get("penalized", false)):
			_schedule_pending_weekly_penalty_notice()

	var prev_day: int = int(save_mgr.get(&"schedule_last_day")) if &"schedule_last_day" in save_mgr else clean_day
	var prev_tod: String = StudentScheduleServiceScript.normalize_session(str(save_mgr.get(&"schedule_last_tod"))) if &"schedule_last_tod" in save_mgr else clean_tod
	var session_changed: bool = (clean_day != prev_day or clean_tod != prev_tod)

	if session_changed:
		if not is_voluntary_sleep_or_curfew and StudentScheduleServiceScript.is_daytime_session(prev_tod):
			var attended_prev: bool = bool(save_mgr.call(&"was_office_session_attended", prev_day, prev_tod)) if save_mgr.has_method(&"was_office_session_attended") else false
			if not attended_prev and save_mgr.has_method(&"add_missed_shift_note"):
				var prev_ctx: Dictionary = {
					"save_manager": save_mgr,
					"mod_loader": mod_loader,
					"catalog": _catalog,
					"current_day": prev_day,
				}
				var prev_office: Dictionary = _schedule_service.get_zone_students(StudentScheduleServiceScript.OFFICE_LOCATION_ID, prev_day, prev_tod, prev_ctx)
				var prev_sched_var: Variant = prev_office.get("scheduled", [])
				if prev_sched_var is Array:
					for raw_msid in (prev_sched_var as Array):
						var msid: String = str(raw_msid).strip_edges().to_lower()
						if msid.is_empty():
							continue
						var note_msg: String = "Em đã ghé Văn phòng trực ca %s Ngày %d nhưng Sensei đang bận bên ngoài. Hẹn lần trực tới nhé!" % [_session_label_vn(prev_tod), prev_day]
						save_mgr.call(&"add_missed_shift_note", msid, prev_day, prev_tod, note_msg)

		if save_mgr.has_method(&"prune_expired_office_invites"):
			save_mgr.call(&"prune_expired_office_invites", clean_day, clean_tod)
		save_mgr.set(&"schedule_last_day", clean_day)
		save_mgr.set(&"schedule_last_tod", clean_tod)

		if announce_shift and not _resolve_effective_zone_id().is_empty():
			if _is_dialogue_overlay_open():
				_pending_shift_refresh = true
				_pending_shift_reason = "SHIFT"
			else:
				_execute_shift_refresh(clean_tod, true)

func _execute_shift_refresh(time_of_day: String, announce: bool = true) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	var is_office: bool = _is_office_zone_ctx(mod_loader)
	var eff_zid: String = _resolve_effective_zone_id()
	var old_ids: Array[String] = _get_active_visitor_ids()
	var old_names_map: Dictionary = {}
	for oid in old_ids:
		var prof: Dictionary = _catalog.get_student_profile(oid, mod_loader)
		old_names_map[oid] = str(prof.get("student_name", oid.capitalize()))

	refresh_office_visitors()
	var new_ids: Array[String] = _get_active_visitor_ids()

	var cur_day: int = maxi(1, int(dcm.get(&"current_day"))) if (dcm != null and &"current_day" in dcm) else 1
	var cur_ctx: Dictionary = {
		"save_manager": save_mgr,
		"mod_loader": mod_loader,
		"catalog": _catalog,
		"current_day": cur_day,
	}
	var cur_all_present: Array = []
	if not is_office and not eff_zid.is_empty() and save_mgr != null:
		cur_all_present = _schedule_service.get_zone_students(eff_zid, cur_day, time_of_day, cur_ctx).get("all_present", [])

	var departed_ids: Array[String] = []
	var departed_names: Array[String] = []
	for oid in old_ids:
		if not new_ids.has(oid):
			if not is_office and not cur_all_present.is_empty() and cur_all_present.has(oid):
				continue
			departed_ids.append(oid)
			departed_names.append(str(old_names_map.get(oid, oid.capitalize())))

	var arrived_names: Array[String] = []
	for nid in new_ids:
		if not old_ids.has(nid):
			var nprof: Dictionary = _catalog.get_student_profile(nid, mod_loader)
			arrived_names.append(str(nprof.get("student_name", nid.capitalize())))

	var vn_period: String = _session_label_vn(time_of_day)
	var msg: String = ""
	if is_office:
		if not departed_names.is_empty() and not arrived_names.is_empty():
			msg = "✦ Hết ca: %s đã ra về. Ca %s: %s." % [", ".join(departed_names), vn_period, ", ".join(arrived_names)]
		elif not departed_names.is_empty():
			msg = "✦ Hết ca: %s đã kết thúc ca trực và trở về trường." % ", ".join(departed_names)
		elif not arrived_names.is_empty() and not _pending_arrived_names.is_empty():
			msg = "✦ %s đã đến Văn phòng Schale!" % ", ".join(_pending_arrived_names)
		elif not arrived_names.is_empty():
			msg = "✦ Ca %s: %s đã tới trực Văn phòng." % [vn_period, ", ".join(arrived_names)]
	else:
		var any_en_route_departed: bool = false
		if not departed_ids.is_empty() and save_mgr != null:
			for did in departed_ids:
				if _schedule_service.get_student_location(did, cur_day, time_of_day, cur_ctx) == StudentScheduleServiceScript.EN_ROUTE_OFFICE_ID:
					any_en_route_departed = true
					break
		var is_shift_duty_departure: bool = StudentScheduleServiceScript.is_daytime_session(time_of_day) and not any_en_route_departed
		if not arrived_names.is_empty() and not departed_names.is_empty():
			if is_shift_duty_departure:
				msg = "✦ %s đã trở về trường; %s vừa rời trường lên Văn phòng Schale trực ca %s." % [", ".join(arrived_names), ", ".join(departed_names), vn_period]
			else:
				msg = "✦ %s đã trở về trường; %s vừa rời trường tới Văn phòng Schale." % [", ".join(arrived_names), ", ".join(departed_names)]
		elif not departed_names.is_empty():
			if is_shift_duty_departure:
				msg = "✦ %s vừa rời trường lên Văn phòng Schale trực ca %s." % [", ".join(departed_names), vn_period]
			else:
				msg = "✦ %s vừa rời trường tới Văn phòng Schale." % ", ".join(departed_names)
		elif not arrived_names.is_empty():
			msg = "✦ %s đã xong ca trực ở Schale và trở về trường." % ", ".join(arrived_names)

	_pending_arrived_names.clear()
	_pending_shift_refresh = false
	_pending_shift_reason = ""
	if not msg.is_empty():
		last_shift_notification = msg
		if announce and hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
			hud.call(&"show_notification", msg, 4.2)

	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _schedule_unread_missed_shift_notes() -> void:
	if not _is_office_zone_ctx():
		return
	var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	if (
		DisplayServer.get_name() != "headless"
		and ztm != null
		and typeof(ztm) == TYPE_OBJECT
		and is_instance_valid(ztm)
		and &"is_transitioning" in ztm
		and bool(ztm.get(&"is_transitioning"))
		and ztm.has_signal(&"transition_completed")
	):
		if not ztm.is_connected(&"transition_completed", _on_ztm_transition_completed_for_notes):
			ztm.connect(&"transition_completed", _on_ztm_transition_completed_for_notes, CONNECT_ONE_SHOT)
		return
	_show_unread_missed_shift_notes()

func _on_ztm_transition_completed_for_notes(_scene_path: String, _spawn_id: String) -> void:
	_show_unread_missed_shift_notes()
	_show_pending_weekly_penalty_notice()

func _schedule_pending_weekly_penalty_notice() -> void:
	var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	if (
		DisplayServer.get_name() != "headless"
		and ztm != null
		and typeof(ztm) == TYPE_OBJECT
		and is_instance_valid(ztm)
		and &"is_transitioning" in ztm
		and bool(ztm.get(&"is_transitioning"))
		and ztm.has_signal(&"transition_completed")
	):
		if not ztm.is_connected(&"transition_completed", _on_ztm_transition_completed_for_notes):
			ztm.connect(&"transition_completed", _on_ztm_transition_completed_for_notes, CONNECT_ONE_SHOT)
		return
	_show_pending_weekly_penalty_notice()

func _show_pending_weekly_penalty_notice() -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr == null or not save_mgr.has_method(&"consume_pending_weekly_penalty_notice"):
		return
	var raw_notice: Variant = save_mgr.call(&"consume_pending_weekly_penalty_notice")
	if not (raw_notice is Dictionary) or (raw_notice as Dictionary).is_empty():
		return
	var notice := raw_notice as Dictionary
	var enforcer_name: String = str(notice.get("enforcer_name", "Yuuka")).strip_edges()
	if enforcer_name.is_empty():
		enforcer_name = "Yuuka"
	var body_msg: String = str(notice.get("message", "")).strip_edges()
	var msg: String = "⚠ %s: %s" % [enforcer_name, body_msg] if not body_msg.is_empty() else "⚠ %s đã lập biên bản phạt chỉ tiêu tuần." % enforcer_name
	last_weekly_penalty_notification = msg
	if hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
		hud.call(&"show_notification", msg, 6.5)
	if hud != null and is_instance_valid(hud) and &"credits" in save_mgr:
		hud.update_credits(int(save_mgr.get(&"credits")))
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if hud != null and is_instance_valid(hud) and dcm != null and &"current_ap" in dcm and &"max_ap" in dcm and hud.has_method(&"update_ap"):
		hud.call(&"update_ap", int(dcm.get(&"current_ap")), int(dcm.get(&"max_ap")))

func _show_unread_missed_shift_notes() -> void:
	if not _is_office_zone_ctx():
		return
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	if save_mgr == null or not save_mgr.has_method(&"consume_unread_missed_shift_notes"):
		return
	var notes_var: Variant = save_mgr.call(&"consume_unread_missed_shift_notes")
	if not (notes_var is Array) or (notes_var as Array).is_empty():
		return
	var names: Array[String] = []
	for raw_n in (notes_var as Array):
		if raw_n is Dictionary:
			var n_sid: String = str((raw_n as Dictionary).get("student_id", ""))
			if not n_sid.is_empty():
				var sname: String = str(_catalog.get_student_profile(n_sid, mod_loader).get("student_name", n_sid.capitalize()))
				if not names.has(sname):
					names.append(sname)
	if not names.is_empty():
		var msg: String = "✉ Lời nhắn để lại bàn làm việc (%s): \"Em đã ghé trực ca nhưng Sensei đi vắng — hẹn dịp tới!\"" % ", ".join(names)
		last_missed_shift_notification = msg
		if hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
			hud.call(&"show_notification", msg, 6.0)

func step_invite_timers(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree() or get_tree().paused or _is_blocking_modal_open():
		return
	var save_mgr: Node = get_node_or_null("/root/SaveManager")
	var dcm: Node = get_node_or_null("/root/DayCycleManager")
	if save_mgr == null or dcm == null or not (&"pending_office_invites" in save_mgr):
		return
	var invites_var: Variant = save_mgr.get(&"pending_office_invites")
	if not (invites_var is Array) or (invites_var as Array).is_empty():
		return

	var cur_day: int = maxi(1, int(dcm.get(&"current_day")))
	var cur_tod: String = StudentScheduleServiceScript.normalize_session(str(dcm.call(&"get_time_of_day"))) if dcm.has_method(&"get_time_of_day") else "MORNING"
	var mod_loader: Node = get_node_or_null("/root/ModLoader")

	var any_en_route: bool = false
	var newly_arrived_names: Array[String] = []
	for raw_entry in (invites_var as Array):
		if not (raw_entry is Dictionary):
			continue
		var entry := raw_entry as Dictionary
		if int(entry.get("day", -1)) != cur_day or StudentScheduleServiceScript.normalize_session(str(entry.get("session", ""))) != cur_tod:
			continue
		if str(entry.get("status", "")).strip_edges().to_upper() != "EN_ROUTE":
			continue
		var rem: float = maxf(0.0, float(entry.get("remaining_seconds", 0.0)) - delta)
		entry["remaining_seconds"] = rem
		if rem <= 0.0:
			entry["status"] = "ARRIVED"
			var sid: String = str(entry.get("student_id", ""))
			var sname: String = str(_catalog.get_student_profile(sid, mod_loader).get("student_name", sid.capitalize()))
			newly_arrived_names.append(sname)
		else:
			any_en_route = true

	if not newly_arrived_names.is_empty():
		var audio_mgr: Node = get_node_or_null("/root/AudioManager")
		if _is_office_zone_ctx(mod_loader):
			if _is_dialogue_overlay_open():
				_pending_shift_refresh = true
				_pending_shift_reason = "INVITE"
				for nm in newly_arrived_names:
					if not _pending_arrived_names.has(nm):
						_pending_arrived_names.append(nm)
			else:
				refresh_office_visitors()
				var arrived_msg: String = "✦ %s đã đến Văn phòng Schale!" % ", ".join(newly_arrived_names)
				last_shift_notification = arrived_msg
				if hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
					hud.call(&"show_notification", arrived_msg, 3.8)
				if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
					audio_mgr.call(&"play_sfx", "momotalk")
		if phone_os != null and is_instance_valid(phone_os):
			phone_os.refresh_live_panels()
		_last_invite_ui_tick = 0.0
	elif any_en_route:
		_last_invite_ui_tick += delta
		if _last_invite_ui_tick >= 0.4:
			_last_invite_ui_tick = 0.0
			if phone_os != null and is_instance_valid(phone_os) and phone_os.is_open and phone_os.active_tab == "CONTACTS" and phone_os.has_method(&"refresh_invite_status_ui"):
				phone_os.call(&"refresh_invite_status_ui")

func get_spawned_visitors() -> Array[Node]:
	var alive: Array[Node] = []
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc):
			alive.append(npc)
	return alive

func _get_active_visitor_ids() -> Array[String]:
	var out: Array[String] = []
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc):
			var sid: String = str(npc.get(&"student_id"))
			if not sid.is_empty():
				out.append(sid)
	return out

func get_visitor_npc(student_id: String) -> Node:
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc) and str(npc.get(&"student_id")) == student_id:
			return npc
	if shittim_chest != null and shittim_chest.is_loaded and shittim_chest.has_method(&"get_mascot_npc"):
		var m_npc: Variant = shittim_chest.call(&"get_mascot_npc", student_id)
		if m_npc is Node and is_instance_valid(m_npc):
			return m_npc as Node
	return null

func open_student_interaction(student_id: String, npc: Node = null) -> bool:
	_ensure_interaction_overlay()
	if interaction_overlay == null or not interaction_overlay.has_method(&"open_for_student"):
		return false
	if &"is_office_zone_override" in interaction_overlay:
		interaction_overlay.set(&"is_office_zone_override", _is_office_zone_ctx())
	var target_npc: Node = npc if npc != null else get_visitor_npc(student_id)
	var ok: bool = bool(interaction_overlay.call(&"open_for_student", student_id, target_npc, sensei))
	if ok:
		_active_interact_npc = target_npc
		_enter_inworld_camera(target_npc, false)
	_sync_mouse_mode()
	return ok

func open_student_roster(student_id: String = "") -> bool:
	_ensure_student_roster()
	if student_roster == null or not student_roster.has_method(&"open_roster"):
		return false
	var ids := _get_active_visitor_ids()
	if shittim_chest != null and shittim_chest.is_loaded and shittim_chest.free_walk_mode:
		for mid in ["arona", "plana"]:
			if not ids.has(mid):
				ids.append(mid)
	student_roster.call(&"open_roster", student_id, ids)
	_sync_mouse_mode()
	return true

func _enter_inworld_camera(npc: Node, closeup: bool) -> void:
	if npc == null or not is_instance_valid(npc) or not (npc is Node3D):
		return
	var npc3 := npc as Node3D
	if _interaction_cam == null or not is_instance_valid(_interaction_cam):
		_interaction_cam = Camera3D.new()
		_interaction_cam.name = "InWorldInteractionCamera"
		_interaction_cam.near = 0.05
		_interaction_cam.far = 250.0
		_interaction_cam.fov = 56.0
		add_child(_interaction_cam)

	var npc_pos: Vector3 = npc3.global_position if npc3.is_inside_tree() else npc3.position
	var sensei_pos: Vector3 = npc_pos + Vector3(sin(npc3.rotation.y), 0.0, cos(npc3.rotation.y)) * 2.0
	if sensei != null and is_instance_valid(sensei):
		sensei_pos = sensei.global_position if sensei.is_inside_tree() else sensei.position

	var anchors: Dictionary = {}
	if npc3.has_method(&"get_world_anchor_positions"):
		var a_var: Variant = npc3.call(&"get_world_anchor_positions")
		if a_var is Dictionary:
			anchors = a_var
	var look_target: Vector3 = anchors.get("closeup_focus" if closeup else "talk_focus", npc_pos + Vector3(0.0, 0.72 if closeup else 0.70, 0.0))

	var to_sensei := Vector2(sensei_pos.x - npc_pos.x, sensei_pos.z - npc_pos.z)
	if to_sensei.length_squared() <= 0.0025:
		to_sensei = Vector2(sin(npc3.rotation.y), cos(npc3.rotation.y))
	else:
		to_sensei = to_sensei.normalized()

	var dir3 := Vector3(to_sensei.x, 0.0, to_sensei.y)
	var cam_dist: float = 1.05 if closeup else 1.85
	var cam_h: float = 0.14 if closeup else 0.32
	var cam_pos: Vector3 = look_target + dir3 * cam_dist + Vector3(0.0, cam_h, 0.0)

	if is_inside_tree() and get_world_3d() != null and get_world_3d().direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(look_target, cam_pos)
		if sensei != null and sensei is CollisionObject3D:
			q.exclude = [(sensei as CollisionObject3D).get_rid()]
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hit_pt: Vector3 = hit.get("position", cam_pos)
			cam_pos = look_target.lerp(hit_pt, 0.85)
			if cam_pos.distance_to(look_target) < 0.55 and (cam_pos - look_target).length_squared() > 0.0001:
				cam_pos = look_target + (cam_pos - look_target).normalized() * 0.55

	var view_vec: Vector3 = look_target - cam_pos
	var target_xf := Transform3D(Basis.looking_at(view_vec.normalized(), Vector3.UP) if view_vec.length_squared() > 0.0001 else Basis.IDENTITY, cam_pos)

	_is_exiting_inworld_cam = false
	_inworld_closeup_active = closeup
	_inworld_base_xf = target_xf
	_inworld_target_fov = 48.0 if closeup else 56.0
	if _active_interact_npc != null and is_instance_valid(_active_interact_npc) and _active_interact_npc != npc3 and _active_interact_npc.has_method(&"set_nameplate_visible"):
		_active_interact_npc.call(&"set_nameplate_visible", true)
	if npc3.has_method(&"set_nameplate_visible"):
		npc3.call(&"set_nameplate_visible", false)

	if not _interaction_cam.current:
		var src_cam: Camera3D = null
		if sensei != null and is_instance_valid(sensei) and sensei.has_method(&"get_active_camera"):
			src_cam = sensei.call(&"get_active_camera") as Camera3D
		if src_cam != null and src_cam.is_inside_tree() and _interaction_cam.is_inside_tree():
			_interaction_cam.global_transform = src_cam.global_transform
			_interaction_cam.fov = src_cam.fov
		else:
			_interaction_cam.fov = _inworld_target_fov
			if _interaction_cam.is_inside_tree():
				_interaction_cam.global_transform = target_xf
			else:
				_interaction_cam.transform = target_xf

	if sensei != null and is_instance_valid(sensei) and sensei.has_method(&"set_cameras_current"):
		sensei.call(&"set_cameras_current", false)
	_interaction_cam.current = true

	if _cam_tween != null and is_instance_valid(_cam_tween):
		_cam_tween.kill()
		_cam_tween = null

	if is_inside_tree() and DisplayServer.get_name() != "headless":
		var dur: float = 0.35 if closeup else 0.32
		_cam_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_cam_tween.tween_property(_interaction_cam, "global_transform", target_xf, dur)
		_cam_tween.tween_property(_interaction_cam, "fov", _inworld_target_fov, dur)
	else:
		_interaction_cam.fov = _inworld_target_fov
		if _interaction_cam.is_inside_tree():
			_interaction_cam.global_transform = target_xf
		else:
			_interaction_cam.transform = target_xf

	if npc3.has_method(&"face_world_position"):
		npc3.call(&"face_world_position", sensei_pos)

func _exit_inworld_camera(immediate: bool = false, duration: float = 0.34) -> void:
	if _active_interact_npc != null and is_instance_valid(_active_interact_npc):
		if _active_interact_npc.has_method(&"set_nameplate_visible"):
			_active_interact_npc.call(&"set_nameplate_visible", true)
		if _active_interact_npc.has_method(&"restore_home_facing"):
			_active_interact_npc.call(&"restore_home_facing")
	_active_interact_npc = null
	if _cam_tween != null and is_instance_valid(_cam_tween):
		_cam_tween.kill()
		_cam_tween = null
	if _is_exiting_inworld_cam and not immediate:
		return
	if immediate or DisplayServer.get_name() == "headless" or not is_inside_tree() or sensei == null or not is_instance_valid(sensei) or _interaction_cam == null or not is_instance_valid(_interaction_cam) or not _interaction_cam.current:
		_finish_inworld_camera_exit()
		return
	_cam_exit_start_xf = _interaction_cam.global_transform if _interaction_cam.is_inside_tree() else _interaction_cam.transform
	_cam_exit_start_fov = _interaction_cam.fov
	_cam_exit_elapsed = 0.0
	_cam_exit_duration = maxf(0.12, duration)
	_is_exiting_inworld_cam = true

func _step_inworld_camera_exit(delta: float) -> void:
	if _interaction_cam == null or not is_instance_valid(_interaction_cam) or sensei == null or not is_instance_valid(sensei):
		_finish_inworld_camera_exit()
		return
	_cam_exit_elapsed += delta
	var raw_t: float = clampf(_cam_exit_elapsed / maxf(0.01, _cam_exit_duration), 0.0, 1.0)
	var u: float = 1.0 - pow(1.0 - raw_t, 3.0)
	var src_cam: Camera3D = sensei.get_active_camera() if sensei.has_method(&"get_active_camera") else null
	if src_cam != null and is_instance_valid(src_cam):
		var target_cam_xf: Transform3D = src_cam.global_transform if src_cam.is_inside_tree() else src_cam.transform
		if _interaction_cam.is_inside_tree():
			_interaction_cam.global_transform = _cam_exit_start_xf.interpolate_with(target_cam_xf, u)
		else:
			_interaction_cam.transform = _cam_exit_start_xf.interpolate_with(target_cam_xf, u)
		_interaction_cam.fov = lerpf(_cam_exit_start_fov, src_cam.fov, u)
	if raw_t >= 1.0:
		_finish_inworld_camera_exit()

func _finish_inworld_camera_exit() -> void:
	_is_exiting_inworld_cam = false
	_inworld_closeup_active = false
	if _interaction_cam != null and is_instance_valid(_interaction_cam):
		_interaction_cam.current = false
	if sensei != null and is_instance_valid(sensei) and sensei.has_method(&"set_cameras_current"):
		sensei.call(&"set_cameras_current", true)

func _clear_visitors() -> void:
	_active_interact_npc = null
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc):
			if npc.has_signal(&"student_interacted") and npc.is_connected(&"student_interacted", _on_student_npc_interacted):
				npc.disconnect(&"student_interacted", _on_student_npc_interacted)
			if npc.get_parent() != null:
				npc.get_parent().remove_child(npc)
			npc.free()
	_spawned_visitors.clear()

func _on_student_npc_interacted(npc: Node) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	var sid: String = str(npc.get(&"student_id"))
	open_student_interaction(sid, npc)

func _on_overlay_state_changed(_student_id: String) -> void:
	if interaction_overlay == null or not bool(interaction_overlay.get(&"is_open")):
		_exit_inworld_camera(false)
		if _pending_shift_refresh and not _is_dialogue_overlay_open():
			var dcm_ov: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
			var tod_ov: String = str(dcm_ov.call(&"get_time_of_day")) if (dcm_ov != null and dcm_ov.has_method(&"get_time_of_day")) else "MORNING"
			_execute_shift_refresh(tod_ov, true)
	_sync_mouse_mode()
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _on_overlay_farewell_started(_student_id: String) -> void:
	_exit_inworld_camera(false, 0.42)
	_sync_mouse_mode()

func _on_overlay_closeup_mode_changed(active: bool) -> void:
	if interaction_overlay != null and is_instance_valid(interaction_overlay) and bool(interaction_overlay.get(&"is_open")):
		if _active_interact_npc != null and is_instance_valid(_active_interact_npc):
			_enter_inworld_camera(_active_interact_npc, active)
	_sync_mouse_mode()

func _on_overlay_student_info_requested(student_id: String) -> void:
	_exit_inworld_camera(true)
	open_student_roster(student_id)

func _on_overlay_skin_changed(student_id: String, skin_id: String) -> void:
	if phone_os != null and is_instance_valid(phone_os):
		if phone_os.get_student_skin(student_id) != skin_id:
			phone_os.set_student_skin(student_id, skin_id)
		else:
			phone_os.refresh_live_panels()

func _on_overlay_data_updated(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
	if _a is String and not str(_a).is_empty():
		var npc: Node = get_visitor_npc(str(_a))
		if npc != null and is_instance_valid(npc) and npc.has_method(&"play_reaction"):
			npc.call(&"play_reaction")
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _on_overlay_momotalk_requested(student_id: String) -> void:
	_exit_inworld_camera(true)
	if phone_os != null and is_instance_valid(phone_os):
		if phone_os.has_method(&"open_contacts_for_student"):
			phone_os.call(&"open_contacts_for_student", student_id)
		else:
			phone_os.open_tab("CONTACTS")
	_sync_mouse_mode()

func _on_roster_skin_changed(student_id: String, skin_id: String) -> void:
	_on_phone_skin_changed(student_id, skin_id)
	_on_overlay_skin_changed(student_id, skin_id)

func _on_roster_momotalk_requested(student_id: String) -> void:
	_on_overlay_momotalk_requested(student_id)

func _on_roster_terminal_return_requested() -> void:
	if phone_os != null and is_instance_valid(phone_os):
		var target_tab: String = _last_phone_tab_before_roster if not _last_phone_tab_before_roster.is_empty() else phone_os.active_tab
		phone_os.open_tab(target_tab)
	_sync_mouse_mode()

func _on_roster_bond_quest_unlocked(student_id: String, _gate_level: int) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var npc: Node = get_visitor_npc(student_id)
	if npc != null and is_instance_valid(npc) and save_mgr != null and save_mgr.has_method(&"get_student_bond_level") and npc.has_method(&"refresh_bond_display"):
		npc.call(&"refresh_bond_display", int(save_mgr.call(&"get_student_bond_level", student_id)))
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _on_phone_skin_changed(student_id: String, skin_id: String) -> void:
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	var npc: Node = get_visitor_npc(student_id)
	if npc != null and is_instance_valid(npc) and npc.has_method(&"apply_skin"):
		npc.call(&"apply_skin", skin_id, mod_loader)

func _on_phone_invite_office_requested(student_id: String) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null
	if save_mgr == null:
		return
	var cur_day: int = maxi(1, int(dcm.get(&"current_day"))) if (dcm != null and &"current_day" in dcm) else 1
	var cur_tod: String = str(dcm.call(&"get_time_of_day")) if (dcm != null and dcm.has_method(&"get_time_of_day")) else "MORNING"
	var sched_ctx: Dictionary = {
		"save_manager": save_mgr,
		"mod_loader": mod_loader,
		"catalog": _catalog,
		"current_day": cur_day,
	}
	var res: Dictionary = _schedule_service.submit_office_invite(student_id, cur_day, cur_tod, sched_ctx, invite_arrival_delay_override)
	if not bool(res.get("ok", false)):
		if str(res.get("reason", "")) == "DAILY_LIMIT_REACHED":
			show_portal_notice("⚠ Đã hết lượt mời MomoTalk hôm nay (tối đa 2/ngày).")
		if phone_os != null and is_instance_valid(phone_os):
			phone_os.refresh_live_panels()
		return

	var clean_sid: String = str(res.get("student_id", student_id))
	var sname: String = str(_catalog.get_student_profile(clean_sid, mod_loader).get("student_name", clean_sid.capitalize()))
	var inv_status: String = str(res.get("status", "EN_ROUTE"))
	if inv_status == "ARRIVED":
		if _is_office_zone_ctx(mod_loader) or _get_active_visitor_ids().has(clean_sid):
			refresh_office_visitors()
		var arrived_msg: String = "✦ %s đã đến Văn phòng Schale!" % sname
		last_shift_notification = arrived_msg
		if hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
			hud.call(&"show_notification", arrived_msg, 3.8)
	else:
		if not _is_office_zone_ctx(mod_loader):
			refresh_office_visitors()
			var depart_msg: String = "✉ %s vừa rời trường tới Văn phòng Schale (dự kiến ~10 giây)." % sname
			last_shift_notification = depart_msg
			if hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
				hud.call(&"show_notification", depart_msg, 3.6)
		elif hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
			hud.call(&"show_notification", "✉ Đã gửi lời mời tới %s — sẽ có mặt sau ~10 giây." % sname, 3.6)

	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _on_phone_student_info_requested(student_id: String) -> void:
	if phone_os != null and is_instance_valid(phone_os):
		_last_phone_tab_before_roster = phone_os.active_tab
	open_student_roster(student_id)

func _on_phone_momotalk_replied(student_id: String, _thread_id: String, _reply_id: String) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var npc: Node = get_visitor_npc(student_id)
	if npc != null and is_instance_valid(npc) and save_mgr != null and save_mgr.has_method(&"get_student_bond_level") and npc.has_method(&"refresh_bond_display"):
		npc.call(&"refresh_bond_display", int(save_mgr.call(&"get_student_bond_level", student_id)))
	var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", "momotalk")

func _find_hub_world_env(node: Node) -> WorldEnvironment:
	if node == null or not is_instance_valid(node):
		return null
	if shittim_chest != null and shittim_chest.loaded_space_instance != null and node == shittim_chest.loaded_space_instance:
		return null
	if node is WorldEnvironment:
		return node as WorldEnvironment
	for child in node.get_children():
		var found := _find_hub_world_env(child)
		if found != null:
			return found
	return null

func _find_hub_dir_light(node: Node) -> DirectionalLight3D:
	if node == null or not is_instance_valid(node):
		return null
	if shittim_chest != null and shittim_chest.loaded_space_instance != null and node == shittim_chest.loaded_space_instance:
		return null
	if node is DirectionalLight3D:
		return node as DirectionalLight3D
	for child in node.get_children():
		var found := _find_hub_dir_light(child)
		if found != null:
			return found
	return null

func _stash_hub_environment() -> void:
	if _stashed_hub_env:
		return
	var w_env := _find_hub_world_env(self)
	if w_env != null:
		_saved_hub_world_env = w_env.environment
		w_env.environment = null
	var d_light := _find_hub_dir_light(self)
	if d_light != null:
		d_light.visible = false
	_stashed_hub_env = true

func _restore_hub_environment() -> void:
	if not _stashed_hub_env:
		return
	var w_env := _find_hub_world_env(self)
	if w_env != null and _saved_hub_world_env != null:
		w_env.environment = _saved_hub_world_env
	_saved_hub_world_env = null
	var d_light := _find_hub_dir_light(self)
	if d_light != null:
		d_light.visible = true
	_stashed_hub_env = false

func _wire_walkable_shittim_actors() -> void:
	if shittim_chest == null or not is_instance_valid(shittim_chest):
		return
	for npc_var in [shittim_chest.arona_npc, shittim_chest.plana_npc]:
		if npc_var is Node and is_instance_valid(npc_var):
			var npc := npc_var as Node
			if npc.has_signal(&"student_interacted") and not npc.is_connected(&"student_interacted", _on_student_npc_interacted):
				npc.connect(&"student_interacted", _on_student_npc_interacted)
	for st_var in [shittim_chest.checkin_station, shittim_chest.exit_station]:
		if st_var is Node and is_instance_valid(st_var):
			var st := st_var as Node
			if st.has_signal(&"station_activated") and not st.is_connected(&"station_activated", _on_station_activated):
				st.connect(&"station_activated", _on_station_activated)
	_shittim_signals_connected = true

func _unwire_walkable_shittim_actors() -> void:
	if shittim_chest != null and is_instance_valid(shittim_chest):
		for npc_var in [shittim_chest.arona_npc, shittim_chest.plana_npc]:
			if npc_var is Node and is_instance_valid(npc_var):
				var npc := npc_var as Node
				if npc.has_signal(&"student_interacted") and npc.is_connected(&"student_interacted", _on_student_npc_interacted):
					npc.disconnect(&"student_interacted", _on_student_npc_interacted)
		for st_var in [shittim_chest.checkin_station, shittim_chest.exit_station]:
			if st_var is Node and is_instance_valid(st_var):
				var st := st_var as Node
				if st.has_signal(&"station_activated") and st.is_connected(&"station_activated", _on_station_activated):
					st.disconnect(&"station_activated", _on_station_activated)
	_shittim_signals_connected = false

func _on_phone_shittim_chest_requested() -> void:
	_handle_toggle_shittim_chest()

func _on_shittim_space_exited() -> void:
	_unwire_walkable_shittim_actors()
	if interaction_overlay != null and is_instance_valid(interaction_overlay) and bool(interaction_overlay.get(&"is_open")):
		interaction_overlay.call(&"close_overlay")
	_exit_inworld_camera(true)
	_restore_hub_environment()
	_sync_lighting_and_clock(true)
	if sensei != null and is_instance_valid(sensei):
		if _has_saved_hub_transform:
			if sensei.is_inside_tree():
				sensei.global_position = _saved_hub_pos
			else:
				sensei.position = _saved_hub_pos
			sensei.rotation.y = _saved_hub_rot_y
			_has_saved_hub_transform = false
		if sensei.has_method(&"set_cameras_current"):
			sensei.call(&"set_cameras_current", true)
		if sensei.has_method(&"_update_interactable_focus"):
			sensei.call(&"_update_interactable_focus")
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	_sync_mouse_mode()

func _detect_current_zone_id(mod_loader_override: Node = null) -> String:
	var clean_override: String = zone_id_override.strip_edges().to_lower()
	if not clean_override.is_empty():
		return clean_override
	var ml: Node = mod_loader_override if (mod_loader_override != null and typeof(mod_loader_override) == TYPE_OBJECT and is_instance_valid(mod_loader_override)) else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	if not scene_file_path.is_empty():
		var by_path: String = WorldMapCatalogScript.get_zone_id_for_scene(scene_file_path, ml)
		if not by_path.is_empty():
			return by_path
	if find_child("AbydosSchoolBuilding", true, false) != null:
		return "abydos_academy"
	if find_child("Floor2_OfficeFloor", true, false) != null:
		return "schale_building"
	if find_child("SenseiDesk", true, false) != null:
		return "schale_office"
	return ""

func _register_zone_spawn_points() -> void:
	var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	if ztm == null or not ztm.has_method(&"register_spawn_point"):
		return
	if ztm.has_method(&"clear_spawn_points"):
		ztm.call(&"clear_spawn_points")
	var sp_root := find_child("SpawnPoints", true, false) as Node3D
	var registered_any: bool = false
	if sp_root != null:
		for ch in sp_root.get_children():
			if ch is Marker3D:
				var sid: String = ch.name.to_lower()
				if sid.begins_with("spawn_"):
					sid = sid.substr(6)
				if not sid.is_empty():
					var m3 := ch as Marker3D
					var mpos: Vector3 = m3.global_position if m3.is_inside_tree() else m3.position
					var myaw: float = m3.global_rotation.y if m3.is_inside_tree() else m3.rotation.y
					if ztm.has_method(&"register_spawn_transform"):
						ztm.call(&"register_spawn_transform", sid, mpos, myaw)
					else:
						ztm.call(&"register_spawn_point", sid, mpos)
					registered_any = true
	if not registered_any:
		var defaults_map: Dictionary = {}
		match current_zone_id:
			"abydos_academy":
				defaults_map = {
					"default": Vector3(6.2, 0.1, 17.6),
					"bus_stop": Vector3(6.2, 0.1, 17.6),
					"ramen_stall": Vector3(-7.4, 0.1, 13.8),
					"abydos_courtyard": Vector3(0.0, 0.1, 4.5),
					"abydos_clubroom": Vector3(0.0, 0.1, -9.2),
				}
			"schale_office":
				defaults_map = {
					"default": Vector3(0.0, 0.1, 3.0),
					"office_desk": Vector3(0.0, 0.1, 2.0),
				}
			"schale_building":
				defaults_map = {
					"default": Vector3(0.0, 0.1, 5.0),
					"angel24": Vector3(0.0, 0.1, -12.0),
					"bus_stop": Vector3(-5.0, 0.1, 6.2),
					"office_2f": Vector3(0.0, 4.6, -12.0),
					"office_desk": Vector3(0.0, 4.6, -13.0),
				}
		for k in defaults_map.keys():
			ztm.call(&"register_spawn_point", k, defaults_map[k])

func _apply_spawn_transform(target_pos: Vector3, has_yaw: bool = false, target_yaw: float = 0.0) -> void:
	if sensei == null or not is_instance_valid(sensei):
		return
	if sensei.is_inside_tree():
		sensei.global_position = target_pos
	else:
		sensei.position = target_pos
	if has_yaw:
		sensei.rotation.y = target_yaw

func _apply_pending_spawn_point() -> void:
	if sensei == null or not is_instance_valid(sensei):
		return
	var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	if ztm == null:
		return
	var pending_id: String = ""
	if ztm.has_method(&"consume_pending_spawn_point_id"):
		pending_id = str(ztm.call(&"consume_pending_spawn_point_id")).strip_edges()
	elif &"pending_spawn_point_id" in ztm:
		pending_id = str(ztm.get(&"pending_spawn_point_id")).strip_edges()
		ztm.set(&"pending_spawn_point_id", "")
	if pending_id.is_empty():
		return
	if &"spawn_points" in ztm:
		var sp_dict_var: Variant = ztm.get(&"spawn_points")
		if sp_dict_var is Dictionary:
			var sp_dict := sp_dict_var as Dictionary
			var resolved_id: String = pending_id
			if not sp_dict.has(resolved_id):
				var def_sp: String = str(_zone_def.get("default_spawn_id", "default")).strip_edges()
				if not def_sp.is_empty() and sp_dict.has(def_sp):
					resolved_id = def_sp
				elif sp_dict.has("default"):
					resolved_id = "default"
				else:
					resolved_id = ""
			if not resolved_id.is_empty() and sp_dict.has(resolved_id):
				var target_pos: Vector3 = sp_dict[resolved_id] as Vector3
				var has_yaw: bool = ztm.has_method(&"has_spawn_yaw") and bool(ztm.call(&"has_spawn_yaw", resolved_id))
				var target_yaw: float = float(ztm.call(&"get_spawn_yaw", resolved_id)) if has_yaw else 0.0
				_apply_spawn_transform(target_pos, has_yaw, target_yaw)

func _refresh_daily_pickups(save_override: Node = null, dcm_override: Node = null) -> void:
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if is_instance_of(cur, DailyPickupItemScript) and cur.has_method(&"refresh_pickup_state"):
			cur.call(&"refresh_pickup_state", save_override, dcm_override)
		for ch in cur.get_children():
			stack.append(ch)

func show_portal_notice(message: String) -> void:
	if hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
		hud.call(&"show_notification", message, 3.2)

func perform_zone_portal_transition(
	target_zone_id: String,
	spawn_point_id: String = "",
	travel_hours_override: float = -1.0,
	mod_loader_override: Node = null
) -> bool:
	var ml: Node = mod_loader_override if (mod_loader_override != null and typeof(mod_loader_override) == TYPE_OBJECT and is_instance_valid(mod_loader_override)) else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var clean_zid: String = target_zone_id.strip_edges().to_lower()
	var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(clean_zid, ml)
	var target_scene: String = str(zdef.get("scene_path", "")).strip_edges()
	if zdef.is_empty() or not bool(zdef.get("unlocked", false)) or target_scene.is_empty() or not ResourceLoader.exists(target_scene):
		show_portal_notice("🔒 Khu vực này chưa mở khóa.")
		return false
	var resolved_spawn: String = spawn_point_id.strip_edges()
	if resolved_spawn.is_empty():
		resolved_spawn = WorldMapCatalogScript.get_default_spawn_for_zone(clean_zid, ml)
	var travel_hrs: float = travel_hours_override if travel_hours_override >= 0.0 else WorldMapCatalogScript.get_travel_hours(current_zone_id, clean_zid, ml)
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var cur_hour: float = float(dcm.get(&"current_hour")) if (dcm != null and &"current_hour" in dcm) else 7.0
	if travel_hrs > 0.0 and WorldMapCatalogScript.would_trigger_curfew(cur_hour, travel_hrs):
		var ckey: String = "%s:%s" % [clean_zid, resolved_spawn]
		if _pending_portal_curfew_key != ckey:
			_pending_portal_curfew_key = ckey
			show_portal_notice("⚠ Sắp tới 03:00 AM! Tương tác lại để xác nhận rời quận (+%.1fh, sẽ ép ngủ qua ngày)." % travel_hrs)
			return false
	_pending_portal_curfew_key = ""
	return perform_fast_travel(clean_zid, resolved_spawn, travel_hrs, ml)

func perform_fast_travel(
	zone_id: String,
	spawn_point_id: String = "",
	travel_hours_override: float = -1.0,
	mod_loader_override: Node = null
) -> bool:
	var ml: Node = mod_loader_override if (mod_loader_override != null and typeof(mod_loader_override) == TYPE_OBJECT and is_instance_valid(mod_loader_override)) else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var clean_zid: String = zone_id.strip_edges().to_lower()
	var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(clean_zid, ml)
	if zdef.is_empty() or not bool(zdef.get("unlocked", false)):
		return false
	var target_scene: String = str(zdef.get("scene_path", "")).strip_edges()
	if clean_zid != current_zone_id and (target_scene.is_empty() or not ResourceLoader.exists(target_scene)):
		return false
	if phone_os != null and is_instance_valid(phone_os) and phone_os.is_open:
		phone_os.toggle()
	var resolved_spawn: String = spawn_point_id.strip_edges()
	if resolved_spawn.is_empty():
		resolved_spawn = WorldMapCatalogScript.get_default_spawn_for_zone(clean_zid, ml)

	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var save_mgr := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var ztm := get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null

	var travel_hrs: float = travel_hours_override if travel_hours_override >= 0.0 else WorldMapCatalogScript.get_travel_hours(current_zone_id, clean_zid, ml)
	if travel_hrs > 0.0 and dcm != null and dcm.has_method(&"advance_time"):
		dcm.call(&"advance_time", travel_hrs)
	if save_mgr != null and &"current_zone" in save_mgr:
		save_mgr.set(&"current_zone", clean_zid)

	if clean_zid == current_zone_id:
		if ztm != null and &"spawn_points" in ztm and sensei != null and is_instance_valid(sensei):
			var sp_dict: Variant = ztm.get(&"spawn_points")
			if sp_dict is Dictionary and (sp_dict as Dictionary).has(resolved_spawn):
				var target_pos: Vector3 = (sp_dict as Dictionary)[resolved_spawn] as Vector3
				var has_yaw: bool = ztm.has_method(&"has_spawn_yaw") and bool(ztm.call(&"has_spawn_yaw", resolved_spawn))
				var target_yaw: float = float(ztm.call(&"get_spawn_yaw", resolved_spawn)) if has_yaw else 0.0
				_apply_spawn_transform(target_pos, has_yaw, target_yaw)
		_sync_mouse_mode()
		return true

	if ztm != null and ztm.has_method(&"transition_to"):
		var ok: bool = bool(ztm.call(&"transition_to", target_scene, resolved_spawn, str(zdef.get("title", ""))))
		_sync_mouse_mode()
		return ok
	if is_inside_tree() and ResourceLoader.exists(target_scene):
		get_tree().change_scene_to_file(target_scene)
		return true
	return false

func _on_phone_fast_travel_spawn_requested(zone_id: String, spawn_point_id: String) -> void:
	perform_fast_travel(zone_id, spawn_point_id)

func _on_station_activated(station_type: String, station: Node) -> void:
	if _is_blocking_modal_open():
		return
	_ensure_phase3c_overlays()
	var payload: String = str(station.get(&"payload_id")).strip_edges() if (station != null and typeof(station) == TYPE_OBJECT and is_instance_valid(station) and &"payload_id" in station) else ""
	match station_type:
		"BUS_STOP":
			if phone_os != null:
				phone_os.open_tab("MAP")
		"ABYDOS_TASKBOARD":
			if phone_os != null:
				if phone_os.has_method(&"select_mission"):
					phone_os.call(&"select_mission", "abydos_desert_defense")
				phone_os.open_tab("MISSIONS")
		"DISTRICT_TASKBOARD":
			if phone_os != null:
				if not payload.is_empty() and phone_os.has_method(&"select_mission"):
					phone_os.call(&"select_mission", payload)
				phone_os.open_tab("MISSIONS")
		"ANGEL24_SHOP":
			if supply_shop_overlay != null and supply_shop_overlay.has_method(&"open_shop"):
				supply_shop_overlay.call(&"open_shop", null, payload if not payload.is_empty() else "angel24")
		"DISTRICT_SHOP":
			if supply_shop_overlay != null and supply_shop_overlay.has_method(&"open_shop"):
				supply_shop_overlay.call(&"open_shop", null, payload if not payload.is_empty() else "angel24")
		"SHIBA_RAMEN_CLERK":
			if ramen_shop_overlay != null and ramen_shop_overlay.has_method(&"open_shop"):
				ramen_shop_overlay.call(&"open_shop")
		"DISTRICT_DINING":
			if ramen_shop_overlay != null:
				if ramen_shop_overlay.has_method(&"open_venue"):
					ramen_shop_overlay.call(&"open_venue", payload if not payload.is_empty() else "shiba_ramen")
				elif ramen_shop_overlay.has_method(&"open_shop"):
					ramen_shop_overlay.call(&"open_shop")
		"CRAFTING_MACHINE":
			if furniture_crafting_overlay != null and furniture_crafting_overlay.has_method(&"open_crafting"):
				furniture_crafting_overlay.call(&"open_crafting")
		"REST_SOFA":
			if rest_sofa_overlay != null and rest_sofa_overlay.has_method(&"open_rest_menu"):
				rest_sofa_overlay.call(&"open_rest_menu")
		"SENSEI_WORK":
			open_sensei_work_overlay()
		"SHITTIM_CHECKIN":
			if shittim_chest != null and is_instance_valid(shittim_chest) and shittim_chest.has_method(&"claim_daily_checkin"):
				var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
				var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
				var res: Dictionary = shittim_chest.call(&"claim_daily_checkin", save_mgr, dcm) as Dictionary
				if hud != null and save_mgr != null and &"credits" in save_mgr:
					hud.update_credits(int(save_mgr.get(&"credits")))
				if hud != null and hud.has_method(&"show_notification"):
					if bool(res.get("ok", false)):
						hud.call(&"show_notification", "★ Điểm danh Shittim Chest: +%d Credits, Linh kiện x2 & Bó hoa x1!" % int(res.get("credits", 600)), 3.5)
					else:
						hud.call(&"show_notification", "Arona: Sensei hôm nay đã điểm danh rồi đó~ Mai nhớ quay lại nhé!", 2.8)
				if phone_os != null and is_instance_valid(phone_os):
					phone_os.refresh_live_panels()
		"SHITTIM_EXIT":
			_unwire_walkable_shittim_actors()
			if shittim_chest != null and is_instance_valid(shittim_chest) and shittim_chest.has_method(&"exit_space"):
				shittim_chest.call(&"exit_space")
	_sync_mouse_mode()

func open_sensei_work_overlay() -> bool:
	if _is_blocking_modal_open():
		return false
	_ensure_phase3c_overlays()
	if sensei_work_overlay == null or not is_instance_valid(sensei_work_overlay) or not sensei_work_overlay.has_method(&"open_work_menu"):
		return false
	if sensei_work_overlay.has_signal(&"work_closed") and not sensei_work_overlay.is_connected(&"work_closed", _on_phase3c_overlay_closed):
		sensei_work_overlay.connect(&"work_closed", _on_phase3c_overlay_closed)
	if sensei_work_overlay.has_signal(&"shift_completed") and not sensei_work_overlay.is_connected(&"shift_completed", _on_work_shift_completed):
		sensei_work_overlay.connect(&"shift_completed", _on_work_shift_completed)
	sensei_work_overlay.call(&"open_work_menu")
	_sync_mouse_mode()
	return true

func _on_work_shift_completed(result: Dictionary) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if hud != null and is_instance_valid(hud) and save_mgr != null and &"credits" in save_mgr:
		hud.update_credits(int(save_mgr.get(&"credits")))
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if hud != null and is_instance_valid(hud) and dcm != null and &"current_ap" in dcm and &"max_ap" in dcm and hud.has_method(&"update_ap"):
		hud.call(&"update_ap", int(dcm.get(&"current_ap")), int(dcm.get(&"max_ap")))
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	if not bool(result.get("rolled_day", false)) and hud != null and is_instance_valid(hud) and hud.has_method(&"show_notification"):
		hud.call(&"show_notification", "📋 %s hoàn tất: +%d Credits (+%.1fh làm việc)." % [str(result.get("title", "Làm việc")), int(result.get("credits_earned", 0)), float(result.get("hours_worked", 0.0))], 3.5)

func _on_zone_quest_updated(_quest_id: String) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if hud != null and is_instance_valid(hud) and save_mgr != null and &"credits" in save_mgr:
		hud.update_credits(int(save_mgr.get(&"credits")))
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()

func _on_clerk_interacted(clerk: Node) -> void:
	if _is_blocking_modal_open():
		return
	_ensure_phase3c_overlays()
	if clerk_interaction_overlay == null or not is_instance_valid(clerk_interaction_overlay):
		if supply_shop_overlay != null and supply_shop_overlay.has_method(&"open_shop"):
			supply_shop_overlay.call(&"open_shop")
		_sync_mouse_mode()
		return
	if clerk_interaction_overlay.has_method(&"open_for_clerk"):
		var ok: bool = bool(clerk_interaction_overlay.call(&"open_for_clerk", clerk, sensei))
		if ok:
			_active_interact_npc = clerk
			_enter_inworld_camera(clerk, false)
	_sync_mouse_mode()

func _on_clerk_overlay_state_changed() -> void:
	if clerk_interaction_overlay == null or not is_instance_valid(clerk_interaction_overlay) or not bool(clerk_interaction_overlay.get(&"is_open")):
		_exit_inworld_camera(false)
		if _pending_shift_refresh and not _is_dialogue_overlay_open():
			var dcm_cl: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
			var tod_cl: String = str(dcm_cl.call(&"get_time_of_day")) if (dcm_cl != null and dcm_cl.has_method(&"get_time_of_day")) else "MORNING"
			_execute_shift_refresh(tod_cl, true)
	_sync_mouse_mode()

func _on_clerk_shop_requested() -> void:
	_exit_inworld_camera(true)
	_ensure_phase3c_overlays()
	var ctype: String = "ANGEL24_CLERK"
	var cmode: String = "SHOP"
	var sid_or_vid: String = ""
	if clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay):
		if &"last_clerk_type" in clerk_interaction_overlay:
			ctype = str(clerk_interaction_overlay.get(&"last_clerk_type"))
		if &"last_clerk_mode" in clerk_interaction_overlay:
			cmode = str(clerk_interaction_overlay.get(&"last_clerk_mode")).strip_edges().to_upper()
		if &"last_shop_or_venue_id" in clerk_interaction_overlay:
			sid_or_vid = str(clerk_interaction_overlay.get(&"last_shop_or_venue_id")).strip_edges().to_lower()
	if cmode == "DINING" or ctype == "SHIBA_RAMEN_CLERK":
		var target_venue: String = sid_or_vid if not sid_or_vid.is_empty() else "shiba_ramen"
		if ramen_shop_overlay != null:
			if ramen_shop_overlay.has_method(&"open_venue"):
				ramen_shop_overlay.call(&"open_venue", target_venue)
			elif ramen_shop_overlay.has_method(&"open_shop"):
				ramen_shop_overlay.call(&"open_shop")
	else:
		var target_shop: String = sid_or_vid if not sid_or_vid.is_empty() else "angel24"
		if supply_shop_overlay != null and supply_shop_overlay.has_method(&"open_shop"):
			supply_shop_overlay.call(&"open_shop", null, target_shop)
	_sync_mouse_mode()

func _on_ramen_meal_eaten(_companion_id: String, _ap_restored: int, _bond_exp_gained: int) -> void:
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if hud != null and save_mgr != null and &"credits" in save_mgr:
		hud.update_credits(int(save_mgr.get(&"credits")))
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if hud != null and dcm != null and &"current_ap" in dcm and &"max_ap" in dcm and hud.has_method(&"update_ap"):
		hud.call(&"update_ap", int(dcm.get(&"current_ap")), int(dcm.get(&"max_ap")))

func _on_clerk_farewell_started() -> void:
	_exit_inworld_camera(false, 0.42)
	_sync_mouse_mode()

func _on_phase3c_overlay_closed() -> void:
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	_sync_mouse_mode()

func _on_shop_item_purchased(_item_id: String, _price: int) -> void:
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if hud != null and save_mgr != null and &"credits" in save_mgr:
		hud.update_credits(int(save_mgr.get(&"credits")))

func _on_furniture_crafted(_furniture_id: String) -> void:
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	if office_build_overlay != null and is_instance_valid(office_build_overlay) and bool(office_build_overlay.get(&"is_open")) and decoration_controller != null:
		office_build_overlay.call(&"refresh_palette", decoration_controller.selected_furniture_id, decoration_controller.get_office_comfort_score())

func _on_rest_sleep_next_day_requested() -> void:
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay) and rest_sofa_overlay.has_method(&"close_rest_menu"):
		rest_sofa_overlay.call(&"close_rest_menu")
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	var pen_week_before: int = int(save_mgr.get(&"last_weekly_penalty_week")) if (save_mgr != null and &"last_weekly_penalty_week" in save_mgr) else -1
	if dcm != null and dcm.has_method(&"advance_day"):
		_suppress_missed_shift_once = true
		dcm.call(&"advance_day")
		_suppress_missed_shift_once = false
	var pen_week_after: int = int(save_mgr.get(&"last_weekly_penalty_week")) if (save_mgr != null and &"last_weekly_penalty_week" in save_mgr) else pen_week_before
	var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", "sleep_chime")
	if hud != null and hud.has_method(&"show_notification") and dcm != null and &"current_day" in dcm:
		var base_sleep_msg: String = "☀ Chào buổi sáng Ngày %d! Đã hồi đầy 100%% AP." % int(dcm.get(&"current_day"))
		if pen_week_after > pen_week_before and not last_weekly_penalty_notification.is_empty():
			hud.call(&"show_notification", "%s\n%s" % [base_sleep_msg, last_weekly_penalty_notification], 7.0)
		else:
			hud.call(&"show_notification", base_sleep_msg, 3.5)
	_sync_mouse_mode()

func _on_rest_nap_requested(hours: float) -> void:
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay) and rest_sofa_overlay.has_method(&"close_rest_menu"):
		rest_sofa_overlay.call(&"close_rest_menu")
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if dcm != null and dcm.has_method(&"advance_time"):
		_suppress_missed_shift_once = true
		dcm.call(&"advance_time", hours)
		_suppress_missed_shift_once = false
	var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", "sleep_chime")
	_sync_mouse_mode()

func _on_build_furniture_selected(furniture_id: String) -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.select_furniture(furniture_id)
		if office_build_overlay != null and office_build_overlay.has_method(&"set_active_tool"):
			office_build_overlay.call(&"set_active_tool", decoration_controller.active_tool)
		if office_build_overlay != null and office_build_overlay.has_method(&"refresh_palette"):
			office_build_overlay.call(&"refresh_palette", furniture_id, decoration_controller.get_office_comfort_score())

func _on_build_tool_selected(tool_mode: int) -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.set_build_tool(tool_mode)
		if office_build_overlay != null and is_instance_valid(office_build_overlay) and office_build_overlay.has_method(&"set_active_tool"):
			office_build_overlay.call(&"set_active_tool", decoration_controller.active_tool)

func _on_build_recall_all_requested() -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.remove_all_placed()

func _on_build_rotate_requested() -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.rotate_preview()

func _on_build_exit_requested() -> void:
	_exit_build_mode_and_ui()

func _on_decoration_tool_changed(tool_mode: int) -> void:
	if office_build_overlay != null and is_instance_valid(office_build_overlay) and office_build_overlay.has_method(&"set_active_tool"):
		office_build_overlay.call(&"set_active_tool", tool_mode)

func _on_decoration_carrying_changed(furniture_id: String) -> void:
	if office_build_overlay != null and is_instance_valid(office_build_overlay) and decoration_controller != null and office_build_overlay.has_method(&"refresh_palette"):
		var show_id: String = furniture_id if not furniture_id.is_empty() else decoration_controller.selected_furniture_id
		office_build_overlay.call(&"refresh_palette", show_id, decoration_controller.get_office_comfort_score())

func _on_decoration_layout_changed(comfort_score: int, _placed_count: int) -> void:
	if hud != null and hud.has_method(&"update_comfort"):
		hud.call(&"update_comfort", comfort_score)
	if office_build_overlay != null and is_instance_valid(office_build_overlay) and decoration_controller != null and office_build_overlay.has_method(&"refresh_palette"):
		var show_id: String = str(decoration_controller.get(&"_carrying_placed_id"))
		if show_id.is_empty():
			show_id = decoration_controller.selected_furniture_id
		office_build_overlay.call(&"refresh_palette", show_id, comfort_score)
	refresh_office_visitors()

func _on_decoration_status_message(text: String, is_error: bool) -> void:
	if office_build_overlay != null and is_instance_valid(office_build_overlay) and office_build_overlay.has_method(&"set_status"):
		office_build_overlay.call(&"set_status", text, is_error)

func _on_settings_changed() -> void:
	refresh_office_visitors()
	_apply_graphics_settings_to_hub()

func _apply_graphics_settings_to_hub(settings_override: Node = null) -> void:
	var sm: Node = settings_override if settings_override != null else (get_node_or_null("/root/SettingsManager") if is_inside_tree() else null)
	var world_env := find_child("WorldEnvironment", true, false) as WorldEnvironment
	var dir_light := find_child("DirectionalLight3D", true, false) as DirectionalLight3D
	var cel_on: bool = true
	var tier: String = "MEDIUM"
	if sm != null and is_instance_valid(sm):
		if &"cel_shading_enabled" in sm:
			cel_on = bool(sm.get(&"cel_shading_enabled"))
		if &"active_preset" in sm:
			tier = str(sm.get(&"active_preset"))
	CelShadingApplierScript.apply_environment_settings(world_env, dir_light, sm, false)
	CelShadingApplierScript.apply_to_environment_subtree(self, cel_on, tier)
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc) and npc.has_method(&"refresh_visual_settings"):
			npc.call(&"refresh_visual_settings", sm)
	if angel24_clerk != null and is_instance_valid(angel24_clerk) and angel24_clerk.has_method(&"refresh_visual_settings"):
		angel24_clerk.call(&"refresh_visual_settings", sm)
	if shiba_clerk != null and is_instance_valid(shiba_clerk) and shiba_clerk.has_method(&"refresh_visual_settings"):
		shiba_clerk.call(&"refresh_visual_settings", sm)
	for clerk in _connected_clerks:
		if clerk != null and is_instance_valid(clerk) and clerk.has_method(&"refresh_visual_settings"):
			clerk.call(&"refresh_visual_settings", sm)
	if shittim_chest != null and is_instance_valid(shittim_chest):
		for actor_key in [&"arona_npc", &"plana_npc"]:
			if actor_key in shittim_chest:
				var actor: Variant = shittim_chest.get(actor_key)
				if actor != null and is_instance_valid(actor) and (actor as Object).has_method(&"refresh_visual_settings"):
					(actor as Object).call(&"refresh_visual_settings", sm)

func _on_day_advanced(new_day: int, fatigue_penalty: bool) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and &"is_deserializing" in save_mgr and bool(save_mgr.get(&"is_deserializing")):
		return
	if save_mgr != null and save_mgr.has_method(&"clear_invited_office_students"):
		save_mgr.call(&"clear_invited_office_students")
	var pen_week_before: int = int(save_mgr.get(&"last_weekly_penalty_week")) if (save_mgr != null and &"last_weekly_penalty_week" in save_mgr) else -1
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var cur_tod: String = str(dcm.call(&"get_time_of_day")) if (dcm != null and dcm.has_method(&"get_time_of_day")) else "MORNING"
	var suppress_missed: bool = fatigue_penalty or _suppress_missed_shift_once
	sync_schedule_clock(new_day, cur_tod, suppress_missed, true)
	var pen_week_after: int = int(save_mgr.get(&"last_weekly_penalty_week")) if (save_mgr != null and &"last_weekly_penalty_week" in save_mgr) else pen_week_before
	_refresh_daily_pickups()
	_sync_lighting_and_clock(false)
	if phone_os != null and is_instance_valid(phone_os):
		phone_os.refresh_live_panels()
	if fatigue_penalty:
		if hud != null and hud.has_method(&"show_notification"):
			var curfew_msg: String = "⚠ Giới nghiêm 03:00 AM! Arona đã ép Sensei đi ngủ — dậy lúc 10:30 AM (70%% AP)"
			if pen_week_after > pen_week_before and not last_weekly_penalty_notification.is_empty():
				hud.call(&"show_notification", "%s\n%s" % [curfew_msg, last_weekly_penalty_notification], 7.5)
			else:
				hud.call(&"show_notification", curfew_msg, 5.0)
		var audio_mgr := get_node_or_null("/root/AudioManager") if is_inside_tree() else null
		if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
			audio_mgr.call(&"play_sfx", "curfew_alert")

func _on_time_changed(current_hour: float, time_of_day: String) -> void:
	if lighting_controller != null and is_instance_valid(lighting_controller):
		lighting_controller.apply_time_of_day(time_of_day, false)
	if hud != null and hud.has_method(&"update_clock"):
		hud.call(&"update_clock", current_hour, time_of_day)
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and &"is_deserializing" in save_mgr and bool(save_mgr.get(&"is_deserializing")):
		return
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var cur_day: int = maxi(1, int(dcm.get(&"current_day"))) if (dcm != null and &"current_day" in dcm) else 1
	sync_schedule_clock(cur_day, time_of_day, _suppress_missed_shift_once, true)

func _on_save_game_loaded(_slot: int) -> void:
	if decoration_controller != null and is_instance_valid(decoration_controller):
		decoration_controller.rebuild_from_save()
	_sync_lighting_and_clock(true)
	var load_dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if load_dcm != null and not _resolve_effective_zone_id().is_empty():
		var lday: int = maxi(1, int(load_dcm.get(&"current_day")))
		var ltod: String = str(load_dcm.call(&"get_time_of_day")) if load_dcm.has_method(&"get_time_of_day") else "MORNING"
		sync_schedule_clock(lday, ltod, false, false)
	refresh_office_visitors()
	_schedule_pending_weekly_penalty_notice()
	_refresh_daily_pickups()

func _connect_signals() -> void:
	if pause_menu != null:
		if not pause_menu.settings_requested.is_connected(_on_settings_requested):
			pause_menu.settings_requested.connect(_on_settings_requested)
		if not pause_menu.pause_toggled.is_connected(_on_pause_toggled):
			pause_menu.pause_toggled.connect(_on_pause_toggled)
		if pause_menu.has_signal(&"save_menu_requested") and not pause_menu.is_connected(&"save_menu_requested", _on_save_menu_requested):
			pause_menu.connect(&"save_menu_requested", _on_save_menu_requested)
		if pause_menu.has_signal(&"load_menu_requested") and not pause_menu.is_connected(&"load_menu_requested", _on_load_menu_requested):
			pause_menu.connect(&"load_menu_requested", _on_load_menu_requested)
		if pause_menu.has_signal(&"mods_requested") and not pause_menu.is_connected(&"mods_requested", _on_mods_requested):
			pause_menu.connect(&"mods_requested", _on_mods_requested)
		if pause_menu.has_signal(&"title_screen_requested") and not pause_menu.is_connected(&"title_screen_requested", _on_title_screen_requested):
			pause_menu.connect(&"title_screen_requested", _on_title_screen_requested)
	if save_load_overlay != null and is_instance_valid(save_load_overlay):
		if save_load_overlay.has_signal(&"closed") and not save_load_overlay.is_connected(&"closed", _close_save_load_overlay):
			save_load_overlay.connect(&"closed", _close_save_load_overlay)
		if save_load_overlay.has_signal(&"slot_loaded") and not save_load_overlay.is_connected(&"slot_loaded", _on_hub_save_slot_loaded):
			save_load_overlay.connect(&"slot_loaded", _on_hub_save_slot_loaded)
	if mod_manager != null and is_instance_valid(mod_manager):
		if mod_manager.has_signal(&"back_requested") and not mod_manager.is_connected(&"back_requested", _close_mod_manager):
			mod_manager.connect(&"back_requested", _close_mod_manager)
		if mod_manager.has_signal(&"mods_reloaded") and not mod_manager.is_connected(&"mods_reloaded", _on_mods_reloaded):
			mod_manager.connect(&"mods_reloaded", _on_mods_reloaded)
	if phone_os != null:
		if not phone_os.phone_toggled.is_connected(_on_phone_toggled):
			phone_os.phone_toggled.connect(_on_phone_toggled)
		if phone_os.has_signal(&"sortie_launch_requested") and not phone_os.sortie_launch_requested.is_connected(_on_sortie_launch_requested):
			phone_os.sortie_launch_requested.connect(_on_sortie_launch_requested)
		if phone_os.has_signal(&"skin_changed") and not phone_os.skin_changed.is_connected(_on_phone_skin_changed):
			phone_os.skin_changed.connect(_on_phone_skin_changed)
		if phone_os.has_signal(&"invite_office_requested") and not phone_os.is_connected(&"invite_office_requested", _on_phone_invite_office_requested):
			phone_os.connect(&"invite_office_requested", _on_phone_invite_office_requested)
		if phone_os.has_signal(&"student_info_requested") and not phone_os.is_connected(&"student_info_requested", _on_phone_student_info_requested):
			phone_os.connect(&"student_info_requested", _on_phone_student_info_requested)
		if phone_os.has_signal(&"momotalk_replied") and not phone_os.is_connected(&"momotalk_replied", _on_phone_momotalk_replied):
			phone_os.connect(&"momotalk_replied", _on_phone_momotalk_replied)
		if phone_os.has_signal(&"shittim_chest_requested") and not phone_os.is_connected(&"shittim_chest_requested", _on_phone_shittim_chest_requested):
			phone_os.connect(&"shittim_chest_requested", _on_phone_shittim_chest_requested)
		if phone_os.has_signal(&"fast_travel_spawn_requested") and not phone_os.is_connected(&"fast_travel_spawn_requested", _on_phone_fast_travel_spawn_requested):
			phone_os.connect(&"fast_travel_spawn_requested", _on_phone_fast_travel_spawn_requested)
	if mission_terminal != null and mission_terminal.has_signal(&"terminal_activated"):
		if not mission_terminal.is_connected(&"terminal_activated", _on_mission_terminal_activated):
			mission_terminal.connect(&"terminal_activated", _on_mission_terminal_activated)
	_connected_stations.clear()
	_connected_clerks.clear()
	_connected_portals.clear()
	var shittim_root: Node = shittim_chest.loaded_space_instance if (shittim_chest != null and is_instance_valid(shittim_chest)) else null
	var disc_stack: Array[Node] = [self]
	while not disc_stack.is_empty():
		var cur: Node = disc_stack.pop_back()
		if shittim_root != null and cur == shittim_root:
			continue
		if cur.has_signal(&"clerk_interacted") and cur != angel24_clerk and cur != shiba_clerk:
			if not cur.is_connected(&"clerk_interacted", _on_clerk_interacted):
				cur.connect(&"clerk_interacted", _on_clerk_interacted)
			if not _connected_clerks.has(cur):
				_connected_clerks.append(cur)
		elif is_instance_of(cur, HubStationInteractableScript) and cur != angel24_clerk and cur != shiba_clerk:
			if cur.has_signal(&"station_activated") and not cur.is_connected(&"station_activated", _on_station_activated):
				cur.connect(&"station_activated", _on_station_activated)
			_connected_stations.append(cur)
		elif cur is DoorPortal:
			var dp := cur as DoorPortal
			dp.hub_controller = self
			_connected_portals.append(dp)
		for ch in cur.get_children():
			disc_stack.append(ch)
	for st in [shop_station, crafting_station, rest_sofa_station, work_desk_station, bus_stop_station, abydos_taskboard_station]:
		if st != null and is_instance_valid(st) and st != angel24_clerk and st != shiba_clerk and st.has_signal(&"station_activated"):
			if not st.is_connected(&"station_activated", _on_station_activated):
				st.connect(&"station_activated", _on_station_activated)
			if not _connected_stations.has(st):
				_connected_stations.append(st)
	if angel24_clerk != null and is_instance_valid(angel24_clerk) and angel24_clerk.has_signal(&"clerk_interacted"):
		if not angel24_clerk.is_connected(&"clerk_interacted", _on_clerk_interacted):
			angel24_clerk.connect(&"clerk_interacted", _on_clerk_interacted)
	if shiba_clerk != null and is_instance_valid(shiba_clerk) and shiba_clerk.has_signal(&"clerk_interacted"):
		if not shiba_clerk.is_connected(&"clerk_interacted", _on_clerk_interacted):
			shiba_clerk.connect(&"clerk_interacted", _on_clerk_interacted)
	if shittim_chest != null and is_instance_valid(shittim_chest) and shittim_chest.has_signal(&"space_exited"):
		if not shittim_chest.is_connected(&"space_exited", _on_shittim_space_exited):
			shittim_chest.connect(&"space_exited", _on_shittim_space_exited)
	if clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay):
		if clerk_interaction_overlay.has_signal(&"overlay_opened") and not clerk_interaction_overlay.is_connected(&"overlay_opened", _on_clerk_overlay_state_changed):
			clerk_interaction_overlay.connect(&"overlay_opened", _on_clerk_overlay_state_changed)
		if clerk_interaction_overlay.has_signal(&"overlay_closed") and not clerk_interaction_overlay.is_connected(&"overlay_closed", _on_clerk_overlay_state_changed):
			clerk_interaction_overlay.connect(&"overlay_closed", _on_clerk_overlay_state_changed)
		if clerk_interaction_overlay.has_signal(&"shop_requested") and not clerk_interaction_overlay.is_connected(&"shop_requested", _on_clerk_shop_requested):
			clerk_interaction_overlay.connect(&"shop_requested", _on_clerk_shop_requested)
		if clerk_interaction_overlay.has_signal(&"farewell_started") and not clerk_interaction_overlay.is_connected(&"farewell_started", _on_clerk_farewell_started):
			clerk_interaction_overlay.connect(&"farewell_started", _on_clerk_farewell_started)
		if clerk_interaction_overlay.has_signal(&"zone_quest_updated") and not clerk_interaction_overlay.is_connected(&"zone_quest_updated", _on_zone_quest_updated):
			clerk_interaction_overlay.connect(&"zone_quest_updated", _on_zone_quest_updated)
	if supply_shop_overlay != null and is_instance_valid(supply_shop_overlay):
		if supply_shop_overlay.has_signal(&"shop_closed") and not supply_shop_overlay.is_connected(&"shop_closed", _on_phase3c_overlay_closed):
			supply_shop_overlay.connect(&"shop_closed", _on_phase3c_overlay_closed)
		if supply_shop_overlay.has_signal(&"item_purchased") and not supply_shop_overlay.is_connected(&"item_purchased", _on_shop_item_purchased):
			supply_shop_overlay.connect(&"item_purchased", _on_shop_item_purchased)
	if ramen_shop_overlay != null and is_instance_valid(ramen_shop_overlay):
		if ramen_shop_overlay.has_signal(&"shop_closed") and not ramen_shop_overlay.is_connected(&"shop_closed", _on_phase3c_overlay_closed):
			ramen_shop_overlay.connect(&"shop_closed", _on_phase3c_overlay_closed)
		if ramen_shop_overlay.has_signal(&"meal_eaten") and not ramen_shop_overlay.is_connected(&"meal_eaten", _on_ramen_meal_eaten):
			ramen_shop_overlay.connect(&"meal_eaten", _on_ramen_meal_eaten)
		if ramen_shop_overlay.has_signal(&"item_purchased") and not ramen_shop_overlay.is_connected(&"item_purchased", _on_shop_item_purchased):
			ramen_shop_overlay.connect(&"item_purchased", _on_shop_item_purchased)
	if furniture_crafting_overlay != null and is_instance_valid(furniture_crafting_overlay):
		if furniture_crafting_overlay.has_signal(&"crafting_closed") and not furniture_crafting_overlay.is_connected(&"crafting_closed", _on_phase3c_overlay_closed):
			furniture_crafting_overlay.connect(&"crafting_closed", _on_phase3c_overlay_closed)
		if furniture_crafting_overlay.has_signal(&"furniture_crafted") and not furniture_crafting_overlay.is_connected(&"furniture_crafted", _on_furniture_crafted):
			furniture_crafting_overlay.connect(&"furniture_crafted", _on_furniture_crafted)
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay):
		if rest_sofa_overlay.has_signal(&"rest_closed") and not rest_sofa_overlay.is_connected(&"rest_closed", _on_phase3c_overlay_closed):
			rest_sofa_overlay.connect(&"rest_closed", _on_phase3c_overlay_closed)
		if rest_sofa_overlay.has_signal(&"sleep_next_day_requested") and not rest_sofa_overlay.is_connected(&"sleep_next_day_requested", _on_rest_sleep_next_day_requested):
			rest_sofa_overlay.connect(&"sleep_next_day_requested", _on_rest_sleep_next_day_requested)
		if rest_sofa_overlay.has_signal(&"nap_requested") and not rest_sofa_overlay.is_connected(&"nap_requested", _on_rest_nap_requested):
			rest_sofa_overlay.connect(&"nap_requested", _on_rest_nap_requested)
	if sensei_work_overlay != null and is_instance_valid(sensei_work_overlay):
		if sensei_work_overlay.has_signal(&"work_closed") and not sensei_work_overlay.is_connected(&"work_closed", _on_phase3c_overlay_closed):
			sensei_work_overlay.connect(&"work_closed", _on_phase3c_overlay_closed)
		if sensei_work_overlay.has_signal(&"shift_completed") and not sensei_work_overlay.is_connected(&"shift_completed", _on_work_shift_completed):
			sensei_work_overlay.connect(&"shift_completed", _on_work_shift_completed)
	if office_build_overlay != null and is_instance_valid(office_build_overlay):
		if office_build_overlay.has_signal(&"furniture_selected") and not office_build_overlay.is_connected(&"furniture_selected", _on_build_furniture_selected):
			office_build_overlay.connect(&"furniture_selected", _on_build_furniture_selected)
		if office_build_overlay.has_signal(&"tool_selected") and not office_build_overlay.is_connected(&"tool_selected", _on_build_tool_selected):
			office_build_overlay.connect(&"tool_selected", _on_build_tool_selected)
		if office_build_overlay.has_signal(&"recall_all_requested") and not office_build_overlay.is_connected(&"recall_all_requested", _on_build_recall_all_requested):
			office_build_overlay.connect(&"recall_all_requested", _on_build_recall_all_requested)
		if office_build_overlay.has_signal(&"rotate_requested") and not office_build_overlay.is_connected(&"rotate_requested", _on_build_rotate_requested):
			office_build_overlay.connect(&"rotate_requested", _on_build_rotate_requested)
		if office_build_overlay.has_signal(&"exit_requested") and not office_build_overlay.is_connected(&"exit_requested", _on_build_exit_requested):
			office_build_overlay.connect(&"exit_requested", _on_build_exit_requested)
	if decoration_controller != null and is_instance_valid(decoration_controller):
		if decoration_controller.has_signal(&"layout_changed") and not decoration_controller.is_connected(&"layout_changed", _on_decoration_layout_changed):
			decoration_controller.connect(&"layout_changed", _on_decoration_layout_changed)
		if decoration_controller.has_signal(&"status_message") and not decoration_controller.is_connected(&"status_message", _on_decoration_status_message):
			decoration_controller.connect(&"status_message", _on_decoration_status_message)
		if decoration_controller.has_signal(&"tool_changed") and not decoration_controller.is_connected(&"tool_changed", _on_decoration_tool_changed):
			decoration_controller.connect(&"tool_changed", _on_decoration_tool_changed)
		if decoration_controller.has_signal(&"carrying_changed") and not decoration_controller.is_connected(&"carrying_changed", _on_decoration_carrying_changed):
			decoration_controller.connect(&"carrying_changed", _on_decoration_carrying_changed)
	if sensei != null:
		if not sensei.interactable_focused.is_connected(_on_interactable_focused):
			sensei.interactable_focused.connect(_on_interactable_focused)
	if settings_menu != null and settings_menu.has_signal(&"back_requested"):
		if not settings_menu.is_connected(&"back_requested", _close_settings_menu):
			settings_menu.connect(&"back_requested", _close_settings_menu)
	if interaction_overlay != null and is_instance_valid(interaction_overlay):
		if interaction_overlay.has_signal(&"overlay_opened") and not interaction_overlay.is_connected(&"overlay_opened", _on_overlay_state_changed):
			interaction_overlay.connect(&"overlay_opened", _on_overlay_state_changed)
		if interaction_overlay.has_signal(&"overlay_closed") and not interaction_overlay.is_connected(&"overlay_closed", _on_overlay_state_changed):
			interaction_overlay.connect(&"overlay_closed", _on_overlay_state_changed)
		if interaction_overlay.has_signal(&"skin_changed") and not interaction_overlay.is_connected(&"skin_changed", _on_overlay_skin_changed):
			interaction_overlay.connect(&"skin_changed", _on_overlay_skin_changed)
		if interaction_overlay.has_signal(&"bond_updated") and not interaction_overlay.is_connected(&"bond_updated", _on_overlay_data_updated):
			interaction_overlay.connect(&"bond_updated", _on_overlay_data_updated)
		if interaction_overlay.has_signal(&"dining_buff_granted") and not interaction_overlay.is_connected(&"dining_buff_granted", _on_overlay_data_updated):
			interaction_overlay.connect(&"dining_buff_granted", _on_overlay_data_updated)
		if interaction_overlay.has_signal(&"momotalk_requested") and not interaction_overlay.is_connected(&"momotalk_requested", _on_overlay_momotalk_requested):
			interaction_overlay.connect(&"momotalk_requested", _on_overlay_momotalk_requested)
		if interaction_overlay.has_signal(&"student_info_requested") and not interaction_overlay.is_connected(&"student_info_requested", _on_overlay_student_info_requested):
			interaction_overlay.connect(&"student_info_requested", _on_overlay_student_info_requested)
		if interaction_overlay.has_signal(&"closeup_mode_changed") and not interaction_overlay.is_connected(&"closeup_mode_changed", _on_overlay_closeup_mode_changed):
			interaction_overlay.connect(&"closeup_mode_changed", _on_overlay_closeup_mode_changed)
		if interaction_overlay.has_signal(&"farewell_started") and not interaction_overlay.is_connected(&"farewell_started", _on_overlay_farewell_started):
			interaction_overlay.connect(&"farewell_started", _on_overlay_farewell_started)
		if interaction_overlay.has_signal(&"zone_quest_updated") and not interaction_overlay.is_connected(&"zone_quest_updated", _on_zone_quest_updated):
			interaction_overlay.connect(&"zone_quest_updated", _on_zone_quest_updated)
	if student_roster != null and is_instance_valid(student_roster):
		if student_roster.has_signal(&"roster_opened") and not student_roster.is_connected(&"roster_opened", _on_roster_state_changed):
			student_roster.connect(&"roster_opened", _on_roster_state_changed)
		if student_roster.has_signal(&"roster_closed") and not student_roster.is_connected(&"roster_closed", _on_roster_state_changed):
			student_roster.connect(&"roster_closed", _on_roster_state_changed)
		if student_roster.has_signal(&"skin_changed") and not student_roster.is_connected(&"skin_changed", _on_roster_skin_changed):
			student_roster.connect(&"skin_changed", _on_roster_skin_changed)
		if student_roster.has_signal(&"momotalk_requested") and not student_roster.is_connected(&"momotalk_requested", _on_roster_momotalk_requested):
			student_roster.connect(&"momotalk_requested", _on_roster_momotalk_requested)
		if student_roster.has_signal(&"terminal_return_requested") and not student_roster.is_connected(&"terminal_return_requested", _on_roster_terminal_return_requested):
			student_roster.connect(&"terminal_return_requested", _on_roster_terminal_return_requested)
		if student_roster.has_signal(&"bond_quest_unlocked") and not student_roster.is_connected(&"bond_quest_unlocked", _on_roster_bond_quest_unlocked):
			student_roster.connect(&"bond_quest_unlocked", _on_roster_bond_quest_unlocked)
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.has_signal(&"disclaimer_accepted"):
		if not disclaimer_overlay.is_connected(&"disclaimer_accepted", _on_disclaimer_accepted):
			disclaimer_overlay.connect(&"disclaimer_accepted", _on_disclaimer_accepted)
	if cooking_station != null and is_instance_valid(cooking_station) and cooking_station.has_signal(&"cooking_state_changed"):
		if not cooking_station.is_connected(&"cooking_state_changed", _on_cooking_state_changed):
			cooking_station.connect(&"cooking_state_changed", _on_cooking_state_changed)
	var settings_mgr: Node = get_node_or_null("/root/SettingsManager") if is_inside_tree() else null
	if settings_mgr != null and settings_mgr.has_signal(&"settings_changed") and not settings_mgr.is_connected(&"settings_changed", _on_settings_changed):
		settings_mgr.connect(&"settings_changed", _on_settings_changed)
	var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
	if bus != null:
		if bus.has_signal(&"day_advanced") and not bus.is_connected(&"day_advanced", _on_day_advanced):
			bus.connect(&"day_advanced", _on_day_advanced)
		if bus.has_signal(&"time_changed") and not bus.is_connected(&"time_changed", _on_time_changed):
			bus.connect(&"time_changed", _on_time_changed)
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and save_mgr.has_signal(&"game_loaded") and not save_mgr.is_connected(&"game_loaded", _on_save_game_loaded):
		save_mgr.connect(&"game_loaded", _on_save_game_loaded)

func _disconnect_signals() -> void:
	_unwire_walkable_shittim_actors()
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc) and npc.has_signal(&"student_interacted"):
			if npc.is_connected(&"student_interacted", _on_student_npc_interacted):
				npc.disconnect(&"student_interacted", _on_student_npc_interacted)
	if pause_menu != null and is_instance_valid(pause_menu):
		if pause_menu.settings_requested.is_connected(_on_settings_requested):
			pause_menu.settings_requested.disconnect(_on_settings_requested)
		if pause_menu.pause_toggled.is_connected(_on_pause_toggled):
			pause_menu.pause_toggled.disconnect(_on_pause_toggled)
		if pause_menu.has_signal(&"save_menu_requested") and pause_menu.is_connected(&"save_menu_requested", _on_save_menu_requested):
			pause_menu.disconnect(&"save_menu_requested", _on_save_menu_requested)
		if pause_menu.has_signal(&"load_menu_requested") and pause_menu.is_connected(&"load_menu_requested", _on_load_menu_requested):
			pause_menu.disconnect(&"load_menu_requested", _on_load_menu_requested)
		if pause_menu.has_signal(&"mods_requested") and pause_menu.is_connected(&"mods_requested", _on_mods_requested):
			pause_menu.disconnect(&"mods_requested", _on_mods_requested)
		if pause_menu.has_signal(&"title_screen_requested") and pause_menu.is_connected(&"title_screen_requested", _on_title_screen_requested):
			pause_menu.disconnect(&"title_screen_requested", _on_title_screen_requested)
	if save_load_overlay != null and is_instance_valid(save_load_overlay):
		if save_load_overlay.has_signal(&"closed") and save_load_overlay.is_connected(&"closed", _close_save_load_overlay):
			save_load_overlay.disconnect(&"closed", _close_save_load_overlay)
		if save_load_overlay.has_signal(&"slot_loaded") and save_load_overlay.is_connected(&"slot_loaded", _on_hub_save_slot_loaded):
			save_load_overlay.disconnect(&"slot_loaded", _on_hub_save_slot_loaded)
	if mod_manager != null and is_instance_valid(mod_manager):
		if mod_manager.has_signal(&"back_requested") and mod_manager.is_connected(&"back_requested", _close_mod_manager):
			mod_manager.disconnect(&"back_requested", _close_mod_manager)
		if mod_manager.has_signal(&"mods_reloaded") and mod_manager.is_connected(&"mods_reloaded", _on_mods_reloaded):
			mod_manager.disconnect(&"mods_reloaded", _on_mods_reloaded)
	if phone_os != null and is_instance_valid(phone_os):
		if phone_os.phone_toggled.is_connected(_on_phone_toggled):
			phone_os.phone_toggled.disconnect(_on_phone_toggled)
		if phone_os.has_signal(&"sortie_launch_requested") and phone_os.sortie_launch_requested.is_connected(_on_sortie_launch_requested):
			phone_os.sortie_launch_requested.disconnect(_on_sortie_launch_requested)
		if phone_os.has_signal(&"skin_changed") and phone_os.skin_changed.is_connected(_on_phone_skin_changed):
			phone_os.skin_changed.disconnect(_on_phone_skin_changed)
		if phone_os.has_signal(&"invite_office_requested") and phone_os.is_connected(&"invite_office_requested", _on_phone_invite_office_requested):
			phone_os.disconnect(&"invite_office_requested", _on_phone_invite_office_requested)
		if phone_os.has_signal(&"student_info_requested") and phone_os.is_connected(&"student_info_requested", _on_phone_student_info_requested):
			phone_os.disconnect(&"student_info_requested", _on_phone_student_info_requested)
		if phone_os.has_signal(&"momotalk_replied") and phone_os.is_connected(&"momotalk_replied", _on_phone_momotalk_replied):
			phone_os.disconnect(&"momotalk_replied", _on_phone_momotalk_replied)
		if phone_os.has_signal(&"shittim_chest_requested") and phone_os.is_connected(&"shittim_chest_requested", _on_phone_shittim_chest_requested):
			phone_os.disconnect(&"shittim_chest_requested", _on_phone_shittim_chest_requested)
		if phone_os.has_signal(&"fast_travel_spawn_requested") and phone_os.is_connected(&"fast_travel_spawn_requested", _on_phone_fast_travel_spawn_requested):
			phone_os.disconnect(&"fast_travel_spawn_requested", _on_phone_fast_travel_spawn_requested)
	if mission_terminal != null and is_instance_valid(mission_terminal) and mission_terminal.has_signal(&"terminal_activated"):
		if mission_terminal.is_connected(&"terminal_activated", _on_mission_terminal_activated):
			mission_terminal.disconnect(&"terminal_activated", _on_mission_terminal_activated)
	for st in _connected_stations:
		if st != null and typeof(st) == TYPE_OBJECT and is_instance_valid(st) and st != angel24_clerk and st != shiba_clerk and st.has_signal(&"station_activated"):
			if st.is_connected(&"station_activated", _on_station_activated):
				st.disconnect(&"station_activated", _on_station_activated)
	_connected_stations.clear()
	for dp_node in _connected_portals:
		if dp_node != null and typeof(dp_node) == TYPE_OBJECT and is_instance_valid(dp_node) and dp_node is DoorPortal:
			(dp_node as DoorPortal).hub_controller = null
	_connected_portals.clear()
	for st in [shop_station, crafting_station, rest_sofa_station, work_desk_station, bus_stop_station, abydos_taskboard_station]:
		if st != null and is_instance_valid(st) and st != angel24_clerk and st != shiba_clerk and st.has_signal(&"station_activated"):
			if st.is_connected(&"station_activated", _on_station_activated):
				st.disconnect(&"station_activated", _on_station_activated)
	for clerk in _connected_clerks:
		if clerk != null and typeof(clerk) == TYPE_OBJECT and is_instance_valid(clerk) and clerk.has_signal(&"clerk_interacted"):
			if clerk.is_connected(&"clerk_interacted", _on_clerk_interacted):
				clerk.disconnect(&"clerk_interacted", _on_clerk_interacted)
	_connected_clerks.clear()
	if angel24_clerk != null and is_instance_valid(angel24_clerk) and angel24_clerk.has_signal(&"clerk_interacted"):
		if angel24_clerk.is_connected(&"clerk_interacted", _on_clerk_interacted):
			angel24_clerk.disconnect(&"clerk_interacted", _on_clerk_interacted)
	if shiba_clerk != null and is_instance_valid(shiba_clerk) and shiba_clerk.has_signal(&"clerk_interacted"):
		if shiba_clerk.is_connected(&"clerk_interacted", _on_clerk_interacted):
			shiba_clerk.disconnect(&"clerk_interacted", _on_clerk_interacted)
	if shittim_chest != null and is_instance_valid(shittim_chest) and shittim_chest.has_signal(&"space_exited"):
		if shittim_chest.is_connected(&"space_exited", _on_shittim_space_exited):
			shittim_chest.disconnect(&"space_exited", _on_shittim_space_exited)
	if clerk_interaction_overlay != null and is_instance_valid(clerk_interaction_overlay):
		if clerk_interaction_overlay.has_signal(&"overlay_opened") and clerk_interaction_overlay.is_connected(&"overlay_opened", _on_clerk_overlay_state_changed):
			clerk_interaction_overlay.disconnect(&"overlay_opened", _on_clerk_overlay_state_changed)
		if clerk_interaction_overlay.has_signal(&"overlay_closed") and clerk_interaction_overlay.is_connected(&"overlay_closed", _on_clerk_overlay_state_changed):
			clerk_interaction_overlay.disconnect(&"overlay_closed", _on_clerk_overlay_state_changed)
		if clerk_interaction_overlay.has_signal(&"shop_requested") and clerk_interaction_overlay.is_connected(&"shop_requested", _on_clerk_shop_requested):
			clerk_interaction_overlay.disconnect(&"shop_requested", _on_clerk_shop_requested)
		if clerk_interaction_overlay.has_signal(&"farewell_started") and clerk_interaction_overlay.is_connected(&"farewell_started", _on_clerk_farewell_started):
			clerk_interaction_overlay.disconnect(&"farewell_started", _on_clerk_farewell_started)
		if clerk_interaction_overlay.has_signal(&"zone_quest_updated") and clerk_interaction_overlay.is_connected(&"zone_quest_updated", _on_zone_quest_updated):
			clerk_interaction_overlay.disconnect(&"zone_quest_updated", _on_zone_quest_updated)
	if supply_shop_overlay != null and is_instance_valid(supply_shop_overlay):
		if supply_shop_overlay.has_signal(&"shop_closed") and supply_shop_overlay.is_connected(&"shop_closed", _on_phase3c_overlay_closed):
			supply_shop_overlay.disconnect(&"shop_closed", _on_phase3c_overlay_closed)
		if supply_shop_overlay.has_signal(&"item_purchased") and supply_shop_overlay.is_connected(&"item_purchased", _on_shop_item_purchased):
			supply_shop_overlay.disconnect(&"item_purchased", _on_shop_item_purchased)
	if ramen_shop_overlay != null and is_instance_valid(ramen_shop_overlay):
		if ramen_shop_overlay.has_signal(&"shop_closed") and ramen_shop_overlay.is_connected(&"shop_closed", _on_phase3c_overlay_closed):
			ramen_shop_overlay.disconnect(&"shop_closed", _on_phase3c_overlay_closed)
		if ramen_shop_overlay.has_signal(&"meal_eaten") and ramen_shop_overlay.is_connected(&"meal_eaten", _on_ramen_meal_eaten):
			ramen_shop_overlay.disconnect(&"meal_eaten", _on_ramen_meal_eaten)
		if ramen_shop_overlay.has_signal(&"item_purchased") and ramen_shop_overlay.is_connected(&"item_purchased", _on_shop_item_purchased):
			ramen_shop_overlay.disconnect(&"item_purchased", _on_shop_item_purchased)
	if furniture_crafting_overlay != null and is_instance_valid(furniture_crafting_overlay):
		if furniture_crafting_overlay.has_signal(&"crafting_closed") and furniture_crafting_overlay.is_connected(&"crafting_closed", _on_phase3c_overlay_closed):
			furniture_crafting_overlay.disconnect(&"crafting_closed", _on_phase3c_overlay_closed)
		if furniture_crafting_overlay.has_signal(&"furniture_crafted") and furniture_crafting_overlay.is_connected(&"furniture_crafted", _on_furniture_crafted):
			furniture_crafting_overlay.disconnect(&"furniture_crafted", _on_furniture_crafted)
	if rest_sofa_overlay != null and is_instance_valid(rest_sofa_overlay):
		if rest_sofa_overlay.has_signal(&"rest_closed") and rest_sofa_overlay.is_connected(&"rest_closed", _on_phase3c_overlay_closed):
			rest_sofa_overlay.disconnect(&"rest_closed", _on_phase3c_overlay_closed)
		if rest_sofa_overlay.has_signal(&"sleep_next_day_requested") and rest_sofa_overlay.is_connected(&"sleep_next_day_requested", _on_rest_sleep_next_day_requested):
			rest_sofa_overlay.disconnect(&"sleep_next_day_requested", _on_rest_sleep_next_day_requested)
		if rest_sofa_overlay.has_signal(&"nap_requested") and rest_sofa_overlay.is_connected(&"nap_requested", _on_rest_nap_requested):
			rest_sofa_overlay.disconnect(&"nap_requested", _on_rest_nap_requested)
	if sensei_work_overlay != null and is_instance_valid(sensei_work_overlay):
		if sensei_work_overlay.has_signal(&"work_closed") and sensei_work_overlay.is_connected(&"work_closed", _on_phase3c_overlay_closed):
			sensei_work_overlay.disconnect(&"work_closed", _on_phase3c_overlay_closed)
		if sensei_work_overlay.has_signal(&"shift_completed") and sensei_work_overlay.is_connected(&"shift_completed", _on_work_shift_completed):
			sensei_work_overlay.disconnect(&"shift_completed", _on_work_shift_completed)
	if office_build_overlay != null and is_instance_valid(office_build_overlay):
		if office_build_overlay.has_signal(&"furniture_selected") and office_build_overlay.is_connected(&"furniture_selected", _on_build_furniture_selected):
			office_build_overlay.disconnect(&"furniture_selected", _on_build_furniture_selected)
		if office_build_overlay.has_signal(&"tool_selected") and office_build_overlay.is_connected(&"tool_selected", _on_build_tool_selected):
			office_build_overlay.disconnect(&"tool_selected", _on_build_tool_selected)
		if office_build_overlay.has_signal(&"recall_all_requested") and office_build_overlay.is_connected(&"recall_all_requested", _on_build_recall_all_requested):
			office_build_overlay.disconnect(&"recall_all_requested", _on_build_recall_all_requested)
		if office_build_overlay.has_signal(&"rotate_requested") and office_build_overlay.is_connected(&"rotate_requested", _on_build_rotate_requested):
			office_build_overlay.disconnect(&"rotate_requested", _on_build_rotate_requested)
		if office_build_overlay.has_signal(&"exit_requested") and office_build_overlay.is_connected(&"exit_requested", _on_build_exit_requested):
			office_build_overlay.disconnect(&"exit_requested", _on_build_exit_requested)
	if decoration_controller != null and is_instance_valid(decoration_controller):
		if decoration_controller.has_signal(&"layout_changed") and decoration_controller.is_connected(&"layout_changed", _on_decoration_layout_changed):
			decoration_controller.disconnect(&"layout_changed", _on_decoration_layout_changed)
		if decoration_controller.has_signal(&"status_message") and decoration_controller.is_connected(&"status_message", _on_decoration_status_message):
			decoration_controller.disconnect(&"status_message", _on_decoration_status_message)
		if decoration_controller.has_signal(&"tool_changed") and decoration_controller.is_connected(&"tool_changed", _on_decoration_tool_changed):
			decoration_controller.disconnect(&"tool_changed", _on_decoration_tool_changed)
		if decoration_controller.has_signal(&"carrying_changed") and decoration_controller.is_connected(&"carrying_changed", _on_decoration_carrying_changed):
			decoration_controller.disconnect(&"carrying_changed", _on_decoration_carrying_changed)
	if sensei != null and is_instance_valid(sensei):
		if sensei.interactable_focused.is_connected(_on_interactable_focused):
			sensei.interactable_focused.disconnect(_on_interactable_focused)
	if settings_menu != null and is_instance_valid(settings_menu) and settings_menu.has_signal(&"back_requested"):
		if settings_menu.is_connected(&"back_requested", _close_settings_menu):
			settings_menu.disconnect(&"back_requested", _close_settings_menu)
	if interaction_overlay != null and is_instance_valid(interaction_overlay):
		if interaction_overlay.has_signal(&"overlay_opened") and interaction_overlay.is_connected(&"overlay_opened", _on_overlay_state_changed):
			interaction_overlay.disconnect(&"overlay_opened", _on_overlay_state_changed)
		if interaction_overlay.has_signal(&"overlay_closed") and interaction_overlay.is_connected(&"overlay_closed", _on_overlay_state_changed):
			interaction_overlay.disconnect(&"overlay_closed", _on_overlay_state_changed)
		if interaction_overlay.has_signal(&"skin_changed") and interaction_overlay.is_connected(&"skin_changed", _on_overlay_skin_changed):
			interaction_overlay.disconnect(&"skin_changed", _on_overlay_skin_changed)
		if interaction_overlay.has_signal(&"bond_updated") and interaction_overlay.is_connected(&"bond_updated", _on_overlay_data_updated):
			interaction_overlay.disconnect(&"bond_updated", _on_overlay_data_updated)
		if interaction_overlay.has_signal(&"dining_buff_granted") and interaction_overlay.is_connected(&"dining_buff_granted", _on_overlay_data_updated):
			interaction_overlay.disconnect(&"dining_buff_granted", _on_overlay_data_updated)
		if interaction_overlay.has_signal(&"momotalk_requested") and interaction_overlay.is_connected(&"momotalk_requested", _on_overlay_momotalk_requested):
			interaction_overlay.disconnect(&"momotalk_requested", _on_overlay_momotalk_requested)
		if interaction_overlay.has_signal(&"student_info_requested") and interaction_overlay.is_connected(&"student_info_requested", _on_overlay_student_info_requested):
			interaction_overlay.disconnect(&"student_info_requested", _on_overlay_student_info_requested)
		if interaction_overlay.has_signal(&"closeup_mode_changed") and interaction_overlay.is_connected(&"closeup_mode_changed", _on_overlay_closeup_mode_changed):
			interaction_overlay.disconnect(&"closeup_mode_changed", _on_overlay_closeup_mode_changed)
		if interaction_overlay.has_signal(&"farewell_started") and interaction_overlay.is_connected(&"farewell_started", _on_overlay_farewell_started):
			interaction_overlay.disconnect(&"farewell_started", _on_overlay_farewell_started)
		if interaction_overlay.has_signal(&"zone_quest_updated") and interaction_overlay.is_connected(&"zone_quest_updated", _on_zone_quest_updated):
			interaction_overlay.disconnect(&"zone_quest_updated", _on_zone_quest_updated)
	if student_roster != null and is_instance_valid(student_roster):
		if student_roster.has_signal(&"roster_opened") and student_roster.is_connected(&"roster_opened", _on_roster_state_changed):
			student_roster.disconnect(&"roster_opened", _on_roster_state_changed)
		if student_roster.has_signal(&"roster_closed") and student_roster.is_connected(&"roster_closed", _on_roster_state_changed):
			student_roster.disconnect(&"roster_closed", _on_roster_state_changed)
		if student_roster.has_signal(&"skin_changed") and student_roster.is_connected(&"skin_changed", _on_roster_skin_changed):
			student_roster.disconnect(&"skin_changed", _on_roster_skin_changed)
		if student_roster.has_signal(&"momotalk_requested") and student_roster.is_connected(&"momotalk_requested", _on_roster_momotalk_requested):
			student_roster.disconnect(&"momotalk_requested", _on_roster_momotalk_requested)
		if student_roster.has_signal(&"terminal_return_requested") and student_roster.is_connected(&"terminal_return_requested", _on_roster_terminal_return_requested):
			student_roster.disconnect(&"terminal_return_requested", _on_roster_terminal_return_requested)
		if student_roster.has_signal(&"bond_quest_unlocked") and student_roster.is_connected(&"bond_quest_unlocked", _on_roster_bond_quest_unlocked):
			student_roster.disconnect(&"bond_quest_unlocked", _on_roster_bond_quest_unlocked)
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.has_signal(&"disclaimer_accepted"):
		if disclaimer_overlay.is_connected(&"disclaimer_accepted", _on_disclaimer_accepted):
			disclaimer_overlay.disconnect(&"disclaimer_accepted", _on_disclaimer_accepted)
	if cooking_station != null and is_instance_valid(cooking_station) and cooking_station.has_signal(&"cooking_state_changed"):
		if cooking_station.is_connected(&"cooking_state_changed", _on_cooking_state_changed):
			cooking_station.disconnect(&"cooking_state_changed", _on_cooking_state_changed)
	var settings_mgr: Node = get_node_or_null("/root/SettingsManager") if is_inside_tree() else null
	if settings_mgr != null and is_instance_valid(settings_mgr) and settings_mgr.has_signal(&"settings_changed"):
		if settings_mgr.is_connected(&"settings_changed", _on_settings_changed):
			settings_mgr.disconnect(&"settings_changed", _on_settings_changed)
	var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
	if bus != null and is_instance_valid(bus):
		if bus.has_signal(&"day_advanced") and bus.is_connected(&"day_advanced", _on_day_advanced):
			bus.disconnect(&"day_advanced", _on_day_advanced)
		if bus.has_signal(&"time_changed") and bus.is_connected(&"time_changed", _on_time_changed):
			bus.disconnect(&"time_changed", _on_time_changed)
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and is_instance_valid(save_mgr) and save_mgr.has_signal(&"game_loaded"):
		if save_mgr.is_connected(&"game_loaded", _on_save_game_loaded):
			save_mgr.disconnect(&"game_loaded", _on_save_game_loaded)
	var ztm: Node = get_node_or_null("/root/ZoneTransitionManager") if is_inside_tree() else null
	if ztm != null and is_instance_valid(ztm) and ztm.has_signal(&"transition_completed"):
		if ztm.is_connected(&"transition_completed", _on_ztm_transition_completed_for_notes):
			ztm.disconnect(&"transition_completed", _on_ztm_transition_completed_for_notes)
