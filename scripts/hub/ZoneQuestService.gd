# scripts/hub/ZoneQuestService.gd
class_name ZoneQuestService
extends RefCounted

const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const StudentScheduleServiceScript := preload("res://scripts/hub/StudentScheduleService.gd")

const BUILTIN_QUESTS: Array[Dictionary] = [
	{
		"quest_id": "schale_angel24_restock",
		"zone_id": "schale_building",
		"giver_npc_id": "angel24_sora",
		"title": "Tiếp tế Kệ hàng Angel 24",
		"description": "Mang giúp Sora 2 Gỗ Sồi Schale (wood) để gia cố quầy kệ cửa hàng.",
		"repeatable": "DAILY",
		"objective_type": "DELIVER_ITEM",
		"target_id": "wood",
		"target_count": 2,
		"rewards": {
			"credits": 280,
			"items": {"crafting_material": 2},
			"bond_student_id": "",
			"bond_exp": 0,
		},
	},
	{
		"quest_id": "abydos_shiba_supplies",
		"zone_id": "abydos_academy",
		"giver_npc_id": "master_shiba",
		"title": "Gia vị & Tiếp tế Quán Shiba Seki",
		"description": "Thu thập 2 điểm vật tư hằng ngày quanh khuôn viên Abydos cho Master Shiba.",
		"repeatable": "DAILY",
		"objective_type": "COLLECT_PICKUP",
		"target_id": "abydos_*",
		"target_count": 2,
		"rewards": {
			"credits": 320,
			"items": {"abydos_spice_pack": 2, "desert_relic": 1},
			"bond_student_id": "",
			"bond_exp": 0,
		},
	},
	{
		"quest_id": "abydos_weekly_patrol",
		"zone_id": "abydos_academy",
		"giver_npc_id": "ayane",
		"title": "Tuần tra Vành đai Sa mạc Abydos",
		"description": "Hoàn thành chiến dịch Vành đai Sa mạc Abydos (abydos_desert_defense) tuần này cùng Ayane.",
		"repeatable": "WEEKLY",
		"objective_type": "CLEAR_DUNGEON",
		"target_id": "abydos_desert_defense",
		"target_count": 1,
		"rewards": {
			"credits": 650,
			"items": {"desert_relic": 2, "rare_alloy": 1},
			"bond_student_id": "ayane",
			"bond_exp": 20,
		},
	},
	{
		"quest_id": "millennium_lab_parts",
		"zone_id": "millennium_tower",
		"giver_npc_id": "yuuka",
		"title": "Thu thập Linh kiện Phòng Lab Seminar",
		"description": "Thu thập 2 điểm vật tư quanh Tháp Millennium (millennium_*) để Yuuka đối chiếu ngân sách trang thiết bị.",
		"repeatable": "DAILY",
		"objective_type": "COLLECT_PICKUP",
		"target_id": "millennium_*",
		"target_count": 2,
		"rewards": {
			"credits": 320,
			"items": {"millennium_microchip": 2, "rare_alloy": 1},
			"bond_student_id": "",
			"bond_exp": 0,
		},
	},
	{
		"quest_id": "trinity_sweet_delivery",
		"zone_id": "trinity_campus",
		"giver_npc_id": "kazusa",
		"title": "Đơn hàng Parfait Hội Đồ Ngọt Trinity",
		"description": "Mang 1 Matcha Parfait Kem tươi (parfait — nấu tại Bếp hoặc mua ở Angel 24) giao cho Kazusa.",
		"repeatable": "DAILY",
		"objective_type": "DELIVER_ITEM",
		"target_id": "parfait",
		"target_count": 1,
		"rewards": {
			"credits": 340,
			"items": {"trinity_black_tea": 2, "trinity_sweets_box": 1},
			"bond_student_id": "",
			"bond_exp": 0,
		},
	},
	{
		"quest_id": "gehenna_gourmet_patrol",
		"zone_id": "gehenna_district",
		"giver_npc_id": "haruna",
		"title": "Hộ tống Đoàn Thẩm Định Ẩm thực Gehenna",
		"description": "Hoàn thành chiến dịch Hộ tống Tiệc Ẩm thực Gehenna (gehenna_gourmet_escort) trong tuần cùng Haruna.",
		"repeatable": "WEEKLY",
		"objective_type": "CLEAR_DUNGEON",
		"target_id": "gehenna_gourmet_escort",
		"target_count": 1,
		"rewards": {
			"credits": 700,
			"items": {"gehenna_hot_spice": 3, "rare_alloy": 1},
			"bond_student_id": "haruna",
			"bond_exp": 20,
		},
	},
]

