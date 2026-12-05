# scripts/hub/WorldMapCatalog.gd
class_name WorldMapCatalog
extends RefCounted

const ZONE_CATALOG: Array[Dictionary] = [
	{
		"zone_id": "schale_building",
		"district_id": "SCHALE",
		"district_name": "Đặc khu S.C.H.A.L.E",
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
	},
	{
		"zone_id": "schale_office",
		"district_id": "SCHALE",
		"district_name": "Đặc khu S.C.H.A.L.E",
		"title": "Văn phòng Riêng Schale",
		"subtitle": "Không gian Trang trí Nội thất & Tiếp đón Học sinh",
		"scene_path": "res://scenes/hub/zones/schale_office.tscn",
		"unlocked": true,
		"pin_position": Vector2(0.32, 0.43),
		"accent_color": Color(0.05, 0.65, 0.91, 1.0),
		"spawn_points": [
			{"id": "default", "label": "Bàn làm việc Văn phòng"},
		],
	},
	{
		"zone_id": "abydos_academy",
		"district_id": "ABYDOS",
		"district_name": "Quận Sa mạc Abydos",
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
	},
	{
		"zone_id": "gehenna_district",
		"district_id": "GEHENNA",
		"district_name": "Quận Tự trị Gehenna",
		"title": "Học viện Gehenna",
		"subtitle": "Sắp ra mắt (Phase 5B) — Quảng trường Pandemonium",
		"scene_path": "",
		"unlocked": false,
		"pin_position": Vector2(0.20, 0.24),
		"accent_color": Color(0.94, 0.27, 0.27, 1.0),
		"spawn_points": [],
	},
	{
		"zone_id": "millennium_tower",
		"district_id": "MILLENNIUM",
		"district_name": "Thành phố Khoa học Millennium",
		"title": "Tháp Khoa học Millennium",
		"subtitle": "Sắp ra mắt (Phase 5B) — Phòng Lab Seminar & Veritas",
		"scene_path": "",
		"unlocked": false,
		"pin_position": Vector2(0.54, 0.21),
		"accent_color": Color(0.38, 0.40, 0.95, 1.0),
		"spawn_points": [],
	},
	{
		"zone_id": "trinity_campus",
		"district_id": "TRINITY",
		"district_name": "Quận Học viện Trinity",
		"title": "Học viện Tổng hợp Trinity",
		"subtitle": "Sắp ra mắt (Phase 5B) — Thánh đường Tea Party",
		"scene_path": "",
		"unlocked": false,
		"pin_position": Vector2(0.80, 0.27),
		"accent_color": Color(0.96, 0.62, 0.04, 1.0),
		"spawn_points": [],
	},
]

static func get_all_zones() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for z in ZONE_CATALOG:
		result.append(z.duplicate(true))
	return result

static func get_unlocked_zones() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for z in ZONE_CATALOG:
		if bool(z.get("unlocked", false)):
			result.append(z.duplicate(true))
	return result

static func get_zone_def(zone_id: String) -> Dictionary:
	var clean_id: String = zone_id.strip_edges().to_lower()
	for z in ZONE_CATALOG:
		if str(z.get("zone_id", "")) == clean_id:
			return z.duplicate(true)
	return {}

static func get_zone_id_for_scene(scene_path: String) -> String:
	var clean_path: String = scene_path.strip_edges().to_lower()
	if clean_path.is_empty():
		return ""
	for z in ZONE_CATALOG:
		var z_scene: String = str(z.get("scene_path", "")).strip_edges().to_lower()
		var zid: String = str(z.get("zone_id", ""))
		if not z_scene.is_empty() and (clean_path == z_scene or clean_path.contains(zid)):
			return zid
	return ""

static func get_district_for_zone(zone_id: String) -> String:
	var zdef: Dictionary = get_zone_def(zone_id)
	return str(zdef.get("district_id", ""))

static func get_spawn_points_for_zone(zone_id: String) -> Array[Dictionary]:
	var zdef: Dictionary = get_zone_def(zone_id)
	var raw: Variant = zdef.get("spawn_points", [])
	var out: Array[Dictionary] = []
	if raw is Array:
		for item in (raw as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out

static func get_default_spawn_for_zone(zone_id: String) -> String:
	var spawns: Array[Dictionary] = get_spawn_points_for_zone(zone_id)
	if spawns.is_empty():
		return "default"
	return str(spawns[0].get("id", "default"))

static func get_travel_hours(from_zone_id: String, to_zone_id: String) -> float:
	var clean_from: String = from_zone_id.strip_edges().to_lower()
	var clean_to: String = to_zone_id.strip_edges().to_lower()
	if clean_from.is_empty() or clean_to.is_empty() or clean_from == clean_to:
		return 0.0
	var d_from: String = get_district_for_zone(clean_from)
	var d_to: String = get_district_for_zone(clean_to)
	if d_from.is_empty() or d_to.is_empty() or d_from == d_to:
		return 0.0
	return 0.5

static func would_trigger_curfew(current_hour: float, travel_hours: float) -> bool:
	if travel_hours <= 0.0:
		return false
	if current_hour >= 3.0 and current_hour < 7.0:
		return true
	var elapsed_since_morning: float = (current_hour - 7.0) if current_hour >= 7.0 else (current_hour + 17.0)
	return (elapsed_since_morning + travel_hours) >= 20.0
