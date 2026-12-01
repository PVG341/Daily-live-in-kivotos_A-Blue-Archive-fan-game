# scripts/hub/ShittimChestSpaceManager.gd
class_name ShittimChestSpaceManager
extends Node

const GestureReceiverScript := preload("res://scripts/intimacy/GestureReceiver.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")
const HubStudentNPCScript := preload("res://scripts/hub/HubStudentNPC.gd")
const HubStationInteractableScript := preload("res://scripts/hub/HubStationInteractable.gd")
const SchaleTheme := preload("res://assets/ui/ba_clean_theme.tres")

const SPACE_SCENE_PATH: String = "res://scenes/hub/shittim_chest_space.tscn"
const SUPPORTED_MASCOTS: Array[String] = ["arona", "plana"]

const MASCOT_GREETINGS: Dictionary = {
	"arona": {
		"curfew": "Sensei! It's almost 3:00 AM—please get some sleep soon before you collapse!",
		"late": "Sensei, it's past 3:00 AM! Please stop working and get some sleep right away!",
		"morning": "Good morning, Sensei! The blue sky inside the Shittim Chest is bright today!",
		"afternoon": "Good afternoon, Sensei! Taking a breather with us in the classroom?",
		"evening": "Good evening, Sensei! Thank you for guiding everyone safely today."
	},
	"plana": {
		"curfew": "Notice, Sensei: 3:00 AM curfew is imminent. Recommend sleep immediately to prevent fatigue.",
		"late": "Warning, Sensei: 3:00 AM threshold exceeded. Immediate sleep is advised.",
		"morning": "Good morning, Sensei. Shittim Chest systems are nominal and schedule data is synced.",
		"afternoon": "Afternoon status report: all Kivotos channels are stable, Sensei.",
		"evening": "Good evening, Sensei. Please conclude your remaining tasks at a reasonable hour."
	}
}

const MASCOT_REACTIONS: Dictionary = {
	"arona": {
		"HEADPAT": "Ehehe~ Sensei's hand is so warm! Keep patting, please!",
		"CHEEK_PINCH": "Wah! S-Sensei, my cheeks aren't mochi!",
		"POKE": "Hyaa! Did you just poke me, Sensei? Pay attention to your work too!",
		"CHAT": "Arona is always cheering for you, Sensei! Let's tackle the next mission together!"
	},
	"plana": {
		"HEADPAT": "...Thank you, Sensei. Tactile input recorded. Mood metrics improving.",
		"CHEEK_PINCH": "Sensei, stretching my facial model serves no tactical purpose... please stop.",
		"POKE": "Input detected. Do you require assistance with mission routing, Sensei?",
		"CHAT": "System standby complete. I am ready to assist whenever you need, Sensei."
	}
}

signal space_entered()
signal space_exited()
signal mascot_interacted(mascot_id: String, gesture_type: String, response: String)
signal daily_checkin_claimed(reward: Dictionary)

var is_loaded: bool = false
var free_walk_mode: bool = false
var active_mascots: Array[String] = ["arona", "plana"]
var loaded_space_instance: Node = null
var selected_mascot_id: String = "arona"

var arona_npc: Node = null
var plana_npc: Node = null
var checkin_station: Node = null
var exit_station: Node = null

var gesture_receiver: GestureReceiverScript = GestureReceiverScript.new()
var day_cycle_manager: Node = null
var event_bus: Node = null

var _mascot_visuals: Dictionary = {} # mascot_id -> Node3D
var _mascot_bounce_t: Dictionary = {"arona": 0.0, "plana": 0.0}
var _dragging_mascot: String = ""
var _drag_accum: Vector2 = Vector2.ZERO
var _drag_hit_y: float = 1.0
var _drag_triggered: bool = false
var _checkin_btn: Button = null
var _arona_sel_btn: Button = null
var _plana_sel_btn: Button = null