func get_all_quests(mod_loader_override: Node = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index_by_id: Dictionary = {}
	for q in BUILTIN_QUESTS:
		var qcopy: Dictionary = (q as Dictionary).duplicate(true)
		var qid: String = str(qcopy.get("quest_id", ""))
		index_by_id[qid] = out.size()
		out.append(qcopy)

	var ml: Node = _resolve_mod_loader({"mod_loader": mod_loader_override})
	if ml != null and ml.has_method(&"get_loaded_quests"):
		var raw_mq: Variant = ml.call(&"get_loaded_quests")
		if raw_mq is Dictionary:
			var mq_dict := raw_mq as Dictionary
			var keys: Array = mq_dict.keys()
			keys.sort()
			for k in keys:
				var qv: Variant = mq_dict[k]
				if qv is Dictionary:
					var q_copy: Dictionary = (qv as Dictionary).duplicate(true)
					var qid: String = str(q_copy.get("quest_id", str(k))).strip_edges()
					if qid.is_empty():
						continue
					q_copy["quest_id"] = qid
					if index_by_id.has(qid):
						out[int(index_by_id[qid])] = q_copy
					else:
						index_by_id[qid] = out.size()
						out.append(q_copy)
	return out

func get_quest_def(quest_id: String, mod_loader_override: Node = null) -> Dictionary:
	var clean_id: String = quest_id.strip_edges()
	if clean_id.is_empty():
		return {}
	for q in get_all_quests(mod_loader_override):
		if str(q.get("quest_id", "")) == clean_id:
			return q
	return {}

func is_quest_completed_in_cycle(quest_def: Dictionary, ctx: Dictionary = {}) -> bool:
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"completed_zone_quests" in save_mgr):
		return false
	var cq_var: Variant = save_mgr.get(&"completed_zone_quests")
	if not (cq_var is Dictionary):
		return false
	var qid: String = str(quest_def.get("quest_id", ""))
	if qid.is_empty() or not (cq_var as Dictionary).has(qid):
		return false
	var rec_var: Variant = (cq_var as Dictionary)[qid]
	if not (rec_var is Dictionary):
		return false
	var rec := rec_var as Dictionary
	var rep: String = str(quest_def.get("repeatable", "DAILY")).strip_edges().to_upper()
	var dt: Dictionary = _resolve_day_and_week(ctx)
	var cur_day: int = int(dt["day"])
	var cur_week: int = int(dt["week"])
	match rep:
		"ONCE":
			return true
		"WEEKLY":
			return cur_week <= int(rec.get("week", -1))
		_:
			return cur_day <= int(rec.get("day", -1))

func get_quest_progress(quest_id: String, ctx: Dictionary = {}) -> int:
	var ml: Node = _resolve_mod_loader(ctx)
	var qdef: Dictionary = get_quest_def(quest_id, ml)
	if qdef.is_empty():
		return 0
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null:
		return 0
	var target_count: int = maxi(1, int(qdef.get("target_count", 1)))
	var obj_type: String = str(qdef.get("objective_type", "")).strip_edges().to_upper()
	if obj_type == "DELIVER_ITEM":
		var tid: String = str(qdef.get("target_id", "")).strip_edges()
		var have: int = int(save_mgr.call(&"get_inventory_item_qty", tid)) if save_mgr.has_method(&"get_inventory_item_qty") else 0
		return mini(target_count, maxi(0, have))

	var aq_var: Variant = save_mgr.get(&"active_zone_quests") if &"active_zone_quests" in save_mgr else {}
	if aq_var is Dictionary and (aq_var as Dictionary).has(quest_id):
		var aentry: Variant = (aq_var as Dictionary)[quest_id]
		if aentry is Dictionary:
			return mini(target_count, maxi(0, int((aentry as Dictionary).get("progress", 0))))
	return 0

