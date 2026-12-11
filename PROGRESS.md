# PROGRESS.md — Blue Archive 3D Fan Game (Godot 4.7)

* **Ngày cập nhật:** 2026-11-23
* **Nhánh Git hiện tại:** `main`
* **Trạng thái:** Hoàn thành **21 / 21 Tasks** (kèm Final Review Fix Wave, Memory/RAM Leak Audit, Phase 5 Mốc 1 Tòa nhà Schale, Phase 5 Mốc 2 Đấu trường Roguelike RTS, và Nâng cấp Tactical UI & Địa hình Chiến trường), toàn bộ **25/25 bộ test headless** đều **PASS** với **0 orphan nodes / 0 ObjectDB leaks**.
* **Engine & Cấu hình:** Godot `4.7.2-stable` (Forward+ / D3D12, Jolt Physics 3D, GDScript, addon `godot_ai` MCP và `GDQuest_GDScript_formatter`)
* **Tài liệu nguồn:**
  * Design Spec: [docs/superpowers/specs/2026-11-19-blue-archive-fan-game-design.md](docs/superpowers/specs/2026-11-19-blue-archive-fan-game-design.md)
  * Implementation Plan: [docs/superpowers/plans/2026-11-19-blue-archive-fan-game.md](docs/superpowers/plans/2026-11-19-blue-archive-fan-game.md)
  * SDD Ledger: `.superpowers/sdd/2026-11-19-blue-archive-fan-game/progress.md`

---

## 1. Kiến trúc & Cấu trúc Dự án

Dự án áp dụng **Kiến trúc Đa phân hệ Phân tách rời & Hướng dữ liệu (Decoupled Modular & Data-Driven)**:
* **Dual-Model Pipeline:** Model 1:1 (`normal_model_path`) cho Hub & Tương tác cận cảnh; Model 3D Chibi (`chibi_model_path`) cho Phó bản chiến thuật RTS, hỗ trợ fallback sang placeholder khi thiếu asset.
* **Autoloads (`project.godot`):**
  1. `EventBus` (`scripts/core/EventBus.gd`) — 9 signal toàn cục kết nối lỏng lẻo giữa Core, Hub, Intimacy, Combat và UI.
  2. `DayCycleManager` (`scripts/core/DayCycleManager.gd`) — Vòng lặp ngày/giờ, hệ thống AP và giới nghiêm 3:00 AM.
  3. `SaveManager` (`scripts/core/SaveManager.gd`) — Lưu/tải JSON portable (`<game_dir>/saves`, trong Editor là `res://saves`, fallback `user://saves`), đồng bộ `bonds_exp`, `item_picked_up`, và phát thông báo khi nạp save.
  4. `ModLoader` (`scripts/core/ModLoader.gd`) — Nạp mod portable (`<game_dir>/mods`, trong Editor là `res://mods`), parse JSON học viên, nạp `.pck`, lưu trạng thái bật/tắt mod.
  5. `ZoneTransitionManager` (`scripts/hub/ZoneTransitionManager.gd`) — Chuyển cảnh bất đồng bộ kèm màn hình loading.
  6. `SettingsManager` (`scripts/core/SettingsManager.gd`) — Render scale, draw distance, shadow atlas tier, max active students, post-processing toggles.
  7. `_mcp_game_helper` (`addons/godot_ai/runtime/game_helper.gd`).

```text
D:\This PC\Project\test
├── project.godot
├── docs/superpowers/
│   ├── specs/2026-11-19-blue-archive-fan-game-design.md
│   └── plans/2026-11-19-blue-archive-fan-game.md
├── scenes/
│   ├── combat/        # combat_camera.tscn, combat_arena.tscn, roguelike_card_draft.tscn, rooms/room_{combat,elite,rest,boss}.tscn
│   ├── hub/           # loading_screen.tscn, player_sensei.tscn, shittim_chest_space.tscn, zones/schale_building.tscn, zones/schale_office.tscn, zones/crafting_chamber.tscn
│   ├── intimacy/      # intimacy_viewport.tscn
│   ├── minigames/     # cooking_station.tscn
│   └── ui/            # combat_hud.tscn, hud.tscn, mod_manager_menu.tscn, pause_menu.tscn, phone_os.tscn, settings_menu.tscn
├── scripts/
│   ├── core/          # EventBus, DayCycleManager, SaveManager, ModLoader, MissionManager, ProgressionManager, SettingsManager
│   ├── data/          # StudentData, SkillData, ItemData, RecipeData, QuestData, FurnitureData
│   ├── hub/           # CameraModeState, SenseiController, ZoneTransitionManager, HubSceneController, DoorPortal, InteractiveDoor, InteractiveElevator, ElevatorCallButton, FloorVisibilityZone, InteractableBase, PickableItem, SittableChair, ToggleLight, CraftingChamberManager, OfficeDecorator, VisitorSpawner, ShittimChestSpaceManager
│   ├── intimacy/      # GestureReceiver, BondProgressTracker, IntimacyManager
│   ├── minigames/     # IngredientPrepStep, CookingManager, CookingStation
│   ├── combat/        # SelectionMath, UnitSelectionManager, RTSCamera3D, DamageResolver, CombatUnit, ProjectileManager, CoverPoint3D, EnemyUnit, EnemyAI, WaveSpawner, CombatEventManager, CostBarManager, EXSkillSystem, SkillTargetingOverlay, CombatHealthBarOverlay, DestructibleWall3D, CommanderDirectiveSystem, DungeonLayoutGenerator, RoguelikeCardManager, DungeonRoomManager, BossUnit, TelegraphedAoE, TacticalTerrainZone, CombatRoomData, ChibiProxyFactory, SelectionBoxOverlay, CombatArenaController
│   │   └── ai/        # RoleAIBase, TankerAI, DamageDealerAI, HealerAI, BufferAI, UtilityAIManager
│   └── ui/            # HUDManager, PhoneOSManager, PauseMenuManager, ModManagerUI, CombatHUD
├── shaders/           # cel_toon_shader.gdshader, outline_shader.gdshader
└── tests/             # 25 bộ test headless (tests/test_*.gd)
```

---

## 2. Danh sách 21 Tasks đã hoàn thiện

1. **Task 1 — Core Data & EventBus:** `StudentData`, `SkillData`, `ItemData`, `RecipeData` và `EventBus` autoload (`tests/test_data_models.gd`).
2. **Task 2 — Day Cycle & AP System:** `DayCycleManager` autoload với cơ chế AP và giới nghiêm 3:00 AM (`tests/test_day_cycle.gd`).
3. **Task 3 — Portable Save/Load System:** `SaveManager` autoload hỗ trợ `bonds`, `bonds_exp`, `inventory` qua `EventBus.item_picked_up`, và phát tín hiệu đồng bộ UI khi load (`tests/test_save_load.gd`).
4. **Task 4 — Portable ModLoader:** `ModLoader` autoload nạp JSON/PCK, giữ danh sách mod đã tắt (`enabled: false`) cho UI quản lý, `get_enabled_mods()`, phân giải đường dẫn model tương đối trong thư mục mod (`tests/test_mod_loader.gd`).
5. **Task 5 — Hub Sensei Controller (FPS/TPS):** `CameraModeState`, `SenseiController`, `scenes/hub/player_sensei.tscn` đồng bộ `draw_distance` từ `SettingsManager` (`tests/test_camera_mode.gd`).
6. **Task 6 — Hub Interactables & Zone Transitions:** `InteractableBase`, `SittableChair`, `ToggleLight`, `PickableItem`, `DoorPortal`, `ZoneTransitionManager`, `scenes/hub/loading_screen.tscn` (`tests/test_interactables.gd`).
7. **Task 7 — Student Intimacy & Direct Gestures:** `GestureReceiver` (tách riêng `register_headpat_stroke` và `register_cheek_pinch`, clamp offset `[0.0, 1.0]`), `BondProgressTracker` (tối đa cấp 100, cổng nhiệm vụ 1–20), `IntimacyManager`, `scenes/intimacy/intimacy_viewport.tscn` (`tests/test_gesture_logic.gd`).
8. **Task 8 — Relaxed Cooking Minigame:** `IngredientPrepStep`, `CookingManager` (thanh canh điểm vàng dao động không áp lực đếm ngược), `CookingStation`, `scenes/minigames/cooking_station.tscn` (`tests/test_cooking_system.gd`).
9. **Task 9 — Isometric RTS Camera & Selection:** `SelectionMath`, `UnitSelectionManager`, `RTSCamera3D`, `scenes/combat/combat_camera.tscn` (`tests/test_rts_selection.gd`).
10. **Task 10 — Combat Unit Base & Projectiles:** `DamageResolver`, `CombatUnit`, `ProjectileManager` (`tests/test_combat_damage.gd`).
11. **Task 11 — Cover Grid & 4 Role AIs:** `CoverPoint3D`, `RoleAIBase`, `TankerAI`, `DamageDealerAI`, `HealerAI`, `BufferAI` với guard đơn vị đã hạ gục (`IDLE`) và nhường lệnh người chơi (`tests/test_role_ai_decisions.gd`).
12. **Task 12 — Enemies, Waves & Random Combat Events:** `EnemyUnit`, `EnemyAI`, `WaveSpawner`, `CombatEventManager` (`tests/test_enemy_and_events.gd`).
13. **Task 13 — EX-Skill System & Cost Bar:** `CostBarManager`, `EXSkillSystem`, `SkillTargetingOverlay` (`tests/test_ex_skill.gd`).
14. **Task 14 — Multi-Room Dungeon & Roguelike Card Draft:** `DungeonLayoutGenerator`, `RoguelikeCardManager` (hỗ trợ `sync_unlocked_cards()` và `load_cards_from_json()`), `DungeonRoomManager`, `scenes/combat/roguelike_card_draft.tscn` (`tests/test_dungeon_progression.gd`).
15. **Task 15 — UI System:** `HUDManager` (đồng bộ lại khi `SaveManager.game_loaded`), `PhoneOSManager` (MomoTalk OS 5 tab + hiện con trỏ chuột khi mở), `PauseMenuManager` (signal `settings_requested` + hiện con trỏ chuột khi pause), `ModManagerUI`, `CombatHUD` và 5 scene UI (`tests/test_ui_navigation.gd`).
16. **Task 16 — Cel-Shading Shaders & Low-End Settings Scaler:** `cel_toon_shader.gdshader`, `outline_shader.gdshader`, `SettingsManager` (`apply_post_processing`, cập nhật `positional_shadow_atlas_size`), `scenes/ui/settings_menu.tscn` (`tests/test_settings_scaler.gd`).
17. **Task 17 — Bond Quests (Gated 1–20, Max Bond 100):** `QuestData`, `MissionManager` mở khóa bond gate và thẻ roguelike qua `ProgressionManager` khi hoàn thành quest (`tests/test_mission_system.gd`).
18. **Task 18 — Crafting Chamber, Office Decoration & Active Student Cap:** `FurnitureData`, `CraftingChamberManager`, `OfficeDecorator`, `VisitorSpawner` (giới hạn số học viên hiển thị theo `SettingsManager`, hàng đợi tràn + thưởng quà, xoay vòng theo `day_offset`) (`tests/test_office_and_crafting.gd`).
19. **Task 19 — Shittim Chest 3D Space (Arona & Plana):** `ShittimChestSpaceManager` nạp/hủy scene theo nhu cầu, tương tác cử chỉ tách biệt và cảnh báo giới nghiêm 3:00 AM, `scenes/hub/shittim_chest_space.tscn` (`tests/test_shittim_chest_space.gd`).
20. **Task 20 — Multi-Phase Boss & Telegraphed AoE:** `BossUnit` (chuyển pha tại 70% / 30% HP, không chuyển pha sau khi đã bị hạ gục), `TelegraphedAoE` cho phép micro né đòn (`tests/test_boss_encounters.gd`).
21. **Task 21 — Horizontal Progression & Challenge Modifiers:** `ProgressionManager` giới hạn buff chỉ số vĩnh viễn +10%, mở khóa ngang thẻ roguelike / biến thể kỹ năng và bộ điều chỉnh độ khó (`tests/test_progression_system.gd`).

---

## 3. Hướng dẫn Chạy Toàn bộ 21 Bộ Test Headless

Yêu cầu `godot` (Godot `4.7.2-stable`) nằm trong `PATH`. Chạy từng test hoặc toàn bộ vòng lặp từ thư mục gốc repository:

### PowerShell (Windows)
```powershell
Get-ChildItem tests/test_*.gd | Sort-Object Name | ForEach-Object {
    Write-Host "=== Running $($_.Name) ==="
    godot --headless -s ("tests/" + $_.Name)
    if ($LASTEXITCODE -ne 0) { throw "Test failed: $($_.Name)" }
}
```

### Danh sách 25 bộ test
* `godot --headless -s tests/test_data_models.gd`
* `godot --headless -s tests/test_day_cycle.gd`
* `godot --headless -s tests/test_save_load.gd`
* `godot --headless -s tests/test_mod_loader.gd`
* `godot --headless -s tests/test_camera_mode.gd`
* `godot --headless -s tests/test_interactables.gd`
* `godot --headless -s tests/test_gesture_logic.gd`
* `godot --headless -s tests/test_cooking_system.gd`
* `godot --headless -s tests/test_rts_selection.gd`
* `godot --headless -s tests/test_combat_damage.gd`
* `godot --headless -s tests/test_role_ai_decisions.gd`
* `godot --headless -s tests/test_enemy_and_events.gd`
* `godot --headless -s tests/test_ex_skill.gd`
* `godot --headless -s tests/test_dungeon_progression.gd`
* `godot --headless -s tests/test_ui_navigation.gd`
* `godot --headless -s tests/test_settings_scaler.gd`
* `godot --headless -s tests/test_mission_system.gd`
* `godot --headless -s tests/test_office_and_crafting.gd`
* `godot --headless -s tests/test_shittim_chest_space.gd`
* `godot --headless -s tests/test_boss_encounters.gd`
* `godot --headless -s tests/test_progression_system.gd`
* `godot --headless -s tests/test_memory_leaks.gd`
* `godot --headless -s tests/test_hub_scene_flow.gd`
* `godot --headless -s tests/test_seamless_hub.gd`
* `godot --headless -s tests/test_combat_arena_flow.gd`

---

## 5. Knowledge Graph & Tiết kiệm Token (Graphify Godot)

Dự án đã được tích hợp bộ công cụ **`graphify-godot`** (`graphifyy==0.5.0+godot1`), cho phép chuyển đổi toàn bộ mã nguồn GDScript (`.gd`) và các Scene (`.tscn`) thành Đồ thị Tri thức (Knowledge Graph) offline bằng AST Tree-sitter (0 token API).

* **Đầu ra trích xuất:** Thư mục `graphify-out/` gồm:
  * `graph.json` (3.391 nodes, 10.056 edges, 29 communities)
  * `graph.html` (Giao diện trực quan hóa đồ thị tương tác trong trình duyệt)
  * `GRAPH_REPORT.md` (Báo cáo tóm tắt các nút trung tâm / God Nodes và cộng đồng mã nguồn)
* **Bộ nhớ đệm AST:** Được lưu trữ cục bộ tại `.graphify_cache/` (đã thêm vào `.gitignore`).
* **Lệnh cập nhật đồ thị (0 token):**
  ```powershell
  $env:TREE_SITTER_LANGUAGE_PACK_CACHE_DIR='d:/This PC/Project/test/.graphify_cache'
  graphify update .
  ```
* **Lệnh truy vấn nhanh cho Agent mới (Tiết kiệm token khảo sát):**
  ```powershell
  graphify explain "<NodeName.gd>"     # Ví dụ: graphify explain "DayCycleManager.gd"
  graphify query "<Câu hỏi về hệ thống>"  # Giới hạn chặt chẽ trong ngân sách 2000 tokens
  graphify path "<NodeA>" "<NodeB>"       # Tìm đường đi ngắn nhất giữa 2 thành phần
  ```