func enter_space() -> bool:
	if is_loaded and loaded_space_instance != null and is_instance_valid(loaded_space_instance):
		return true

	var packed := ResourceLoader.load(SPACE_SCENE_PATH) as PackedScene
	if packed == null:
		return false

	var instance: Node = packed.instantiate()
	if instance == null:
		return false

	loaded_space_instance = instance
	is_loaded = true
	free_walk_mode = false
	gesture_receiver.reset()
	_mascot_visuals.clear()
	_dragging_mascot = ""

	if is_inside_tree():
		add_child(loaded_space_instance)

	_spawn_mascot_visuals()
	_build_space_controls()

	var current_hour: float = _get_current_hour()
	_update_subtitle(get_mascot_greeting("arona", current_hour))
	_connect_event_bus()

	space_entered.emit()
	return true

func enter_walkable_space(world_offset: Vector3 = Vector3(0.0, 120.0, 0.0), save_mgr_override: Node = null) -> bool:
	if not enter_space():
		return false
	if loaded_space_instance == null or not is_instance_valid(loaded_space_instance):
		return false
	free_walk_mode = true
	if loaded_space_instance is Node3D:
		(loaded_space_instance as Node3D).position = world_offset

	var vcam := loaded_space_instance.get_node_or_null("VirtualCamera") as Camera3D
	if vcam != null:
		vcam.current = false

	# Hide static fixed-mode widgets & hitboxes so Sensei walks freely & uses real NPCs
	for vis in _mascot_visuals.values():
		if vis is Node3D and is_instance_valid(vis):
			(vis as Node3D).visible = false
	for anchor_path in ["AronaAnchor/AronaHitbox", "PlanaAnchor/PlanaHitbox"]:
		var hb := loaded_space_instance.get_node_or_null(anchor_path) as Area3D
		if hb != null:
			hb.monitoring = false
			hb.monitorable = false

	var overlay := loaded_space_instance.get_node_or_null("DialogueOverlay") as CanvasLayer
	if overlay != null:
		for ui_name in ["ShittimActionsBar", "SubtitleBackdrop", "SubtitleLabel"]:
			var ctrl := overlay.get_node_or_null(ui_name)
			if ctrl != null and &"visible" in ctrl:
				ctrl.set(&"visible", false)
		var top_bar := overlay.get_node_or_null("ShittimTopBar") as Control
		if top_bar != null:
			top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var lbl := _find_first_label(top_bar)
			if lbl != null:
				lbl.text = "SHITTIM CHEST  //  Đi lại [WASD] • [E] Trò chuyện / Tương tác Arona & Plana • [ESC / F1] Rời đi"

	_spawn_walkable_npcs_and_stations(save_mgr_override)
	return true

func get_player_spawn_position() -> Vector3:
	if loaded_space_instance == null or not is_instance_valid(loaded_space_instance):
		return Vector3(0.0, 120.15, 3.4)
	var base: Vector3 = (loaded_space_instance as Node3D).global_position if loaded_space_instance.is_inside_tree() else (loaded_space_instance as Node3D).position
	var sp := loaded_space_instance.get_node_or_null("PlayerSpawn") as Marker3D
	if sp != null:
		return base + sp.position
	return base + Vector3(0.0, 0.15, 3.4)

func get_mascot_npc(mascot_id: String) -> Node:
	var cid: String = mascot_id.strip_edges().to_lower()
	if cid == "arona" and arona_npc != null and is_instance_valid(arona_npc):
		return arona_npc
	if cid == "plana" and plana_npc != null and is_instance_valid(plana_npc):
		return plana_npc
	return null

func exit_space() -> void:
	_disconnect_event_bus()
	_checkin_btn = null
	_arona_sel_btn = null
	_plana_sel_btn = null
	arona_npc = null
	plana_npc = null
	checkin_station = null
	exit_station = null
	_mascot_visuals.clear()
	_dragging_mascot = ""

	if not is_loaded and (loaded_space_instance == null or not is_instance_valid(loaded_space_instance)):
		loaded_space_instance = null
		is_loaded = false
		free_walk_mode = false
		return

	if loaded_space_instance != null and is_instance_valid(loaded_space_instance):
		if loaded_space_instance.is_inside_tree():
			if loaded_space_instance.get_parent() != null:
				loaded_space_instance.get_parent().remove_child(loaded_space_instance)
			loaded_space_instance.free()
		else:
			loaded_space_instance.free()

	loaded_space_instance = null
	is_loaded = false
	free_walk_mode = false
	gesture_receiver.reset()
	space_exited.emit()

