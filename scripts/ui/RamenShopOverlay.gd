# scripts/ui/RamenShopOverlay.gd
class_name RamenShopOverlay
extends Control

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")
const EconomyComfortServiceScript := preload("res://scripts/hub/EconomyComfortService.gd")
const ItemRowPrefab := preload("res://scenes/ui/components/item_action_row.tscn")

const DINE_IN_PRICE: int = 280
const DAILY_RAMEN_AP_BONUS: int = 15

signal shop_closed()
signal meal_eaten(companion_id: String, ap_restored: int, bond_exp_gained: int)
signal item_purchased(item_id: String, price: int)

var is_open: bool = false
var selected_companion_id: String = "serika"

var _catalog := StudentCatalogServiceScript.new()
var _hub_catalog := HubCatalogServiceScript.new()
var _economy := EconomyComfortServiceScript.new()
var _static_wired: bool = false

func _ready() -> void:
	visible = false
	_wire_static_buttons()

func open_shop(save_mgr_override: Node = null, dcm_override: Node = null, mod_loader_override: Node = null) -> void:
	_wire_static_buttons()
	is_open = true
	visible = true
	var status_lbl := find_child("RamenStatusLabel", true, false) as Label
	if status_lbl != null:
		status_lbl.text = "Mời Sensei dùng bữa cùng học sinh hoặc mua đặc sản Abydos mang về!"
		status_lbl.modulate = Color(0.18, 0.34, 0.52)
	refresh_shop(save_mgr_override, dcm_override, mod_loader_override)

func close_shop() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	shop_closed.emit()

func select_companion(student_id: String, save_mgr_override: Node = null, dcm_override: Node = null, mod_loader_override: Node = null) -> void:
	var clean_sid: String = student_id.strip_edges().to_lower()
	if clean_sid.is_empty():
		return
	selected_companion_id = clean_sid
	refresh_shop(save_mgr_override, dcm_override, mod_loader_override)

