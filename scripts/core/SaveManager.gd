# scripts/core/SaveManager.gd
extends Node

signal game_saved(slot: int)
signal game_loaded(slot: int)
signal save_deleted(slot: int)

const FALLBACK_SAVE_DIR: String = "user://saves"
const AUTOSAVE_SLOT: int = 0
const MANUAL_SLOT_IDS: Array[int] = [1, 2, 3]
const DAILY_INVITE_LIMIT: int = 2
const DEFAULT_LEGACY_SCHEDULE_SEED: int = 10001

var save_dir: String = ""
var current_slot: int = 1
var autosave_enabled: bool = true
var track_playtime: bool = false
var _fallback_warned: bool = false
var _suppress_autosave_signal: bool = false
var is_deserializing: bool = false

# Autoload / Dependency references (injected or resolved via tree)
var day_cycle_manager: Node = null
var event_bus: Node = null

# Registered data models (e.g. StudentData instances keyed by student_id)
var students: Dictionary = {}

# Game state fields
var current_day: int = 1
var current_hour: float = 7.0
var current_ap: int = 100
var max_ap: int = 100
var credits: int = 0
var bonds: Dictionary = {}
var bonds_exp: Dictionary = {}
var inventory: Array = []
var unlocked_roguelike_cards: Array[String] = []
var unlocked_skill_variants: Dictionary = {}
var completed_quests: Dictionary = {}
var quest_progress: Dictionary = {}
var last_combat_summary: Dictionary = {}
var current_zone: String = "schale_office"
var playtime: float = 0.0
var unlocked_bond_gates: Dictionary = {}
var student_skins: Dictionary = {}
var active_dining_buffs: Dictionary = {}
var office_comfort_score: int = 500
var claimed_overflow_gift_day: int = 0
var starter_pack_claimed: bool = false
var momotalk_history: Dictionary = {}
var invited_office_students: Array[String] = []
var owned_furniture: Dictionary = {}
var placed_furniture: Array = []
var claimed_daily_checkin_day: int = 0
var unlocked_hub_students: Array[String] = []
var collected_daily_pickups: Dictionary = {}
var claimed_daily_ramen_ap_day: int = 0

# Phase 5 Sub-project 2: Student Schedule & MomoTalk Invites state
var schedule_seed: int = DEFAULT_LEGACY_SCHEDULE_SEED
var office_met_last_week: Dictionary = {}
var office_met_current_week: Dictionary = {"week": 0, "students": []}
var office_attended_sessions: Dictionary = {"day": 1, "sessions": []}
var weekly_pool_snapshot: Dictionary = {}
var schedule_last_day: int = 1
var schedule_last_tod: String = "MORNING"
var active_schedule_events: Array[Dictionary] = []
var pending_office_invites: Array[Dictionary] = []
var daily_invites_used: int = 0
var daily_invites_day: int = 1
var missed_shift_notes: Array[Dictionary] = []

# Phase 5 Sub-project 3: Economy, Comfort Weekly Quota & Zone Quests state
var weekly_work_hours: float = 0.0
var weekly_work_week: int = 0
var last_weekly_penalty_week: int = -1
var pending_weekly_penalty_notice: Dictionary = {}
var active_zone_quests: Dictionary = {}
var completed_zone_quests: Dictionary = {}

func _init() -> void:
	save_dir = get_save_root_dir()

func _ready() -> void:
	_connect_event_bus()

func _process(delta: float) -> void:
	if track_playtime and DisplayServer.get_name() != "headless" and is_inside_tree() and not get_tree().paused:
		playtime += delta

func _exit_tree() -> void:
	_disconnect_event_bus(_get_event_bus())

func get_save_root_dir() -> String:
	var portable_dir: String
	if OS.has_feature("editor"):
		portable_dir = "res://saves"
	else:
		portable_dir = OS.get_executable_path().get_base_dir().path_join("saves")

	if _is_dir_writable(portable_dir):
		return portable_dir

	if not _fallback_warned:
		_fallback_warned = true
		push_warning("SaveManager: Portable save directory '%s' is not writable, falling back to '%s'" % [portable_dir, FALLBACK_SAVE_DIR])
	return FALLBACK_SAVE_DIR

func _is_dir_writable(dir_path: String) -> bool:
	var existed: bool = DirAccess.dir_exists_absolute(dir_path)
	if not existed:
		var mk_err := DirAccess.make_dir_recursive_absolute(dir_path)
		if mk_err != OK:
			return false

	var probe_path: String = dir_path.path_join(".write_probe")
	var probe_file := FileAccess.open(probe_path, FileAccess.WRITE)
	if probe_file == null:
		if not existed:
			DirAccess.remove_absolute(dir_path)
		return false
	probe_file.close()
	DirAccess.remove_absolute(probe_path)

	if not existed:
		DirAccess.remove_absolute(dir_path)
	return true

func set_event_bus(bus: Node) -> void:
	_disconnect_event_bus(_get_event_bus())
	event_bus = bus
	_connect_event_bus()

func _disconnect_event_bus(bus: Node = null) -> void:
	var target_bus: Node = bus if bus != null else event_bus
	if target_bus != null and is_instance_valid(target_bus):
		if target_bus.has_signal("save_requested") and target_bus.save_requested.is_connected(_on_save_requested):
			target_bus.save_requested.disconnect(_on_save_requested)
		if target_bus.has_signal("load_requested") and target_bus.load_requested.is_connected(_on_load_requested):
			target_bus.load_requested.disconnect(_on_load_requested)
		if target_bus.has_signal("item_picked_up") and target_bus.item_picked_up.is_connected(_on_item_picked_up):
			target_bus.item_picked_up.disconnect(_on_item_picked_up)
		if target_bus.has_signal("day_advanced") and target_bus.day_advanced.is_connected(_on_day_advanced):
			target_bus.day_advanced.disconnect(_on_day_advanced)

func _connect_event_bus() -> void:
	var bus = _get_event_bus()
	if bus:
		if bus.has_signal("save_requested") and not bus.save_requested.is_connected(_on_save_requested):
			bus.save_requested.connect(_on_save_requested)
		if bus.has_signal("load_requested") and not bus.load_requested.is_connected(_on_load_requested):
			bus.load_requested.connect(_on_load_requested)
		if bus.has_signal("item_picked_up") and not bus.item_picked_up.is_connected(_on_item_picked_up):
			bus.item_picked_up.connect(_on_item_picked_up)
		if bus.has_signal("day_advanced") and not bus.day_advanced.is_connected(_on_day_advanced):
			bus.day_advanced.connect(_on_day_advanced)

func _on_save_requested() -> void:
	save_game(current_slot)

func _on_load_requested(slot: int) -> void:
	load_game(slot)

func _on_item_picked_up(item_id: String, quantity: int) -> void:
	add_inventory_item(item_id, quantity)

func _on_day_advanced(_day: int, _fatigue: bool) -> void:
	if _suppress_autosave_signal:
		return
	if autosave_enabled and DisplayServer.get_name() != "headless":
		autosave()

func add_inventory_item(item_id: String, quantity: int) -> void:
	if item_id.is_empty() or quantity <= 0:
		return
	for entry in inventory:
		if entry is Dictionary and str(entry.get("id", "")) == item_id:
			entry["qty"] = int(entry.get("qty", 0)) + quantity
			return
	inventory.append({"id": item_id, "qty": quantity})

func add_credits(amount: int) -> int:
	credits += maxi(0, amount)
	var bus := _get_event_bus()
	if bus != null and bus.has_signal("credits_changed"):
		bus.credits_changed.emit(credits)
	return credits