---

## 6. Kiểm toán & Chống Rò rỉ Bộ nhớ / Tràn RAM (Memory & Leak Audit)

Trước khi chuyển sang Phase 5, toàn bộ 60 scripts GDScript và 22 bộ test đã được kiểm toán vòng đời bộ nhớ (`NOTIFICATION_PREDELETE`, `_exit_tree()`, dọn dẹp tham chiếu và node mồ côi):
* **`ProjectileManager.gd`:** Thêm giới hạn vòng đời `MAX_PROJECTILE_LIFETIME = 15.0`, loại bỏ ngay đạn có `speed <= 0.0`, giải phóng tham chiếu `source` / `target_unit` khi chạm đích hoặc hết hạn, và bổ sung `clear_projectiles()`.
* **`ShittimChestSpaceManager.gd` & `DungeonRoomManager.gd`:** Bổ sung bảo vệ `NOTIFICATION_PREDELETE` và `_exit_tree()` để tự động giải phóng scene `loaded_space_instance` / `current_room_node` còn sót lại nếu manager bị hủy đột ngột, tránh Orphan Node leak.
* **`HUDManager.gd` & `CombatHUD.gd`:** Ngắt kết nối tín hiệu `EventBus` / `SaveManager` trong `_exit_tree()`; tự động xóa các `Portrait_<sid>` cũ trong `StrikerPortraits` và cung cấp `clear_hud()`.
* **`CoverPoint3D.gd`, `CombatUnit.gd` & `UnitSelectionManager.gd`:** `CoverPoint3D` tự dọn occupant đã chết hoặc đã bị giải phóng (`_sanitize_occupant()`); `CombatUnit.die()` xóa `order_target_node` & `current_order_type`; `UnitSelectionManager` cung cấp `prune_invalid_units()`.
* **`SaveManager.gd` & `ModLoader.gd`:** `SaveManager` ngắt kết nối `EventBus` cũ khi đổi bus (`set_event_bus`) và khi rời tree (`_exit_tree`); `ModLoader` theo dõi `_mounted_pcks` để tránh nạp trùng gói `.pck` vào RAM khi quét lại mod.
* **Stress Test Tự động:** `tests/test_memory_leaks.gd` kiểm chứng trực tiếp `Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0` sau hàng loạt chu kỳ cấp phát/giải phóng.

---

## 7. Nâng cấp Tactical UI & Bản đồ Chiến trường Phức tạp (Phase 5)

* **Phản hồi Chọn Đơn vị & Nhóm (RTS Selection Feedback):** `CombatHUD` (`SelectedUnitsLabel`, viền sáng chân dung `"★ [...]"`), `SelectionBoxOverlay` (khung chọn nhóm 2D, ngoặc chọn cá thể, đường chỉ dẫn lệnh), và vòng `SelectionRing` + `AttackRangeRing` 3D quanh đơn vị được chọn.
* **Cột sáng Lệnh RTS & Target Reticle:** `ChibiProxyFactory` bổ sung `OrderStatusPillar` (cột sáng + nhãn trạng thái `"🛡️ HOLD POS"`, `"🚫 HOLD FIRE"`, `"🎯 FOCUS FIRE"`, `"🧱 TAKE COVER"`, `"➔ MOVING"`) và `TargetReticle` (`"▼ TARGET ▼"`) trên mục tiêu bị focus fire; `CombatArenaController` phát `order_beacon` tại vị trí ra lệnh.
* **Xem trước Phạm vi EX-Skill (Live AoE Range Preview):** `SkillTargetingOverlay` & `CombatArenaController` cập nhật `skill_preview_disc` (3D) + vòng tròn AoE 2D theo vị trí con trỏ chuột khi nhắm kỹ năng.
* **Địa hình Chiến trường Mở rộng (`TacticalTerrainZone.gd`):** Mở rộng kích thước `room_combat.tscn` (`64×56`), `room_elite.tscn` (`68×60`), `room_boss.tscn` (`72×64`) với nhà đô thị, bunker bê tông (`BUNKER_INTERIOR`), cầu vượt (`UNDER_BRIDGE`), mương nước làm chậm (`WATER_TRENCH`), hố pháo (`CRATER_PIT`), và điểm cao chiến thuật tăng tầm đánh (`HIGH_GROUND`).

---

## 8. Phase A — Thanh máu Kẻ địch, Cấu hình Tầm Skill & Di chuyển Camera Combat

* **Tùy chọn khung chọn nhóm (`SettingsManager` & `SelectionBoxOverlay`):** Thêm `show_group_frame` (mặc định `false`) để ẩn khung xanh bao nhóm sau khi thả chuột kéo chọn, chỉ giữ vòng sáng dưới chân và viền HUD.
* **Di chuyển & Xoay Camera Combat (`RTSCamera3D`):** Hỗ trợ đầy đủ WASD, phím mũi tên (`Arrow Keys`), kéo chuột giữa hoặc `Space + Chuột trái` (`pan_by_screen_delta()`), xoay `Q/E`, zoom cuộn chuột và phím `C` / `Home` để đưa camera về lại tâm đội hình.
* **Cấu hình Tầm & Hình dạng Skill (`SkillData` & `SkillTargetingOverlay`):** Bổ sung `cast_range`, `min_range`, `aoe_shape` (`CIRCLE`/`CONE`/`LINE`), `cone_angle_deg`, `line_width`, `requires_los`, `pierce_walls`, `wall_damage`; giới hạn điểm nhắm vào trong `cast_range` kèm vòng `SkillRangeRing` 3D và chuyển màu cam-đỏ khi vượt tầm.
* **Thanh máu 3D/2D, Boss HP Bar & Số sát thương bay (`ChibiProxyFactory` & `CombatHealthBarOverlay`):** Gắn `HPBar3D` trên từng đơn vị (tự xoay mặt theo camera), overlay thanh máu 2D, Boss HP bar trên đỉnh màn hình (kèm mốc chuyển pha 70% / 30%) và số sát thương/hồi máu bay lên theo thời gian thực.

---

## 9. Phase B — Line-of-Sight (LOS), Xuyên Tường & Tường Phá Hủy Được

* **Phân mảnh Tường Phá hủy được (`DestructibleWall3D` & `CombatRoomData`):** Tự động tách các tường nhà, bunker, trụ cầu, parapet và chướng ngại vật trong phòng thành từng module `DestructibleWall3D` với `armor_tier` (`1` = gỗ/chắn nhẹ, `2` = tường gạch/nhà, `3` = bê tông/trụ cầu) và `max_hp`. Khi bị phá hủy sẽ tạo lỗ hổng (đống gạch vụn thấp `RubbleRoot`), tắt va chạm và mở đường di chuyển/tầm nhìn.
* **Chặn Đạn, Kiểm tra Tầm Nhìn & Lực Xuyên (`ProjectileManager` & `CombatArenaController`):** Đạn bắn thường (`penetration_power = 0`) bị chặn bởi tường có `armor_tier > 0` (`🧱 BLOCKED`); đơn vị tự động vòng cạnh bên (`_move_unit_around_walls()`) để tìm góc bắn rõ LOS. Đạn hoặc skill có `penetration_power >= armor_tier` xuyên qua tường với sát thương suy giảm theo số lớp tường đã xuyên.
* **Kỹ năng Đục Tường / Xuyên Tường (`SkillData` & `SkillTargetingOverlay`):** Bổ sung `[3] Shotgun Breach (2)` (hình nón `CONE`, đục tường tầm gần) và `[4] Railgun Beam (3)` (tia thẳng `LINE`, xuyên tường bê tông `armor_tier = 3`), cùng xem trước hình nón/tia 2D và cảnh báo đỏ khi bị tường chắn LOS.

---

## 10. Phase C — Chế độ Chỉ huy ("Pick Me Up"), Utility AI & Sửa Lỗi Kẹt Tường

* **Hệ thống Chỉ thị Chỉ huy (`CommanderDirectiveSystem` & `CombatArenaController`):** Thay thế điều khiển vi mô RTS trực tiếp bằng các chỉ thị chiến thuật: kéo chuột trái để khoanh **Vùng Tác Chiến (`TacticalZoneDisc`)**, chuột phải vào địch để gắn **Mục Tiêu Trọng Yếu (`TargetReticle`)**, chuột phải ra đất để vẽ **Mũi tên Hướng Tiến Quân (`advance_arrow`)**, phím `Z / X / V` đổi tư thế đội hình (`TỔNG TẤN CÔNG` / `CÂN BẰNG` / `PHÒNG THỦ`), phím `TAB` bật tắt **Tactical Slow-Mo 0.25x**, phím `G` xóa chỉ thị.
* **Utility AI Tự chủ (`UtilityAIManager`):** Chấm điểm liên tục 7 hành vi (`EVADE_AOE` né vòng đỏ `TelegraphedAoE`, `SURVIVAL_RETREAT` rút lui khi máu thấp, `HEAL_ALLY`, `ADVANCE_TO_ZONE`, `FOCUS_PRIORITY_TARGET`, `TAKE_COVER_AND_ENGAGE`, `ENGAGE_BEST_ENEMY`), kết hợp cấp Bond để tính độ tuân lệnh và tự động bỏ qua các điểm nấp không còn tầm nhìn tới địch.
* **Điều hướng Chống Kẹt & Tách Đơn vị (`DestructibleWall3D` & `CombatArenaController`):** Khắc phục triệt để lỗi 2 nhân vật đi qua lại hoặc chồng lên nhau ở mép tường (`CoverCraterRim` / `Bunker`): đẩy thoát chồng lấn tức thì (`get_push_out_offset()`), chọn waypoint góc ngoài không bị chặn (`get_flank_corners()` kèm `_unit_flank_memory`), lái 7 góc quạt `[0°, ±35°, ±65°, ±95°]` và tách khoảng cách đồng minh (`_apply_unit_separation()`).

---

## 11. Phase C+ (Bản nâng cấp Công cụ Chỉ huy Đa Vùng, Lệnh Riêng Từng Nhân Vật, Vùng Freeshot & Giữ Hỏa Lực Không Chặn Di Chuyển)

* **Quy trình Công cụ Chỉ huy Chuẩn ("Chọn Nhân Vật -> Chọn Công Cụ -> Click Bản Đồ" & Ấn Đúp Tại Chỗ):** Bổ sung thanh `CommanderToolBar` trong `CombatHUD` (`focus_mode = FOCUS_NONE`) với các nút và phím tắt `[Z / ZZ]` **Vùng Giao Tranh (`ASSAULT`)**, `[V / VV]` **Vùng Phòng Thủ (`DEFENSE`)**, `[B / BB]` **Vùng Freeshot (`FREESHOT`)**, `[H]` **Giữ Hỏa Lực (`HOLD_FIRE`)**, `[G]` **Hủy Đang Chọn**, `[Shift+G]` **Hủy Toàn Bộ** (loại bỏ chế độ Vùng Cân Bằng và bỏ tư thế chung toàn đội khi mới chọn công cụ). Ấn 1 lần chỉ nạp công cụ, ấn đúp (`ZZ`/`VV`/`BB`) kích hoạt ngay vùng tại vị trí nhóm đang chọn.
* **Quy Tắc "Lệnh Mới Nhất Thắng" & Đa Vùng Không Trùng Lặp (`CommanderDirectiveSystem` & `ChibiProxyFactory`):** Loại bỏ ký hiệu `"*"` gây trùng vùng giữa "4 thành viên" và "TOÀN ĐỘI"; chuẩn hóa danh sách `squad_unit_ids` để lệnh toàn đội ban ra sau xóa hẳn vùng cá nhân cũ, và lệnh cá nhân ban ra sau tách riêng người đó khỏi vùng toàn đội. Tự động thu hồi vùng khi nhân vật hy sinh (`_on_striker_died`).
* **Chuột Phải Tiến Công Vừa Đi Vừa Đánh (`ADVANCE_ENGAGE`) vs `Shift + Chuột Phải` Đi Thẳng (`MOVE`):** Chuột phải xuống đất gán `unit_advance_map` cho phép nhân vật tiến về hướng chỉ định và tự động bắn trả kẻ địch trong tầm & LOS trên đường đi; `Shift + Chuột phải` ra lệnh di chuyển thẳng không bắn (`issue_move_order`).
* **Phá Kẹt Vòng Tròn & Chống Va Chạm Đồng Minh (`UtilityAIManager` & `CombatArenaController`):** Khắc phục lỗi đứng khựng ở rìa vòng tròn bằng cơ chế trễ trạng thái (`_in_zone_<id>`) kết hợp điểm neo 4 góc phần tư sâu bên trong vùng (`_get_zone_inner_anchor()`); khóa đơn vị `DEFENSE` giữ đội hình chiến đấu bên trong vùng và cho phép đơn vị `ASSAULT` tiến/rút tự do sau khi vào vùng. Nâng cấp tránh đồng minh trong `_navigate_unit_toward()` (`_is_step_blocked_by_peer()`) và tăng lực đẩy tách `_apply_unit_separation()` (`1.35m`).
* **Vùng Freeshot (`FREESHOT_BOMBARD`) & Giữ Hỏa Lực Không Khóa Di Chuyển (`CombatUnit`):** Cho phép chỉ định vùng oanh tạc pháo kích liên tục (`_fire_freeshot_shell()` gây sát thương AoE trong bán kính vùng). Đặt `is_holding_fire` là cờ độc lập trong `CombatUnit` để khi bật `[H]`, nhân vật vẫn nhận lệnh di chuyển, né AoE và đổi vùng bình thường, chỉ chặn hoàn toàn hành động nổ súng.
* **Kiểm thử Xác minh (`tests/test_combat_arena_flow.gd`):** Bổ sung `# 4e.` và `# 4f.` kiểm tra chọn công cụ `CommanderToolBar`, click chân dung HUD, 3 vùng đồng thời, quy tắc "lệnh mới nhất thắng" (`Cá nhân -> Toàn đội` và `Toàn đội -> Cá nhân`), không trùng vùng 4 thành viên vs toàn đội, `[G]` vs `[Shift+G]`, ấn đúp `[VV]` đặt vùng tại chỗ, `ADVANCE_ENGAGE` vừa đi vừa đánh, và `HOLD_FIRE` (25/25 suite pass, `0` orphan nodes).

---

## 12. Phase D — Chiến Trường Seamless Đa Phân Khu (`EncounterZoneManager`), Tải Chunk Bất Đồng Bộ & Hành Quân Không Dịch Chuyển

* **Quản lý Vùng Giao Tranh & Tải Chunk Bất Đồng Bộ (`EncounterZoneManager.gd` & `DungeonLayoutGenerator.gd`):**
  * Chuyển từ mô hình "phòng rời xóa/tạo lại tại `(0,0,0)`" sang **Chiến trường Seamless Đa Phân Khu** dài hơn `260m` dọc theo trục tiến quân `-Z`.
  * Sử dụng `ResourceLoader.load_threaded_request` (`preload_layout_chunks()` / `get_chunk_scene()`) để nạp trước các chunk phân khu (`COMBAT`, `ELITE`, `REST`, `BOSS`) vào bộ đệm, loại bỏ khựng khung hình.
  * Tự động mở cổng thông suốt `16m` (`open_sector_gateways()`) ở tường Bắc/Nam của các phân khu liền kề và dựng đại lộ nối tiếp **`SectorConnector`** kèm tường chắn bên và `CoverPoint3D`.