func order_dine_in_ramen(
	companion_id: String = "",
	save_mgr_override: Node = null,
	dcm_override: Node = null,
	mod_loader_override: Node = null
) -> Dictionary:
	var sid: String = companion_id.strip_edges().to_lower()
	if sid.is_empty():
		sid = selected_companion_id
	if sid.is_empty():
		sid = "serika"

	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr == null:
		return {"ok": false, "error": "NO_SAVE_MANAGER"}
	var dcm: Node = dcm_override if dcm_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null

	var spent: bool = false
	if save_mgr.has_method(&"spend_credits"):
		spent = bool(save_mgr.call(&"spend_credits", DINE_IN_PRICE))
	elif &"credits" in save_mgr and int(save_mgr.get(&"credits")) >= DINE_IN_PRICE:
		save_mgr.set(&"credits", int(save_mgr.get(&"credits")) - DINE_IN_PRICE)
		spent = true

	var status_lbl := find_child("RamenStatusLabel", true, false) as Label
	if not spent:
		if status_lbl != null:
			status_lbl.text = "Không đủ Credits! Cần %d Cr để ăn mì tại quán." % DINE_IN_PRICE
			status_lbl.modulate = Color(0.85, 0.22, 0.22)
		return {"ok": false, "error": "INSUFFICIENT_CREDITS", "price": DINE_IN_PRICE}

	var cur_day: int = int(dcm.get(&"current_day")) if (dcm != null and &"current_day" in dcm) else 1
	var claimed_day: int = int(save_mgr.get(&"claimed_daily_ramen_ap_day")) if (&"claimed_daily_ramen_ap_day" in save_mgr) else -1
	var ap_restored: int = 0
	if claimed_day < cur_day:
		if dcm != null and dcm.has_method(&"restore_ap"):
			dcm.call(&"restore_ap", DAILY_RAMEN_AP_BONUS)
		if &"claimed_daily_ramen_ap_day" in save_mgr:
			save_mgr.set(&"claimed_daily_ramen_ap_day", cur_day)
		ap_restored = DAILY_RAMEN_AP_BONUS

	var prof: Dictionary = _catalog.get_student_profile(sid, ml)
	var fav_food: String = str(prof.get("favorite_food", ""))
	var is_ramen_fav: bool = (fav_food == "ramen" or fav_food == "jumbo_chashu_ramen")
	var base_bond_exp: int = 45 if is_ramen_fav else 30

	var venue_res: Dictionary = _economy.resolve_dining_venue_bonus("shiba_ramen", sid, "jumbo_chashu_ramen", {
		"catalog": _catalog,
		"mod_loader": ml,
	})
	var venue_matched: bool = bool(venue_res.get("matched", false))
	var venue_bonus_exp: int = int(venue_res.get("bonus_bond_exp", 0)) if venue_matched else 0
	var desired_bond_exp: int = base_bond_exp + venue_bonus_exp

	var bond_res: Dictionary = _economy.award_bond_exp(sid, desired_bond_exp, "HUB_DINING_VENUE", {
		"save_manager": save_mgr,
		"event_bus": bus,
		"is_office_zone": false,
	})
	var bond_exp_gained: int = int(bond_res.get("awarded_exp", 0))

	var buff_payload: Dictionary = {
		"hp_mult": 1.12,
		"atk_mult": 1.10,
		"def_mult": 1.08,
		"label": "Shiba Seki Chashu Ramen (+12% HP, +10% ATK, +8% DEF)",
		"item_id": "jumbo_chashu_ramen",
		"item_name": "Tô Ramen Chashu Đặc biệt",
		"fed_student_id": sid,
	}
	if save_mgr.has_method(&"set_dining_buff"):
		save_mgr.call(&"set_dining_buff", "global", buff_payload)
		if venue_matched:
			var b_atk: float = float(venue_res.get("bonus_atk_mult", 0.0))
			var b_hp: float = float(venue_res.get("bonus_hp_mult", 0.0))
			var b_def: float = float(venue_res.get("bonus_def_mult", 0.0))
			var student_buff: Dictionary = {
				"hp_mult": 1.0 + b_hp,
				"atk_mult": 1.0 + b_atk,
				"def_mult": 1.0 + b_def,
				"label": "★ Hợp gu %s (+%d%% ATK, +%d%% HP riêng)" % [str(venue_res.get("venue_name", "Shiba Ramen")), int(round(b_atk * 100.0)), int(round(b_hp * 100.0))],
				"item_id": "shiba_ramen_affinity",
				"item_name": "Đặc sản Hợp gu Shiba Seki",
				"fed_student_id": sid,
			}
			save_mgr.call(&"set_dining_buff", sid, student_buff)

	var comp_name: String = str(prof.get("student_name", sid.capitalize()))
	var ap_note: String = (" | +%d AP hôm nay!" % ap_restored) if ap_restored > 0 else " | Đã nhận +AP hôm nay rồi"
	var bond_note: String = (" | +%d Bond EXP (%s)" % [bond_exp_gained, comp_name]) if bond_exp_gained > 0 else (" | Bond %s đang chờ Quest" % comp_name)
	var venue_note: String = (" | ★ Hợp gu quán! (+%d EXP & Buff riêng cho %s)" % [venue_bonus_exp, comp_name]) if venue_matched else ""
	if status_lbl != null:
		status_lbl.text = "✓ Đã ăn Chashu Ramen cùng %s (-%d Cr)%s%s%s | Đã kích hoạt Dining Buff!" % [comp_name, DINE_IN_PRICE, ap_note, bond_note, venue_note]
		status_lbl.modulate = Color(0.08, 0.55, 0.25)

	_play_sfx("buy")
	refresh_shop(save_mgr, dcm, ml)
	meal_eaten.emit(sid, ap_restored, bond_exp_gained)
	return {
		"ok": true,
		"companion_id": sid,
		"price": DINE_IN_PRICE,
		"ap_restored": ap_restored,
		"bond_exp_gained": bond_exp_gained,
		"dining_buff": buff_payload,
		"venue_bonus": venue_res,
	}

