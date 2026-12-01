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

const _SHOP_CATALOG: Array[Dictionary] = [
	# Nước tăng lực hồi AP
	{
		"id": "ap_drink",
		"name": "Nước Tăng Lực Schale (+30 AP)",
		"category": "CONSUMABLE",
		"price": 220,
		"description": "Hồi ngay +30 AP khi sử dụng từ Kho đồ trên Tablet.",
	},
	# Nguyên liệu chế tạo & nấu ăn
	{
		"id": "crafting_material",
		"name": "Nguyên liệu Chế tạo Tổng hợp",
		"category": "MATERIAL",
		"price": 120,
		"description": "Nguyên liệu đa năng để chế tạo quà và nội thất.",
	},
	{
		"id": "wood",
		"name": "Gỗ Sồi Schale",
		"category": "MATERIAL",
		"price": 90,
		"description": "Nguyên liệu đóng kệ sách, bàn trà và sofa.",
	},
	{
		"id": "fabric",
		"name": "Vải Bông Mềm",
		"category": "MATERIAL",
		"price": 100,
		"description": "Nguyên liệu may thảm trải sàn và đệm sofa.",
	},
	{
		"id": "steel",
		"name": "Thép Kỹ thuật Kivotos",
		"category": "MATERIAL",
		"price": 130,
		"description": "Nguyên liệu làm khung bảng chiến thuật và máy móc.",
	},
	{
		"id": "rare_alloy",
		"name": "Hợp kim Hiếm Millennium",
		"category": "MATERIAL",
		"price": 260,
		"description": "Vật liệu cao cấp chế tạo máy bán nước, máy game và tủ kính.",
	},
	# Quà tặng
	{
		"id": "gift_flower_bouquet",
		"name": "Bó hoa Tươi Kivotos",
		"category": "GIFT",
		"price": 180,
		"description": "Quà tặng trang nhã (+25 Bond EXP cho mọi học sinh).",
	},
	{
		"id": "whale_plushie",
		"name": "Gối cá voi mềm",
		"category": "GIFT",
		"price": 320,
		"description": "Quà ưa thích của Hoshino (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "cycling_gloves",
		"name": "Găng tay đạp xe Thể thao",
		"category": "GIFT",
		"price": 320,
		"description": "Quà ưa thích của Shiroko (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "abydos_ledger",
		"name": "Sổ chi tiêu & Bút máy",
		"category": "GIFT",
		"price": 320,
		"description": "Quà ưa thích của Serika (x1.5 Bond khi tặng đúng gu!).",
	},
	{
		"id": "first_aid_stickers",
		"name": "Bộ băng cá nhân Cừu bông",
		"category": "GIFT",
		"price": 320,
		"description": "Quà ưa thích của Hanae (x1.5 Bond khi tặng đúng gu!).",
	},
	# Đồ ăn / nước giải khát sẵn sàng
	{
		"id": "canned_coffee",
		"name": "Cà phê Lon Văn phòng",
		"category": "FOOD",
		"price": 160,
		"description": "Mời nhanh học sinh để nhận Dining Buff (+8% ATK) 1 trận.",
	},
	{
		"id": "bento",
		"name": "Cơm hộp Schale Đặc biệt",
		"category": "FOOD",
		"price": 290,
		"description": "Mời học sinh thưởng thức để tăng mạnh HP và ATK/DEF 1 trận.",
	},
	{
		"id": "parfait",
		"name": "Matcha Parfait Kem tươi",
		"category": "FOOD",
		"price": 340,
		"description": "Món tráng miệng cao cấp tăng hưng phấn khi xuất kích.",
	},
]

func get_furniture_catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in _FURNITURE_CATALOG:
		out.append(entry.duplicate(true))
	return out

func get_furniture_def(furniture_id: String) -> Dictionary:
	var clean_id: String = furniture_id.strip_edges()
	for entry in _FURNITURE_CATALOG:
		if str(entry.get("id", "")) == clean_id:
			return entry.duplicate(true)
	return {}

func create_furniture_data(furniture_id: String) -> FurnitureData:
	var def: Dictionary = get_furniture_def(furniture_id)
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
	data.model_path = "mods/furniture/%s.glb" % data.id
	return data

func get_shop_catalog(category: String = "ALL") -> Array[Dictionary]:
	var clean_cat: String = category.strip_edges().to_upper()
	var out: Array[Dictionary] = []
	for entry in _SHOP_CATALOG:
		if clean_cat == "ALL" or clean_cat.is_empty() or str(entry.get("category", "")).to_upper() == clean_cat:
			out.append(entry.duplicate(true))
	return out

func get_shop_item_def(item_id: String) -> Dictionary:
	var clean_id: String = item_id.strip_edges()
	for entry in _SHOP_CATALOG:
		if str(entry.get("id", "")) == clean_id:
			return entry.duplicate(true)
	return {}