func spend_credits(amount: int) -> bool:
	if amount < 0 or credits < amount:
		return false
	credits -= amount
	var bus := _get_event_bus()
	if bus != null and bus.has_signal("credits_changed"):
		bus.credits_changed.emit(credits)
	return true

func add_furniture_item(furniture_id: String, qty: int = 1) -> void:
	var clean_id: String = furniture_id.strip_edges()
	if clean_id.is_empty() or qty <= 0:
		return
	owned_furniture[clean_id] = maxi(0, int(owned_furniture.get(clean_id, 0))) + qty

func get_furniture_qty(furniture_id: String) -> int:
	return maxi(0, int(owned_furniture.get(furniture_id.strip_edges(), 0)))

func consume_furniture_item(furniture_id: String, qty: int = 1) -> bool:
	var clean_id: String = furniture_id.strip_edges()
	if clean_id.is_empty() or qty <= 0:
		return false
	var have: int = get_furniture_qty(clean_id)
	if have < qty:
		return false
	var remain: int = have - qty
	if remain <= 0:
		owned_furniture.erase(clean_id)
	else:
		owned_furniture[clean_id] = remain
	return true

func get_inventory_counts_dict() -> Dictionary:
	var counts: Dictionary = {}
	for entry in inventory:
		if entry is Dictionary:
			var iid: String = str((entry as Dictionary).get("id", ""))
			var q: int = maxi(0, int((entry as Dictionary).get("qty", 0)))
			if not iid.is_empty() and q > 0:
				counts[iid] = int(counts.get(iid, 0)) + q
	return counts

func apply_inventory_counts_dict(counts: Dictionary) -> void:
	inventory.clear()
	for raw_id in counts.keys():
		var iid: String = str(raw_id)
		var q: int = int(counts[raw_id])
		if not iid.is_empty() and q > 0:
			inventory.append({"id": iid, "qty": q})

func use_ap_drink(day_cycle_override: Node = null) -> Dictionary:
	if get_inventory_item_qty("ap_drink") < 1:
		return {"ok": false, "error": "NO_ITEM"}
	var dcm: Node = day_cycle_override if day_cycle_override != null else _get_day_cycle_manager()
	if dcm == null:
		return {"ok": false, "error": "NO_DAY_CYCLE"}
	var cur_ap: int = int(dcm.get(&"current_ap")) if &"current_ap" in dcm else 0
	var max_ap_val: int = int(dcm.get(&"max_ap")) if &"max_ap" in dcm else 100
	if cur_ap >= max_ap_val:
		return {"ok": false, "error": "AP_FULL"}
	if not consume_inventory_item("ap_drink", 1):
		return {"ok": false, "error": "CONSUME_FAILED"}
	if dcm.has_method(&"restore_ap"):
		dcm.call(&"restore_ap", 30)
	var after_ap: int = int(dcm.get(&"current_ap")) if &"current_ap" in dcm else mini(max_ap_val, cur_ap + 30)
	return {"ok": true, "restored": 30, "current_ap": after_ap}

func claim_daily_checkin(day_cycle_override: Node = null) -> Dictionary:
	var dcm: Node = day_cycle_override if day_cycle_override != null else _get_day_cycle_manager()
	var day_now: int = int(dcm.get(&"current_day")) if (dcm != null and &"current_day" in dcm) else current_day
	if day_now <= 0:
		day_now = 1
	if claimed_daily_checkin_day == day_now:
		return {"ok": false, "already_claimed": true, "day": day_now}
	claimed_daily_checkin_day = day_now
	add_credits(600)
	add_inventory_item("crafting_material", 2)
	add_inventory_item("gift_flower_bouquet", 1)
	return {
		"ok": true,
		"day": day_now,
		"credits": 600,
		"items": {"crafting_material": 2, "gift_flower_bouquet": 1},
	}

func get_inventory_item_qty(item_id: String) -> int:
	if item_id.is_empty():
		return 0
	var total: int = 0
	for entry in inventory:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == item_id:
			total += maxi(0, int((entry as Dictionary).get("qty", 0)))
	return total

func consume_inventory_item(item_id: String, quantity: int = 1) -> bool:
	if item_id.is_empty() or quantity <= 0:
		return false
	if get_inventory_item_qty(item_id) < quantity:
		return false
	var remaining: int = quantity
	var idx: int = inventory.size() - 1
	while idx >= 0 and remaining > 0:
		var entry: Variant = inventory[idx]
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == item_id:
			var cur_qty: int = int((entry as Dictionary).get("qty", 0))
			if cur_qty <= remaining:
				remaining -= cur_qty
				inventory.remove_at(idx)
			else:
				(entry as Dictionary)["qty"] = cur_qty - remaining
				remaining = 0
		idx -= 1
	return true

func get_student_bond_level(student_id: String) -> int:
	return maxi(1, int(bonds.get(student_id, 1)))

func get_student_bond_exp(student_id: String) -> int:
	return maxi(0, int(bonds_exp.get(student_id, 0)))

func set_student_bond(student_id: String, level: int, exp: int) -> void:
	if student_id.is_empty():
		return
	bonds[student_id] = clampi(level, 1, 100)
	bonds_exp[student_id] = maxi(0, exp)

func mark_bond_gate_completed(student_id: String, gate_level: int) -> void:
	if student_id.is_empty() or gate_level <= 0:
		return
	if not unlocked_bond_gates.has(student_id) or not (unlocked_bond_gates[student_id] is Dictionary):
		unlocked_bond_gates[student_id] = {}
	(unlocked_bond_gates[student_id] as Dictionary)[str(gate_level)] = true

func is_bond_gate_completed(student_id: String, gate_level: int) -> bool:
	if student_id.is_empty() or not unlocked_bond_gates.has(student_id):
		return false
	var gdict: Variant = unlocked_bond_gates[student_id]
	if gdict is Dictionary:
		return bool((gdict as Dictionary).get(str(gate_level), (gdict as Dictionary).get(gate_level, false)))
	return false

func get_completed_bond_gates(student_id: String) -> Array[int]:
	var result: Array[int] = []
	if student_id.is_empty() or not unlocked_bond_gates.has(student_id):
		return result
	var gdict: Variant = unlocked_bond_gates[student_id]
	if gdict is Dictionary:
		for raw_k in (gdict as Dictionary).keys():
			if bool((gdict as Dictionary)[raw_k]):
				var lvl: int = int(raw_k)
				if lvl > 0 and not result.has(lvl):
					result.append(lvl)
	result.sort()
	return result

func hydrate_bond_tracker(tracker: Object, student_id: String) -> void:
	if tracker == null or student_id.is_empty():
		return
	var lvl: int = get_student_bond_level(student_id)
	var exp_val: int = get_student_bond_exp(student_id)
	if tracker.has_method("seed_student_bond"):
		tracker.call("seed_student_bond", student_id, lvl, exp_val)
	for gate_lvl in get_completed_bond_gates(student_id):
		if tracker.has_method("complete_bond_quest_gate"):
			tracker.call("complete_bond_quest_gate", student_id, gate_lvl)

