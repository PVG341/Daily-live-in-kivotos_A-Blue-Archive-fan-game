# scripts/hub/StudentScheduleService.gd
class_name StudentScheduleService
extends RefCounted

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")

const DAYTIME_SESSIONS: Array[String] = ["MORNING", "AFTERNOON", "EVENING"]
const ALL_SESSIONS: Array[String] = ["MORNING", "AFTERNOON", "EVENING", "NIGHT"]
const OFFICE_LOCATION_ID: String = "SCHALE_OFFICE"
const EN_ROUTE_OFFICE_ID: String = "EN_ROUTE:SCHALE_OFFICE"
const ROTATING_SLOTS_PER_SESSION: int = 2
const DAILY_INVITE_LIMIT: int = 2
const INVITE_ARRIVAL_DELAY_SEC: float = 10.0

var _default_catalog := StudentCatalogServiceScript.new()

static func get_week_index(day: int) -> int:
	return int(floor(float(maxi(1, day) - 1) / 7.0))

static func get_day_in_week(day: int) -> int:
	return (maxi(1, day) - 1) % 7

static func normalize_session(tod: String) -> String:
	var clean: String = tod.strip_edges().to_upper()
	if ALL_SESSIONS.has(clean):
		return clean
	return "MORNING"

static func is_daytime_session(tod: String) -> bool:
	return DAYTIME_SESSIONS.has(normalize_session(tod))

static func _mix_seed(base_seed: int, week_index: int) -> int:
	var h: int = (maxi(1, base_seed) * 2654435761) ^ ((week_index + 17) * 2246822519)
	h = abs(h)
	return h if h > 0 else 10001

func _resolve_ctx(ctx: Dictionary) -> Dictionary:
	var save_var: Variant = ctx.get("save_manager", null)
	var save_mgr: Object = save_var as Object if (typeof(save_var) == TYPE_OBJECT and is_instance_valid(save_var)) else null
	var ml_var: Variant = ctx.get("mod_loader", null)
	var mod_loader: Node = ml_var as Node if (typeof(ml_var) == TYPE_OBJECT and is_instance_valid(ml_var) and ml_var is Node) else null
	var cat_var: Variant = ctx.get("catalog", null)
	var catalog: Object = cat_var as Object if (typeof(cat_var) == TYPE_OBJECT and is_instance_valid(cat_var)) else _default_catalog
	return {
		"save_manager": save_mgr,
		"mod_loader": mod_loader,
		"catalog": catalog,
	}

func _get_all_known_student_ids(catalog: Object, mod_loader: Node) -> Array[String]:
	var out: Array[String] = []
	if catalog == null or not catalog.has_method(&"get_all_student_ids"):
		return out
	var raw_ids: Variant = catalog.call(&"get_all_student_ids", mod_loader)
	if raw_ids is Array:
		for raw_id in (raw_ids as Array):
			var sid: String = str(raw_id).strip_edges().to_lower()
			if not sid.is_empty() and sid != "arona" and sid != "plana" and not out.has(sid):
				out.append(sid)
	return out

func _build_unlocked_pool(catalog: Object, save_mgr: Object, mod_loader: Node) -> Array[String]:
	var known: Array[String] = _get_all_known_student_ids(catalog, mod_loader)
	var out: Array[String] = []
	for bid in StudentCatalogServiceScript.SCHALE_INITIAL_VISITOR_IDS:
		var clean_b: String = str(bid).strip_edges().to_lower()
		if known.has(clean_b) and not out.has(clean_b):
			out.append(clean_b)
	if save_mgr != null and &"unlocked_hub_students" in save_mgr:
		var unl_var: Variant = save_mgr.get(&"unlocked_hub_students")
		if unl_var is Array:
			for raw_u in (unl_var as Array):
				var uid: String = str(raw_u).strip_edges().to_lower()
				if known.has(uid) and not out.has(uid):
					out.append(uid)
	if mod_loader != null and &"loaded_students" in mod_loader:
		var ls_var: Variant = mod_loader.get(&"loaded_students")
		if ls_var is Dictionary:
			for raw_m in (ls_var as Dictionary).keys():
				var mid: String = str(raw_m).strip_edges().to_lower()
				if known.has(mid) and not out.has(mid):
					out.append(mid)
	out.sort()
	return out

