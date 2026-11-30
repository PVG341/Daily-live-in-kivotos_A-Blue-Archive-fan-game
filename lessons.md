# LESSONS.md — Kinh nghiệm, Sai lầm & Quy tắc Kỹ thuật (Godot 4.7)

Tài liệu tổng hợp các lỗi thực tế, nguyên nhân gốc rễ và bài học rút ra qua quá trình kiểm thử QA (Headless + F5) và vá lỗi cho dự án **Blue Archive 3D Fan Game**.

---

## 1. Hệ tọa độ World-Space vs Local-Space trong Chiến trường Seamless

* **Sai lầm đã gặp (Phase 3A):**
  * Ở `CombatArenaController._on_room_loaded()`, nhánh fallback khi tràn số lượng `Marker3D` (`j >= enemy_spawns.size()`) đặt cứng `Vector3(-4.0 + float(j) * 3.0, 0.0, -7.5)` theo gốc `(0, 0, 0)` (vốn là **Phòng 1 / Sector 0**), không cộng `sector_origin` của phòng hiện tại.
  * Tương tự, fallback của `player_spawns` (`Vector3(-4.5 + i * 3.0, 0, 20.0)`) và `boss.position` (`Vector3(0, 0, -9.5)`) cũng không cộng `sector_origin`.
* **Chuỗi domino gây soft-lock:**
  * `Tuần tra Schale` (`difficulty = 1`) có `enemy_count <= 5–6`, vừa đủ số `EnemySpawns` trong `room_combat.tscn` (5) và `room_elite.tscn` (6) nên không lộ lỗi.
  * Sang `Quét sạch Kivotos` (`difficulty = 2`) và `Tổng lực Abyss` (`difficulty = 3`), số địch tăng lên `6–10` ở Phòng 2 và Phòng 3, làm địch tràn bị ném về Phòng 1 (`Sector_0`).
  * Tại Phòng 3 (`active_index = 2`), `EncounterZoneManager.update_sector_visibility()` ẩn mọi phân khu cách $\ge 2$ bước (`Sector_0` và `SectorConnector_0_1` đều ẩn) và địch ở phòng mới có `is_alerted = false` → địch kẹt vĩnh viễn ở Phòng 1, `WaveSpawner.alive_enemies` không bao giờ về `0`, cổng Boss không mở.
* **Bài học & Quy tắc:**
  1. **Cấm tuyệt đối tọa độ hardcode quanh `(0, 0, 0)` trong hệ thống multi-sector:** Mọi điểm spawn (địch thường, quân ta, Boss, sự kiện ngẫu nhiên `HIDDEN_BOSS` / `THIRD_PARTY`) phải bắt nguồn từ `sector_origin` của phòng đang hoạt động.
  2. **Không bao giờ dùng công thức `x = -4 + j * 3` không kẹp biên:** Khi `j` lớn (`8..9`), tọa độ dễ văng ra sát tường hoặc đâm vào bunker. Phải xoay vòng quanh `enemy_spawns` của chính sector đó, kẹp trong biên XZ an toàn `[min_x, max_x] × [min_z, max_z]`, rồi kiểm tra qua `BattlefieldNavGrid.find_nearest_walkable_cell()` + `_is_point_blocked_by_any_wall()` + chống chồng đè với các vị trí đã dùng, đồng thời xác nhận lại vị trí sau snap **vẫn thuộc sector hiện tại**.
  3. **Kiểm thử luôn cả biên độ khó cao:** Luôn chạy kiểm thử `difficulty = 2` và `3` qua tất cả các phòng trong chuỗi chiến dịch chứ không chỉ test `difficulty = 1` ở phòng đầu.

---

## 2. State Machine & Hình học 3D khi Tương tác trong Hub (`SenseiController`)