func sync_from_bond_tracker(tracker: Object, student_id: String) -> void:
	if tracker == null or student_id.is_empty():
		return
	var lvl: int = 1
	var exp_val: int = 0
	if tracker.has_method("get_bond_level"):
		lvl = int(tracker.call("get_bond_level", student_id))
	if tracker.has_method("get_bond_exp"):
		exp_val = int(tracker.call("get_bond_exp", student_id))
	set_student_bond(student_id, lvl, exp_val)
	if &"_completed_gates" in tracker:
		var gates_map: Variant = tracker.get("_completed_gates")
		if gates_map is Dictionary and (gates_map as Dictionary).has(student_id):
			var student_gates: Variant = (gates_map as Dictionary)[student_id]
			if student_gates is Dictionary:
				for raw_k in (student_gates as Dictionary).keys():
					if bool((student_gates as Dictionary)[raw_k]):
						mark_bond_gate_completed(student_id, int(raw_k))

func set_student_skin(student_id: String, skin_id: String) -> void:
	if student_id.is_empty():
		return
	student_skins[student_id] = skin_id if not skin_id.is_empty() else "default"

func get_student_skin(student_id: String) -> String:
	return str(student_skins.get(student_id, "default"))

func set_dining_buff(target_key: String, buff_data: Dictionary) -> void:
	var clean_key: String = target_key if not target_key.is_empty() else "global"
	active_dining_buffs[clean_key] = buff_data.duplicate(true)

func has_active_dining_buff() -> bool:
	return not active_dining_buffs.is_empty()

func get_dining_buff(student_id: String = "") -> Dictionary:
	var hp_mult: float = 1.0
	var atk_mult: float = 1.0
	var def_mult: float = 1.0
	var labels: PackedStringArray = []
	var items: PackedStringArray = []
	var sources: Array[Dictionary] = []
	if active_dining_buffs.has("global") and active_dining_buffs["global"] is Dictionary:
		sources.append(active_dining_buffs["global"] as Dictionary)
	if not student_id.is_empty() and active_dining_buffs.has(student_id) and active_dining_buffs[student_id] is Dictionary:
		sources.append(active_dining_buffs[student_id] as Dictionary)
	if sources.is_empty() and student_id.is_empty():
		for key in active_dining_buffs:
			if active_dining_buffs[key] is Dictionary:
				sources.append(active_dining_buffs[key] as Dictionary)
	for entry in sources:
		hp_mult += float(entry.get("hp_mult", 1.0)) - 1.0
		atk_mult += float(entry.get("atk_mult", 1.0)) - 1.0
		def_mult += float(entry.get("def_mult", 1.0)) - 1.0
		var lbl: String = str(entry.get("label", ""))
		if not lbl.is_empty():
			labels.append(lbl)
		var iname: String = str(entry.get("item_name", entry.get("item_id", "")))
		if not iname.is_empty():
			items.append(iname)
	return {
		"active": not sources.is_empty(),
		"hp_mult": maxf(1.0, hp_mult),
		"atk_mult": maxf(1.0, atk_mult),
		"def_mult": maxf(1.0, def_mult),
		"label": "; ".join(labels),
		"items": ", ".join(items),
	}

func consume_dining_buffs() -> Dictionary:
	var snap: Dictionary = active_dining_buffs.duplicate(true)
	active_dining_buffs.clear()
	return snap

func grant_starter_pack_if_needed() -> bool:
	if starter_pack_claimed:
		return false
	starter_pack_claimed = true
	if not inventory.is_empty():
		return false
	add_inventory_item("whale_plushie", 1)
	add_inventory_item("cycling_gloves", 1)
	add_inventory_item("gift_flower_bouquet", 2)
	add_inventory_item("parfait", 2)
	add_inventory_item("bento", 1)
	add_inventory_item("ramen", 1)
	add_inventory_item("crafting_material", 3)
	add_inventory_item("ap_drink", 1)
	add_inventory_item("wood", 4)
	add_inventory_item("fabric", 3)
	add_inventory_item("steel", 2)
	add_furniture_item("potted_ficus", 1)
	if credits < 600:
		credits = 600
	return true

func craft_gift_item(item_id: String, material_cost: int = 1, credit_cost: int = 150) -> Dictionary:
	if item_id.is_empty():
		return {"ok": false, "error": "INVALID_ITEM"}
	var mat_need: int = maxi(0, material_cost)
	var cr_need: int = maxi(0, credit_cost)
	if credits < cr_need:
		return {"ok": false, "error": "Không đủ Credits (cần %d)" % cr_need}
	var mat_have: int = get_inventory_item_qty("crafting_material")
	if mat_need > 0 and mat_have < mat_need:
		return {"ok": false, "error": "Không đủ Nguyên liệu chế tạo (cần %d)" % mat_need}
	if mat_need > 0 and not consume_inventory_item("crafting_material", mat_need):
		return {"ok": false, "error": "Không thể trừ nguyên liệu"}
	credits = maxi(0, credits - cr_need)
	var bus := _get_event_bus()
	if bus != null and bus.has_signal("credits_changed"):
		bus.credits_changed.emit(credits)
	add_inventory_item(item_id, 1)
	return {"ok": true, "item_id": item_id, "credits": credits}

func record_momotalk_reply(student_id: String, thread_id: String, reply_id: String) -> bool:
	if student_id.is_empty() or thread_id.is_empty() or reply_id.is_empty():
		return false
	var st_dict: Dictionary = {}
	if momotalk_history.has(student_id) and momotalk_history[student_id] is Dictionary:
		st_dict = momotalk_history[student_id]
	else:
		momotalk_history[student_id] = st_dict
	var is_first: bool = not st_dict.has(thread_id)
	st_dict[thread_id] = reply_id
	return is_first

func get_momotalk_reply(student_id: String, thread_id: String) -> String:
	if not momotalk_history.has(student_id) or not (momotalk_history[student_id] is Dictionary):
		return ""
	return str((momotalk_history[student_id] as Dictionary).get(thread_id, ""))

func invite_student_to_office(student_id: String) -> void:
	if student_id.is_empty():
		return
	invited_office_students.erase(student_id)
	invited_office_students.push_front(student_id)

func clear_invited_office_students() -> void:
	invited_office_students.clear()

func get_remaining_daily_invites(day: int, limit: int = DAILY_INVITE_LIMIT) -> int:
	var clean_day: int = maxi(1, day)
	if daily_invites_day != clean_day:
		return maxi(0, limit)
	return maxi(0, limit - maxi(0, daily_invites_used))

func record_daily_invite_used(day: int) -> void:
	var clean_day: int = maxi(1, day)
	if daily_invites_day != clean_day:
		daily_invites_day = clean_day
		daily_invites_used = 0
	daily_invites_used += 1

func add_pending_office_invite(student_id: String, day: int, session: String, delay_seconds: float = 10.0) -> Dictionary:
	var sid: String = student_id.strip_edges().to_lower()
	var sess: String = session.strip_edges().to_upper()
	var clean_day: int = maxi(1, day)
	var rem: float = maxf(0.0, delay_seconds)
	var st: String = "ARRIVED" if rem <= 0.0 else "EN_ROUTE"
	if sid.is_empty() or sess.is_empty():
		return {}
	for i in range(pending_office_invites.size()):
		var entry: Dictionary = pending_office_invites[i]
		if str(entry.get("student_id", "")).strip_edges().to_lower() == sid and int(entry.get("day", -1)) == clean_day and str(entry.get("session", "")).to_upper() == sess:
			entry["remaining_seconds"] = rem
			entry["status"] = st
			return entry.duplicate(true)
	var new_entry: Dictionary = {
		"student_id": sid,
		"day": clean_day,
		"session": sess,
		"remaining_seconds": rem,
		"status": st,
	}
	pending_office_invites.append(new_entry)
	return new_entry.duplicate(true)