* **Cổng Chắn Năng Lượng (`SectorGate`) & Hành Quân Liên Tục Không Teleport (`CombatArenaController.gd`):**
  * Mỗi phân khu có cổng chắn năng lượng `SectorGate_<k>` (`armor_tier = 99`) khóa lối ra phía Bắc khi còn địch. Ngay khi tiêu diệt hết địch trong khu vực (`_on_wave_cleared`), cổng tự động hạ xuống (`unlock_sector_gate()`), đổi bảng hiệu sang màu xanh lục `"🔓 KHU VỰC ... — TIẾN QUÂN ➔"`.
  * Khi người chơi chọn thẻ Roguelike (`select_draft_card`), các phân khu cũ và những bức tường đã bị bắn thủng **được giữ nguyên** trên bản đồ; **4 học viên Striker không bị dịch chuyển (teleport)** mà giữ nguyên vị trí thực tế, tự động nhận chỉ thị `ADVANCE_ENGAGE` kèm **tăng tốc hành quân chiến thuật `1.65x` (`TACTICAL_MARCH_SPEED_MULT`)** để băng qua đại lộ nối tiếp tiến vào khu vực giao tranh mới.
  * Mở rộng `room_rest.tscn` lên `64×36` đồng bộ chiều rộng chiến trường; trong chế độ seamless, đội hình hành quân thực tế vào **Trạm Tiếp Tế (`REST`)** mới kích hoạt hồi máu `+35%` và mở thẻ bài.
* **Truy vấn Tọa độ Thế giới Liên Phân Khu & Mở rộng Camera (`CombatRoomData.gd`, `TacticalTerrainZone.gd`, `CoverPoint3D.gd`, `CombatHUD.gd`):**
  * Liên kết toàn bộ phân khu qua `linked_sectors` để kiểm tra tầm nhìn `check_line_of_sight()`, đạn xuyên tường `get_all_battlefield_walls()`, và hiệu ứng địa hình `get_terrain_modifiers_at()` xuyên suốt mọi phân khu và hành lang.
  * Tự động mở rộng giới hạn `RTSCamera3D` (`bounds_min` / `bounds_max`) bao trọn toàn bộ chiến trường seamless và bổ sung thanh tiến trình `SectorProgressLabel` trên `CombatHUD`.

### 12b. Tối ưu Hiệu năng & Hotfix Phase D (QA Patch)
* **Tăng tốc CPU & GPU từ 5–6 FPS lên 116–128 FPS (4.08 ms/tick @ 60Hz):**
  * `DestructibleWall3D.gd`: Cache `global_transform`, `affine_inverse()`, tâm thế giới và nửa kích thước XZ AABB qua `set_notify_transform(true)`; fast XZ AABB reject trước OBB kèm hằng `_NO_HIT`; tạo `RubbleRoot` lazy khi `destroy_wall()`; chia sẻ `StandardMaterial3D` theo màu và chỉ `duplicate()` khi tường bắt đầu vỡ/nhận sát thương.
  * `TacticalTerrainZone.gd` & `CombatRoomData.gd`: Cache `get_world_center()` qua `_center_dirty`, cache `get_terrain_zones()`, lọc nhanh theo biên XZ phân khu trong `get_terrain_modifiers_at()`, bỏ `_prune_wall_obstacles()` mỗi tick, cache `get_all_battlefield_walls()` O(W) kèm `invalidate_wall_cache()`, thêm truy vấn Z-band (`find_wall_blocking_point()`, `find_movement_blocker_along_segment()`) và áp dụng lọc Z-band vào `check_line_of_sight()`.
  * `EncounterZoneManager.gd`: Poll `ResourceLoader.load_threaded_get_status()` trong `_process()` không chặn Main Thread, thêm `update_sector_visibility(active_index)` ẩn phân khu/hành lang cách $\ge 2$ bước, khử trùng O(N) bằng `Dictionary`.
  * `UtilityAIManager.gd`, `CombatArenaController.gd`, `CombatHUD.gd`: Memoize `_check_los()` trong cùng lượt đánh giá, fast axis reject trong `_find_best_cover()`, giảm tần suất chạy AI xuống `AI_EVAL_INTERVAL = 0.15s` lệch pha giữa 4 Striker kèm `_invalidate_ai_cache()`, và dirty-check HP/trạng thái nhãn & chân dung HUD.
* **Hotfix Boss AoE (`previously freed instance`):** Trong `_tick_striker()`, ép đánh giá lại khi `cached_action == "EVADE_AOE"` và kiểm tra `typeof(...) == TYPE_OBJECT and is_instance_valid(...)` trước toán tử `is`; gọi `_invalidate_ai_cache()` trong `_tick_active_aoes()` và `_clear_active_aoes()`. Đã thêm 2 tick hồi quy trong `tests/test_combat_arena_flow.gd`.

---

## 13. Phase E — Phân Vai Vũ Khí/Kẻ Địch, EX Caster Chuyên Biệt, Game Feel (VFX/SFX) & Blue Archive Tactical HUD

* **Phân vai Vũ khí Striker & EX Caster Riêng Biệt (`CombatUnit.gd`, `SkillData.gd`, `UtilityAIManager.gd`, `CombatArenaController.gd`):**
  * **4 Striker đặc trưng vai trò:** **Hoshino (`SG`)** Tanker mang khiên chắn trước (`frontal_shield_ratio = 0.40`, `FrontShieldMesh`), **Shiroko (`SR`)** tầm xa `16.5m` có xuyên giáp/xuyên khiên `penetration_power = 2` và ưu tiên điểm cao chiến thuật (`HIGH_GROUND` `+10.0`), **Serika (`ARTILLERY`)** gây sát thương nổ lan AoE mỗi phát bắn (`is_aoe_attacker = true`), và **Hanae (`HG`)** Healer.
  * **Tách EX Caster Độc Lập & Khóa Caster Bị Hạ Gục:** Gắn `caster_id`/`caster_name` cho kỹ năng EX: **`[3] Shotgun Breach`** lấy vị trí Hoshino và **`[4] Railgun Beam`** lấy vị trí Shiroko bất kể đang chọn đơn vị nào; `[1] Missile Barrage` và `[2] Team Heal` giữ vai trò Special chi viện. Khóa kích hoạt và hiển thị trạng thái `DOWN` trên HUD nếu caster bị hạ gục.
* **Kẻ Địch Đa Dạng & Đánh Thức Phân Khu Seamless (`EnemyUnit.gd`, `EnemyAI.gd`, `ProjectileManager.gd`, `ChibiProxyFactory.gd`):**
  * Bổ sung 3 loại địch chiến thuật: **`GRUNT` (`AR`)**, **`SHIELD_HEAVY` (`SG`, khiên trước `frontal_shield_ratio = 0.55` buộc đánh bọc sườn hoặc dùng `penetration_power >= 2`)**, và **`SNIPER` (`SR`, biết `KITE_BACK` lùi giữ cự ly trong bán kính `12m` quanh `patrol_origin`)**.
  * Hướng xoay mặt độc lập qua `VisualRoot/FacingPivot` (`update_facing_toward()`), `take_directional_damage()` kèm tín hiệu `projectile_impact`, và cơ chế `is_alerted` / `detection_radius` đánh thức dây chuyền cả tổ đội (`_alert_enemy_squad()` -> `"❗ PHÁT HIỆN!"`).
* **Game Feel, Hiệu Ứng 3D & Âm Thanh Tổng Hợp (`CombatFeelManager.gd`, `RTSCamera3D.gd`, `SettingsManager.gd`):**
  * Triển khai **rung camera bậc hai theo `trauma` (`RTSCamera3D.tick_shake`)**, **real-time Hit-Stop** (`get_hit_stop_scale()` đồng bộ không đè Slow-Mo `[TAB]`), tia đạn theo lớp vũ khí/Railgun, quạt lửa Shotgun `spawn_cone_flash()`, sóng nổ `spawn_explosion_burst()`, hiệu ứng giật lún thân `trigger_unit_hit_flash()`, cùng pool âm thanh `AudioStreamWAV` (`shot_ar`, `shot_sg`, `shot_sr`, `explosion`, `breach`, `heal`, `alert`, `ui_click`).
  * Bổ sung tùy chọn tiếp cận `screen_shake_strength` và `reduce_flashing` trong `SettingsManager`.
* **Blue Archive Tactical HUD (`CombatHUD.gd` & `scenes/ui/combat_hud.tscn`):**
  * Bố cục lại HUD phong cách Blue Archive gọn gàng, không chồng lấp ở `1152×648` và `1280×720`: thẻ chân dung `PanelContainer` gắn huy hiệu vũ khí (`[SG]`/`[SR]`/`[ARTILLERY]`/`[HG]`), thanh máu, thẻ EX hiển thị Cost/Cooldown/Caster, thanh Cost phân đoạn cyan kèm `CostValueLabel`, `SectorProgressLabel` và `SlowMoBadge`, tối ưu bằng `_ui_styles` và dirty-check.
* **Kiểm thử Xác minh:** Bổ sung `# 5b.` và `# 5c.` trong `tests/test_combat_arena_flow.gd`; toàn bộ **25/25 suite headless pass** (`OBJECT_ORPHAN_NODE_COUNT == 0`) và smoke-test trực tiếp `scenes/combat/combat_arena.tscn --quit-after 60` đạt `0` lỗi runtime.

### 13b. Vá Điều hướng A* (`BattlefieldNavGrid`) & Hotfix An toàn Instance Đã Giải phóng (`CombatFeelManager`)
* **Tìm đường A* trên lưới XZ (`BattlefieldNavGrid.gd`, `CombatRoomData.gd`, `EncounterZoneManager.gd`, `CombatArenaController.gd`):**
  * Tạo mới `BattlefieldNavGrid.gd` (`AStarGrid2D`, `cell_size = 1.0m`) bake ô rắn từ toàn bộ `DestructibleWall3D` chưa vỡ và tường tĩnh (`Wall*`, `CorridorWall*`, `RestFountain`) với bộ đếm `_cell_block_counts` chống mất ô góc khi phá 1 đoạn tường.
  * `CombatRoomData.gd` phát signal `wall_obstacle_added`; `EncounterZoneManager.gd` dựng `nav_grid` sau khi nối battlefield seamless, cập nhật `notify_wall_destroyed()` khi mở `SectorGate`, và dọn dẹp khi `clear_battlefield()`.
  * Nâng cấp `_navigate_unit_toward()` dùng A* + làm mượt `_smooth_nav_path()`, cache waypoint kèm watchdog chống kẹt (`NAV_STUCK_CHECK_INTERVAL = 0.45s`), mở rộng góc rẽ tới `±160°` để thoát bunker chữ U/nhà đô thị và hủy cache ngay khi cổng mở hoặc tường bị phá. Kiểm thử hồi quy `# 4g.` trong `tests/test_combat_arena_flow.gd`.
* **Hotfix An toàn Instance Đã Giải phóng (`CombatFeelManager.gd`, `CombatArenaController.gd`):**
  * Đảo thứ tự sang `typeof(x) == TYPE_OBJECT and is_instance_valid(x) and x is ...` tại toàn bộ 6 điểm trong `CombatFeelManager.gd` (`_attach_vfx_node`, `trigger_unit_hit_flash`, `tick_effects`, `clear_effects`) và 5 điểm trong `CombatArenaController.gd`.
  * Gọi `feel_manager.clear_effects()` trước `_clear_enemies()` trong `_on_room_loaded()`.
  * Bổ sung kiểm thử hồi quy `# 5d.` trong `tests/test_combat_arena_flow.gd` (xác nhận an toàn khi node có hit-flash bị `free()` ngay lập tức); chạy lại toàn bộ **25/25 suite headless pass** (không phát sinh `SCRIPT ERROR`, `OBJECT_ORPHAN_NODE_COUNT == 0`) và smoke-test `scenes/combat/combat_arena.tscn --quit-after 60` sạch `0` lỗi.

---

## 14. Giai đoạn 3A — Cầu nối Xuất kích Hub ↔ Combat, Trả thưởng Loot/Save & Sự kiện Ngẫu nhiên Thực chiến

* **Cầu nối Xuất kích Hub $\leftrightarrow$ Phó bản (`SortieDispatchService.gd`, `MissionTerminal.gd`, `PhoneOSManager.gd`, `HubSceneController.gd`, `ZoneTransitionManager.gd`):**
  * Tự động gắn **`MissionTerminal`** lên bàn làm việc `SenseiDesk` tại Tòa nhà Schale (`schale_building.tscn`, `schale_office.tscn`) mà không chỉnh sửa trực tiếp file scene; bấm `[E]` mở tab `MISSIONS` trên MomoTalk OS (`phone_os.tscn`).
  * `SortieDispatchService` quản lý danh mục 3 nhiệm vụ (`Tuần tra Schale` 20 AP, `Quét sạch Kivotos` 30 AP, `Tổng lực Abyss` 40 AP), cho phép chọn Challenge Modifiers (`ENEMY_SPEED_UP`, `NO_REST_ROOMS`, `DOUBLE_BOSS_PHASE`), chọn tối đa 4 Striker + 2 Special (tự động gộp học viên từ `ModLoader`), kiểm tra/trừ AP qua `DayCycleManager` và bàn giao cấu hình qua `ZoneTransitionManager.pending_combat_config`.
* **Thực thi Chiến dịch, Loot, Tiến trình & Sự kiện Ngẫu nhiên (`CombatArenaController.gd`, `SaveManager.gd`, `WaveSpawner.gd`, `DungeonLayoutGenerator.gd`, `ChibiProxyFactory.gd`):**
  * `CombatArenaController` đọc `pending_combat_config`, triển khai đúng đội hình (bao gồm học viên mod), áp dụng Challenge Modifiers (`NO_REST_ROOMS`, địch tăng tốc `1.25x`, Boss tăng 20% HP và đánh 2 vòng AoE đồng thời ở Phase $\ge 2$) và buff Bond vĩnh viễn giới hạn `+10%`.
  * Kích hoạt trực quan 3 sự kiện ngẫu nhiên (`CombatEventManager`): **`ALLY_ARTILLERY`** (vòng cảnh báo xanh cyan 2 giây nổ gây 420 sát thương địch & 500 sát thương tường), **`HIDDEN_BOSS`** (đột kích kèm vật phẩm hiếm), và **`THIRD_PARTY`** (phe thứ 3 giao chiến chéo với cả Striker lẫn địch thường).
  * Thu thập `EnemyUnit.dropped_loot`, cộng Credits theo hệ số Challenge Modifiers, tự động hoàn thành Quest chiến đấu & mở khóa thẻ Roguelike vào `SaveManager` (idempotent, tự đồng bộ lên tab `INVENTORY` của `PhoneOS` và hiển thị chi tiết trên `ResultPanel`).
* **Kiểm thử Xác minh:** Bổ sung bộ test end-to-end `tests/test_phase3a_sortie_loop.gd`; toàn bộ **26/26 suite headless pass** (`0` `SCRIPT ERROR`, `OBJECT_ORPHAN_NODE_COUNT == 0`) và smoke-test cả `combat_arena.tscn` lẫn `schale_building.tscn` sạch lỗi.
* **Backlog Hậu kỳ (sau Phase 4 / Phase 5):** Triển khai các **Phòng Boss Đặc biệt (Total Assault: Binah, Hod, ...)** trên trường `mode: "RAID_BOSS"` đã chừa sẵn trong `SortieDispatchService.MISSION_CATALOG`.

---

## 14b. Bản vá QA Phase 3A & Tối ưu Điều hướng / AI Chiến thuật (`ADVANCE_ENGAGE`, `Parapet`, `EVADE_AOE`)

