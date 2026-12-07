# scripts/hub/EconomyComfortService.gd
class_name EconomyComfortService
extends RefCounted

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const StudentScheduleServiceScript := preload("res://scripts/hub/StudentScheduleService.gd")
const BondProgressTrackerScript := preload("res://scripts/intimacy/BondProgressTracker.gd")

const COMFORT_BASE: int = 500
const COMFORT_CAP_SCORE: int = 2000
const WORK_CREDITS_MAX_BONUS: float = 0.50
const BOND_EXP_MAX_BONUS: float = 0.25

const WEEKLY_WORK_HOURS_QUOTA: float = 6.0
const WEEKLY_PENALTY_CREDITS: int = 400
const WEEKLY_PENALTY_FALLBACK_AP: int = 20
const WEEKLY_PENALTY_MIN_AP: int = 30

const OFFICE_COMFORT_BOND_SOURCES: Array[String] = [
	"HUB_TALK",
	"HUB_HEADPAT",
	"HUB_GIFT",
	"HUB_FOOD_OFFICE",
]

const WORK_SHIFTS: Dictionary = {
	"short_shift": {
		"shift_id": "short_shift",
		"title": "Xử lý Hồ sơ Nhanh",
		"description": "Phê duyệt công văn và báo cáo chi tiêu ngắn tại bàn làm việc (0 nguyên liệu).",
		"ap_cost": 15,
		"hours": 1.0,
		"base_credits": 700,
	},
	"long_shift": {
		"shift_id": "long_shift",
		"title": "Trực Hành chính Toàn ca",
		"description": "Tổng hợp ngân sách Schale, rà soát hồ sơ các câu lạc bộ (0 nguyên liệu).",
		"ap_cost": 30,
		"hours": 2.5,
		"base_credits": 1500,
	},
}

const DEFAULT_PENALTY_ENFORCER: Dictionary = {
	"student_id": "yuuka",
	"display_name": "Yuuka (Seminar / Kiểm toán Schale)",
	"penalty_message": "Sensei! Tuần vừa rồi thầy chỉ làm %.1f/%.1f giờ hành chính thôi đấy! Em buộc phải lập biên bản phạt %s để thầy chấn chỉnh lại lịch làm việc!",
}

const DINING_VENUE_RULES: Dictionary = {
	"shiba_ramen": {
		"venue_name": "Tiệm Ramen Shiba Seki",
		"preferred_schools": ["ABYDOS"],
		"preferred_clubs": ["Abydos Foreclosure Task Force"],
		"preferred_foods": ["ramen", "jumbo_chashu_ramen"],
		"bonus_bond_exp": 15,
		"bonus_atk_mult": 0.04,
		"bonus_hp_mult": 0.04,
		"bonus_def_mult": 0.0,
		"flavor_note": "Món ruột của nhóm Abydos tại quán Master Shiba!",
	},
	"trinity_sweets_cafe": {
		"venue_name": "Tiệm Bánh Ngọt Trinity",
		"preferred_schools": ["TRINITY"],
		"preferred_clubs": ["After-School Sweets Club"],
		"preferred_foods": ["parfait", "trinity_sweets_box"],
		"bonus_bond_exp": 15,
		"bonus_atk_mult": 0.04,
		"bonus_hp_mult": 0.0,
		"bonus_def_mult": 0.04,
		"flavor_note": "Thiên đường đồ ngọt chuẩn gu học sinh Trinity!",
	},
	"gehenna_gourmet_stall": {
		"venue_name": "Quán Mì Cay Ẩm thực Gehenna",
		"preferred_schools": ["GEHENNA"],
		"preferred_clubs": ["Gourmet Research Society"],
		"preferred_foods": ["gehenna_hot_spice", "ramen", "bento"],
		"bonus_bond_exp": 15,
		"bonus_atk_mult": 0.05,
		"bonus_hp_mult": 0.03,
		"bonus_def_mult": 0.0,
		"flavor_note": "Hương vị cay bùng nổ đúng gu CLB Nghiên cứu Ẩm thực Gehenna!",
	},
}

