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

@export var hud_path: NodePath
@export var sensei_path: NodePath
@export var phone_os_path: NodePath
@export var pause_menu_path: NodePath
@export var settings_menu_path: NodePath
@export var mod_manager_path: NodePath
@export var shittim_chest_path: NodePath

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
var cooking_station: Node = null
var visitor_spawner := VisitorSpawnerScript.new()
var _sortie_service := SortieDispatchServiceScript.new()
var _catalog := StudentCatalogServiceScript.new()
var _visitors_container: Node3D = null
var _spawned_visitors: Array[Node] = []
var last_visitor_result: Dictionary = {}
var _overlay_layer: CanvasLayer = null
var _roster_layer: CanvasLayer = null
var _disclaimer_layer: CanvasLayer = null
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
	_ensure_mission_terminal()
	_ensure_interaction_overlay()
	_ensure_student_roster()
	_ensure_disclaimer_overlay()
	if DisplayServer.get_name() != "headless":
		var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
		if save_mgr != null and save_mgr.has_method(&"grant_starter_pack_if_needed"):
			save_mgr.call(&"grant_starter_pack_if_needed")
	refresh_office_visitors()
	_connect_signals()
	if settings_menu != null:
		settings_menu.visible = false
	if mod_manager != null:
		mod_manager.visible = false
	_sync_mouse_mode()

func _process(delta: float) -> void:
	if _is_exiting_inworld_cam:
		_step_inworld_camera_exit(delta)
		return
	if (
		_interaction_cam != null
		and is_instance_valid(_interaction_cam)
		and _interaction_cam.current
		and not _inworld_closeup_active
		and (_cam_tween == null or not is_instance_valid(_cam_tween) or not _cam_tween.is_running())
		and interaction_overlay != null
		and is_instance_valid(interaction_overlay)
		and bool(interaction_overlay.get(&"is_open"))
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
			var walk_away_dist: float = float(interaction_overlay.get(&"walk_away_distance")) if &"walk_away_distance" in interaction_overlay else 3.2
			var retreat_t: float = clampf((xz_dist - 1.85) / maxf(0.4, walk_away_dist - 1.85), 0.0, 1.0)
			var src_cam: Camera3D = sensei.get_active_camera() if sensei.has_method(&"get_active_camera") else null
			if src_cam != null and is_instance_valid(src_cam) and src_cam.is_inside_tree() and _interaction_cam.is_inside_tree():
				var blend_target_xf: Transform3D = _inworld_base_xf.interpolate_with(src_cam.global_transform, retreat_t * 0.55)
				var blend_target_fov: float = lerpf(_inworld_target_fov, src_cam.fov, retreat_t * 0.55)
				var weight: float = 1.0 - exp(-10.0 * delta)
				_interaction_cam.global_transform = _interaction_cam.global_transform.interpolate_with(blend_target_xf, weight)
				_interaction_cam.fov = lerpf(_interaction_cam.fov, blend_target_fov, weight)

func _exit_tree() -> void:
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
		KEY_F1:
			_handle_toggle_shittim_chest()

func _handle_escape() -> void:
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible:
		return
	if settings_menu != null and settings_menu.visible:
		_close_settings_menu()
		return
	if mod_manager != null and mod_manager.visible:
		mod_manager.visible = false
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
	if phone_os != null and phone_os.is_open:
		phone_os.toggle()
		_sync_mouse_mode()
		return
	if pause_menu != null:
		pause_menu.toggle_pause()
		_sync_mouse_mode()

func _handle_toggle_phone() -> void:
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible:
		return
	if cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true):
		return
	if pause_menu != null and pause_menu.is_paused:
		return
	if student_roster != null and is_instance_valid(student_roster) and (&"is_open" in student_roster and student_roster.get(&"is_open") == true):
		return
	if interaction_overlay != null and bool(interaction_overlay.get(&"is_open")):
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
		student_roster.call(&"open_roster", "", _get_active_visitor_ids())
	_sync_mouse_mode()

func _handle_toggle_shittim_chest() -> void:
	if disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible:
		return
	if cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true):
		return
	if pause_menu != null and pause_menu.is_paused:
		return
	if student_roster != null and is_instance_valid(student_roster) and (&"is_open" in student_roster and student_roster.get(&"is_open") == true):
		return
	if interaction_overlay != null and bool(interaction_overlay.get(&"is_open")):
		return
	if shittim_chest == null:
		return
	if shittim_chest.is_loaded:
		shittim_chest.exit_space()
	else:
		shittim_chest.enter_space()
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