* **Hotfix QA Phase 3A (`CombatArenaController.gd`, `HubSceneController.gd`, `SenseiController.gd`, `tests/test_phase3a_sortie_loop.gd`, `lessons.md`):**
  * **Sửa tràn marker spawn về Sector 0 ở `difficulty = 2, 3`:** Bổ sung `_resolve_enemy_spawn_pos()` sử dụng đúng `sector_origin`, `sector_dims` của phân khu hiện tại, kẹp biên an toàn, kiểm tra `BattlefieldNavGrid` + chống chồng lấn, và cộng `sector_origin` cho fallback `player_spawns` và `boss.position`.
  * **Tương tác `MissionTerminal` khi ngồi ghế trong Hub:** Đưa `MissionTerminal` về giữa bàn `Vector3(0.0, 0.65, 0.0)` tách khỏi `CoffeeItem`/`DeskLight`, mở rộng `seated_interact_distance = 3.0m` có điều kiện khi ngồi và loại trừ `active_chair` khỏi nón nhìn/vùng gần, giữ `[Space]` để đứng dậy bất kỳ lúc nào và chặn input khi đang mở UI.
* **Vá 3 lỗi Điều hướng & AI Chiến đấu (`DestructibleWall3D.gd`, `CombatRoomData.gd`, `BattlefieldNavGrid.gd`, `CommanderDirectiveSystem.gd`, `UtilityAIManager.gd`, `CombatArenaController.gd`):**
  * **Chống kẹt tường / lan can cao `Parapet`:** Bổ sung kiểm tra va chạm 2D XZ thuần túy (`intersects_segment_xz()`) và bỏ giới hạn Y trong `intersects_point_xz()` để phát hiện sớm lan can trên `HighGround`; sửa `BattlefieldNavGrid.find_path_xz()` không trả về tọa độ đích bị chặn, nâng cấp `_get_zone_inner_anchor()` chọn neo không kẹt tường, và tự snap `flat_target` + nới tách đồng đội khi vòng tránh chướng ngại vật.
  * **Đồng bộ tập hợp đội hình `ADVANCE_ENGAGE` khi qua màn mới:** Khắc phục lỗi lệch ngưỡng dừng (`1.4m` anchor vs `1.2m` clear) bằng `clear_advance_group_for_target()` và `_check_advance_group_arrived()` kiểm tra toàn nhóm ở cùng phía không bị tường chắn trước khi chuyển đồng loạt sang giao tranh/tập kích.
  * **Ưu tiên Chỉ thị hơn né AoE Boss & né tiến/ngang (`EVADE_AOE`):** Hạ điểm `EVADE_AOE` xuống `66.0` (dưới toàn bộ chỉ thị Chỉ huy `68.3–82+`, trên hành vi tự trị `<= 62.0`, nâng `HOLD_DEFENSE_ZONE` lên `72.0 * compliance_mult`), đồng thời chọn hướng thoát tiến/ngang không kẹt tường về phía Boss qua `_compute_aoe_escape_pos()` thay vì chỉ chạy lùi tạo vòng lặp tiến–lùi.
* **Kiểm thử Xác minh:** Mở rộng `# 4h.` và `# 6.` trong `tests/test_combat_arena_flow.gd` + `# 1b.` / `# 7.` trong `tests/test_phase3a_sortie_loop.gd`; toàn bộ **26/26 bộ test headless pass** và cả 2 bài smoke-test scene đều sạch `SCRIPT ERROR`.

---

## 15. Giai đoạn 3B — Học sinh Ghé thăm Văn phòng, Thân mật Cận cảnh & Vòng lặp Bond/Dining Hub $\leftrightarrow$ Combat

* **Danh mục Học sinh, NPC 3D & Spawn Luân phiên (`StudentCatalogService.gd`, `HubStudentNPC.gd`, `HubSceneController.gd`, `VisitorSpawner.gd`):**
  * `StudentCatalogService` hợp nhất hồ sơ 6 học sinh mặc định (`hoshino`, `shiroko`, `serika`, `hanae`, `hibiki`, `serina`), bảng skin (`default`, `casual`, `tactical`), hội thoại theo buổi/mức Bond, chuỗi Bond Quest mốc Lv.5/10/15/20 kèm thẻ Roguelike ngang, và bảng Quà/Món ăn kèm hệ số Dining Buff (`ModLoader` tự động sinh fallback profile/model cho học viên mod).
  * `HubStudentNPC` kế thừa `InteractableBase`, dựng model anime/halo/bảng tên `Label3D` (hoặc load custom `.glb`) với chuyển màu skin trực tiếp.
  * `HubSceneController` tự động dựng `StudentInteractionOverlay` và gọi `VisitorSpawner` spawn học sinh luân phiên theo `DayCycleManager.current_day` + `SettingsManager.max_active_students` tại `schale_building.tscn` & `schale_office.tscn` (không đè `Chair` / `MissionTerminal`), tự đồng bộ khi đổi Settings hoặc qua ngày mới và trao thưởng Overflow Gift đúng 1 lần/ngày (`claimed_overflow_gift_day`).
* **Thân mật Hai Chế độ, Cận cảnh Cô lập & Khóa Điều khiển (`StudentInteractionOverlay.gd`, `SenseiController.gd`, `PhoneOSManager.gd`, `SaveManager.gd`):**
  * **Chế độ Thẻ Tương tác (Mode A):** Trò chuyện (`+10` Bond EXP mỗi phiên), tặng quà từ `SaveManager.inventory` (nhân `1.5x` quà ưa thích), đổi Skin đồng bộ tức thì giữa 3D NPC / `SaveManager` / `PhoneOSManager`, hoàn thành Bond Quest Lv.5/10/15/20 mở khóa giới hạn cấp và thẻ Roguelike, và nút chuyển sang **MomoTalk (`CONTACTS`)**.
  * **Chế độ Cận cảnh `SubViewport` Cô lập (Mode B):** Chỉ dựng `scenes/intimacy/intimacy_viewport.tscn` trong `SubViewport` (`own_world_3d = true`) khi vào Mode B và gọi `free()` dứt điểm khi thoát/`_exit_tree`/`NOTIFICATION_PREDELETE`; hỗ trợ kéo xoa đầu vùng trên (`+25` Bond EXP/chu kỳ), véo má cập nhật `blendshape_weights` trực quan, và mời món `FOOD` kích hoạt **Dining Buff 1 trận** (`hp_mult`, `atk_mult`, `def_mult`).
  * `SenseiController.interaction_locked` khóa di chuyển/xoay góc nhìn trong lúc mở UI (kể cả ở chế độ headless), `PhoneOSManager` dựng live danh sách MomoTalk & Danh bạ tại tab `CONTACTS`.
* **Vòng lặp Hub $\leftrightarrow$ Combat (`CombatArenaController.gd`):**
  * `_spawn_persistent_strikers()` áp dụng `active_run_dining_buff` lên `max_hp`/`current_hp`/`atk`/`def`; `_finish_run()` tiêu thụ buff 1 trận (`consume_dining_buffs()`), thưởng `+15` Bond EXP cho học sinh tham chiến khi thắng trận (tôn trọng các mốc khóa Bond Quest qua `BondProgressTracker`) và hiển thị trên `ResultPanel/RewardSummaryLabel` + `SaveManager.last_combat_summary`.
* **Kiểm thử Xác minh:** Bổ sung bộ test end-to-end `tests/test_phase3b_hub_intimacy.gd`; toàn bộ **27/27 bộ test headless pass** (`0` `SCRIPT ERROR`, `OBJECT_ORPHAN_NODE_COUNT == 0`), 3 scene smoke-test (`schale_building.tscn`, `schale_office.tscn`, `combat_arena.tscn`) chạy sạch `0` lỗi.

---

## 16. Giao diện `.tscn` Schale Clean-Tech, Màn hình Disclaimer, Sửa lỗi Quà/Đồ ăn/Véo má & Đường ống Chibi `.glb`

* **Sửa lỗi Quà tặng, Đồ ăn, Nấu ăn & Thân mật Cận cảnh (`StudentCatalogService.gd`, `SaveManager.gd`, `CookingStation.gd`, `cooking_station.tscn`, `StudentInteractionOverlay.gd`):**
  * Chuẩn hóa `canned_coffee` sang nhóm `"FOOD"` (cấp Dining Buff 1 trận khi dùng nhanh ở Mode A hoặc cận cảnh Mode B).
  * Hoàn thiện giao diện chọn công thức (`parfait`, `bento`, `ramen`, `croissant`, `coffee`, `tea`) trên `cooking_station.tscn`, lưu món nấu thẳng vào `SaveManager.inventory` và khóa điều khiển Hub / đóng bằng `[Escape]` qua trạng thái `is_cooking_active`.
  * Bổ sung Gói Khởi đầu (`grant_starter_pack_if_needed()`, chỉ cấp tự động ngoài chế độ headless) và tính năng Chế tác Quà (`craft_gift_item()` trong `SaveManager` + giao diện chế tạo trên tab `INVENTORY` của `PhoneOS`).
  * Xóa bỏ lỗi phình ngang đầu (`_closeup_head_node.scale.x`) khi véo má ở Mode B, thay bằng nghiêng đầu đàn hồi (`_head_tilt_target_z`), hiệu ứng ửng hồng (`blush`), bóng thoại `ReactionBubbleLabel` và biểu cảm hoạt ảnh Chibi (`Formation_Pickup` / `Cafe_Reaction`).
* **100% UI `.tscn` Phong cách Schale Clean-Tech & Màn hình Disclaimer (`SchaleUITheme.gd`, `ba_clean_theme.tres`, `ui_halftone_tech.gdshader`, `assets/ui/icons/*.svg`, `DisclaimerOverlay.gd`, `disclaimer_overlay.tscn`):**
  * Chuyển giao diện dựng cứng sang `.tscn` chỉnh sửa trực quan trong Godot Editor: `student_interaction_overlay.tscn`, `phone_os.tscn` cùng 3 panel tách rời (`inventory_crafting_panel.tscn`, `momotalk_contacts_panel.tscn`, `mission_terminal_panel.tscn`) và 3 component prefab (`item_action_row.tscn`, `mission_card_button.tscn`, `contact_student_card.tscn`), đồng thời áp dụng `ba_clean_theme.tres` lên `hud.tscn`, `combat_hud.tscn`, `pause_menu.tscn`, `settings_menu.tscn`, `mod_manager_menu.tscn`, `roguelike_card_draft.tscn` và `cooking_station.tscn`.
  * Thêm màn hình `DisclaimerOverlay` song ngữ Việt–Anh (tự bỏ qua khi `DisplayServer.get_name() == "headless"`, không donate/quảng cáo/logo bản quyền).
* **Kho code sạch GitHub & Bộ nạp Chibi `.glb` tối ưu (`ModelAssetLoader.gd`, `ChibiAnimationController.gd`, `ChibiProxyFactory.gd`, `HubStudentNPC.gd`, `HubSceneController.gd`, `CombatArenaController.gd`, `.gitignore`):**
  * Cập nhật `.gitignore` chặn `mods/`, `*.pck`, `assets/extracted/`, `assets/raw_models/`.
  * `ModelAssetLoader` áp dụng 4 chốt tối ưu: RAM cache `PackedScene` lưu trên metadata `SceneTree.root` (`_schale_glb_packed_cache`, xử lý `scene_file_path = ""` để triệt tiêu orphan node và tự giải phóng khi thoát), pre-warm ở `HubSceneController` & `CombatArenaController.start_run()`, khóa đường dẫn dev `D:/This PC/Project/BA_model/chibi Models` chỉ chạy khi `OS.has_feature("editor") and allow_editor_dev_dir`, và ưu tiên `res://mods/ba_chibi_pack/models/` (tương thích Export `.pck`) với fallback 100% về Proxy khi thiếu `mods/`.
  * Kết nối model Chibi `.glb` & state machine `AnimationPlayer` (`Cafe_Idle`, `Cafe_Reaction`, `Formation_Pickup`, `Normal_Idle`, `Move_Ing`, `Normal_Attack_Ing`, `Exs`, `Vital_Death`, `Victory_Start`) cho NPC Hub, `SubViewport` Mode B và Đội hình/Địch chiến đấu (giữ nguyên node `VisualRoot/FacingPivot/FrontShieldMesh` ở trạng thái `visible = false` khi có `.glb` để bảo toàn test hồi quy).
* **Kiểm thử Xác minh:** Bổ sung `tests/test_ui_disclaimer_and_chibi.gd`; toàn bộ **28/28 bộ kiểm thử headless pass** (`0` `SCRIPT ERROR`, `0` fail, `OBJECT_ORPHAN_NODE_COUNT == 0`), cả 3 scene smoke-test (`schale_building.tscn`, `schale_office.tscn`, `combat_arena.tscn`) chạy sạch `0` lỗi, và `git status --short` không chứa bất kỳ file `mods/`, `.glb` hay `.pck` nào.

---

## 17. Tương tác Trực tiếp 3D World, Sửa lỗi `Object is locked`, Hồ sơ Học sinh & MomoTalk 2 Chiều

* **Sửa triệt để lỗi `Object is locked and can't be freed` (`StudentInteractionOverlay.gd`, `PhoneOSManager.gd`, `StudentRosterUI.gd`):**
  * Chuyển toàn bộ tín hiệu `pressed` của các nút sinh động trong container bị rebuild (`GiftRowBtn_*`, `FoodRowBtn_*`, `BondQuestRowBtn_*`, `CraftGiftBtn_*`, `MomoContactBtn_*`, `MomoReplyBtn_*`, `RosterStudentBtn_*`, `RosterSkinBtn_*`, `RosterQuestBtn_*`) sang kết nối **`CONNECT_DEFERRED`** để hoàn tất emit trước khi `_clear_container()` / `_clear_box()` giải phóng nút cũ (giữ `OBJECT_ORPHAN_NODE_COUNT == 0`).
* **Tương tác Trực tiếp trong Thế giới 3D — Bỏ Cửa sổ Modal & `SubViewport` (`student_interaction_overlay.tscn`, `StudentInteractionOverlay.gd`, `SenseiController.gd`, `HubStudentNPC.gd`, `HubSceneController.gd`):**
  * Khi bấm `[E]` vào học sinh: kích hoạt `InWorldInteractionCamera` tween mượt (kèm raycast tránh xuyên tường) hướng về học sinh, học sinh quay mặt nhìn Sensei (`face_world_position()`), mở `DropdownAnchorPanel` nổi cạnh phải nhân vật với 4 lựa chọn (`Trò chuyện`, `Tương tác`, `Mở thông tin`, `Rời đi`) và `DialogueBox` neo đáy màn hình.
  * Áp dụng soft-lock (`SenseiController.camera_look_locked = true, interaction_locked = false`) ở menu cấp 1 / Trò chuyện để giữ cơ chế đi lùi bằng `WASD` (`> 3.2m`) tự thoát; tùy chọn `Rời đi` hiển thị thoại tạm biệt trước khi tự đóng và trả camera mượt về Sensei.
  * Nhánh `Trò chuyện` (`TalkMenuBox`) cung cấp: `Nói chuyện hằng ngày (+Bond)`, `Hỏi thăm theo buổi` (`get_time_of_day_dialogue`), `Sự kiện Bond Quest` (`BondQuestDrawer`), và `Quay lại`.
  * Nhánh `Tương tác` (`MODE_INTERACT`) zoom camera cận cảnh trực tiếp vào nhân vật 3D (hard-lock di chuyển), hiện nút `Quay về` (`FarReturnButton`) ở góc xa trên-trái; giữ chuột trái trên `InWorldGesturePad` tự ẩn menu cạnh để kéo trực tiếp lên đầu (**Xoa đầu**) / vùng má (**Véo má** với nghiêng đầu đàn hồi bảo toàn tỉ lệ đồng đều `scale`, tuyệt đối không phình ngang), thả chuột hiện lại menu `Tặng quà` (kèm thoại riêng cho quà yêu thích) / `Mời ăn` / `Quay về`.
