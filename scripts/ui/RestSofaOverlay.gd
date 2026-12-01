# scripts/ui/RestSofaOverlay.gd
class_name RestSofaOverlay
extends Control

signal sleep_next_day_requested()
signal nap_requested(hours: float)
signal rest_closed()

var is_open: bool = false
var _static_wired: bool = false

func _ready() -> void:
	visible = false
	_wire_buttons()

func open_rest_menu(day_cycle_override: Node = null) -> void:
	_wire_buttons()
	is_open = true
	visible = true
	var dcm: Node = day_cycle_override if day_cycle_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var summary_lbl := find_child("RestSummaryLabel", true, false) as Label
	if summary_lbl != null:
		if dcm != null:
			var day_num: int = int(dcm.get(&"current_day")) if &"current_day" in dcm else 1
			var cur_ap: int = int(dcm.get(&"current_ap")) if &"current_ap" in dcm else 100
			var max_ap_val: int = int(dcm.get(&"max_ap")) if &"max_ap" in dcm else 100
			var clock_txt: String = str(dcm.call(&"format_clock_string")) if dcm.has_method(&"format_clock_string") else "07:00"
			summary_lbl.text = "Ngày %d  •  %s\nAP hiện tại: %d / %d\nHãy nghỉ ngơi hợp lý trước mốc giới nghiêm 03:00 AM!" % [day_num, clock_txt, cur_ap, max_ap_val]
		else:
			summary_lbl.text = "Ghế Sofa Nghỉ ngơi tại Văn phòng Sensei."

func close_rest_menu() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	rest_closed.emit()

func _wire_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var sleep_btn := find_child("SleepNextDayButton", true, false) as Button
	if sleep_btn != null:
		sleep_btn.pressed.connect(func() -> void: sleep_next_day_requested.emit())
	var nap_btn := find_child("NapButton", true, false) as Button
	if nap_btn != null:
		nap_btn.pressed.connect(func() -> void: nap_requested.emit(2.0))
	var close_btn := find_child("CloseRestButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.connect(close_rest_menu)
