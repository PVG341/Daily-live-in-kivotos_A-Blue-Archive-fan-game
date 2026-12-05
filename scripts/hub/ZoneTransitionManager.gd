# scripts/hub/ZoneTransitionManager.gd
extends Node

enum TransitionState {
	IDLE,
	LOADING_ASYNC,
	SWAPPING,
	FADING_OUT,
}

signal transition_started(target_scene_path: String, spawn_point_id: String)
signal transition_progress(target_scene_path: String, progress_ratio: float)
signal transition_completed(target_scene_path: String, spawn_point_id: String)
signal transition_failed(target_scene_path: String, reason: String)

const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")
const LoadingScreenScene := preload("res://scenes/hub/loading_screen.tscn")

var _active_loading_overlay: CanvasLayer = null
var _fade_tween: Tween = null
var _loading_scene_path: String = ""
var _loading_spawn_id: String = ""
var _loading_zone_title: String = ""
var _progress_buf: Array = [0.0]
var _displayed_progress: float = 0.0

var transition_state: TransitionState = TransitionState.IDLE
var is_transitioning: bool = false
var force_sync_transition: bool = false
var async_fade_hold: float = 0.14
var async_fade_duration: float = 0.28

var current_scene_path: String = ""
var pending_spawn_point_id: String = ""
var pending_combat_config: Dictionary = {}
var active_camera_mode: int = -1
var spawn_points: Dictionary = {}
var spawn_yaws: Dictionary = {}
var loading_tips: Array[String] = [
	"Schale Tip: Visit students around Kivotos between commissions to deepen your bond rank.",
	"Schale Tip: Manage your AP wisely—staying awake past 3:00 AM triggers forced sleep and reduces next-day AP.",
	"Schale Tip: Press [V] at any time in the Hub to toggle between Third-Person and First-Person view.",
	"Schale Tip: Check the Abydos desert and Trinity courtyard for hidden pickable supplies and gifts."
]

func _init() -> void:
	force_sync_transition = (DisplayServer.get_name() == "headless")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _exit_tree() -> void:
	_cleanup_transition_resources()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_cleanup_transition_resources()

func _process(delta: float) -> void:
	if transition_state != TransitionState.LOADING_ASYNC or _loading_scene_path.is_empty():
		return
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(_loading_scene_path, _progress_buf)
	match status:
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var raw_ratio: float = clampf(float(_progress_buf[0]), 0.0, 1.0) if not _progress_buf.is_empty() else 0.0
			var target_pct: float = raw_ratio * 90.0
			_displayed_progress = maxf(_displayed_progress, lerpf(_displayed_progress, target_pct, clampf(delta * 14.0, 0.25, 1.0)))
			_set_overlay_progress(_displayed_progress)
			transition_progress.emit(_loading_scene_path, clampf(raw_ratio, 0.0, 0.99))
		ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(_loading_scene_path) as PackedScene
			if packed == null:
				_abort_transition("NULL_PACKED_SCENE")
				return
			transition_state = TransitionState.SWAPPING
			_displayed_progress = 100.0
			_set_overlay_progress(100.0)
			transition_progress.emit(_loading_scene_path, 1.0)
			var tree := get_tree() if is_inside_tree() else null
			if tree == null:
				_abort_transition("NO_SCENE_TREE")
				return
			var swap_err: Error = tree.change_scene_to_packed(packed)
			if swap_err != OK:
				_abort_transition("SCENE_SWAP_FAILED")
				return
			var finished_path: String = _loading_scene_path
			var finished_spawn: String = _loading_spawn_id
			_loading_scene_path = ""
			_loading_spawn_id = ""
			_loading_zone_title = ""
			transition_state = TransitionState.FADING_OUT
			_fade_out_loading_overlay(finished_path, finished_spawn)
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_abort_transition("THREAD_LOAD_FAILED")

func register_spawn_point(id: String, position: Vector3) -> void:
	if id.is_empty():
		return
	spawn_points[id] = position

func register_spawn_transform(id: String, position: Vector3, yaw: float = 0.0) -> void:
	if id.is_empty():
		return
	spawn_points[id] = position
	spawn_yaws[id] = yaw

func get_spawn_position(id: String) -> Vector3:
	if spawn_points.has(id):
		return spawn_points[id] as Vector3
	return Vector3.ZERO

func has_spawn_yaw(id: String) -> bool:
	return spawn_yaws.has(id)

func get_spawn_yaw(id: String) -> float:
	if spawn_yaws.has(id):
		return float(spawn_yaws[id])
	return 0.0

func clear_spawn_points() -> void:
	spawn_points.clear()
	spawn_yaws.clear()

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
	if is_transitioning:
		return false
	if not ResourceLoader.exists(scene_path):
		transition_failed.emit(scene_path, "SCENE_NOT_FOUND")
		return false

	if force_sync_transition or not is_inside_tree():
		current_scene_path = scene_path
		pending_spawn_point_id = spawn_id
		transition_started.emit(scene_path, spawn_id)
		var use_sync_overlay: bool = (DisplayServer.get_name() != "headless" and is_inside_tree() and LoadingScreenScene != null)
		if use_sync_overlay:
			_show_loading_overlay(scene_path, zone_title, 60.0)
		if is_inside_tree():
			var tree := get_tree()
			if tree != null:
				tree.change_scene_to_file(scene_path)
		if use_sync_overlay:
			_fade_out_loading_overlay(scene_path, spawn_id, false)
		transition_completed.emit(scene_path, spawn_id)
		return true

	transition_state = TransitionState.LOADING_ASYNC
	is_transitioning = true
	_loading_scene_path = scene_path
	_loading_spawn_id = spawn_id
	_loading_zone_title = zone_title
	_progress_buf = [0.0]
	_displayed_progress = 0.0

	current_scene_path = scene_path
	pending_spawn_point_id = spawn_id
	transition_started.emit(scene_path, spawn_id)
	_show_loading_overlay(scene_path, zone_title, 0.0)

	var req_err: Error = ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)
	if req_err != OK:
		_abort_transition("THREAD_REQUEST_FAILED")
		return false
	return true

