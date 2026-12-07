# scripts/hub/HubCatalogService.gd
class_name HubCatalogService
extends RefCounted

const FurnitureDataScript := preload("res://scripts/data/FurnitureData.gd")

const BASE_OFFICE_COMFORT: int = 500

const _FURNITURE_CATALOG: Array[Dictionary] = [
	{
		"id": "potted_ficus",
		"name": "Chậu cây Văn phòng",
		"grid_size": Vector2i(1, 1),
		"comfort_points": 60,
		"craft_materials": {"wood": 1, "crafting_material": 1},
		"price": 300,
		"description": "Cây xanh thanh lọc không khí đặt gọn ở góc phòng.",
	},
	{
		"id": "coffee_table",
		"name": "Bàn trà Kính Schale",
		"grid_size": Vector2i(2, 1),
		"comfort_points": 80,
		"craft_materials": {"wood": 2, "steel": 1},
		"price": 450,
		"description": "Bàn trà thấp mặt kính cyan phong cách Schale.",
	},
	{
		"id": "schale_bookshelf",
		"name": "Kệ sách Hồ sơ Schale",
		"grid_size": Vector2i(2, 1),
		"comfort_points": 90,
		"craft_materials": {"wood": 3, "crafting_material": 1},
		"price": 550,
		"description": "Kệ gỗ cao trưng bày tài liệu và hồ sơ học viện.",
	},
	{
		"id": "whiteboard_tactical",
		"name": "Bảng Chiến thuật Kivotos",
		"grid_size": Vector2i(2, 1),
		"comfort_points": 110,
		"craft_materials": {"steel": 2, "crafting_material": 2},
		"price": 650,
		"description": "Bảng trắng gắn sơ đồ hành quân và ghi chú của Sensei.",
	},
	{
		"id": "cat_plush_rug",
		"name": "Thảm Trải sàn Mềm",
		"grid_size": Vector2i(2, 2),
		"comfort_points": 120,
		"craft_materials": {"fabric": 3, "crafting_material": 1},
		"price": 700,
		"description": "Thảm dệt êm ái 2x2 rộng rãi cho khu vực tiếp khách.",
	},
	{
		"id": "lounge_sofa",
		"name": "Sofa Tiếp khách Cyan",
		"grid_size": Vector2i(2, 1),
		"comfort_points": 130,
		"craft_materials": {"wood": 2, "fabric": 3},
		"price": 800,
		"description": "Ghế sofa hai chỗ ngồi bọc nỉ xanh Schale cực êm.",
	},
	{
		"id": "snack_vending",
		"name": "Máy Bán nước Tự động",
		"grid_size": Vector2i(1, 1),
		"comfort_points": 140,
		"craft_materials": {"steel": 3, "rare_alloy": 1},
		"price": 950,
		"description": "Máy bán nước ướp lạnh 24/7 cho học sinh ghé thăm.",
	},
	{
		"id": "arcade_cabinet",
		"name": "Máy Game Thùng GDC",
		"grid_size": Vector2i(1, 1),
		"comfort_points": 160,
		"craft_materials": {"steel": 2, "rare_alloy": 1, "crafting_material": 2},
		"price": 1100,
		"description": "Máy chơi game retro gọn nhẹ rất được hội học sinh ưa thích.",
	},
	{
		"id": "display_trophy_case",
		"name": "Tủ Trưng bày Kỷ niệm",
		"grid_size": Vector2i(2, 1),
		"comfort_points": 180,
		"craft_materials": {"wood": 2, "steel": 2, "rare_alloy": 1},
		"price": 1300,
		"description": "Tủ kính phát sáng lưu giữ kỷ vật sau các chiến dịch.",
	},
]