func prune_expired_office_invites(day: int, session: String) -> int:
	var clean_day: int = maxi(1, day)
	var clean_sess: String = session.strip_edges().to_upper()
	var kept: Array[Dictionary] = []
	var removed: int = 0
	for entry in pending_office_invites:
		if int(entry.get("day", -1)) == clean_day and str(entry.get("session", "")).to_upper() == clean_sess:
			kept.append(entry)
		else:
			removed += 1
	pending_office_invites = kept
	return removed

func rollover_met_week_if_needed(new_week_index: int) -> bool:
	var target_week: int = maxi(0, new_week_index)
	var tracked_week: int = int(office_met_current_week.get("week", 0))
	if target_week <= tracked_week:
		return false
	var cur_students_var: Variant = office_met_current_week.get("students", [])
	if cur_students_var is Array:
		for raw_sid in (cur_students_var as Array):
			var sid: String = str(raw_sid).strip_edges().to_lower()
			if not sid.is_empty():
				var prev_w: int = int(office_met_last_week.get(sid, -999))
				if tracked_week > prev_w:
					office_met_last_week[sid] = tracked_week
	office_met_current_week = {"week": target_week, "students": []}
	if not weekly_pool_snapshot.is_empty() and int(weekly_pool_snapshot.get("week", -1)) < target_week:
		weekly_pool_snapshot.clear()
	return true

func record_office_met_students(week_index: int, student_ids: Array) -> void:
	var target_week: int = maxi(0, week_index)
	rollover_met_week_if_needed(target_week)
	if int(office_met_current_week.get("week", -1)) != target_week:
		return
	var arr: Array = []
	var cur_var: Variant = office_met_current_week.get("students", [])
	if cur_var is Array:
		arr = (cur_var as Array).duplicate()
	for raw_sid in student_ids:
		var sid: String = str(raw_sid).strip_edges().to_lower()
		if not sid.is_empty() and not arr.has(sid):
			arr.append(sid)
	office_met_current_week["students"] = arr

func record_office_session_attended(day: int, session: String) -> void:
	var clean_day: int = maxi(1, day)
	var clean_sess: String = session.strip_edges().to_upper()
	if clean_sess.is_empty():
		return
	if int(office_attended_sessions.get("day", -1)) != clean_day:
		office_attended_sessions = {"day": clean_day, "sessions": []}
	var sess_arr: Array = []
	var cur_var: Variant = office_attended_sessions.get("sessions", [])
	if cur_var is Array:
		sess_arr = (cur_var as Array).duplicate()
	if not sess_arr.has(clean_sess):
		sess_arr.append(clean_sess)
	office_attended_sessions["sessions"] = sess_arr

func was_office_session_attended(day: int, session: String) -> bool:
	var clean_day: int = maxi(1, day)
	var clean_sess: String = session.strip_edges().to_upper()
	if int(office_attended_sessions.get("day", -1)) != clean_day:
		return false
	var cur_var: Variant = office_attended_sessions.get("sessions", [])
	return (cur_var is Array) and (cur_var as Array).has(clean_sess)

func add_missed_shift_note(student_id: String, day: int, session: String, text: String) -> void:
	var sid: String = student_id.strip_edges().to_lower()
	var clean_day: int = maxi(1, day)
	var clean_sess: String = session.strip_edges().to_upper()
	if sid.is_empty():
		return
	for existing in missed_shift_notes:
		if str(existing.get("student_id", "")) == sid and int(existing.get("day", -1)) == clean_day and str(existing.get("session", "")) == clean_sess:
			return
	missed_shift_notes.append({
		"student_id": sid,
		"day": clean_day,
		"session": clean_sess,
		"text": text,
		"read": false,
	})
	while missed_shift_notes.size() > 5:
		missed_shift_notes.remove_at(0)

func consume_unread_missed_shift_notes() -> Array[Dictionary]:
	var unread: Array[Dictionary] = []
	for entry in missed_shift_notes:
		if not bool(entry.get("read", false)):
			unread.append(entry.duplicate(true))
			entry["read"] = true
	return unread

func add_schedule_event(event_dict: Dictionary) -> void:
	var sid: String = str(event_dict.get("student_id", "")).strip_edges().to_lower()
	var s_day: int = maxi(1, int(event_dict.get("start_day", 1)))
	var e_day: int = maxi(s_day, int(event_dict.get("end_day", s_day)))
	if sid.is_empty():
		return
	var ev_id: String = str(event_dict.get("event_id", "ev_%s_%d" % [sid, s_day])).strip_edges()
	var raw_loc: String = str(event_dict.get("target_location", "SCHALE_OFFICE")).strip_edges()
	var norm_loc: String = "SCHALE_OFFICE"
	if not raw_loc.is_empty():
		var up_loc: String = raw_loc.to_upper()
		if up_loc == "SCHALE_OFFICE":
			norm_loc = "SCHALE_OFFICE"
		elif up_loc.begins_with("HOME_CAMPUS:"):
			norm_loc = "HOME_CAMPUS:" + up_loc.substr(12).strip_edges()
		else:
			norm_loc = raw_loc.to_lower()
	var clean_sessions: Array[String] = []
	var ses_var: Variant = event_dict.get("sessions", [])
	if ses_var is Array:
		for raw_s in (ses_var as Array):
			var cs: String = str(raw_s).strip_edges().to_upper()
			if not cs.is_empty() and not clean_sessions.has(cs):
				clean_sessions.append(cs)
	var normalized: Dictionary = {
		"event_id": ev_id,
		"student_id": sid,
		"target_location": norm_loc,
		"start_day": s_day,
		"end_day": e_day,
		"sessions": clean_sessions,
		"note": str(event_dict.get("note", "")),
	}
	for i in range(active_schedule_events.size()):
		if str(active_schedule_events[i].get("event_id", "")) == ev_id:
			active_schedule_events[i] = normalized
			return
	active_schedule_events.append(normalized)

func clear_schedule_events() -> void:
	active_schedule_events.clear()

func _hour_to_time_of_day(hour_val: float) -> String:
	if hour_val >= 22.0 or hour_val < 7.0:
		return "NIGHT"
	elif hour_val < 12.0:
		return "MORNING"
	elif hour_val < 18.0:
		return "AFTERNOON"
	return "EVENING"

func unlock_roguelike_card(card_id: String) -> bool:
	if card_id.is_empty():
		return false
	if not unlocked_roguelike_cards.has(card_id):
		unlocked_roguelike_cards.append(card_id)
		return true
	return false

func sync_from_progression(progression_mgr: Object, mission_mgr: Object) -> void:
	if progression_mgr != null and is_instance_valid(progression_mgr):
		if progression_mgr.has_method(&"get_unlocked_roguelike_cards"):
			var cards = progression_mgr.call(&"get_unlocked_roguelike_cards")
			if cards is Array:
				for cid in cards:
					unlock_roguelike_card(str(cid))
		if &"unlocked_skill_variants" in progression_mgr:
			var variants = progression_mgr.get(&"unlocked_skill_variants")
			if variants is Dictionary:
				for sid in variants:
					var dest: Array = unlocked_skill_variants.get(sid, []).duplicate()
					for vid in variants[sid]:
						if not dest.has(vid):
							dest.append(vid)
					unlocked_skill_variants[sid] = dest
	if mission_mgr != null and is_instance_valid(mission_mgr):
		if &"completed_quests" in mission_mgr:
			var cq = mission_mgr.get(&"completed_quests")
			if cq is Dictionary:
				for qid in cq:
					if bool(cq[qid]):
						completed_quests[qid] = true
		if &"quest_progress" in mission_mgr:
			var qp = mission_mgr.get(&"quest_progress")
			if qp is Dictionary:
				for qid in qp:
					quest_progress[qid] = maxi(int(quest_progress.get(qid, 0)), int(qp[qid]))