static func get_comfort_ratio(comfort_score: int) -> float:
	if COMFORT_CAP_SCORE <= COMFORT_BASE:
		return 0.0
	return clampf(float(comfort_score - COMFORT_BASE) / float(COMFORT_CAP_SCORE - COMFORT_BASE), 0.0, 1.0)

static func get_work_credits_multiplier(comfort_score: int) -> float:
	return 1.0 + get_comfort_ratio(comfort_score) * WORK_CREDITS_MAX_BONUS

static func get_bond_exp_multiplier(comfort_score: int) -> float:
	return 1.0 + get_comfort_ratio(comfort_score) * BOND_EXP_MAX_BONUS

func get_effective_bond_multiplier(source: String, comfort_score: int, is_office_zone: bool = true) -> float:
	var clean_src: String = source.strip_edges().to_upper()
	if clean_src == "HUB_MOMOTALK":
		return get_bond_exp_multiplier(comfort_score)
	if OFFICE_COMFORT_BOND_SOURCES.has(clean_src) and is_office_zone:
		return get_bond_exp_multiplier(comfort_score)
	return 1.0

func award_bond_exp(student_id: String, base_exp: int, source: String, ctx: Dictionary = {}) -> Dictionary:
	var clean_sid: String = student_id.strip_edges().to_lower()
	if clean_sid.is_empty():
		return {
			"ok": false,
			"awarded_exp": 0,
			"base_exp": base_exp,
			"multiplier": 1.0,
			"before_level": 1,
			"new_level": 1,
			"new_exp": 0,
			"leveled_up": false,
			"locked_by_gate": false,
			"gate_level": 1,
		}

	var save_mgr: Node = _resolve_save_manager(ctx)
	var bus: Node = _resolve_event_bus(ctx)
	var comfort_score: int = int(ctx.get("comfort_score", -1))
	if comfort_score < 0:
		comfort_score = int(save_mgr.get(&"office_comfort_score")) if (save_mgr != null and &"office_comfort_score" in save_mgr) else COMFORT_BASE
	var is_office_zone: bool = bool(ctx.get("is_office_zone", true))
	var mult: float = get_effective_bond_multiplier(source, comfort_score, is_office_zone)
	var effective_exp: int = 0
	if base_exp > 0:
		effective_exp = maxi(base_exp, int(round(float(base_exp) * mult)))

	var tracker: Object = ctx.get("bond_tracker", null) as Object
	if tracker == null or not is_instance_valid(tracker):
		tracker = BondProgressTrackerScript.new()
	if &"event_bus" in tracker and bus != null:
		tracker.set(&"event_bus", bus)
	var skip_hydrate: bool = bool(ctx.get("skip_hydrate", false))
	if not skip_hydrate and save_mgr != null and save_mgr.has_method(&"hydrate_bond_tracker"):
		save_mgr.call(&"hydrate_bond_tracker", tracker, clean_sid)

	var before_lvl: int = int(tracker.call(&"get_bond_level", clean_sid))
	var locked_by_gate: bool = bool(tracker.call(&"is_bond_gate_locked", clean_sid))
	if locked_by_gate:
		return {
			"ok": true,
			"awarded_exp": 0,
			"base_exp": base_exp,
			"multiplier": mult,
			"before_level": before_lvl,
			"new_level": before_lvl,
			"new_exp": int(tracker.call(&"get_bond_exp", clean_sid)),
			"leveled_up": false,
			"locked_by_gate": true,
			"gate_level": before_lvl,
		}

	if effective_exp > 0:
		tracker.call(&"add_bond_exp", clean_sid, effective_exp)
	if save_mgr != null and save_mgr.has_method(&"sync_from_bond_tracker"):
		save_mgr.call(&"sync_from_bond_tracker", tracker, clean_sid)

	var new_lvl: int = int(tracker.call(&"get_bond_level", clean_sid))
	var new_exp: int = int(tracker.call(&"get_bond_exp", clean_sid))
	return {
		"ok": true,
		"awarded_exp": effective_exp,
		"base_exp": base_exp,
		"multiplier": mult,
		"before_level": before_lvl,
		"new_level": new_lvl,
		"new_exp": new_exp,
		"leveled_up": new_lvl > before_lvl,
		"locked_by_gate": false,
		"gate_level": new_lvl,
	}