* **Tách Màn hình Hồ sơ Học sinh & Nâng cấp MomoTalk 2 Chiều (`student_roster_menu.tscn`, `StudentRosterUI.gd`, `momotalk_contacts_panel.tscn`, `phone_os.tscn`, `PhoneOSManager.gd`, `StudentCatalogService.gd`, `SaveManager.gd`, `VisitorSpawner.gd`):**
  * Tạo màn hình **Hồ sơ & Danh sách Học sinh** mở từ `Mở thông tin` (tự chọn đúng học sinh vừa nói chuyện), phím tắt `[U]`, hoặc nút `Học sinh [U]` trên Tablet OS: hiển thị chỉ số chiến đấu (`HP/ATK/DEF/Speed/Range`), EX-Skill, tiến độ Bond/Quest, quà–món yêu thích, bộ đổi Skin đồng bộ trực tiếp lên NPC 3D, và nút mở thẳng chat MomoTalk.
  * Biến tab **MOMOTALK** trên `PhoneOS` thành ứng dụng nhắn tin 2 chiều (`ChatMessagesBox` + `ReplyOptionsBox`, chỉ báo chưa đọc `●`, thưởng Bond EXP 1 lần qua `SaveManager.momotalk_history` hỗ trợ Save/Load) kèm nút **Mời ghé Văn phòng** ưu tiên học sinh được mời xuất hiện ngay trong ngày qua `VisitorSpawner` (vẫn tôn trọng giới hạn `max_active_students`).
* **Kiểm thử Xác minh:** Bổ sung test hồi quy nút `CONNECT_DEFERRED`, walk-away, `InWorldInteractionCamera`, `StudentRosterUI`, MomoTalk 2 chiều và Priority Invite vào `tests/test_phase3b_hub_intimacy.gd` và `tests/test_ui_disclaimer_and_chibi.gd`; toàn bộ **28/28 bộ kiểm thử headless pass** (`failed=0`, `0` `SCRIPT ERROR`, `0` `Object is locked`, `OBJECT_ORPHAN_NODE_COUNT == 0`), 3 scene smoke-test (`schale_building.tscn`, `schale_office.tscn`, `combat_arena.tscn`) đều thoát mã `0`, và `git status --short` sạch `mods/`, `.glb`, `.pck`.

---

## 18. Tinh chỉnh Giao diện Trực tiếp, Chống giãn `MOMOTALK`, Chuyển mượt Camera & Hiển thị 2D Editor

* **Menu Tương tác Trong suốt, Hộp thoại Glass & Co giãn Khít ngăn Kéo (`scenes/ui/student_interaction_overlay.tscn`, `scripts/ui/StudentInteractionOverlay.gd`, `scripts/hub/HubStudentNPC.gd`):**
  * Loại bỏ nền trắng đục `PanelPattern` / `DialoguePattern` trên `DropdownAnchorPanel` và `DialogueBox`; chuyển `DropdownAnchorPanel` sang `StyleBoxFlat_dropdown_transparent` (alpha `0.0`) và `DialogueBox` / `InteractProgressHud` sang `StyleBoxFlat_dialogue_glass` (`bg_color` alpha `0.38` + chữ sáng kèm viền tối `outline_size` dễ đọc trên mọi nền 3D).
  * Tự ẩn `NameplateLabel` 3D qua `HubStudentNPC.set_nameplate_visible()` trong lúc đang nói chuyện để tránh đè chữ, tự bật lại khi đóng; mở rộng nút menu lên `288px` kèm `clip_text` / `OVERRUN_TRIM_ELLIPSIS` + tooltip.
  * Thêm `_fit_drawer_scroll_height()` & `_resize_dropdown_snug()` tự tính đúng chiều cao các mục hiển thị (tối đa `168px`) và gọi `reset_size()`, loại bỏ hoàn toàn khoảng trống đẩy nút `Mời ăn ▾` / `← Quay về` xuống xa.
* **Khóa Khung `PhoneOS` Chống giãn Tab `MOMOTALK` & Nút Quay về Terminal (`scenes/ui/phone_os.tscn`, `scenes/ui/panels/*.tscn`, `scripts/ui/PhoneOSManager.gd`, `scenes/ui/student_roster_menu.tscn`, `scripts/ui/StudentRosterUI.gd`):**
  * Bật `clip_contents = true`, khóa kích thước `PhoneFrame` (`960x580`) bằng `_enforce_phone_frame_bounds()`, tắt cuộn ngang trên `MomoListScroll` / `ChatScroll` / `InventoryScroll` / `CraftScroll` / `MissionsScroll`, và bật `clip_text` / `OVERRUN_TRIM_ELLIPSIS` cho `ContactsDiningBuffBanner`, `ChatStudentTitleLabel`, `MomoContactBtn_*` và `MomoReplyBtn_*`.
  * Bổ sung nút **`← Quay về Terminal`** (`BackToTerminalButton` + tín hiệu `terminal_return_requested`) trên `StudentRosterMenu`, tự mở lại `PhoneOS` đúng tab đã mở trước đó (`_last_phone_tab_before_roster`).
* **Trả mượt Camera Tương tác 3D & Hiển thị Các Scene UI trong Viewport 2D (`scripts/hub/HubSceneController.gd`, `scenes/ui/*.tscn`):**
  * Thay thế cắt camera tức thời trong `_exit_inworld_camera()` bằng nội suy cubic mượt `_step_inworld_camera_exit()` cả vị trí lẫn `fov` về camera đang hoạt động của `SenseiController` (kể cả khi bấm `Rời đi` nhờ `farewell_started` và mở khóa xoay nhìn ngay lúc chào tạm biệt), kèm tự trôi nhẹ theo bước lùi trước khi đạt `walk_away_distance`.
  * Gỡ thuộc tính `visible = false` lưu trên node gốc của `student_interaction_overlay.tscn`, `student_roster_menu.tscn`, `phone_os.tscn`, `disclaimer_overlay.tscn` và `pause_menu.tscn` để hiển thị trực quan ngay trong giao diện 2D Editor (khi chạy game `_ready()` vẫn tự ẩn về trạng thái đóng).
* **Kiểm thử Xác minh:** Bổ sung các assertion kiểm tra hiển thị `.tscn` 2D, độ trong suốt panel, co khít `GiftDrawer`/`FoodScroll`, khóa rộng `PhoneFrame`/`ContactsPanel`, nút `BackToTerminalButton`, ẩn/hiện `NameplateLabel`, và nội suy `_step_inworld_camera_exit()` vào `tests/test_ui_disclaimer_and_chibi.gd` và `tests/test_phase3b_hub_intimacy.gd`; toàn bộ **28/28 suite headless pass** (`0` `SCRIPT ERROR`, `0` fail, `0` `Object is locked`, `OBJECT_ORPHAN_NODE_COUNT == 0`) và cả 3 scene smoke-test thoát mã `0`.

---

## 19. Giai đoạn 3C — Vòng lặp Đời sống Hub Schale Hoàn chỉnh (Cửa hàng Angel 24, Crafting & Trang trí 3D, Shittim Chest, Chu kỳ Ngày/Đêm & Âm thanh/BGM)

* **Hệ thống Âm thanh & Trình phát BGM Sạch Bản quyền (`AudioManager.gd`, `project.godot`, `SettingsManager.gd`, `settings_menu.tscn`, `phone_os.tscn`, `PhoneOSManager.gd`):**
  * Đăng ký autoload **`AudioManager`** với 3 vòng lặp BGM chill synth/chime tổng hợp bằng GDScript (giữ tương thích tên track cho kiểm thử), tự động quét thư mục ngoài `mods/audio/bgm/` (`.ogg`/`.mp3`/`.wav`), và pool SFX cho mọi thao tác Hub (`buy`, `craft`, `place_furniture`, `remove_furniture`, `rotate`, `headpat`, `cheek_pinch`, `checkin`, `sleep_chime`, `curfew_alert`, `momotalk`, `ap_drink`).
  * Bổ sung 3 thanh trượt **`MasterVolumeSlider`**, **`BGMVolumeSlider`**, **`SFXVolumeSlider`** vào `SettingsManager` và `settings_menu.tscn`; mở rộng tab `BGM` của `PhoneOS` với nút tạm dừng và quét nhạc mod.
* **Cửa hàng Tiếp tế Angel 24 & Chế tạo Nội thất Thuần Vật lý 1F (`HubCatalogService.gd`, `HubStationInteractable.gd`, `SupplyShopOverlay.gd`, `supply_shop_overlay.tscn`, `FurnitureCraftingOverlay.gd`, `furniture_crafting_overlay.tscn`, `SaveManager.gd`):**
  * Gắn `Angel24ShopStation` vào `LobbyReceptionDesk` tại sảnh tầng 1 để tiêu `SaveManager.credits` mua Nước Tăng Lực `+30 AP` (`ap_drink`, dùng trực tiếp trên tab `INVENTORY`), nguyên liệu chế tạo (`wood`, `fabric`, `steel`, `rare_alloy`, `crafting_material`), quà tặng và đồ ăn.
  * Gắn `CraftingChamberStation` vào `CraftingMachine` tại phòng chế tạo tầng 1 để chế tạo 9 mẫu nội thất Schale qua `CraftingChamberManager`, lưu bền vững `owned_furniture` / `placed_furniture` trong `SaveManager` và tiêu tốn `+0.5h`.
* **Chế độ Đặt Nội thất 3D Trực tiếp `[B]` (`OfficeDecorationController.gd`, `FurnitureMeshFactory.gd`, `office_build_overlay.tscn`, `OfficeBuildOverlay.gd`):**
  * Bấm `[B]` trong Văn phòng Tầng 2 (`schale_building.tscn` / `schale_office.tscn`) bật camera góc nhìn xéo, lưới sàn 8×8, bóng ghost xanh/đỏ theo chuột (`[R]` xoay 90°, click trái đặt, click phải thu hồi), chặn đặt đè bàn Sensei/ghế/cửa/bếp/sofa, hỗ trợ mod `mods/furniture/<id>.glb`, đồng bộ trực tiếp `office_comfort_score` lên `HUD` và `VisitorSpawner`.
* **Không gian Ảo Shittim Chest (`shittim_chest_space.tscn`, `ShittimChestSpaceManager.gd`, `phone_os.tscn`):**
  * Mở từ nút **`✦ Shittim Chest`** trên `PhoneOS` (hoặc `F1`): dựng lớp học bầu trời xanh 3D kèm **Arona** & **Plana** (`Arona.glb`/`Plana.glb` hoặc proxy), kéo/click 3D trực tiếp để Xoa đầu / Véo má / Chọc / Trò chuyện, **Điểm danh Hằng ngày (`+600 Credits` + nguyên liệu/quà, 1 lần/ngày)** và giải phóng sạch khỏi RAM khi thoát.
* **Chu kỳ Ngày/Đêm 4 Buổi, Ghế Sofa Nghỉ ngơi & Giới nghiêm 3:00 AM (`HubLightingController.gd`, `DayCycleManager.gd`, `RestSofaOverlay.gd`, `rest_sofa_overlay.tscn`, `HUDManager.gd`, `hud.tscn`, `CombatArenaController.gd`, `CookingStation.gd`, `StudentInteractionOverlay.gd`):**
  * Tiến giờ theo hoạt động (`+2.5h` Phó bản, `+0.5h` Nấu ăn / Chế tạo nội thất / Tương tác cận cảnh), đổi ánh sáng & bầu trời mượt mà qua 4 buổi (`MORNING` / `AFTERNOON` / `EVENING` / `NIGHT`), đặt `RestSofaStation` ở Văn phòng 2F (`Chợp mắt +2h` hoặc `Nghỉ qua ngày mới` hồi 100% AP), và hiển thị thông báo HUD + chuông cảnh báo khi vượt giới nghiêm 03:00 AM (`10:30 AM`, `70%` AP).
* **Kiểm thử Xác minh:** Bổ sung bộ kiểm thử end-to-end `tests/test_phase3c_hub_lifestyle.gd`; toàn bộ **29/29 bộ kiểm thử headless pass** (`0` `SCRIPT ERROR`, `0` fail, `0` `Object is locked`, `OBJECT_ORPHAN_NODE_COUNT == 0`) và cả 3 scene chính (`schale_building.tscn`, `schale_office.tscn`, `combat_arena.tscn`) đều smoke-test sạch `0` lỗi.

### 19b. Nâng cấp & Đánh bóng Giai đoạn 3C (Build Mode 12×10, Phòng Angel 24 Tầng 1 & Shittim Chest Đi lại Tự do)
* **Nâng cấp Chế độ Đặt Nội thất 3D (`OfficeDecorationController.gd`, `OfficeBuildOverlay.gd`, `office_build_overlay.tscn`, `HubSceneController.gd`):**
  * Mở rộng lưới sàn từ 8×8 lên toàn bộ diện tích phòng **12×10** (căn giữa lại `BuildCamera3D` và cập nhật `reserved_cells` quanh bàn Sensei, cửa ra vào, bếp và sofa).
  * Bổ sung công cụ **`BuildTool.SELECT_MOVE`** (`SelectMoveToolButton`, `[1]`), **`BuildTool.REMOVE`** (`RemoveToolButton`, `[2]`/`[X]`/`[Delete]`), nút **`RecallAllButton` ("Thu hồi hết")**, nhấc trực tiếp nội thất đã đặt bằng click trái (`pick_up_placed_at()`, `store_carried_to_inventory()`), và `BuildHoverTile` tô sáng ô đang trỏ.
  * Khắc phục hai lỗi giao diện thực nghiệm: ép màu chữ sáng cho `EmptyPaletteHintLabel` trên nền xanh đậm và ẩn prompt `[E] Sit` của Sensei khi đang ở Build Mode.
* **Phòng Cửa hàng Angel 24 Riêng Tầng 1 & NPC Thu ngân Sora (`schale_building.tscn`, `Angel24ClerkNPC.gd`, `ClerkInteractionOverlay.gd`, `clerk_interaction_overlay.tscn`, `HubSceneController.gd`):**
  * Tách tường Bắc sảnh tầng 1 để mở phòng **`Angel24StoreWing`** có cửa trượt **`Angel24StoreDoor`**, quầy thu ngân (`CheckoutCounter`), kệ hàng, tủ nước giải khát (`BeverageCooler`) và vùng hiển thị **`StoreVisibilityZone`**.
  * Tạo NPC thu ngân **Sora** (`Angel24ClerkSora`) dùng giao diện tương tác trực tiếp trong thế giới 3D **`ClerkInteractionOverlay`** (menu thả xuống nền trong suốt + hộp thoại thủy tinh góc dưới: **`Trò chuyện`**, **`Mua hàng`** mở `SupplyShopOverlay`, **`Rời đi`** có camera thu hồi mượt hoặc tự đóng khi bước ra xa).
* **Không gian Ảo Shittim Chest Đi lại Tự do với Arona & Plana (`shittim_chest_space.tscn`, `ShittimChestSpaceManager.gd`, `StudentCatalogService.gd`, `ModelAssetLoader.gd`, `HubSceneController.gd`):**
  * Chuyển `ShittimChestSpaceManager` sang `free_walk_mode` với lớp học `12×10m` có va chạm vật lý đầy đủ; tạm ẩn/khôi phục `WorldEnvironment` & `DirectionalLight3D` của Hub (`_stash_hub_environment()` / `_restore_hub_environment()`) và dịch chuyển + khôi phục vị trí Sensei khi vào/thoát.
  * Bổ sung hồ sơ `"arona"` / `"plana"` (`_MASCOT_PROFILES` & `STUDENT_SKIN_GLB_MAP`), spawn `AronaNPC` & `PlanaNPC` (tương thích đầy đủ `StudentInteractionOverlay`: Trò chuyện, Tương tác cận cảnh Xoa đầu/Véo má/Tặng quà/Mời ăn, Mở thông tin) kèm 2 trạm **`DailyCheckinStation`** (`+600 Credits` 1 lần/ngày) và **`ShittimExitStation`**; giữ nguyên khả năng tương thích ngược của `tests/test_shittim_chest_space.gd`.