func sync_to_progression(progression_mgr: Object, mission_mgr: Object) -> void:
	if progression_mgr != null and is_instance_valid(progression_mgr) and progression_mgr.has_method(&"unlock_horizontal_option"):
		for cid in unlocked_roguelike_cards:
			progression_mgr.call(&"unlock_horizontal_option", "", "ROGUELIKE_CARD", str(cid))
		for sid in unlocked_skill_variants:
			var arr = unlocked_skill_variants[sid]
			if arr is Array:
				for vid in arr:
					progression_mgr.call(&"unlock_horizontal_option", str(sid), "SKILL_VARIANT", str(vid))
	if mission_mgr != null and is_instance_valid(mission_mgr):
		if &"completed_quests" in mission_mgr:
			var cq = mission_mgr.get(&"completed_quests")
			if cq is Dictionary:
				for qid in completed_quests:
					if bool(completed_quests[qid]):
						cq[qid] = true
		if &"quest_progress" in mission_mgr:
			var qp = mission_mgr.get(&"quest_progress")
			if qp is Dictionary:
				for qid in quest_progress:
					qp[qid] = maxi(int(qp.get(qid, 0)), int(quest_progress[qid]))

func register_student(student: StudentData) -> void:
	if student and not student.id.is_empty():
		students[student.id] = student
		if not bonds.has(student.id):
			bonds[student.id] = student.bond_level
		if not bonds_exp.has(student.id):
			bonds_exp[student.id] = student.bond_exp

func state_to_json(state: Dictionary) -> String:
	return JSON.stringify(state, "\t")

func json_to_state(json_str: String) -> Dictionary:
	if json_str.strip_edges().is_empty():
		return {}
	var json := JSON.new()
	var err := json.parse(json_str)
	if err != OK:
		return {}
	if json.data is Dictionary:
		return json.data
	return {}

func consume_pending_weekly_penalty_notice() -> Dictionary:
	if pending_weekly_penalty_notice.is_empty():
		return {}
	var snap: Dictionary = pending_weekly_penalty_notice.duplicate(true)
	pending_weekly_penalty_notice.clear()
	return snap

func serialize_game_state() -> Dictionary:
	var dcm = _get_day_cycle_manager()
	var day_val: int = dcm.current_day if dcm else current_day
	var hour_val: float = dcm.current_hour if dcm else current_hour
	var ap_val: int = dcm.current_ap if dcm else current_ap
	var max_ap_val: int = dcm.max_ap if dcm else max_ap

	var bonds_copy = bonds.duplicate(true)
	var bonds_exp_copy = bonds_exp.duplicate(true)
	for student_id in students:
		var student = students[student_id]
		if student is StudentData:
			bonds_copy[student_id] = student.bond_level
			bonds_exp_copy[student_id] = student.bond_exp

	var state: Dictionary = {
		"day": day_val,
		"hour": hour_val,
		"ap": ap_val,
		"max_ap": max_ap_val,
		"credits": credits,
		"bonds": bonds_copy,
		"bonds_exp": bonds_exp_copy,
		"inventory": inventory.duplicate(true),
		"unlocked_roguelike_cards": unlocked_roguelike_cards.duplicate(),
		"unlocked_skill_variants": unlocked_skill_variants.duplicate(true),
		"completed_quests": completed_quests.duplicate(true),
		"quest_progress": quest_progress.duplicate(true),
		"unlocked_bond_gates": unlocked_bond_gates.duplicate(true),
		"student_skins": student_skins.duplicate(true),
		"active_dining_buffs": active_dining_buffs.duplicate(true),
		"office_comfort_score": office_comfort_score,
		"claimed_overflow_gift_day": claimed_overflow_gift_day,
		"starter_pack_claimed": starter_pack_claimed,
		"momotalk_history": momotalk_history.duplicate(true),
		"invited_office_students": invited_office_students.duplicate(),
		"owned_furniture": owned_furniture.duplicate(true),
		"placed_furniture": placed_furniture.duplicate(true),
		"claimed_daily_checkin_day": claimed_daily_checkin_day,
		"unlocked_hub_students": unlocked_hub_students.duplicate(),
		"collected_daily_pickups": collected_daily_pickups.duplicate(true),
		"claimed_daily_ramen_ap_day": claimed_daily_ramen_ap_day,
		"current_zone": current_zone,
		"playtime": playtime,
		"schedule_seed": schedule_seed,
		"office_met_last_week": office_met_last_week.duplicate(true),
		"office_met_current_week": office_met_current_week.duplicate(true),
		"office_attended_sessions": office_attended_sessions.duplicate(true),
		"weekly_pool_snapshot": weekly_pool_snapshot.duplicate(true),
		"schedule_last_day": schedule_last_day,
		"schedule_last_tod": schedule_last_tod,
		"active_schedule_events": _dup_dict_array(active_schedule_events),
		"pending_office_invites": _dup_dict_array(pending_office_invites),
		"daily_invites_used": daily_invites_used,
		"daily_invites_day": daily_invites_day,
		"missed_shift_notes": _dup_dict_array(missed_shift_notes),
		"weekly_work_hours": weekly_work_hours,
		"weekly_work_week": weekly_work_week,
		"last_weekly_penalty_week": last_weekly_penalty_week,
		"pending_weekly_penalty_notice": pending_weekly_penalty_notice.duplicate(true),
		"active_zone_quests": active_zone_quests.duplicate(true),
		"completed_zone_quests": completed_zone_quests.duplicate(true),
	}
	return state