func is_quest_ready(quest_id: String, ctx: Dictionary = {}) -> bool:
	var ml: Node = _resolve_mod_loader(ctx)
	var qdef: Dictionary = get_quest_def(quest_id, ml)
	if qdef.is_empty():
		return false
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"active_zone_quests" in save_mgr):
		return false
	var aq_var: Variant = save_mgr.get(&"active_zone_quests")
	if not (aq_var is Dictionary) or not (aq_var as Dictionary).has(quest_id):
		return false
	var target_count: int = maxi(1, int(qdef.get("target_count", 1)))
	return get_quest_progress(quest_id, ctx) >= target_count

func get_available_quests_for_npc(npc_id: String, ctx: Dictionary = {}) -> Array[Dictionary]:
	var clean_npc: String = npc_id.strip_edges().to_lower()
	if clean_npc.is_empty():
		return []
	var save_mgr: Node = _resolve_save_manager(ctx)
	var ml: Node = _resolve_mod_loader(ctx)
	var aq: Dictionary = (save_mgr.get(&"active_zone_quests") as Dictionary) if (save_mgr != null and &"active_zone_quests" in save_mgr and save_mgr.get(&"active_zone_quests") is Dictionary) else {}
	var out: Array[Dictionary] = []
	for q in get_all_quests(ml):
		if str(q.get("giver_npc_id", "")).strip_edges().to_lower() != clean_npc:
			continue
		var qid: String = str(q.get("quest_id", ""))
		if aq.has(qid):
			continue
		if is_quest_completed_in_cycle(q, ctx):
			continue
		out.append(q)
	return out

func get_turn_in_quests_for_npc(npc_id: String, ctx: Dictionary = {}) -> Array[Dictionary]:
	var clean_npc: String = npc_id.strip_edges().to_lower()
	if clean_npc.is_empty():
		return []
	var save_mgr: Node = _resolve_save_manager(ctx)
	var ml: Node = _resolve_mod_loader(ctx)
	var aq: Dictionary = (save_mgr.get(&"active_zone_quests") as Dictionary) if (save_mgr != null and &"active_zone_quests" in save_mgr and save_mgr.get(&"active_zone_quests") is Dictionary) else {}
	var out: Array[Dictionary] = []
	for q in get_all_quests(ml):
		if str(q.get("giver_npc_id", "")).strip_edges().to_lower() != clean_npc:
			continue
		var qid: String = str(q.get("quest_id", ""))
		if aq.has(qid):
			var item: Dictionary = q.duplicate(true)
			item["progress"] = get_quest_progress(qid, ctx)
			item["target_count"] = maxi(1, int(q.get("target_count", 1)))
			item["ready"] = int(item["progress"]) >= int(item["target_count"])
			out.append(item)
	return out

func get_active_quests_summary(ctx: Dictionary = {}) -> Array[Dictionary]:
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"active_zone_quests" in save_mgr):
		return []
	var aq_var: Variant = save_mgr.get(&"active_zone_quests")
	if not (aq_var is Dictionary):
		return []
	var ml: Node = _resolve_mod_loader(ctx)
	var out: Array[Dictionary] = []
	for raw_qid in (aq_var as Dictionary).keys():
		var qid: String = str(raw_qid)
		var qdef: Dictionary = get_quest_def(qid, ml)
		if qdef.is_empty():
			continue
		var prog: int = get_quest_progress(qid, ctx)
		var req: int = maxi(1, int(qdef.get("target_count", 1)))
		var entry: Dictionary = qdef.duplicate(true)
		entry["progress"] = prog
		entry["target_count"] = req
		entry["ready"] = prog >= req
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("quest_id", "")) < str(b.get("quest_id", "")))
	return out