func _exit_tree() -> void:
	_disconnect_event_bus()
	if is_loaded:
		exit_space()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_event_bus()
		if loaded_space_instance != null and is_instance_valid(loaded_space_instance):
			if loaded_space_instance.get_parent() != self:
				loaded_space_instance.free()
			loaded_space_instance = null

func _process(delta: float) -> void:
	if not is_loaded or loaded_space_instance == null or not is_instance_valid(loaded_space_instance):
		return
	if free_walk_mode:
		return
	var elapsed_sec: float = float(Time.get_ticks_msec()) * 0.001
	for mid in ["arona", "plana"]:
		var vis: Variant = _mascot_visuals.get(mid, null)
		if vis is Node3D and is_instance_valid(vis):
			var v3 := vis as Node3D
			var bt: float = maxf(0.0, float(_mascot_bounce_t.get(mid, 0.0)) - delta * 3.0)
			_mascot_bounce_t[mid] = bt
			var bob: float = sin(elapsed_sec * 2.2 + (1.2 if mid == "plana" else 0.0)) * 0.025
			var react_pop: float = sin(bt * PI) * 0.12 if bt > 0.0 else 0.0
			v3.position.y = bob + react_pop
			var s_pulse: float = 1.0 + sin(bt * PI) * 0.07 if bt > 0.0 else 1.0
			v3.scale = Vector3(s_pulse, s_pulse, s_pulse)

func _input(event: InputEvent) -> void:
	if not is_loaded or free_walk_mode or loaded_space_instance == null or not is_instance_valid(loaded_space_instance):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if get_viewport() != null and get_viewport().gui_get_hovered_control() != null:
					return
				var hit: Dictionary = _pick_mascot_at_screen_pos(mb.position)
				if not hit.is_empty():
					_dragging_mascot = str(hit.get("mascot_id", ""))
					_drag_hit_y = float(hit.get("hit_y", 1.0))
					_drag_accum = Vector2.ZERO
					_drag_triggered = false
			else:
				if not _dragging_mascot.is_empty() and not _drag_triggered:
					interact_with_mascot(_dragging_mascot, "POKE")
				_dragging_mascot = ""
	elif event is InputEventMouseMotion and not _dragging_mascot.is_empty():
		var mm := event as InputEventMouseMotion
		_drag_accum += mm.relative.abs()
		if _drag_accum.length() >= 34.0 and not _drag_triggered:
			_drag_triggered = true
			var gesture_kind: String = "HEADPAT" if _drag_hit_y >= 1.08 else "CHEEK_PINCH"
			interact_with_mascot(_dragging_mascot, gesture_kind)

func get_mascot_greeting(mascot_id: String, current_hour: float = 8.0) -> String:
	var key: String = mascot_id.to_lower()
	if not MASCOT_GREETINGS.has(key):
		return ""

	var greetings: Dictionary = MASCOT_GREETINGS[key]
	var bucket: String = _get_greeting_bucket(current_hour)
	return str(greetings.get(bucket, greetings["morning"]))

