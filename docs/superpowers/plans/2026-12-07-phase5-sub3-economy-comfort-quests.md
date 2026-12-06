# Phase 5 / Sub-project 3: Kinh tế Zone, Làm việc (Comfort) & Nhiệm vụ NPC — Implementation Plan

* **Date:** 2026-12-07
* **Spec:** `docs/superpowers/specs/2026-12-06-phase5-sub3-economy-comfort-quests-design.md`
* **Branch:** `feat/phase5-zone-framework`

## Tasks Checklist

- [x] **Task 1 — `ModLoader.gd` & `ModManagerUI.gd` (`economy`, `shops`, `quests`):**
  - Add `"economy"`, `"shops"`, `"quests"` to `RESERVED_ROOT_SUBDIRS` and `_has_mod_contents()`.
  - Add `loaded_economy_overrides`, `loaded_shops`, `loaded_quests`, getters, JSON validation & `mod_errors`, `QUEST_ID_OVERRIDE` conflict tracking, plus `"penalty_enforcer"` inside `schedule/*.json`.
  - Keep zero reverse coupling from `ModLoader.gd` to gameplay services.
  - Display Shop / Quest / Economy counts in `ModManagerUI.gd`.

- [x] **Task 2 — `SaveManager.gd` Persistence & Legacy Save Compatibility:**
  - Add 6 persistent fields: `weekly_work_hours`, `weekly_work_week`, `last_weekly_penalty_week`, `pending_weekly_penalty_notice`, `active_zone_quests`, `completed_zone_quests`.
  - Add `consume_pending_weekly_penalty_notice()`.
  - Wire `serialize_game_state()`, `deserialize_game_state()` (legacy Day 8+ safe without retroactive weekly penalty), and `reset_to_new_game()`.

- [x] **Task 3 — `StudentCatalogService.gd` Items & `EconomyComfortService.gd` (`RefCounted`):**
  - Add 5 zone-exclusive items (`abydos_spice_pack`, `millennium_microchip`, `trinity_black_tea`, `trinity_sweets_box`, `gehenna_hot_spice`) to `StudentCatalogService._ITEM_CATALOG`.
  - Create `scripts/hub/EconomyComfortService.gd` with capped Comfort multipliers (`500..2000`, Work `1.50x`, Bond `1.25x`), `award_bond_exp()`, Sensei Desk `WORK_SHIFTS` (`short_shift`, `long_shift`) & `perform_work_shift()`, `evaluate_weekly_work_quota()` & moddable `penalty_enforcer`, and `DINING_VENUE_RULES` / `resolve_dining_venue_bonus()`.

- [x] **Task 4 — Zone-Exclusive Shops (`HubCatalogService.gd`, `WorldMapCatalog.gd`, `SupplyShopOverlay.gd`, `RamenShopOverlay.gd` + `.tscn`):**
  - Add `shop_ids`, `exclusive_school`, `shop_prices`, `_SHOP_META`, `get_shop_catalog_for_shop()`, `get_shop_meta()`, mod shop merging while preserving `get_shop_catalog()` returning `"angel24"`.
  - Update `WorldMapCatalog.gd` zone metadata with preview shop & exclusive item lists.
  - Upgrade `SupplyShopOverlay.gd` to support `shop_id` and `[Độc quyền]` badges.
  - Upgrade `RamenShopOverlay` + `.tscn` (`HFlowContainer`, read `"shiba_ramen"` catalog, list all students sorted by `shiba_ramen` affinity with `★ Hợp gu quán này`, apply `resolve_dining_venue_bonus()` + `award_bond_exp(..., "HUB_DINING_VENUE")`).

- [x] **Task 5 — `ZoneQuestService.gd` (`RefCounted`):**
  - Implement 3 built-in quests (`schale_angel24_restock`, `abydos_shiba_supplies`, `abydos_weekly_patrol`), `DAILY` / `WEEKLY` / `ONCE` reset cycle, `DELIVER_ITEM` / `COLLECT_PICKUP` / `CLEAR_DUNGEON` / `COOK_DISH` / `TALK_TO_NPC`, mod `quests/*.json` merging, accept/abandon/record_event/turn_in.

- [x] **Task 6 — `SenseiWorkOverlay`, `WorkDeskStation` & Gameplay Wiring:**
  - Create `scenes/ui/sensei_work_overlay.tscn` & `scripts/ui/SenseiWorkOverlay.gd` with 2-click 03:00 AM curfew guard.
  - Update `IntimacyManager.gd` (`external_bond_award`), `StudentInteractionOverlay.gd` + `.tscn`, `ClerkInteractionOverlay.gd` + `.tscn`, `Angel24ClerkNPC.gd`, `ShibaClerkNPC.gd`.
  - Update `mission_terminal_panel.tscn` & `PhoneOSManager.gd` (Hub Zone Quests panel & `HUB_MOMOTALK` routing, preserving `PhoneFrame <= (985, 595)`).
  - Hook `DailyPickupItem.gd`, `CookingStation.gd`, `CombatArenaController.gd` (`COMBAT_CLEAR` + `CLEAR_DUNGEON`).
  - Place non-overlapping `WorkDeskStation` on `SenseiDesk` and wire `SenseiWorkOverlay`, `evaluate_weekly_work_quota()`, penalty notices, and `zone_quest_updated` in `HubSceneController.gd`.

- [x] **Task 7 — Tests, Full Verification, Docs, Commit & Push:**
  - Adjust `tests/test_phase3b_hub_intimacy.gd` (`office_comfort_score = 500` before Section 3 base Bond EXP assertions).
  - Create `tests/test_phase5_economy_comfort_quests.gd` covering all 6 Spec §7 verification criteria + `OBJECT_ORPHAN_NODE_COUNT == 0`.
  - Run all **34/34** headless test suites, **5/5** scene `--quit-after 60` smoke checks, and `bench_zone_baseline.gd`.
  - Update `PROGRESS.md` Section 24, commit Sub-project 3 files (excluding the 7 protected untracked files), and push to `origin/feat/phase5-zone-framework`.