func buy_takeout_item(item_id: String, save_mgr_override: Node = null, dcm_override: Node = null, mod_loader_override: Node = null) -> Dictionary:
	var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)
	var item_def: Dictionary = _hub_catalog.get_shop_item_def(item_id, "shiba_ramen", ml)
	if item_def.is_empty():
		return {"ok": false, "error": "INVALID_ITEM"}

	var price: int = int(item_def.get("price", 0))
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr == null:
		return {"ok": false, "error": "NO_SAVE_MANAGER"}

	var spent: bool = false
	if save_mgr.has_method(&"spend_credits"):
		spent = bool(save_mgr.call(&"spend_credits", price))
	elif &"credits" in save_mgr and int(save_mgr.get(&"credits")) >= price:
		save_mgr.set(&"credits", int(save_mgr.get(&"credits")) - price)
		spent = true

	var status_lbl := find_child("RamenStatusLabel", true, false) as Label
	if not spent:
		if status_lbl != null:
			status_lbl.text = "Không đủ Credits! (Cần %d Cr)" % price
			status_lbl.modulate = Color(0.85, 0.22, 0.22)
		return {"ok": false, "error": "INSUFFICIENT_CREDITS", "price": price}

	if save_mgr.has_method(&"add_inventory_item"):
		save_mgr.call(&"add_inventory_item", item_id, 1)

	if status_lbl != null:
		status_lbl.text = "✓ Đã mua +1 %s (-%d Credits)!" % [str(item_def.get("name", item_id)), price]
		status_lbl.modulate = Color(0.08, 0.55, 0.25)

	_play_sfx("buy")
	refresh_shop(save_mgr, dcm_override, ml)
	item_purchased.emit(item_id, price)
	return {"ok": true, "item_id": item_id, "price": price}