func interact_with_mascot(mascot_id: String, gesture_type: String) -> Dictionary:
	var normalized_id: String = mascot_id.to_lower()
	var canonical_gesture: String = _canonicalize_gesture(gesture_type)

	if not is_loaded or loaded_space_instance == null or not is_instance_valid(loaded_space_instance):
		return {
			"accepted": false,
			"mascot_id": mascot_id,
			"gesture_type": gesture_type,
			"reaction": "UNAVAILABLE"
		}

	if not SUPPORTED_MASCOTS.has(normalized_id) or not active_mascots.has(normalized_id):
		return {
			"accepted": false,
			"mascot_id": mascot_id,
			"gesture_type": gesture_type,
			"reaction": "UNAVAILABLE"
		}

	var mascot_table: Dictionary = MASCOT_REACTIONS.get(normalized_id, {})
	if not mascot_table.has(canonical_gesture):
		return {
			"accepted": false,
			"mascot_id": normalized_id,
			"gesture_type": gesture_type,
			"reaction": "UNAVAILABLE"
		}

	_record_gesture(canonical_gesture)
	_mascot_bounce_t[normalized_id] = 1.0
	if canonical_gesture == "HEADPAT":
		_play_sfx("headpat")
	elif canonical_gesture == "CHEEK_PINCH":
		_play_sfx("cheek_pinch")
	else:
		_play_sfx("ui_click")
	var reaction_text: String = str(mascot_table[canonical_gesture])
	_update_subtitle(reaction_text)
	mascot_interacted.emit(normalized_id, gesture_type, reaction_text)

	return {
		"accepted": true,
		"mascot_id": normalized_id,
		"gesture_type": gesture_type,
		"reaction": reaction_text
	}

func claim_daily_checkin(save_mgr_override: Node = null, day_cycle_override: Node = null) -> Dictionary:
	if not is_loaded:
		return {"ok": false, "error": "UNAVAILABLE"}
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr == null or not save_mgr.has_method(&"claim_daily_checkin"):
		return {"ok": false, "error": "NO_SAVE_MANAGER"}
	var dcm: Node = day_cycle_override if day_cycle_override != null else _get_day_cycle_manager()
	var res_var: Variant = save_mgr.call(&"claim_daily_checkin", dcm)
	var res: Dictionary = res_var if res_var is Dictionary else {"ok": false}
	if bool(res.get("ok", false)):
		_play_sfx("checkin")
		_mascot_bounce_t["arona"] = 1.0
		_mascot_bounce_t["plana"] = 1.0
		_update_subtitle("✦ Điểm danh Ngày %d thành công! Arona & Plana đã gửi +600 Credits, Linh kiện x2 & Bó hoa x1 cho Sensei!" % int(res.get("day", 1)))
	else:
		_update_subtitle("Sensei hôm nay đã nhận thưởng điểm danh rồi đó~ Mai nhớ quay lại nhé!")
	_refresh_checkin_button(save_mgr, dcm)
	daily_checkin_claimed.emit(res)
	return res

func select_mascot(mascot_id: String) -> void:
	var clean_id: String = mascot_id.to_lower()
	if not SUPPORTED_MASCOTS.has(clean_id):
		return
	selected_mascot_id = clean_id
	_refresh_mascot_toggle_styles()
	_update_subtitle(get_mascot_greeting(clean_id, _get_current_hour()))

