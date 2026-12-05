# scripts/hub/DoorPortal.gd
class_name DoorPortal
extends InteractableBase

signal portal_rejected(reason: String, target_zone_id: String)

const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")

@export var target_scene_path: String = ""
@export var target_zone_id: String = ""
@export var spawn_point_id: String = "default"
@export var travel_hours_override: float = -1.0

var zone_transition_manager: Node = null
var hub_controller: Node = null
var mod_loader: Node = null

func _init() -> void:
	interaction_prompt = "[E] Enter"

func get_interaction_type() -> String:
	return "DOOR"

func interact() -> void:
	activate_portal()

func activate_portal(mod_loader_override: Node = null) -> bool:
	var clean_zid: String = target_zone_id.strip_edges().to_lower()
	if not clean_zid.is_empty():
		var ml: Node = _resolve_mod_loader(mod_loader_override)
		var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(clean_zid, ml)
		var scene_p: String = str(zdef.get("scene_path", "")).strip_edges()
		if zdef.is_empty() or not bool(zdef.get("unlocked", false)) or scene_p.is_empty() or not ResourceLoader.exists(scene_p):
			var hub_reject: Node = _resolve_hub_controller()
			if hub_reject != null and hub_reject.has_method(&"show_portal_notice"):
				hub_reject.call(&"show_portal_notice", "🔒 Khu vực này chưa mở khóa.")
			portal_rejected.emit("ZONE_LOCKED_OR_INVALID", clean_zid)
			return false
		var resolved_spawn: String = spawn_point_id.strip_edges()
		if resolved_spawn.is_empty():
			resolved_spawn = WorldMapCatalogScript.get_default_spawn_for_zone(clean_zid, ml)
		var hub: Node = _resolve_hub_controller()
		if hub != null and hub.has_method(&"perform_zone_portal_transition"):
			return bool(hub.call(&"perform_zone_portal_transition", clean_zid, resolved_spawn, travel_hours_override, ml))
		var ztm_zone := _get_zone_transition_manager()
		if ztm_zone != null and ztm_zone.has_method(&"transition_to"):
			return bool(ztm_zone.call(&"transition_to", scene_p, resolved_spawn, str(zdef.get("title", ""))))
		return false

	if target_scene_path.is_empty():
		return false
	var ztm := _get_zone_transition_manager()
	if ztm != null and ztm.has_method(&"transition_to"):
		return bool(ztm.call(&"transition_to", target_scene_path, spawn_point_id))
	return false

func _resolve_hub_controller() -> Node:
	if hub_controller != null and typeof(hub_controller) == TYPE_OBJECT and is_instance_valid(hub_controller):
		return hub_controller
	var p: Node = get_parent()
	while p != null:
		if p.has_method(&"perform_zone_portal_transition"):
			return p
		p = p.get_parent()
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.current_scene != null and tree.current_scene.has_method(&"perform_zone_portal_transition"):
			return tree.current_scene
	return null

func _resolve_mod_loader(explicit_ml: Node = null) -> Node:
	if explicit_ml != null and typeof(explicit_ml) == TYPE_OBJECT and is_instance_valid(explicit_ml):
		return explicit_ml
	if mod_loader != null and typeof(mod_loader) == TYPE_OBJECT and is_instance_valid(mod_loader):
		return mod_loader
	if is_inside_tree():
		return get_node_or_null("/root/ModLoader")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null

func _get_zone_transition_manager() -> Node:
	if zone_transition_manager != null and typeof(zone_transition_manager) == TYPE_OBJECT and is_instance_valid(zone_transition_manager):
		return zone_transition_manager
	if is_inside_tree():
		return get_node_or_null("/root/ZoneTransitionManager")
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ZoneTransitionManager")
	return null
