# scripts/hub/WorldMapCatalog.gd
class_name WorldMapCatalog
extends RefCounted

const DEFAULT_TRAVEL_HOURS_CROSS_DISTRICT: float = 0.5
const DEFAULT_ACCENT_COLOR: Color = Color(0.09, 0.60, 0.96, 1.0)

const ZONE_CATALOG: Array[Dictionary] = [
	{
		"zone_id": "schale_building",
		"district_id": "SCHALE",
		"district_name": "Đặc khu S.C.H.A.L.E",
		"school_id": "",
		"zone_kind": "OFFICE",
		"is_office_zone": true,
		"show_on_world_map": true,
		"parent_zone_id": "",
		"title": "Tòa nhà Schale Chính",
		"subtitle": "Sảnh 1F, Cửa hàng Angel 24, Máy Chế tạo & Văn phòng 2F",
		"scene_path": "res://scenes/hub/zones/schale_building.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.46, 0.50),
		"accent_color": Color(0.23, 0.51, 0.96, 1.0),
		"spawn_points": [
			{"id": "default", "label": "Sảnh Chính 1F"},
			{"id": "angel24", "label": "Cửa hàng Angel 24 (1F)"},
			{"id": "bus_stop", "label": "Trạm Xe buýt Schale (1F)"},
			{"id": "office_2f", "label": "Văn phòng Sensei (2F)"},
		],
		"default_spawn_id": "default",
		"max_active_students_cap": 8,
		"unlock_students_on_visit": [],
		"shop_ids": ["angel24"],
		"exclusive_item_ids": [],
		"daily_pickup_ids": [],
		"bgm_track": "",
		"default_comfort_fallback": 500,
		"travel_hours_cross_district": 0.5,
	},
	{
		"zone_id": "schale_office",
		"district_id": "SCHALE",
		"district_name": "Đặc khu S.C.H.A.L.E",
		"school_id": "",
		"zone_kind": "OFFICE",
		"is_office_zone": true,
		"show_on_world_map": true,
		"parent_zone_id": "",
		"title": "Văn phòng Riêng Schale",
		"subtitle": "Không gian Trang trí Nội thất & Tiếp đón Học sinh",
		"scene_path": "res://scenes/hub/zones/schale_office.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.32, 0.43),
		"accent_color": Color(0.05, 0.65, 0.91, 1.0),
		"spawn_points": [
			{"id": "default", "label": "Bàn làm việc Văn phòng"},
		],
		"default_spawn_id": "default",
		"max_active_students_cap": 6,
		"unlock_students_on_visit": [],
		"shop_ids": [],
		"exclusive_item_ids": [],
		"daily_pickup_ids": [],
		"bgm_track": "",
		"default_comfort_fallback": 500,
		"travel_hours_cross_district": 0.5,
	},
	{
		"zone_id": "crafting_chamber",
		"district_id": "SCHALE",
		"district_name": "Đặc khu S.C.H.A.L.E",
		"school_id": "",
		"zone_kind": "SUB_ZONE",
		"is_office_zone": false,
		"show_on_world_map": false,
		"parent_zone_id": "schale_office",
		"title": "Phòng Chế tạo Schale",
		"subtitle": "Không gian Chế tạo Nội thất & Vật phẩm",
		"scene_path": "res://scenes/hub/zones/crafting_chamber.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.36, 0.46),
		"accent_color": Color(0.16, 0.72, 0.94, 1.0),
		"spawn_points": [
			{"id": "default", "label": "Phòng Chế tạo"},
		],
		"default_spawn_id": "default",
		"max_active_students_cap": 0,
		"unlock_students_on_visit": [],
		"shop_ids": [],
		"exclusive_item_ids": [],
		"daily_pickup_ids": [],
		"bgm_track": "",
		"default_comfort_fallback": 500,
		"travel_hours_cross_district": 0.5,
	},
	{
		"zone_id": "abydos_academy",
		"district_id": "ABYDOS",
		"district_name": "Quận Sa mạc Abydos",
		"school_id": "ABYDOS",
		"zone_kind": "ACADEMY",
		"is_office_zone": false,
		"show_on_world_map": true,
		"parent_zone_id": "",
		"title": "Học viện Abydos & Phố Sa mạc",
		"subtitle": "Trạm Xe buýt, Tiệm Ramen Shiba Seki & Phòng Ủy ban Đối sách",
		"scene_path": "res://scenes/hub/zones/abydos_academy.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.75, 0.72),
		"accent_color": Color(0.02, 0.71, 0.83, 1.0),
		"spawn_points": [
			{"id": "bus_stop", "label": "Trạm Xe buýt Phố Sa mạc"},
			{"id": "ramen_stall", "label": "Tiệm Ramen Shiba Seki"},
			{"id": "abydos_courtyard", "label": "Sân trường Học viện Abydos"},
			{"id": "abydos_clubroom", "label": "Phòng Hội Foreclosure Task Force"},
		],
		"default_spawn_id": "bus_stop",
		"max_active_students_cap": 5,
		"unlock_students_on_visit": ["nonomi", "ayane"],
		"shop_ids": ["shiba_ramen"],
		"exclusive_item_ids": ["abydos_spice_pack", "desert_relic", "jumbo_chashu_ramen", "ramen"],
		"daily_pickup_ids": ["abydos_wood_1", "abydos_steel_1", "abydos_mat_1", "abydos_relic_1"],
		"bgm_track": "",
		"default_comfort_fallback": 900,
		"travel_hours_cross_district": 0.5,
	},
	{
		"zone_id": "gehenna_district",
		"district_id": "GEHENNA",
		"district_name": "Quận Tự trị Gehenna",
		"school_id": "GEHENNA",
		"zone_kind": "ACADEMY",
		"is_office_zone": false,
		"show_on_world_map": true,
		"parent_zone_id": "",
		"title": "Học viện Gehenna & Phố Ẩm thực",
		"subtitle": "Quảng trường Pandemonium, Quầy Gia vị Cay & Trụ sở Ủy ban Kỷ luật",
		"scene_path": "res://scenes/hub/zones/gehenna_district.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.20, 0.24),
		"accent_color": Color(0.94, 0.27, 0.27, 1.0),
		"spawn_points": [
			{"id": "bus_stop", "label": "Trạm Xe buýt Gehenna"},
			{"id": "gehenna_plaza", "label": "Quảng trường Pandemonium"},
			{"id": "gehenna_gourmet", "label": "Quầy Ẩm thực Cay Gehenna"},
			{"id": "gehenna_hq", "label": "Trụ sở Ủy ban Kỷ luật"},
		],
		"default_spawn_id": "bus_stop",
		"max_active_students_cap": 5,
		"unlock_students_on_visit": ["hina", "haruna"],
		"shop_ids": ["gehenna_spice_market"],
		"exclusive_item_ids": ["gehenna_hot_spice", "ramen", "bento"],
		"daily_pickup_ids": ["gehenna_spice_1", "gehenna_steel_1", "gehenna_wood_1", "gehenna_mat_1"],
		"bgm_track": "",
		"default_comfort_fallback": 900,
		"travel_hours_cross_district": 0.5,
	},
	{
		"zone_id": "millennium_tower",
		"district_id": "MILLENNIUM",
		"district_name": "Thành phố Khoa học Millennium",
		"school_id": "MILLENNIUM",
		"zone_kind": "ACADEMY",
		"is_office_zone": false,
		"show_on_world_map": true,
		"parent_zone_id": "",
		"title": "Tháp Khoa học Millennium",
		"subtitle": "Quảng trường Công nghệ, Kho Linh kiện Seminar & Phòng Lab",
		"scene_path": "res://scenes/hub/zones/millennium_tower.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.54, 0.21),
		"accent_color": Color(0.38, 0.40, 0.95, 1.0),
		"spawn_points": [
			{"id": "bus_stop", "label": "Trạm Xe buýt Millennium"},
			{"id": "millennium_plaza", "label": "Quảng trường Tháp Khoa học"},
			{"id": "millennium_lab", "label": "Phòng Thí nghiệm Seminar"},
		],
		"default_spawn_id": "bus_stop",
		"max_active_students_cap": 5,
		"unlock_students_on_visit": ["yuuka"],
		"shop_ids": ["millennium_tech_shop"],
		"exclusive_item_ids": ["millennium_microchip", "rare_alloy", "steel"],
		"daily_pickup_ids": ["millennium_chip_1", "millennium_alloy_1", "millennium_steel_1", "millennium_mat_1"],
		"bgm_track": "",
		"default_comfort_fallback": 900,
		"travel_hours_cross_district": 0.5,
	},
	{
		"zone_id": "trinity_campus",
		"district_id": "TRINITY",
		"district_name": "Quận Học viện Trinity",
		"school_id": "TRINITY",
		"zone_kind": "ACADEMY",
		"is_office_zone": false,
		"show_on_world_map": true,
		"parent_zone_id": "",
		"title": "Học viện Tổng hợp Trinity",
		"subtitle": "Vườn Thánh đường, Tiệm Trà Bánh Hội Đồ Ngọt & Lễ đường",
		"scene_path": "res://scenes/hub/zones/trinity_campus.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.80, 0.27),
		"accent_color": Color(0.96, 0.62, 0.04, 1.0),
		"spawn_points": [
			{"id": "bus_stop", "label": "Trạm Xe buýt Trinity"},
			{"id": "trinity_courtyard", "label": "Sân Vườn Học viện Trinity"},
			{"id": "trinity_sweets", "label": "Tiệm Bánh Ngọt Sau Giờ Học"},
			{"id": "trinity_hall", "label": "Lễ đường Trà Chiều Trinity"},
		],
		"default_spawn_id": "bus_stop",
		"max_active_students_cap": 5,
		"unlock_students_on_visit": ["kazusa"],
		"shop_ids": ["trinity_tea_sweets"],
		"exclusive_item_ids": ["trinity_black_tea", "trinity_sweets_box", "parfait"],
		"daily_pickup_ids": ["trinity_tea_1", "trinity_sweets_1", "trinity_fabric_1", "trinity_flower_1"],
		"bgm_track": "",
		"default_comfort_fallback": 900,
		"travel_hours_cross_district": 0.5,
	},
]

