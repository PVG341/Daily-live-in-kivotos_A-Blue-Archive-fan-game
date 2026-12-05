# scripts/hub/ZoneTransitionManager.gd
extends Node

signal transition_started(target_scene_path: String, spawn_point_id: String)
signal transition_completed(target_scene_path: String, spawn_point_id: String)

const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const LoadingScreenScene := preload("res://scenes/hub/loading_screen.tscn")

var _active_loading_overlay: CanvasLayer = null

var current_scene_path: String = ""
var pending_spawn_point_id: String = ""
var pending_combat_config: Dictionary = {}
var active_camera_mode: int = -1
var spawn_points: Dictionary = {}
var loading_tips: Array[String] = [
	"Schale Tip: Visit students around Kivotos between commissions to deepen your bond rank.",
	"Schale Tip: Manage your AP wisely—staying awake past 3:00 AM triggers forced sleep and reduces next-day AP.",
	"Schale Tip: Press [V] at any time in the Hub to toggle between Third-Person and First-Person view.",
	"Schale Tip: Check the Abydos desert and Trinity courtyard for hidden pickable supplies and gifts."
]

func register_spawn_point(id: String, position: Vector3) -> void:
	if id.is_empty():
		return
	spawn_points[id] = position

func get_spawn_position(id: String) -> Vector3:
	if spawn_points.has(id):
		return spawn_points[id] as Vector3
	return Vector3.ZERO

func clear_spawn_points() -> void:
	spawn_points.clear()

func set_pending_combat_config(config: Dictionary) -> void:
	pending_combat_config = config.duplicate(true)

func consume_pending_combat_config() -> Dictionary:
	var copy: Dictionary = pending_combat_config.duplicate(true)
	pending_combat_config.clear()
	return copy

func get_random_tip() -> String:
	if loading_tips.is_empty():
		return ""
	return loading_tips[randi() % loading_tips.size()]

func consume_pending_spawn_point_id() -> String:
	var val: String = pending_spawn_point_id
	pending_spawn_point_id = ""
	return val

func transition_to(scene_path: String, spawn_id: String = "default", zone_title: String = "") -> bool:
	if scene_path.is_empty():
		return false
	current_scene_path = scene_path
	pending_spawn_point_id = spawn_id
	transition_started.emit(scene_path, spawn_id)
	var use_overlay: bool = (DisplayServer.get_name() != "headless" and is_inside_tree() and LoadingScreenScene != null)
	if use_overlay:
		_show_loading_overlay(scene_path, zone_title)
	if is_inside_tree() and ResourceLoader.exists(scene_path):
		var tree := get_tree()
		if tree != null:
			tree.change_scene_to_file(scene_path)
	if use_overlay:
		_fade_out_loading_overlay()
	transition_completed.emit(scene_path, spawn_id)
	return true

func _show_loading_overlay(scene_path: String, custom_title: String) -> void:
	_cleanup_loading_overlay()
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var inst := LoadingScreenScene.instantiate() as CanvasLayer
	if inst == null:
		return
	_active_loading_overlay = inst
	tree.root.add_child(inst)
	var title_text: String = custom_title.strip_edges()
	if title_text.is_empty():
		var zid: String = WorldMapCatalogScript.get_zone_id_for_scene(scene_path)
		if not zid.is_empty():
			var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(zid)
			title_text = str(zdef.get("title", "Đang tải khu vực..."))
		else:
			title_text = "Đang chuyển khu vực..."
	var title_lbl := inst.find_child("ZoneTitleLabel", true, false) as Label
	if title_lbl != null:
		title_lbl.text = title_text
	var tip_lbl := inst.find_child("TipLabel", true, false) as Label
	if tip_lbl != null:
		var tip: String = get_random_tip()
		if not tip.is_empty():
			tip_lbl.text = "✦ %s" % tip
	var bar := inst.find_child("LoadingBar", true, false) as ProgressBar
	if bar != null:
		bar.value = 60.0
	var bg := inst.find_child("Background", true, false) as CanvasItem
	if bg != null:
		bg.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _fade_out_loading_overlay() -> void:
	if _active_loading_overlay == null or not is_instance_valid(_active_loading_overlay):
		return
	var overlay: CanvasLayer = _active_loading_overlay
	var bar := overlay.find_child("LoadingBar", true, false) as ProgressBar
	if bar != null:
		bar.value = 100.0
	var bg := overlay.find_child("Background", true, false) as CanvasItem
	if bg != null and is_inside_tree():
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(0.18)
		tw.tween_property(bg, "modulate:a", 0.0, 0.35)
		tw.tween_callback(_cleanup_overlay_ref.bind(overlay))
	else:
		_cleanup_overlay_ref(overlay)

func _cleanup_overlay_ref(overlay: CanvasLayer) -> void:
	if overlay != null and is_instance_valid(overlay):
		if overlay.get_parent() != null:
			overlay.get_parent().remove_child(overlay)
		overlay.queue_free()
	if _active_loading_overlay == overlay:
		_active_loading_overlay = null

func _cleanup_loading_overlay() -> void:
	if _active_loading_overlay != null and is_instance_valid(_active_loading_overlay):
		if _active_loading_overlay.get_parent() != null:
			_active_loading_overlay.get_parent().remove_child(_active_loading_overlay)
		_active_loading_overlay.queue_free()
	_active_loading_overlay = null