func refresh_shop(save_mgr_override: Node = null, dcm_override: Node = null, mod_loader_override: Node = null) -> void:
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var dcm: Node = dcm_override if dcm_override != null else (get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null)
	var ml: Node = mod_loader_override if mod_loader_override != null else (get_node_or_null("/root/ModLoader") if is_inside_tree() else null)

	var credits_val: int = int(save_mgr.get(&"credits")) if (save_mgr != null and &"credits" in save_mgr) else 0
	var ap_val: int = int(dcm.get(&"current_ap")) if (dcm != null and &"current_ap" in dcm) else 100
	var max_ap_val: int = int(dcm.get(&"max_ap")) if (dcm != null and &"max_ap" in dcm) else 100
	var cur_day: int = int(dcm.get(&"current_day")) if (dcm != null and &"current_day" in dcm) else 1
	var claimed_day: int = int(save_mgr.get(&"claimed_daily_ramen_ap_day")) if (save_mgr != null and &"claimed_daily_ramen_ap_day" in save_mgr) else -1

	var cr_lbl := find_child("RamenCreditsLabel", true, false) as Label
	if cr_lbl != null:
		cr_lbl.text = "Số dư: %d Credits  •  AP: %d/%d" % [credits_val, ap_val, max_ap_val]

	var ap_hint := find_child("DailyApHintLabel", true, false) as Label
	if ap_hint != null:
		if claimed_day < cur_day:
			ap_hint.text = "✦ Ưu đãi hôm nay: +%d AP ngay khi ăn tại quầy! (280 Cr • Buff 1 trận)" % DAILY_RAMEN_AP_BONUS
			ap_hint.modulate = Color(0.08, 0.55, 0.25)
		else:
			ap_hint.text = "✓ Đã nhận +%d AP miễn phí hôm nay — Ăn tiếp vẫn tặng Bond EXP & Dining Buff! (280 Cr)" % DAILY_RAMEN_AP_BONUS
			ap_hint.modulate = Color(0.20, 0.42, 0.65)

	var comp_box := find_child("CompanionButtonsBox", true, false) as Container
	var all_ids: Array[String] = _catalog.get_all_student_ids(ml)
	var fav_ids: Array[String] = []
	var other_ids: Array[String] = []
	for raw_sid in all_ids:
		var v_res: Dictionary = _economy.resolve_dining_venue_bonus("shiba_ramen", raw_sid, "jumbo_chashu_ramen", {"catalog": _catalog, "mod_loader": ml})
		if bool(v_res.get("matched", false)):
			fav_ids.append(raw_sid)
		else:
			other_ids.append(raw_sid)
	var ordered_ids: Array[String] = []
	ordered_ids.append_array(fav_ids)
	ordered_ids.append_array(other_ids)
	if not ordered_ids.has(selected_companion_id) and not ordered_ids.is_empty():
		selected_companion_id = ordered_ids[0]

	if comp_box != null:
		_clear_box(comp_box)
		for sid in ordered_ids:
			var prof: Dictionary = _catalog.get_student_profile(sid, ml)
			var sname: String = str(prof.get("student_name", sid.capitalize()))
			var short_name: String = sname.split(" ")[0]
			var is_aff: bool = fav_ids.has(sid)
			var is_sel: bool = (sid == selected_companion_id)
			var btn := Button.new()
			btn.name = "CompBtn_%s" % sid
			btn.custom_minimum_size = Vector2(108, 32)
			var aff_prefix: String = "★ " if is_aff else ""
			var sel_suffix: String = " ✓" if is_sel else ""
			btn.text = "%s%s%s" % [aff_prefix, short_name, sel_suffix]
			btn.tooltip_text = "%s — ★ Hợp gu quán Shiba Seki (+15 Bond EXP & +4%% ATK/HP riêng!)" % sname if is_aff else sname
			if is_sel:
				btn.theme_type_variation = &"SchaleAccentButton"
			var cap_sid: String = sid
			btn.pressed.connect(func() -> void: select_companion(cap_sid), CONNECT_DEFERRED)
			comp_box.add_child(btn)

	var sel_prof: Dictionary = _catalog.get_student_profile(selected_companion_id, ml)
	var sel_name: String = str(sel_prof.get("student_name", selected_companion_id.capitalize()))
	var sel_is_aff: bool = fav_ids.has(selected_companion_id)
	var dine_title := find_child("DineInTitleLabel", true, false) as Label
	if dine_title != null:
		if sel_is_aff:
			dine_title.text = "🍜 Ăn Ramen cùng %s — ★ Hợp gu quán này (+15 Bond & +4%% ATK/HP riêng!)" % sel_name
		else:
			dine_title.text = "🍜 Ăn Ramen tại quầy cùng %s (Học sinh Abydos: ★ Hợp gu quán này)" % sel_name

	var dine_btn := find_child("OrderDineInButton", true, false) as Button
	if dine_btn != null:
		var aff_tag: String = " [★ Hợp gu quán này]" if sel_is_aff else ""
		dine_btn.text = "🍜 Ăn Ramen Chashu cùng %s%s — %d Credits" % [sel_name, aff_tag, DINE_IN_PRICE]

	var takeout_box := find_child("TakeoutItemsBox", true, false) as VBoxContainer
	if takeout_box != null:
		_clear_box(takeout_box)
		for item in _hub_catalog.get_shop_catalog_for_shop("shiba_ramen", "ALL", ml):
			var iid: String = str(item.get("id", ""))
			var iname: String = str(item.get("name", iid))
			var price: int = int(item.get("price", 0))
			var excl: String = str(item.get("exclusive_school", "")).strip_edges()
			var excl_prefix: String = "[Độc quyền] " if not excl.is_empty() else ""
			var owned: int = int(save_mgr.call(&"get_inventory_item_qty", iid)) if (save_mgr != null and save_mgr.has_method(&"get_inventory_item_qty")) else 0
			var btn := ItemRowPrefab.instantiate() as Button
			if btn == null:
				btn = Button.new()
			btn.name = "TakeoutBtn_%s" % iid
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 44)
			btn.clip_text = true
			btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			btn.text = "%s%s — %d Cr  (Đang có: %d)" % [excl_prefix, iname, price, owned]
			btn.tooltip_text = str(item.get("description", ""))
			var cap_iid: String = iid
			btn.pressed.connect(func() -> void: buy_takeout_item(cap_iid), CONNECT_DEFERRED)
			takeout_box.add_child(btn)

func _clear_box(box: Control) -> void:
	if box == null:
		return
	for ch in box.get_children():
		box.remove_child(ch)
		ch.free()

func _wire_static_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var close_btn := find_child("CloseRamenButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.connect(close_shop)
	var dine_btn := find_child("OrderDineInButton", true, false) as Button
	if dine_btn != null:
		dine_btn.pressed.connect(func() -> void: order_dine_in_ramen(), CONNECT_DEFERRED)

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)