func get_work_shift_def(shift_id: String) -> Dictionary:
	var key: String = shift_id.strip_edges()
	if WORK_SHIFTS.has(key):
		return (WORK_SHIFTS[key] as Dictionary).duplicate(true)
	return {}

func get_all_work_shifts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in ["short_shift", "long_shift"]:
		if WORK_SHIFTS.has(key):
			out.append((WORK_SHIFTS[key] as Dictionary).duplicate(true))
	return out

func preview_work_shift(shift_id: String, comfort_score: int) -> Dictionary:
	var sdef: Dictionary = get_work_shift_def(shift_id)
	if sdef.is_empty():
		return {}
	var mult: float = get_work_credits_multiplier(comfort_score)
	var base_cr: int = int(sdef.get("base_credits", 0))
	sdef["comfort_score"] = comfort_score
	sdef["multiplier"] = mult
	sdef["credits_reward"] = int(round(float(base_cr) * mult))
	return sdef

func perform_work_shift(shift_id: String, ctx: Dictionary = {}) -> Dictionary:
	var sdef: Dictionary = get_work_shift_def(shift_id)
	if sdef.is_empty():
		return {"ok": false, "error": "INVALID_SHIFT"}
	var save_mgr: Node = _resolve_save_manager(ctx)
	var dcm: Node = _resolve_day_cycle_manager(ctx)
	if save_mgr == null or dcm == null:
		return {"ok": false, "error": "MISSING_MANAGERS"}

	var ap_cost: int = int(sdef.get("ap_cost", 15))
	var hours: float = float(sdef.get("hours", 1.0))
	var base_cr: int = int(sdef.get("base_credits", 450))
	var comfort_score: int = int(save_mgr.get(&"office_comfort_score")) if &"office_comfort_score" in save_mgr else COMFORT_BASE
	var mult: float = get_work_credits_multiplier(comfort_score)
	var earned_credits: int = int(round(float(base_cr) * mult))

	var cur_ap: int = int(dcm.get(&"current_ap")) if &"current_ap" in dcm else 0
	if cur_ap < ap_cost:
		return {"ok": false, "error": "Không đủ AP! Cần %d AP (hiện có %d AP)." % [ap_cost, cur_ap], "code": "INSUFFICIENT_AP"}

	if dcm.has_method(&"consume_ap") and not bool(dcm.call(&"consume_ap", ap_cost)):
		return {"ok": false, "error": "Không đủ AP!", "code": "INSUFFICIENT_AP"}

	if save_mgr.has_method(&"add_credits"):
		save_mgr.call(&"add_credits", earned_credits)
	elif &"credits" in save_mgr:
		save_mgr.set(&"credits", int(save_mgr.get(&"credits")) + earned_credits)

	# Record hours BEFORE advance_time() so late-night Day 7 work counts toward Week 0 before curfew rollover
	var prev_hours: float = maxf(0.0, float(save_mgr.get(&"weekly_work_hours"))) if &"weekly_work_hours" in save_mgr else 0.0
	var updated_hours: float = prev_hours + hours
	if &"weekly_work_hours" in save_mgr:
		save_mgr.set(&"weekly_work_hours", updated_hours)

	var day_before: int = int(dcm.get(&"current_day")) if &"current_day" in dcm else 1
	if dcm.has_method(&"advance_time"):
		dcm.call(&"advance_time", hours)
	var day_after: int = int(dcm.get(&"current_day")) if &"current_day" in dcm else day_before

	return {
		"ok": true,
		"shift_id": shift_id,
		"title": str(sdef.get("title", shift_id)),
		"ap_cost": ap_cost,
		"hours_worked": hours,
		"weekly_work_hours": float(save_mgr.get(&"weekly_work_hours")) if &"weekly_work_hours" in save_mgr else updated_hours,
		"base_credits": base_cr,
		"credits_earned": earned_credits,
		"multiplier": mult,
		"comfort_score": comfort_score,
		"materials_awarded": {},
		"rolled_day": day_after > day_before,
	}

