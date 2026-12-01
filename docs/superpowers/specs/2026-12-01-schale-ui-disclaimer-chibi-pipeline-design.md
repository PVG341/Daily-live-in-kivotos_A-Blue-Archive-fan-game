# Bản Thiết Kế Kỹ Thuật: Giao Diện Schale Clean-Tech (.tscn), Sửa Lỗi Quà/Ăn & Véo Má, Màn Hình Disclaimer & Pipeline Nạp Model Chibi (.glb)

**Ngày chốt:** 2026-12-01  
**Trạng thái:** Chờ xác nhận cuối để chuyển sang Kế hoạch & Thực thi  

---

## 0. Ràng buộc Bắt buộc
1. **Phi thương mại & Sạch bản quyền 100% trên GitHub:**
   - Tuyệt đối không chứa link donate, quảng cáo, hay logo/sprite/font trích xuất từ *Blue Archive / NEXON Games / Yostar* trong kho code.
   - `.gitignore` chặn triệt để: `mods/`, `*.pck`, `assets/extracted/`, `assets/raw_models/`.
2. **Bảo toàn Kiểm thử Tự động (27/27 bộ test hiện hành + bộ test mới):**
   - Giữ tương thích toàn bộ tên node, signal và hàm public đang được kiểm tra trong `tests/test_*.gd`.
   - Khi clone kho trống trên GitHub (không có thư mục `mods/` hay `.glb` ngoài), game và toàn bộ `godot --headless` phải tự động fallback mượt về khối Proxy hình học với `0 SCRIPT ERROR` và `OBJECT_ORPHAN_NODE_COUNT == 0`.

---

## 1. Hệ thống Giao diện "Schale Clean-Tech" Dựng Trực Quan bằng `.tscn`
### 1.1. Theme, Shader & Icon Tự Thiết Kế Hợp Pháp
- **`res://assets/ui/ba_clean_theme.tres` + `scripts/ui/SchaleUITheme.gd`:**
  - Bộ `StyleBoxFlat` đặc trưng: nền trắng băng (`#F3F8FE`), khung tối Schale Navy (`#122036`), viền Cyan sáng (`#1898F5`), nút hành động Vàng/Cam nghiêng bình hành (`skew = Vector2(-0.18, 0.0)`), bo góc gọn và đổ bóng nhẹ.
  - Font mã nguồn mở hỗ trợ đầy đủ dấu tiếng Việt (kèm `SystemFont` fallback sạch trong Godot 4.7 để chạy ổn định trên mọi máy).
- **Shader trang trí UI (`shaders/ui_halftone_tech.gdshader`):** Họa tiết chấm bi halftone mờ & đường kẻ chéo kỹ thuật góc header (`canvas_item`).
- **Icon vector tự vẽ (`assets/ui/icons/*.svg`):** Bộ icon hình học tối giản hợp pháp (Quà tặng, Món ăn, Trò chuyện, Trang phục, Xuất kích, Cài đặt, MomoTalk, Khiên/Đạn).

### 1.2. Chuyển UI từ Sinh Cứng trong GDScript sang `.tscn` Dễ Chỉnh Trong Godot Editor
- **Tách riêng các màn hình & prefab thẻ động ra `.tscn`:**
  1. **`scenes/ui/student_interaction_overlay.tscn`** (gắn `StudentInteractionOverlay.gd`): Dựng sẵn toàn bộ bố cục Header, cột Hội thoại & Nút tác vụ nhanh, khu vực Tặng quà / Mời ăn / Đổi Skin / Bond Quest, và khung `ModeBRoot` (`IntimacyViewportContainer` + `GesturePad`), để mở trực tiếp trong Godot 2D Editor kéo thả, đổi kích thước/style dễ dàng.
  2. **`scenes/ui/phone_os.tscn`** (nâng cấp thành **Schale Tablet / Shittim Chest** rộng rãi chuẩn chất BA) kèm các sub-scene `.tscn` tách biệt để chỉnh sửa độc lập:
     - `scenes/ui/panels/mission_terminal_panel.tscn`: Giao diện Terminal Chiến dịch (bên trái danh sách chiến dịch + Challenge Modifiers, bên phải xếp đội hình 4 Striker + 2 Special & nút Xuất kích vàng nghiêng). Vẫn nằm trong tab `MISSIONS` của `phone_os.tscn` để pass 100% `test_phase3a_sortie_loop.gd`.
     - `scenes/ui/panels/momotalk_contacts_panel.tscn`: Giao diện MomoTalk & Danh bạ học sinh + trạng thái Dining Buff + đổi trang phục.
     - `scenes/ui/panels/inventory_crafting_panel.tscn`: Kho vật phẩm, thẻ Roguelike đã mở & khu Đổi/Chế tạo Quà tặng nhanh.
  3. **Các prefab phần tử lặp (`scenes/ui/components/*.tscn`):** `item_action_row.tscn`, `mission_card_item.tscn`, `contact_student_card.tscn` — GDScript chỉ `instantiate()` các prefab `.tscn` này và gán text/icon thay vì viết hàng trăm dòng `Control.new()`.
  4. **Đồng bộ Theme Schale Clean-Tech** lên `hud.tscn`, `combat_hud.tscn` (giữ nguyên thanh `CommanderToolBar` `[Z/V/B/H]`, thẻ Striker, EX, thanh Cost), `pause_menu.tscn`, `settings_menu.tscn`, `mod_manager_menu.tscn`, `roguelike_card_draft.tscn`, và `cooking_station.tscn`.
  5. Giữ chế độ fallback an toàn nếu một unit test chạy `Script.new()` độc lập không qua `.tscn`.

