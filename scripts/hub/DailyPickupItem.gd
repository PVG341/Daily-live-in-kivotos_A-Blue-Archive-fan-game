# scripts/hub/DailyPickupItem.gd
class_name DailyPickupItem
extends InteractableBase

const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")

signal pickup_collected(pickup_id: String, item_id: String, quantity: int)

@export var pickup_id: String = "abydos_scrap_1"
@export var item_id: String = "wood"
@export var item_display_name: String = "Vật tư Sa mạc"
@export var quantity: int = 1
@export var accent_color: Color = Color(0.98, 0.78, 0.25, 1.0)

var _visual_mesh: MeshInstance3D = null
var _beacon_mesh: MeshInstance3D = null
var _event_bus_connected: bool = false

func _ready() -> void:
	_ensure_collision()
	_ensure_visuals()
	_connect_day_signal()
	refresh_pickup_state()

func _exit_tree() -> void:
	_disconnect_day_signal()

func _ensure_collision() -> void:
	for ch in get_children():
		if ch is CollisionShape3D:
			return
	var col := CollisionShape3D.new()
	col.name = "PickupCollision"
	var shp := SphereShape3D.new()
	shp.radius = 1.05
	col.shape = shp
	col.position = Vector3(0.0, 0.35, 0.0)
	add_child(col)

func _ensure_visuals() -> void:
	_visual_mesh = find_child("CrateMesh", true, false) as MeshInstance3D
	if _visual_mesh == null:
		_visual_mesh = MeshInstance3D.new()
		_visual_mesh.name = "CrateMesh"
		var bmesh := BoxMesh.new()
		bmesh.size = Vector3(0.56, 0.44, 0.56)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = accent_color
		mat.emission_enabled = true
		mat.emission = accent_color * 0.45
		mat.emission_energy_multiplier = 0.85
		bmesh.material = mat
		_visual_mesh.mesh = bmesh
		_visual_mesh.position = Vector3(0.0, 0.26, 0.0)
		add_child(_visual_mesh)

	_beacon_mesh = find_child("BeaconRing", true, false) as MeshInstance3D
	if _beacon_mesh == null:
		_beacon_mesh = MeshInstance3D.new()
		_beacon_mesh.name = "BeaconRing"
		var tmesh := TorusMesh.new()
		tmesh.inner_radius = 0.44
		tmesh.outer_radius = 0.54
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = accent_color
		bmat.emission_enabled = true
		bmat.emission = accent_color
		bmat.emission_energy_multiplier = 1.25
		tmesh.material = bmat
		_beacon_mesh.mesh = tmesh
		_beacon_mesh.position = Vector3(0.0, 0.08, 0.0)
		add_child(_beacon_mesh)

func _connect_day_signal() -> void:
	if _event_bus_connected or not is_inside_tree():
		return
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"day_advanced"):
		if not bus.is_connected(&"day_advanced", _on_day_advanced):
			bus.connect(&"day_advanced", _on_day_advanced)
		_event_bus_connected = true

func _disconnect_day_signal() -> void:
	if not _event_bus_connected or not is_inside_tree():
		return
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and is_instance_valid(bus) and bus.has_signal(&"day_advanced"):
		if bus.is_connected(&"day_advanced", _on_day_advanced):
			bus.disconnect(&"day_advanced", _on_day_advanced)
	_event_bus_connected = false

func _on_day_advanced(_new_day: int, _fatigue_penalty: bool) -> void:
	refresh_pickup_state()

func _resolve_day(dcm_override: Node = null) -> int:
	var dcm: Node = dcm_override if dcm_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	if dcm != null and &"current_day" in dcm:
		return maxi(1, int(dcm.get(&"current_day")))
	return 1

func refresh_pickup_state(save_mgr_override: Node = null, dcm_override: Node = null) -> void:
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var cur_day: int = _resolve_day(dcm_override)
	var collected: bool = false
	if save_mgr != null and save_mgr.has_method(&"is_daily_pickup_collected"):
		collected = bool(save_mgr.call(&"is_daily_pickup_collected", pickup_id, cur_day))
	visible = not collected
	monitoring = not collected
	monitorable = not collected
	interaction_prompt = "" if collected else ("[E] Nhặt %s (+%d)" % [item_display_name, maxi(1, quantity)])

func interact(_interactor: Node = null) -> void:
	collect_pickup()

func collect_pickup(save_mgr_override: Node = null, dcm_override: Node = null) -> Dictionary:
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr == null:
		return {"ok": false, "error": "NO_SAVE_MANAGER"}
	var cur_day: int = _resolve_day(dcm_override)
	if save_mgr.has_method(&"is_daily_pickup_collected") and bool(save_mgr.call(&"is_daily_pickup_collected", pickup_id, cur_day)):
		refresh_pickup_state(save_mgr, dcm_override)
		return {"ok": false, "error": "ALREADY_COLLECTED"}
	var qty: int = maxi(1, quantity)
	if save_mgr.has_method(&"mark_daily_pickup_collected"):
		save_mgr.call(&"mark_daily_pickup_collected", pickup_id, cur_day)
	if save_mgr.has_method(&"add_inventory_item"):
		save_mgr.call(&"add_inventory_item", item_id, qty)
	var quest_svc := ZoneQuestServiceScript.new()
	quest_svc.record_event("COLLECT_PICKUP", pickup_id, 1, {
		"save_manager": save_mgr,
		"day_cycle": dcm_override,
	})
	refresh_pickup_state(save_mgr, dcm_override)
	pickup_collected.emit(pickup_id, item_id, qty)
	if is_inside_tree() and get_tree() != null and get_tree().current_scene != null:
		var hud := get_tree().current_scene.find_child("HUD", true, false)
		if hud != null and hud.has_method(&"show_notification"):
			hud.call(&"show_notification", "✦ Nhặt được +%d %s!" % [qty, item_display_name], 2.5)
	return {"ok": true, "pickup_id": pickup_id, "item_id": item_id, "quantity": qty}
