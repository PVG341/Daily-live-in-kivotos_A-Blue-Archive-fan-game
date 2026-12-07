# Phase 5 / Sub-project 4: Mở rộng Gehenna / Millennium / Trinity, Tùy biến UI Shop, Cân bằng & Kiểm chứng Hiệu năng — Implementation Plan

* **Date:** 2026-12-08
* **Spec:** `docs/superpowers/specs/2026-12-08-phase5-sub4-districts-balance-perf-design.md`
* **Branch:** `feat/phase5-zone-framework`

## Tasks Checklist

- [x] **Task 1 — `ModLoader.gd` Extensions (`ui_theme` trong `shops/*.json` & `enabled`/override trong `schedule/*.json`):**
  - Mở rộng `_parse_frequent_visitor_rule()` hỗ trợ `"enabled": bool` và `"override_sessions": bool`.
  - Mở rộng `_parse_shop_file_dict()` hỗ trợ `ui_theme` (validate màu hex, resolved paths cho `theme_resource_path` / `banner_texture_path`, alias shop IDs) và merge `ui_theme` trong `_load_mod_from_dir()`.

- [x] **Task 2 — 4 Học sinh Đại diện Mới (`yuuka`, `kazusa`, `hina`, `haruna`), Lịch trình & 3 Nhiệm vụ Quận mới:**
  - Cập nhật `ModelAssetLoader.STUDENT_SKIN_GLB_MAP` và `StudentCatalogService.BUILTIN_STUDENT_IDS` + `_BUILTIN_PROFILES` (giữ nguyên `SCHALE_INITIAL_VISITOR_IDS` = 6 người).
  - Cập nhật `StudentScheduleService._collect_frequent_visitors()`: tự gắn Yuuka thường xuyên `MORNING`/`AFTERNOON` sau khi mở khóa, hỗ trợ mod `"enabled": false` và ghi đè `override_sessions`.
  - Thêm 3 nhiệm vụ built-in (`millennium_lab_parts`, `trinity_sweet_delivery`, `gehenna_gourmet_patrol`) vào `ZoneQuestService.gd`.

- [x] **Task 3 — `ShopUIThemeApplier.gd`, Shop/Venue Config & Tổng quát hóa `SupplyShopOverlay` / `RamenShopOverlay`:**
  - Cập nhật `EconomyComfortService.gd` (lương làm việc mới `700`/`1500 Cr`, thêm `gehenna_gourmet_stall` vào `DINING_VENUE_RULES`, normalize venue IDs).
  - Bổ sung `ui_theme` mặc định cho 5 shop và `get_dining_venue_config()` trong `HubCatalogService.gd`.
  - Tạo `scripts/ui/ShopUIThemeApplier.gd` (`reset_to_defaults` + `apply_shop_theme`, 0 orphan nodes, hỗ trợ cả JSON colors/banner và `Theme` `.tres`).
  - Nâng cấp `supply_shop_overlay.tscn`, `SupplyShopOverlay.gd`, `ramen_shop_overlay.tscn`, `RamenShopOverlay.gd` (`open_venue()`, chia sẻ giới hạn `+15 AP`/ngày qua `claimed_daily_ramen_ap_day`).

- [x] **Task 4 — `DistrictClerkNPC.gd`, `HubStationInteractable.payload_id`, `ClerkInteractionOverlay.gd` & `HubSceneController.gd`:**
  - Tạo `scripts/hub/DistrictClerkNPC.gd`, thêm `@export var payload_id` trên `HubStationInteractable.gd`, cập nhật `ClerkInteractionOverlay.gd` (`last_clerk_mode`, `last_shop_or_venue_id`).
  - Hỗ trợ `DISTRICT_TASKBOARD`, `DISTRICT_SHOP`, `DISTRICT_DINING` và auto-discovery `_connected_clerks` trong `HubSceneController.gd`.

- [x] **Task 5 — Mở khóa & Dựng 3 Scene Greybox Quận Mới (`WorldMapCatalog.gd` + 3 `.tscn`):**
  - Mở khóa `millennium_tower`, `trinity_campus`, `gehenna_district` với `spawn_points`, `unlock_students_on_visit`, `daily_pickup_ids` trong `WorldMapCatalog.gd`.
  - Tạo `scenes/hub/zones/millennium_tower.tscn`, `scenes/hub/zones/trinity_campus.tscn`, `scenes/hub/zones/gehenna_district.tscn` đúng hợp đồng Zone (greybox sạch, `FloorVisibilityZone`, `DailyPickupItem`, `DistrictClerkNPC`, `BUS_STOP`, `DISTRICT_TASKBOARD`, `RestSofa`).

- [x] **Task 6 — Cân bằng Kinh tế (`SortieDispatchService.gd`, `PhoneOSManager.gd`) & Thẻ Roguelike (`RoguelikeCardManager.gd`, `DamageResolver.gd`, `CombatArenaController.gd`):**
  - Cân chỉnh `MISSION_CATALOG` (thêm 3 phó bản mới, `reward_items`, hạ thưởng hạ địch về `10 Cr/địch`), thêm 4 Striker mới vào `DEFAULT_STRIKERS`.
  - Xây dựng `UNLOCKABLE_CARD_DEFINITIONS`, giải mã toàn bộ 48 thẻ Bond Quest & `bond_link_*`, ưu tiên rút thẻ chưa chọn trong `roll_cards()`, tổng hợp và kẹp trần buff toàn bộ hiệu ứng mới trong `CombatArenaController.gd` (kèm 4 EX-skill mới).

- [x] **Task 7 — Mở rộng Benchmark 6 Zone (`ZonePerfBenchmark.gd` & `tests/bench_zone_baseline.gd`):**
  - Warmup `15` frames, đo 60 frames không nhiễu bucket frame đầu, phủ đủ **6 zone** (`LOW`/`MEDIUM`) + **3 vòng chuyển cảnh 5 quận** (`TIME_PROCESS <= 16.0 ms`, `RAM delta <= 15.0 MB`, `orphans == 0`).

- [x] **Task 8 — Test Mới (`test_phase5_districts_balance_perf.gd`), Cập nhật Test Cũ, Docs, Commit & Push:**
  - Cập nhật 4 assertion theo thiết kế mới ở `test_phase5_economy_comfort_quests.gd`, `test_phase5a_world_map_abydos.gd`, `test_phase5_zone_framework.gd`, `test_phase5_student_schedule.gd`.
  - Tạo & chạy `tests/test_phase5_districts_balance_perf.gd`, chạy toàn bộ **35/35** test suites, **8/8** scene `--quit-after 60` smoke check, và `tests/bench_zone_baseline.gd`.
  - Cập nhật `PROGRESS.md` Mục 25, đánh dấu `[x]` checklist, commit và push lên `origin/feat/phase5-zone-framework` (không động 8 file untracked được bảo vệ).