### 1.3. Lớp phủ Disclaimer Phi Thương Mại (`scenes/ui/disclaimer_overlay.tscn`)
- Hiển thị **đúng 1 lần đầu tiên trong phiên chạy** khi mở vào cảnh chính (lưu cờ session trong bộ nhớ, không lặp lại khi từ Phó bản quay về Hub).
- Hiển thị song ngữ Việt – Anh đúng nội dung quy định phi lợi nhuận, không nhận quyên góp/tài trợ, không liên kết NEXON Games / Yostar; bấm xác nhận để đóng và trả chuột cho Sensei.
- **Tự động bỏ qua (`auto-skip`)** khi `DisplayServer.get_name() == "headless"` hoặc khi đang chạy các script trong `tests/test_*.gd`.

---

## 2. Sửa Dứt Điểm Lỗi Quà Tặng, Đồ Ăn & Hiệu Ứng Véo Má
### 2.1. Khắc phục Triệt để Nguồn Quà & Món Ăn
1. **Gói Tiếp tế Khởi đầu & Phân loại Đúng Vật phẩm:**
   - Cấp sẵn gói vật phẩm tân thủ khi khởi tạo trạng thái game mới (mặc định có sẵn quà cơ bản + món ăn khởi đầu; không ảnh hưởng các bài test `SaveManager.new()` thuần nhờ hàm khởi tạo kho tân thủ khi vào Hub lần đầu của save mới).
   - Sửa `StudentCatalogService.gd` nhận diện đúng `canned_coffee` (lon cà phê trên bàn làm việc) là `FOOD` (có `bond_bonus` và `Dining Buff`).
   - Cho phép truy cập **Mời Ăn** thuận tiện cả từ giao diện chính lẫn chế độ Cận cảnh Mode B để người chơi không bị khuất tính năng.
2. **Hoàn thiện UI Bếp Nấu Ăn (`scenes/minigames/cooking_station.tscn` & `CookingStation.gd`):**
   - Thiết kế giao diện nấu ăn trực quan bằng `.tscn`: chọn công thức (`Matcha Parfait`, `Cơm hộp Schale`, `Shiba Seki Ramen`, `Bánh sừng bò`, `Cà phê Phin`, `Trà Thảo mộc`), bấm canh thanh nhịp `TimingIndicatorBar` để chấm hạng `PERFECT` / `GOOD` / `NORMAL` qua `CookingManager`, cộng thẳng món ăn vào `SaveManager.inventory`, đồng bộ khóa chuột `SenseiController.interaction_locked` và đóng bằng `[ESC]`.
3. **Đổi / Chế tạo Quà tặng (Gift Crafting / Exchange):**
   - Cho phép chế tạo các món quà tặng đặc trưng (`whale_plushie`, `cycling_gloves`, `abydos_ledger`, `first_aid_stickers`, `precision_toolkit`, `herbal_tea_set`, `gift_flower_bouquet`) từ `crafting_material` và/hoặc `Credits` kiếm được sau mỗi chuyến Phó bản.

### 2.2. Sửa Lỗi Véo Má Làm Phình Tròn Đầu & Nâng Cấp Diễn Hoạt Cận Cảnh
- **Xóa bỏ hoàn toàn** dòng scale ngang đầu `_closeup_head_node.scale.x = 1.0 + puff * 0.08`.
- **Phản hồi mới mượt và tự nhiên:**
  - Đầu/thân nghiêng nhẹ (`rotation.z`, `rotation.x`) đàn hồi mượt theo hướng kéo chuột véo má hoặc xoa đầu, kèm dịch chuyển cục bộ điểm má ửng hồng và hiện icon biểu cảm nổi lên (tim / nốt nhạc / giật mình).
  - Khi dùng model `.glb` Chibi: chạy nền `Cafe_Idle` (lặp mượt), khi hoàn tất xoa đầu / tặng quà / mời ăn sẽ phát `Cafe_Reaction`, khi kéo véo má mạnh sẽ kích hoạt phản ứng lắc/vùng vẫy (`Formation_Pickup` / `Cafe_Reaction`) rồi tự trả về `Cafe_Idle`.

---