func get_penalty_enforcer(mod_loader_override: Node = null) -> Dictionary:
	var out: Dictionary = DEFAULT_PENALTY_ENFORCER.duplicate(true)
	var ml: Node = _resolve_mod_loader({"mod_loader": mod_loader_override})
	if ml != null and ml.has_method(&"get_loaded_economy_overrides"):
		var raw_ov: Variant = ml.call(&"get_loaded_economy_overrides")
		if raw_ov is Dictionary and (raw_ov as Dictionary).has("penalty_enforcer"):
			var pe_var: Variant = (raw_ov as Dictionary)["penalty_enforcer"]
			if pe_var is Dictionary:
				var pe := pe_var as Dictionary
				var sid: String = str(pe.get("student_id", "")).strip_edges().to_lower()
				if not sid.is_empty():
					out["student_id"] = sid
				var dname: String = str(pe.get("display_name", "")).strip_edges()
				if not dname.is_empty():
					out["display_name"] = dname
				elif not sid.is_empty():
					out["display_name"] = sid.capitalize()
				var pmsg: String = str(pe.get("penalty_message", "")).strip_edges()
				if not pmsg.is_empty():
					out["penalty_message"] = pmsg
	return out

func evaluate_weekly_work_quota(new_day: int, ctx: Dictionary = {}) -> Dictionary:
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null:
		return {"evaluated": false, "penalized": false}
	var dcm: Node = _resolve_day_cycle_manager(ctx)
	var ml: Node = _resolve_mod_loader(ctx)

	var clean_day: int = maxi(1, new_day)
	var new_week: int = StudentScheduleServiceScript.get_week_index(clean_day)
	var cur_work_week: int = int(save_mgr.get(&"weekly_work_week")) if &"weekly_work_week" in save_mgr else new_week
	if new_week <= cur_work_week:
		return {"evaluated": false, "penalized": false, "new_week": new_week}

	var prev_penalty_week: int = int(save_mgr.get(&"last_weekly_penalty_week")) if &"last_weekly_penalty_week" in save_mgr else -1
	var eval_week: int = new_week - 1
	var hours_done: float = maxf(0.0, float(save_mgr.get(&"weekly_work_hours"))) if &"weekly_work_hours" in save_mgr else 0.0

	if &"weekly_work_hours" in save_mgr:
		save_mgr.set(&"weekly_work_hours", 0.0)
	if &"weekly_work_week" in save_mgr:
		save_mgr.set(&"weekly_work_week", new_week)

	if prev_penalty_week >= eval_week:
		return {
			"evaluated": false,
			"penalized": false,
			"already_evaluated": true,
			"new_week": new_week,
		}

	if &"last_weekly_penalty_week" in save_mgr:
		save_mgr.set(&"last_weekly_penalty_week", eval_week)

	if hours_done + 0.001 >= WEEKLY_WORK_HOURS_QUOTA:
		return {
			"evaluated": true,
			"penalized": false,
			"hours_done": hours_done,
			"quota_hours": WEEKLY_WORK_HOURS_QUOTA,
			"new_week": new_week,
		}

	var cur_credits: int = maxi(0, int(save_mgr.get(&"credits"))) if &"credits" in save_mgr else 0
	var cr_deduct: int = mini(cur_credits, WEEKLY_PENALTY_CREDITS)
	if cr_deduct > 0:
		if save_mgr.has_method(&"spend_credits"):
			save_mgr.call(&"spend_credits", cr_deduct)
		elif &"credits" in save_mgr:
			save_mgr.set(&"credits", maxi(0, cur_credits - cr_deduct))

	var ap_deduct: int = 0
	if cur_credits < WEEKLY_PENALTY_CREDITS:
		var cur_ap: int = int(dcm.get(&"current_ap")) if (dcm != null and &"current_ap" in dcm) else (int(save_mgr.get(&"current_ap")) if &"current_ap" in save_mgr else 100)
		var target_ap: int = mini(cur_ap, maxi(WEEKLY_PENALTY_MIN_AP, cur_ap - WEEKLY_PENALTY_FALLBACK_AP))
		ap_deduct = maxi(0, cur_ap - target_ap)
		if ap_deduct > 0:
			if dcm != null and &"current_ap" in dcm:
				dcm.set(&"current_ap", target_ap)
				if dcm.has_method(&"_emit_ap_changed"):
					dcm.call(&"_emit_ap_changed")
			if &"current_ap" in save_mgr:
				save_mgr.set(&"current_ap", target_ap)

	var summary_txt: String = "cảnh cáo hành chính"
	if cr_deduct > 0 and ap_deduct > 0:
		summary_txt = "%d Credits và %d AP" % [cr_deduct, ap_deduct]
	elif cr_deduct > 0:
		summary_txt = "%d Credits" % cr_deduct
	elif ap_deduct > 0:
		summary_txt = "%d AP" % ap_deduct

	var enforcer: Dictionary = get_penalty_enforcer(ml)
	var formatted_msg: String = _format_penalty_message(str(enforcer.get("penalty_message", "")), hours_done, WEEKLY_WORK_HOURS_QUOTA, summary_txt)
	var notice: Dictionary = {
		"enforcer_id": str(enforcer.get("student_id", "yuuka")),
		"enforcer_name": str(enforcer.get("display_name", "Yuuka")),
		"message": formatted_msg,
		"hours_done": hours_done,
		"quota_hours": WEEKLY_WORK_HOURS_QUOTA,
		"credits_deducted": cr_deduct,
		"ap_deducted": ap_deduct,
		"week": eval_week,
	}
	if &"pending_weekly_penalty_notice" in save_mgr:
		save_mgr.set(&"pending_weekly_penalty_notice", notice)

	return {
		"evaluated": true,
		"penalized": true,
		"hours_done": hours_done,
		"quota_hours": WEEKLY_WORK_HOURS_QUOTA,
		"credits_deducted": cr_deduct,
		"ap_deducted": ap_deduct,
		"notice": notice,
		"new_week": new_week,
	}

