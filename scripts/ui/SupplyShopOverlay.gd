# scripts/ui/SupplyShopOverlay.gd
class_name SupplyShopOverlay
extends Control

const HubCatalogServiceScript := preload("res://scripts/hub/HubCatalogService.gd")
const ShopUIThemeApplierScript := preload("res://scripts/ui/ShopUIThemeApplier.gd")
const ItemRowPrefab := preload("res://scenes/ui/components/item_action_row.tscn")

signal shop_closed()
signal item_purchased(item_id: String, price: int)

var is_open: bool = false
var active_category: String = "ALL"
var active_shop_id: String = "angel24"
var last_theme_result: Dictionary = {}

var _catalog := HubCatalogServiceScript.new()
var _static_wired: bool = false
var _last_mod_loader: Node = null

func _ready() -> void:
	visible = false
	_wire_static_buttons()

func open_shop(save_mgr_override: Node = null, shop_id: String = "angel24", mod_loader_override: Node = null) -> void:
	_wire_static_buttons()
	active_shop_id = HubCatalogServiceScript.normalize_shop_id(shop_id)
	_last_mod_loader = mod_loader_override
	is_open = true
	visible = true
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	var meta: Dictionary = _catalog.get_shop_meta(active_shop_id, ml)
	last_theme_result = ShopUIThemeApplierScript.apply_shop_theme(self, meta)
	var ui_var: Variant = meta.get("ui_theme", {})
	var ui_dict: Dictionary = (ui_var as Dictionary) if (ui_var is Dictionary) else {}
	var title_lbl := find_child("ShopTitleLabel", true, false) as Label
	if title_lbl != null and str(ui_dict.get("header_title", "")).strip_edges().is_empty():
		title_lbl.text = str(meta.get("name", "CỬA HÀNG TIẾP TẾ"))
	var status_lbl := find_child("ShopStatusLabel", true, false) as Label
	if status_lbl != null:
		var custom_greet: String = str(ui_dict.get("clerk_greeting", "")).strip_edges()
		status_lbl.text = custom_greet if not custom_greet.is_empty() else str(meta.get("greeting", "Chọn vật phẩm để mua bằng Credits kiếm được từ Làm việc & Phó bản."))
		status_lbl.modulate = Color(0.75, 0.90, 1.0) if bool(last_theme_result.get("dark_panel", false)) else Color(0.18, 0.34, 0.52)
	refresh_shop(save_mgr_override, ml)

func close_shop() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_last_mod_loader = null
	shop_closed.emit()

func set_category(cat: String, save_mgr_override: Node = null) -> void:
	active_category = cat.strip_edges().to_upper()
	if active_category.is_empty():
		active_category = "ALL"
	refresh_shop(save_mgr_override, _last_mod_loader)

func buy_item(item_id: String, save_mgr_override: Node = null, mod_loader_override: Node = null) -> Dictionary:
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	var item_def: Dictionary = _catalog.get_shop_item_def(item_id, active_shop_id, ml)
	if item_def.is_empty():
		return {"ok": false, "error": "INVALID_ITEM"}
	var price: int = int(item_def.get("price", 0))
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr == null:
		return {"ok": false, "error": "NO_SAVE_MANAGER"}

	var ok: bool = false
	if save_mgr.has_method(&"spend_credits"):
		ok = bool(save_mgr.call(&"spend_credits", price))
	elif &"credits" in save_mgr and int(save_mgr.get(&"credits")) >= price:
		save_mgr.set(&"credits", int(save_mgr.get(&"credits")) - price)
		ok = true

	var status_lbl := find_child("ShopStatusLabel", true, false) as Label
	if not ok:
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
	refresh_shop(save_mgr, ml)
	item_purchased.emit(item_id, price)
	return {"ok": true, "item_id": item_id, "price": price, "shop_id": active_shop_id}

func refresh_shop(save_mgr_override: Node = null, mod_loader_override: Node = null) -> void:
	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	var credits_val: int = int(save_mgr.get(&"credits")) if (save_mgr != null and &"credits" in save_mgr) else 0
	var cr_lbl := find_child("ShopCreditsLabel", true, false) as Label
	if cr_lbl != null:
		cr_lbl.text = "Số dư: %d Credits" % credits_val

	var list_box := find_child("ShopItemsBox", true, false) as VBoxContainer
	if list_box == null:
		return
	for ch in list_box.get_children():
		list_box.remove_child(ch)
		ch.free()

	for item in _catalog.get_shop_catalog_for_shop(active_shop_id, active_category, ml):
		var iid: String = str(item.get("id", ""))
		var iname: String = str(item.get("name", iid))
		var price: int = int(item.get("price", 0))
		var cat: String = str(item.get("category", ""))
		var excl: String = str(item.get("exclusive_school", "")).strip_edges()
		var excl_prefix: String = "[Độc quyền] " if not excl.is_empty() else ""
		var owned_qty: int = int(save_mgr.call(&"get_inventory_item_qty", iid)) if (save_mgr != null and save_mgr.has_method(&"get_inventory_item_qty")) else 0

		var btn := ItemRowPrefab.instantiate() as Button
		if btn == null:
			btn = Button.new()
		btn.name = "ShopBuyBtn_%s" % iid
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.text = "%s[%s] %s  |  Có: x%d  |  Giá: %d Credits" % [excl_prefix, cat, iname, owned_qty, price]
		btn.tooltip_text = "%s\n%s" % [iname, str(item.get("description", ""))]
		btn.disabled = (credits_val < price)
		if credits_val >= price:
			btn.theme_type_variation = &"SchaleAccentButton"
		var cap_id: String = iid
		btn.pressed.connect(func() -> void: buy_item(cap_id), CONNECT_DEFERRED)
		list_box.add_child(btn)

func _resolve_mod_loader(explicit_ml: Node = null) -> Node:
	if explicit_ml != null and typeof(explicit_ml) == TYPE_OBJECT and is_instance_valid(explicit_ml):
		return explicit_ml
	if _last_mod_loader != null and typeof(_last_mod_loader) == TYPE_OBJECT and is_instance_valid(_last_mod_loader):
		return _last_mod_loader
	if is_inside_tree():
		return get_node_or_null("/root/ModLoader")
	return null

func _wire_static_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var close_btn := find_child("CloseShopButton", true, false) as Button
	if close_btn != null:
		close_btn.pressed.connect(close_shop)
	var cat_map: Dictionary = {
		"CatAllButton": "ALL",
		"CatConsumableButton": "CONSUMABLE",
		"CatMaterialButton": "MATERIAL",
		"CatGiftButton": "GIFT",
		"CatFoodButton": "FOOD",
	}
	for bname in cat_map:
		var b := find_child(bname, true, false) as Button
		if b != null:
			var cat: String = str(cat_map[bname])
			b.pressed.connect(func() -> void: set_category(cat))

func _play_sfx(sfx_id: String) -> void:
	if not is_inside_tree():
		return
	var audio_mgr := get_node_or_null("/root/AudioManager")
	if audio_mgr != null and audio_mgr.has_method(&"play_sfx"):
		audio_mgr.call(&"play_sfx", sfx_id)