* **Kiểm thử Xác minh Sau Đánh bóng:** Mở rộng `tests/test_phase3c_hub_lifestyle.gd` kiểm chứng `clerk_interaction_overlay.tscn`, phòng Angel 24 + Sora, lưới Build Mode `12×10` (`SELECT_MOVE`, `store_carried_to_inventory`, `remove_all_placed`), và Shittim Chest đi lại tự do (`AronaNPC` closeup, `DailyCheckinStation`, `ShittimExitStation`, `OBJECT_ORPHAN_NODE_COUNT == 0`); chạy lại **29/29 bộ test headless pass** và smoke-test `--quit-after 60` trên cả 3 scene chính đạt `EXIT=0` (`0` `SCRIPT ERROR`, `0` `Object is locked`).

---

## 20. Giai đoạn 4 — Khung Game Hoàn chỉnh (Title Screen 2D, Save/Load 3 Slot + Auto-Save, Mod Engine Nâng cao, Cel-Shading/Presets & Export Portable)

* **Hệ thống Lưu / Tải Đa Slot & Auto-Save (`SaveManager.gd`, `DayCycleManager.gd`, `CombatArenaController.gd`, `SaveLoadOverlay.gd`, `scenes/ui/save_load_overlay.tscn`):**
  * Mở rộng `SaveManager` với **Auto-Save (`Slot 0`, `autosave()`)** tự lưu khi qua ngày (`day_advanced`, trừ lúc tải/reset) hoặc kết thúc phó bản trong `CombatArenaController._finish_run()`, kèm **3 Manual Slots (`Slot 1–3`)**, metadata phong phú (`day`, `hour`, `credits`, `comfort`, `zone`, `playtime`, `is_autosave`), `get_latest_save_slot()`, `get_slot_summary()`, `track_playtime`, và `reset_to_new_game()` / `DayCycleManager.reset_cycle()`.
  * Tạo `SaveLoadOverlay` dùng chung cho cả Title Screen và Pause Menu: hiển thị 4 thẻ slot (`Slot 0` chỉ đọc ở chế độ Lưu), xác nhận 2 bước khi ghi đè hoặc xóa, kết nối toàn bộ nút động qua `CONNECT_DEFERRED` chống `Object is locked`.
* **Màn hình Chính 2D Thuần & Nâng cấp Pause Menu (`scenes/ui/main_menu.tscn`, `MainMenuController.gd`, `project.godot`, `PauseMenuManager.gd`, `scenes/ui/pause_menu.tscn`, `HubSceneController.gd`):**
  * Chuyển `run/main_scene` sang `res://scenes/ui/main_menu.tscn` — giao diện 2D thuần (0 node `Node3D`, nền gradient bầu trời Kivotos + shader `ui_halftone_tech.gdshader`) kèm `DisclaimerOverlay` hiện 1 lần đầu phiên, nút `Tiếp tục` (tải bản lưu mới nhất), `Trò chơi Mới`, `Tải Trò chơi (3 Slot)`, `Cài đặt`, `Quản lý Mod`, và `Thoát Game`.
  * Nâng cấp `PauseMenu` thêm `ModsButton` (`mods_requested`) và `TitleScreenButton` (`title_screen_requested`), giữ nguyên tương thích ngược `request_save()`/`request_load()`, và nối trọn vẹn với `HubSceneController` (`SaveLoadLayer`, mở/nạp lại Mod, quay về Màn hình Chính).
* **Mod Engine Nâng cao, Phát hiện Xung đột & Tài liệu Modding (`ModLoader.gd`, `ModManagerUI.gd`, `mod_manager_menu.tscn`, `StudentCatalogService.gd`, `HubCatalogService.gd`, `FurnitureMeshFactory.gd`, `AudioManager.gd`, `docs/MODDING_GUIDE.md`):**
  * `ModLoader` tự động quét ngoài chế độ headless, hỗ trợ schema `students/*.json` mở rộng (CLB, màu sắc, skin/GLB, lời chào theo buổi, thoại, phản ứng Xoa đầu/Véo má/Quà/Đồ ăn, MomoTalk 2 chiều, Bond Quest mốc 5–20), schema `furniture/*.json` nối thẳng vào chế tạo & Build Mode 12×10, `audio/bgm/` nối vào `AudioManager`, phát hiện xung đột (`DUPLICATE_MOD_ID`, `STUDENT_ID_OVERRIDE`, `FURNITURE_ID_OVERRIDE`) và lỗi cú pháp JSON (`mod_errors`), kèm `reload_mods()` và `open_mods_folder_in_os()`.
  * Nâng cấp `ModManagerUI` (`process_mode = 3`) với bảng tóm tắt trạng thái, `ConflictBanner`, thẻ mod, nút `Mở thư mục mods/`, `Quét lại Mod`, `Quay lại`; bổ sung hướng dẫn [`docs/MODDING_GUIDE.md`](docs/MODDING_GUIDE.md) và gói mẫu sạch bản quyền tại `docs/mod_template/sample_custom_mod/`.
* **Cel-Shading + Outline, Preset Đồ họa, Post-Processing Thật & FPS Counter (`cel_toon_shader.gdshader`, `CelShadingApplier.gd`, `SettingsManager.gd`, `settings_menu.tscn`, `HubStudentNPC.gd`, `Angel24ClerkNPC.gd`, `ChibiProxyFactory.gd`, `HubSceneController.gd`, `CombatArenaController.gd`, `HUDManager.gd`, `hud.tscn`, `CombatHUD.gd`, `combat_hud.tscn`):**
  * Nâng cấp `cel_toon_shader.gdshader` thêm `alpha_scissor_threshold` (giữ nguyên 5 uniform cũ) và tạo `CelShadingApplier` tự động phủ Cel-Shading + Outline (`next_pass`) lên mesh đặc mà bỏ qua vật liệu `UNSHADED` / `TRANSPARENCY_ALPHA` / vòng định vị (`HaloMesh`, `HPBar3D`...), tự khôi phục sạch vật liệu gốc khi tắt hoặc thoát cây cảnh headless (`tree_exiting`).
  * Bổ sung 3 preset đồ họa (`LOW`, `MEDIUM`, `HIGH`), nút chuyển Cel-Shading / Viền Outline / Bộ đếm FPS (`FPSLabel` trên `HUD` & `CombatHUD`), và nối `WorldEnvironment.glow_enabled` (Bloom), `CameraAttributesPractical` (DOF), và `DirectionalLight3D.shadow_enabled` cho cả Hub lẫn Combat.
* **Cấu hình Export Windows Portable (`export_presets.cfg`, `.gitignore`):**
  * Tạo preset `Windows Desktop` (`x86_64`, `binary_format/embed_pck=false`, loại trừ `mods/*`, `saves/*`, `tests/*`, `docs/*`, `graphify-out/*`, `.test_tmp/*`) và thêm `build/` vào `.gitignore`.
* **Kiểm thử Xác minh Giai đoạn 4:** Tạo bộ kiểm thử end-to-end `tests/test_phase4_framework_modding.gd`; toàn bộ **30/30 bộ kiểm thử headless pass** (`FAILED=0`, `OBJECT_ORPHAN_NODE_COUNT == 0`), và 4 scene smoke-test (`main_menu.tscn`, `schale_building.tscn`, `schale_office.tscn`, `combat_arena.tscn`) thoát mã `0` (`HAS_ERR=False`).














---

## 21. Phase 5A — Content & Semi-Open World (Abydos District & World Map)

### Hoàn thành:
- **Mở rộng Roster & Nhóm Trường học (`ABYDOS`):**
  - Bổ sung **Nonomi** (Striker `MG`, EX `Minigun Sweep (4)` hình nón 75°, skin `Nonomi.glb` / `Nonomi (Swimsuit).glb`) và **Ayane** (Special `BUFFER`, EX `Air-Drop Supply (3)` hồi `360 HP` + buff `+20% ATK/DEF` trong `12s` via `CombatUnit.apply_temporary_buff()` & `tick_temporary_buff()`, skin `Ayane.glb` / `Ayane (Swimsuit).glb`) vào `StudentCatalogService`, `ModelAssetLoader`, `SortieDispatchService`, và `CombatArenaController` (gồm `_is_special_caster()` tránh chặn nhầm Special EX skill).
  - Thêm thẻ trường học (`school`) cho toàn bộ profile và hàm `get_school_student_ids()`, `get_schale_office_visitor_ids()` (giữ nguyên pool `6` học sinh Schale Office ban đầu cho tới khi mở khóa thêm học sinh qua Abydos/MomoTalk).
  - Bổ sung vật phẩm/quà tặng mới: `gold_card`, `antique_teacup`, `jumbo_chashu_ramen`, `desert_relic`, kèm công thức chế tạo quà.
- **Kivotos 2D World Map, Fast Travel & Loading Transition:**
  - Tạo [WorldMapCatalog.gd](scripts/hub/WorldMapCatalog.gd) định nghĩa các khu vực đã mở (`schale_building`, `schale_office`, `abydos_academy`) và district xem trước bị khóa cho Phase 5B (`gehenna_district`, `millennium_tower`, `trinity_campus`), kèm tính thời gian di chuyển (`0.0h` nội quận Schale, `+0.5h` liên quận `SCHALE <-> ABYDOS`, `0 AP`) và kiểm tra giới nghiêm `03:00 AM`.
  - Nâng cấp [loading_screen.tscn](scenes/hub/loading_screen.tscn) và [ZoneTransitionManager.gd](scripts/hub/ZoneTransitionManager.gd) giữ đồng bộ scene transition ở headless đồng thời hỗ trợ overlay Clean-Tech + fade tween mượt khi chạy tương tác.
  - Nâng cấp `MapPanel` trong [phone_os.tscn](scenes/ui/phone_os.tscn) và [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd) với bản đồ pin 2D tương tác (`MapCanvas`), danh sách điểm dừng động (`MapSpawnButtonsBox`, dùng `CONNECT_DEFERRED`), xác nhận **2-click** cảnh báo giới nghiêm `03:00 AM`, và đồng bộ `select_mission()`.
- **Abydos District, Tiệm Ramen Shiba Seki & Hoạt động Ngày:**
  - Xây dựng scene liền mạch [abydos_academy.tscn](scenes/hub/zones/abydos_academy.tscn) gồm Phố sa mạc + Trạm xe buýt (`BUS_STOP`), Quán Ramen Shiba Seki + **Master Shiba** (`ShibaClerkNPC.gd`), Sân trường + 4 điểm nhặt vật tư hằng ngày (`DailyPickupItem.gd` tự hồi mới qua ngày via `EventBus.day_advanced`), và Tòa nhà Hội Foreclosure Task Force (`AbydosMainDoor`, `ClubroomVisibilityZone`, `AbydosRestSofaStation`, `AbydosTaskboardStation` kích hoạt `abydos_desert_defense` / `25 AP`, return về `abydos_clubroom`).
  - Tạo [RamenShopOverlay.gd](scripts/ui/RamenShopOverlay.gd) & [ramen_shop_overlay.tscn](scenes/ui/ramen_shop_overlay.tscn) cùng nâng cấp [ClerkInteractionOverlay.gd](scripts/ui/ClerkInteractionOverlay.gd) (`last_clerk_type`): cho phép ăn tại quầy cùng học sinh Abydos (`280 Cr`, `+15 AP` 1 lần/ngày, `+Bond EXP`, kích hoạt Dining Buff 1 trận) hoặc mua mì/đồ uống mang về.
  - Cập nhật [HubSceneController.gd](scripts/hub/HubSceneController.gd), [MainMenuController.gd](scripts/ui/MainMenuController.gd), và [SaveManager.gd](scripts/core/SaveManager.gd) cho đa khu vực (`current_zone`, `unlocked_hub_students`, `collected_daily_pickups`, `claimed_daily_ramen_ap_day`, trạm `BUS_STOP` tại cả Schale & Abydos, lọc visitor theo trường tại Abydos).
- **Kiểm thử & Xác minh:**
  - Tạo bộ test mới [tests/test_phase5a_world_map_abydos.gd](tests/test_phase5a_world_map_abydos.gd) và vượt qua toàn bộ **31/31 test suites** headless (`FAILED=0`, `OBJECT_ORPHAN_NODE_COUNT == 0`) cùng smoke check `--quit-after 60` trên cả 5 scene chính.

---

## 22. Phase 5 / Sub-project 1 — Data-Driven Zone Framework, Async Loading & Baseline Profiler

### Hoàn thành:
- **Schema Zone Thuần Dữ liệu & Hỗ trợ Mod Zone (`zones/*.json`):**
  - Mở rộng [ModLoader.gd](scripts/core/ModLoader.gd) thêm thư mục hợp lệ `"zones"` trong `RESERVED_ROOT_SUBDIRS`, `loaded_zones` (`get_loaded_zones()`), `_parse_and_validate_zone_dict()` (cho phép bản vá mod ghi đè từng phần không bắt buộc `scene_path`), và cảnh báo xung đột `"ZONE_ID_OVERRIDE"` mà không phụ thuộc ngược vào `WorldMapCatalog`. Cập nhật [ModManagerUI.gd](scripts/ui/ModManagerUI.gd) hiển thị `"%d Khu vực"`.
  - Chuẩn hóa toàn bộ bảng zone trong [WorldMapCatalog.gd](scripts/hub/WorldMapCatalog.gd) (`zone_kind`, `show_on_world_map`, `parent_zone_id`, `max_active_students_cap`, `unlock_students_on_visit`, `shop_ids`, `exclusive_item_ids`, `daily_pickup_ids`, `bgm_track`, `default_comfort_fallback`), đăng ký `crafting_chamber` làm `SUB_ZONE` ẩn trên bản đồ 2D, thêm `mod_loader_override`, cơ chế merge nông cho mod và tự khóa (`unlocked = false`) nếu thiếu `scene_path`/file `.tscn`, cùng các API `get_world_map_zones()`, `get_effective_student_cap()`, và `resolve_zone_or_fallback()`.
- **Chuyển cảnh Bất đồng bộ (`ZoneTransitionManager`) & Cổng `DoorPortal`:**
  - Nâng cấp [ZoneTransitionManager.gd](scripts/hub/ZoneTransitionManager.gd) với máy trạng thái `TransitionState` (`IDLE`, `LOADING_ASYNC`, `SWAPPING`, `FADING_OUT`), khóa chống double-click (`is_transitioning`), `force_sync_transition` (tự bật ở headless), tải luồng `ResourceLoader.load_threaded_request()`, tín hiệu `transition_progress` / `transition_failed`, lưu góc quay `SpawnPoints` (`register_spawn_transform` / `has_spawn_yaw` / `get_spawn_yaw`), chặn input (`MOUSE_FILTER_STOP`) khi tải và nhả (`MOUSE_FILTER_IGNORE`) khi fade-out/abort, không giữ tham chiếu `PackedScene` trên thành viên, và dọn dẹp tween/overlay ở `_abort_transition()` / `_exit_tree()` / `NOTIFICATION_PREDELETE`.
  - Cập nhật [VisitorSpawner.gd](scripts/hub/VisitorSpawner.gd) hỗ trợ trần theo zone (`apply_zone_cap()` / `zone_cap` trong `sync_from_settings()`), và nâng cấp [DoorPortal.gd](scripts/hub/DoorPortal.gd) hỗ trợ `target_zone_id`, `portal_rejected`, từ chối gọn zone khóa/thiếu không fallback, và ủy quyền cho `HubSceneController.perform_zone_portal_transition()`.
