# scripts/ui/SenseiWorkOverlay.gd
class_name SenseiWorkOverlay
extends Control

const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")

signal work_closed()
signal shift_completed(result: Dictionary)

var is_open: bool = false

var _economy := EconomyComfortServiceScript.new()
var _static_wired: bool = false
var _pending_curfew_shift_id: String = ""
var _save_override: Node = null
var _dcm_override: Node = null

func _ready() -> void:
	visible = false
	_wire_buttons()

func open_work_menu(save_mgr_override: Node = null, dcm_override: Node = null) -> void:
	_wire_buttons()
	_save_override = save_mgr_override
	_dcm_override = dcm_override
	_pending_curfew_shift_id = ""
	is_open = true
	visible = true
	var status_lbl := find_child("WorkStatusLabel", true, false) as Label
	if status_lbl != null:
		status_lbl.text = "Chọn ca làm việc để hoàn thành chỉ tiêu tuần và kiếm Credits (0 nguyên liệu)."
		status_lbl.modulate = Color(0.18, 0.34, 0.52)
	refresh_work_menu(save_mgr_override, dcm_override)

func close_work_menu() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_pending_curfew_shift_id = ""
	_save_override = null
	_dcm_override = null
	work_closed.emit()

func trigger_work_shift(
	shift_id: String,
	save_mgr_override: Node = null,
	dcm_override: Node = null,
	bypass_curfew_confirm: bool = false
) -> Dictionary:
	var save_mgr: Node = _resolve_save_mgr(save_mgr_override)
	var dcm: Node = _resolve_dcm(dcm_override)
	if save_mgr == null or dcm == null:
		return {"ok": false, "error": "MISSING_MANAGERS"}

	var sdef: Dictionary = _economy.get_work_shift_def(shift_id)
	if sdef.is_empty():
		return {"ok": false, "error": "INVALID_SHIFT"}

	var hours: float = float(sdef.get("hours", 1.0))
	var ap_cost: int = int(sdef.get("ap_cost", 15))
	var cur_ap: int = int(dcm.get(&"current_ap")) if &"current_ap" in dcm else 0
	var status_lbl := find_child("WorkStatusLabel", true, false) as Label

	if cur_ap < ap_cost:
		_pending_curfew_shift_id = ""
		if status_lbl != null:
			status_lbl.text = "Không đủ AP! Cần %d AP (hiện có %d AP)." % [ap_cost, cur_ap]
			status_lbl.modulate = Color(0.85, 0.22, 0.22)
		return {"ok": false, "error": "INSUFFICIENT_AP", "required_ap": ap_cost, "current_ap": cur_ap}

	var cur_hour: float = float(dcm.get(&"current_hour")) if &"current_hour" in dcm else 7.0
	if not bypass_curfew_confirm and WorldMapCatalogScript.would_trigger_curfew(cur_hour, hours):
		if _pending_curfew_shift_id != shift_id:
			_pending_curfew_shift_id = shift_id
			if status_lbl != null:
				status_lbl.text = "⚠ CẢNH BÁO GIỚI NGHIÊM 03:00 AM! Làm ca +%.1fh sẽ vượt quá 03:00 AM và ép nghỉ qua ngày mới. Bấm lại để xác nhận!" % hours
				status_lbl.modulate = Color(0.86, 0.36, 0.08)
			refresh_work_menu(save_mgr, dcm)
			return {"ok": false, "curfew_warning": true, "shift_id": shift_id}

	_pending_curfew_shift_id = ""
	var res: Dictionary = _economy.perform_work_shift(shift_id, {
		"save_manager": save_mgr,
		"day_cycle": dcm,
	})
	if bool(res.get("ok", false)):
		_play_sfx("buy")
		if status_lbl != null:
			status_lbl.text = "✓ Hoàn tất %s (-%d AP, +%.1fh) → Nhận +%d Credits (Comfort x%.2f)!" % [
				str(res.get("title", shift_id)),
				int(res.get("ap_cost", 0)),
				float(res.get("hours_worked", 0.0)),
				int(res.get("credits_earned", 0)),
				float(res.get("multiplier", 1.0)),
			]
			status_lbl.modulate = Color(0.08, 0.55, 0.25)
		refresh_work_menu(save_mgr, dcm)
		shift_completed.emit(res)
	elif status_lbl != null:
		status_lbl.text = str(res.get("error", "Không thể thực hiện ca làm việc."))
		status_lbl.modulate = Color(0.85, 0.22, 0.22)
	return res