func _get_or_snapshot_weekly_pool(week_index: int, ctx: Dictionary) -> Array[String]:
	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]
	var mod_loader: Node = r["mod_loader"]
	var catalog: Object = r["catalog"]
	var known: Array[String] = _get_all_known_student_ids(catalog, mod_loader)
	var live_pool: Array[String] = _build_unlocked_pool(catalog, save_mgr, mod_loader)

	if save_mgr != null and &"weekly_pool_snapshot" in save_mgr:
		var snap_var: Variant = save_mgr.get(&"weekly_pool_snapshot")
		if snap_var is Dictionary:
			var snap := snap_var as Dictionary
			if snap.has("week") and int(snap.get("week", -1)) == week_index and snap.get("pool") is Array:
				var kept: Array[String] = []
				for raw_s in (snap["pool"] as Array):
					var sid: String = str(raw_s).strip_edges().to_lower()
					if known.has(sid) and not kept.has(sid):
						kept.append(sid)
				kept.sort()
				return kept

		var cur_save_day: int = int(ctx.get("current_day", save_mgr.get(&"schedule_last_day") if &"schedule_last_day" in save_mgr else 1))
		var cur_save_week: int = get_week_index(cur_save_day)
		if (snap_var is Dictionary and (snap_var as Dictionary).is_empty()) or week_index == cur_save_week:
			save_mgr.set(&"weekly_pool_snapshot", {
				"week": maxi(0, week_index),
				"pool": live_pool.duplicate(),
			})
	return live_pool

func _collect_frequent_visitors(ctx: Dictionary) -> Dictionary:
	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]
	var mod_loader: Node = r["mod_loader"]
	var frequent: Dictionary = {}

	# Built-in default: Yuuka becomes a frequent morning/afternoon office visitor once unlocked
	if save_mgr != null and &"unlocked_hub_students" in save_mgr:
		var unl_var: Variant = save_mgr.get(&"unlocked_hub_students")
		if unl_var is Array:
			for raw_uid in (unl_var as Array):
				if str(raw_uid).strip_edges().to_lower() == "yuuka":
					frequent["yuuka"] = ["MORNING", "AFTERNOON"]
					break

	if mod_loader != null and &"loaded_student_extras" in mod_loader:
		var extras_var: Variant = mod_loader.get(&"loaded_student_extras")
		if extras_var is Dictionary:
			for raw_sid in (extras_var as Dictionary).keys():
				var sid: String = str(raw_sid).strip_edges().to_lower()
				if sid.is_empty() or sid == "arona" or sid == "plana":
					continue
				var ex_var: Variant = (extras_var as Dictionary)[raw_sid]
				if ex_var is Dictionary:
					var ex_dict := ex_var as Dictionary
					if ex_dict.has("frequent_office_visitor"):
						if not bool(ex_dict["frequent_office_visitor"]):
							frequent.erase(sid)
						else:
							var ses_list: Array[String] = DAYTIME_SESSIONS.duplicate()
							if ex_dict.has("frequent_sessions") and ex_dict["frequent_sessions"] is Array:
								var custom_ses: Array[String] = []
								for rs in (ex_dict["frequent_sessions"] as Array):
									var cs: String = normalize_session(str(rs))
									if not custom_ses.has(cs):
										custom_ses.append(cs)
								if not custom_ses.is_empty():
									ses_list = custom_ses
							frequent[sid] = ses_list

	if mod_loader != null and mod_loader.has_method(&"get_loaded_schedule_rules"):
		var rules_var: Variant = mod_loader.call(&"get_loaded_schedule_rules")
		if rules_var is Array:
			for raw_rule in (rules_var as Array):
				if not (raw_rule is Dictionary):
					continue
				var rule := raw_rule as Dictionary
				if str(rule.get("rule_type", "")) != "frequent_visitor":
					continue
				var sid: String = str(rule.get("student_id", "")).strip_edges().to_lower()
				if sid.is_empty() or sid == "arona" or sid == "plana":
					continue
				if not bool(rule.get("enabled", true)):
					frequent.erase(sid)
					continue
				var should_override: bool = bool(rule.get("override_sessions", false))
				var merged: Array[String] = []
				if not should_override and frequent.has(sid) and frequent[sid] is Array:
					for prev_s in (frequent[sid] as Array):
						merged.append(str(prev_s))
				var ses_var: Variant = rule.get("sessions", DAYTIME_SESSIONS)
				if ses_var is Array:
					for rs in (ses_var as Array):
						var cs: String = normalize_session(str(rs))
						if not merged.has(cs):
							merged.append(cs)
				if merged.is_empty():
					merged = DAYTIME_SESSIONS.duplicate()
				frequent[sid] = merged
	return frequent