func accept_quest(quest_id: String, ctx: Dictionary = {}) -> Dictionary:
	var clean_id: String = quest_id.strip_edges()
	var ml: Node = _resolve_mod_loader(ctx)
	var qdef: Dictionary = get_quest_def(clean_id, ml)
	if qdef.is_empty():
		return {"ok": false, "error": "QUEST_NOT_FOUND"}
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"active_zone_quests" in save_mgr):
		return {"ok": false, "error": "NO_SAVE_MANAGER"}
	var aq_var: Variant = save_mgr.get(&"active_zone_quests")
	if not (aq_var is Dictionary):
		return {"ok": false, "error": "INVALID_QUEST_STORE"}
	var aq := aq_var as Dictionary
	if aq.has(clean_id):
		return {"ok": false, "error": "ALREADY_ACTIVE"}
	if is_quest_completed_in_cycle(qdef, ctx):
		return {"ok": false, "error": "ALREADY_COMPLETED_CYCLE"}

	var dt: Dictionary = _resolve_day_and_week(ctx)
	aq[clean_id] = {
		"progress": 0,
		"accepted_day": int(dt["day"]),
		"accepted_week": int(dt["week"]),
	}
	return {"ok": true, "quest_id": clean_id, "quest": qdef}

func abandon_quest(quest_id: String, ctx: Dictionary = {}) -> Dictionary:
	var clean_id: String = quest_id.strip_edges()
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"active_zone_quests" in save_mgr):
		return {"ok": false, "error": "NO_SAVE_MANAGER"}
	var aq_var: Variant = save_mgr.get(&"active_zone_quests")
	if not (aq_var is Dictionary) or not (aq_var as Dictionary).has(clean_id):
		return {"ok": false, "error": "NOT_ACTIVE"}
	(aq_var as Dictionary).erase(clean_id)
	return {"ok": true, "quest_id": clean_id}

func record_event(objective_type: String, target_id: String, count: int = 1, ctx: Dictionary = {}) -> Array[String]:
	var clean_obj: String = objective_type.strip_edges().to_upper()
	var inc: int = maxi(1, count)
	if clean_obj.is_empty() or clean_obj == "DELIVER_ITEM":
		return []
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"active_zone_quests" in save_mgr):
		return []
	var aq_var: Variant = save_mgr.get(&"active_zone_quests")
	if not (aq_var is Dictionary) or (aq_var as Dictionary).is_empty():
		return []
	var aq := aq_var as Dictionary
	var ml: Node = _resolve_mod_loader(ctx)
	var updated: Array[String] = []
	for raw_qid in aq.keys():
		var qid: String = str(raw_qid)
		var qdef: Dictionary = get_quest_def(qid, ml)
		if qdef.is_empty():
			continue
		if str(qdef.get("objective_type", "")).strip_edges().to_upper() != clean_obj:
			continue
		if not _matches_target(str(qdef.get("target_id", "")), target_id):
			continue
		var entry_var: Variant = aq[qid]
		if entry_var is Dictionary:
			var entry := entry_var as Dictionary
			var req: int = maxi(1, int(qdef.get("target_count", 1)))
			var cur_p: int = maxi(0, int(entry.get("progress", 0)))
			var next_p: int = mini(req, cur_p + inc)
			if next_p != cur_p:
				entry["progress"] = next_p
			updated.append(qid)
	return updated