func deserialize_game_state(data: Dictionary) -> bool:
	if data.is_empty():
		return false

	var state_data: Dictionary = data
	if data.has("state") and data["state"] is Dictionary:
		state_data = data["state"]

	var dcm = _get_day_cycle_manager()
	if dcm:
		if state_data.has("day"):
			dcm.current_day = int(state_data["day"])
		if state_data.has("hour"):
			dcm.current_hour = float(state_data["hour"])
		if state_data.has("ap"):
			dcm.current_ap = int(state_data["ap"])
		if state_data.has("max_ap"):
			dcm.max_ap = int(state_data["max_ap"])

	if state_data.has("day"):
		current_day = int(state_data["day"])
	if state_data.has("hour"):
		current_hour = float(state_data["hour"])
	if state_data.has("ap"):
		current_ap = int(state_data["ap"])
	if state_data.has("max_ap"):
		max_ap = int(state_data["max_ap"])
	if state_data.has("credits"):
		credits = int(state_data["credits"])
	if state_data.has("bonds") and state_data["bonds"] is Dictionary:
		bonds = state_data["bonds"].duplicate(true)
		for student_id in bonds:
			if students.has(student_id) and students[student_id] is StudentData:
				students[student_id].bond_level = int(bonds[student_id])
	if state_data.has("bonds_exp") and state_data["bonds_exp"] is Dictionary:
		bonds_exp = state_data["bonds_exp"].duplicate(true)
		for student_id in bonds_exp:
			if students.has(student_id) and students[student_id] is StudentData:
				students[student_id].bond_exp = int(bonds_exp[student_id])
	if state_data.has("inventory") and state_data["inventory"] is Array:
		inventory = state_data["inventory"].duplicate(true)
	unlocked_roguelike_cards.clear()
	if state_data.has("unlocked_roguelike_cards") and state_data["unlocked_roguelike_cards"] is Array:
		for raw_cid in state_data["unlocked_roguelike_cards"]:
			unlock_roguelike_card(str(raw_cid))
	if state_data.has("unlocked_skill_variants") and state_data["unlocked_skill_variants"] is Dictionary:
		unlocked_skill_variants = state_data["unlocked_skill_variants"].duplicate(true)
	else:
		unlocked_skill_variants = {}
	if state_data.has("completed_quests") and state_data["completed_quests"] is Dictionary:
		completed_quests = state_data["completed_quests"].duplicate(true)
	else:
		completed_quests = {}
	if state_data.has("quest_progress") and state_data["quest_progress"] is Dictionary:
		quest_progress = state_data["quest_progress"].duplicate(true)
	else:
		quest_progress = {}
	if state_data.has("unlocked_bond_gates") and state_data["unlocked_bond_gates"] is Dictionary:
		unlocked_bond_gates = state_data["unlocked_bond_gates"].duplicate(true)
	else:
		unlocked_bond_gates = {}
	if state_data.has("student_skins") and state_data["student_skins"] is Dictionary:
		student_skins = state_data["student_skins"].duplicate(true)
	else:
		student_skins = {}
	if state_data.has("active_dining_buffs") and state_data["active_dining_buffs"] is Dictionary:
		active_dining_buffs = state_data["active_dining_buffs"].duplicate(true)
	else:
		active_dining_buffs = {}
	office_comfort_score = int(state_data.get("office_comfort_score", 500))
	claimed_overflow_gift_day = int(state_data.get("claimed_overflow_gift_day", 0))
	starter_pack_claimed = bool(state_data.get("starter_pack_claimed", false))
	if state_data.has("momotalk_history") and state_data["momotalk_history"] is Dictionary:
		momotalk_history = (state_data["momotalk_history"] as Dictionary).duplicate(true)
	else:
		momotalk_history = {}
	invited_office_students.clear()
	if state_data.has("invited_office_students") and state_data["invited_office_students"] is Array:
		for raw_inv_sid in state_data["invited_office_students"]:
			var inv_sid: String = str(raw_inv_sid)
			if not inv_sid.is_empty() and not invited_office_students.has(inv_sid):
				invited_office_students.append(inv_sid)
	owned_furniture.clear()
	if state_data.has("owned_furniture") and state_data["owned_furniture"] is Dictionary:
		for raw_fid in (state_data["owned_furniture"] as Dictionary):
			var q: int = int((state_data["owned_furniture"] as Dictionary)[raw_fid])
			if q > 0 and not str(raw_fid).is_empty():
				owned_furniture[str(raw_fid)] = q
	placed_furniture.clear()
	if state_data.has("placed_furniture") and state_data["placed_furniture"] is Array:
		for raw_p in (state_data["placed_furniture"] as Array):
			if raw_p is Dictionary:
				placed_furniture.append((raw_p as Dictionary).duplicate(true))
	claimed_daily_checkin_day = int(state_data.get("claimed_daily_checkin_day", 0))
	unlocked_hub_students.clear()
	if state_data.has("unlocked_hub_students") and state_data["unlocked_hub_students"] is Array:
		for raw_usid in (state_data["unlocked_hub_students"] as Array):
			var usid: String = str(raw_usid).strip_edges().to_lower()
			if not usid.is_empty() and not unlocked_hub_students.has(usid):
				unlocked_hub_students.append(usid)
	if state_data.has("collected_daily_pickups") and state_data["collected_daily_pickups"] is Dictionary:
		collected_daily_pickups = (state_data["collected_daily_pickups"] as Dictionary).duplicate(true)
	else:
		collected_daily_pickups = {}
	claimed_daily_ramen_ap_day = int(state_data.get("claimed_daily_ramen_ap_day", 0))
	if state_data.has("current_zone"):
		current_zone = str(state_data["current_zone"])
	if state_data.has("playtime"):
		playtime = float(state_data["playtime"])

	var raw_seed: int = int(state_data.get("schedule_seed", DEFAULT_LEGACY_SCHEDULE_SEED))
	schedule_seed = raw_seed if raw_seed > 0 else DEFAULT_LEGACY_SCHEDULE_SEED

	office_met_last_week.clear()
	if state_data.has("office_met_last_week") and state_data["office_met_last_week"] is Dictionary:
		for raw_k in (state_data["office_met_last_week"] as Dictionary):
			var sk: String = str(raw_k).strip_edges().to_lower()
			if not sk.is_empty():
				office_met_last_week[sk] = int((state_data["office_met_last_week"] as Dictionary)[raw_k])

	var fallback_week: int = int((maxi(1, current_day) - 1) / 7)
	office_met_current_week = {"week": fallback_week, "students": []}
	if state_data.has("office_met_current_week") and state_data["office_met_current_week"] is Dictionary:
		var mcw := state_data["office_met_current_week"] as Dictionary
		var cw_students: Array = []
		if mcw.get("students") is Array:
			for raw_s in (mcw["students"] as Array):
				var ss: String = str(raw_s).strip_edges().to_lower()
				if not ss.is_empty() and not cw_students.has(ss):
					cw_students.append(ss)
		office_met_current_week = {
			"week": maxi(0, int(mcw.get("week", fallback_week))),
			"students": cw_students,
		}

	office_attended_sessions = {"day": maxi(1, current_day), "sessions": []}
	if state_data.has("office_attended_sessions") and state_data["office_attended_sessions"] is Dictionary:
		var oas := state_data["office_attended_sessions"] as Dictionary
		var sess_list: Array = []
		if oas.get("sessions") is Array:
			for raw_ses in (oas["sessions"] as Array):
				var cs: String = str(raw_ses).strip_edges().to_upper()
				if not cs.is_empty() and not sess_list.has(cs):
					sess_list.append(cs)
		office_attended_sessions = {
			"day": maxi(1, int(oas.get("day", maxi(1, current_day)))),
			"sessions": sess_list,
		}

	weekly_pool_snapshot.clear()
	if state_data.has("weekly_pool_snapshot") and state_data["weekly_pool_snapshot"] is Dictionary:
		var wps := state_data["weekly_pool_snapshot"] as Dictionary
		if wps.has("pool") and wps["pool"] is Array:
			var snap_pool: Array[String] = []
			for raw_p in (wps["pool"] as Array):
				var sp: String = str(raw_p).strip_edges().to_lower()
				if not sp.is_empty() and not snap_pool.has(sp):
					snap_pool.append(sp)
			weekly_pool_snapshot = {
				"week": maxi(0, int(wps.get("week", fallback_week))),
				"pool": snap_pool,
			}

	schedule_last_day = maxi(1, int(state_data.get("schedule_last_day", maxi(1, current_day))))
	var fallback_tod: String = _hour_to_time_of_day(current_hour)
	schedule_last_tod = str(state_data.get("schedule_last_tod", fallback_tod)).strip_edges().to_upper()
	if schedule_last_tod.is_empty():
		schedule_last_tod = fallback_tod

	active_schedule_events.clear()
	if state_data.has("active_schedule_events") and state_data["active_schedule_events"] is Array:
		for raw_ev in (state_data["active_schedule_events"] as Array):
			if raw_ev is Dictionary:
				add_schedule_event(raw_ev as Dictionary)

	pending_office_invites.clear()
	if state_data.has("pending_office_invites") and state_data["pending_office_invites"] is Array:
		for raw_inv in (state_data["pending_office_invites"] as Array):
			if raw_inv is Dictionary:
				var invd := raw_inv as Dictionary
				var inv_sid: String = str(invd.get("student_id", "")).strip_edges().to_lower()
				var inv_ses: String = str(invd.get("session", "")).strip_edges().to_upper()
				if not inv_sid.is_empty() and not inv_ses.is_empty():
					var rem_sec: float = maxf(0.0, float(invd.get("remaining_seconds", 0.0)))
					var inv_st: String = str(invd.get("status", "ARRIVED" if rem_sec <= 0.0 else "EN_ROUTE")).strip_edges().to_upper()
					if inv_st != "ARRIVED" and inv_st != "EN_ROUTE":
						inv_st = "ARRIVED" if rem_sec <= 0.0 else "EN_ROUTE"
					pending_office_invites.append({
						"student_id": inv_sid,
						"day": maxi(1, int(invd.get("day", current_day))),
						"session": inv_ses,
						"remaining_seconds": rem_sec,
						"status": inv_st,
					})

	daily_invites_used = maxi(0, int(state_data.get("daily_invites_used", 0)))
	daily_invites_day = maxi(1, int(state_data.get("daily_invites_day", maxi(1, current_day))))

	missed_shift_notes.clear()
	if state_data.has("missed_shift_notes") and state_data["missed_shift_notes"] is Array:
		for raw_note in (state_data["missed_shift_notes"] as Array):
			if raw_note is Dictionary:
				var nd := raw_note as Dictionary
				var n_sid: String = str(nd.get("student_id", "")).strip_edges().to_lower()
				if not n_sid.is_empty():
					missed_shift_notes.append({
						"student_id": n_sid,
						"day": maxi(1, int(nd.get("day", current_day))),
						"session": str(nd.get("session", "MORNING")).strip_edges().to_upper(),
						"text": str(nd.get("text", "")),
						"read": bool(nd.get("read", false)),
					})
		while missed_shift_notes.size() > 5:
			missed_shift_notes.remove_at(0)

	weekly_work_hours = maxf(0.0, float(state_data.get("weekly_work_hours", 0.0)))
	if state_data.has("weekly_work_week"):
		weekly_work_week = maxi(0, int(state_data["weekly_work_week"]))
	else:
		weekly_work_week = fallback_week
	if state_data.has("last_weekly_penalty_week"):
		last_weekly_penalty_week = int(state_data["last_weekly_penalty_week"])
	else:
		# Legacy saves missing weekly_work_week must never suffer retroactive weekly penalties
		last_weekly_penalty_week = weekly_work_week - 1
	if state_data.has("pending_weekly_penalty_notice") and state_data["pending_weekly_penalty_notice"] is Dictionary:
		pending_weekly_penalty_notice = (state_data["pending_weekly_penalty_notice"] as Dictionary).duplicate(true)
	else:
		pending_weekly_penalty_notice = {}

	active_zone_quests.clear()
	if state_data.has("active_zone_quests") and state_data["active_zone_quests"] is Dictionary:
		var aq_in := state_data["active_zone_quests"] as Dictionary
		for raw_qid in aq_in.keys():
			var qid: String = str(raw_qid).strip_edges()
			var qv: Variant = aq_in[raw_qid]
			if not qid.is_empty() and qv is Dictionary:
				var qd := qv as Dictionary
				active_zone_quests[qid] = {
					"progress": maxi(0, int(qd.get("progress", 0))),
					"accepted_day": maxi(1, int(qd.get("accepted_day", maxi(1, current_day)))),
					"accepted_week": maxi(0, int(qd.get("accepted_week", fallback_week))),
				}

	completed_zone_quests.clear()
	if state_data.has("completed_zone_quests") and state_data["completed_zone_quests"] is Dictionary:
		var cq_in := state_data["completed_zone_quests"] as Dictionary
		for raw_cqid in cq_in.keys():
			var cqid: String = str(raw_cqid).strip_edges()
			var cqv: Variant = cq_in[raw_cqid]
			if not cqid.is_empty() and cqv is Dictionary:
				var cqd := cqv as Dictionary
				completed_zone_quests[cqid] = {
					"day": maxi(1, int(cqd.get("day", maxi(1, current_day)))),
					"week": maxi(0, int(cqd.get("week", fallback_week))),
					"count": maxi(1, int(cqd.get("count", 1))),
				}

	is_deserializing = true
	var dcm_bus: Node = dcm._get_event_bus() if dcm != null and dcm.has_method("_get_event_bus") else null
	if dcm != null and dcm.has_method("_emit_ap_changed"):
		dcm._emit_ap_changed()
	var bus = _get_event_bus()
	if bus != null:
		if (dcm == null or dcm_bus != bus) and bus.has_signal("ap_changed"):
			bus.ap_changed.emit(current_ap, max_ap)
		if bus.has_signal("day_advanced"):
			_suppress_autosave_signal = true
			bus.day_advanced.emit(current_day, false)
			_suppress_autosave_signal = false
		if bus.has_signal("credits_changed"):
			bus.credits_changed.emit(credits)
		if bus.has_signal("time_changed"):
			var tod_val: String = str(dcm.call(&"get_time_of_day")) if (dcm != null and dcm.has_method(&"get_time_of_day")) else "MORNING"
			var hr_val: float = float(dcm.get(&"current_hour")) if (dcm != null and &"current_hour" in dcm) else current_hour
			bus.time_changed.emit(hr_val, tod_val)
	is_deserializing = false

	return true