func _collect_schedule_events(ctx: Dictionary) -> Array[Dictionary]:
	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]
	var mod_loader: Node = r["mod_loader"]
	var events: Array[Dictionary] = []

	if save_mgr != null and &"active_schedule_events" in save_mgr:
		var evs_var: Variant = save_mgr.get(&"active_schedule_events")
		if evs_var is Array:
			for raw_e in (evs_var as Array):
				if raw_e is Dictionary:
					events.append((raw_e as Dictionary).duplicate(true))

	if mod_loader != null and mod_loader.has_method(&"get_loaded_schedule_rules"):
		var rules_var: Variant = mod_loader.call(&"get_loaded_schedule_rules")
		if rules_var is Array:
			for raw_rule in (rules_var as Array):
				if raw_rule is Dictionary and str((raw_rule as Dictionary).get("rule_type", "")) == "schedule_event":
					events.append((raw_rule as Dictionary).duplicate(true))
	return events

func _is_all_daytime_frequent(sid: String, frequent_map: Dictionary) -> bool:
	if not frequent_map.has(sid):
		return false
	var ses_var: Variant = frequent_map[sid]
	if not (ses_var is Array):
		return false
	var arr := ses_var as Array
	for ds in DAYTIME_SESSIONS:
		if not arr.has(ds):
			return false
	return true

func get_student_home_location(student_id: String, ctx: Dictionary = {}) -> String:
	var r := _resolve_ctx(ctx)
	var catalog: Object = r["catalog"]
	var mod_loader: Node = r["mod_loader"]
	var sid: String = student_id.strip_edges().to_lower()
	var prof: Dictionary = catalog.get_student_profile(sid, mod_loader) as Dictionary if (catalog != null and catalog.has_method(&"get_student_profile")) else {}
	var school_id: String = str(prof.get("school", "")).strip_edges().to_upper()
	if school_id.is_empty():
		return "HOME_CAMPUS:KIVOTOS"
	var zones: Array[Dictionary] = WorldMapCatalogScript.get_all_zones(mod_loader)
	for z in zones:
		var z_school: String = str(z.get("school_id", "")).strip_edges().to_upper()
		var z_kind: String = str(z.get("zone_kind", "")).strip_edges().to_upper()
		if z_school == school_id and z_kind == "ACADEMY" and bool(z.get("unlocked", false)):
			var zid: String = str(z.get("zone_id", "")).strip_edges().to_lower()
			if not zid.is_empty():
				return zid
	return "HOME_CAMPUS:%s" % school_id