func get_dining_venue_rules(mod_loader_override: Node = null) -> Dictionary:
	var rules: Dictionary = DINING_VENUE_RULES.duplicate(true)
	var ml: Node = _resolve_mod_loader({"mod_loader": mod_loader_override})
	if ml != null and ml.has_method(&"get_loaded_economy_overrides"):
		var raw_ov: Variant = ml.call(&"get_loaded_economy_overrides")
		if raw_ov is Dictionary and (raw_ov as Dictionary).has("dining_venues"):
			var dv_var: Variant = (raw_ov as Dictionary)["dining_venues"]
			if dv_var is Dictionary:
				for raw_vid in (dv_var as Dictionary).keys():
					var vid: String = _normalize_venue_id(str(raw_vid))
					var v_entry: Variant = (dv_var as Dictionary)[raw_vid]
					if not vid.is_empty() and v_entry is Dictionary:
						rules[vid] = (v_entry as Dictionary).duplicate(true)
	return rules

func resolve_dining_venue_bonus(venue_id: String, student_id: String, food_id: String = "", ctx: Dictionary = {}) -> Dictionary:
	var clean_vid: String = _normalize_venue_id(venue_id)
	var clean_sid: String = student_id.strip_edges().to_lower()
	var clean_fid: String = food_id.strip_edges().to_lower()
	var empty_result: Dictionary = {
		"matched": false,
		"venue_id": clean_vid,
		"venue_name": "",
		"bonus_bond_exp": 0,
		"bonus_atk_mult": 0.0,
		"bonus_hp_mult": 0.0,
		"bonus_def_mult": 0.0,
		"flavor_note": "",
	}
	if clean_vid.is_empty() or clean_sid.is_empty():
		return empty_result

	var ml: Node = _resolve_mod_loader(ctx)
	var rules: Dictionary = get_dining_venue_rules(ml)
	if not rules.has(clean_vid):
		return empty_result
	var rule: Dictionary = rules[clean_vid] as Dictionary
	empty_result["venue_name"] = str(rule.get("venue_name", clean_vid))

	var catalog: Variant = ctx.get("catalog", null)
	if catalog == null:
		catalog = StudentCatalogServiceScript.new()
	var prof: Dictionary = catalog.call(&"get_student_profile", clean_sid, ml) as Dictionary
	var st_school: String = str(prof.get("school", "")).strip_edges().to_upper()
	var st_club: String = str(prof.get("club", "")).strip_edges().to_lower()

	var matched_affinity: bool = false
	var schools_var: Variant = rule.get("preferred_schools", [])
	if schools_var is Array and not st_school.is_empty():
		for rs in (schools_var as Array):
			if str(rs).strip_edges().to_upper() == st_school:
				matched_affinity = true
				break
	if not matched_affinity:
		var clubs_var: Variant = rule.get("preferred_clubs", [])
		if clubs_var is Array and not st_club.is_empty():
			for rc in (clubs_var as Array):
				if str(rc).strip_edges().to_lower() == st_club:
					matched_affinity = true
					break
	if not matched_affinity:
		return empty_result

	var foods_var: Variant = rule.get("preferred_foods", [])
	if foods_var is Array and not (foods_var as Array).is_empty() and not clean_fid.is_empty():
		var food_ok: bool = false
		for rf in (foods_var as Array):
			if str(rf).strip_edges().to_lower() == clean_fid:
				food_ok = true
				break
		if not food_ok:
			return empty_result

	return {
		"matched": true,
		"venue_id": clean_vid,
		"venue_name": str(rule.get("venue_name", clean_vid)),
		"bonus_bond_exp": maxi(0, int(rule.get("bonus_bond_exp", 0))),
		"bonus_atk_mult": maxf(0.0, float(rule.get("bonus_atk_mult", 0.0))),
		"bonus_hp_mult": maxf(0.0, float(rule.get("bonus_hp_mult", 0.0))),
		"bonus_def_mult": maxf(0.0, float(rule.get("bonus_def_mult", 0.0))),
		"flavor_note": str(rule.get("flavor_note", "")),
	}