func save_game(slot: int) -> bool:
	if not _ensure_save_dir():
		push_error("SaveManager: Failed to create save directory: %s" % save_dir)
		return false

	var state: Dictionary = serialize_game_state()
	var timestamp: int = int(Time.get_unix_time_from_system())

	var payload: Dictionary = {
		"version": 1,
		"metadata": {
			"slot": slot,
			"day": state.get("day", 1),
			"hour": state.get("hour", 7.0),
			"credits": state.get("credits", 0),
			"comfort": state.get("office_comfort_score", 500),
			"zone": state.get("current_zone", "schale_building"),
			"is_autosave": slot == AUTOSAVE_SLOT,
			"playtime": state.get("playtime", 0.0),
			"timestamp": timestamp
		},
		"state": state
	}

	var json_str: String = state_to_json(payload)
	var file_path: String = _get_save_file_path(slot)
	var file = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: Failed to write save file: %s (error %d)" % [file_path, FileAccess.get_open_error()])
		return false

	file.store_string(json_str)
	file.close()

	if slot != AUTOSAVE_SLOT:
		current_slot = slot
	game_saved.emit(slot)
	return true

func autosave() -> bool:
	return save_game(AUTOSAVE_SLOT)

func load_game(slot: int) -> bool:
	var file_path: String = _get_save_file_path(slot)
	if not FileAccess.file_exists(file_path):
		return false

	var file = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_error("SaveManager: Failed to open save file for reading: %s" % file_path)
		return false

	var json_str: String = file.get_as_text()
	file.close()

	var data = json_to_state(json_str)
	if data.is_empty():
		push_error("SaveManager: Corrupted save data in %s" % file_path)
		return false

	var success = deserialize_game_state(data)
	if success:
		if slot != AUTOSAVE_SLOT:
			current_slot = slot
		game_loaded.emit(slot)
	return success

func delete_save(slot: int) -> bool:
	var file_path: String = _get_save_file_path(slot)
	if not FileAccess.file_exists(file_path):
		return false

	var err = DirAccess.remove_absolute(file_path)
	if err == OK:
		save_deleted.emit(slot)
		return true
	return false

