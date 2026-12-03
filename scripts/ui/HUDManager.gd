# scripts/ui/HUDManager.gd
class_name HUDManager
extends CanvasLayer

var displayed_ap: int = 100
var displayed_max_ap: int = 100
var displayed_day: int = 1
var displayed_credits: int = 0
var displayed_clock: String = "07:00 • Sáng"
var displayed_comfort: int = 500
var displayed_interaction_prompt: String = ""

var event_bus: Node = null
var _notify_timer: float = 0.0
var _fps_refresh_timer: float = 0.0
var _fps_label: Label = null

func _ready() -> void:
	_fps_label = find_child("FPSLabel", true, false) as Label
	var n_panel := find_child("NotificationPanel", true, false) as Control
	if n_panel != null:
		n_panel.visible = false
	_connect_event_bus()
	_connect_save_manager()
	_connect_settings_manager()
	sync_fps_setting()
	_sync_initial_state()
	_refresh_labels()

func _process(delta: float) -> void:
	if _notify_timer > 0.0:
		_notify_timer -= delta
		if _notify_timer <= 0.0:
			var n_panel := find_child("NotificationPanel", true, false) as Control
			if n_panel != null:
				n_panel.visible = false
	if _fps_label != null and is_instance_valid(_fps_label) and _fps_label.visible:
		_fps_refresh_timer += delta
		if _fps_refresh_timer >= 0.25:
			_fps_refresh_timer = 0.0
			_fps_label.text = "FPS: %d" % int(round(Engine.get_frames_per_second()))

func update_ap(current: int, max_ap: int) -> void:
	displayed_ap = current
	displayed_max_ap = max_ap
	var ap_bar := find_child("APBar", true, false) as ProgressBar
	if ap_bar != null:
		ap_bar.max_value = maxf(1.0, float(max_ap))
		ap_bar.value = clampf(float(current), 0.0, ap_bar.max_value)

func update_day(day: int, _fatigue: bool = false) -> void:
	displayed_day = day
	var day_label := find_child("DayLabel", true, false) as Label
	if day_label != null:
		day_label.text = "Day %d (Fatigued)" % day if _fatigue else "Day %d" % day

func update_credits(amount: int) -> void:
	displayed_credits = amount
	var credits_label := find_child("CreditsLabel", true, false) as Label
	if credits_label != null:
		credits_label.text = "%d Credits" % amount

func update_clock(hour: float, tod: String = "") -> void:
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if dcm != null and dcm.has_method(&"format_clock_string"):
		displayed_clock = str(dcm.call(&"format_clock_string", hour, tod))
	else:
		var hh: int = int(floor(fposmod(hour, 24.0))) % 24
		var mm: int = int(round((hour - floor(hour)) * 60.0)) % 60
		displayed_clock = "%02d:%02d • %s" % [hh, mm, tod]
	var clk_lbl := find_child("ClockLabel", true, false) as Label
	if clk_lbl != null:
		clk_lbl.text = displayed_clock

func update_comfort(score: int) -> void:
	displayed_comfort = score
	var c_lbl := find_child("ComfortLabel", true, false) as Label
	if c_lbl != null:
		c_lbl.text = "Comfort: %d" % score

func show_notification(message: String, duration: float = 4.0) -> void:
	var n_panel := find_child("NotificationPanel", true, false) as Control
	var n_lbl := find_child("NotificationLabel", true, false) as Label
	if n_lbl != null:
		n_lbl.text = message
	if n_panel != null:
		n_panel.visible = not message.strip_edges().is_empty()
	_notify_timer = maxf(0.5, duration) if not message.strip_edges().is_empty() else 0.0

func update_interaction_prompt(prompt_text: String) -> void:
	displayed_interaction_prompt = prompt_text
	var container := find_child("InteractionPromptContainer", true, false) as Control
	var label := find_child("InteractionPromptLabel", true, false) as Label
	if prompt_text.strip_edges().is_empty():
		if label != null:
			label.text = ""
		if container != null:
			container.visible = false
	else:
		if label != null:
			label.text = prompt_text
		if container != null:
			container.visible = true