const _SHOP_META: Dictionary = {
	"angel24": {
		"shop_id": "angel24",
		"name": "ANGEL 24  //  QUẦY TIẾP TẾ SCHALE (TẦNG 1)",
		"greeting": "Chọn vật phẩm để mua bằng Credits kiếm được từ Làm việc & Phó bản.",
		"zone_id": "schale_building",
		"ui_theme": {
			"theme_resource_path": "",
			"accent_color": "#22C7FF",
			"panel_bg_color": "#F3F9FEEE",
			"header_bg_color": "#0F2744FF",
			"title_color": "#FFFFFF",
			"badge_text": "✦ ANGEL 24 • SCHALE 1F ✦",
			"header_title": "ANGEL 24  //  QUẦY TIẾP TẾ SCHALE (TẦNG 1)",
			"header_subtitle": "Vật tư & Quà tặng Tiêu chuẩn Schale",
			"clerk_greeting": "Chọn vật phẩm để mua bằng Credits kiếm được từ Làm việc & Phó bản.",
			"banner_texture_path": "",
		},
	},
	"shiba_ramen": {
		"shop_id": "shiba_ramen",
		"name": "SHIBA SEKI RAMEN  //  QUÁN MÌ SA MẠC ABYDOS",
		"greeting": "Đặc sản Abydos, gia vị hầm xương và mì mang về cho Sensei!",
		"zone_id": "abydos_academy",
		"ui_theme": {
			"theme_resource_path": "",
			"accent_color": "#F59E0B",
			"panel_bg_color": "#FFF7EDEE",
			"header_bg_color": "#7C2D12FF",
			"title_color": "#FEF3C7",
			"badge_text": "✦ SHIBA SEKI RAMEN • ABYDOS ✦",
			"header_title": "SHIBA SEKI RAMEN  //  QUÁN MÌ SA MẠC ABYDOS",
			"header_subtitle": "Đặc sản Chashu Ramen & Gia vị Vùng cát",
			"clerk_greeting": "Mời Sensei dùng Ramen cùng học sinh hoặc mua đặc sản Abydos mang về!",
			"banner_texture_path": "",
		},
	},
	"millennium_tech_shop": {
		"shop_id": "millennium_tech_shop",
		"name": "MILLENNIUM TECH SUPPLY  //  KHO LINH KIỆN SEMINAR",
		"greeting": "Vật liệu công nghệ cao Millennium & Hợp kim Hiếm giá ưu đãi!",
		"zone_id": "millennium_tower",
		"ui_theme": {
			"theme_resource_path": "",
			"accent_color": "#6366F1",
			"panel_bg_color": "#0F1E36EE",
			"header_bg_color": "#1E1B4BFF",
			"title_color": "#E0E7FF",
			"badge_text": "✦ MILLENNIUM TECH SUPPLY ✦",
			"header_title": "MILLENNIUM TECH SUPPLY  //  KHO LINH KIỆN SEMINAR",
			"header_subtitle": "Vật tư Công nghệ Cao Seminar & Veritas",
			"clerk_greeting": "Chào mừng Sensei! Hôm nay phòng Lab cần linh kiện gì nào?",
			"banner_texture_path": "",
		},
	},
	"trinity_tea_sweets": {
		"shop_id": "trinity_tea_sweets",
		"name": "TRINITY TEA & SWEETS  //  TIỆM BÁNH TRÀ HỌC VIỆN TRINITY",
		"greeting": "Hồng trà thượng hạng và hộp bánh ngọt hảo hạng từ Hội Đồ Ngọt!",
		"zone_id": "trinity_campus",
		"ui_theme": {
			"theme_resource_path": "",
			"accent_color": "#F472B6",
			"panel_bg_color": "#FFF9F5EE",
			"header_bg_color": "#831843FF",
			"title_color": "#FFF1F2",
			"badge_text": "✦ TRINITY TEA & SWEETS ✦",
			"header_title": "TRINITY TEA & SWEETS  //  TIỆM BÁNH TRÀ TRINITY",
			"header_subtitle": "Tiệc Trà Chiều & Đồ Ngọt After-School Sweets Club",
			"clerk_greeting": "Mời Sensei thưởng thức Hồng trà & Bánh ngọt cùng học sinh Trinity!",
			"banner_texture_path": "",
		},
	},
	"gehenna_spice_market": {
		"shop_id": "gehenna_spice_market",
		"name": "GEHENNA GOURMET & SPICE  //  CHỢ ẨM THỰC PANDEMONIUM",
		"greeting": "Gia vị cay nồng và món ăn đặc sản CLB Nghiên cứu Ẩm thực Gehenna!",
		"zone_id": "gehenna_district",
		"ui_theme": {
			"theme_resource_path": "",
			"accent_color": "#EF4444",
			"panel_bg_color": "#1C1518EE",
			"header_bg_color": "#7F1D1DFF",
			"title_color": "#FEE2E2",
			"badge_text": "✦ GEHENNA GOURMET & SPICE ✦",
			"header_title": "GEHENNA GOURMET & SPICE  //  CHỢ ẨM THỰC GEHENNA",
			"header_subtitle": "Mỹ vị Cay Nồng & Gia vị CLB Nghiên cứu Ẩm thực",
			"clerk_greeting": "Mời Sensei nếm thử ẩm thực Gehenna hoặc mua Gia vị Cay mang về!",
			"banner_texture_path": "",
		},
	},
}