func _on_interactable_focused(prompt_text: String, _target: Object) -> void:
	if hud != null:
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
	var roster_open: bool = (student_roster != null and is_instance_valid(student_roster) and (&"is_open" in student_roster and student_roster.get(&"is_open") == true))
	var hard_lock: bool = (
		(disclaimer_overlay != null and is_instance_valid(disclaimer_overlay) and disclaimer_overlay.visible)
		or (cooking_station != null and is_instance_valid(cooking_station) and (&"is_cooking_active" in cooking_station and cooking_station.get(&"is_cooking_active") == true))
		or (pause_menu != null and pause_menu.is_paused)
		or (phone_os != null and phone_os.is_open)
		or roster_open
		or (settings_menu != null and settings_menu.visible)
		or (mod_manager != null and mod_manager.visible)
		or (shittim_chest != null and shittim_chest.is_loaded)
		or overlay_closeup
	)
	var look_locked: bool = hard_lock or (overlay_open and not overlay_farewell)
	if sensei != null and is_instance_valid(sensei):
		if &"interaction_locked" in sensei:
			sensei.set(&"interaction_locked", hard_lock)
		if &"camera_look_locked" in sensei:
			sensei.set(&"camera_look_locked", look_locked)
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

func refresh_office_visitors(
	day_override: int = -1,
	comfort_override: int = -1,
	settings_override: Node = null,
	save_override: Node = null,
	mod_loader_override: Node = null
) -> Dictionary:
	_clear_visitors()

	var has_floor2: bool = find_child("Floor2_OfficeFloor", true, false) != null
	var has_desk: bool = find_child("SenseiDesk", true, false) != null
	if not has_floor2 and not has_desk:
		return {}

	var settings_mgr: Node = settings_override if settings_override != null else (get_node_or_null("/root/SettingsManager") if is_inside_tree() else null)
	var save_mgr: Node = save_override if save_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var dcm: Node = get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	var mod_loader: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)

	var current_day: int = day_override if day_override > 0 else (int(dcm.get(&"current_day")) if dcm != null and &"current_day" in dcm else 1)
	var comfort: int = comfort_override if comfort_override >= 0 else (int(save_mgr.get(&"office_comfort_score")) if save_mgr != null and &"office_comfort_score" in save_mgr else 500)

	var priority_ids: Array[String] = []
	if save_mgr != null and &"invited_office_students" in save_mgr:
		var inv_var: Variant = save_mgr.get(&"invited_office_students")
		if inv_var is Array:
			for raw_p in (inv_var as Array):
				var p_sid: String = str(raw_p)
				if not p_sid.is_empty():
					priority_ids.append(p_sid)

	var all_ids: Array[String] = _catalog.get_all_student_ids(mod_loader)
	visitor_spawner.sync_from_settings(settings_mgr)
	var vres: Dictionary = visitor_spawner.calculate_daily_visitors(all_ids, comfort, maxi(0, current_day - 1), priority_ids)
	last_visitor_result = vres

	if _visitors_container == null or not is_instance_valid(_visitors_container):
		_visitors_container = find_child("VisitingStudents", true, false) as Node3D
		if _visitors_container == null:
			_visitors_container = Node3D.new()
			_visitors_container.name = "VisitingStudents"
			add_child(_visitors_container)

	var spots: Array[Vector3] = []
	if has_floor2:
		spots = [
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
		spots = [
			Vector3(-4.0, 0.0, -0.5),
			Vector3(4.0, 0.0, -0.5),
			Vector3(4.5, 0.0, -4.5),
			Vector3(-4.2, 0.0, 3.0),
			Vector3(4.2, 0.0, 3.0),
			Vector3(0.0, 0.0, 4.8),
		]

	var active_spawns_var: Variant = vres.get("active_spawns", [])
	var active_spawns: Array = active_spawns_var if active_spawns_var is Array else []
	ModelAssetLoaderScript.prewarm_student_list(active_spawns, save_mgr)
	for i in range(active_spawns.size()):
		var sid: String = str(active_spawns[i])
		if sid.is_empty():
			continue
		var npc := HubStudentNPCScript.new()
		npc.name = "Visitor_%s" % sid
		var base_pos: Vector3 = spots[i % spots.size()]
		var extra_ring: int = int(i / spots.size())
		if extra_ring > 0:
			base_pos += Vector3(float(extra_ring) * 1.4, 0.0, 0.6)
		npc.position = base_pos
		var look_target_z: float = -14.0 if base_pos.y >= 4.0 else 0.0
		var dx: float = -base_pos.x
		var dz: float = look_target_z - base_pos.z
		npc.set_home_rotation(atan2(dx, dz))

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

	var active_str_ids: Array[String] = _get_active_visitor_ids()
	if phone_os != null and is_instance_valid(phone_os) and phone_os.has_method(&"set_active_office_students"):
		phone_os.call(&"set_active_office_students", active_str_ids)
	if student_roster != null and is_instance_valid(student_roster) and bool(student_roster.get(&"is_open")) and student_roster.has_method(&"refresh_roster"):
		student_roster.call(&"refresh_roster", active_str_ids)

	var overflow_var: Variant = vres.get("overflow_queue", [])
	var overflow_count: int = (overflow_var as Array).size() if overflow_var is Array else 0
	var mult: float = float(vres.get("bonus_gift_multiplier", 1.0))
	if overflow_count > 0 and save_mgr != null and &"claimed_overflow_gift_day" in save_mgr:
		var claimed_day: int = int(save_mgr.get(&"claimed_overflow_gift_day"))
		if claimed_day < current_day:
			save_mgr.set(&"claimed_overflow_gift_day", current_day)
			var gift_qty: int = maxi(1, overflow_count)
			var bonus_credits: int = int(round(100.0 * mult))
			if save_mgr.has_method(&"add_inventory_item"):
				save_mgr.call(&"add_inventory_item", "gift_flower_bouquet", gift_qty)
			if save_mgr.has_method(&"add_credits"):
				save_mgr.call(&"add_credits", bonus_credits)
	return vres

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
	return null

func open_student_interaction(student_id: String, npc: Node = null) -> bool:
	_ensure_interaction_overlay()
	if interaction_overlay == null or not interaction_overlay.has_method(&"open_for_student"):
		return false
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
	student_roster.call(&"open_roster", student_id, _get_active_visitor_ids())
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
	if save_mgr != null and save_mgr.has_method(&"invite_student_to_office"):
		save_mgr.call(&"invite_student_to_office", student_id)
	refresh_office_visitors()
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

func _on_settings_changed() -> void:
	refresh_office_visitors()

func _on_day_advanced(_new_day: int, _fatigue_penalty: bool) -> void:
	var save_mgr: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if save_mgr != null and save_mgr.has_method(&"clear_invited_office_students"):
		save_mgr.call(&"clear_invited_office_students")
	refresh_office_visitors()

func _connect_signals() -> void:
	if pause_menu != null:
		if not pause_menu.settings_requested.is_connected(_on_settings_requested):
			pause_menu.settings_requested.connect(_on_settings_requested)
		if not pause_menu.pause_toggled.is_connected(_on_pause_toggled):
			pause_menu.pause_toggled.connect(_on_pause_toggled)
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
	if mission_terminal != null and mission_terminal.has_signal(&"terminal_activated"):
		if not mission_terminal.is_connected(&"terminal_activated", _on_mission_terminal_activated):
			mission_terminal.connect(&"terminal_activated", _on_mission_terminal_activated)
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
	if bus != null and bus.has_signal(&"day_advanced") and not bus.is_connected(&"day_advanced", _on_day_advanced):
		bus.connect(&"day_advanced", _on_day_advanced)

func _disconnect_signals() -> void:
	for npc in _spawned_visitors:
		if npc != null and is_instance_valid(npc) and npc.has_signal(&"student_interacted"):
			if npc.is_connected(&"student_interacted", _on_student_npc_interacted):
				npc.disconnect(&"student_interacted", _on_student_npc_interacted)
	if pause_menu != null and is_instance_valid(pause_menu):
		if pause_menu.settings_requested.is_connected(_on_settings_requested):
			pause_menu.settings_requested.disconnect(_on_settings_requested)
		if pause_menu.pause_toggled.is_connected(_on_pause_toggled):
			pause_menu.pause_toggled.disconnect(_on_pause_toggled)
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
	if mission_terminal != null and is_instance_valid(mission_terminal) and mission_terminal.has_signal(&"terminal_activated"):
		if mission_terminal.is_connected(&"terminal_activated", _on_mission_terminal_activated):
			mission_terminal.disconnect(&"terminal_activated", _on_mission_terminal_activated)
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
	if bus != null and is_instance_valid(bus) and bus.has_signal(&"day_advanced"):
		if bus.is_connected(&"day_advanced", _on_day_advanced):
			bus.disconnect(&"day_advanced", _on_day_advanced)