func turn_in_quest(quest_id: String, ctx: Dictionary = {}) -> Dictionary:
	var clean_id: String = quest_id.strip_edges()
	var ml: Node = _resolve_mod_loader(ctx)
	var qdef: Dictionary = get_quest_def(clean_id, ml)
	if qdef.is_empty():
		return {"ok": false, "error": "QUEST_NOT_FOUND"}
	var save_mgr: Node = _resolve_save_manager(ctx)
	if save_mgr == null or not (&"active_zone_quests" in save_mgr) or not (&"completed_zone_quests" in save_mgr):
		return {"ok": false, "error": "NO_SAVE_MANAGER"}
	var aq := save_mgr.get(&"active_zone_quests") as Dictionary
	if aq == null or not aq.has(clean_id):
		return {"ok": false, "error": "NOT_ACTIVE"}
	if not is_quest_ready(clean_id, ctx):
		return {"ok": false, "error": "OBJECTIVE_INCOMPLETE"}

	var obj_type: String = str(qdef.get("objective_type", "")).strip_edges().to_upper()
	var req: int = maxi(1, int(qdef.get("target_count", 1)))
	if obj_type == "DELIVER_ITEM":
		var deliver_item: String = str(qdef.get("target_id", "")).strip_edges()
		if not save_mgr.has_method(&"consume_inventory_item") or not bool(save_mgr.call(&"consume_inventory_item", deliver_item, req)):
			return {"ok": false, "error": "INSUFFICIENT_DELIVERY_ITEMS"}

	var rewards_var: Variant = qdef.get("rewards", {})
	var rewards: Dictionary = rewards_var if rewards_var is Dictionary else {}
	var reward_cr: int = maxi(0, int(rewards.get("credits", 0)))
	if reward_cr > 0:
		if save_mgr.has_method(&"add_credits"):
			save_mgr.call(&"add_credits", reward_cr)
		elif &"credits" in save_mgr:
			save_mgr.set(&"credits", int(save_mgr.get(&"credits")) + reward_cr)

	var granted_items: Dictionary = {}
	var items_var: Variant = rewards.get("items", {})
	if items_var is Dictionary:
		for raw_iid in (items_var as Dictionary).keys():
			var iid: String = str(raw_iid).strip_edges()
			var iqty: int = maxi(0, int((items_var as Dictionary)[raw_iid]))
			if not iid.is_empty() and iqty > 0 and save_mgr.has_method(&"add_inventory_item"):
				save_mgr.call(&"add_inventory_item", iid, iqty)
				granted_items[iid] = iqty

	var bond_sid: String = str(rewards.get("bond_student_id", "")).strip_edges().to_lower()
	var bond_base: int = maxi(0, int(rewards.get("bond_exp", 0)))
	var bond_res: Dictionary = {}
	if not bond_sid.is_empty() and bond_base > 0:
		var econ := EconomyComfortServiceScript.new()
		bond_res = econ.award_bond_exp(bond_sid, bond_base, "ZONE_QUEST", {
			"save_manager": save_mgr,
			"event_bus": ctx.get("event_bus", null),
			"is_office_zone": false,
		})

	aq.erase(clean_id)
	var dt: Dictionary = _resolve_day_and_week(ctx)
	var cq := save_mgr.get(&"completed_zone_quests") as Dictionary
	var prev_count: int = 0
	if cq.has(clean_id) and cq[clean_id] is Dictionary:
		prev_count = int((cq[clean_id] as Dictionary).get("count", 0))
	cq[clean_id] = {
		"day": int(dt["day"]),
		"week": int(dt["week"]),
		"count": prev_count + 1,
	}

	return {
		"ok": true,
		"quest_id": clean_id,
		"title": str(qdef.get("title", clean_id)),
		"credits": reward_cr,
		"items": granted_items,
		"bond_student_id": bond_sid,
		"bond_result": bond_res,
	}

static func get_npc_display_name(npc_id: String, catalog: Variant = null, mod_loader: Node = null) -> String:
	var clean_id: String = npc_id.strip_edges().to_lower()
	match clean_id:
		"angel24_sora":
			return "Sora (Angel 24)"
		"master_shiba":
			return "Master Shiba (Shiba Ramen)"
	if catalog != null and catalog.has_method(&"get_student_profile"):
		var prof: Dictionary = catalog.call(&"get_student_profile", clean_id, mod_loader) as Dictionary
		if not prof.is_empty():
			return str(prof.get("student_name", clean_id.capitalize()))
	return clean_id.capitalize()

func _matches_target(pattern: String, event_target: String) -> bool:
	var p: String = pattern.strip_edges().to_lower()
	var t: String = event_target.strip_edges().to_lower()
	if p.is_empty() or p == "*":
		return true
	if p.ends_with("*"):
		return t.begins_with(p.substr(0, p.length() - 1))
	return t == p

func _resolve_day_and_week(ctx: Dictionary) -> Dictionary:
	var cur_day: int = 1
	var dcm: Node = _resolve_day_cycle_manager(ctx)
	var save_mgr: Node = _resolve_save_manager(ctx)
	if ctx.has("current_day"):
		cur_day = maxi(1, int(ctx["current_day"]))
	elif dcm != null and &"current_day" in dcm:
		cur_day = maxi(1, int(dcm.get(&"current_day")))
	elif save_mgr != null and &"current_day" in save_mgr:
		cur_day = maxi(1, int(save_mgr.get(&"current_day")))
	var cur_week: int = StudentScheduleServiceScript.get_week_index(cur_day)
	return {"day": cur_day, "week": cur_week}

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