func _normalize_location_query(zone_id_or_location: String, mod_loader: Node) -> String:
	var trimmed: String = zone_id_or_location.strip_edges()
	if trimmed.is_empty():
		return ""
	var up: String = trimmed.to_upper()
	if up == OFFICE_LOCATION_ID:
		return OFFICE_LOCATION_ID
	if up.begins_with("HOME_CAMPUS:") or up.begins_with("EN_ROUTE:"):
		return up
	var clean_id: String = trimmed.to_lower()
	var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(clean_id, mod_loader)
	if not zdef.is_empty() and bool(zdef.get("is_office_zone", false)):
		return OFFICE_LOCATION_ID
	return clean_id

func get_weekly_base_table(week_index: int, ctx: Dictionary = {}) -> Array[Array]:
	var clean_week: int = maxi(0, week_index)
	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]
	var full_pool: Array[String] = _get_or_snapshot_weekly_pool(clean_week, ctx)
	var frequent_map: Dictionary = _collect_frequent_visitors(ctx)

	var rotating_pool: Array[String] = []
	for sid in full_pool:
		if not _is_all_daytime_frequent(sid, frequent_map):
			rotating_pool.append(sid)

	var table: Array[Array] = []
	for _slot_idx in range(21):
		var empty_slot: Array[String] = []
		table.append(empty_slot)

	if rotating_pool.is_empty():
		return table

	var met_map: Dictionary = {}
	if save_mgr != null and &"office_met_last_week" in save_mgr:
		var raw_met: Variant = save_mgr.get(&"office_met_last_week")
		if raw_met is Dictionary:
			for k in (raw_met as Dictionary).keys():
				var mw: int = int((raw_met as Dictionary)[k])
				if mw < clean_week:
					met_map[str(k).strip_edges().to_lower()] = mw

	var seed_val: int = 10001
	if save_mgr != null and &"schedule_seed" in save_mgr:
		var raw_seed: int = int(save_mgr.get(&"schedule_seed"))
		if raw_seed > 0:
			seed_val = raw_seed

	var rng := RandomNumberGenerator.new()
	rng.seed = _mix_seed(seed_val, clean_week)

	# Assign deterministic tie-break rank per student after shuffling cleanly
	var shuffled_pool: Array[String] = rotating_pool.duplicate()
	for i in range(shuffled_pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = shuffled_pool[i]
		shuffled_pool[i] = shuffled_pool[j]
		shuffled_pool[j] = tmp

	var order_rank: Dictionary = {}
	for idx in range(shuffled_pool.size()):
		order_rank[shuffled_pool[idx]] = idx

	var assign_counts: Dictionary = {}
	var group_rank: Dictionary = {}
	var last_met_rank: Dictionary = {}
	for sid in rotating_pool:
		assign_counts[sid] = 0
		var mw: int = int(met_map.get(sid, -999))
		last_met_rank[sid] = mw
		group_rank[sid] = 1 if (clean_week > 0 and mw == clean_week - 1) else 0

	var seats_per_slot: int = mini(ROTATING_SLOTS_PER_SESSION, rotating_pool.size())
	var avoid_consecutive_repeat: bool = rotating_pool.size() >= 4

	for day_in_w in range(7):
		for sess_idx in range(3):
			var flat_idx: int = day_in_w * 3 + sess_idx
			var prev_picks: Array = table[flat_idx - 1] if sess_idx > 0 else []
			var slot_picks: Array[String] = []
			for _seat in range(seats_per_slot):
				var candidates: Array[String] = []
				var fallback_candidates: Array[String] = []
				for sid in rotating_pool:
					if slot_picks.has(sid):
						continue
					if avoid_consecutive_repeat and prev_picks.has(sid):
						fallback_candidates.append(sid)
					else:
						candidates.append(sid)
				var pick_from: Array[String] = candidates if not candidates.is_empty() else fallback_candidates
				if pick_from.is_empty():
					break
				pick_from.sort_custom(func(a: String, b: String) -> bool:
					var ga: int = int(group_rank[a])
					var gb: int = int(group_rank[b])
					if ga != gb:
						return ga < gb
					var ca: int = int(assign_counts[a])
					var cb: int = int(assign_counts[b])
					if ca != cb:
						return ca < cb
					var ma: int = int(last_met_rank[a])
					var mb: int = int(last_met_rank[b])
					if ma != mb:
						return ma < mb
					var ra: int = posmod(int(order_rank[a]) + day_in_w * 3 + sess_idx * 5, 997)
					var rb: int = posmod(int(order_rank[b]) + day_in_w * 3 + sess_idx * 5, 997)
					if ra != rb:
						return ra < rb
					return a < b
				)
				var chosen: String = pick_from[0]
				slot_picks.append(chosen)
				assign_counts[chosen] = int(assign_counts[chosen]) + 1
			table[flat_idx] = slot_picks
	return table

func _find_invite_entry(student_id: String, day: int, sess: String, save_mgr: Object) -> Dictionary:
	if save_mgr == null or not (&"pending_office_invites" in save_mgr):
		return {}
	var raw_var: Variant = save_mgr.get(&"pending_office_invites")
	if not (raw_var is Array):
		return {}
	var clean_day: int = maxi(1, day)
	for item in (raw_var as Array):
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		if str(d.get("student_id", "")).strip_edges().to_lower() == student_id and int(d.get("day", -1)) == clean_day and normalize_session(str(d.get("session", ""))) == sess:
			return d
	return {}

func _event_matches(ev: Dictionary, student_id: String, day: int, sess: String) -> bool:
	if str(ev.get("student_id", "")).strip_edges().to_lower() != student_id:
		return false
	var s_day: int = maxi(1, int(ev.get("start_day", 1)))
	var e_day: int = maxi(s_day, int(ev.get("end_day", s_day)))
	if day < s_day or day > e_day:
		return false
	var ses_var: Variant = ev.get("sessions", [])
	if not (ses_var is Array) or (ses_var as Array).is_empty():
		return is_daytime_session(sess)
	for rs in (ses_var as Array):
		if normalize_session(str(rs)) == sess:
			return true
	return false

func _resolve_student_state(
	student_id: String,
	day: int,
	time_of_day: String,
	ctx: Dictionary,
	precomputed: Dictionary = {}
) -> Dictionary:
	var sid: String = student_id.strip_edges().to_lower()
	if sid.is_empty() or sid == "arona" or sid == "plana":
		return {"location": "", "layer": ""}

	var clean_day: int = maxi(1, day)
	var sess: String = normalize_session(time_of_day)
	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]

	# Layer 1: MomoTalk Invite for (day, sess)
	var inv: Dictionary = _find_invite_entry(sid, clean_day, sess, save_mgr)
	if not inv.is_empty():
		var inv_st: String = str(inv.get("status", "EN_ROUTE")).strip_edges().to_upper()
		if inv_st == "ARRIVED":
			return {"location": OFFICE_LOCATION_ID, "layer": "invited_arrived"}
		return {"location": EN_ROUTE_OFFICE_ID, "layer": "en_route", "remaining_seconds": float(inv.get("remaining_seconds", 0.0))}

	# Layer 2: Multi-day Schedule Events
	var events: Array[Dictionary] = precomputed["events"] if precomputed.has("events") else _collect_schedule_events(ctx)
	for ev in events:
		if _event_matches(ev, sid, clean_day, sess):
			var t_loc: String = str(ev.get("target_location", OFFICE_LOCATION_ID)).strip_edges()
			if t_loc.to_upper() == OFFICE_LOCATION_ID:
				t_loc = OFFICE_LOCATION_ID
			elif t_loc.to_upper().begins_with("HOME_CAMPUS:"):
				t_loc = "HOME_CAMPUS:" + t_loc.substr(12).strip_edges().to_upper()
			else:
				t_loc = t_loc.to_lower()
			return {"location": t_loc, "layer": "event_locked"}

	# Layer 3: Frequent Office Visitors
	var frequent_map: Dictionary = precomputed["frequent"] if precomputed.has("frequent") else _collect_frequent_visitors(ctx)
	if frequent_map.has(sid) and frequent_map[sid] is Array:
		if (frequent_map[sid] as Array).has(sess):
			return {"location": OFFICE_LOCATION_ID, "layer": "frequent"}

	# Layer 4: 21-Slot Daytime Weekly Base Schedule
	if is_daytime_session(sess):
		var week_idx: int = get_week_index(clean_day)
		var slot_idx: int = get_day_in_week(clean_day) * 3 + DAYTIME_SESSIONS.find(sess)
		var table: Array[Array] = precomputed["table"] if precomputed.has("table") else get_weekly_base_table(week_idx, ctx)
		if slot_idx >= 0 and slot_idx < table.size() and (table[slot_idx] as Array).has(sid):
			return {"location": OFFICE_LOCATION_ID, "layer": "scheduled"}

	# Layer 5: Home Academy / Campus
	var home_loc: String = get_student_home_location(sid, ctx)
	return {"location": home_loc, "layer": "home_default"}