func _normalize_venue_id(raw_id: String) -> String:
	var clean: String = raw_id.strip_edges().to_lower()
	if clean == "shiba_seki_ramen":
		return "shiba_ramen"
	if clean == "trinity_tea_sweets":
		return "trinity_sweets_cafe"
	if clean == "gehenna_spice_market":
		return "gehenna_gourmet_stall"
	return clean

func _format_penalty_message(template: String, hours_done: float, quota_hours: float, summary_txt: String) -> String:
	var raw: String = template.strip_edges()
	if raw.is_empty():
		raw = str(DEFAULT_PENALTY_ENFORCER["penalty_message"])
	var pct_positions: Array[int] = []
	var idx: int = 0
	while idx < raw.length():
		if raw[idx] == "%":
			if idx + 1 < raw.length() and raw[idx + 1] == "%":
				idx += 2
				continue
			pct_positions.append(idx)
		idx += 1
	if pct_positions.size() == 3:
		return raw % [hours_done, quota_hours, summary_txt]
	if pct_positions.size() == 1 and raw.find("%s") >= 0:
		return raw % summary_txt
	return "%s (%s — %.1f/%.1f giờ)" % [raw, summary_txt, hours_done, quota_hours]

func _resolve_save_manager(ctx: Dictionary) -> Node:
	var explicit: Variant = ctx.get("save_manager", null)
	if explicit != null and typeof(explicit) == TYPE_OBJECT and is_instance_valid(explicit):
		return explicit as Node
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("SaveManager")
	return null

func _resolve_day_cycle_manager(ctx: Dictionary) -> Node:
	var explicit: Variant = ctx.get("day_cycle", null)
	if explicit != null and typeof(explicit) == TYPE_OBJECT and is_instance_valid(explicit):
		return explicit as Node
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("DayCycleManager")
	return null

func _resolve_mod_loader(ctx: Dictionary) -> Node:
	var explicit: Variant = ctx.get("mod_loader", null)
	if explicit != null and typeof(explicit) == TYPE_OBJECT and is_instance_valid(explicit):
		return explicit as Node
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null

func _resolve_event_bus(ctx: Dictionary) -> Node:
	var explicit: Variant = ctx.get("event_bus", null)
	if explicit != null and typeof(explicit) == TYPE_OBJECT and is_instance_valid(explicit):
		return explicit as Node
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("EventBus")
	return null