static func _resolve_mod_loader(explicit_ml: Node = null) -> Node:
	if explicit_ml != null and typeof(explicit_ml) == TYPE_OBJECT and is_instance_valid(explicit_ml):
		return explicit_ml
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null

static func _copy_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw is Array:
		for item in (raw as Array):
			var s: String = str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out

static func _normalize_zone_entry(raw: Dictionary) -> Dictionary:
	var out: Dictionary = raw.duplicate(true)
	var zid: String = str(out.get("zone_id", "")).strip_edges().to_lower()
	out["zone_id"] = zid

	var dist_id: String = str(out.get("district_id", "")).strip_edges().to_upper()
	if dist_id.is_empty() and not zid.is_empty():
		dist_id = zid.to_upper()
	out["district_id"] = dist_id
	if str(out.get("district_name", "")).strip_edges().is_empty():
		out["district_name"] = dist_id

	out["school_id"] = str(out.get("school_id", "")).strip_edges().to_upper()
	var zkind: String = str(out.get("zone_kind", "ACADEMY")).strip_edges().to_upper()
	if zkind.is_empty():
		zkind = "ACADEMY"
	out["zone_kind"] = zkind
	out["is_office_zone"] = bool(out.get("is_office_zone", false))
	out["show_on_world_map"] = bool(out.get("show_on_world_map", true))
	out["parent_zone_id"] = str(out.get("parent_zone_id", "")).strip_edges().to_lower()

	var title_str: String = str(out.get("title", "")).strip_edges()
	out["title"] = title_str if not title_str.is_empty() else zid
	out["subtitle"] = str(out.get("subtitle", "")).strip_edges()
	out["scene_path"] = str(out.get("scene_path", "")).strip_edges()
	out["unlocked"] = bool(out.get("unlocked", true))

	if not (out.get("pin_position", null) is Vector2):
		out["pin_position"] = Vector2(0.5, 0.5)
	if not (out.get("accent_color", null) is Color):
		out["accent_color"] = DEFAULT_ACCENT_COLOR

	var clean_spawns: Array[Dictionary] = []
	if out.has("spawn_points") and out["spawn_points"] is Array:
		for item in (out["spawn_points"] as Array):
			if item is Dictionary:
				var sid: String = str((item as Dictionary).get("id", "")).strip_edges()
				if not sid.is_empty():
					clean_spawns.append({
						"id": sid,
						"label": str((item as Dictionary).get("label", sid)),
					})
	elif bool(out["unlocked"]):
		clean_spawns.append({"id": "default", "label": "Lối vào"})
	out["spawn_points"] = clean_spawns

	var def_spawn: String = str(out.get("default_spawn_id", "")).strip_edges()
	if def_spawn.is_empty():
		def_spawn = str(clean_spawns[0].get("id", "default")) if not clean_spawns.is_empty() else "default"
	out["default_spawn_id"] = def_spawn

	out["max_active_students_cap"] = int(out.get("max_active_students_cap", 0))
	out["unlock_students_on_visit"] = _copy_string_array(out.get("unlock_students_on_visit", []))
	out["shop_ids"] = _copy_string_array(out.get("shop_ids", []))
	out["exclusive_item_ids"] = _copy_string_array(out.get("exclusive_item_ids", []))
	out["daily_pickup_ids"] = _copy_string_array(out.get("daily_pickup_ids", []))
	out["bgm_track"] = str(out.get("bgm_track", "")).strip_edges()
	out["default_comfort_fallback"] = maxi(0, int(out.get("default_comfort_fallback", 500)))
	out["travel_hours_cross_district"] = maxf(0.0, float(out.get("travel_hours_cross_district", DEFAULT_TRAVEL_HOURS_CROSS_DISTRICT)))

	# Safety lock for mod zones that claim unlocked=true but omit or reference a missing .tscn
	if bool(out.get("is_mod", false)) and bool(out.get("unlocked", false)):
		var sp: String = str(out.get("scene_path", ""))
		if sp.is_empty() or not ResourceLoader.exists(sp):
			out["unlocked"] = false
			out["scene_missing"] = true

	return out