## 3. Pipeline Nạp Model Chibi `.glb` Đa Nguồn & Tích Hợp Hub + Phó Bản
### 3.1. Tổ chức Gói Mod Rời & Đường dẫn Tìm kiếm Phụ
- Cập nhật `.gitignore` bổ sung `mods/`, `*.pck`, `assets/extracted/`, `assets/raw_models/`.
- Tạo gói mod chuẩn gọn nhẹ tại `res://mods/ba_chibi_pack/` (nằm trong `.gitignore`, không đẩy lên GitHub) chứa `mod_info.json`, bảng ánh xạ nhân vật/skin và các file `.glb` đang dùng trực tiếp (6 học sinh mặc định + các skin Swimsuit/Battle/Riding/Christmas/Cheerleader/New Year + bộ đối thủ tập trận Problem Solver 68 & `Shiroko＊Terror`).
- Hỗ trợ thêm danh sách thư mục tìm kiếm phụ trong cấu hình local (`user://mod_settings.json`, tự nhận `"D:/This PC/Project/BA_model/chibi Models"` nếu tồn tại trên máy) để đọc trực tiếp mọi model trong kho 289 file `.glb` mà không cần copy cả thư mục nặng.

### 3.2. Bộ Nạp Dùng Chung `scripts/core/ModelAssetLoader.gd`
- Hỗ trợ 2 nguồn nạp:
  1. `res://...` (từ Editor hoặc `.pck` mount qua `ModLoader`): nạp qua `ResourceLoader.load()`.
  2. File `.glb` rời trên ổ đĩa (`<game_dir>/mods/...` hoặc thư mục ngoài): nạp runtime qua `GLTFDocument.new()` + `GLTFState.new()`, cache thông minh hoặc giải phóng sạch node/resource khi hủy để giữ `OBJECT_ORPHAN_NODE_COUNT == 0`.
- **Tương thích Vật liệu & Biểu cảm `.glb`:**
  - Giữ nguyên alpha scissor (`TRANSPARENCY_ALPHA_SCISSOR` trên lông mi/mắt) và viền outline gốc của mesh Chibi, kết hợp chế độ Toon Shading an toàn (`BaseMaterial3D.DIFFUSE_TOON`) theo cấu hình `SettingsManager` thay vì ghi đè shader làm mất kênh alpha.
  - Chuẩn hóa các animation lặp (`Cafe_Idle`, `Normal_Idle`, `Move_Ing`) sang `Animation.LOOP_LINEAR` để tự điều khiển `Mouth_*:morph_0` gốc, tránh lỗi chồng 16 mesh miệng.

### 3.3. Đấu Nối 3 Điểm Hiển Thị (Tỉ lệ đồng nhất `~1.1x` & Fallback 100% về Proxy)
1. **Hub NPC (`HubStudentNPC.gd`):**
   - Nạp model Chibi tương ứng với `student_id` + `current_skin_id` (ví dụ `hoshino` + `casual` -> `Hoshino (Swimsuit).glb`, `tactical` -> `Hoshino (Battle).glb`), tỉ lệ `~1.1x`, phát `Cafe_Idle`, ẩn khối thân/Halo giả lập của Proxy (do `.glb` đã có sẵn Halo thật), hạ bảng tên `Label3D` xuống vừa tầm trên đầu Chibi (`~1.42m`).
2. **Cận cảnh Mode B (`StudentInteractionOverlay.gd`):**
   - Nạp model Chibi theo skin hiện tại vào `StudentAnchor`, tự căn `CloseUpCamera` xuống tầm mặt Chibi (`y ≈ 0.72m, z ≈ 1.05m`) và căn lại vùng Hitbox xoa đầu/véo má khớp chiều cao Chibi. Nếu không có `.glb` thì giữ góc máy và khối Proxy mặc định.
3. **Phó bản Combat (`CombatArenaController.gd`, `ChibiProxyFactory.gd`, `CombatUnit.gd`, `EnemyUnit.gd`):**
   - Gắn model Chibi vào `VisualRoot/FacingPivot` (xoay khớp hướng bắn `-Z`), giữ nguyên `CollisionShape3D`, `SelectionRing`, `AttackRangeRing`, `OrderStatusPillar`, `TargetReticle` và `HPBar3D`.
   - Bộ điều khiển hoạt ảnh chiến đấu tự chuyển mượt giữa `Normal_Idle`, `Move_Ing`, `Normal_Attack_Start`/`Normal_Attack_Ing`, `Exs`, `Vital_Death` và `Victory_Start`.
   - **Phe Địch khi có gói Mod Chibi:** Ánh xạ lính thường/Elite sang nhóm đối thủ tập trận (ví dụ `Aru`, `Mutsuki`, `Kayoko`, `Haruka`) và Boss sang `Shiroko＊Terror` kèm vòng chân đỏ nổi bật để phân biệt phe rõ ràng; khi không có gói mod thì tự dùng khối Proxy địch mặc định.
