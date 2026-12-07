# scripts/combat/RoguelikeCardManager.gd
class_name RoguelikeCardManager
extends RefCounted

const StudentCatalogServiceScript := preload("res://scripts/hub/StudentCatalogService.gd")

const BUFF_CAPS: Dictionary = {
	"COST_RATE": 0.80,
	"MOVE_SPEED": 0.40,
	"PENETRATION": 2.0,
	"DEF_UP": 0.50,
	"AOE_DMG": 0.50,
	"HEAL_POWER": 0.60,
	"MAX_HP": 0.45,
}

const UNLOCKABLE_CARD_DEFINITIONS: Dictionary = {
	"tactical_overdrive": {
		"id": "tactical_overdrive",
		"name": "Quá tải Chiến thuật",
		"type": "COST_RATE",
		"value": 0.20,
		"secondary_type": "ATK_UP",
		"secondary_value": 0.08,
		"effect": "COST_RATE+20% & ATK+8%",
	},
	"armor_shredder": {
		"id": "armor_shredder",
		"name": "Xuyên Phá Công sự",
		"type": "PENETRATION",
		"value": 1,
		"secondary_type": "ATK_UP",
		"secondary_value": 0.10,
		"effect": "PENETRATION+1 & ATK+10%",
	},
	"shittim_blessing": {
		"id": "shittim_blessing",
		"name": "Phúc lành Shittim",
		"type": "MAX_HP",
		"value": 0.15,
		"secondary_type": "HEAL_ON_KILL",
		"secondary_value": 0.04,
		"effect": "MAX_HP+15% & HEAL_ON_KILL+4%",
	},
	"schale_tactical_focus": {
		"id": "schale_tactical_focus",
		"name": "Tập trung Schale",
		"type": "COST_RATE",
		"value": 0.15,
		"effect": "COST_RATE+15%",
	},
	"anti_armor_rounds": {
		"id": "anti_armor_rounds",
		"name": "Đạn Xuyên Giáp",
		"type": "PENETRATION",
		"value": 1,
		"effect": "PENETRATION+1",
	},
	"abydos_sandstorm_drill": {
		"id": "abydos_sandstorm_drill",
		"name": "Đội hình Bão Cát",
		"type": "MOVE_SPEED",
		"value": 0.15,
		"secondary_type": "ATK_UP",
		"secondary_value": 0.12,
		"effect": "MOVE_SPEED+15% & ATK+12%",
	},
	"millennium_overclock": {
		"id": "millennium_overclock",
		"name": "Ép xung Millennium",
		"type": "COST_RATE",
		"value": 0.25,
		"secondary_type": "FLAT_DMG",
		"secondary_value": 25,
		"effect": "COST_RATE+25% & FLAT_DMG+25",
	},
	"trinity_tea_grace": {
		"id": "trinity_tea_grace",
		"name": "Tĩnh tâm Tiệc Trà",
		"type": "DEF_UP",
		"value": 0.18,
		"secondary_type": "HEAL_POWER",
		"secondary_value": 0.20,
		"effect": "DEF+18% & HEAL_POWER+20%",
	},
	"gehenna_flame_barrage": {
		"id": "gehenna_flame_barrage",
		"name": "Mưa Pháo Gehenna",
		"type": "AOE_DMG",
		"value": 0.20,
		"secondary_type": "ATK_UP",
		"secondary_value": 0.10,
		"effect": "AOE_DMG+20% & ATK+10%",
	},
}

var card_pool: Array[Dictionary] = []
var _active_buffs: Array[Dictionary] = []

func _init() -> void:
	card_pool = [
		{"id": "fire_rounds", "name": "Đạn cháy", "type": "ATK_UP", "value": 0.15, "effect": "ATK+15%"},
		{"id": "cost_regen", "name": "Hồi Cost nhanh", "type": "COST_RATE", "value": 0.30, "effect": "COST_RATE+30%"},
		{"id": "tank_reflect", "name": "Khiên phản đòn", "type": "REFLECT_DMG", "value": 0.10, "effect": "REFLECT_DMG_10%"},
		{"id": "heal_on_kill", "name": "Hồi máu khi hạ gục", "type": "HEAL_ON_KILL", "value": 0.05, "effect": "HEAL_ON_KILL_5%"},
		{"id": "piercing_ammo", "name": "Đạn xuyên giáp", "type": "ATK_UP", "value": 0.20, "effect": "ATK+20%"},
		{"id": "tactical_reload", "name": "Thay đạn chiến thuật", "type": "FLAT_DMG", "value": 40, "effect": "FLAT_DMG+40"},
	]