func _spawn_walkable_npcs_and_stations(save_mgr_override: Node = null) -> void:
	if loaded_space_instance == null:
		return
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var mod_loader: Node = get_node_or_null("/root/ModLoader") if is_inside_tree() else null

	if arona_npc == null or not is_instance_valid(arona_npc):
		var a_npc := HubStudentNPCScript.new()
		a_npc.name = "AronaNPC"
		a_npc.position = Vector3(-1.6, 0.0, -0.5)
		a_npc.set_home_rotation(0.0)
		var b_lvl: int = int(save_mgr.call(&"get_student_bond_level", "arona")) if (save_mgr != null and save_mgr.has_method(&"get_student_bond_level")) else 1
		var sk: String = str(save_mgr.call(&"get_student_skin", "arona")) if (save_mgr != null and save_mgr.has_method(&"get_student_skin")) else "default"
		a_npc.setup_student("arona", b_lvl, sk, mod_loader)
		loaded_space_instance.add_child(a_npc)
		arona_npc = a_npc

	if plana_npc == null or not is_instance_valid(plana_npc):
		var p_npc := HubStudentNPCScript.new()
		p_npc.name = "PlanaNPC"
		p_npc.position = Vector3(1.6, 0.0, -0.5)
		p_npc.set_home_rotation(0.0)
		var b_lvl_p: int = int(save_mgr.call(&"get_student_bond_level", "plana")) if (save_mgr != null and save_mgr.has_method(&"get_student_bond_level")) else 1
		var sk_p: String = str(save_mgr.call(&"get_student_skin", "plana")) if (save_mgr != null and save_mgr.has_method(&"get_student_skin")) else "default"
		p_npc.setup_student("plana", b_lvl_p, sk_p, mod_loader)
		loaded_space_instance.add_child(p_npc)
		plana_npc = p_npc

	# Daily check-in podium between Arona & Plana
	if checkin_station == null or not is_instance_valid(checkin_station):
		var st_chk := HubStationInteractableScript.new()
		st_chk.name = "DailyCheckinStation"
		st_chk.station_type = "SHITTIM_CHECKIN"
		st_chk.interaction_prompt = "[E] Sổ Điểm danh Hằng ngày (+600 Credits)"
		st_chk.position = Vector3(0.0, 0.0, -1.6)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.1, 1.5, 0.9)
		col.shape = box
		col.position = Vector3(0.0, 0.75, 0.0)
		st_chk.add_child(col)
		var podium := MeshInstance3D.new()
		var pmesh := BoxMesh.new()
		pmesh.size = Vector3(0.75, 0.95, 0.52)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.18, 0.68, 0.96)
		pmat.emission_enabled = true
		pmat.emission = Color(0.16, 0.76, 1.0)
		pmat.emission_energy_multiplier = 0.65
		pmesh.material = pmat
		podium.mesh = pmesh
		podium.position = Vector3(0.0, 0.475, 0.0)
		st_chk.add_child(podium)
		loaded_space_instance.add_child(st_chk)
		checkin_station = st_chk

	# Return portal to Schale Building at back of classroom
	if exit_station == null or not is_instance_valid(exit_station):
		var st_exit := HubStationInteractableScript.new()
		st_exit.name = "ShittimExitStation"
		st_exit.station_type = "SHITTIM_EXIT"
		st_exit.interaction_prompt = "[E] Cổng quay về Tòa nhà Schale"
		st_exit.position = Vector3(0.0, 0.0, 4.4)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.2, 2.4, 1.0)
		col.shape = box
		col.position = Vector3(0.0, 1.2, 0.0)
		st_exit.add_child(col)
		var gate := MeshInstance3D.new()
		var gmesh := BoxMesh.new()
		gmesh.size = Vector3(1.8, 2.2, 0.14)
		var gmat := StandardMaterial3D.new()
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.albedo_color = Color(0.18, 0.78, 1.0, 0.55)
		gmat.emission_enabled = true
		gmat.emission = Color(0.22, 0.85, 1.0)
		gmat.emission_energy_multiplier = 1.1
		gmesh.material = gmat
		gate.mesh = gmesh
		gate.position = Vector3(0.0, 1.1, 0.0)
		st_exit.add_child(gate)
		loaded_space_instance.add_child(st_exit)
		exit_station = st_exit

func _find_first_label(node: Node) -> Label:
	if node is Label:
		return node as Label
	for ch in node.get_children():
		var found := _find_first_label(ch)
		if found != null:
			return found
	return null

func _spawn_mascot_visuals() -> void:
	if loaded_space_instance == null:
		return
	var specs: Dictionary = {
		"arona": {
			"anchor": "AronaAnchor",
			"glb": "Arona.glb",
			"hair": Color(0.28, 0.72, 0.98),
			"outfit": Color(0.92, 0.96, 1.0),
			"skirt": Color(0.18, 0.52, 0.88),
			"halo": Color(0.25, 0.86, 1.0),
		},
		"plana": {
			"anchor": "PlanaAnchor",
			"glb": "Plana.glb",
			"hair": Color(0.86, 0.84, 0.94),
			"outfit": Color(0.16, 0.18, 0.28),
			"skirt": Color(0.32, 0.24, 0.42),
			"halo": Color(0.95, 0.48, 0.72),
		},
	}
	for mid in specs:
		var info: Dictionary = specs[mid]
		var anchor := loaded_space_instance.get_node_or_null(str(info["anchor"])) as Node3D
		if anchor == null:
			continue
		var vis := Node3D.new()
		vis.name = "MascotVisual"
		var glb_inst: Node3D = null
		if not ModelAssetLoaderScript.simulate_clean_repo:
			glb_inst = ModelAssetLoaderScript.instantiate_by_filename(str(info["glb"]), true)
		if glb_inst != null:
			vis.add_child(glb_inst)
		else:
			_build_mascot_proxy(vis, info)
		anchor.add_child(vis)
		_mascot_visuals[mid] = vis