static func _build_merged_zones(mod_loader_override: Node = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var index_by_id: Dictionary = {}
	for z in ZONE_CATALOG:
		var norm: Dictionary = _normalize_zone_entry(z)
		var zid: String = str(norm.get("zone_id", ""))
		index_by_id[zid] = result.size()
		result.append(norm)

	var ml: Node = _resolve_mod_loader(mod_loader_override)
	if ml != null and ml.has_method(&"get_loaded_zones"):
		var raw_mod_z: Variant = ml.call(&"get_loaded_zones")
		if raw_mod_z is Dictionary:
			var mod_dict := raw_mod_z as Dictionary
			var keys: Array = mod_dict.keys()
			keys.sort()
			for k in keys:
				var mv: Variant = mod_dict[k]
				if not (mv is Dictionary):
					continue
				var mod_patch := mv as Dictionary
				var zid: String = str(mod_patch.get("zone_id", str(k))).strip_edges().to_lower()
				if zid.is_empty():
					continue
				if index_by_id.has(zid):
					var idx: int = int(index_by_id[zid])
					var merged: Dictionary = result[idx].duplicate(true)
					for mk in mod_patch.keys():
						var mval: Variant = mod_patch[mk]
						merged[mk] = mval.duplicate(true) if (mval is Dictionary or mval is Array) else mval
					result[idx] = _normalize_zone_entry(merged)
				else:
					var new_entry: Dictionary = mod_patch.duplicate(true)
					new_entry["zone_id"] = zid
					index_by_id[zid] = result.size()
					result.append(_normalize_zone_entry(new_entry))
	return result

static func get_all_zones(mod_loader_override: Node = null) -> Array[Dictionary]:
	return _build_merged_zones(mod_loader_override)

static func get_world_map_zones(mod_loader_override: Node = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for z in _build_merged_zones(mod_loader_override):
		if bool(z.get("show_on_world_map", true)):
			result.append(z)
	return result

static func get_unlocked_zones(mod_loader_override: Node = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for z in _build_merged_zones(mod_loader_override):
		if bool(z.get("unlocked", false)):
			result.append(z)
	return result

static func get_zone_def(zone_id: String, mod_loader_override: Node = null) -> Dictionary:
	var clean_id: String = zone_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return {}
	for z in _build_merged_zones(mod_loader_override):
		if str(z.get("zone_id", "")) == clean_id:
			return z
	return {}

static func get_zone_id_for_scene(scene_path: String, mod_loader_override: Node = null) -> String:
	var clean_path: String = scene_path.strip_edges().to_lower()
	if clean_path.is_empty():
		return ""
	var zones: Array[Dictionary] = _build_merged_zones(mod_loader_override)
	for z in zones:
		var z_scene: String = str(z.get("scene_path", "")).strip_edges().to_lower()
		if not z_scene.is_empty() and clean_path == z_scene:
			return str(z.get("zone_id", ""))
	for z in zones:
		var z_scene: String = str(z.get("scene_path", "")).strip_edges().to_lower()
		var zid: String = str(z.get("zone_id", ""))
		if not z_scene.is_empty() and not zid.is_empty() and clean_path.contains(zid):
			return zid
	return ""

static func get_district_for_zone(zone_id: String, mod_loader_override: Node = null) -> String:
	var zdef: Dictionary = get_zone_def(zone_id, mod_loader_override)
	return str(zdef.get("district_id", ""))

static func get_spawn_points_for_zone(zone_id: String, mod_loader_override: Node = null) -> Array[Dictionary]:
	var zdef: Dictionary = get_zone_def(zone_id, mod_loader_override)
	var raw: Variant = zdef.get("spawn_points", [])
	var out: Array[Dictionary] = []
	if raw is Array:
		for item in (raw as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out

static func get_default_spawn_for_zone(zone_id: String, mod_loader_override: Node = null) -> String:
	var zdef: Dictionary = get_zone_def(zone_id, mod_loader_override)
	var def_id: String = str(zdef.get("default_spawn_id", "")).strip_edges()
	if not def_id.is_empty():
		return def_id
	var spawns: Array[Dictionary] = get_spawn_points_for_zone(zone_id, mod_loader_override)
	if spawns.is_empty():
		return "default"
	return str(spawns[0].get("id", "default"))

static func get_travel_hours(from_zone_id: String, to_zone_id: String, mod_loader_override: Node = null) -> float:
	var clean_from: String = from_zone_id.strip_edges().to_lower()
	var clean_to: String = to_zone_id.strip_edges().to_lower()
	if clean_from.is_empty() or clean_to.is_empty() or clean_from == clean_to:
		return 0.0
	var d_from: String = get_district_for_zone(clean_from, mod_loader_override)
	var to_def: Dictionary = get_zone_def(clean_to, mod_loader_override)
	var d_to: String = str(to_def.get("district_id", ""))
	if d_from.is_empty() or d_to.is_empty() or d_from == d_to:
		return 0.0
	return maxf(0.0, float(to_def.get("travel_hours_cross_district", DEFAULT_TRAVEL_HOURS_CROSS_DISTRICT)))

static func would_trigger_curfew(current_hour: float, travel_hours: float) -> bool:
	if travel_hours <= 0.0:
		return false
	if current_hour >= 3.0 and current_hour < 7.0:
		return true
	var elapsed_since_morning: float = (current_hour - 7.0) if current_hour >= 7.0 else (current_hour + 17.0)
	return (elapsed_since_morning + travel_hours) >= 20.0

static func get_effective_student_cap(
	zone_id_or_def: Variant,
	settings_manager: Object = null,
	mod_loader_override: Node = null
) -> int:
	var settings_cap: int = 5
	if settings_manager != null and typeof(settings_manager) == TYPE_OBJECT and is_instance_valid(settings_manager) and &"max_active_students" in settings_manager:
		settings_cap = maxi(1, int(settings_manager.get(&"max_active_students")))
	var zdef: Dictionary = {}
	if zone_id_or_def is Dictionary:
		zdef = zone_id_or_def as Dictionary
	elif zone_id_or_def is String:
		zdef = get_zone_def(str(zone_id_or_def), mod_loader_override)
	var zone_cap: int = int(zdef.get("max_active_students_cap", 0))
	if zone_cap > 0:
		return maxi(1, mini(settings_cap, zone_cap))
	return maxi(1, settings_cap)

static func resolve_zone_or_fallback(zone_id: String, mod_loader_override: Node = null) -> Dictionary:
	var clean_id: String = zone_id.strip_edges().to_lower()
	if not clean_id.is_empty():
		var zdef: Dictionary = get_zone_def(clean_id, mod_loader_override)
		if not zdef.is_empty() and bool(zdef.get("unlocked", false)):
			var sp: String = str(zdef.get("scene_path", "")).strip_edges()
			if not sp.is_empty() and ResourceLoader.exists(sp):
				zdef["was_fallback"] = false
				zdef["requested_zone_id"] = clean_id
				return zdef
	var fallback: Dictionary = get_zone_def("schale_building", mod_loader_override)
	var fb_path: String = str(fallback.get("scene_path", "")).strip_edges()
	if fallback.is_empty() or fb_path.is_empty() or not ResourceLoader.exists(fb_path):
		fallback = _normalize_zone_entry(ZONE_CATALOG[0])
	fallback["was_fallback"] = true
	fallback["requested_zone_id"] = clean_id
	return fallback