* **Sai lầm đã gặp (Phase 3A):**
  * **Chặn cứng trạng thái (`if is_sitting`):** `SenseiController.try_interact()` và `_update_interactable_focus()` kiểm tra `if is_sitting:` ở đầu hàm rồi ép trả về `active_chair` và `stand_up()`, bỏ qua hoàn toàn vật thể đang nhìn trước mặt (`MissionTerminal`).
  * **Bẫy `ProximityArea`:** Khi đang ngồi, `active_chair` chỉ cách tâm Sensei `0.5m` nên bất kỳ quét vùng gần nào không loại trừ `active_chair` đều bắt nhầm lại chính cái ghế.
  * **Khoảng cách `InteractRayCast` ngắn hơn tầm nhìn từ tư thế ngồi:** Mắt Sensei khi ngồi tại `Chair (0, 5.0, -14.0)` + `seat_offset (0, 0.5, 0)` + `HeadPivot (0, 1.5, 0)` ở tọa độ `(0, 7.0, -14.0)` nhìn xuống `MissionTerminal` trên `SenseiDesk` (trước đây ở `(-0.65, 5.55, -15.5)`) có khoảng cách chéo **~2.19m**, vượt quá `interact_distance = 2.0m`.
  * **Chồng hitbox trên bàn:** Đặt `MissionTerminal` lệch về `x = -0.65` với `BoxShape3D` rộng `0.75m` làm vùng va chạm cắt sang `CoffeeItem` tại `x = -0.9`.
  * **Xuyên input qua UI:** Không kiểm tra `Input.mouse_mode == Input.MOUSE_MODE_CAPTURED` trước khi xử lý `[E]` / `[Space]` khiến thao tác trong UI có thể kích hoạt tương tác hoặc đứng dậy ngoài ý muốn.
* **Bài học & Quy tắc:**
  1. **Tách trạng thái "đang ngồi" thành modifier chứ không phải lock cứng:** Khi ngồi, giữ `[Space]` để đứng dậy bất kỳ lúc nào; phím `[E]` ưu tiên tương tác với `InteractableBase` (không phải ghế) nằm trong tia nhìn hoặc nón nhìn phía trước (`require_forward_cone`), và chỉ `stand_up()` khi không ngắm vào vật thể tương tác nào khác.
  2. **Kiểm tra hình học thực tế theo đường chéo 3D (`dx, dy, dz`):** Không ước lượng khoảng cách 2D khi camera đặt cao (`HeadPivot y = 1.5m`) so với vật trên bàn thấp. Với `Chair`, kéo dài tầm raycast tạm thời sang `seated_interact_distance` (`3.0m`) khi ngồi và khôi phục về `interact_distance` (`2.0m`) khi đứng dậy (giữ nguyên chuẩn `2.0m` mặc định để không phá test `tests/test_camera_mode.gd`).
  3. **Kiểm tra phân tách không gian khi gắn node bằng code (`HubSceneController._ensure_mission_terminal()`):** Khi gắn prop động lên `SenseiDesk` mà không sửa `.tscn`, phải đối chiếu tọa độ các prop có sẵn (`CoffeeItem`, `DeskLight`) để tránh chồng `Area3D`.

---

## 3. Vòng đời Node & Lỗi `Left operand of 'is' is a previously freed instance`

* **Sai lầm đã gặp (Phase D & Phase E / 13b):**
  * Khi tiêu diệt Boss / quái cuối phòng hoặc chuyển phân khu (`CombatArenaController._tick_striker()`, `CombatFeelManager`), mảng hoặc dictionary cache vẫn giữ tham chiếu `Variant` tới `Node` vừa bị `.free()` / `queue_free()`. Trong GDScript 2.0, kiểm tra `x != null and x is SomeClass` trước `is_instance_valid(x)` sẽ crash ngay lập tức với lỗi *"Left operand of 'is' is a previously freed instance"*.
* **Bài học & Quy tắc:**
  1. **Thứ tự kiểm tra an toàn bắt buộc cho mọi `Variant` giữ tham chiếu `Node`/`Object`:**
     `if typeof(x) == TYPE_OBJECT and is_instance_valid(x) and x is TargetType:`
     Không bao giờ viết `x is TargetType` trước `is_instance_valid(x)`.
  2. **Xóa hiệu ứng trước khi xóa chủ thể:** Gọi `feel_manager.clear_effects()` trước `_clear_enemies()`, và hủy AI cache (`_invalidate_ai_cache()`) ngay khi bất kỳ AoE nào phát nổ hoặc bị xóa.
  3. **Giữ `OBJECT_ORPHAN_NODE_COUNT == 0`:** Mọi đối tượng tạo động không gắn lâu dài vào SceneTree (AoE đã nổ, artillery strike disc, scene test) phải được `remove_child()` + `free()` dứt khoát và kiểm chứng bằng `Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)`.