func get_student_location(student_id: String, day: int, time_of_day: String, ctx: Dictionary = {}) -> String:
	var st: Dictionary = _resolve_student_state(student_id, day, time_of_day, ctx)
	return str(st.get("location", ""))

func get_zone_students(zone_id: String, day: int, time_of_day: String, ctx: Dictionary = {}) -> Dictionary:
	var r := _resolve_ctx(ctx)
	var catalog: Object = r["catalog"]
	var mod_loader: Node = r["mod_loader"]
	var clean_day: int = maxi(1, day)
	var sess: String = normalize_session(time_of_day)
	var target_loc: String = _normalize_location_query(zone_id, mod_loader)

	var invited_arrived: Array[String] = []
	var event_locked: Array[String] = []
	var frequent: Array[String] = []
	var scheduled: Array[String] = []
	var home_default: Array[String] = []
	var en_route: Array[Dictionary] = []

	var week_idx: int = get_week_index(clean_day)
	var precomputed: Dictionary = {
		"events": _collect_schedule_events(ctx),
		"frequent": _collect_frequent_visitors(ctx),
		"table": get_weekly_base_table(week_idx, ctx) if is_daytime_session(sess) else [],
	}

	var all_students: Array[String] = _get_all_known_student_ids(catalog, mod_loader)
	for sid in all_students:
		var st: Dictionary = _resolve_student_state(sid, clean_day, sess, ctx, precomputed)
		var loc: String = str(st.get("location", ""))
		var layer: String = str(st.get("layer", ""))
		if layer == "en_route":
			en_route.append({
				"student_id": sid,
				"remaining_seconds": float(st.get("remaining_seconds", 0.0)),
			})
			continue
		if target_loc.is_empty() or loc != target_loc:
			continue
		match layer:
			"invited_arrived":
				invited_arrived.append(sid)
			"event_locked":
				event_locked.append(sid)
			"frequent":
				frequent.append(sid)
			"scheduled":
				scheduled.append(sid)
			"home_default":
				home_default.append(sid)

	var all_present: Array[String] = []
	for bucket in [invited_arrived, event_locked, frequent, scheduled, home_default]:
		for sid in bucket:
			if not all_present.has(sid):
				all_present.append(sid)

	return {
		"all_present": all_present,
		"invited_arrived": invited_arrived,
		"event_locked": event_locked,
		"frequent": frequent,
		"scheduled": scheduled,
		"home_default": home_default,
		"en_route": en_route,
	}