func _build_mascot_proxy(parent: Node3D, info: Dictionary) -> void:
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(1.0, 0.90, 0.84)
	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = info["hair"]
	var outfit_mat := StandardMaterial3D.new()
	outfit_mat.albedo_color = info["outfit"]
	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.albedo_color = info["skirt"]
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = info["halo"]
	halo_mat.emission_enabled = true
	halo_mat.emission = info["halo"]
	halo_mat.emission_energy_multiplier = 1.4

	var torso := MeshInstance3D.new()
	var t_mesh := CylinderMesh.new()
	t_mesh.top_radius = 0.12
	t_mesh.bottom_radius = 0.18
	t_mesh.height = 0.56
	t_mesh.material = outfit_mat
	torso.mesh = t_mesh
	torso.position = Vector3(0.0, 0.56, 0.0)
	parent.add_child(torso)

	var skirt := MeshInstance3D.new()
	var s_mesh := CylinderMesh.new()
	s_mesh.top_radius = 0.16
	s_mesh.bottom_radius = 0.28
	s_mesh.height = 0.28
	s_mesh.material = skirt_mat
	skirt.mesh = s_mesh
	skirt.position = Vector3(0.0, 0.34, 0.0)
	parent.add_child(skirt)

	var head := MeshInstance3D.new()
	var h_mesh := SphereMesh.new()
	h_mesh.radius = 0.22
	h_mesh.height = 0.42
	h_mesh.material = skin_mat
	head.mesh = h_mesh
	head.position = Vector3(0.0, 1.04, 0.0)
	parent.add_child(head)

	var hair := MeshInstance3D.new()
	var hr_mesh := SphereMesh.new()
	hr_mesh.radius = 0.24
	hr_mesh.height = 0.42
	hr_mesh.material = hair_mat
	hair.mesh = hr_mesh
	hair.position = Vector3(0.0, 1.08, -0.04)
	parent.add_child(hair)

	var halo := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.16
	torus.outer_radius = 0.22
	torus.material = halo_mat
	halo.mesh = torus
	halo.position = Vector3(0.0, 1.44, -0.02)
	halo.rotation.x = deg_to_rad(14.0)
	parent.add_child(halo)

