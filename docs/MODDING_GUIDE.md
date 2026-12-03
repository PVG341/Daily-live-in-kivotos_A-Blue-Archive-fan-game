# Hướng dẫn Modding — Daily Life in Kivotos (Portable Mod Engine)

Game hỗ trợ hệ thống **Portable Modding** nằm tại thư mục `mods/` cạnh file thực thi `.exe` (hoặc `res://mods/` khi mở trong Godot Editor). Toàn bộ mod rời không cần đóng gói lại mã nguồn gốc.

---

## 1. Cấu trúc Thư mục Mod Chuẩn

Mỗi mod là một thư mục con đặt bên trong `mods/` (hoặc một file `.pck` đặt trực tiếp trong `mods/`):

```text
mods/
└── my_custom_mod/
    ├── mod_info.json              # Khai báo tên, phiên bản, tác giả
    ├── students/                  # Mỗi học sinh là 1 file .json
    │   └── aria_kivotos.json
    ├── furniture/                 # Mỗi món nội thất văn phòng là 1 file .json
    │   └── neon_desk_lamp.json
    ├── models/                    # Mô hình 3D định dạng glTF 2.0 (.glb)
    │   ├── aria_normal.glb
    │   └── aria_chibi.glb
    ├── audio/
    │   └── bgm/                   # Nhạc nền tùy chỉnh (.ogg / .mp3 / .wav)
    │       └── custom_track.ogg
    └── packages/                  # Các gói tài nguyên Godot đóng gói rời (.pck)
        └── extra_maps.pck
```

> **Ghi chú:** Bộ mẫu sạch bản quyền có sẵn tại [`docs/mod_template/sample_custom_mod/`](mod_template/sample_custom_mod/mod_info.json).

---

## 2. Cấu trúc `mod_info.json`

```json
{
  "id": "my_custom_mod",
  "name": "Ten Mod Cua Ban",
  "version": "1.0.0",
  "author": "Ten Tac Gia",
  "description": "Mo ta ngan gon noi dung mod."
}
```

---

## 3. Khai báo Học sinh (`students/*.json`)

`ModLoader` tự động nạp học sinh vào cả **Hub 3D (ghé thăm văn phòng, tương tác, MomoTalk, Bond Quest)** và **Combat Phó bản (đội hình Striker / Special)**.

| Trường | Kiểu | Mô tả |
| :--- | :--- | :--- |
| `id` | String | Mã định danh duy nhất (viết thường, không dấu cách). **Bắt buộc.** |
| `student_name` | String | Tên hiển thị trong Hub, MomoTalk và Chiến đấu. |
| `role` | String | `"TANKER"`, `"DAMAGE_DEALER"`, `"HEALER"`, hoặc `"BUFFER"`. |
| `squad_slot` | String | `"STRIKER"` (trên sân) hoặc `"SPECIAL"` (chi viện). |
| `weapon_class` | String | `"SG"`, `"SR"`, `"AR"`, `"HG"`, `"ARTILLERY"`. |
| `base_hp`, `base_atk`, `base_def` | Int | Chỉ số gốc tại cấp 1. |
| `base_speed`, `attack_range` | Float | Tốc độ di chuyển & tầm bắn (mét). |
| `normal_model_path`, `chibi_model_path` | String | Đường dẫn `.glb` tương đối từ thư mục mod (hoặc từ `mods/`). Để trống sẽ dùng Proxy an toàn. |
| `favorite_gift`, `favorite_food` | String | ID quà tặng / món ăn ưa thích (`x1.5` Bond EXP). |
| `club` | String | Tên CLB / Trường hiển thị trong Hồ sơ Học sinh. |
| `body_color`, `accent_color`, `halo_color` | Hex String | Màu mặc định nếu chưa có model `.glb` (`"#54A8F5"`). |
| `skins` | Array | Danh sách trang phục (`id`, `label`, `body_color`, `accent_color`, `halo_color`, `glb_file`). |
| `greetings` | Object | Lời chào theo buổi (`"MORNING"`, `"AFTERNOON"`, `"EVENING"`, `"NIGHT"`). |
| `talk_lines` | Array[String] | Các câu thoại ngẫu nhiên khi trò chuyện hằng ngày. |
| `headpat_reactions`, `cheek_pinch_reactions` | Array[String] | Phản ứng khi Xoa đầu / Véo má cận cảnh. |
| `gift_reactions`, `feed_reactions` | Object | Phản ứng theo 2 khóa `"favorite"` và `"normal"`. |
| `momotalk_threads` | Array | Kịch bản nhắn tin MomoTalk 2 chiều (`id`, `unlock_bond_level`, `student_message`, `replies`). |
| `bond_quests` | Object | Cổng nhiệm vụ tại mốc `"5"`, `"10"`, `"15"`, `"20"`. |

---

## 4. Khai báo Nội thất Văn phòng (`furniture/*.json`)

Mỗi file JSON trong `furniture/` bổ sung một món nội thất có thể **Chế tạo** và **Đặt lên lưới 12×10** trong Văn phòng Sensei (`[B]`):

```json
{
  "id": "example_desk_lamp",
  "name": "Đèn Bàn Học Thuật Schale",
  "grid_size": [1, 1],
  "comfort_points": 95,
  "price": 380,
  "craft_materials": {
    "steel": 1,
    "crafting_material": 2
  },
  "model_path": "models/example_lamp.glb",
  "description": "Đèn bàn ánh sáng ấm đặt gọn trên lưới văn phòng."
}
```

* Nếu không có file `.glb` tại `model_path`, game tự dựng mô hình Proxy an toàn không báo lỗi.

---

## 5. Nhạc nền Tùy chỉnh (`audio/bgm/`) & Quản lý Xung đột

* Đặt file `.ogg`, `.mp3`, hoặc `.wav` vào `mods/<ten_mod>/audio/bgm/` (hoặc `mods/audio/bgm/`).
* Mở **Quản lý Mod** từ Màn hình Chính hoặc Pause Menu (`ESC`) để:
  * Bật / tắt từng gói mod (lưu bền vững trong `mod_settings.json`).
  * Xem cảnh báo **Xung đột ID** (`DUPLICATE_MOD_ID`, `STUDENT_ID_OVERRIDE`, `FURNITURE_ID_OVERRIDE`) và **Lỗi cú pháp JSON** nếu có file viết sai định dạng.
  * Nhấn **Mở thư mục mods/** hoặc **Quét lại Mod** để nạp nóng danh sách học sinh, nội thất và nhạc BGM.