- **Hợp đồng `Marker3D` trong Scene 3D & Gỡ Hardcode Controllers:**
  - Gắn `SpawnPoints` (`Spawn_<id>`) và `VisitorSpots` (`Spot_<nn>`) cùng `target_zone_id` trên `DoorPortal` cho cả 4 scene Hub (`schale_building.tscn`, `schale_office.tscn`, `abydos_academy.tscn`, `crafting_chamber.tscn`) mà không làm dịch tọa độ runtime.
  - Refactor [HubSceneController.gd](scripts/hub/HubSceneController.gd) đọc dữ liệu từ `WorldMapCatalog` (bỏ rẽ nhánh cứng `spots` / `is_abydos` / mở khóa Abydos), giữ `current_zone_id == ""` cho scene tổng hợp chưa đăng ký, hỗ trợ hook `resolve_zone_visitor_ids()`, tự dò `HubStationInteractable`/`DoorPortal`, xử lý `perform_zone_portal_transition()` (kèm xác nhận giới nghiêm 2 lần), `show_portal_notice()`, và chuyển scene đúng zone trong `_on_hub_save_slot_loaded()` khi tải Save khác khu vực.
  - Cập nhật [MainMenuController.gd](scripts/ui/MainMenuController.gd) (`resolve_zone_target_for_save()` dùng `WorldMapCatalog.resolve_zone_or_fallback()`) và [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd) (lọc pin bằng `get_world_map_zones()` và cập nhật động khi danh sách zone thay đổi).
- **Công cụ Đo Hiệu năng Gốc (`ZonePerfBenchmark`), Kiểm thử & Kết quả:**
  - Tạo [ZonePerfBenchmark.gd](scripts/tools/ZonePerfBenchmark.gd) & [tests/bench_zone_baseline.gd](tests/bench_zone_baseline.gd), xuất báo cáo [zone-baseline.md](docs/superpowers/benchmarks/zone-baseline.md) (`LOW` & `MEDIUM` trên `schale_building`, `schale_office`, `abydos_academy` + 3 chu kỳ chuyển cảnh `schale_building -> abydos_academy -> schale_office -> schale_building`: chênh lệch Static RAM vòng 1 `183.66 MB` -> vòng 3 `183.89 MB` đạt **`0.24 MB`** <= `10.0 MB`, `Node Count` ổn định `1087`, `Max Orphan Nodes = 0`, `Post-Free Orphans = 0`).
  - Tạo [tests/test_phase5_zone_framework.gd](tests/test_phase5_zone_framework.gd); toàn bộ **32/32 bộ test headless** (`tests/test_*.gd`) PASS (`EXIT=0`, `0` lỗi) và cả **5 scene chính** (`main_menu.tscn`, `schale_building.tscn`, `schale_office.tscn`, `abydos_academy.tscn`, `combat_arena.tscn`) vượt qua `--quit-after 60` (`EXIT=0`).
- **Bản vá UI PhoneOS & StudentRosterMenu (QA):**
  - Chống phình dọc `PhoneFrame` trên tab `MAP` và `INVENTORY` (`<= 595px`) bằng `clip_contents = true`, `custom_minimum_size = Vector2(200, 0)` cho các `Label` ngoài `ScrollContainer` trong [phone_os.tscn](scenes/ui/phone_os.tscn) & [inventory_crafting_panel.tscn](scenes/ui/panels/inventory_crafting_panel.tscn), đặt `clip_text` cho `MapHint` / `MapDistrictBadgeLabel`, và gọi `_queue_phone_frame_bounds()` (kèm `call_deferred`) trong [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd).
  - Khóa kích thước đồng đều `RosterCard` ở `980×620` trong [student_roster_menu.tscn](scenes/ui/student_roster_menu.tscn) & [StudentRosterUI.gd](scripts/ui/StudentRosterUI.gd) qua `clip_contents`, `HFlowContainer` cho `SkinButtonsBox`, `autowrap_mode = 3` / `clip_text` + `tooltip_text`, và `_queue_roster_card_bounds()`.
  - Chống nhảy con trỏ chuột về tâm màn hình khi chuyển `PhoneOS <-> StudentRosterMenu` bằng cách phát `student_info_requested`, `momotalk_requested`, `terminal_return_requested` trước khi đóng panel cũ; bổ sung assert kích thước `PhoneFrame` / `RosterCard` trong [tests/test_ui_disclaimer_and_chibi.gd](tests/test_ui_disclaimer_and_chibi.gd) (`PASS`, `EXIT=0`).

---

## 23. Phase 5 / Sub-project 2 — Hệ thống Lịch trình Học viên & Lời mời MomoTalk

### Hoàn thành:
- **Dịch vụ Lịch trình Thuần Dữ liệu & Nhất quán Vị trí (`StudentScheduleService`):**
  - Tạo [StudentScheduleService.gd](scripts/hub/StudentScheduleService.gd) (`RefCounted`) xác định duy nhất 1 vị trí (`SCHALE_OFFICE`, `abydos_academy`, hoặc `HOME_CAMPUS:<SCHOOL>`) cho mọi `(student_id, day, time_of_day)` qua 5 lớp ưu tiên: **Lời mời MomoTalk (`ARRIVED` / `EN_ROUTE:SCHALE_OFFICE`) → Sự kiện nhiều ngày → Học sinh thường xuyên (moddable) → Bảng lịch tuần 21 ô ban ngày (`2` học sinh/buổi, `0` ở `NIGHT`) → Trường gốc**.
  - Triển khai thuật toán sinh lịch tuần deterministic từ `schedule_seed + week_index`, đóng băng `weekly_pool_snapshot` tránh xáo trộn khi mở khóa/cài mod giữa tuần, loại trừ mascot (`arona`/`plana`), chống lặp tuần liền kề kèm cơ chế công bằng (chỉ tính đã trực với nhóm `scheduled` thực sự được spawn 3D khi Sensei có mặt tại Văn phòng).
  - Mở rộng [VisitorSpawner.gd](scripts/hub/VisitorSpawner.gd) thêm `apply_schedule_cap()` cắt trần theo thứ tự ưu tiên `invited_arrived > event_locked > frequent > scheduled > home_default` trong khi giữ nguyên `calculate_daily_visitors()` cho tương thích ngược.
- **Mở rộng Mod & Lưu trữ (`ModLoader`, `SaveManager`):**
  - Mở rộng [ModLoader.gd](scripts/core/ModLoader.gd) hỗ trợ thư mục `schedule/*.json` (`frequent_visitors`, `schedule_events`) và cờ `frequent_office_visitor` / `frequent_sessions` trong `students/*.json` (ghi lỗi vào `mod_errors` mà không làm sập rule hợp lệ), cập nhật [ModManagerUI.gd](scripts/ui/ModManagerUI.gd) hiển thị `"%d Lịch trình"`.
  - Bổ sung 12 trường lịch trình & lời mời (`schedule_seed`, `office_met_last_week`, `office_met_current_week`, `office_attended_sessions`, `weekly_pool_snapshot`, `schedule_last_day`, `schedule_last_tod`, `active_schedule_events`, `pending_office_invites`, `daily_invites_used`, `daily_invites_day`, `missed_shift_notes`) cùng `is_deserializing` và fallback an toàn cho Save Phase 4/5A cũ trong [SaveManager.gd](scripts/core/SaveManager.gd).
- **Vòng đời Lời mời 10 Giây, Đổi Ca Theo Buổi & Giao diện `PhoneOS`:**
  - Nâng cấp [HubSceneController.gd](scripts/hub/HubSceneController.gd) tích hợp `StudentScheduleService`, `sync_schedule_clock()`, bộ đếm 10 giây thực `step_invite_timers(delta)` (tạm dừng khi `_is_blocking_modal_open()` hoặc `paused`, lưu `remaining_seconds` qua Save/Load), rút học sinh khỏi trường ngay khi `EN_ROUTE`, hoãn đổi ca khi đang thoại NPC, thông báo HUD tên người hết ca ra về / người mới đến, và gom lời nhắn lỡ ca (`missed_shift_notes`, không spam khi tự ngủ trên Sofa hay giới nghiêm 3AM).
  - Cập nhật [momotalk_contacts_panel.tscn](scenes/ui/panels/momotalk_contacts_panel.tscn) & [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd) hiển thị khung gọn `TodayScheduleLabel` + `DailyInvitesLabel` (`X/2`), nhãn `[VP]` / `[Đang tới]`, nút Mời 4 trạng thái và `refresh_invite_status_ui()` vẫn khóa `PhoneFrame` trong giới hạn `960×580`.
- **Kiểm thử & Xác minh:**
  - Cập nhật [tests/test_phase3b_hub_intimacy.gd](tests/test_phase3b_hub_intimacy.gd), [tests/test_phase5a_world_map_abydos.gd](tests/test_phase5a_world_map_abydos.gd), [tests/test_phase5_zone_framework.gd](tests/test_phase5_zone_framework.gd) theo thiết kế mới và tạo [tests/test_phase5_student_schedule.gd](tests/test_phase5_student_schedule.gd).
  - Toàn bộ **33/33 bộ test headless** (`tests/test_*.gd`) PASS (`EXIT=0`, `OBJECT_ORPHAN_NODE_COUNT == 0`), **5/5 scene chính** (`main_menu.tscn`, `schale_building.tscn`, `schale_office.tscn`, `abydos_academy.tscn`, `combat_arena.tscn`) vượt qua `--quit-after 60` (`EXIT=0`), và [tests/bench_zone_baseline.gd](tests/bench_zone_baseline.gd) đạt `ram_delta = 0.24 MB` (`<= 10.0 MB`), `Node Count` ổn định `921`, `orphans = 0` ([zone-baseline.md](docs/superpowers/benchmarks/zone-baseline.md)).
- **Sửa ngữ cảnh thông báo đổi ca theo Zone & hiển thị `missed_shift_notes`:**
  - Tách thông báo `_execute_shift_refresh()` trong [HubSceneController.gd](scripts/hub/HubSceneController.gd) theo `_is_office_zone_ctx()`: giữ ngữ nghĩa trực/ra về tại Văn phòng Schale, và dùng chiều ngược chính xác tại Quận trường (Abydos) cho người vừa từ Schale trở về trường, người rời trường lên Schale trực ca / tới theo lời mời MomoTalk (`EN_ROUTE`), tránh tính nhầm người bị cắt bởi preset `LOW` (`overflow_queue`) là rời trường.
  - Bổ sung `_schedule_unread_missed_shift_notes()` hoãn hiển thị lời nhắn lỡ ca (`missed_shift_notes`, `6.0s`, `last_missed_shift_notification`) cho tới khi `ZoneTransitionManager.transition_completed` phát xong (không bị che bởi màn hình loading bất đồng bộ); bổ sung kiểm thử góc nhìn Abydos vào [tests/test_phase5_student_schedule.gd](tests/test_phase5_student_schedule.gd) (`33/33` test PASS & `5/5` smoke-test `--quit-after 60` OK).

---

## 24. Phase 5 / Sub-project 3 — Kinh tế Zone, Làm việc (Comfort) & Nhiệm vụ NPC

### Hoàn thành:
- **Dịch vụ Kinh tế, Comfort & Làm việc (`EconomyComfortService`, `SenseiWorkOverlay`, `WorkDeskStation`):**
  - Tạo [EconomyComfortService.gd](scripts/hub/EconomyComfortService.gd) (`RefCounted`, `0` `_process()`): chuẩn hóa hệ số Comfort (`500..2000`, thưởng lương làm việc tới `1.50x`, thưởng Bond EXP hoạt động Hub tới `1.25x`), `award_bond_exp()`, ca làm việc hành chính (`short_shift` / `long_shift`, `0` nguyên liệu), đánh giá chỉ tiêu tuần (`6.0h/tuần`) & phạt thiếu chỉ tiêu (`400 Cr` hoặc trừ hết Credits kèm tối đa `-20 AP` giữ `>= 30 AP`) với `penalty_enforcer` hỗ trợ mod (mặc định `Yuuka`), cùng `DINING_VENUE_RULES` / `resolve_dining_venue_bonus()` cho `shiba_ramen` và `trinity_sweets_cafe`.
  - Tạo [sensei_work_overlay.tscn](scenes/ui/sensei_work_overlay.tscn) & [SenseiWorkOverlay.gd](scripts/ui/SenseiWorkOverlay.gd) kèm trạm `WorkDeskStation` (`SENSEI_WORK`) đặt gọn trên `SenseiDesk` trong [HubSceneController.gd](scripts/hub/HubSceneController.gd) (xác nhận giới nghiêm 2 lần `03:00 AM`, gọi `evaluate_weekly_work_quota()` khi đồng bộ lịch, hiển thị `pending_weekly_penalty_notice` sau khi chuyển cảnh và gộp thông báo phạt tuần với thông báo ngủ/giới nghiêm).
  - Nối `award_bond_exp()` đồng nhất trên [IntimacyManager.gd](scripts/intimacy/IntimacyManager.gd) (`external_bond_award`), [StudentInteractionOverlay.gd](scripts/ui/StudentInteractionOverlay.gd) (`HUB_TALK`, `HUB_GIFT`, `HUB_FOOD_OFFICE`, `HUB_HEADPAT`), [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd) (`HUB_MOMOTALK`), và [CombatArenaController.gd](scripts/combat/CombatArenaController.gd) (`COMBAT_CLEAR`).
- **Cửa hàng Độc quyền Zone & Dining Venue Affinity:**
  - Bổ sung 5 vật tư/quà zone mới trong [StudentCatalogService.gd](scripts/hub/StudentCatalogService.gd) (`abydos_spice_pack`, `millennium_microchip`, `trinity_black_tea`, `trinity_sweets_box`, `gehenna_hot_spice`), chuẩn hóa catalog cửa hàng trong [HubCatalogService.gd](scripts/hub/HubCatalogService.gd) (`shop_ids`, `exclusive_school`, `shop_prices`, `_SHOP_META`, `get_shop_catalog_for_shop()`, `get_shop_meta()`) và metadata preview trong [WorldMapCatalog.gd](scripts/hub/WorldMapCatalog.gd).
  - Nâng cấp [SupplyShopOverlay.gd](scripts/ui/SupplyShopOverlay.gd) (`shop_id`, nhãn `[Độc quyền]`) và [ramen_shop_overlay.tscn](scenes/ui/ramen_shop_overlay.tscn) / [RamenShopOverlay.gd](scripts/ui/RamenShopOverlay.gd) (đọc catalog `"shiba_ramen"`, hiển thị toàn bộ học sinh kèm gợi ý Abydos `★ Hợp gu quán này`, thưởng thêm `+15` Bond EXP và `+4%` ATK/HP Dining Buff khi hợp gu quán).
- **Hệ thống Nhiệm vụ Khu vực (`ZoneQuestService`, NPC UI & PhoneOS) + Mod / Save:**
  - Tạo [ZoneQuestService.gd](scripts/hub/ZoneQuestService.gd) (`RefCounted`) với 3 quest built-in (`schale_angel24_restock`, `abydos_shiba_supplies`, `abydos_weekly_patrol`), vòng reset `DAILY`/`WEEKLY`/`ONCE` và 5 loại mục tiêu (`DELIVER_ITEM`, `COLLECT_PICKUP`, `CLEAR_DUNGEON`, `COOK_DISH`, `TALK_TO_NPC`) gắn vào [DailyPickupItem.gd](scripts/hub/DailyPickupItem.gd), [CookingStation.gd](scripts/minigames/CookingStation.gd), [CombatArenaController.gd](scripts/combat/CombatArenaController.gd), [ClerkInteractionOverlay.gd](scripts/ui/ClerkInteractionOverlay.gd) & [clerk_interaction_overlay.tscn](scenes/ui/clerk_interaction_overlay.tscn) ([Angel24ClerkNPC.gd](scripts/hub/Angel24ClerkNPC.gd), [ShibaClerkNPC.gd](scripts/hub/ShibaClerkNPC.gd)), [StudentInteractionOverlay.gd](scripts/ui/StudentInteractionOverlay.gd) & [student_interaction_overlay.tscn](scenes/ui/student_interaction_overlay.tscn), và danh mục "5. Nhiệm vụ Khu vực (Hub)" trong [mission_terminal_panel.tscn](scenes/ui/panels/mission_terminal_panel.tscn) + [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd).
  - Mở rộng [ModLoader.gd](scripts/core/ModLoader.gd) & [ModManagerUI.gd](scripts/ui/ModManagerUI.gd) (`economy/*.json`, `shops/*.json`, `quests/*.json`, `penalty_enforcer` trong `schedule/*.json`) và 6 trường lưu trữ mới trong [SaveManager.gd](scripts/core/SaveManager.gd) (tương thích Save Ngày 8+ cũ không phạt hồi tố).