func get_day_office_schedule(day: int, ctx: Dictionary = {}) -> Dictionary:
	var clean_day: int = maxi(1, day)
	var out: Dictionary = {}
	for sess in ALL_SESSIONS:
		var zres: Dictionary = get_zone_students(OFFICE_LOCATION_ID, clean_day, sess, ctx)
		var arr_var: Variant = zres.get("all_present", [])
		var copy_arr: Array[String] = []
		if arr_var is Array:
			for raw_s in (arr_var as Array):
				copy_arr.append(str(raw_s))
		out[sess] = copy_arr
	return out

func can_invite_student(student_id: String, day: int, time_of_day: String, ctx: Dictionary = {}) -> Dictionary:
	var sid: String = student_id.strip_edges().to_lower()
	if sid.is_empty() or sid == "arona" or sid == "plana":
		return {"ok": false, "reason": "INVALID_STUDENT", "remaining_seconds": 0.0}
	var clean_day: int = maxi(1, day)
	var sess: String = normalize_session(time_of_day)
	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]

	var st: Dictionary = _resolve_student_state(sid, clean_day, sess, ctx)
	var loc: String = str(st.get("location", ""))
	if loc == OFFICE_LOCATION_ID:
		return {"ok": false, "reason": "ALREADY_AT_OFFICE", "remaining_seconds": 0.0}
	if loc == EN_ROUTE_OFFICE_ID:
		return {"ok": false, "reason": "EN_ROUTE", "remaining_seconds": float(st.get("remaining_seconds", 0.0))}

	var remaining_invites: int = DAILY_INVITE_LIMIT
	if save_mgr != null and save_mgr.has_method(&"get_remaining_daily_invites"):
		remaining_invites = int(save_mgr.call(&"get_remaining_daily_invites", clean_day, DAILY_INVITE_LIMIT))
	if remaining_invites <= 0:
		return {"ok": false, "reason": "DAILY_LIMIT_REACHED", "remaining_seconds": 0.0}

	return {"ok": true, "reason": "OK", "remaining_seconds": 0.0}

