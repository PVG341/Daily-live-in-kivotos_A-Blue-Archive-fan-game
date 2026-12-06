# scripts/minigames/CookingStation.gd
class_name CookingStation
extends InteractableBase

signal cooking_state_changed(active: bool)
signal dish_cooked(dish: ItemData)

const CookingManagerScript := preload("res://scripts/minigames/CookingManager.gd")
const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")
const ZoneQuestServiceScript := preload("res://scripts/hub/ZoneQuestService.gd")

var cooking_manager: CookingManagerScript
var is_cooking_active: bool = false
var selected_recipe_id: String = "parfait"
var _catalog := StudentCatalogServiceScript.new()
var _ui_wired: bool = false

func _init() -> void:
	interaction_prompt = "[E] Cook"
	cooking_manager = CookingManagerScript.new()

func _ready() -> void:
	_wire_cooking_ui()
	_sync_ui_state()

func _process(delta: float) -> void:
	if not is_cooking_active or cooking_manager == null:
		return
	var pos: float = cooking_manager.advance_indicator(delta)
	var bar := get_node_or_null("CookingUI/TimingIndicatorBar") as ProgressBar
	if bar == null:
		bar = find_child("TimingIndicatorBar", true, false) as ProgressBar
	if bar != null:
		bar.value = pos * 100.0

func get_interaction_type() -> String:
	return "COOK"

func interact() -> void:
	is_cooking_active = not is_cooking_active
	_wire_cooking_ui()
	_sync_ui_state()
	cooking_state_changed.emit(is_cooking_active)

func close_cooking() -> void:
	if not is_cooking_active:
		return
	is_cooking_active = false
	_sync_ui_state()
	cooking_state_changed.emit(false)

func select_recipe(recipe_id: String) -> void:
	if recipe_id.is_empty():
		return
	selected_recipe_id = recipe_id
	_refresh_recipe_selection_ui()

func cook_selected_recipe(timing_override: float = -1.0, save_mgr_override: Node = null) -> ItemData:
	if cooking_manager == null:
		return null
	var recipes: Array[Dictionary] = _catalog.get_cookable_recipes()
	var chosen_name: String = selected_recipe_id.capitalize()
	for r in recipes:
		if str(r.get("id", "")) == selected_recipe_id:
			chosen_name = str(r.get("name", chosen_name))
			break
	var recipe := RecipeData.new()
	recipe.id = selected_recipe_id
	recipe.name = chosen_name
	recipe.ingredients = {}
	if not cooking_manager.start_recipe(recipe):
		return null
	cooking_manager.complete_prep_step(0, 0.88 if timing_override >= 0.85 else 0.78)
	var dish: ItemData = cooking_manager.finalize_cook(timing_override)
	if dish == null:
		return null

	var save_mgr: Node = save_mgr_override if save_mgr_override != null else (get_node_or_null("/root/SaveManager") if is_inside_tree() else null)
	if save_mgr != null and save_mgr.has_method(&"add_inventory_item"):
		save_mgr.call(&"add_inventory_item", dish.id, 1)
	if save_mgr != null:
		var quest_svc := ZoneQuestServiceScript.new()
		quest_svc.record_event("COOK_DISH", dish.id, 1, {"save_manager": save_mgr})

	if is_inside_tree():
		var dcm := get_node_or_null("/root/DayCycleManager")
		if dcm != null and dcm.has_method(&"advance_time"):
			dcm.call(&"advance_time", 0.5)

	var status_lbl := find_child("CookStatusLabel", true, false) as Label
	if status_lbl != null:
		status_lbl.text = "✓ Đã nấu xong: %s [%s] (+1 vào Kho đồ!)" % [dish.name, dish.quality]
	dish_cooked.emit(dish)
	return dish

func _wire_cooking_ui() -> void:
	if _ui_wired:
		return
	var ui := get_node_or_null("CookingUI") as CanvasLayer
	if ui == null:
		return
	var grid := ui.find_child("RecipeButtonsGrid", true, false) as Container
	if grid == null:
		return
	_ui_wired = true
	for ch in grid.get_children():
		grid.remove_child(ch)
		ch.free()
	for r in _catalog.get_cookable_recipes():
		var rid: String = str(r.get("id", ""))
		var btn := Button.new()
		btn.name = "RecipeBtn_%s" % rid
		btn.text = str(r.get("name", rid))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_id: String = rid
		btn.pressed.connect(func() -> void: select_recipe(cap_id))
		grid.add_child(btn)

	var strike_btn := ui.find_child("StrikeCookButton", true, false) as Button
	if strike_btn != null and not strike_btn.pressed.is_connected(_on_strike_pressed):
		strike_btn.pressed.connect(_on_strike_pressed)
	var close_btn := ui.find_child("CloseCookingButton", true, false) as Button
	if close_btn != null and not close_btn.pressed.is_connected(close_cooking):
		close_btn.pressed.connect(close_cooking)
	_refresh_recipe_selection_ui()

func _on_strike_pressed() -> void:
	cook_selected_recipe(-1.0)

func _refresh_recipe_selection_ui() -> void:
	var ui := get_node_or_null("CookingUI") as CanvasLayer
	if ui == null:
		return
	var grid := ui.find_child("RecipeButtonsGrid", true, false) as Container
	if grid != null:
		for ch in grid.get_children():
			if ch is Button:
				var b := ch as Button
				var is_sel: bool = (b.name == "RecipeBtn_%s" % selected_recipe_id)
				b.modulate = Color(0.55, 0.92, 1.0) if is_sel else Color.WHITE
	var sel_lbl := ui.find_child("SelectedRecipeLabel", true, false) as Label
	if sel_lbl != null:
		var meta: Dictionary = _catalog.get_item_meta(selected_recipe_id)
		var buff: Dictionary = _catalog.get_food_combat_buff(selected_recipe_id)
		sel_lbl.text = "Đang chọn: %s — %s" % [str(meta.get("name", selected_recipe_id)), str(buff.get("label", ""))]

func _sync_ui_state() -> void:
	var ui := get_node_or_null("CookingUI") as CanvasLayer
	if ui != null:
		ui.visible = is_cooking_active
		if is_cooking_active:
			_refresh_recipe_selection_ui()