## Registers a custom or unlocked card if it has a valid, non-duplicate id.
func register_card(card: Dictionary) -> void:
	if not card.has("id"):
		return
	var card_id: String = str(card["id"])
	if card_id.is_empty() or _has_card_id(card_id):
		return
	card_pool.append(card.duplicate(true))

## Registers any unlocked roguelike card IDs from ProgressionManager into card_pool; returns count added.
func sync_unlocked_cards(progression_manager: Object) -> int:
	if progression_manager == null or not progression_manager.has_method("get_unlocked_roguelike_cards"):
		return 0
	var added: int = 0
	var unlocked_ids = progression_manager.get_unlocked_roguelike_cards()
	if unlocked_ids is Array:
		for raw_id in unlocked_ids:
			var card_id: String = str(raw_id).strip_edges()
			if card_id.is_empty() or _has_card_id(card_id):
				continue
			register_card(_resolve_unlocked_card_definition(card_id))
			added += 1
	return added

func _resolve_unlocked_card_definition(card_id: String) -> Dictionary:
	if UNLOCKABLE_CARD_DEFINITIONS.has(card_id):
		return (UNLOCKABLE_CARD_DEFINITIONS[card_id] as Dictionary).duplicate(true)

	# Resolve built-in Bond Quest reward cards by gate level (5 / 10 / 15 / 20)
	var gate_level: int = _lookup_bond_quest_gate_for_card(card_id)
	if gate_level <= 0:
		if card_id.ends_with("_5"):
			gate_level = 5
		elif card_id.ends_with("_10"):
			gate_level = 10
		elif card_id.ends_with("_15"):
			gate_level = 15
		elif card_id.ends_with("_20"):
			gate_level = 20

	match gate_level:
		5:
			return {"id": card_id, "name": card_id.replace("_", " ").capitalize(), "type": "ATK_UP", "value": 0.10, "effect": "Bond Lv.5: ATK+10%"}
		10:
			return {"id": card_id, "name": card_id.replace("_", " ").capitalize(), "type": "DEF_UP", "value": 0.12, "effect": "Bond Lv.10: DEF+12%"}
		15:
			return {"id": card_id, "name": card_id.replace("_", " ").capitalize(), "type": "COST_RATE", "value": 0.15, "effect": "Bond Lv.15: COST_RATE+15%"}
		20:
			return {"id": card_id, "name": card_id.replace("_", " ").capitalize(), "type": "HEAL_ON_KILL", "value": 0.05, "effect": "Bond Lv.20: HEAL_ON_KILL+5%"}

	# Deterministic varied fallback for generic custom unlock IDs
	var h: int = absi(card_id.hash()) % 3
	match h:
		0:
			return {"id": card_id, "name": card_id, "type": "ATK_UP", "value": 0.12, "effect": "Unlocked: ATK+12% (%s)" % card_id}
		1:
			return {"id": card_id, "name": card_id, "type": "DEF_UP", "value": 0.12, "effect": "Unlocked: DEF+12% (%s)" % card_id}
		_:
			return {"id": card_id, "name": card_id, "type": "MOVE_SPEED", "value": 0.12, "effect": "Unlocked: MOVE_SPEED+12% (%s)" % card_id}

func _lookup_bond_quest_gate_for_card(card_id: String) -> int:
	for sid in StudentCatalogServiceScript.BUILTIN_STUDENT_IDS:
		var prof: Variant = StudentCatalogServiceScript._BUILTIN_PROFILES.get(sid, {})
		if prof is Dictionary:
			var bqs: Variant = (prof as Dictionary).get("bond_quests", {})
			if bqs is Dictionary:
				for glvl in (bqs as Dictionary).keys():
					var qdef: Variant = (bqs as Dictionary)[glvl]
					if qdef is Dictionary and str((qdef as Dictionary).get("reward_card_id", "")) == card_id:
						return int(glvl)
	return 0