const _DINING_VENUES: Dictionary = {
	"shiba_ramen": {
		"venue_id": "shiba_ramen",
		"shop_id": "shiba_ramen",
		"dine_in_food_id": "jumbo_chashu_ramen",
		"dine_in_name": "Ramen Chashu Shiba Seki",
		"dine_in_icon": "🍜",
		"dine_in_price": 280,
		"ap_restore": 15,
		"default_companion": "serika",
		"affinity_hint": "Học sinh Abydos: ★ Hợp gu quán này",
		"status_intro": "Mời Sensei dùng bữa cùng học sinh hoặc mua đặc sản Abydos mang về!",
		"takeout_title": "🥡 Mua mang về — Đặc sản Shiba Seki (Vào Kho Tablet)",
		"base_buff": {
			"hp_mult": 1.12,
			"atk_mult": 1.10,
			"def_mult": 1.08,
			"label": "Shiba Seki Chashu Ramen (+12% HP, +10% ATK, +8% DEF)",
			"item_name": "Tô Ramen Chashu Đặc biệt",
		},
	},
	"trinity_sweets_cafe": {
		"venue_id": "trinity_sweets_cafe",
		"shop_id": "trinity_tea_sweets",
		"dine_in_food_id": "trinity_sweets_box",
		"dine_in_name": "Set Trà & Bánh Ngọt Trinity",
		"dine_in_icon": "🍰",
		"dine_in_price": 260,
		"ap_restore": 15,
		"default_companion": "kazusa",
		"affinity_hint": "Học sinh Trinity / Hội Đồ Ngọt: ★ Hợp gu quán này",
		"status_intro": "Mời Sensei thưởng thức Tiệc trà bánh cùng học sinh hoặc mua đặc sản Trinity!",
		"takeout_title": "🥡 Mua mang về — Đặc sản Tiệm Trà Bánh Trinity (Vào Kho Tablet)",
		"base_buff": {
			"hp_mult": 1.08,
			"atk_mult": 1.10,
			"def_mult": 1.10,
			"label": "Tiệc Trà Bánh Trinity (+10% ATK/DEF, +8% HP)",
			"item_name": "Set Hồng trà & Bánh Ngọt Trinity",
		},
	},
	"gehenna_gourmet_stall": {
		"venue_id": "gehenna_gourmet_stall",
		"shop_id": "gehenna_spice_market",
		"dine_in_food_id": "ramen",
		"dine_in_name": "Mì Cay Phố Ẩm thực Gehenna",
		"dine_in_icon": "🌶",
		"dine_in_price": 290,
		"ap_restore": 15,
		"default_companion": "haruna",
		"affinity_hint": "Học sinh Gehenna / CLB Ẩm thực: ★ Hợp gu quán này",
		"status_intro": "Mời Sensei dùng Mì Cay Gehenna cùng học sinh hoặc mua Gia vị Cay mang về!",
		"takeout_title": "🥡 Mua mang về — Chợ Gia vị Ẩm thực Gehenna (Vào Kho Tablet)",
		"base_buff": {
			"hp_mult": 1.06,
			"atk_mult": 1.14,
			"def_mult": 1.06,
			"label": "Mì Cay Ẩm thực Gehenna (+14% ATK, +6% HP/DEF)",
			"item_name": "Tô Mì Cay Đặc sản Gehenna",
		},
	},
}