func _build_space_controls() -> void:
	if loaded_space_instance == null:
		return
	var overlay := loaded_space_instance.get_node_or_null("DialogueOverlay") as CanvasLayer
	if overlay == null:
		return

	var backdrop := overlay.get_node_or_null("SubtitleBackdrop") as Panel
	if backdrop != null:
		backdrop.theme = SchaleTheme
		backdrop.theme_type_variation = &"SchaleDarkPanel"

	var top_panel := PanelContainer.new()
	top_panel.name = "ShittimTopBar"
	top_panel.theme = SchaleTheme
	top_panel.theme_type_variation = &"SchaleDarkPanel"
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 270.0
	top_panel.offset_top = 14.0
	top_panel.offset_right = -215.0
	top_panel.offset_bottom = 68.0
	overlay.add_child(top_panel)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_panel.add_child(top_row)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.theme_type_variation = &"SchaleLightLabel"
	title.text = "SHITTIM CHEST  //  LỚP HỌC BẦU TRỜI XANH (ARONA & PLANA)"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top_row.add_child(title)

	_checkin_btn = Button.new()
	_checkin_btn.name = "DailyCheckinButton"
	_checkin_btn.custom_minimum_size = Vector2(210.0, 34.0)
	_checkin_btn.theme_type_variation = &"SchaleAccentButton"
	_checkin_btn.text = "✦ Điểm danh (+600 Cr)"
	_checkin_btn.pressed.connect(func() -> void: claim_daily_checkin(), CONNECT_DEFERRED)
	top_row.add_child(_checkin_btn)

	var exit_btn := Button.new()
	exit_btn.name = "ExitSpaceButton"
	exit_btn.custom_minimum_size = Vector2(106.0, 34.0)
	exit_btn.text = "[F1] Thoát"
	exit_btn.pressed.connect(func() -> void: exit_space(), CONNECT_DEFERRED)
	top_row.add_child(exit_btn)

	var actions_panel := PanelContainer.new()
	actions_panel.name = "ShittimActionsBar"
	actions_panel.theme = SchaleTheme
	actions_panel.theme_type_variation = &"SchaleDarkPanel"
	actions_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	actions_panel.offset_left = 36.0
	actions_panel.offset_top = -186.0
	actions_panel.offset_right = -36.0
	actions_panel.offset_bottom = -140.0
	overlay.add_child(actions_panel)

	var a_row := HBoxContainer.new()
	a_row.alignment = BoxContainer.ALIGNMENT_CENTER
	a_row.add_theme_constant_override("separation", 8)
	actions_panel.add_child(a_row)

	_arona_sel_btn = Button.new()
	_arona_sel_btn.name = "SelectAronaButton"
	_arona_sel_btn.text = "Arona"
	_arona_sel_btn.pressed.connect(func() -> void: select_mascot("arona"), CONNECT_DEFERRED)
	a_row.add_child(_arona_sel_btn)

	_plana_sel_btn = Button.new()
	_plana_sel_btn.name = "SelectPlanaButton"
	_plana_sel_btn.text = "Plana"
	_plana_sel_btn.pressed.connect(func() -> void: select_mascot("plana"), CONNECT_DEFERRED)
	a_row.add_child(_plana_sel_btn)

	var gestures: Array[Array] = [
		["HEADPAT", "✋ Xoa đầu"],
		["CHEEK_PINCH", "🤏 Véo má"],
		["POKE", "👆 Chọc nhẹ"],
		["CHAT", "💬 Trò chuyện"],
	]
	for g in gestures:
		var g_id: String = str(g[0])
		var g_lbl: String = str(g[1])
		var gbtn := Button.new()
		gbtn.name = "GestureBtn_%s" % g_id
		gbtn.theme_type_variation = &"SchaleAccentButton"
		gbtn.text = g_lbl
		gbtn.pressed.connect(func() -> void: interact_with_mascot(selected_mascot_id, g_id), CONNECT_DEFERRED)
		a_row.add_child(gbtn)

	_refresh_mascot_toggle_styles()
	_refresh_checkin_button(null, null)

func _refresh_mascot_toggle_styles() -> void:
	if _arona_sel_btn != null and is_instance_valid(_arona_sel_btn):
		_arona_sel_btn.theme_type_variation = &"SchaleAccentButton" if selected_mascot_id == "arona" else &""
	if _plana_sel_btn != null and is_instance_valid(_plana_sel_btn):
		_plana_sel_btn.theme_type_variation = &"SchaleAccentButton" if selected_mascot_id == "plana" else &""

func _refresh_checkin_button(save_override: Node, dcm_override: Node) -> void:
	if _checkin_btn == null or not is_instance_valid(_checkin_btn):
		return
	var save_mgr: Node = save_override if save_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var dcm: Node = dcm_override if dcm_override != null else _get_day_cycle_manager()
	var day_now: int = int(dcm.get(&"current_day")) if (dcm != null and &"current_day" in dcm) else 1
	var claimed_day: int = int(save_mgr.get(&"claimed_daily_checkin_day")) if (save_mgr != null and &"claimed_daily_checkin_day" in save_mgr) else 0
	var already: bool = (claimed_day == day_now)
	_checkin_btn.disabled = already
	_checkin_btn.text = "✓ Đã Điểm danh Hôm nay" if already else "✦ Điểm danh (+600 Cr)"