func submit_office_invite(
	student_id: String,
	day: int,
	time_of_day: String,
	ctx: Dictionary = {},
	delay_override: float = -1.0
) -> Dictionary:
	var check_res: Dictionary = can_invite_student(student_id, day, time_of_day, ctx)
	if not bool(check_res.get("ok", false)):
		return check_res
	var sid: String = student_id.strip_edges().to_lower()
	var clean_day: int = maxi(1, day)
	var sess: String = normalize_session(time_of_day)
	var delay: float = maxf(0.0, delay_override) if delay_override >= 0.0 else INVITE_ARRIVAL_DELAY_SEC

	var r := _resolve_ctx(ctx)
	var save_mgr: Object = r["save_manager"]
	var remaining_invites: int = DAILY_INVITE_LIMIT - 1
	var inv_entry: Dictionary = {
		"student_id": sid,
		"day": clean_day,
		"session": sess,
		"remaining_seconds": delay,
		"status": "ARRIVED" if delay <= 0.0 else "EN_ROUTE",
	}
	if save_mgr != null:
		if save_mgr.has_method(&"record_daily_invite_used"):
			save_mgr.call(&"record_daily_invite_used", clean_day)
		if save_mgr.has_method(&"add_pending_office_invite"):
			var res_entry: Variant = save_mgr.call(&"add_pending_office_invite", sid, clean_day, sess, delay)
			if res_entry is Dictionary and not (res_entry as Dictionary).is_empty():
				inv_entry = res_entry as Dictionary
		if save_mgr.has_method(&"get_remaining_daily_invites"):
			remaining_invites = int(save_mgr.call(&"get_remaining_daily_invites", clean_day, DAILY_INVITE_LIMIT))

	return {
		"ok": true,
		"reason": "INVITED",
		"student_id": sid,
		"status": str(inv_entry.get("status", "EN_ROUTE")),
		"remaining_seconds": float(inv_entry.get("remaining_seconds", delay)),
		"remaining_daily_invites": remaining_invites,
	}