---

## 4. Tối ưu Hiệu năng Chiến trường Seamless (5–6 FPS → 116–128 FPS)

* **Sai lầm đã gặp (Phase D):**
  * Khi nối nhiều phân khu thành một trường 3D liên hoàn, mọi đơn vị và viên đạn mỗi tick physics đều quét toàn bộ tường của tất cả phân khu, tính lại `global_transform.affine_inverse()`, dựng sẵn `RubbleRoot` ẩn cho từng đoạn tường, và chạy `UtilityAI` + `check_line_of_sight()` không cache mỗi khung hình → rớt còn **5–6 FPS**.
* **Bài học & Quy tắc:**
  1. **Đo `ms/tick` trước khi tối ưu mò:** Tách riêng thời gian CPU mỗi tick (headless) và tải GPU (visibility culling + material sharing).
  2. **Cache dữ liệu hình học bất biến & Dirty Flag:** `DestructibleWall3D` bật `set_notify_transform(true)` để cache tâm & `affine_inverse()`, ưu tiên fast XZ AABB reject trước phép chiếu OBB; `CombatRoomData` lọc nhanh theo Z-band và cache danh sách tường/vùng địa hình.
  3. **Culling & Phân tải theo pha:** Ẩn phân khu/hành lang cách $\ge 2$ bước (`update_sector_visibility()`), chạy `ResourceLoader.load_threaded_get_status()` không chặn Main Thread, chia pha `AI_EVAL_INTERVAL = 0.15s` lệch tick giữa các Striker, và dirty-check trước khi cập nhật label/style HUD.

---

## 5. Điều hướng Né Địa hình Lõm bằng `BattlefieldNavGrid` (`AStarGrid2D`)

* **Sai lầm đã gặp (Phase C/D → 13b):**
  * Chỉ dựa vào steering cục bộ (dò tường ngay phía trước và rẽ góc nhỏ) làm nhân vật kẹt cứng bên trong bunker chữ U/L hoặc góc khuất nhà đô thị khi mục tiêu nằm ở phía đối diện.
* **Bài học & Quy tắc:**
  1. **Steering cục bộ không giải được bẫy lõm (concave trap):** Phải kết hợp `AStarGrid2D` (`BattlefieldNavGrid.gd`, `cell_size = 1.0m`) bake trước toàn bộ `DestructibleWall3D` và tường tĩnh (`Wall*`, `CorridorWall*`, `RestFountain`).
  2. **Đếm số lượng chướng ngại trên mỗi ô (`_cell_block_counts`):** Khi 2 bức tường giao nhau ở góc, phá 1 tường chỉ được giảm bộ đếm chứ không được mở nhầm ô đang bị bức tường còn lại chắn.
  3. **Đồng bộ nav grid ngay tại thời điểm sự kiện:** Phá tường hoặc mở `SectorGate` phải gọi `notify_wall_destroyed()` + `_invalidate_nav_paths()` tức thì, kèm watchdog phát hiện đứng yên (`NAV_STUCK_CHECK_INTERVAL`) để tính lại đường.

---

## 6. Kinh nghiệm Kiểm thử QA (Headless vs Thực tế F5)

* **Những điểm mù khiến test headless pass nhưng F5 vẫn gãy:**
  1. **Test gọi trực tiếp hàm con thay vì đi qua luồng input của người chơi:** Ví dụ gọi thẳng `building.mission_terminal.interact()` để mở bảng xuất kích nên bỏ sót trường hợp người chơi ngồi vào ghế rồi bấm `[E]` qua `SenseiController.try_interact()`.
  2. **Chỉ test Room 0 hoặc độ khó mặc định:** Dữ liệu ở Phòng 1 (`Sector_0`, gốc `0,0,0`) và `difficulty = 1` che giấu hoàn toàn lỗi cộng thiếu `sector_origin` cũng như lỗi tràn marker ở `difficulty = 2, 3`.
  3. **Không chờ bước physics (`await physics_frame`) khi test `RayCast3D` / `Area3D`:** Mới `add_child()` xong trên cùng frame mà chưa cho `PhysicsServer3D` (Jolt) đồng bộ transform có thể khiến test bỏ qua kiểm tra va chạm thật.
