# scripts/hub/StudentCatalogService.gd
class_name StudentCatalogService
extends RefCounted

const PLACEHOLDER_NORMAL_MODEL: String = "res://assets/placeholders/placeholder_normal.glb"
const PLACEHOLDER_CHIBI_MODEL: String = "res://assets/placeholders/placeholder_chibi.glb"

const SCHALE_INITIAL_VISITOR_IDS: Array[String] = [
	"hoshino",
	"shiroko",
	"serika",
	"hanae",
	"hibiki",
	"serina",
]

const BUILTIN_STUDENT_IDS: Array[String] = [
	"hoshino",
	"shiroko",
	"serika",
	"nonomi",
	"ayane",
	"hanae",
	"hibiki",
	"serina",
	"yuuka",
	"kazusa",
	"hina",
	"haruna",
]

const BOND_GATE_LEVELS: Array[int] = [5, 10, 15, 20]

const _ITEM_CATALOG: Dictionary = {
	# Quà tặng ưa thích / thông dụng
	"whale_plushie": {
		"id": "whale_plushie",
		"name": "Gối cá voi mềm",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Gối ôm hình cá voi cực êm, rất hợp để ngủ trưa ở phòng làm việc.",
	},
	"cycling_gloves": {
		"id": "cycling_gloves",
		"name": "Găng tay đạp xe Thể thao",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Găng tay thoáng khí giúp bám tay lái chắc chắn trên mọi cung đường Abydos.",
	},
	"abydos_ledger": {
		"id": "abydos_ledger",
		"name": "Sổ chi tiêu & Bút máy",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Sổ ghi chép ngân sách có phân trang rõ ràng dành cho kế toán trưởng.",
	},
	"first_aid_stickers": {
		"id": "first_aid_stickers",
		"name": "Bộ băng cá nhân Cừu bông",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Băng dán y tế nhiều màu sắc đáng yêu của Hội Cứu thương.",
	},
	"precision_toolkit": {
		"id": "precision_toolkit",
		"name": "Bộ tua-vít Chính xác",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Bộ dụng cụ cơ khí chuẩn Millennium dùng để tinh chỉnh cối pháo & drone.",
	},
	"herbal_tea_set": {
		"id": "herbal_tea_set",
		"name": "Bộ ấm trà Thảo mộc",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Ấm sứ nhỏ kèm túi thảo mộc dịu nhẹ giúp thư giãn sau ca trực.",
	},
	"gold_card": {
		"id": "gold_card",
		"name": "Thẻ Vàng Phiên bản Giới hạn",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Quà tặng sang trọng rất được Nonomi yêu thích (x1.5 Bond khi tặng đúng gu!).",
	},
	"antique_teacup": {
		"id": "antique_teacup",
		"name": "Tách Trà Cổ điển Abydos",
		"category": "GIFT",
		"bond_bonus": 40,
		"description": "Bộ tách sứ tinh tế giúp Ayane thư giãn sau giờ thống kê sổ sách (x1.5 Bond).",
	},
	"gift_flower_bouquet": {
		"id": "gift_flower_bouquet",
		"name": "Bó hoa Tươi Kivotos",
		"category": "GIFT",
		"bond_bonus": 25,
		"description": "Món quà cảm ơn thanh lịch dành tặng bất kỳ học sinh nào ghé Schale.",
	},
	# Món ăn mang lại Bond + Dining Buff 1 trận
	"parfait": {
		"id": "parfait",
		"name": "Matcha Parfait Kem tươi",
		"category": "FOOD",
		"bond_bonus": 45,
		"quality": "PERFECT",
		"buff": {"hp_mult": 1.06, "atk_mult": 1.12, "def_mult": 1.04, "label": "Ngọt ngào Tỉnh táo (+12% ATK, +6% HP, +4% DEF)"},
		"description": "Món tráng miệng mát lạnh giúp tăng hưng phấn khi xuất kích.",
	},
	"bento": {
		"id": "bento",
		"name": "Cơm hộp Schale Đặc biệt",
		"category": "FOOD",
		"bond_bonus": 38,
		"quality": "GOOD",
		"buff": {"hp_mult": 1.12, "atk_mult": 1.08, "def_mult": 1.08, "label": "Cơm hộp Đủ chất (+12% HP, +8% ATK/DEF)"},
		"description": "Bữa ăn đầy đủ dinh dưỡng giúp cả đội bền bỉ suốt dungeon.",
	},
	"ramen": {
		"id": "ramen",
		"name": "Shiba Seki Ramen Nóng",
		"category": "FOOD",
		"bond_bonus": 38,
		"quality": "GOOD",
		"buff": {"hp_mult": 1.05, "atk_mult": 1.15, "def_mult": 1.00, "label": "Sức nóng Abydos (+15% ATK, +5% HP)"},
		"description": "Tô ramen đậm vị truyền thống giúp tăng mạnh hỏa lực.",
	},
	"jumbo_chashu_ramen": {
		"id": "jumbo_chashu_ramen",
		"name": "Mì Chashu Đặc biệt Master Shiba",
		"category": "FOOD",
		"bond_bonus": 45,
		"quality": "PERFECT",
		"buff": {"hp_mult": 1.15, "atk_mult": 1.14, "def_mult": 1.10, "label": "Mì Chashu Đặc biệt (+15% HP, +14% ATK, +10% DEF)"},
		"description": "Đặc sản trứ danh của tiệm mì Shiba Seki tại Abydos giúp toàn đội sung sức.",
	},
	"croissant": {
		"id": "croissant",
		"name": "Bánh sừng bò Bơ giòn",
		"category": "FOOD",
		"bond_bonus": 32,
		"quality": "GOOD",
		"buff": {"hp_mult": 1.08, "atk_mult": 1.06, "def_mult": 1.10, "label": "Bơ giòn Vững chãi (+10% DEF, +8% HP, +6% ATK)"},
		"description": "Món bánh nướng thơm lừng tiếp thêm sức phòng thủ ổn định.",
	},
	"coffee": {
		"id": "coffee",
		"name": "Cà phê Phin Kỹ thuật",
		"category": "FOOD",
		"bond_bonus": 32,
		"quality": "GOOD",
		"buff": {"hp_mult": 1.04, "atk_mult": 1.10, "def_mult": 1.06, "label": "Cà phê Tập trung (+10% ATK, +6% DEF, +4% HP)"},
		"description": "Giúp đầu óc tỉnh táo và thao tác ngắm bắn chuẩn xác hơn.",
	},
	"canned_coffee": {
		"id": "canned_coffee",
		"name": "Cà phê Lon Văn phòng",
		"category": "FOOD",
		"bond_bonus": 22,
		"quality": "NORMAL",
		"buff": {"hp_mult": 1.04, "atk_mult": 1.08, "def_mult": 1.04, "label": "Cà phê Lon Tỉnh táo (+8% ATK, +4% HP/DEF)"},
		"description": "Lon cà phê ướp lạnh trên bàn làm việc của Sensei, có thể mời học sinh uống ngay.",
	},
	"tea": {
		"id": "tea",
		"name": "Trà xanh Thảo mộc Ấm",
		"category": "FOOD",
		"bond_bonus": 35,
		"quality": "GOOD",
		"buff": {"hp_mult": 1.14, "atk_mult": 1.05, "def_mult": 1.10, "label": "Bình tâm Dược liệu (+14% HP, +10% DEF, +5% ATK)"},
		"description": "Hương trà thanh nhẹ giúp phục hồi thể lực và giữ vững đội hình.",
	},
	"schale_ration_pack": {
		"id": "schale_ration_pack",
		"name": "Khẩu phần Chiến đấu Schale",
		"category": "FOOD",
		"bond_bonus": 25,
		"quality": "NORMAL",
		"buff": {"hp_mult": 1.08, "atk_mult": 1.08, "def_mult": 1.08, "label": "Hậu cần Schale (+8% HP/ATK/DEF)"},
		"description": "Gói tiếp tế chiến trường tiêu chuẩn của Schale.",
	},
	# Vật phẩm tiêu hao & nguyên liệu chế tạo
	"ap_drink": {
		"id": "ap_drink",
		"name": "Nước Tăng Lực Schale (+30 AP)",
		"category": "CONSUMABLE",
		"bond_bonus": 0,
		"description": "Thức uống phục hồi nhanh 30 AP cho Sensei sử dụng ngay tại Kho đồ.",
	},
	"crafting_material": {
		"id": "crafting_material",
		"name": "Nguyên liệu Chế tạo Tổng hợp",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Linh kiện đa dụng dùng để chế tạo quà tặng và nội thất Schale.",
	},
	"wood": {
		"id": "wood",
		"name": "Gỗ Sồi Schale",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Gỗ hoàn thiện chất lượng cao dùng tại Crafting Chamber.",
	},
	"fabric": {
		"id": "fabric",
		"name": "Vải Bông Mềm",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Chất liệu vải êm ái dùng làm thảm, rèm và sofa văn phòng.",
	},
	"steel": {
		"id": "steel",
		"name": "Thép Kỹ thuật Kivotos",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Khung thép nhẹ chịu lực cho bàn tủ và thiết bị điện tử.",
	},
	"rare_alloy": {
		"id": "rare_alloy",
		"name": "Hợp kim Hiếm Millennium",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Hợp kim công nghệ cao dùng chế tạo máy móc và tủ trưng bày.",
	},
	"abyss_relic": {
		"id": "abyss_relic",
		"name": "Cổ vật Thử thách Abyss",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Chiến lợi phẩm hiếm thu được từ các phó bản cấp cao.",
	},
	"desert_relic": {
		"id": "desert_relic",
		"name": "Cổ vật Cát Abydos",
		"category": "MATERIAL",
		"bond_bonus": 20,
		"description": "Kỷ vật cổ bị vùi dưới cát trắng khuôn viên Abydos, có thể dùng trao đổi hoặc làm quà lưu niệm.",
	},
	# Vật liệu & Đặc sản độc quyền theo Zone (Phase 5 Sub-project 3)
	"abydos_spice_pack": {
		"id": "abydos_spice_pack",
		"name": "Gia vị Sa mạc Abydos",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Gói thảo mộc và gia vị hầm xương đặc trưng vùng sa mạc Abydos.",
	},
	"millennium_microchip": {
		"id": "millennium_microchip",
		"name": "Vi mạch Millennium",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Linh kiện điện tử chính xác cao do phòng thí nghiệm Engineering chế tạo.",
	},
	"trinity_black_tea": {
		"id": "trinity_black_tea",
		"name": "Hồng trà Thượng hạng Trinity",
		"category": "MATERIAL",
		"bond_bonus": 15,
		"description": "Lá hồng trà tuyển chọn dành cho các buổi tiệc trà của học viện Trinity.",
	},
	"trinity_sweets_box": {
		"id": "trinity_sweets_box",
		"name": "Hộp Bánh Ngọt Trinity",
		"category": "FOOD",
		"bond_bonus": 42,
		"quality": "PERFECT",
		"buff": {"hp_mult": 1.08, "atk_mult": 1.10, "def_mult": 1.10, "label": "Bánh Ngọt Trinity (+10% ATK/DEF, +8% HP)"},
		"description": "Hộp bánh macaron và bánh tart hảo hạng của Hội Đồ Ngọt Trinity.",
	},
	"gehenna_hot_spice": {
		"id": "gehenna_hot_spice",
		"name": "Gia vị Cay Gehenna",
		"category": "MATERIAL",
		"bond_bonus": 0,
		"description": "Bộ gia vị siêu cay đặc sản của CLB Nghiên cứu Ẩm thực Gehenna.",
	},
}