func refresh_work_menu(save_mgr_override: Node = null, dcm_override: Node = null) -> void:
	var save_mgr: Node = _resolve_save_mgr(save_mgr_override)
	var dcm: Node = _resolve_dcm(dcm_override)

	var day_num: int = int(dcm.get(&"current_day")) if (dcm != null and &"current_day" in dcm) else 1
	var clock_txt: String = str(dcm.call(&"format_clock_string")) if (dcm != null and dcm.has_method(&"format_clock_string")) else "07:00 • Sáng"
	var cur_ap: int = int(dcm.get(&"current_ap")) if (dcm != null and &"current_ap" in dcm) else 100
	var max_ap_val: int = int(dcm.get(&"max_ap")) if (dcm != null and &"max_ap" in dcm) else 100
	var cr_val: int = int(save_mgr.get(&"credits")) if (save_mgr != null and &"credits" in save_mgr) else 0
	var comfort: int = int(save_mgr.get(&"office_comfort_score")) if (save_mgr != null and &"office_comfort_score" in save_mgr) else EconomyComfortServiceScript.COMFORT_BASE
	var weekly_hrs: float = float(save_mgr.get(&"weekly_work_hours")) if (save_mgr != null and &"weekly_work_hours" in save_mgr) else 0.0
	var work_mult: float = EconomyComfortServiceScript.get_work_credits_multiplier(comfort)
	var bond_mult: float = EconomyComfortServiceScript.get_bond_exp_multiplier(comfort)

	var sum_lbl := find_child("WorkSummaryLabel", true, false) as Label
	if sum_lbl != null:
		sum_lbl.text = "Ngày %d  •  %s  •  AP: %d/%d  •  Credits: %d" % [day_num, clock_txt, cur_ap, max_ap_val, cr_val]

	var comf_lbl := find_child("ComfortBonusLabel", true, false) as Label
	if comf_lbl != null:
		comf_lbl.text = "Comfort %d → Thưởng lương x%.2f  •  Thưởng Bond Hub x%.2f (0 nguyên liệu)" % [comfort, work_mult, bond_mult]

	var quota_lbl := find_child("WeeklyQuotaLabel", true, false) as Label
	if quota_lbl != null:
		var quota_target: float = EconomyComfortServiceScript.WEEKLY_WORK_HOURS_QUOTA
		var quota_tag: String = " ✓ Đạt chỉ tiêu!" if weekly_hrs + 0.001 >= quota_target else " (Thiếu bị phạt cuối tuần)"
		quota_lbl.text = "Giờ làm tuần này: %.1f / %.1f giờ%s" % [weekly_hrs, quota_target, quota_tag]

	var quota_bar := find_child("WeeklyQuotaBar", true, false) as ProgressBar
	if quota_bar != null:
		quota_bar.max_value = EconomyComfortServiceScript.WEEKLY_WORK_HOURS_QUOTA
		quota_bar.value = clampf(weekly_hrs, 0.0, EconomyComfortServiceScript.WEEKLY_WORK_HOURS_QUOTA)

	var short_prev: Dictionary = _economy.preview_work_shift("short_shift", comfort)
	var long_prev: Dictionary = _economy.preview_work_shift("long_shift", comfort)

	var short_btn := find_child("ShortShiftButton", true, false) as Button
	if short_btn != null:
		var warn_s: String = " [Bấm lại xác nhận 03:00 AM!]" if _pending_curfew_shift_id == "short_shift" else ""
		short_btn.text = "📋 %s (-%d AP, +%.1fh → +%d Credits)%s" % [
			str(short_prev.get("title", "Xử lý Hồ sơ Nhanh")),
			int(short_prev.get("ap_cost", 15)),
			float(short_prev.get("hours", 1.0)),
			int(short_prev.get("credits_reward", 450)),
			warn_s,
		]
		short_btn.disabled = (cur_ap < int(short_prev.get("ap_cost", 15)))

	var long_btn := find_child("LongShiftButton", true, false) as Button
	if long_btn != null:
		var warn_l: String = " [Bấm lại xác nhận 03:00 AM!]" if _pending_curfew_shift_id == "long_shift" else ""
		long_btn.text = "💼 %s (-%d AP, +%.1fh → +%d Credits)%s" % [
			str(long_prev.get("title", "Trực Hành chính Toàn ca")),
			int(long_prev.get("ap_cost", 30)),
			float(long_prev.get("hours", 2.5)),
			int(long_prev.get("credits_reward", 1050)),
			warn_l,
		]
		long_btn.disabled = (cur_ap < int(long_prev.get("ap_cost", 30)))

func _wire_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var short_btn := find_child("ShortShiftButton", true, false) as Button
	if short_btn != null:
		short_btn.pressed.connect(func() -> void: trigger_work_shift("short_shift"), CONNECT_DEFERRED)
	var long_btn := find_child("LongShiftButton", true, false) as Button
	if long_btn != null:
		long_btn.pressed.connect(func() -> void: trigger_work_shift("long_shift"), CONNECT_DEFERRED)
	var close_btn := find_child("CloseWorkButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.connect(close_work_menu)

func _resolve_save_mgr(explicit_sm: Node = null) -> Node:
	if explicit_sm != null and typeof(explicit_sm) == TYPE_OBJECT and is_instance_valid(explicit_sm):
		return explicit_sm
	if _save_override != null and typeof(_save_override) == TYPE_OBJECT and is_instance_valid(_save_override):
		return _save_override
	return get_node_or_null("/root/SaveManager") if is_inside_tree() else null

func _resolve_dcm(explicit_dcm: Node = null) -> Node:
	if explicit_dcm != null and typeof(explicit_dcm) == TYPE_OBJECT and is_instance_valid(explicit_dcm):
		return explicit_dcm
	if _dcm_override != null and typeof(_dcm_override) == TYPE_OBJECT and is_instance_valid(_dcm_override):
		return _dcm_override
	return get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)