func _refresh_labels() -> void:
	update_ap(displayed_ap, displayed_max_ap)
	update_day(displayed_day, false)
	update_credits(displayed_credits)
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if dcm != null and &"current_hour" in dcm:
		var tod_str: String = str(dcm.call(&"get_time_of_day")) if dcm.has_method(&"get_time_of_day") else "MORNING"
		update_clock(float(dcm.get(&"current_hour")), tod_str)
	else:
		update_clock(7.0, "MORNING")
	update_comfort(displayed_comfort)

func _sync_initial_state() -> void:
	if not is_inside_tree():
		return
	var dcm := get_node_or_null("/root/DayCycleManager")
	if dcm != null:
		if "current_ap" in dcm and "max_ap" in dcm:
			displayed_ap = int(dcm.current_ap)
			displayed_max_ap = int(dcm.max_ap)
		if "current_day" in dcm:
			displayed_day = int(dcm.current_day)
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		if "credits" in sm:
			displayed_credits = int(sm.credits)
		if "office_comfort_score" in sm:
			displayed_comfort = int(sm.office_comfort_score)

func _connect_event_bus() -> void:
	var bus := _get_event_bus()
	if bus == null:
		return
	if bus.has_signal("ap_changed") and not bus.ap_changed.is_connected(update_ap):
		bus.ap_changed.connect(update_ap)
	if bus.has_signal("day_advanced") and not bus.day_advanced.is_connected(update_day):
		bus.day_advanced.connect(update_day)
	if bus.has_signal("time_changed") and not bus.time_changed.is_connected(update_clock):
		bus.time_changed.connect(update_clock)
	if bus.has_signal("credits_changed") and not bus.credits_changed.is_connected(update_credits):
		bus.credits_changed.connect(update_credits)

func _connect_save_manager() -> void:
	if not is_inside_tree():
		return
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_signal("game_loaded") and not sm.game_loaded.is_connected(_on_game_loaded):
		sm.game_loaded.connect(_on_game_loaded)

func _on_game_loaded(_slot: int) -> void:
	_sync_initial_state()
	_refresh_labels()

func _connect_settings_manager() -> void:
	if not is_inside_tree():
		return
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_signal(&"settings_changed") and not sm.is_connected(&"settings_changed", _on_settings_changed):
		sm.connect(&"settings_changed", _on_settings_changed)

func _on_settings_changed() -> void:
	sync_fps_setting()

func sync_fps_setting(settings_override: Node = null) -> void:
	if _fps_label == null or not is_instance_valid(_fps_label):
		_fps_label = find_child("FPSLabel", true, false) as Label
	if _fps_label == null:
		return
	var sm: Node = settings_override if settings_override != null else (get_node_or_null("/root/SettingsManager") if is_inside_tree() else null)
	var show_fps: bool = false
	if sm != null and is_instance_valid(sm) and &"show_fps_counter" in sm:
		show_fps = bool(sm.get(&"show_fps_counter"))
	_fps_label.visible = show_fps
	if show_fps:
		_fps_label.text = "FPS: %d" % int(round(Engine.get_frames_per_second()))

func _get_event_bus() -> Node:
	if event_bus != null:
		return event_bus
	if is_inside_tree():
		return get_node_or_null("/root/EventBus")
	return null

func _exit_tree() -> void:
	_disconnect_signals()

func _disconnect_signals() -> void:
	var bus := _get_event_bus()
	if bus != null:
		if bus.has_signal("ap_changed") and bus.ap_changed.is_connected(update_ap):
			bus.ap_changed.disconnect(update_ap)
		if bus.has_signal("day_advanced") and bus.day_advanced.is_connected(update_day):
			bus.day_advanced.disconnect(update_day)
		if bus.has_signal("time_changed") and bus.time_changed.is_connected(update_clock):
			bus.time_changed.disconnect(update_clock)
		if bus.has_signal("credits_changed") and bus.credits_changed.is_connected(update_credits):
			bus.credits_changed.disconnect(update_credits)
	var sm := get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if sm != null and sm.has_signal("game_loaded") and sm.game_loaded.is_connected(_on_game_loaded):
		sm.game_loaded.disconnect(_on_game_loaded)
	var set_mgr := get_node_or_null("/root/SettingsManager") if is_inside_tree() else null
	if set_mgr != null and is_instance_valid(set_mgr) and set_mgr.has_signal(&"settings_changed") and set_mgr.is_connected(&"settings_changed", _on_settings_changed):
		set_mgr.disconnect(&"settings_changed", _on_settings_changed)