- **Kiểm thử & Xác minh:**
  - Cập nhật `office_comfort_score = 500` cho baseline Phần 3 của [tests/test_phase3b_hub_intimacy.gd](tests/test_phase3b_hub_intimacy.gd) và tạo bộ kiểm thử mới [tests/test_phase5_economy_comfort_quests.gd](tests/test_phase5_economy_comfort_quests.gd).
  - Toàn bộ **34/34 bộ test headless** (`tests/test_*.gd`) PASS (`EXIT=0`, `OBJECT_ORPHAN_NODE_COUNT == 0`), **5/5 scene chính** (`main_menu.tscn`, `schale_building.tscn`, `schale_office.tscn`, `abydos_academy.tscn`, `combat_arena.tscn`) vượt qua `--quit-after 60` (`EXIT=0`), và [tests/bench_zone_baseline.gd](tests/bench_zone_baseline.gd) đạt `ram_delta = 0.23 MB` (`<= 10.0 MB`), `Node Count` ổn định `909`, `orphans = 0` ([zone-baseline.md](docs/superpowers/benchmarks/zone-baseline.md)).

---

## 25. Phase 5 / Sub-project 4 — Mở rộng Gehenna / Millennium / Trinity, Tùy biến UI Shop, Cân bằng & Kiểm chứng Hiệu năng

### Hoàn thành:
- **Mở khóa & Xây dựng 3 Quận Mới (`millennium_tower`, `trinity_campus`, `gehenna_district`):**
  - Mở khóa 3 quận trong [WorldMapCatalog.gd](scripts/hub/WorldMapCatalog.gd) (`max_active_students_cap = 5`, `default_comfort_fallback = 900`, `unlock_students_on_visit`, `spawn_points`, `shop_ids`, `exclusive_item_ids`, `daily_pickup_ids`).
  - Dựng 3 scene greybox tuân thủ hợp đồng Zone: [millennium_tower.tscn](scenes/hub/zones/millennium_tower.tscn), [trinity_campus.tscn](scenes/hub/zones/trinity_campus.tscn), [gehenna_district.tscn](scenes/hub/zones/gehenna_district.tscn) với `SpawnPoints`, `VisitorSpots` (5 điểm), `FloorVisibilityZone`, `DailyPickupItem`, `BUS_STOP`, `DISTRICT_TASKBOARD`, `RestSofa`, và [DistrictClerkNPC.gd](scripts/hub/DistrictClerkNPC.gd).
  - Bổ sung `@export var payload_id` cho [HubStationInteractable.gd](scripts/hub/HubStationInteractable.gd), `last_clerk_mode` / `last_shop_or_venue_id` trong [ClerkInteractionOverlay.gd](scripts/ui/ClerkInteractionOverlay.gd), và `_connected_clerks` + `DISTRICT_TASKBOARD`/`DISTRICT_SHOP`/`DISTRICT_DINING` trong [HubSceneController.gd](scripts/hub/HubSceneController.gd).
- **4 Học sinh Đại diện Mới (`yuuka`, `kazusa`, `hina`, `haruna`), Lịch trình & 3 Nhiệm vụ Quận:**
  - Cập nhật [ModelAssetLoader.gd](scripts/core/ModelAssetLoader.gd) (`STUDENT_SKIN_GLB_MAP`) và [StudentCatalogService.gd](scripts/hub/StudentCatalogService.gd) (`BUILTIN_STUDENT_IDS` tăng lên 12 học sinh trong khi giữ nguyên `SCHALE_INITIAL_VISITOR_IDS = 6`).
  - Cập nhật [StudentScheduleService.gd](scripts/hub/StudentScheduleService.gd): tự gắn `yuuka` làm khách thường xuyên (`MORNING`/`AFTERNOON`) sau khi mở khóa, hỗ trợ mod `schedule/*.json` tắt (`enabled: false`) hoặc ghi đè buổi (`sessions` -> `override_sessions`) trong [ModLoader.gd](scripts/core/ModLoader.gd).
  - Bổ sung 3 quest built-in (`millennium_lab_parts`, `trinity_sweet_delivery`, `gehenna_gourmet_patrol`) vào [ZoneQuestService.gd](scripts/hub/ZoneQuestService.gd) và cập nhật gợi ý nhiệm vụ trong [PhoneOSManager.gd](scripts/ui/PhoneOSManager.gd).
- **Tùy biến UI Shop (`ShopUIThemeApplier`) & Tổng quát hóa `RamenShopOverlay`:**
  - Tạo [ShopUIThemeApplier.gd](scripts/ui/ShopUIThemeApplier.gd) (`reset_to_defaults()` + `apply_shop_theme()`, hỗ trợ `ui_theme` JSON, `Theme` `.tres`, `banner_texture_path`, xử lý độ tương phản nền tối/sáng, `0` orphan nodes) và nối `ui_theme` + alias parsing trong [ModLoader.gd](scripts/core/ModLoader.gd) và [HubCatalogService.gd](scripts/hub/HubCatalogService.gd) (`normalize_shop_id()`, `normalize_venue_id()`, `get_shop_meta()`, `get_dining_venue_config()`).
  - Nâng cấp [supply_shop_overlay.tscn](scenes/ui/supply_shop_overlay.tscn), [SupplyShopOverlay.gd](scripts/ui/SupplyShopOverlay.gd), [ramen_shop_overlay.tscn](scenes/ui/ramen_shop_overlay.tscn), và [RamenShopOverlay.gd](scripts/ui/RamenShopOverlay.gd) (`open_venue()`, bổ sung `gehenna_gourmet_stall` vào [EconomyComfortService.gd](scripts/hub/EconomyComfortService.gd), dùng chung giới hạn `+15 AP`/ngày qua `claimed_daily_ramen_ap_day`).
- **Cân bằng Kinh tế, Thẻ Roguelike & 4 Striker Mới trong Combat:**
  - Tăng lương làm việc bàn Sensei trong [EconomyComfortService.gd](scripts/hub/EconomyComfortService.gd) (`short_shift = 700 Cr`, `long_shift = 1500 Cr`), bổ sung `reward_items` cho 7 phó bản + 4 Striker vào [SortieDispatchService.gd](scripts/combat/SortieDispatchService.gd) và giữ mọi nhiệm vụ có tỷ lệ `Cr/AP` thấp hơn làm việc hành chính.
  - Chuẩn hóa `UNLOCKABLE_CARD_DEFINITIONS`, giải mã toàn bộ thẻ Bond Quest, ưu tiên rút thẻ chưa chọn trong `roll_cards()` và kẹp trần `BUFF_CAPS` trong [RoguelikeCardManager.gd](scripts/combat/RoguelikeCardManager.gd) + [DamageResolver.gd](scripts/combat/DamageResolver.gd); nối toàn bộ hiệu ứng (`MAX_HP`, `COST_RATE`, `DEF_UP`, `MOVE_SPEED`, `PENETRATION`, `AOE_DMG`, `HEAL_POWER`, `HEAL_ON_KILL`), hạ thưởng hạ địch về `10 Cr/địch` thắng (`5 Cr/địch` thua), trao `reward_items`, và thêm 4 Striker mới cùng EX-skill (`Q.E.D. Barrier`, `Sweet Finale`, `Ishbóshet`, `Piercing Gourmet`) trong [CombatArenaController.gd](scripts/combat/CombatArenaController.gd).
- **Kiểm thử & Benchmark 6 Zone:**
  - Cập nhật 4 test bị tác động ([tests/test_phase5_economy_comfort_quests.gd](tests/test_phase5_economy_comfort_quests.gd), [tests/test_phase5a_world_map_abydos.gd](tests/test_phase5a_world_map_abydos.gd), [tests/test_phase5_zone_framework.gd](tests/test_phase5_zone_framework.gd), [tests/test_phase5_student_schedule.gd](tests/test_phase5_student_schedule.gd)) và tạo bộ kiểm thử [tests/test_phase5_districts_balance_perf.gd](tests/test_phase5_districts_balance_perf.gd).
  - Toàn bộ **35/35 bộ test headless** (`tests/test_*.gd`) PASS (`SUMMARY total=35 failed=0`), **8/8 scene chính** (`main_menu.tscn`, `schale_building.tscn`, `schale_office.tscn`, `abydos_academy.tscn`, `millennium_tower.tscn`, `trinity_campus.tscn`, `gehenna_district.tscn`, `combat_arena.tscn`) vượt qua `--quit-after 60` (`SMOKE total=8 failed=0`), và benchmark 6 zone trên [ZonePerfBenchmark.gd](scripts/tools/ZonePerfBenchmark.gd) / [tests/bench_zone_baseline.gd](tests/bench_zone_baseline.gd) đạt `TIME_PROCESS` trung bình `7.575–8.839 ms` (`<= 16.0 ms`), chênh lệch Static RAM vòng 1 → vòng 3 (`250.09 MB` → `250.56 MB`) là **`0.47 MB`** (`<= 15.0 MB`), `Node Count` ổn định `994`, `Max Orphan Nodes == 0` ([zone-baseline.md](docs/superpowers/benchmarks/zone-baseline.md)).

---

## 26. Post-Phase 5 — Bước 1B–1F & Polish: Shader Lab Môi trường Stylized (Cỏ, Nước, Dưới nước, Bầu trời Đêm, `time_of_day` & God Rays)

### Hoàn thành (chỉ phạm vi Shader Lab / tái sử dụng — `0` scene Hub/Combat sản xuất bị thay đổi):
- **Global Uniforms & Nền tảng 3-Tier (Bước 1B):**
  - Đăng ký 4 `[shader_globals]` trong [project.godot](project.godot) (`global_shadow_color`, `global_fog_color`, `global_warm_light_color`, `global_wind_strength`), nối qua [HubLightingController.gd](scripts/hub/HubLightingController.gd) (kèm mốc `"DAWN"` và khóa gió `0.0` ở `LOW`), và bảo vệ [CelShadingApplier.gd](scripts/core/CelShadingApplier.gd) bỏ qua `ShaderMaterial` hoặc nhóm `"skip_cel_applier"` ([test_totk_shader_pipeline.gd](tests/test_totk_shader_pipeline.gd), [PreviewAssetScanner.gd](scripts/tools/PreviewAssetScanner.gd)).
  - Tạo [StylizedGrassField.gd](scripts/hub/StylizedGrassField.gd), [stylized_grass.gdshader](shaders/stylized_grass.gdshader), [stylized_ground.gdshader](shaders/stylized_ground.gdshader), [stylized_sand.gdshader](shaders/stylized_sand.gdshader), [stylized_water.gdshader](shaders/stylized_water.gdshader) (Uber-Stylized-Water rút gọn ~5–7 `texture()`/pixel, `20×20` lưới sóng Gerstner dịu) và [stylized_water_low.gdshader](shaders/stylized_water_low.gdshader) (sạch `0` `hint_depth_texture` / `hint_screen_texture` / `planar_reflection_tex` / `cloud_shadow_tex`).
- **Đồng cỏ Anime Painterly, Streaming Chunk LOD & Bóng Mây (Bước 1C–1D):**
  - Nâng cấp [stylized_grass.gdshader](shaders/stylized_grass.gdshader) / [stylized_ground.gdshader](shaders/stylized_ground.gdshader) với `painterly_field_tex`, đường mòn `path_mask_tex`, normal ngẩng `Vector3.UP`, view-space blade widening (`COLOR.rg`), và `cloud_shadow_tex` đánh giá trong `light()` (`LIGHT_COLOR / PI`).
  - Tạo [ChunkedFoliageField.gd](scripts/hub/ChunkedFoliageField.gd) hỗ trợ Object Pool `MultiMeshInstance3D` (không `queue_free()` khi stream), 3 mức LOD (`MEADOW_GRASS` & `RICE_FIELD`), giữ nguyên tiền tố vị trí khi nâng LOD (`use_custom_data = true` trước `instance_count`).
- **Mặt nước Phản chiếu, Dưới nước Ban ngày, Bầu trời Đêm & `time_of_day` 0–1 (Bước 1E–1F):**
  - Tạo [UnderwaterVolume.gd](scripts/hub/UnderwaterVolume.gd), [underwater_overlay.gdshader](shaders/underwater_overlay.gdshader), [underwater_post.gdshader](shaders/underwater_post.gdshader) (Reverse-Z Beer-Lambert full-screen `QuadMesh`), [underwater_kelp.gdshader](shaders/underwater_kelp.gdshader), [underwater_godray.gdshader](shaders/underwater_godray.gdshader) (`fog_disabled`, smooth `ALPHA`), [StylizedLightFixture.gd](scripts/hub/StylizedLightFixture.gd), [stylized_light_halo.gdshader](shaders/stylized_light_halo.gdshader), và [stylized_sky.gdshader](shaders/stylized_sky.gdshader) (`shader_type sky;` với sao 3D, đĩa trăng `#7F9CD6`, mây domain-warped FBM khử vệt lưới).
  - Nâng cấp [ShaderPreviewStage.gd](scripts/tools/ShaderPreviewStage.gd) với `PlanarReflection` `SubViewport` `320×180` (tách visual layers `1|2|4|8`), bến gỗ `PondLanternDock` + đèn `#FFA640`, đốm phù du `BioluminescentPlanktonParticles` (`GPUParticles3D` `12/32/60`), thanh trượt `time_of_day_value` (`0..1`), tắt `dof_blur_far_enabled` trong chế độ `NATURE`, và hạ god rays/caustics ban đêm `<= 6%`.
- **Polish Hậu Bước 1F (God Rays uốn sóng & Chống Pop-in Cỏ Gần Camera):**
  - Nâng cấp `ray_quad` (`2.1×3.2`, chia lưới `2×8`), `ray_phase`/`scroll_speed` lệch pha trong [UnderwaterVolume.gd](scripts/hub/UnderwaterVolume.gd) cùng `void vertex()` uốn sóng + giao thoa vệt sáng ngược chiều trong [underwater_godray.gdshader](shaders/underwater_godray.gdshader).
  - Siết khoảng `sprout_scale` trong [stylized_grass.gdshader](shaders/stylized_grass.gdshader), chuyển `_select_lod_for_dist()` & sort sang `_chunk_edge_dist_sq()`, giới hạn tối đa `1` chunk `LOD0` mỗi frame khi `edge_dist_sq > 256.0`, đồng bộ bán kính `MEDIUM`/`HIGH` và tinh chỉnh silhouette `LOD1` trong [ChunkedFoliageField.gd](scripts/hub/ChunkedFoliageField.gd).
- **Kiểm thử & Xác minh:**
  - Biên dịch toàn bộ shader qua `tests/compile_shaders.gd`: `Compiled 18 shaders`, `COMPILE_EXIT=0`, `0` `SHADER ERROR`.
  - Mở rộng [tests/test_stylized_grass_water_lab.gd](tests/test_stylized_grass_water_lab.gd); toàn bộ **37/37 bộ test headless** (`tests/test_*.gd`) PASS (`TESTS total=37 failed=0`), **8/8 scene chính** (`shader_preview_stage.tscn`, 5 khu Hub, `combat_arena.tscn`, `main_menu.tscn`) vượt qua `--quit-after 60` (`SMOKE total=8 failed=0`), và `BENCH_ORPHANS=0` (`OBJECT_ORPHAN_NODE_COUNT == 0`).