const _BUILTIN_PROFILES: Dictionary = {
	"hoshino": {
		"id": "hoshino",
		"student_name": "Hoshino",
		"full_name": "Takanashi Hoshino",
		"club": "Abydos Foreclosure Task Force",
		"school": "ABYDOS",
		"role": StudentData.CombatRole.TANKER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "SG",
		"base_hp": 2200,
		"base_atk": 155,
		"base_def": 140,
		"base_speed": 4.2,
		"attack_range": 8.0,
		"body_color": Color(0.95, 0.55, 0.72),
		"accent_color": Color(0.24, 0.30, 0.44),
		"halo_color": Color(1.0, 0.65, 0.85),
		"favorite_gift": "whale_plushie",
		"favorite_food": "parfait",
		"skins": [
			{"id": "default", "label": "Đồng phục Abydos", "body_color": Color(0.95, 0.55, 0.72), "accent_color": Color(0.24, 0.30, 0.44), "halo_color": Color(1.0, 0.65, 0.85)},
			{"id": "casual", "label": "Áo nghỉ hè (Swimsuit)", "body_color": Color(0.35, 0.78, 0.96), "accent_color": Color(0.98, 0.85, 0.48), "halo_color": Color(1.0, 0.75, 0.90)},
			{"id": "tactical", "label": "Giáp Hộ vệ Horus", "body_color": Color(0.22, 0.25, 0.34), "accent_color": Color(0.95, 0.55, 0.72), "halo_color": Color(0.65, 0.92, 1.0)},
		],
		"greetings": {
			"MORNING": "Uwaa~ Chào buổi sáng Sensei... Cho Oji-san chợp mắt trên sofa một chút được không?",
			"AFTERNOON": "Nắng trưa ấm quá nhỉ~ Nếu có việc tuần tra thì cứ gọi tôi nhé Sensei.",
			"EVENING": "Chiều rồi à... Xong giấy tờ chưa Sensei, đừng làm việc quá sức đấy.",
			"NIGHT": "Khuya lắm rồi Sensei ơi. Ngồi nghỉ một lát đi, tôi gác cửa cho.",
		},
		"talk_lines": [
			"Khiên của tôi vẫn còn chắc chắn lắm. Dù địch có đông đến đâu, các đàn em vẫn ở sau lưng tôi mà.",
			"Sensei có thấy góc phòng bên kia đặt thêm cái ghế dài thì hợp để nghỉ trưa lắm không?",
			"Dạo này Abydos yên bình hơn nhiều nhờ có Sensei giúp sức đấy. Hehe, đừng ngại, sự thật mà.",
		],
		"headpat_reactions": [
			"Uwa~ Xoa đầu thế này buồn ngủ thật đấy Sensei...",
			"Hehe... Tay Sensei ấm ghê. Oji-san thích lắm đó.",
		],
		"cheek_pinch_reactions": [
			"Ái chà! Má Oji-san không phải bánh bao đâu nha Sensei!",
		],
		"gift_reactions": {
			"favorite": "Whoa!! Cá voi mềm nè! Thích quá đi mất, cảm ơn Sensei nhiều lắm!!",
			"normal": "Hì, cảm ơn Sensei nha. Tôi sẽ giữ cẩn thận món quà này.",
		},
		"feed_reactions": {
			"favorite": "Matcha Parfait lạnh ngắt luôn! Tuyệt vời, lát nữa ra trận tôi sung sức gấp đôi!",
			"normal": "Ngon quá~ Cảm ơn Sensei đã khao nhé!",
		},
		"farewell_line": "Gặp lại Sensei sau nha~ Oji-san đi chợp mắt thêm chút nữa đây.",
		"combat_stats": {
			"hp": 2200, "atk": 155, "def": 140, "speed": 4.2, "range": 8.0,
			"ex_skill_name": "Shotgun Breach (Phá công sự)",
			"ex_skill_cost": 3,
			"ex_skill_desc": "Xung kích bắn hình nón gây sát thương diện rộng và phá vỡ công sự phía trước.",
		},
		"momotalk_threads": [
			{
				"id": "hoshino_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei ơi, sofa ở phòng trực hôm nay êm thật đấy... Hay mình đặt thêm gối ôm cá voi nhé?",
				"replies": [
					{"id": "r1", "text": "Nhất trí luôn, lát Sensei đặt một cặp nhé.", "student_reply": "Uwa~ Sensei tâm lý số một! Vậy chiều nay tôi qua ngủ nhờ tiếp nhé hì hì.", "bond_exp": 15},
					{"id": "r2", "text": "Đừng ngủ quên giờ xuất kích đấy nhé Oji-san!", "student_reply": "Yên tâm yên tâm~ Chỉ chợp mắt chiến thuật 15 phút thôi mà!", "bond_exp": 12},
				],
			},
			{
				"id": "hoshino_momo_2",
				"unlock_bond_level": 3,
				"student_message": "Sensei có muốn ghé thăm kho đồ cổ Abydos cùng tôi vào cuối tuần không?",
				"replies": [
					{"id": "r1", "text": "Được chứ, Sensei rất muốn nghe chuyện cũ ở Abydos.", "student_reply": "Tuyệt! Hẹn Sensei ở cổng trường lúc nắng dịu nha~", "bond_exp": 20},
					{"id": "r2", "text": "Để xem lịch tuần tra xong mình đi ngay!", "student_reply": "Hì, vậy tôi chuẩn bị sẵn dù che nắng cho Sensei luôn.", "bond_exp": 18},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Buổi trưa lười biếng ở Schale", "description": "Cùng Hoshino dọn lại góc phòng nghỉ và kiểm tra chiếc khiên cũ.", "reward_card_id": "hoshino_iron_bastion", "reward_card_name": "Pháo đài Horus (Tăng chống chịu)"},
			10: {"level": 10, "title": "Ký ức sa mạc Abydos", "description": "Nghe Hoshino chia sẻ về những ngày đầu giữ trường Abydos.", "reward_card_id": "hoshino_breach_charge", "reward_card_name": "Xung kích Hộ vệ (+Phá tường)"},
			15: {"level": 15, "title": "Lời hứa của người đàn chị", "description": "Đứng cạnh Hoshino trước ban công Schale ngắm hoàng hôn.", "reward_card_id": "hoshino_unyielding_spirit", "reward_card_name": "Ý chí Bất khuất (Hồi phục)"},
			20: {"level": 20, "title": "Bình minh của Horus", "description": "Cột mốc tin tưởng tuyệt đối giữa Sensei và Hoshino.", "reward_card_id": "hoshino_mystic_shield", "reward_card_name": "Thánh thuẫn Bình minh (Siêu phản đòn)"},
		},
	},
	"shiroko": {
		"id": "shiroko",
		"student_name": "Shiroko",
		"full_name": "Sunaookami Shiroko",
		"club": "Abydos Foreclosure Task Force",
		"school": "ABYDOS",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "SR",
		"base_hp": 1250,
		"base_atk": 260,
		"base_def": 60,
		"base_speed": 5.3,
		"attack_range": 16.5,
		"body_color": Color(0.32, 0.72, 0.96),
		"accent_color": Color(0.86, 0.92, 0.98),
		"halo_color": Color(0.35, 0.88, 1.0),
		"favorite_gift": "cycling_gloves",
		"favorite_food": "bento",
		"skins": [
			{"id": "default", "label": "Đồng phục Abydos", "body_color": Color(0.32, 0.72, 0.96), "accent_color": Color(0.86, 0.92, 0.98), "halo_color": Color(0.35, 0.88, 1.0)},
			{"id": "casual", "label": "Đồ Đạp xe (Cycling)", "body_color": Color(0.16, 0.48, 0.82), "accent_color": Color(0.95, 0.36, 0.28), "halo_color": Color(0.55, 0.96, 1.0)},
			{"id": "tactical", "label": "Trang phục Đột kích", "body_color": Color(0.18, 0.24, 0.32), "accent_color": Color(0.35, 0.82, 1.0), "halo_color": Color(0.45, 0.92, 1.0)},
		],
		"greetings": {
			"MORNING": "Nn. Chào buổi sáng Sensei. Hôm nay tôi vừa đạp xe 30km quanh khu vực.",
			"AFTERNOON": "Nn. Nếu Sensei cần trinh sát hay... kế hoạch tiếp tế khẩn cấp, cứ giao cho tôi.",
			"EVENING": "Hoàng hôn rồi. Drone trinh sát vẫn đang hoạt động tốt.",
			"NIGHT": "Nn... Sensei vẫn thức à? Đừng quên khóa két sắt trước khi ngủ đấy.",
		},
		"talk_lines": [
			"Khẩu súng và chiếc drone đã được bảo dưỡng kỹ. Mục tiêu tầm xa sẽ không thoát đâu.",
			"Nn... Có thể nào tôi thử dựng một tuyến đường đạp xe mới quanh tòa nhà Schale không?",
			"Ở đây cùng Sensei rất yên tâm. Dù nhiệm vụ khó thế nào, tôi cũng sẽ đi đầu.",
		],
		"headpat_reactions": [
			"Nn... Tai sói hơi nhạy cảm đấy, nhưng không sao đâu Sensei.",
			"Nn... Cảm ơn Sensei.",
		],
		"cheek_pinch_reactions": [
			"Nn?! Sao tự dưng lại véo má tôi vậy Sensei...",
		],
		"gift_reactions": {
			"favorite": "Nn! Găng tay đạp xe mới... Độ bám rất tốt. Cảm ơn Sensei!",
			"normal": "Nn. Cảm ơn Sensei, tôi rất trân trọng.",
		},
		"feed_reactions": {
			"favorite": "Cơm hộp đầy đặn thật... Nn, ngon lắm Sensei. Đủ năng lượng cho cả ngày.",
			"normal": "Nn. Ngon đấy. Cảm ơn Sensei.",
		},
		"farewell_line": "Nn. Tôi đi tuần tra tuyến xe đạp đây Sensei.",
		"combat_stats": {
			"hp": 1250, "atk": 260, "def": 60, "speed": 5.3, "range": 16.5,
			"ex_skill_name": "Railgun Beam (Xuyên giáp)",
			"ex_skill_cost": 3,
			"ex_skill_desc": "Bắn tia xuyên thẳng công sự gây sát thương tầm xa cực lớn.",
		},
		"momotalk_threads": [
			{
				"id": "shiroko_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Nn. Sensei, tuyến đường đạp xe mới dài 45km. Tôi mang theo hai chiếc mặt nạ dự phòng—à nhầm, bình nước.",
				"replies": [
					{"id": "r1", "text": "Chỉ đi tập thể lực thôi nhé, tuyệt đối đừng rẽ vào ngân hàng!", "student_reply": "Nn... Sensei lúc nào cũng đoán ra trước hết. Rõ rồi.", "bond_exp": 15},
					{"id": "r2", "text": "Chuẩn bị tốt đấy, cuối tuần đi cùng Sensei nhé.", "student_reply": "Nn! Tôi sẽ chờ ở sảnh Schale từ 6 giờ sáng.", "bond_exp": 15},
				],
			},
			{
				"id": "shiroko_momo_2",
				"unlock_bond_level": 3,
				"student_message": "Drone trinh sát vừa phát hiện tiệm bánh mì mới gần khu A. Sensei muốn ăn trưa gì?",
				"replies": [
					{"id": "r1", "text": "Bento hoặc cá hồi nướng nhé!", "student_reply": "Nn. Tôi đặt sẵn hai phần mang lên văn phòng cho Sensei.", "bond_exp": 18},
					{"id": "r2", "text": "Shiroko chọn món nào Sensei ăn món đó.", "student_reply": "Vậy tôi chọn suất đặc biệt cỡ lớn. Nn, đi ngay đây.", "bond_exp": 18},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Cung đường gió lộng", "description": "Đạp xe kiểm tra vành đai ngoại ô cùng Shiroko.", "reward_card_id": "shiroko_drone_overclock", "reward_card_name": "Ép xung Drone (Xuyên giáp)"},
			10: {"level": 10, "title": "Chiếc mặt nạ số 2", "description": "Thuyết phục Shiroko không... tự ý lên kế hoạch cướp ngân hàng nữa.", "reward_card_id": "shiroko_deadeye_round", "reward_card_name": "Đạn Xạ thủ Sói (+Crit)"},
			15: {"level": 15, "title": "Điểm tựa dưới sao đêm", "description": "Cùng Shiroko bảo dưỡng toàn bộ trang bị tại xưởng Schale.", "reward_card_id": "shiroko_wolf_pack", "reward_card_name": "Bầy Sói Sa mạc (+Tốc độ)"},
			20: {"level": 20, "title": "Bình minh cùng Sunaookami", "description": "Gắn kết sâu sắc giúp Shiroko phát huy tối đa bản năng chiến đấu.", "reward_card_id": "shiroko_alpha_strike", "reward_card_name": "Đột kích Thủ lĩnh (+DMG Tầm xa)"},
		},
	},
	"serika": {
		"id": "serika",
		"student_name": "Serika",
		"full_name": "Kuromi Serika",
		"club": "Abydos Foreclosure Task Force",
		"school": "ABYDOS",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "ARTILLERY",
		"base_hp": 1180,
		"base_atk": 195,
		"base_def": 55,
		"base_speed": 5.0,
		"attack_range": 13.5,
		"body_color": Color(0.28, 0.28, 0.36),
		"accent_color": Color(0.92, 0.35, 0.45),
		"halo_color": Color(0.95, 0.35, 0.45),
		"favorite_gift": "abydos_ledger",
		"favorite_food": "ramen",
		"skins": [
			{"id": "default", "label": "Đồng phục Abydos", "body_color": Color(0.28, 0.28, 0.36), "accent_color": Color(0.92, 0.35, 0.45), "halo_color": Color(0.95, 0.35, 0.45)},
			{"id": "casual", "label": "Đồng phục Quán Ramen", "body_color": Color(0.88, 0.32, 0.36), "accent_color": Color(0.98, 0.94, 0.85), "halo_color": Color(1.0, 0.55, 0.55)},
			{"id": "tactical", "label": "Đồ Pháo kích Đêm", "body_color": Color(0.18, 0.16, 0.24), "accent_color": Color(0.85, 0.25, 0.55), "halo_color": Color(1.0, 0.35, 0.60)},
		],
		"greetings": {
			"MORNING": "Ch-Chào Sensei! Tôi chỉ ghé xem sổ sách của Sensei có bị bừa bộn không thôi đấy!",
			"AFTERNOON": "Hừm, giá vật tư dạo này đắt đỏ ghê... Sensei đừng tiêu xài hoang phí nghe chưa!",
			"EVENING": "Cũng muộn rồi, hôm nay quán Shiba Seki vẫn mở đấy Sensei.",
			"NIGHT": "Này Sensei! Còn thức khuya thế là hại sức khỏe lắm đấy!",
		},
		"talk_lines": [
			"Đừng nhìn tôi như vậy! Tôi không hề lơ là luyện tập bắn phá công sự đâu!",
			"Nếu Sensei tính toán sai ngân sách một xu thôi là tôi kiểm tra lại hết đấy.",
			"Ờ thì... làm việc chung với Sensei cũng không tệ lắm... Chỉ một chút thôi!",
		],
		"headpat_reactions": [
			"Hyaa?! Đ-Đừng có xoa đầu tôi như mèo con thế chứ Sensei!",
			"Hừ... Lần này bỏ qua cho đấy...",
		],
		"cheek_pinch_reactions": [
			"Bỏ tay ra ngay Sensei!! Má tôi đỏ hết lên rồi kìa!",
		],
		"gift_reactions": {
			"favorite": "C-Cái sổ chi tiêu này xịn thật... Sensei cũng để ý ghê nhỉ. C-Cảm ơn!",
			"normal": "Ơ, tặng tôi à? Chẳng hiểu sao lại chuẩn bị quà... Dù sao cũng cảm ơn!",
		},
		"feed_reactions": {
			"favorite": "Ramen Shiba Seki!! Húp một miếng là tỉnh cả người! Cảm ơn Sensei!",
			"normal": "Cũng ngon phết đấy... Không tệ đâu Sensei.",
		},
		"farewell_line": "Tôi về kiểm tra sổ sách Abydos đây! Sensei nhớ đừng ngủ gục trên bàn nhé!",
		"combat_stats": {
			"hp": 1180, "atk": 195, "def": 55, "speed": 5.0, "range": 13.5,
			"ex_skill_name": "Hỏa lực Shiba Seki",
			"ex_skill_cost": 4,
			"ex_skill_desc": "Đánh dấu mục tiêu và nã pháo diện rộng gây sát thương công sự lớn.",
		},
		"momotalk_threads": [
			{
				"id": "serika_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei! Hóa đơn tiền cà phê tháng này của văn phòng tăng 12% rồi đấy!!",
				"replies": [
					{"id": "r1", "text": "Ấy chết, tháng sau Sensei chuyển sang nấu ăn tiết kiệm hơn!", "student_reply": "Hừm, biết nhận lỗi thế là tốt! Hôm nào tôi mang ramen qua cho tiết kiệm!", "bond_exp": 15},
					{"id": "r2", "text": "Là do hay đãi các em mỗi khi ghé văn phòng mà~", "student_reply": "Ờ... N-Nếu là đãi cả nhóm thì... không tính là hoang phí đâu!", "bond_exp": 15},
				],
			},
			{
				"id": "serika_momo_2",
				"unlock_bond_level": 3,
				"student_message": "Quán mì hôm nay vừa ra món nước dùng mới, Sensei có rảnh qua ăn thử không?",
				"replies": [
					{"id": "r1", "text": "Có chứ! Để xong việc Sensei ghé liền.", "student_reply": "Nhớ giữ lời đấy nhé! Tôi để dành phần ngon nhất cho Sensei!", "bond_exp": 20},
					{"id": "r2", "text": "Serika gọi là đi ngay không chần chừ!", "student_reply": "Đ-Đừng nói thẳng thừng thế chứ! Mau qua đây đi!", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Kiểm toán khẩn cấp", "description": "Cùng Serika rà soát lại toàn bộ hóa đơn mua sắm của Schale.", "reward_card_id": "serika_rapid_barrage", "reward_card_name": "Nạp đạn Thần tốc (+Pháo kích)"},
			10: {"level": 10, "title": "Ca làm thêm buổi tối", "description": "Ghé phụ giúp Serika tại quán mì quen thuộc.", "reward_card_id": "serika_shiba_heat", "reward_card_name": "Hỏa lực Quán Ramen (+AoE)"},
			15: {"level": 15, "title": "Không còn ngại ngùng", "description": "Serika gửi lời cảm ơn chân thành đến Sensei vì đã tin tưởng cô.", "reward_card_id": "serika_crimson_volley", "reward_card_name": "Loạt đạn Đỏ thẫm (+Sát thương công sự)"},
			20: {"level": 20, "title": "Bầu trời chung của Abydos", "description": "Cùng Serika lập kế hoạch tương lai cho mái trường.", "reward_card_id": "serika_cat_frenzy", "reward_card_name": "Cuồng nộ Hỏa pháo (Siêu tốc độ)"},
		},
	},
	"hanae": {
		"id": "hanae",
		"student_name": "Hanae",
		"full_name": "Asagao Hanae",
		"club": "Trinity Remedial Knights",
		"school": "TRINITY",
		"role": StudentData.CombatRole.HEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "HG",
		"base_hp": 1100,
		"base_atk": 130,
		"base_def": 55,
		"base_speed": 4.8,
		"attack_range": 10.0,
		"body_color": Color(0.95, 0.82, 0.45),
		"accent_color": Color(0.45, 0.85, 0.60),
		"halo_color": Color(0.55, 1.0, 0.65),
		"favorite_gift": "first_aid_stickers",
		"favorite_food": "croissant",
		"skins": [
			{"id": "default", "label": "Trang phục Cứu thương", "body_color": Color(0.95, 0.82, 0.45), "accent_color": Color(0.45, 0.85, 0.60), "halo_color": Color(0.55, 1.0, 0.65)},
			{"id": "casual", "label": "Áo Giáng sinh (Christmas)", "body_color": Color(0.90, 0.25, 0.30), "accent_color": Color(0.98, 0.98, 0.98), "halo_color": Color(0.65, 1.0, 0.72)},
			{"id": "tactical", "label": "Bác sĩ Dã chiến", "body_color": Color(0.92, 0.94, 0.96), "accent_color": Color(0.25, 0.75, 0.55), "halo_color": Color(0.50, 1.0, 0.75)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng Sensei! Hôm nay có vết thương nào cần em cưa... à nhầm, băng bó không ạ?",
			"AFTERNOON": "Ehehe~ Túi cứu thương của em lúc nào cũng sẵn sàng phục vụ Sensei!",
			"EVENING": "Chiều rồi đó Sensei! Nhớ uống nước đầy đủ nha!",
			"NIGHT": "Sensei ơi~ Ngủ sớm kẻo phải uống thuốc bổ của em đấy nhé!",
		},
		"talk_lines": [
			"Chỉ cần nhìn thấy mọi người khỏe mạnh chạy nhảy là em thấy vui lắm rồi!",
			"Hôm trước chị Mine bảo em nên cất máy cưa ở nhà khi qua Schale... Hì hì!",
			"Sensei lúc nào cũng tận tâm với tụi em. Hãy để em chăm sóc sức khỏe cho Sensei nha!",
		],
		"headpat_reactions": [
			"Ehehehe~ Được Sensei khen là năng lượng hồi 100% luôn đó!",
			"Hì hì, thích ghê~",
		],
		"cheek_pinch_reactions": [
			"Aaaa~ Má em mềm lắm đúng không Sensei?!",
		],
		"gift_reactions": {
			"favorite": "Oa!! Băng cá nhân hình cừu dễ thương quá!! Sensei tuyệt nhất quả đất!",
			"normal": "Cảm ơn Sensei nhiều lắm ạ! Em sẽ cất vào túi thuốc quý!",
		},
		"feed_reactions": {
			"favorite": "Bánh sừng bò giòn rụm thơm phức luôn! Ngon quá đi Sensei ơi!",
			"normal": "Măm măm~ Ngon tuyệt luôn ạ!",
		},
		"farewell_line": "Chào tạm biệt Sensei nha! Cần kiểm tra y tế cứ gọi em một tiếng nhé~",
		"combat_stats": {
			"hp": 1100, "atk": 130, "def": 55, "speed": 4.8, "range": 10.0,
			"ex_skill_name": "Chăm sóc Cứu thương",
			"ex_skill_cost": 4,
			"ex_skill_desc": "Hồi phục HP liên tục và nâng cao tinh thần cho đồng minh.",
		},
		"momotalk_threads": [
			{
				"id": "hanae_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei ơi! Em vừa tìm thấy chiếc cưa điện mini siêu nhẹ... Mang lên Schale phòng hờ được không ạ? Ehehe~",
				"replies": [
					{"id": "r1", "text": "Cất máy cưa ở phòng y tế nhé, đem băng gạc dễ thương là đủ rồi!", "student_reply": "Vâng ạ~ Vậy em mang gấp đôi băng gạc hình cừu lên cho Sensei nha!", "bond_exp": 15},
					{"id": "r2", "text": "Chỉ cần có Hanae qua chơi là mọi người khỏi bệnh liền!", "student_reply": "Ehehehe~ Nghe Sensei nói mà em vui hết cỡ luôn đó!", "bond_exp": 15},
				],
			},
			{
				"id": "hanae_momo_2",
				"unlock_bond_level": 3,
				"student_message": "Hôm nay tiệm bánh Trinity giảm giá bánh sừng bò nóng hổi đó Sensei ơi!",
				"replies": [
					{"id": "r1", "text": "Mua giúp Sensei một túi ăn chiều chung với cả đội nhé!", "student_reply": "Tuân lệnh Sensei! Em phi qua Schale liền đây~", "bond_exp": 18},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Kiểm tra y tế định kỳ", "description": "Để Hanae kiểm tra sức khỏe cho Sensei (không dùng cưa).", "reward_card_id": "hanae_first_aid_boost", "reward_card_name": "Sơ cứu Tức thì (+Hồi máu)"},
			10: {"level": 10, "title": "Nụ cười Hội Cứu thương", "description": "Cùng Hanae phát đồ y tế miễn phí ở sảnh tầng 1.", "reward_card_id": "hanae_cheerful_aura", "reward_card_name": "Hào quang Tươi sáng (+Hồi HP theo giây)"},
			15: {"level": 15, "title": "Bí quyết chữa lành", "description": "Hanae học được kỹ thuật pha chế thuốc mới cùng Sensei.", "reward_card_id": "hanae_miracle_kit", "reward_card_name": "Túi Y tế Kỳ diệu (+Kháng sát thương)"},
			20: {"level": 20, "title": "Ngôi sao nhỏ của Schale", "description": "Hanae hứa luôn bảo vệ nụ cười của Sensei và cả đội.", "reward_card_id": "hanae_remedial_blessing", "reward_card_name": "Phước lành Cứu thương (Hồi sinh lá chắn)"},
		},
	},
	"hibiki": {
		"id": "hibiki",
		"student_name": "Hibiki",
		"full_name": "Nekozuka Hibiki",
		"club": "Engineering Department",
		"school": "MILLENNIUM",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.SPECIAL,
		"weapon_class": "MORTAR",
		"base_hp": 1150,
		"base_atk": 240,
		"base_def": 50,
		"base_speed": 4.5,
		"attack_range": 24.0,
		"body_color": Color(0.36, 0.42, 0.56),
		"accent_color": Color(0.95, 0.55, 0.35),
		"halo_color": Color(0.75, 0.85, 1.0),
		"favorite_gift": "precision_toolkit",
		"favorite_food": "coffee",
		"skins": [
			{"id": "default", "label": "Áo choàng Kỹ sư", "body_color": Color(0.36, 0.42, 0.56), "accent_color": Color(0.95, 0.55, 0.35), "halo_color": Color(0.75, 0.85, 1.0)},
			{"id": "casual", "label": "Đồ Cổ vũ (Cheerleader)", "body_color": Color(0.96, 0.85, 0.32), "accent_color": Color(0.24, 0.46, 0.85), "halo_color": Color(0.85, 0.92, 1.0)},
			{"id": "tactical", "label": "Thợ rèn Millennium", "body_color": Color(0.22, 0.24, 0.28), "accent_color": Color(0.98, 0.65, 0.22), "halo_color": Color(0.60, 0.90, 1.0)},
		],
		"greetings": {
			"MORNING": "Chào Sensei. Tôi vừa nâng cấp xong cối tự hành mới, độ nổ chỉ... hơi vượt chuẩn 10% thôi.",
			"AFTERNOON": "Sensei cần sửa máy pha cà phê hay chế tạo pháo tầm xa cứ bảo tôi nhé.",
			"EVENING": "Xưởng kỹ thuật lúc nào cũng bận rộn, qua phòng Sensei ngồi chút thấy nhẹ nhõm hẳn.",
			"NIGHT": "Khuya rồi nhưng cảm hứng chế tạo vẫn còn... Sensei uống chung tách cà phê nhé?",
		},
		"talk_lines": [
			"Đẹp mắt, gọn gàng và công suất lớn — đó là tiêu chuẩn thẩm mỹ của Bộ phận Kỹ thuật!",
			"Nếu khẩu pháo Missile Barrage được chỉnh thêm góc bắn, tôi có thể hỗ trợ xuyên mọi công sự.",
			"Cảm ơn Sensei đã không mắng khi thiết bị của tôi thỉnh thoảng phát ra tiếng nổ nhỏ.",
		],
		"headpat_reactions": [
			"Ủa... Cảm giác dễ chịu quá Sensei. Đuôi tôi cứ vẫy hoài kìa...",
			"Cảm ơn Sensei nhé.",
		],
		"cheek_pinch_reactions": [
			"Ưm... Sensei muốn đo độ đàn hồi của má tôi à?",
		],
		"gift_reactions": {
			"favorite": "Ộ! Bộ tua-vít hợp kim này tôi tìm mãi! Cảm ơn Sensei nhiều lắm!",
			"normal": "Một món quà chu đáo thật. Cảm ơn Sensei.",
		},
		"feed_reactions": {
			"favorite": "Cà phê pha đậm vừa chuẩn! Ý tưởng nâng cấp hỏa lực tuôn trào rồi!",
			"normal": "Rất ngon, cảm ơn Sensei đã chuẩn bị.",
		},
		"farewell_line": "Tôi về xưởng hiệu chỉnh nốt khẩu cối tự hành đây, hẹn gặp lại Sensei!",
		"combat_stats": {
			"hp": 1150, "atk": 240, "def": 50, "speed": 4.5, "range": 24.0,
			"ex_skill_name": "Missile Barrage (Mưa Pháo)",
			"ex_skill_cost": 4,
			"ex_skill_desc": "Phóng 5 loạt pháo tầm xa diện rộng phủ toàn vùng chỉ định.",
		},
		"momotalk_threads": [
			{
				"id": "hibiki_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei, tôi vừa gắn thêm bộ giữ ấm tách trà vào drone yểm trợ. Có muốn thử nghiệm không?",
				"replies": [
					{"id": "r1", "text": "Ý tưởng hay đấy! Miễn nó không tự bốc khói là được.", "student_reply": "Lần này tôi đã lắp thêm cảm biến nhiệt chuẩn Millennium rồi, yên tâm nha Sensei.", "bond_exp": 15},
					{"id": "r2", "text": "Đem qua phòng Schale thử chung luôn đi!", "student_reply": "Vâng! Tôi vác nguyên mẫu sang ngay đây.", "bond_exp": 15},
				],
			},
			{
				"id": "hibiki_momo_2",
				"unlock_bond_level": 3,
				"student_message": "Tôi đang may bộ đồng phục dã chiến mới cho cả đội. Sensei thích tông màu xanh Schale không?",
				"replies": [
					{"id": "r1", "text": "Tông xanh cyan trắng của Schale rất hợp với Hibiki đấy!", "student_reply": "Hehe, vậy để tôi đo kích thước chuẩn bị may luôn!", "bond_exp": 18},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Bản thiết kế hoàn hảo", "description": "Cân chỉnh lại thiết bị hỗ trợ chiến trường cùng Hibiki.", "reward_card_id": "hibiki_cluster_mortar", "reward_card_name": "Đạn Chùm Kỹ thuật (+AoE Special)"},
			10: {"level": 10, "title": "Thiết bị gia dụng kỳ lạ", "description": "Thử nghiệm máy dọn phòng phản lực mới do Hibiki chế.", "reward_card_id": "hibiki_quick_calibration", "reward_card_name": "Hiệu chỉnh Nhanh (-Hồi EX Special)"},
			15: {"level": 15, "title": "Nghệ sĩ của thép và lửa", "description": "Hibiki may một bộ đồ bảo hộ đặc biệt tặng Sensei.", "reward_card_id": "hibiki_thermobaric_shell", "reward_card_name": "Đầu đạn Nhiệt áp (+Phá công sự)"},
			20: {"level": 20, "title": "Tuyệt tác Millennium", "description": "Đỉnh cao phối hợp hỏa lực tầm xa giữa Hibiki và Schale.", "reward_card_id": "hibiki_masterwork_array", "reward_card_name": "Siêu trận địa Pháo (5 loạt đạn)"},
		},
	},
	"serina": {
		"id": "serina",
		"student_name": "Serina",
		"full_name": "Sumi Serina",
		"club": "Trinity Remedial Knights",
		"school": "TRINITY",
		"role": StudentData.CombatRole.HEALER,
		"squad_slot": StudentData.SquadSlot.SPECIAL,
		"weapon_class": "HG",
		"base_hp": 1080,
		"base_atk": 145,
		"base_def": 60,
		"base_speed": 4.9,
		"attack_range": 18.0,
		"body_color": Color(0.90, 0.72, 0.80),
		"accent_color": Color(0.32, 0.36, 0.48),
		"halo_color": Color(1.0, 0.82, 0.92),
		"favorite_gift": "herbal_tea_set",
		"favorite_food": "tea",
		"skins": [
			{"id": "default", "label": "Trang phục Y tá Trinity", "body_color": Color(0.90, 0.72, 0.80), "accent_color": Color(0.32, 0.36, 0.48), "halo_color": Color(1.0, 0.82, 0.92)},
			{"id": "casual", "label": "Áo Giáng sinh (Christmas)", "body_color": Color(0.85, 0.25, 0.35), "accent_color": Color(0.95, 0.92, 0.88), "halo_color": Color(1.0, 0.85, 0.95)},
			{"id": "tactical", "label": "Hậu cần Đặc nhiệm", "body_color": Color(0.35, 0.40, 0.52), "accent_color": Color(0.95, 0.75, 0.85), "halo_color": Color(0.85, 0.95, 1.0)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng Sensei. Hôm nay nhịp tim và sắc mặt của Sensei ổn định rồi, em yên tâm lắm.",
			"AFTERNOON": "Em vừa ghé qua kiểm tra tủ thuốc ở phòng làm việc. Sensei nhớ giữ ấm nhé.",
			"EVENING": "Chiều rồi, em luôn có mặt ngay bất cứ lúc nào Sensei cần hỗ trợ y tế.",
			"NIGHT": "Sensei vẫn chưa ngủ à? Đừng lo, em luôn ở gần đây canh giấc cho Sensei mà~",
		},
		"talk_lines": [
			"Thật kỳ lạ là dù Sensei ở đâu, em vẫn có thể đến kịp ngay khi có vết thương nhỏ nhất.",
			"Đừng gánh hết mọi mệt mỏi một mình nhé Sensei, hãy chia sẻ với em.",
			"Chỉ cần nhìn thấy cả đội bình an trở về là công sức của em đều xứng đáng.",
		],
		"headpat_reactions": [
			"Ưm... Tay Sensei thật ấm áp... Cảm ơn Sensei nhiều lắm.",
			"Em cũng luôn quan tâm đến Sensei như vậy đấy ạ.",
		],
		"cheek_pinch_reactions": [
			"Á... Sensei nghịch ngợm quá đấy nha~",
		],
		"gift_reactions": {
			"favorite": "Bộ ấm trà thảo mộc này hương thơm dịu quá! Em sẽ pha cho Sensei mỗi ngày!",
			"normal": "Cảm ơn Sensei thật nhiều. Em rất trân trọng sự quan tâm này.",
		},
		"feed_reactions": {
			"favorite": "Tách trà thảo mộc ấm đúng vị em thích nhất... Tâm hồn thư thái hẳn ra.",
			"normal": "Món này rất ngon và bổ dưỡng, cảm ơn Sensei.",
		},
		"farewell_line": "Sensei nhớ uống đủ nước và nghỉ ngơi nhé... Em luôn ở ngay bên cạnh khi Sensei cần.",
		"combat_stats": {
			"hp": 1080, "atk": 145, "def": 60, "speed": 4.9, "range": 18.0,
			"ex_skill_name": "Team Heal (Tiếp tế Y tế)",
			"ex_skill_cost": 2,
			"ex_skill_desc": "Thả hộp sơ cứu khẩn cấp hồi phục lượng lớn HP cho đồng minh.",
		},
		"momotalk_threads": [
			{
				"id": "serina_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei vừa hoàn thành ca làm việc chiều đúng không ạ? Nhớ thư giãn mắt 5 phút nha!",
				"replies": [
					{"id": "r1", "text": "Cảm ơn Serina, mà sao em biết chính xác giờ Sensei vừa làm xong vậy?", "student_reply": "Bí mật nghề y tá Trinity đó ạ~ Chỉ cần Sensei khỏe mạnh là được!", "bond_exp": 15},
					{"id": "r2", "text": "Sensei nghỉ ngơi ngay đây, tối nay pha trà nhé.", "student_reply": "Vâng! Em chuẩn bị sẵn lá trà hoa cúc ấm rồi ạ.", "bond_exp": 15},
				],
			},
			{
				"id": "serina_momo_2",
				"unlock_bond_level": 3,
				"student_message": "Hộp thuốc dự phòng dưới ngăn bàn thứ 2 của Sensei sắp hết băng gạc rồi, chiều em ghé bổ sung nhé.",
				"replies": [
					{"id": "r1", "text": "Ủa sao em biết cả ngăn bàn thứ 2?! Dù sao cũng cảm ơn Serina nhiều!", "student_reply": "Ehehe~ Khi nào cần cứ nhắn MomoTalk cho em nha Sensei.", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Hộp thuốc bí mật trong văn phòng", "description": "Khám phá cách Serina luôn bổ sung hộp thuốc kịp thời.", "reward_card_id": "serina_swift_drop", "reward_card_name": "Thả Thuốc Thần tốc (+Phạm vi Heal)"},
			10: {"level": 10, "title": "Đêm trực yên bình", "description": "Pha trà đêm cùng Serina khi mọi người đã ngủ say.", "reward_card_id": "serina_gentle_care", "reward_card_name": "Chăm sóc Ân cần (+Khiên hồi phục)"},
			15: {"level": 15, "title": "Bước chân vô hình", "description": "Serina chia sẻ lý do cô luôn dõi theo sự an toàn của Sensei.", "reward_card_id": "serina_guardian_angel", "reward_card_name": "Thiên sứ Hộ mệnh (-Cost Special)"},
			20: {"level": 20, "title": "Lời nguyện ước dưới ánh trăng", "description": "Mối liên kết trọn vẹn bảo vệ cả Schale trước mọi hiểm nguy.", "reward_card_id": "serina_sacred_grace", "reward_card_name": "Ân sủng Thiêng liêng (Hồi đầy & Thanh tẩy)"},
		},
	},
	"nonomi": {
		"id": "nonomi",
		"student_name": "Nonomi",
		"full_name": "Izayoi Nonomi",
		"club": "Abydos Foreclosure Task Force",
		"school": "ABYDOS",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "MG",
		"base_hp": 1380,
		"base_atk": 175,
		"base_def": 70,
		"base_speed": 4.6,
		"attack_range": 12.5,
		"body_color": Color(0.96, 0.88, 0.56),
		"accent_color": Color(0.18, 0.44, 0.32),
		"halo_color": Color(0.56, 0.96, 0.68),
		"favorite_gift": "gold_card",
		"favorite_food": "parfait",
		"skins": [
			{"id": "default", "label": "Đồng phục Abydos", "body_color": Color(0.96, 0.88, 0.56), "accent_color": Color(0.18, 0.44, 0.32), "halo_color": Color(0.56, 0.96, 0.68)},
			{"id": "casual", "label": "Trang phục Nghỉ hè (Swimsuit)", "body_color": Color(0.32, 0.84, 0.68), "accent_color": Color(0.98, 0.92, 0.72), "halo_color": Color(0.68, 1.0, 0.76)},
			{"id": "tactical", "label": "Áo khoác Tuần tra Sa mạc", "body_color": Color(0.24, 0.36, 0.32), "accent_color": Color(0.96, 0.85, 0.45), "halo_color": Color(0.56, 0.96, 0.68)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng, Sensei~! Hôm nay Nonomi đã mang theo rất nhiều bánh ngọt đây ạ!",
			"AFTERNOON": "Nắng Abydos hơi gắt nhỉ Sensei~ Nghỉ tay ăn một cây kem hay uống trà mát chút nha!",
			"EVENING": "Chiều rồi nè Sensei! Tụi mình chuẩn bị ghé tiệm mì Master Shiba chứ ạ~?",
			"NIGHT": "Sensei làm việc tới khuya rồi kìa... Em mua thêm đồ ăn nhẹ cho Sensei nhé!",
		},
		"talk_lines": [
			"Khẩu súng máy này hơi nặng một chút nhưng nổ giòn tai lắm đó~ Cứ để em càn quét tuyến đầu cho!",
			"Nếu thiếu kinh phí sửa điều hòa ở Abydos, em lại dùng thẻ vàng lo liệu... khoan, Serika lại lườm em rồi hì hì.",
			"Mọi người ở Ủy ban Đối sách tuy hay cãi nhau vặt vãnh nhưng lúc nào cũng thương nhau nhất đấy Sensei.",
		],
		"headpat_reactions": [
			"Ưmm~ Tay Sensei êm quá đi mất! Nonomi thích được xoa đầu lắm ạ~",
			"Ehehe~ Sensei cứ khen thế làm em ngại quá trời luôn!",
		],
		"cheek_pinch_reactions": [
			"Ủa kìa Sensei~ Má em có giống bánh mochi lắm không ạ?",
		],
		"gift_reactions": {
			"favorite": "Woa!! Thẻ Vàng Giới hạn!! Sensei tặng em món đồ hợp gu ghê luôn, cảm ơn Sensei nhiều lắm!!",
			"normal": "Cảm ơn món quà đáng yêu của Sensei nha~!",
		},
		"feed_reactions": {
			"favorite": "Matcha Parfait ngọt thanh mát lạnh luôn! Hạnh phúc quá đi mất Sensei ơi~",
			"normal": "Món ăn ngon lắm ạ! Em có thêm năng lượng rồi nè!",
		},
		"farewell_line": "Tạm biệt Sensei nha~! Khi nào cần quét sạch địch cứ gọi Nonomi nhé!",
		"combat_stats": {
			"hp": 1380, "atk": 175, "def": 70, "speed": 4.6, "range": 12.5,
			"ex_skill_name": "Minigun Sweep (Quét Nón Rộng)",
			"ex_skill_cost": 4,
			"ex_skill_desc": "Quét hỏa lực súng máy hình nón rộng 75° phá công sự và gây sát thương lớn.",
		},
		"momotalk_threads": [
			{
				"id": "nonomi_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei ơi~ Trạm xe buýt trước cổng Abydos vừa mở lại tuyến chạy thẳng về Schale rồi đấy ạ!",
				"replies": [
					{"id": "r1", "text": "Tuyệt quá, hôm nay Sensei sẽ ghé thăm CLB Abydos ngay!", "student_reply": "Hoan hô!! Em pha sẵn trà đá chờ Sensei tại phòng CLB luôn nha~", "bond_exp": 15},
					{"id": "r2", "text": "Cảm ơn Nonomi, nhớ rủ cả Serika và Ayane nghỉ trưa nhé!", "student_reply": "Vâng ạ~ Em đặt sẵn 5 suất mì tại quán Master Shiba rồi nè!", "bond_exp": 15},
				],
			},
			{
				"id": "nonomi_momo_2",
				"unlock_bond_level": 4,
				"student_message": "Sensei thích ăn kem parfait vị trà xanh hay dâu tây nhất ạ? Để lần tới em khao Sensei!",
				"replies": [
					{"id": "r1", "text": "Vị nào Nonomi chọn Sensei cũng thấy ngon hết!", "student_reply": "Ehehe~ Nghe câu này của Sensei là vui cả tuần luôn đó!", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Chuyến đi mua sắm cùng Nonomi", "description": "Cùng Nonomi chọn đồ dùng mới cho phòng CLB Abydos.", "reward_card_id": "nonomi_heavy_barrel", "reward_card_name": "Nòng Súng Máy Nặng (+Sát thương MG)"},
			10: {"level": 10, "title": "Nụ cười rạng rỡ giữa bão cát", "description": "Trò chuyện riêng về lý do Nonomi luôn lạc quan giữ tinh thần nhóm.", "reward_card_id": "nonomi_wide_sweep", "reward_card_name": "Quét Rộng 90° (+Góc Minigun)"},
			15: {"level": 15, "title": "Bí mật chiếc Thẻ Vàng", "description": "Lắng nghe câu chuyện gia đình và quyết tâm gắn bó với Abydos.", "reward_card_id": "nonomi_gold_ammo", "reward_card_name": "Đạn Cao cấp (+Xuyên giáp & Tốc bắn)"},
			20: {"level": 20, "title": "Ánh nắng vĩnh cửu ở Abydos", "description": "Cam kết đồng hành cùng Sensei xây dựng lại trường Abydos.", "reward_card_id": "nonomi_unlimited_fire", "reward_card_name": "Hỏa lực Vô tận (-Cost Minigun Sweep)"},
		},
	},
	"ayane": {
		"id": "ayane",
		"student_name": "Ayane",
		"full_name": "Okusora Ayane",
		"club": "Abydos Foreclosure Task Force",
		"school": "ABYDOS",
		"role": StudentData.CombatRole.BUFFER,
		"squad_slot": StudentData.SquadSlot.SPECIAL,
		"weapon_class": "HG",
		"base_hp": 1160,
		"base_atk": 145,
		"base_def": 68,
		"base_speed": 4.8,
		"attack_range": 11.0,
		"body_color": Color(0.22, 0.34, 0.56),
		"accent_color": Color(0.86, 0.24, 0.28),
		"halo_color": Color(0.48, 0.88, 1.0),
		"favorite_gift": "antique_teacup",
		"favorite_food": "tea",
		"skins": [
			{"id": "default", "label": "Đồng phục Thư ký Abydos", "body_color": Color(0.22, 0.34, 0.56), "accent_color": Color(0.86, 0.24, 0.28), "halo_color": Color(0.48, 0.88, 1.0)},
			{"id": "casual", "label": "Đồ bơi Hè (Swimsuit)", "body_color": Color(0.32, 0.72, 0.96), "accent_color": Color(0.96, 0.98, 1.0), "halo_color": Color(0.62, 0.95, 1.0)},
			{"id": "tactical", "label": "Phi công Drone Chi viện", "body_color": Color(0.18, 0.22, 0.32), "accent_color": Color(0.25, 0.78, 0.92), "halo_color": Color(0.48, 0.88, 1.0)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng Sensei! Báo cáo ngân sách và lộ trình tuần tra sáng nay đã sẵn sàng rồi ạ.",
			"AFTERNOON": "Xin chào Sensei! Độ ẩm sa mạc trưa nay rất thấp, Sensei nhớ uống đủ nước nhé.",
			"EVENING": "Chiều muộn rồi ạ... Em vừa tổng hợp xong hóa đơn tiệm mì cho cả nhóm.",
			"NIGHT": "Khuya rồi Sensei ơi! Đừng để quá 3 giờ sáng kẻo mai giảm mất AP đấy ạ.",
		},
		"talk_lines": [
			"Chỉ cần có dữ liệu tọa độ từ Sensei, kiện hàng tiếp tế y tế của em sẽ hạ cánh chính xác từng mét!",
			"Đôi khi các chị trong CLB hành động cảm tính lắm... nhưng cũng nhờ thế mà mọi người luôn tin tưởng nhau.",
			"Em vừa hiệu chỉnh xong bản đồ khu vực Abydos gửi qua terminal cho Sensei rồi đó ạ.",
		],
		"headpat_reactions": [
			"Ơ... Sensei đột ngột xoa đầu thế này làm lệch kính em mất rồi ạ... nhưng ấm lắm.",
			"Vâng, em sẽ cố gắng hỗ trợ tốt hơn nữa ạ Sensei!",
		],
		"cheek_pinch_reactions": [
			"Sensei! Đừng kéo má lúc em đang đọc bảng số liệu chứ ạ!!",
		],
		"gift_reactions": {
			"favorite": "Tách trà cổ điển này tinh xảo quá!! Em cảm ơn Sensei rất nhiều, em sẽ dùng mỗi tối trực!",
			"normal": "Món quà thiết thực lắm ạ, cảm ơn Sensei!",
		},
		"feed_reactions": {
			"favorite": "Trà xanh thảo mộc ấm dịu cực kỳ dễ chịu... Em tỉnh táo hẳn ra rồi Sensei!",
			"normal": "Cảm ơn bữa ăn của Sensei, vị vừa miệng lắm ạ!",
		},
		"farewell_line": "Chúc Sensei lên đường an toàn! Khi nào cần hỗ trợ không kích cứ gọi em qua bộ đàm nhé.",
		"combat_stats": {
			"hp": 1160, "atk": 145, "def": 68, "speed": 4.8, "range": 11.0,
			"ex_skill_name": "Air-Drop Supply (Tiếp tế & Buff)",
			"ex_skill_cost": 3,
			"ex_skill_desc": "Thả kiện hàng y tế hồi phục HP và tăng +20% ATK/DEF trong 12 giây cho đồng đội trong vùng.",
		},
		"momotalk_threads": [
			{
				"id": "ayane_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Thưa Sensei, em vừa đồng bộ tuyến xe buýt Schale ↔ Abydos lên ứng dụng MAP trên máy của Sensei rồi ạ.",
				"replies": [
					{"id": "r1", "text": "Tuyệt vời quá Ayane, Sensei thử ghé Abydos ngay đây!", "student_reply": "Vâng ạ! Khi xuống trạm sẽ thấy ngay tiệm mì Master Shiba và lối vào sân trường đó Sensei.", "bond_exp": 15},
					{"id": "r2", "text": "Em làm việc chu đáo thật đấy, nhớ nghỉ ngơi nhé.", "student_reply": "Được Sensei khen là em hết mệt ngay ạ!", "bond_exp": 15},
				],
			},
			{
				"id": "ayane_momo_2",
				"unlock_bond_level": 4,
				"student_message": "Kiện hàng Air-Drop mới đã tăng tải trọng, giờ có thể thả kèm hộp đạn tăng ATK cho cả đội hình luôn ạ.",
				"replies": [
					{"id": "r1", "text": "Nhờ có Ayane mà đội hình Abydos toàn diện hơn hẳn!", "student_reply": "Em rất vinh dự được làm hậu phương vững chắc cho Sensei và mọi người ạ!", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Hồ sơ Kế toán Đặc biệt", "description": "Giúp Ayane kiểm toán khoản nợ khổng lồ của trường Abydos.", "reward_card_id": "ayane_supply_crate", "reward_card_name": "Kiện Tiếp tế Kép (+Lượng hồi máu)"},
			10: {"level": 10, "title": "Phía sau Cặp kính Tròn", "description": "Trò chuyện cùng Ayane khi cô tháo kính nghỉ ngơi.", "reward_card_id": "ayane_tactical_radio", "reward_card_name": "Bộ đàm Tác chiến (+Thời gian Buff ATK/DEF)"},
			15: {"level": 15, "title": "Tọa độ Không kích Hoàn hảo", "description": "Thử nghiệm hệ thống điều phối trực thăng và drone chi viện.", "reward_card_id": "ayane_medevac_beacon", "reward_card_name": "Đèn hiệu Cấp cứu (+Phạm vi Air-Drop)"},
			20: {"level": 20, "title": "Ngày Abydos Phục hưng", "description": "Cùng Ayane hoạch định tương lai tươi sáng cho ngôi trường thân yêu.", "reward_card_id": "ayane_overlord_support", "reward_card_name": "Chi viện Toàn diện (Hồi máu & Buff Siêu cấp)"},
		},
	},
	"yuuka": {
		"id": "yuuka",
		"student_name": "Yuuka",
		"full_name": "Hayase Yuuka",
		"club": "Seminar",
		"school": "MILLENNIUM",
		"role": StudentData.CombatRole.TANKER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "SG",
		"base_hp": 2150,
		"base_atk": 150,
		"base_def": 150,
		"base_speed": 4.3,
		"attack_range": 8.5,
		"body_color": Color(0.18, 0.24, 0.48),
		"accent_color": Color(0.24, 0.72, 0.98),
		"halo_color": Color(0.42, 0.84, 1.0),
		"favorite_gift": "precision_toolkit",
		"favorite_food": "coffee",
		"skins": [
			{"id": "default", "label": "Đồng phục Hội Sinh viên Seminar", "body_color": Color(0.18, 0.24, 0.48), "accent_color": Color(0.24, 0.72, 0.98), "halo_color": Color(0.42, 0.84, 1.0)},
			{"id": "casual", "label": "Đồ Thể thao (Sportswear)", "body_color": Color(0.22, 0.34, 0.68), "accent_color": Color(0.95, 0.98, 1.0), "halo_color": Color(0.48, 0.88, 1.0)},
			{"id": "tactical", "label": "Đồ Ngủ Seminar (Pajama)", "body_color": Color(0.32, 0.40, 0.72), "accent_color": Color(0.75, 0.86, 1.0), "halo_color": Color(0.56, 0.88, 1.0)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng, Sensei! Em vừa đối chiếu xong bảng ngân sách tuần này của Schale đấy ạ.",
			"AFTERNOON": "Sensei đã ghi đủ hóa đơn mua tiếp tế hôm nay chưa đó? Đừng để cuối tuần em phải nhắc nhở nhé!",
			"EVENING": "Chiều rồi, cảm ơn Sensei đã chăm chỉ giải quyết công văn cùng Seminar hôm nay.",
			"NIGHT": "Sensei! Đã khuya rồi mà còn thức là chi phí điện năng vượt dự toán đấy — mau nghỉ ngơi đi ạ!",
		},
		"talk_lines": [
			"Theo tính toán xác suất của em, hoàn thành 6 giờ hành chính mỗi tuần là phương án tối ưu nhất cho Schale!",
			"Đừng nhìn em với ánh mắt sợ hãi mỗi khi cầm máy tính bảng chứ Sensei... em chỉ quản lý tài chính hộ thầy thôi mà.",
			"Ở Millennium ai cũng thích chế tạo những thứ kỳ lạ vượt ngân sách, nhưng chính điều đó mới tạo nên tương lai!",
		],
		"headpat_reactions": [
			"Ơ kìa Sensei! Giờ đang trong ca kiểm toán đấy ạ... nhưng mà cũng dịu thật...",
			"Hừm, em ghi nhận cử chỉ động viên này vào ngoại lệ ngân sách nhé Sensei!",
		],
		"cheek_pinch_reactions": [
			"Se-Sensei! Đừng véo má lúc em đang nhẩm số liệu chi phí!!",
		],
		"gift_reactions": {
			"favorite": "Bộ tua-vít chuẩn Millennium này đúng lúc máy tính bảng của em cần căn chỉnh! Cảm ơn Sensei nhiều ạ!",
			"normal": "Cảm ơn món quà của Sensei, em sẽ bảo quản thật cẩn thận.",
		},
		"feed_reactions": {
			"favorite": "Cà phê phin đậm đà giúp tốc độ tính toán của em tăng vọt! Cảm ơn Sensei!",
			"normal": "Món này vừa miệng lắm ạ Sensei!",
		},
		"farewell_line": "Em quay về Seminar tổng kết số liệu đây ạ. Nhớ giữ cân đối thu chi nhé Sensei!",
		"combat_stats": {
			"hp": 2150, "atk": 150, "def": 150, "speed": 4.3, "range": 8.5,
			"ex_skill_name": "Q.E.D. Barrier (Khiên Toán học)",
			"ex_skill_cost": 3,
			"ex_skill_desc": "Tự hồi 320 HP cho Yuuka và tăng +35% DEF trong 12 giây.",
		},
		"momotalk_threads": [
			{
				"id": "yuuka_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei ơi, tuyến xe buýt tới Tháp Khoa học Millennium đã kết nối xong! Em đang ở Quầy Linh kiện nếu thầy ghé.",
				"replies": [
					{"id": "r1", "text": "Tuyệt lắm Yuuka, lát nữa Sensei sang Millennium thăm em!", "student_reply": "Vâng ạ! Em đã liệt kê sẵn bảng giá linh kiện tối ưu cho thầy rồi.", "bond_exp": 15},
					{"id": "r2", "text": "Nhờ Yuuka lo sổ sách nên Schale đỡ áp lực hẳn!", "student_reply": "Hì, được Sensei công nhận là phần thưởng lớn nhất rồi ạ!", "bond_exp": 15},
				],
			},
			{
				"id": "yuuka_momo_2",
				"unlock_bond_level": 4,
				"student_message": "Em vừa hoàn thiện thuật toán tính toán phòng thủ Q.E.D. mới. Lần xuất kích tới nhớ xếp em ở tuyến đầu nhé Sensei!",
				"replies": [
					{"id": "r1", "text": "Có Yuuka chắn tuyến trước là cả đội yên tâm tuyệt đối!", "student_reply": "Đã rõ! Xác suất thất bại lúc này giảm xuống 0.00% rồi ạ Sensei!", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Bảng Dự toán Hoàn hảo", "description": "Cùng Yuuka sắp xếp lại toàn bộ chứng từ chi tiêu hàng tháng.", "reward_card_id": "yuuka_budget_plan", "reward_card_name": "Dự toán Tối ưu (+ATK)"},
			10: {"level": 10, "title": "Phương trình Phòng tuyến", "description": "Thử nghiệm khả năng chịu đòn của lớp giáp Q.E.D.", "reward_card_id": "yuuka_qed_shield", "reward_card_name": "Khiên Q.E.D. (+DEF)"},
			15: {"level": 15, "title": "Đêm Trắng ở Phòng Hội Seminar", "description": "Uống cà phê và tâm sự với Yuuka sau giờ kiểm toán.", "reward_card_id": "yuuka_seminar_audit", "reward_card_name": "Nhịp độ Seminar (+Hồi Cost)"},
			20: {"level": 20, "title": "Biến số Mang tên Sensei", "description": "Yuuka thú nhận thầy là biến số duy nhất cô không nỡ tính toán.", "reward_card_id": "yuuka_millennium_aegis", "reward_card_name": "Lá chắn Millennium (+Hồi máu khi hạ địch)"},
		},
	},
	"kazusa": {
		"id": "kazusa",
		"student_name": "Kazusa",
		"full_name": "Kyouyama Kazusa",
		"club": "After-School Sweets Club",
		"school": "TRINITY",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "MG",
		"base_hp": 1360,
		"base_atk": 195,
		"base_def": 68,
		"base_speed": 4.8,
		"attack_range": 13.0,
		"body_color": Color(0.22, 0.20, 0.28),
		"accent_color": Color(0.95, 0.62, 0.78),
		"halo_color": Color(1.0, 0.68, 0.86),
		"favorite_gift": "gift_flower_bouquet",
		"favorite_food": "trinity_sweets_box",
		"skins": [
			{"id": "default", "label": "Đồng phục Trinity", "body_color": Color(0.22, 0.20, 0.28), "accent_color": Color(0.95, 0.62, 0.78), "halo_color": Color(1.0, 0.68, 0.86)},
			{"id": "casual", "label": "Trang phục Ban nhạc (Band)", "body_color": Color(0.28, 0.22, 0.34), "accent_color": Color(0.98, 0.45, 0.72), "halo_color": Color(1.0, 0.60, 0.82)},
			{"id": "tactical", "label": "Tuần tra Tiệm Bánh", "body_color": Color(0.30, 0.24, 0.28), "accent_color": Color(0.96, 0.78, 0.42), "halo_color": Color(1.0, 0.68, 0.86)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng Sensei. Tiệm bánh Trinity sáng nay vừa ra lò mẻ macaron mới đấy.",
			"AFTERNOON": "Tan học rồi... Sensei có muốn đi ăn đồ ngọt cùng Hội Sau Giờ Học một chút không?",
			"EVENING": "Chiều muộn ở Trinity yên tĩnh hẳn nhỉ Sensei... ngồi ăn bánh thế này dễ chịu thật đấy.",
			"NIGHT": "Khuya rồi mà Sensei vẫn lượn ngoài đường à? Đừng bỏ bữa tối kẻo hết sức đó.",
		},
		"talk_lines": [
			"Đừng nhắc lại biệt danh hồi xưa của em nữa... giờ em chỉ muốn tận hưởng những buổi chiều bình yên bên đồ ngọt thôi.",
			"Airim, Natsu với Yoshimi lúc nào cũng ồn ào, nhưng thiếu họ chắc tiệm bánh sẽ buồn tẻ lắm.",
			"Nếu có kẻ nào dám phá hỏng bữa tiệc trà của Hội Đồ Ngọt, em sẽ không nương tay đâu.",
		],
		"headpat_reactions": [
			"Này Sensei... làm kiểu đó bất ngờ lắm đấy nhé... (nhưng không ghét đâu).",
			"Thật tình, Sensei cứ coi em như mèo con mãi thôi...",
		],
		"cheek_pinch_reactions": [
			"Ưm! Không phải bánh mochi đâu mà kéo má em chứ Sensei!",
		],
		"gift_reactions": {
			"favorite": "Ồ... bó hoa này nhìn thanh lịch thật đấy. Cảm ơn Sensei nhiều nha!",
			"normal": "Sensei chu đáo ghê, em xin nhận nhé.",
		},
		"feed_reactions": {
			"favorite": "Hộp bánh ngọt Trinity vị dâu kem này đúng đỉnh cao luôn!! Tâm trạng em tốt hẳn rồi đó Sensei!",
			"normal": "Cũng ngon ra phết đấy Sensei!",
		},
		"farewell_line": "Gặp lại Sensei sau nhé. Khi nào thèm đồ ngọt nhớ ghé Trinity đấy!",
		"combat_stats": {
			"hp": 1360, "atk": 195, "def": 68, "speed": 4.8, "range": 13.0,
			"ex_skill_name": "Sweet Finale (Xả Đạn Tập Trung)",
			"ex_skill_cost": 4,
			"ex_skill_desc": "Xả loạt đạn MG uy lực cực lớn vào vùng mục tiêu hẹp.",
		},
		"momotalk_threads": [
			{
				"id": "kazusa_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei này, quán bánh ngọt ở Học viện Trinity vừa có món Parfait mới. Lúc nào rảnh thầy ghé thử nhé.",
				"replies": [
					{"id": "r1", "text": "Nghe hấp dẫn quá, hẹn Kazusa ở Tiệm Bánh Trinity nhé!", "student_reply": "Ừm... em giữ sẵn một bàn cạnh cửa sổ cho Sensei rồi đó.", "bond_exp": 15},
					{"id": "r2", "text": "Nhớ gọi cả Hội Đồ Ngọt ăn cùng cho vui nha!", "student_reply": "Biết rồi mà, thầy lúc nào cũng nghĩ cho cả nhóm hết.", "bond_exp": 15},
				],
			},
			{
				"id": "kazusa_momo_2",
				"unlock_bond_level": 4,
				"student_message": "Sensei thấy bánh tart dâu hay matcha parfait hợp để nạp năng lượng trước nhiệm vụ hơn?",
				"replies": [
					{"id": "r1", "text": "Chỉ cần ăn cùng Kazusa thì món nào cũng tuyệt!", "student_reply": "...Đột nhiên nói câu sến vậy làm em hơi đứng hình đấy Sensei...", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Buổi Chiều Không Quá Khứ", "description": "Dạo bước cùng Kazusa qua khu vườn hoa Trinity.", "reward_card_id": "kazusa_sweet_focus", "reward_card_name": "Hương Ngọt Tập Trung (+ATK)"},
			10: {"level": 10, "title": "Lời Hứa với Hội Sau Giờ Học", "description": "Bảo vệ tiệm bánh quen khỏi đám côn đồ.", "reward_card_id": "kazusa_sugar_rush", "reward_card_name": "Nhịp Đạn Vững Vàng (+DEF)"},
			15: {"level": 15, "title": "Giai Điệu Sân Khấu", "description": "Nghe Kazusa tập luyện cùng ban nhạc Sugar Rush.", "reward_card_id": "kazusa_band_tempo", "reward_card_name": "Tiết Tấu Ban Nhạc (+Hồi Cost)"},
			20: {"level": 20, "title": "Bình Yên Ngọt Ngào", "description": "Kazusa tin tưởng trao trọn ký ức thật của mình cho Sensei.", "reward_card_id": "kazusa_cath_palug", "reward_card_name": "Tinh Thần Cath Palug (+Hồi máu khi hạ địch)"},
		},
	},
	"hina": {
		"id": "hina",
		"student_name": "Hina",
		"full_name": "Sorasaki Hina",
		"club": "Prefect Team",
		"school": "GEHENNA",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "MG",
		"base_hp": 1460,
		"base_atk": 210,
		"base_def": 82,
		"base_speed": 4.5,
		"attack_range": 13.5,
		"body_color": Color(0.18, 0.16, 0.24),
		"accent_color": Color(0.68, 0.22, 0.88),
		"halo_color": Color(0.86, 0.24, 0.42),
		"favorite_gift": "herbal_tea_set",
		"favorite_food": "bento",
		"skins": [
			{"id": "default", "label": "Trang phục Ủy ban Kỷ luật Gehenna", "body_color": Color(0.18, 0.16, 0.24), "accent_color": Color(0.68, 0.22, 0.88), "halo_color": Color(0.86, 0.24, 0.42)},
			{"id": "casual", "label": "Trang phục Bãi biển (Swimsuit)", "body_color": Color(0.24, 0.56, 0.86), "accent_color": Color(0.95, 0.96, 1.0), "halo_color": Color(0.86, 0.24, 0.42)},
			{"id": "tactical", "label": "Dạ hội Gehenna (Dress)", "body_color": Color(0.22, 0.14, 0.34), "accent_color": Color(0.95, 0.78, 0.36), "halo_color": Color(0.86, 0.24, 0.42)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng, Sensei... Tôi vừa xử lý xong một vụ gây rối ở quảng trường Gehenna.",
			"AFTERNOON": "Sensei à... ở bên thầy lúc này là khoảng thời gian hiếm hoi tôi có thể thở phào nhẹ nhõm.",
			"EVENING": "Hoàng hôn Gehenna hôm nay ít tiếng nổ hơn mọi ngày nhỉ Sensei.",
			"NIGHT": "Khuya rồi, Sensei. Để tôi gác giúp thêm một lúc rồi thầy đi nghỉ đi.",
		},
		"talk_lines": [
			"Chỉ cần ở Gehenna còn người phá luật, Ủy ban Kỷ luật vẫn không thể buông lỏng cảnh giác.",
			"Ako lúc nào cũng giục tôi họp hành liên miên... đôi khi tôi chỉ muốn trốn sang văn phòng Schale một chút.",
			"Đừng cố gánh mọi thứ một mình, Sensei. Khi nào cần hỏa lực áp đảo, cứ gọi tôi.",
		],
		"headpat_reactions": [
			"...Cảm giác này thật sự rất dễ chịu, Sensei. Xin thầy... giữ tay thêm chút nữa được không?",
			"Mọi mệt mỏi cả ngày tan biến gần hết rồi... cảm ơn Sensei.",
		],
		"cheek_pinch_reactions": [
			"...Sensei chỉ được phép làm thế với riêng tôi thôi đấy nhé.",
		],
		"gift_reactions": {
			"favorite": "Bộ ấm trà thảo mộc này... thật sự rất dịu nhẹ. Đúng thứ tôi cần sau những đêm tăng ca, cảm ơn Sensei.",
			"normal": "Cảm ơn Sensei. Tôi rất trân trọng tấm lòng của thầy.",
		},
		"feed_reactions": {
			"favorite": "Cơm hộp Sensei chuẩn bị đầy đủ chất và ấm áp thật... ăn cùng thầy khiến tôi thấy vững tâm hẳn.",
			"normal": "Ngon lắm, cảm ơn Sensei nhiều.",
		},
		"farewell_line": "Tôi về lại Trụ sở Ủy ban Kỷ luật Gehenna đây. Bảo trọng nhé, Sensei.",
		"combat_stats": {
			"hp": 1460, "atk": 210, "def": 82, "speed": 4.5, "range": 13.5,
			"ex_skill_name": "Ishbóshet (Quét Hủy Diệt)",
			"ex_skill_cost": 5,
			"ex_skill_desc": "Quét hình nón rộng xuyên 2 lớp công sự với hỏa lực MG hủy diệt.",
		},
		"momotalk_threads": [
			{
				"id": "hina_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei, tuyến xe tới Quận Tự trị Gehenna đã thông suốt. Dù khá ồn ào nhưng Ủy ban Kỷ luật sẽ đảm bảo an toàn cho thầy.",
				"replies": [
					{"id": "r1", "text": "Cảm ơn Hina, lát nữa Sensei ghé thăm văn phòng Ủy ban ngay!", "student_reply": "Vâng. Tôi sẽ pha sẵn trà chờ Sensei tới.", "bond_exp": 15},
					{"id": "r2", "text": "Nhớ đừng làm việc quá sức nha Hina!", "student_reply": "Được Sensei quan tâm thế này... tôi thấy nhẹ nhõm hơn nhiều rồi.", "bond_exp": 15},
				],
			},
			{
				"id": "hina_momo_2",
				"unlock_bond_level": 4,
				"student_message": "Khẩu Destroyer của tôi vừa được bảo dưỡng xong. Sensei có nhiệm vụ khó nào cứ gọi đội Gehenna nhé.",
				"replies": [
					{"id": "r1", "text": "Nhất định rồi, có Hina là đội hình không gì cản nổi!", "student_reply": "Tôi sẽ dốc toàn lực bảo vệ thầy, Sensei.", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Trật tự Giữa Hỗn loạn", "description": "Hỗ trợ Hina dọn dẹp các sự cố lặt vặt tại Gehenna.", "reward_card_id": "hina_prefect_order", "reward_card_name": "Kỷ luật Thép (+ATK)"},
			10: {"level": 10, "title": "Khoảnh Khắc Tĩnh Lặng", "description": "Uống trà cùng Hina trên mái tòa nhà Ủy ban Kỷ luật.", "reward_card_id": "hina_iron_discipline", "reward_card_name": "Thành Lũy Gehenna (+DEF)"},
			15: {"level": 15, "title": "Đêm Tuần Tra Song Hành", "description": "Cùng Hina giữ bình yên cho quận Gehenna về đêm.", "reward_card_id": "hina_fearless_march", "reward_card_name": "Bản Lĩnh Trưởng Ban (+Hồi Cost)"},
			20: {"level": 20, "title": "Ánh Dương Dành Riêng Cho Em", "description": "Hina trút bỏ gánh nặng chức vụ, chia sẻ ước mơ giản dị cùng Sensei.", "reward_card_id": "hina_ishboshet_core", "reward_card_name": "Lõi Ishbóshet (+Hồi máu khi hạ địch)"},
		},
	},
	"haruna": {
		"id": "haruna",
		"student_name": "Haruna",
		"full_name": "Kurodate Haruna",
		"club": "Gourmet Research Society",
		"school": "GEHENNA",
		"role": StudentData.CombatRole.DAMAGE_DEALER,
		"squad_slot": StudentData.SquadSlot.STRIKER,
		"weapon_class": "SR",
		"base_hp": 1240,
		"base_atk": 255,
		"base_def": 62,
		"base_speed": 5.1,
		"attack_range": 16.5,
		"body_color": Color(0.24, 0.22, 0.30),
		"accent_color": Color(0.86, 0.22, 0.24),
		"halo_color": Color(1.0, 0.36, 0.42),
		"favorite_gift": "antique_teacup",
		"favorite_food": "ramen",
		"skins": [
			{"id": "default", "label": "Đồng phục CLB Nghiên cứu Ẩm thực", "body_color": Color(0.24, 0.22, 0.30), "accent_color": Color(0.86, 0.22, 0.24), "halo_color": Color(1.0, 0.36, 0.42)},
			{"id": "casual", "label": "Trang phục Thể thao (Sportswear)", "body_color": Color(0.22, 0.26, 0.38), "accent_color": Color(0.95, 0.42, 0.38), "halo_color": Color(1.0, 0.36, 0.42)},
			{"id": "tactical", "label": "Kimono Năm Mới (New Year)", "body_color": Color(0.68, 0.16, 0.22), "accent_color": Color(0.98, 0.84, 0.42), "halo_color": Color(1.0, 0.36, 0.42)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng tuyệt đẹp, Sensei! Hôm nay thầy muốn cùng tôi khám phá mỹ vị nào đây?",
			"AFTERNOON": "Món ăn ngon đòi hỏi tâm huyết — và một chút gia vị bùng nổ nữa phải không Sensei?",
			"EVENING": "Ánh đèn lồng đỏ ở khu ẩm thực Gehenna buổi tối trông thật tao nhã nhỉ Sensei.",
			"NIGHT": "Bữa khuya là nghệ thuật thưởng thức đỉnh cao đấy Sensei, đừng để bụng đói đi ngủ nhé!",
		},
		"talk_lines": [
			"Một nhà nghiên cứu ẩm thực chân chính không bao giờ chấp nhận món ăn hời hợt vô hồn!",
			"Izumi, Junko và Akari lại đang tranh nhau công thức gia vị mới... đi cùng họ lúc nào cũng náo nhiệt.",
			"Nước dùng của Master Shiba và gia vị cay Gehenna mà kết hợp đúng tỷ lệ thì đúng là tuyệt phẩm Kivotos!",
		],
		"headpat_reactions": [
			"Ồ? Cử chỉ thân ái của Sensei còn ngọt ngào hơn cả tráng miệng năm sao nữa đấy~",
			"Fufu~ Có Sensei đồng hành thì chuyến săn lùng mỹ vị nào cũng trọn vẹn.",
		],
		"cheek_pinch_reactions": [
			"Ara ara~ Sensei muốn nếm thử tài nghệ thực sự của tôi hay sao mà nghịch thế?",
		],
		"gift_reactions": {
			"favorite": "Chiếc tách trà cổ điển này giữ hương vị thanh khiết tuyệt vời! Mắt thẩm mỹ của Sensei thật đáng nể!",
			"normal": "Món quà tinh tế lắm, cảm ơn Sensei nhiều nha.",
		},
		"feed_reactions": {
			"favorite": "Tuyệt tác!! Vị đậm đà hài hòa đến từng giọt cuối cùng — xứng đáng điểm 10 hoàn hảo, Sensei!",
			"normal": "Khá ổn đấy Sensei, nếu thêm chút gia vị Gehenna nữa thì càng bùng nổ hơn!",
		},
		"farewell_line": "Chúc Sensei có một bữa tiệc giác quan tuyệt hảo trong chuyến hành trình kế tiếp!",
		"combat_stats": {
			"hp": 1240, "atk": 255, "def": 62, "speed": 5.1, "range": 16.5,
			"ex_skill_name": "Piercing Gourmet (Phát Bắn Mỹ Vị)",
			"ex_skill_cost": 3,
			"ex_skill_desc": "Bắn tia xuyên tường 3 lớp công sự tiêu diệt mục tiêu theo đường thẳng.",
		},
		"momotalk_threads": [
			{
				"id": "haruna_momo_1",
				"unlock_bond_level": 1,
				"student_message": "Sensei ơi~ Tôi vừa tìm ra một quầy gia vị trứ danh ở Quảng trường Gehenna! Đảm bảo không làm nổ bếp đâu... chắc thế~",
				"replies": [
					{"id": "r1", "text": "Sensei sẽ ghé Gehenna thẩm định ngay cùng Haruna!", "student_reply": "Tuyệt vời! Tôi đã chuẩn bị sẵn thực đơn đặc biệt đón Sensei rồi.", "bond_exp": 15},
					{"id": "r2", "text": "Nhớ giữ nguyên vẹn cửa hàng cho khu ẩm thực đấy nhé!", "student_reply": "Fufu~ Chỉ những quán không tôn trọng ẩm thực mới cần 'chấn chỉnh' thôi ạ.", "bond_exp": 15},
				],
			},
			{
				"id": "haruna_momo_2",
				"unlock_bond_level": 4,
				"student_message": "Sensei đánh giá thế nào về nước dùng cay cấp độ Gehenna so với ramen thanh vị của Abydos?",
				"replies": [
					{"id": "r1", "text": "Mỗi nơi đều có bản sắc mỹ vị tuyệt vời riêng!", "student_reply": "Đáp án đúng chuẩn người sành ăn! Hôm nay tôi mời Sensei một chầu nhé~", "bond_exp": 20},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Tiêu chuẩn Sành Ăn", "description": "Cùng Haruna chấm điểm những món ăn tinh hoa quanh Kivotos.", "reward_card_id": "haruna_gourmet_eye", "reward_card_name": "Mắt Thẩm Định Mỹ Vị (+ATK)"},
			10: {"level": 10, "title": "Công thức Gia vị Tuyệt mật", "description": "Bảo vệ thùng gia vị cổ truyền của Gehenna.", "reward_card_id": "haruna_explosive_spice", "reward_card_name": "Hương Vị Bùng Nổ (+DEF)"},
			15: {"level": 15, "title": "Nghệ thuật Đường Đạn Tinh Xảo", "description": "Rèn luyện phát bắn xuyên phá thẳng tắp cùng Haruna.", "reward_card_id": "haruna_piercing_taste", "reward_card_name": "Nhịp Thưởng Thức (+Hồi Cost)"},
			20: {"level": 20, "title": "Bữa Tiệc Vĩnh Cửu", "description": "Haruna tuyên bố Sensei là người thưởng thức đồng điệu nhất cuộc đời cô.", "reward_card_id": "haruna_grand_banquet", "reward_card_name": "Đại Tiệc Mỹ Vị (+Hồi máu khi hạ địch)"},
		},
	},
}

const _MASCOT_PROFILES: Dictionary = {
	"arona": {
		"id": "arona",
		"student_name": "Arona",
		"full_name": "Arona (Shittim Chest OS)",
		"club": "Shittim Chest Virtual Classroom",
		"school": "SCHALE",
		"role": StudentData.CombatRole.BUFFER,
		"squad_slot": StudentData.SquadSlot.SPECIAL,
		"weapon_class": "OS",
		"base_hp": 1000,
		"base_atk": 120,
		"base_def": 80,
		"base_speed": 4.8,
		"attack_range": 10.0,
		"body_color": Color(0.28, 0.76, 0.98),
		"accent_color": Color(0.95, 0.98, 1.0),
		"halo_color": Color(0.25, 0.88, 1.0),
		"favorite_gift": "gift_flower_bouquet",
		"favorite_food": "parfait",
		"skins": [
			{"id": "default", "label": "Đồng phục Shittim Chest", "body_color": Color(0.28, 0.76, 0.98), "accent_color": Color(0.95, 0.98, 1.0), "halo_color": Color(0.25, 0.88, 1.0)},
			{"id": "casual", "label": "Sắc xanh Bầu trời", "body_color": Color(0.45, 0.86, 1.0), "accent_color": Color(1.0, 0.86, 0.45), "halo_color": Color(0.55, 0.95, 1.0)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng Sensei~! Bầu trời xanh trong Shittim Chest hôm nay đẹp lắm đó!",
			"AFTERNOON": "Chào buổi chiều Sensei! Arona đang trực hệ thống nè, Sensei ghé thăm em hả?",
			"EVENING": "Chào buổi tối Sensei! Cảm ơn Sensei hôm nay đã hướng dẫn các bạn học sinh vất vả rồi!",
			"NIGHT": "Sensei ơi, sắp khuya lắm rồi đó! Nhớ nghỉ ngơi trước 03:00 AM kẻo bị phạt giảm AP nha!",
		},
		"talk_lines": [
			"Arona luôn theo dõi lịch trình và cổ vũ Sensei từng ngày từ bên trong lớp học này đó~!",
			"Món tráng miệng ngọt mát là nhất luôn! Khi nào rảnh Sensei nhớ khao Arona một ly nha!",
			"Bức vẽ cổ vũ Sensei lần trước em vẫn treo ngay cạnh bảng đen trong lớp học đấy!",
		],
		"headpat_reactions": [
			"Ehehe~ Tay Sensei ấm áp thật đấy! Xoa nữa đi Sensei~",
			"Uwaa~ Được Sensei khen và xoa đầu thích quá đi mất!",
		],
		"cheek_pinch_reactions": [
			"Ái chà!! Má Arona không phải bánh mochi đâu mà Sensei kéo hoài vậy!!",
		],
		"gift_reactions": {
			"favorite": "Whoa!! Hoa tươi đẹp quá đi mất! Arona sẽ đặt lên bục lớp học ngắm mỗi ngày!",
			"normal": "Cảm ơn Sensei nhiều lắm! Quà của Sensei em quý nhất luôn!",
		},
		"feed_reactions": {
			"favorite": "Matcha Parfait!! Tuyệt vời ông mặt trời! Em hết buồn ngủ luôn rồi nè Sensei~",
			"normal": "Ngon quá đi mất~ Cảm ơn Sensei nhiều nha!",
		},
		"farewell_line": "Lúc nào nhớ Arona cứ mở Tablet bước vào lớp học nha Sensei~!",
		"combat_stats": {
			"hp": 1000, "atk": 120, "def": 80, "speed": 4.8, "range": 10.0,
			"ex_skill_name": "Shittim Shield Protocol",
			"ex_skill_cost": 0,
			"ex_skill_desc": "Hỗ trợ điều phối thông tin tác chiến và điểm danh hằng ngày từ Shittim Chest.",
		},
		"momotalk_threads": [],
		"bond_quests": {},
	},
	"plana": {
		"id": "plana",
		"student_name": "Plana",
		"full_name": "Plana (A.R.O.N.A. Subsystem)",
		"club": "Shittim Chest Virtual Classroom",
		"school": "SCHALE",
		"role": StudentData.CombatRole.BUFFER,
		"squad_slot": StudentData.SquadSlot.SPECIAL,
		"weapon_class": "OS",
		"base_hp": 1000,
		"base_atk": 125,
		"base_def": 85,
		"base_speed": 4.8,
		"attack_range": 10.0,
		"body_color": Color(0.84, 0.80, 0.94),
		"accent_color": Color(0.18, 0.20, 0.30),
		"halo_color": Color(0.95, 0.48, 0.72),
		"favorite_gift": "gift_flower_bouquet",
		"favorite_food": "coffee",
		"skins": [
			{"id": "default", "label": "Shittim Subsystem", "body_color": Color(0.84, 0.80, 0.94), "accent_color": Color(0.18, 0.20, 0.30), "halo_color": Color(0.95, 0.48, 0.72)},
			{"id": "tactical", "label": "Trực chiến Tối", "body_color": Color(0.18, 0.20, 0.30), "accent_color": Color(0.95, 0.48, 0.72), "halo_color": Color(0.65, 0.88, 1.0)},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng, Sensei. Toàn bộ thông số của Shittim Chest đều ổn định.",
			"AFTERNOON": "Báo cáo buổi chiều: các kênh liên lạc Kivotos đang hoạt động bình thường, Sensei.",
			"EVENING": "Chào buổi tối, Sensei. Đề xuất tổng kết công việc sớm và nghỉ ngơi hợp lý.",
			"NIGHT": "Cảnh báo giờ giới nghiêm 03:00 AM đang đến gần, Sensei. Vui lòng đi ngủ sớm.",
		},
		"talk_lines": [
			"Độ tin cậy dự báo tuyến đường hành quân đã tăng thêm nhờ dữ liệu thực chiến của Sensei.",
			"Nếu Sensei thấy mệt, không gian Shittim Chest luôn là nơi yên tĩnh để phục hồi tinh thần.",
			"Đừng bỏ quên phần thưởng điểm danh mỗi ngày tại bục trung tâm nhé, Sensei.",
		],
		"headpat_reactions": [
			"...Cảm ơn Sensei. Tín hiệu xúc giác đã được ghi nhận. Chỉ số tâm trạng đang tăng.",
			"...Tay Sensei khá ấm. Em không ghét cảm giác này đâu ạ.",
		],
		"cheek_pinch_reactions": [
			"Sensei, kéo má không giúp tăng hiệu suất xử lý chiến thuật đâu... xin hãy dừng lại ạ.",
		],
		"gift_reactions": {
			"favorite": "Một bó hoa đẹp. Cảm ơn Sensei... em sẽ bảo quản cẩn thận trong lớp học.",
			"normal": "Đã tiếp nhận vật phẩm kỷ niệm từ Sensei. Rất trân trọng ạ.",
		},
		"feed_reactions": {
			"favorite": "Cà phê pha rất vừa vị... Tỉnh táo hẳn lên rồi. Cảm ơn Sensei.",
			"normal": "Đã tiếp nhận bữa ăn. Hương vị khá dễ chịu ạ, Sensei.",
		},
		"farewell_line": "Chế độ chờ sẵn sàng. Em sẽ luôn ở đây khi Sensei cần hỗ trợ.",
		"combat_stats": {
			"hp": 1000, "atk": 125, "def": 85, "speed": 4.8, "range": 10.0,
			"ex_skill_name": "Tactical Sync Link",
			"ex_skill_cost": 0,
			"ex_skill_desc": "Phân tích tình trạng hệ thống và nhắc nhở giờ giấc cho Sensei.",
		},
		"momotalk_threads": [],
		"bond_quests": {},
	},
}

func get_all_student_ids(mod_loader: Node = null) -> Array[String]:
	var ids: Array[String] = []
	for bid in BUILTIN_STUDENT_IDS:
		ids.append(bid)
	var ml: Node = _resolve_mod_loader(mod_loader)
	if ml != null and (&"loaded_students" in ml):
		var loaded_val: Variant = ml.get(&"loaded_students")
		if loaded_val is Dictionary:
			var mod_ids: Array[String] = []
			for raw_id in (loaded_val as Dictionary).keys():
				var sid: String = str(raw_id)
				if not sid.is_empty() and not ids.has(sid):
					mod_ids.append(sid)
			mod_ids.sort()
			ids.append_array(mod_ids)
	return ids

func get_school_student_ids(school_id: String, mod_loader: Node = null) -> Array[String]:
	var target: String = school_id.strip_edges().to_upper()
	var out: Array[String] = []
	if target.is_empty():
		return out
	for sid in get_all_student_ids(mod_loader):
		var prof: Dictionary = get_student_profile(sid, mod_loader)
		var sch: String = str(prof.get("school", "")).strip_edges().to_upper()
		if sch == target:
			out.append(sid)
	return out

func get_schale_office_visitor_ids(save_mgr: Node = null, mod_loader: Node = null) -> Array[String]:
	var ids: Array[String] = []
	for bid in SCHALE_INITIAL_VISITOR_IDS:
		ids.append(bid)
	var ml: Node = _resolve_mod_loader(mod_loader)
	var mod_dict: Dictionary = {}
	if ml != null and (&"loaded_students" in ml):
		var lv: Variant = ml.get(&"loaded_students")
		if lv is Dictionary:
			mod_dict = lv as Dictionary

	if save_mgr != null and is_instance_valid(save_mgr):
		if &"unlocked_hub_students" in save_mgr:
			var unl: Variant = save_mgr.get(&"unlocked_hub_students")
			if unl is Array:
				for raw_u in (unl as Array):
					var uid: String = str(raw_u).strip_edges().to_lower()
					if not uid.is_empty() and not ids.has(uid) and (_BUILTIN_PROFILES.has(uid) or mod_dict.has(uid)):
						ids.append(uid)
		if &"invited_office_students" in save_mgr:
			var inv: Variant = save_mgr.get(&"invited_office_students")
			if inv is Array:
				for raw_i in (inv as Array):
					var iid: String = str(raw_i).strip_edges().to_lower()
					if not iid.is_empty() and not ids.has(iid) and (_BUILTIN_PROFILES.has(iid) or mod_dict.has(iid)):
						ids.append(iid)

	if not mod_dict.is_empty():
		var mod_ids: Array[String] = []
		for raw_id in mod_dict.keys():
			var sid: String = str(raw_id)
			if not sid.is_empty() and not ids.has(sid):
				mod_ids.append(sid)
		mod_ids.sort()
		ids.append_array(mod_ids)
	return ids

func get_student_profile(student_id: String, mod_loader: Node = null) -> Dictionary:
	if _BUILTIN_PROFILES.has(student_id):
		var base_prof: Dictionary = _BUILTIN_PROFILES[student_id]
		return base_prof.duplicate(true)
	if _MASCOT_PROFILES.has(student_id):
		var mascot_prof: Dictionary = _MASCOT_PROFILES[student_id]
		return mascot_prof.duplicate(true)

	var ml: Node = _resolve_mod_loader(mod_loader)
	if ml != null and (&"loaded_students" in ml):
		var loaded_val: Variant = ml.get(&"loaded_students")
		if loaded_val is Dictionary and (loaded_val as Dictionary).has(student_id):
			var sd_var: Variant = (loaded_val as Dictionary)[student_id]
			if sd_var is StudentData:
				return _build_mod_student_profile(sd_var as StudentData, ml)

	if not student_id.is_empty():
		var fallback := StudentData.new()
		fallback.id = student_id
		fallback.student_name = student_id.capitalize()
		return _build_mod_student_profile(fallback, ml)
	return {}

func to_student_data(student_id: String, mod_loader: Node = null) -> StudentData:
	var ml: Node = _resolve_mod_loader(mod_loader)
	if ml != null and (&"loaded_students" in ml):
		var loaded_val: Variant = ml.get(&"loaded_students")
		if loaded_val is Dictionary and (loaded_val as Dictionary).has(student_id):
			var mod_sd: Variant = (loaded_val as Dictionary)[student_id]
			if mod_sd is StudentData:
				return mod_sd as StudentData

	var prof: Dictionary = get_student_profile(student_id, ml)
	if prof.is_empty():
		return null
	var sd := StudentData.new()
	sd.id = str(prof.get("id", student_id))
	sd.student_name = str(prof.get("student_name", student_id))
	sd.role = prof.get("role", StudentData.CombatRole.DAMAGE_DEALER)
	sd.squad_slot = prof.get("squad_slot", StudentData.SquadSlot.STRIKER)
	sd.normal_model_path = str(prof.get("normal_model_path", PLACEHOLDER_NORMAL_MODEL))
	sd.chibi_model_path = str(prof.get("chibi_model_path", PLACEHOLDER_CHIBI_MODEL))
	sd.base_hp = int(prof.get("base_hp", 1200))
	sd.base_atk = int(prof.get("base_atk", 150))
	sd.base_def = int(prof.get("base_def", 60))
	sd.base_speed = float(prof.get("base_speed", 4.5))
	sd.attack_range = float(prof.get("attack_range", 10.0))
	sd.favorite_gift = str(prof.get("favorite_gift", "gift_flower_bouquet"))
	sd.favorite_food = str(prof.get("favorite_food", "parfait"))
	return sd

func get_skin_list(student_id: String, mod_loader: Node = null) -> Array[Dictionary]:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var skins_raw: Variant = prof.get("skins", [])
	var result: Array[Dictionary] = []
	if skins_raw is Array:
		for s in skins_raw:
			if s is Dictionary:
				result.append((s as Dictionary).duplicate(true))
	if result.is_empty():
		result.append({
			"id": "default",
			"label": "Đồng phục Chuẩn",
			"body_color": prof.get("body_color", Color(0.45, 0.72, 0.95)),
			"accent_color": prof.get("accent_color", Color(0.25, 0.30, 0.42)),
			"halo_color": prof.get("halo_color", Color(0.55, 0.92, 1.0)),
		})
	return result

func get_skin_definition(student_id: String, skin_id: String, mod_loader: Node = null) -> Dictionary:
	var skins: Array[Dictionary] = get_skin_list(student_id, mod_loader)
	for s in skins:
		if str(s.get("id", "")) == skin_id:
			return s
	return skins[0]

func get_contextual_greeting(student_id: String, time_of_day: String, bond_level: int, mod_loader: Node = null) -> String:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var greetings: Variant = prof.get("greetings", {})
	var base_line: String = "Chào Sensei! Hôm nay phòng làm việc Schale thật yên bình."
	if greetings is Dictionary:
		var gdict: Dictionary = greetings
		if gdict.has(time_of_day):
			base_line = str(gdict[time_of_day])
		elif gdict.has("MORNING"):
			base_line = str(gdict["MORNING"])
	if bond_level >= 15:
		return "%s\n(Thân mật Lv.%d — Ánh mắt tin tưởng tuyệt đối)" % [base_line, bond_level]
	if bond_level >= 5:
		return "%s\n(Thân mật Lv.%d — Đã rất quen thuộc với văn phòng)" % [base_line, bond_level]
	return base_line

func get_talk_line(student_id: String, bond_level: int, index: int, mod_loader: Node = null) -> String:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var raw_lines: Variant = prof.get("talk_lines", [])
	if raw_lines is Array and not (raw_lines as Array).is_empty():
		var arr: Array = raw_lines
		var line: String = str(arr[posmod(index, arr.size())])
		if bond_level >= 10:
			return "%s [Bond Lv.%d]" % [line, bond_level]
		return line
	return "Cùng cố gắng ở nhiệm vụ tiếp theo nhé Sensei!"

func get_farewell_line(student_id: String, mod_loader: Node = null) -> String:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var line: String = str(prof.get("farewell_line", "")).strip_edges()
	if not line.is_empty():
		return line
	return "Tạm biệt Sensei! Hẹn gặp lại vào nhiệm vụ kế tiếp nhé!"

func get_time_of_day_dialogue(student_id: String, time_period: String, mod_loader: Node = null) -> String:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var clean_period: String = time_period.strip_edges().to_upper()
	var custom_var: Variant = prof.get("time_of_day_greetings", {})
	if custom_var is Dictionary and (custom_var as Dictionary).has(clean_period):
		return str((custom_var as Dictionary)[clean_period])
	var greetings_var: Variant = prof.get("greetings", {})
	if greetings_var is Dictionary:
		var gdict: Dictionary = greetings_var
		if gdict.has(clean_period):
			return str(gdict[clean_period])
		if gdict.has("MORNING"):
			return str(gdict["MORNING"])
	return "Hôm nay thời tiết quanh khu Schale thật dễ chịu phải không Sensei?"

func get_gift_reaction_line(student_id: String, _item_id: String, is_favorite: bool, mod_loader: Node = null) -> String:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var gdict_var: Variant = prof.get("gift_reactions", {})
	if gdict_var is Dictionary:
		var key: String = "favorite" if is_favorite else "normal"
		var line: String = str((gdict_var as Dictionary).get(key, "")).strip_edges()
		if not line.is_empty():
			return line
	return "Tuyệt quá, đúng món em thích nhất!!" if is_favorite else "Cảm ơn món quà của Sensei!"

func get_student_combat_stats(student_id: String, mod_loader: Node = null) -> Dictionary:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var cs_var: Variant = prof.get("combat_stats", {})
	if cs_var is Dictionary and not (cs_var as Dictionary).is_empty():
		return (cs_var as Dictionary).duplicate(true)
	return {
		"hp": int(prof.get("base_hp", 1200)),
		"atk": int(prof.get("base_atk", 150)),
		"def": int(prof.get("base_def", 60)),
		"speed": float(prof.get("base_speed", 4.5)),
		"range": float(prof.get("attack_range", 10.0)),
		"ex_skill_name": "Kỹ năng Đặc biệt",
		"ex_skill_cost": 3,
		"ex_skill_desc": "Kỹ năng chiến thuật cá nhân của học sinh.",
	}

func get_momotalk_threads(student_id: String, mod_loader: Node = null) -> Array[Dictionary]:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var raw_threads: Variant = prof.get("momotalk_threads", [])
	var out: Array[Dictionary] = []
	if raw_threads is Array:
		for item in (raw_threads as Array):
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	if out.is_empty():
		var sname: String = str(prof.get("student_name", student_id.capitalize()))
		out.append({
			"id": "%s_momo_default" % student_id,
			"unlock_bond_level": 1,
			"student_message": "Chào Sensei! Em là %s, khi nào rảnh Sensei gọi em sang Schale nhé!" % sname,
			"replies": [
				{"id": "r1", "text": "Hẹn sớm gặp em tại Văn phòng Schale!", "student_reply": "Vâng ạ, em sẽ chuẩn bị sẵn sàng ngay!", "bond_exp": 15},
			],
		})
	return out

func get_all_bond_quests(student_id: String, mod_loader: Node = null) -> Array[Dictionary]:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var qdict_var: Variant = prof.get("bond_quests", {})
	var result: Array[Dictionary] = []
	if qdict_var is Dictionary:
		var qdict: Dictionary = qdict_var
		for lvl in BOND_GATE_LEVELS:
			if qdict.has(lvl):
				result.append((qdict[lvl] as Dictionary).duplicate(true))
	return result

func get_bond_quest_definition(student_id: String, gate_level: int, mod_loader: Node = null) -> Dictionary:
	var prof: Dictionary = get_student_profile(student_id, mod_loader)
	var qdict_var: Variant = prof.get("bond_quests", {})
	if qdict_var is Dictionary and (qdict_var as Dictionary).has(gate_level):
		return ((qdict_var as Dictionary)[gate_level] as Dictionary).duplicate(true)
	return {
		"level": gate_level,
		"title": "Sự kiện Gắn kết Cấp %d" % gate_level,
		"description": "Cuộc trò chuyện riêng mở khóa giới hạn Thân mật cấp %d." % gate_level,
		"reward_card_id": "bond_link_%s_%d" % [student_id, gate_level],
		"reward_card_name": "Thẻ Liên kết %s Lv.%d" % [str(prof.get("student_name", student_id)), gate_level],
	}

func get_item_meta(item_id: String) -> Dictionary:
	if _ITEM_CATALOG.has(item_id):
		return (_ITEM_CATALOG[item_id] as Dictionary).duplicate(true)
	var lower_id: String = item_id.to_lower()
	var is_food: bool = lower_id.contains("food") or lower_id.contains("dish") or lower_id.contains("ration") or lower_id.contains("tea") or lower_id.contains("parfait") or lower_id.contains("ramen") or lower_id.contains("bento") or lower_id.contains("coffee") or lower_id.contains("croissant")
	if is_food:
		return {
			"id": item_id,
			"name": item_id.replace("_", " ").capitalize(),
			"category": "FOOD",
			"bond_bonus": 25,
			"quality": "NORMAL",
			"buff": {"hp_mult": 1.06, "atk_mult": 1.06, "def_mult": 1.04, "label": "Món ăn Schale (+6% HP/ATK, +4% DEF)"},
			"description": "Món ăn dùng chung trước giờ xuất kích.",
		}
	return {
		"id": item_id,
		"name": item_id.replace("_", " ").capitalize(),
		"category": "GIFT" if lower_id.contains("gift") or lower_id.contains("plush") else "MATERIAL",
		"bond_bonus": 20,
		"description": "Vật phẩm trong kho đồ Schale.",
	}

func get_item_data(item_id: String) -> ItemData:
	var meta: Dictionary = get_item_meta(item_id)
	var item := ItemData.new()
	item.id = str(meta.get("id", item_id))
	item.name = str(meta.get("name", item_id))
	item.bond_bonus = int(meta.get("bond_bonus", 20))
	item.quality = str(meta.get("quality", "NORMAL"))
	var cat: String = str(meta.get("category", "MATERIAL"))
	if cat == "FOOD":
		item.type = ItemData.ItemType.FOOD
	elif cat == "GIFT":
		item.type = int(ItemData.ItemType.get("GIFT", ItemData.ItemType.MATERIAL)) as ItemData.ItemType
	else:
		item.type = ItemData.ItemType.MATERIAL
	return item

func is_gift_item(item_id: String) -> bool:
	var meta: Dictionary = get_item_meta(item_id)
	return str(meta.get("category", "")) == "GIFT"

func is_food_item(item_id: String) -> bool:
	var meta: Dictionary = get_item_meta(item_id)
	return str(meta.get("category", "")) == "FOOD"

func get_all_gift_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in _ITEM_CATALOG:
		if str((_ITEM_CATALOG[key] as Dictionary).get("category", "")) == "GIFT":
			ids.append(str(key))
	ids.sort()
	return ids

func get_all_food_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in _ITEM_CATALOG:
		if str((_ITEM_CATALOG[key] as Dictionary).get("category", "")) == "FOOD":
			ids.append(str(key))
	ids.sort()
	return ids

func get_food_combat_buff(item_id: String) -> Dictionary:
	var meta: Dictionary = get_item_meta(item_id)
	var buff_var: Variant = meta.get("buff", {})
	if buff_var is Dictionary and not (buff_var as Dictionary).is_empty():
		var copy: Dictionary = (buff_var as Dictionary).duplicate(true)
		copy["item_id"] = item_id
		copy["item_name"] = str(meta.get("name", item_id))
		return copy
	return {
		"item_id": item_id,
		"item_name": str(meta.get("name", item_id)),
		"hp_mult": 1.06,
		"atk_mult": 1.06,
		"def_mult": 1.04,
		"label": "Bữa ăn Tiếp tế (+6% HP/ATK, +4% DEF)",
	}

func get_gift_craft_recipes() -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{"id": "gift_flower_bouquet", "material_cost": 0, "credit_cost": 120},
		{"id": "whale_plushie", "material_cost": 1, "credit_cost": 150},
		{"id": "cycling_gloves", "material_cost": 1, "credit_cost": 150},
		{"id": "abydos_ledger", "material_cost": 1, "credit_cost": 150},
		{"id": "first_aid_stickers", "material_cost": 1, "credit_cost": 150},
		{"id": "precision_toolkit", "material_cost": 1, "credit_cost": 150},
		{"id": "herbal_tea_set", "material_cost": 1, "credit_cost": 150},
		{"id": "gold_card", "material_cost": 1, "credit_cost": 150},
		{"id": "antique_teacup", "material_cost": 1, "credit_cost": 150},
	]
	for entry in list:
		var meta: Dictionary = get_item_meta(str(entry["id"]))
		entry["name"] = str(meta.get("name", entry["id"]))
		entry["bond_bonus"] = int(meta.get("bond_bonus", 25))
	return list

func get_cookable_recipes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for fid in ["parfait", "bento", "ramen", "croissant", "coffee", "tea"]:
		var meta: Dictionary = get_item_meta(fid)
		result.append({
			"id": fid,
			"name": str(meta.get("name", fid)),
			"buff": get_food_combat_buff(fid),
		})
	return result

func _build_mod_student_profile(sd: StudentData, mod_loader: Node = null) -> Dictionary:
	var sid: String = sd.id
	var sname: String = sd.student_name if not sd.student_name.is_empty() else sid.capitalize()
	var hash_val: int = absi(sid.hash())
	var body_col := Color.from_hsv(fmod(float(hash_val % 360) / 360.0, 1.0), 0.55, 0.88)
	var halo_col := body_col.lightened(0.35)
	var accent_col := Color(0.24, 0.28, 0.38)
	var ml: Node = _resolve_mod_loader(mod_loader)
	var extra: Dictionary = {}
	if ml != null and ml.has_method(&"get_student_extra"):
		var raw_extra: Variant = ml.call(&"get_student_extra", sid)
		if raw_extra is Dictionary:
			extra = raw_extra
	if extra.has("body_color"):
		body_col = _parse_color_variant(extra["body_color"], body_col)
		halo_col = body_col.lightened(0.35)
	if extra.has("accent_color"):
		accent_col = _parse_color_variant(extra["accent_color"], accent_col)
	if extra.has("halo_color"):
		halo_col = _parse_color_variant(extra["halo_color"], halo_col)

	var profile: Dictionary = {
		"id": sid,
		"student_name": sname,
		"full_name": sname,
		"club": str(extra.get("club", "Kivotos Guest Student (Mod)")),
		"school": str(extra.get("school", "MOD")).strip_edges().to_upper(),
		"role": sd.role,
		"squad_slot": sd.squad_slot,
		"weapon_class": str(extra.get("weapon_class", "AR")),
		"base_hp": sd.base_hp,
		"base_atk": sd.base_atk,
		"base_def": sd.base_def,
		"base_speed": sd.base_speed,
		"attack_range": sd.attack_range,
		"normal_model_path": sd.normal_model_path,
		"chibi_model_path": sd.chibi_model_path,
		"body_color": body_col,
		"accent_color": accent_col,
		"halo_color": halo_col,
		"favorite_gift": sd.favorite_gift if not sd.favorite_gift.is_empty() else "gift_flower_bouquet",
		"favorite_food": sd.favorite_food if not sd.favorite_food.is_empty() else "parfait",
		"skins": [
			{"id": "default", "label": "Trang phục Gốc", "body_color": body_col, "accent_color": accent_col, "halo_color": halo_col},
			{"id": "casual", "label": "Thường phục Schale", "body_color": body_col.inverted(), "accent_color": Color(0.92, 0.94, 0.98), "halo_color": halo_col},
		],
		"greetings": {
			"MORNING": "Chào buổi sáng Sensei! Em là %s, hôm nay rất vui được ghé văn phòng." % sname,
			"AFTERNOON": "Chào buổi trưa Sensei! Nếu có nhiệm vụ cần hỗ trợ cứ gọi %s nhé." % sname,
			"EVENING": "Chào buổi tối Sensei! Em vừa ghé qua Schale xem có việc gì giúp được không.",
			"NIGHT": "Khuya rồi Sensei ơi, %s sẽ ngồi trực phụ Sensei một lát nhé." % sname,
		},
		"talk_lines": [
			"%s rất vui khi được đồng hành cùng Sensei tại Kivotos!" % sname,
			"Không khí làm việc ở phòng Sensei dễ chịu thật đấy.",
		],
		"headpat_reactions": ["Hì hì~ Được Sensei xoa đầu thích quá!"],
		"cheek_pinch_reactions": ["Ơ kìa Sensei~"],
		"gift_reactions": {
			"favorite": "Tuyệt quá!! Đúng món %s thích nhất luôn! Cảm ơn Sensei!" % sname,
			"normal": "Cảm ơn món quà của Sensei nhé!",
		},
		"feed_reactions": {
			"favorite": "Ngon tuyệt đỉnh!! %s tràn đầy năng lượng rồi!" % sname,
			"normal": "Món ăn ngon lắm, cảm ơn Sensei!",
		},
		"farewell_line": "Tạm biệt Sensei, hẹn gặp lại %s sau nhé!" % sname,
		"combat_stats": {
			"hp": sd.base_hp, "atk": sd.base_atk, "def": sd.base_def, "speed": sd.base_speed, "range": sd.attack_range,
			"ex_skill_name": sd.skills[0].name if (not sd.skills.is_empty() and sd.skills[0] != null) else "Tactical Volley",
			"ex_skill_cost": sd.skills[0].cost if (not sd.skills.is_empty() and sd.skills[0] != null) else 3,
			"ex_skill_desc": "Kỹ năng EX của học viên cộng đồng (Mod).",
		},
		"momotalk_threads": [
			{
				"id": "%s_momo_1" % sid,
				"unlock_bond_level": 1,
				"student_message": "Chào Sensei! Em là %s vừa nhập học Schale qua gói mở rộng!" % sname,
				"replies": [
					{"id": "r1", "text": "Chào mừng em đến với Schale, %s!" % sname, "student_reply": "Cảm ơn Sensei! Em sẽ cố gắng hết sức trong các nhiệm vụ!", "bond_exp": 15},
				],
			},
		],
		"bond_quests": {
			5: {"level": 5, "title": "Làm quen cùng %s" % sname, "description": "Trò chuyện thân mật với %s tại Schale." % sname, "reward_card_id": "bond_link_%s_5" % sid, "reward_card_name": "Liên kết %s Lv.5" % sname},
			10: {"level": 10, "title": "Tin tưởng %s" % sname, "description": "Đánh dấu cột mốc đồng hành mới.", "reward_card_id": "bond_link_%s_10" % sid, "reward_card_name": "Liên kết %s Lv.10" % sname},
			15: {"level": 15, "title": "Ký ức bên Sensei (%s)" % sname, "description": "Chia sẻ câu chuyện riêng cùng Sensei.", "reward_card_id": "bond_link_%s_15" % sid, "reward_card_name": "Liên kết %s Lv.15" % sname},
			20: {"level": 20, "title": "Lời hứa cùng %s" % sname, "description": "Mở khóa toàn bộ tiềm năng gắn kết.", "reward_card_id": "bond_link_%s_20" % sid, "reward_card_name": "Liên kết %s Lv.20" % sname},
		},
	}

	if extra.has("greetings") and extra["greetings"] is Dictionary:
		var merged_g: Dictionary = (profile["greetings"] as Dictionary).duplicate(true)
		for gk in (extra["greetings"] as Dictionary):
			merged_g[str(gk)] = str((extra["greetings"] as Dictionary)[gk])
		profile["greetings"] = merged_g
	for list_key in ["talk_lines", "headpat_reactions", "cheek_pinch_reactions", "momotalk_threads"]:
		if extra.has(list_key) and extra[list_key] is Array and not (extra[list_key] as Array).is_empty():
			profile[list_key] = (extra[list_key] as Array).duplicate(true)
	for dict_key in ["gift_reactions", "feed_reactions"]:
		if extra.has(dict_key) and extra[dict_key] is Dictionary:
			var merged_d: Dictionary = (profile[dict_key] as Dictionary).duplicate(true)
			for dk in (extra[dict_key] as Dictionary):
				merged_d[str(dk)] = str((extra[dict_key] as Dictionary)[dk])
			profile[dict_key] = merged_d
	if extra.has("farewell_line") and not str(extra["farewell_line"]).is_empty():
		profile["farewell_line"] = str(extra["farewell_line"])
	if extra.has("skins") and extra["skins"] is Array and not (extra["skins"] as Array).is_empty():
		var parsed_skins: Array = []
		for raw_s in (extra["skins"] as Array):
			if raw_s is Dictionary:
				var s_copy: Dictionary = (raw_s as Dictionary).duplicate(true)
				s_copy["body_color"] = _parse_color_variant(s_copy.get("body_color", body_col), body_col)
				s_copy["accent_color"] = _parse_color_variant(s_copy.get("accent_color", accent_col), accent_col)
				s_copy["halo_color"] = _parse_color_variant(s_copy.get("halo_color", halo_col), halo_col)
				parsed_skins.append(s_copy)
		if not parsed_skins.is_empty():
			profile["skins"] = parsed_skins
	if extra.has("bond_quests") and extra["bond_quests"] is Dictionary:
		var merged_q: Dictionary = (profile["bond_quests"] as Dictionary).duplicate(true)
		for qk in (extra["bond_quests"] as Dictionary):
			var int_k: int = int(str(qk).to_int()) if str(qk).is_valid_int() else int(qk)
			var qv: Variant = (extra["bond_quests"] as Dictionary)[qk]
			if qv is Dictionary:
				merged_q[int_k] = (qv as Dictionary).duplicate(true)
		profile["bond_quests"] = merged_q

	return profile

func _parse_color_variant(val: Variant, fallback: Color) -> Color:
	if val is Color:
		return val
	if val is String:
		var s: String = str(val).strip_edges()
		if not s.is_empty():
			return Color.html(s) if Color.html_is_valid(s) else fallback
	return fallback

func _resolve_mod_loader(explicit_ml: Node = null) -> Node:
	if explicit_ml != null and is_instance_valid(explicit_ml):
		return explicit_ml
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		return loop.root.get_node_or_null("ModLoader")
	return null