func get_save_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(save_dir):
		return result

	var files = DirAccess.get_files_at(save_dir)
	for file_name in files:
		if file_name.begins_with("slot_") and file_name.ends_with(".json"):
			var slot_str = file_name.trim_prefix("slot_").trim_suffix(".json")
			if slot_str.is_valid_int():
				var slot_num = slot_str.to_int()
				var full_path = "%s/%s" % [save_dir, file_name]
				var file = FileAccess.open(full_path, FileAccess.READ)
				if file != null:
					var text = file.get_as_text()
					file.close()
					var data = json_to_state(text)
					var metadata: Dictionary = {}
					if data.has("metadata") and data["metadata"] is Dictionary:
						metadata = data["metadata"]
					var state_dict: Dictionary = data["state"] if (data.has("state") and data["state"] is Dictionary) else {}

					var day_val: int = int(metadata.get("day", state_dict.get("day", data.get("day", 1))))
					var hour_val: float = float(metadata.get("hour", state_dict.get("hour", data.get("hour", 7.0))))
					var credits_val: int = int(metadata.get("credits", state_dict.get("credits", data.get("credits", 0))))
					var comfort_val: int = int(metadata.get("comfort", state_dict.get("office_comfort_score", 500)))
					var zone_val: String = str(metadata.get("zone", state_dict.get("current_zone", data.get("current_zone", "schale_building"))))
					var is_auto_val: bool = bool(metadata.get("is_autosave", slot_num == AUTOSAVE_SLOT))
					var playtime_val: float = float(metadata.get("playtime", state_dict.get("playtime", data.get("playtime", 0.0))))
					var timestamp_val: int = int(metadata.get("timestamp", data.get("timestamp", 0)))

					result.append({
						"slot": slot_num,
						"day": day_val,
						"hour": hour_val,
						"credits": credits_val,
						"comfort": comfort_val,
						"zone": zone_val,
						"is_autosave": is_auto_val,
						"playtime": playtime_val,
						"timestamp": timestamp_val
					})

	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["slot"] < b["slot"])
	return result

func get_slot_summary(slot: int) -> Dictionary:
	for entry in get_save_slots():
		if int(entry.get("slot", -1)) == slot:
			return entry
	return {}

func get_latest_save_slot() -> int:
	var slots: Array[Dictionary] = get_save_slots()
	if slots.is_empty():
		return -1
	var best_slot: int = -1
	var best_ts: int = -1
	for entry in slots:
		var s: int = int(entry.get("slot", -1))
		var ts: int = int(entry.get("timestamp", 0))
		if best_slot < 0 or ts > best_ts or (ts == best_ts and s > best_slot):
			best_slot = s
			best_ts = ts
	return best_slot

func unlock_hub_student(student_id: String) -> bool:
	var clean_id: String = student_id.strip_edges().to_lower()
	if clean_id.is_empty() or unlocked_hub_students.has(clean_id):
		return false
	unlocked_hub_students.append(clean_id)
	return true

func is_hub_student_unlocked(student_id: String) -> bool:
	return unlocked_hub_students.has(student_id.strip_edges().to_lower())

func is_daily_pickup_collected(pickup_id: String, day: int) -> bool:
	var clean_id: String = pickup_id.strip_edges()
	if clean_id.is_empty() or collected_daily_pickups.is_empty():
		return false
	if int(collected_daily_pickups.get("day", -1)) != day:
		return false
	var ids_var: Variant = collected_daily_pickups.get("ids", [])
	if ids_var is Array:
		return (ids_var as Array).has(clean_id)
	return false

func mark_daily_pickup_collected(pickup_id: String, day: int) -> void:
	var clean_id: String = pickup_id.strip_edges()
	if clean_id.is_empty():
		return
	var cur_day: int = int(collected_daily_pickups.get("day", -1))
	var ids_list: Array = []
	if cur_day == day and collected_daily_pickups.get("ids") is Array:
		ids_list = (collected_daily_pickups["ids"] as Array).duplicate()
	if not ids_list.has(clean_id):
		ids_list.append(clean_id)
	collected_daily_pickups = {"day": day, "ids": ids_list}

func reset_to_new_game() -> void:
	current_day = 1
	current_hour = 7.0
	current_ap = 100
	max_ap = 100
	credits = 0
	bonds.clear()
	bonds_exp.clear()
	inventory.clear()
	unlocked_roguelike_cards.clear()
	unlocked_skill_variants.clear()
	completed_quests.clear()
	quest_progress.clear()
	last_combat_summary.clear()
	current_zone = "schale_building"
	playtime = 0.0
	unlocked_bond_gates.clear()
	student_skins.clear()
	active_dining_buffs.clear()
	office_comfort_score = 500
	claimed_overflow_gift_day = 0
	starter_pack_claimed = false
	momotalk_history.clear()
	invited_office_students.clear()
	owned_furniture.clear()
	placed_furniture.clear()
	claimed_daily_checkin_day = 0
	unlocked_hub_students.clear()
	collected_daily_pickups.clear()
	claimed_daily_ramen_ap_day = 0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	schedule_seed = rng.randi_range(10000, 2147483000)
	office_met_last_week.clear()
	office_met_current_week = {"week": 0, "students": []}
	office_attended_sessions = {"day": 1, "sessions": []}
	weekly_pool_snapshot.clear()
	schedule_last_day = 1
	schedule_last_tod = "MORNING"
	active_schedule_events.clear()
	pending_office_invites.clear()
	daily_invites_used = 0
	daily_invites_day = 1
	missed_shift_notes.clear()
	weekly_work_hours = 0.0
	weekly_work_week = 0
	last_weekly_penalty_week = -1
	pending_weekly_penalty_notice.clear()
	active_zone_quests.clear()
	completed_zone_quests.clear()
	current_slot = 1

	for student_id in students:
		var student = students[student_id]
		if student is StudentData:
			student.bond_level = 1
			student.bond_exp = 0

	_suppress_autosave_signal = true
	is_deserializing = true
	var dcm := _get_day_cycle_manager()
	if dcm != null and dcm.has_method(&"reset_cycle"):
		dcm.call(&"reset_cycle")
	var bus := _get_event_bus()
	if bus != null and bus.has_signal("credits_changed"):
		bus.credits_changed.emit(0)
	is_deserializing = false
	_suppress_autosave_signal = false

func _dup_dict_array(src: Array[Dictionary]) -> Array:
	var out: Array = []
	for item in src:
		out.append(item.duplicate(true))
	return out

func _get_save_file_path(slot: int) -> String:
	return save_dir.path_join("slot_%d.json" % slot)

func _ensure_save_dir() -> bool:
	if save_dir.is_empty():
		save_dir = get_save_root_dir()
	if not DirAccess.dir_exists_absolute(save_dir):
		var err = DirAccess.make_dir_recursive_absolute(save_dir)
		return err == OK
	return true

func _get_day_cycle_manager() -> Node:
	if day_cycle_manager != null:
		return day_cycle_manager
	if is_inside_tree():
		return get_node_or_null("/root/DayCycleManager")
	var loop = Engine.get_main_loop() as SceneTree
	if loop and loop.root:
		return loop.root.get_node_or_null("DayCycleManager")
	return null

func _get_event_bus() -> Node:
	if event_bus != null:
		return event_bus
	if is_inside_tree():
		return get_node_or_null("/root/EventBus")
	var loop = Engine.get_main_loop() as SceneTree
	if loop and loop.root:
		return loop.root.get_node_or_null("EventBus")
	return null