func _pick_mascot_at_screen_pos(screen_pos: Vector2) -> Dictionary:
	if loaded_space_instance == null:
		return {}
	var cam := loaded_space_instance.get_node_or_null("VirtualCamera") as Camera3D
	if cam == null:
		return {}
	var ray_orig: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos).normalized()
	var best_id: String = ""
	var best_dist: float = 999.0
	var best_y: float = 1.0
	for mid in ["arona", "plana"]:
		var anchor_name: String = "AronaAnchor" if mid == "arona" else "PlanaAnchor"
		var anchor := loaded_space_instance.get_node_or_null(anchor_name) as Node3D
		if anchor == null:
			continue
		var center: Vector3 = anchor.position + Vector3(0.0, 0.85, 0.0)
		var to_c: Vector3 = center - ray_orig
		var proj: float = maxf(0.0, to_c.dot(ray_dir))
		var closest: Vector3 = ray_orig + ray_dir * proj
		if closest.distance_to(center) <= 0.62 and proj < best_dist:
			best_dist = proj
			best_id = mid
			best_y = closest.y
	if best_id.is_empty():
		return {}
	return {"mascot_id": best_id, "hit_y": best_y}

func _canonicalize_gesture(gesture_type: String) -> String:
	var upper: String = gesture_type.to_upper()
	if upper == "CHEETH_PINCH":
		return "CHEEK_PINCH"
	return upper

func _record_gesture(canonical_gesture: String) -> void:
	match canonical_gesture:
		"HEADPAT":
			gesture_receiver.register_headpat_stroke(Vector2(45.0, 0.0))
			gesture_receiver.register_headpat_stroke(Vector2(-45.0, 0.0))
		"CHEEK_PINCH", "POKE":
			gesture_receiver.register_cheek_pinch(Vector2(24.0, 12.0))

func _get_greeting_bucket(current_hour: float) -> String:
	if current_hour >= 2.0 and current_hour < 3.0:
		return "curfew"
	if current_hour >= 3.0 and current_hour < 7.0:
		return "late"
	if current_hour >= 7.0 and current_hour < 12.0:
		return "morning"
	if current_hour >= 12.0 and current_hour < 18.0:
		return "afternoon"
	return "evening"

func _get_current_hour() -> float:
	var dcm: Node = _get_day_cycle_manager()
	if dcm != null and dcm.get("current_hour") != null:
		return float(dcm.current_hour)
	return 8.0

func _get_day_cycle_manager() -> Node:
	if day_cycle_manager != null:
		return day_cycle_manager
	if is_inside_tree():
		return get_node_or_null("/root/DayCycleManager")
	var loop := Engine.get_main_loop() as SceneTree
	if loop and loop.root:
		return loop.root.get_node_or_null("DayCycleManager")
	return null

func _get_event_bus() -> Node:
	if event_bus != null:
		return event_bus
	if is_inside_tree():
		return get_node_or_null("/root/EventBus")
	var loop := Engine.get_main_loop() as SceneTree
	if loop and loop.root:
		return loop.root.get_node_or_null("EventBus")
	return null

func _connect_event_bus() -> void:
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal("day_advanced"):
		var cb := Callable(self, "_on_day_advanced")
		if not bus.day_advanced.is_connected(cb):
			bus.day_advanced.connect(cb)

func _disconnect_event_bus() -> void:
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal("day_advanced"):
		var cb := Callable(self, "_on_day_advanced")
		if bus.day_advanced.is_connected(cb):
			bus.day_advanced.disconnect(cb)

func _on_day_advanced(_new_day: int, _fatigue_penalty: bool) -> void:
	if is_loaded:
		_update_subtitle(get_mascot_greeting("arona", _get_current_hour()))
		_refresh_checkin_button(null, null)

func _update_subtitle(text: String) -> void:
	if loaded_space_instance == null or not is_instance_valid(loaded_space_instance):
		return
	var label := loaded_space_instance.get_node_or_null("DialogueOverlay/SubtitleLabel") as Label
	if label != null:
		label.text = text

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)