const _SHOP_CATALOG: Array[Dictionary] = [
	# Nước tăng lực hồi AP
	{
		"id": "ap_drink",
		"name": "Nước Tăng Lực Schale (+30 AP)",
		"category": "CONSUMABLE",
		"price": 220,
		"shop_ids": ["angel24", "shiba_ramen", "millennium_tech_shop", "trinity_tea_sweets", "gehenna_spice_market"],
		"exclusive_school": "",
		"description": "Hồi ngay +30 AP khi sử dụng từ Kho đồ trên Tablet.",
	},
	# Nguyên liệu chế tạo & nấu ăn
	{
		"id": "crafting_material",
		"name": "Nguyên liệu Chế tạo Tổng hợp",
		"category": "MATERIAL",
		"price": 120,
		"shop_ids": ["angel24", "millennium_tech_shop"],
		"exclusive_school": "",
		"description": "Nguyên liệu đa năng để chế tạo quà và nội thất.",
	},
	{
		"id": "wood",
		"name": "Gỗ Sồi Schale",
		"category": "MATERIAL",
		"price": 90,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Nguyên liệu đóng kệ sách, bàn trà và sofa.",
	},
	{
		"id": "fabric",
		"name": "Vải Bông Mềm",
		"category": "MATERIAL",
		"price": 100,
		"shop_ids": ["angel24", "trinity_tea_sweets"],
		"exclusive_school": "",
		"description": "Nguyên liệu may thảm trải sàn và đệm sofa.",
	},
	{
		"id": "steel",
		"name": "Thép Kỹ thuật Kivotos",
		"category": "MATERIAL",
		"price": 130,
		"shop_ids": ["angel24", "millennium_tech_shop", "gehenna_spice_market"],
		"exclusive_school": "",
		"description": "Nguyên liệu làm khung bảng chiến thuật và máy móc.",
	},
	{
		"id": "rare_alloy",
		"name": "Hợp kim Hiếm Millennium",
		"category": "MATERIAL",
		"price": 260,
		"shop_prices": {"millennium_tech_shop": 180},
		"shop_ids": ["angel24", "millennium_tech_shop"],
		"exclusive_school": "",
		"description": "Vật liệu cao cấp chế tạo máy bán nước, máy game và tủ kính (rẻ hơn tại Millennium!).",
	},
	# Quà tặng
	{
		"id": "gift_flower_bouquet",
		"name": "Bó hoa Tươi Kivotos",
		"category": "GIFT",
		"price": 180,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà tặng trang nhã (+25 Bond EXP cho mọi học sinh).",
	},
	{
		"id": "whale_plushie",
		"name": "Gối cá voi mềm",
		"category": "GIFT",
		"price": 320,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà ưa thích của Hoshino (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "cycling_gloves",
		"name": "Găng tay đạp xe Thể thao",
		"category": "GIFT",
		"price": 320,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà ưa thích của Shiroko (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "abydos_ledger",
		"name": "Sổ chi tiêu & Bút máy",
		"category": "GIFT",
		"price": 320,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà ưa thích của Serika (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "first_aid_stickers",
		"name": "Bộ băng cá nhân Cừu bông",
		"category": "GIFT",
		"price": 320,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà ưa thích của Hanae (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "gold_card",
		"name": "Thẻ Vàng Phiên bản Giới hạn",
		"category": "GIFT",
		"price": 320,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà ưa thích của Nonomi (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "antique_teacup",
		"name": "Tách Trà Cổ điển Abydos",
		"category": "GIFT",
		"price": 320,
		"shop_ids": ["angel24"],
		"exclusive_school": "",
		"description": "Quà ưa thích của Ayane (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "precision_toolkit",
		"name": "Bộ tua-vít Chính xác",
		"category": "GIFT",
		"price": 300,
		"shop_ids": ["millennium_tech_shop"],
		"exclusive_school": "MILLENNIUM",
		"description": "Bộ dụng cụ cơ khí chuẩn Millennium (Quà ưa thích của Yuuka & Hibiki!).",
	},
	{
		"id": "herbal_tea_set",
		"name": "Bộ ấm trà Thảo mộc",
		"category": "GIFT",
		"price": 300,
		"shop_ids": ["trinity_tea_sweets"],
		"exclusive_school": "TRINITY",
		"description": "Ấm sứ nhỏ kèm túi thảo mộc dịu nhẹ (Quà ưa thích của Hina & Serina!).",
	},
	# Đồ ăn / nước giải khát sẵn sàng (Angel 24 & Khu vực)
	{
		"id": "canned_coffee",
		"name": "Cà phê Lon Văn phòng",
		"category": "FOOD",
		"price": 160,
		"shop_ids": ["angel24", "shiba_ramen", "millennium_tech_shop"],
		"exclusive_school": "",
		"description": "Mời nhanh học sinh để nhận Dining Buff (+8% ATK) 1 trận.",
	},
	{
		"id": "bento",
		"name": "Cơm hộp Schale Đặc biệt",
		"category": "FOOD",
		"price": 290,
		"shop_ids": ["angel24", "gehenna_spice_market"],
		"exclusive_school": "",
		"description": "Mời học sinh thưởng thức để tăng mạnh HP và ATK/DEF 1 trận.",
	},
	{
		"id": "parfait",
		"name": "Matcha Parfait Kem tươi",
		"category": "FOOD",
		"price": 340,
		"shop_ids": ["angel24", "trinity_tea_sweets"],
		"exclusive_school": "",
		"description": "Món tráng miệng cao cấp tăng hưng phấn khi xuất kích.",
	},
	# Mặt hàng độc quyền theo Zone
	{
		"id": "ramen",
		"name": "Shiba Seki Ramen Nóng (Mang về)",
		"category": "FOOD",
		"price": 160,
		"shop_ids": ["shiba_ramen", "gehenna_spice_market"],
		"exclusive_school": "ABYDOS",
		"description": "Đặc sản Shiba Seki mang về (+ATK/HP 1 trận & +Bond EXP).",
	},
	{
		"id": "jumbo_chashu_ramen",
		"name": "Mì Chashu Đặc biệt Master Shiba",
		"category": "FOOD",
		"price": 260,
		"shop_ids": ["shiba_ramen"],
		"exclusive_school": "ABYDOS",
		"description": "Món đặc sản Abydos mang về, tăng mạnh chiến lực & Bond EXP!",
	},
	{
		"id": "abydos_spice_pack",
		"name": "Gia vị Sa mạc Abydos",
		"category": "MATERIAL",
		"price": 140,
		"shop_ids": ["shiba_ramen"],
		"exclusive_school": "ABYDOS",
		"description": "Gia vị thảo mộc độc quyền của vùng sa mạc Abydos.",
	},
	{
		"id": "desert_relic",
		"name": "Cổ vật Cát Abydos",
		"category": "MATERIAL",
		"price": 240,
		"shop_ids": ["shiba_ramen"],
		"exclusive_school": "ABYDOS",
		"description": "Kỷ vật cổ tìm thấy quanh khu vực Học viện Abydos.",
	},
	{
		"id": "millennium_microchip",
		"name": "Vi mạch Millennium",
		"category": "MATERIAL",
		"price": 210,
		"shop_ids": ["millennium_tech_shop"],
		"exclusive_school": "MILLENNIUM",
		"description": "Linh kiện điện tử chính xác cao độc quyền Millennium.",
	},
	{
		"id": "trinity_black_tea",
		"name": "Hồng trà Thượng hạng Trinity",
		"category": "MATERIAL",
		"price": 170,
		"shop_ids": ["trinity_tea_sweets"],
		"exclusive_school": "TRINITY",
		"description": "Hồng trà hảo hạng dành cho tiệc trà Trinity.",
	},
	{
		"id": "trinity_sweets_box",
		"name": "Hộp Bánh Ngọt Trinity",
		"category": "FOOD",
		"price": 250,
		"shop_ids": ["trinity_tea_sweets"],
		"exclusive_school": "TRINITY",
		"description": "Hộp bánh ngọt đặc sản của Hội Đồ Ngọt Trinity.",
	},
	{
		"id": "gehenna_hot_spice",
		"name": "Gia vị Cay Gehenna",
		"category": "MATERIAL",
		"price": 165,
		"shop_ids": ["gehenna_spice_market"],
		"exclusive_school": "GEHENNA",
		"description": "Gia vị cay nồng độc quyền tại khu tự trị Gehenna.",
	},
]

func get_furniture_catalog(mod_loader_override: Node = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var index_by_id: Dictionary = {}
	for entry in _FURNITURE_CATALOG:
		var copy: Dictionary = entry.duplicate(true)
		index_by_id[str(copy.get("id", ""))] = out.size()
		out.append(copy)
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	if ml != null and ml.has_method(&"get_loaded_furniture"):
		var raw_mod_f: Variant = ml.call(&"get_loaded_furniture")
		if raw_mod_f is Dictionary:
			var mod_f_dict := raw_mod_f as Dictionary
			var keys: Array = mod_f_dict.keys()
			keys.sort()
			for k in keys:
				var f_val: Variant = mod_f_dict[k]
				if f_val is Dictionary:
					var f_copy: Dictionary = (f_val as Dictionary).duplicate(true)
					var fid: String = str(f_copy.get("id", str(k)))
					if index_by_id.has(fid):
						out[int(index_by_id[fid])] = f_copy
					else:
						index_by_id[fid] = out.size()
						out.append(f_copy)
	return out

func get_furniture_def(furniture_id: String, mod_loader_override: Node = null) -> Dictionary:
	var clean_id: String = furniture_id.strip_edges()
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	if ml != null and ml.has_method(&"get_loaded_furniture"):
		var raw_mod_f: Variant = ml.call(&"get_loaded_furniture")
		if raw_mod_f is Dictionary and (raw_mod_f as Dictionary).has(clean_id):
			var mod_entry: Variant = (raw_mod_f as Dictionary)[clean_id]
			if mod_entry is Dictionary:
				return (mod_entry as Dictionary).duplicate(true)
	for entry in _FURNITURE_CATALOG:
		if str(entry.get("id", "")) == clean_id:
			return entry.duplicate(true)
	return {}

func create_furniture_data(furniture_id: String, mod_loader_override: Node = null) -> FurnitureData:
	var def: Dictionary = get_furniture_def(furniture_id, mod_loader_override)
	if def.is_empty():
		return null
	var data := FurnitureDataScript.new()
	data.id = str(def.get("id", ""))
	data.name = str(def.get("name", data.id))
	var gsize: Variant = def.get("grid_size", Vector2i(1, 1))
	data.grid_size = gsize if gsize is Vector2i else Vector2i(1, 1)
	data.comfort_points = int(def.get("comfort_points", 100))
	var mats: Variant = def.get("craft_materials", {})
	data.craft_materials = (mats as Dictionary).duplicate(true) if mats is Dictionary else {}
	data.price = int(def.get("price", 500))
	data.model_path = str(def.get("model_path", "mods/furniture/%s.glb" % data.id))
	return data

func _resolve_mod_loader(explicit_ml: Node = null) -> Node:
	if explicit_ml != null and is_instance_valid(explicit_ml):
		return explicit_ml
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null

static func normalize_shop_id(shop_id: String) -> String:
	var clean_id: String = shop_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return "angel24"
	if clean_id == "shiba_seki_ramen":
		return "shiba_ramen"
	if clean_id == "trinity_sweets_cafe":
		return "trinity_tea_sweets"
	if clean_id == "gehenna_gourmet_stall":
		return "gehenna_spice_market"
	return clean_id

static func normalize_venue_id(venue_id: String) -> String:
	var clean_id: String = venue_id.strip_edges().to_lower()
	if clean_id.is_empty() or clean_id == "shiba_seki_ramen":
		return "shiba_ramen"
	if clean_id == "trinity_tea_sweets":
		return "trinity_sweets_cafe"
	if clean_id == "gehenna_spice_market":
		return "gehenna_gourmet_stall"
	return clean_id

func get_shop_meta(shop_id: String, mod_loader_override: Node = null) -> Dictionary:
	var norm_id: String = normalize_shop_id(shop_id)
	var meta: Dictionary = {
		"shop_id": norm_id,
		"name": "%s  //  CỬA HÀNG TIẾP TẾ" % norm_id.to_upper(),
		"greeting": "Chọn vật phẩm để mua bằng Credits.",
		"zone_id": "",
		"ui_theme": {},
	}
	if _SHOP_META.has(norm_id):
		meta = (_SHOP_META[norm_id] as Dictionary).duplicate(true)
	if not meta.has("ui_theme") or not (meta["ui_theme"] is Dictionary):
		meta["ui_theme"] = {}
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	if ml != null and ml.has_method(&"get_loaded_shops"):
		var raw_shops: Variant = ml.call(&"get_loaded_shops")
		if raw_shops is Dictionary and (raw_shops as Dictionary).has(norm_id):
			var mod_s: Variant = (raw_shops as Dictionary)[norm_id]
			if mod_s is Dictionary:
				var ms := mod_s as Dictionary
				var mname: String = str(ms.get("name", "")).strip_edges()
				var mgreet: String = str(ms.get("greeting", "")).strip_edges()
				var mzone: String = str(ms.get("zone_id", "")).strip_edges()
				if not mname.is_empty():
					meta["name"] = mname
				if not mgreet.is_empty():
					meta["greeting"] = mgreet
				if not mzone.is_empty():
					meta["zone_id"] = mzone
				var mtheme: Variant = ms.get("ui_theme", {})
				if mtheme is Dictionary and not (mtheme as Dictionary).is_empty():
					var merged_theme: Dictionary = (meta.get("ui_theme", {}) as Dictionary).duplicate(true)
					for tk in (mtheme as Dictionary).keys():
						merged_theme[tk] = (mtheme as Dictionary)[tk]
					meta["ui_theme"] = merged_theme
	return meta

func get_dining_venue_config(venue_id: String, mod_loader_override: Node = null) -> Dictionary:
	var vid: String = normalize_venue_id(venue_id)
	var base_cfg: Dictionary = (_DINING_VENUES[vid] as Dictionary).duplicate(true) if _DINING_VENUES.has(vid) else (_DINING_VENUES["shiba_ramen"] as Dictionary).duplicate(true)
	if not _DINING_VENUES.has(vid):
		base_cfg["venue_id"] = vid
		base_cfg["shop_id"] = normalize_shop_id(vid)
	var sid: String = str(base_cfg.get("shop_id", "shiba_ramen"))
	base_cfg["shop_meta"] = get_shop_meta(sid, mod_loader_override)
	return base_cfg

func get_shop_catalog_for_shop(shop_id: String, category: String = "ALL", mod_loader_override: Node = null) -> Array[Dictionary]:
	var norm_shop: String = normalize_shop_id(shop_id)
	var clean_cat: String = category.strip_edges().to_upper()
	var out: Array[Dictionary] = []
	var index_by_id: Dictionary = {}
	for entry in _SHOP_CATALOG:
		var raw_sids: Variant = entry.get("shop_ids", ["angel24"])
		var belongs: bool = (raw_sids is Array) and (raw_sids as Array).has(norm_shop)
		if not belongs:
			continue
		var copy: Dictionary = entry.duplicate(true)
		var sp_var: Variant = copy.get("shop_prices", {})
		if sp_var is Dictionary and (sp_var as Dictionary).has(norm_shop):
			copy["price"] = int((sp_var as Dictionary)[norm_shop])
		if clean_cat == "ALL" or clean_cat.is_empty() or str(copy.get("category", "")).to_upper() == clean_cat:
			index_by_id[str(copy.get("id", ""))] = out.size()
			out.append(copy)

	var ml: Node = _resolve_mod_loader(mod_loader_override)
	if ml != null and ml.has_method(&"get_loaded_shops"):
		var raw_shops: Variant = ml.call(&"get_loaded_shops")
		if raw_shops is Dictionary and (raw_shops as Dictionary).has(norm_shop):
			var mod_s: Variant = (raw_shops as Dictionary)[norm_shop]
			if mod_s is Dictionary:
				var raw_items: Variant = (mod_s as Dictionary).get("items", [])
				if raw_items is Array:
					for raw_it in (raw_items as Array):
						if not (raw_it is Dictionary):
							continue
						var mcopy: Dictionary = (raw_it as Dictionary).duplicate(true)
						var iid: String = str(mcopy.get("id", ""))
						if iid.is_empty():
							continue
						var item_cat: String = str(mcopy.get("category", "MATERIAL")).to_upper()
						if not (clean_cat == "ALL" or clean_cat.is_empty() or item_cat == clean_cat):
							continue
						if index_by_id.has(iid):
							out[int(index_by_id[iid])] = mcopy
						else:
							index_by_id[iid] = out.size()
							out.append(mcopy)
	return out

func get_shop_catalog(category: String = "ALL") -> Array[Dictionary]:
	return get_shop_catalog_for_shop("angel24", category, null)

func get_shop_item_def(item_id: String, shop_id: String = "", mod_loader_override: Node = null) -> Dictionary:
	var clean_id: String = item_id.strip_edges()
	if clean_id.is_empty():
		return {}
	if not shop_id.strip_edges().is_empty():
		for entry in get_shop_catalog_for_shop(shop_id, "ALL", mod_loader_override):
			if str(entry.get("id", "")) == clean_id:
				return entry
		return {}
	for entry in get_shop_catalog_for_shop("angel24", "ALL", mod_loader_override):
		if str(entry.get("id", "")) == clean_id:
			return entry
	for entry in _SHOP_CATALOG:
		if str(entry.get("id", "")) == clean_id:
			return entry.duplicate(true)
	var ml: Node = _resolve_mod_loader(mod_loader_override)
	if ml != null and ml.has_method(&"get_loaded_shops"):
		var raw_shops: Variant = ml.call(&"get_loaded_shops")
		if raw_shops is Dictionary:
			for raw_sid in (raw_shops as Dictionary).keys():
				var sdict: Variant = (raw_shops as Dictionary)[raw_sid]
				if sdict is Dictionary and (sdict as Dictionary).get("items", []) is Array:
					for raw_it in ((sdict as Dictionary)["items"] as Array):
						if raw_it is Dictionary and str((raw_it as Dictionary).get("id", "")) == clean_id:
							return (raw_it as Dictionary).duplicate(true)
	return {}