* **Checklist bắt buộc trước khi chốt bản vá mới:**
  * Chạy đầy đủ toàn bộ suite `tests/test_*.gd` bằng `godot --headless` (không bỏ sót test cũ như `test_camera_mode.gd`, `test_hub_scene_flow.gd`).
  * Smoke-test mở scene chính (`scenes/combat/combat_arena.tscn` và `scenes/hub/zones/schale_building.tscn` với `--quit-after 60`) bảo đảm `0` `SCRIPT ERROR` và `0` orphan node.
  * Kiểm tra các ngưỡng biên: đa độ khó (`difficulty = 1..3`), chuyển đủ các phòng (`0 -> cuối`), và trạng thái kết hợp trong Hub (đứng vs ngồi vs mở UI).

---

## 7. Đồng bộ Hình học XZ, Tập hợp Đội hình & Ưu tiên Chỉ thị vs Né AoE

* **Sai lầm đã gặp:**
  * **Lệch trục Y giữa kiểm tra di chuyển mặt đất và lan can trên cao (`Parapet`):** `DestructibleWall3D.intersects_segment()` (vốn phục vụ đạn & LOS 3D) xét cả trục Y, khiến đoạn đường ở `y = 0.5m` lọt qua dưới gầm `Parapet` (`y = 2.05m`, cao `0.9m`) và không kích hoạt `AStarGrid2D`; đến khi nhân vật bước vào vùng `HighGround` và nâng Y lên `1.6m` thì `intersects_point_xz()` mới vướng và đẩy lùi lại tạo vòng lặp đứng kẹt. Kèm theo đó, `BattlefieldNavGrid.find_path_xz()` trả về tọa độ `to_pos` nguyên bản khi `start_cell == goal_cell`, còn `_get_zone_inner_anchor()` đặt điểm neo góc phần tư mù mà không né tường.
  * **Lệch ngưỡng xóa lệnh `ADVANCE_ENGAGE` so với anchor đội hình:** `_get_zone_inner_anchor()` đặt mỗi nhân vật cách `adv_dest` `1.4m` (`clampf(2.8 * 0.42, 1.4, 2.8)`), trong khi vòng lặp chỉ xóa lệnh khi `dist_adv <= 1.2m` — làm các nhân vật dừng đúng anchor bị kẹt trạng thái `➔ TIẾN QUÂN` vĩnh viễn tại chỗ, còn đồng đội đi sượt tâm `adv_dest` lại xóa sớm và lao lên đánh đơn lẻ; hoặc nhóm phía bên kia tường nằm trong `3.8m` Euclidean vẫn bị tính nhầm là đã tới cùng phía.
  * **Né AoE Boss (`score = 120.0`) đè bẹp toàn bộ chỉ thị Chỉ huy:** Mỗi lần Boss ném AoE ở phía trước, nhân vật bỏ lệnh `ADVANCE_ENGAGE` / `ASSAULT` để chạy lùi xuyên tâm ra sau, rồi lại tiến vào vùng bom kế tiếp và đứng giậm chân tại chỗ.
* **Bài học & Quy tắc:**
  1. **Tách biệt truy vấn va chạm di chuyển 2D XZ với truy vấn đạn/LOS 3D:** Di chuyển mặt bằng dùng `intersects_point_xz()` (không kiểm Y) và `intersects_segment_xz()`; mọi anchor hoặc đích `flat_target` nằm trong ô đặc phải được snap về ô walkable lân cận trước khi chạy A*.
  2. **Ngưỡng hoàn tất tập hợp phải đồng bộ với anchor & cùng phía vật cản:** Khi đồng bộ nhiều đơn vị cùng lệnh `ADVANCE_ENGAGE`, chỉ xóa nhóm qua `clear_advance_group_for_target()` khi tất cả đơn vị sống đã vào anchor (hoặc ở gần đích nhưng không bị `find_movement_blocker_along_segment()` chắn ngang).
  3. **Ưu tiên chỉ thị Chỉ huy và né hướng tiến/ngang:** `EVADE_AOE` đặt ở mức `66.0` (cao hơn hành vi tự trị `<= 62.0`, thấp hơn chỉ thị Chỉ huy `68.3–82+`), và chọn điểm thoát ngoài bán kính qua `_compute_aoe_escape_pos()` ưu tiên hướng tiến về mục tiêu/Boss hoặc né ngang không vướng tường/AoE khác.