func _show_loading_overlay(scene_path: String, custom_title: String, initial_progress: float = 0.0) -> void:
	_kill_fade_tween()
	_cleanup_loading_overlay()
	if not is_inside_tree() or LoadingScreenScene == null:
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
		var mod_loader: Node = tree.root.get_node_or_null("ModLoader")
		var zid: String = WorldMapCatalogScript.get_zone_id_for_scene(scene_path, mod_loader)
		if not zid.is_empty():
			var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(zid, mod_loader)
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
		bar.value = clampf(initial_progress, 0.0, 100.0)
	var bg := inst.find_child("Background", true, false) as Control
	if bg != null:
		bg.mouse_filter = Control.MOUSE_FILTER_STOP
		bg.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _set_overlay_progress(value_pct: float) -> void:
	if _active_loading_overlay == null or typeof(_active_loading_overlay) != TYPE_OBJECT or not is_instance_valid(_active_loading_overlay):
		return
	var bar := _active_loading_overlay.find_child("LoadingBar", true, false) as ProgressBar
	if bar != null:
		bar.value = clampf(value_pct, 0.0, 100.0)

func _fade_out_loading_overlay(finished_path: String = "", finished_spawn: String = "", complete_async: bool = true) -> void:
	if _active_loading_overlay == null or typeof(_active_loading_overlay) != TYPE_OBJECT or not is_instance_valid(_active_loading_overlay):
		if complete_async:
			_finish_async_transition(null, finished_path, finished_spawn)
		return
	var overlay: CanvasLayer = _active_loading_overlay
	var bar := overlay.find_child("LoadingBar", true, false) as ProgressBar
	if bar != null:
		bar.value = 100.0
	var bg := overlay.find_child("Background", true, false) as Control
	if bg != null:
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bg != null and is_inside_tree() and (async_fade_hold > 0.0 or async_fade_duration > 0.0):
		_kill_fade_tween()
		_fade_tween = create_tween()
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		if async_fade_hold > 0.0:
			_fade_tween.tween_interval(async_fade_hold)
		if async_fade_duration > 0.0:
			_fade_tween.tween_property(bg, "modulate:a", 0.0, async_fade_duration)
		if complete_async:
			_fade_tween.tween_callback(_finish_async_transition.bind(overlay, finished_path, finished_spawn))
		else:
			_fade_tween.tween_callback(_cleanup_overlay_ref.bind(overlay))
	else:
		if complete_async:
			_finish_async_transition(overlay, finished_path, finished_spawn)
		else:
			_cleanup_overlay_ref(overlay)

func _finish_async_transition(overlay: CanvasLayer, finished_path: String, finished_spawn: String) -> void:
	_fade_tween = null
	_cleanup_overlay_ref(overlay)
	transition_state = TransitionState.IDLE
	is_transitioning = false
	transition_completed.emit(finished_path, finished_spawn)

func _abort_transition(reason: String) -> void:
	var failed_path: String = _loading_scene_path
	_kill_fade_tween()
	_cleanup_loading_overlay()
	_loading_scene_path = ""
	_loading_spawn_id = ""
	_loading_zone_title = ""
	pending_spawn_point_id = ""
	transition_state = TransitionState.IDLE
	is_transitioning = false
	if is_inside_tree():
		var tree := get_tree()
		if tree != null and tree.current_scene != null and is_instance_valid(tree.current_scene):
			var hud_node := tree.current_scene.find_child("HUD", true, false)
			if hud_node != null and hud_node.has_method(&"show_notification"):
				hud_node.call(&"show_notification", "⚠ Không thể tải khu vực (%s)." % reason, 4.0)
	transition_failed.emit(failed_path, reason)

func _kill_fade_tween() -> void:
	if _fade_tween != null and typeof(_fade_tween) == TYPE_OBJECT and is_instance_valid(_fade_tween):
		_fade_tween.kill()
	_fade_tween = null

func _cleanup_overlay_ref(overlay: CanvasLayer) -> void:
	if overlay != null and typeof(overlay) == TYPE_OBJECT and is_instance_valid(overlay):
		if overlay.get_parent() != null:
			overlay.get_parent().remove_child(overlay)
		overlay.free()
	if _active_loading_overlay == overlay:
		_active_loading_overlay = null

func _cleanup_loading_overlay() -> void:
	if _active_loading_overlay != null and typeof(_active_loading_overlay) == TYPE_OBJECT and is_instance_valid(_active_loading_overlay):
		if _active_loading_overlay.get_parent() != null:
			_active_loading_overlay.get_parent().remove_child(_active_loading_overlay)
		_active_loading_overlay.free()
	_active_loading_overlay = null

func _cleanup_transition_resources() -> void:
	_kill_fade_tween()
	_cleanup_loading_overlay()
	_loading_scene_path = ""
	_loading_spawn_id = ""
	_loading_zone_title = ""
	transition_state = TransitionState.IDLE
	is_transitioning = false