## Loads moddable card definitions from a JSON array or {"cards": [...]} dictionary; returns count added.
func load_cards_from_json(json_text: String) -> int:
	if json_text.strip_edges().is_empty():
		return 0
	var json := JSON.new()
	if json.parse(json_text) != OK:
		return 0
	var entries: Array = []
	if json.data is Array:
		entries = json.data
	elif json.data is Dictionary:
		if json.data.has("cards") and json.data["cards"] is Array:
			entries = json.data["cards"]
		elif json.data.has("id"):
			entries = [json.data]
	var added: int = 0
	for entry in entries:
		if entry is Dictionary:
			var card_id: String = str(entry.get("id", ""))
			if not card_id.is_empty() and not _has_card_id(card_id):
				register_card(entry)
				added += 1
	return added

func _has_card_id(card_id: String) -> bool:
	for existing in card_pool:
		if str(existing.get("id", "")) == card_id:
			return true
	return false

## Samples up to count distinct cards without replacement, prioritizing unpicked cards in the current run.
func roll_cards(count: int = 3) -> Array[Dictionary]:
	var sample_count: int = mini(maxi(0, count), card_pool.size())
	var result: Array[Dictionary] = []
	if sample_count == 0:
		return result

	var active_ids: Dictionary = {}
	for b in _active_buffs:
		active_ids[str(b.get("id", ""))] = true

	var fresh_indices: Array[int] = []
	var picked_indices: Array[int] = []
	for i in range(card_pool.size()):
		var cid: String = str(card_pool[i].get("id", ""))
		if active_ids.has(cid):
			picked_indices.append(i)
		else:
			fresh_indices.append(i)
	fresh_indices.shuffle()
	picked_indices.shuffle()

	for idx in fresh_indices:
		if result.size() >= sample_count:
			break
		result.append(card_pool[idx].duplicate(true))
	for idx in picked_indices:
		if result.size() >= sample_count:
			break
		result.append(card_pool[idx].duplicate(true))
	return result

## Returns total active buff bonuses with hard caps applied per type.
func get_aggregated_buff_totals() -> Dictionary:
	var totals: Dictionary = {
		"ATK_UP": 0.0,
		"DMG_UP": 0.0,
		"FLAT_DMG": 0.0,
		"COST_RATE": 0.0,
		"MOVE_SPEED": 0.0,
		"PENETRATION": 0.0,
		"DEF_UP": 0.0,
		"AOE_DMG": 0.0,
		"HEAL_POWER": 0.0,
		"MAX_HP": 0.0,
		"HEAL_ON_KILL": 0.0,
		"REFLECT_DMG": 0.0,
	}
	for b in _active_buffs:
		var t1: String = str(b.get("type", "")).strip_edges().to_upper()
		if not t1.is_empty():
			totals[t1] = float(totals.get(t1, 0.0)) + float(b.get("value", 0.0))
		var t2: String = str(b.get("secondary_type", "")).strip_edges().to_upper()
		if not t2.is_empty():
			totals[t2] = float(totals.get(t2, 0.0)) + float(b.get("secondary_value", 0.0))
	for ck in BUFF_CAPS.keys():
		if totals.has(ck):
			totals[ck] = minf(float(totals[ck]), float(BUFF_CAPS[ck]))
	return totals

## Applies a card buff by id into the active session buff list; returns false if unknown.
func apply_buff(card_id: String) -> bool:
	for card in card_pool:
		if str(card.get("id", "")) == card_id:
			_active_buffs.append(card.duplicate(true))
			return true
	return false

## Returns a deep copy of all active buffs in the current run.
func get_active_buffs() -> Array[Dictionary]:
	return _active_buffs.duplicate(true)

## Clears all active session buffs.
func clear_session_buffs() -> void:
	_active_buffs.clear()
