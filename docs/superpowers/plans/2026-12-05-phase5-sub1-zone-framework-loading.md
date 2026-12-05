# Phase 5 / Sub-project 1 — Data-Driven Zone Framework, Async Loading & Baseline Profiler Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans or superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transform Kivotos zones into a purely data-driven framework (`WorldMapCatalog` + `ModLoader` `zones/*.json` + scene `Marker3D` contracts), upgrade `ZoneTransitionManager` to non-blocking `ResourceLoader.load_threaded_request()`, support zone-aware `DoorPortal`, and add a headless/graphical baseline performance profiler for iGPU/8GB RAM targets.

**Architecture:** Each Hub zone remains an independent `.tscn` scene with normalized `SpawnPoints` and `VisitorSpots` (`Marker3D`) nodes. `WorldMapCatalog` merges built-in zone schemas with mod `zones/*.json` entries from `ModLoader` (without reverse coupling), while `HubSceneController`, `MainMenuController`, `DoorPortal`, and `PhoneOSManager` consume zone definitions purely by data. `ZoneTransitionManager` manages threaded loading, progress updates, input locking, error recovery, and `0` orphan cleanup.

**Tech Stack:** Godot `4.7.2-stable`, GDScript 2.0, Jolt Physics 3D, PowerShell headless test runner.

**Spec:** `docs/superpowers/specs/2026-12-04-phase5-sub1-zone-framework-loading-design.md`

## Global Constraints

- Engine: Godot `4.7.2-stable` (Forward+ / Compatibility fallback, Jolt Physics 3D); Windows iGPU + 8GB RAM target ($\ge 30\text{--}45$ FPS at `LOW` preset, `TIME_PROCESS <= 16.0 ms`, static RAM delta $\le 10\text{ MB}$ across 3 zone transition cycles).
- Variant safety (`lessons.md` §3): Always write `typeof(x) == TYPE_OBJECT and is_instance_valid(x) and x is TargetType` before using `is` on any `Variant` that may hold a freed `Object`/`Node`.
- UI dynamic signals & teardown (`lessons.md` / `PROGRESS.md` §17): Connect dynamic buttons with `CONNECT_DEFERRED`; remove container children with `remove_child(ch); ch.free()`.
- Zero leaks: All tests and benchmarks must finish with `Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0` and restore mutated Autoload state (`SaveManager`, `DayCycleManager`, `SettingsManager`, `ZoneTransitionManager`, `ModLoader`).
- Git hygiene: Never commit `mods/`, `saves/`, `*.glb`, `*.pck`, `.test_tmp/`, or private test files (`scenes/ui/student_interaction_overlay_test.tscn`, `shaders/ui_dialogue_top_blur.gdshader*`, `HANDOFF.md`). Always stage files explicitly by path.
- Keep all 31 existing headless tests PASS (`0` `SCRIPT ERROR`, `0` `Parse Error`, `0` `Object is locked`) and all 5 main scenes passing `--quit-after 60`.

## Review Focus

- **Missing/Disabled Mod Zone on Save Load:** If a save file stores `current_zone = "mod_zone_x"` and the mod was later disabled or its `scene_path` is missing on disk, `MainMenuController` and `HubSceneController._on_hub_save_slot_loaded` must fall back safely to `schale_building` (`was_fallback = true`) rather than freezing or loading a broken scene.
- **Locked/Missing Zone on `DoorPortal`:** A `DoorPortal` with `target_zone_id` pointing to a locked or non-existent zone must reject the transition cleanly (`portal_rejected` + HUD notice, staying in place) and must NOT fall back to `schale_building`.
- **Double-Click / Concurrent Async Transitions:** Calling `ZoneTransitionManager.transition_to()` while `is_transitioning == true` must be ignored (`return false`), and `loading_screen.tscn` must block input (`MOUSE_FILTER_STOP`) during load while unlocking (`MOUSE_FILTER_IGNORE`) on fade-out or error abort (`_abort_transition`).
- **Orphan / `PackedScene` Reference Retention:** `ZoneTransitionManager` must NOT store loaded `PackedScene` in member variables after `change_scene_to_packed()`, and must kill active tweens and free overlays on `_exit_tree()` / `NOTIFICATION_PREDELETE`.
- **Synthetic Test Scenes Without `scene_file_path`:** `HubSceneController` instantiated in unit tests without `scene_file_path` or matching legacy markers must return `current_zone_id == ""` (not silently assume `"schale_building"` or overwrite `SaveManager.current_zone`).

---

### Task 1: Extend `ModLoader.gd` (`zones/*.json`) & `WorldMapCatalog.gd` (Unified Data Schema)

**Files:**
- Modify: `scripts/core/ModLoader.gd`
- Modify: `scripts/ui/ModManagerUI.gd`
- Modify: `scripts/hub/WorldMapCatalog.gd`
- Test: `tests/test_phase5_zone_framework.gd` (created in Task 6, validated together)

**Interfaces:**
- Produces in `ModLoader.gd`: `loaded_zones: Dictionary`, `get_loaded_zones() -> Dictionary`, conflict type `"ZONE_ID_OVERRIDE"`, `zones` directory scan in `scan_and_load_mods()`.
- Produces in `WorldMapCatalog.gd`:
  - `get_all_zones(mod_loader_override: Node = null) -> Array[Dictionary]`
  - `get_world_map_zones(mod_loader_override: Node = null) -> Array[Dictionary]`
  - `get_unlocked_zones(mod_loader_override: Node = null) -> Array[Dictionary]`
  - `get_zone_def(zone_id: String, mod_loader_override: Node = null) -> Dictionary`
  - `get_zone_id_for_scene(scene_path: String, mod_loader_override: Node = null) -> String`
  - `get_district_for_zone(zone_id: String, mod_loader_override: Node = null) -> String`
  - `get_spawn_points_for_zone(zone_id: String, mod_loader_override: Node = null) -> Array[Dictionary]`
  - `get_default_spawn_for_zone(zone_id: String, mod_loader_override: Node = null) -> String`
  - `get_travel_hours(from_zone_id: String, to_zone_id: String, mod_loader_override: Node = null) -> float`
  - `get_effective_student_cap(zone_id_or_def: Variant, settings_manager: Object = null, mod_loader_override: Node = null) -> int`
  - `resolve_zone_or_fallback(zone_id: String, mod_loader_override: Node = null) -> Dictionary`

- [x] **Step 1:** Add `"zones"` to `RESERVED_ROOT_SUBDIRS`, add `loaded_zones`, `_zone_owners`, `get_loaded_zones()`, and `_parse_and_validate_zone_dict()` in `scripts/core/ModLoader.gd` (without requiring `scene_path` at parse time, recording syntax/type errors in `mod_errors` and duplicates as `"ZONE_ID_OVERRIDE"` in `mod_conflicts`, and keeping zero coupling to `WorldMapCatalog`).
- [x] **Step 2:** Update `scripts/ui/ModManagerUI.gd` `_rebuild_mod_list_ui()` to display `"%d Khu vực"` summary when `zones` array is non-empty.
- [x] **Step 3:** Expand `scripts/hub/WorldMapCatalog.gd` `ZONE_CATALOG` with full schema fields, register `crafting_chamber` (`SUB_ZONE`, `show_on_world_map: false`, `parent_zone_id: "schale_office"`), merge `ModLoader.get_loaded_zones()` (shallow override for existing IDs, defaults + missing-scene lock for new mod zones), and add `get_world_map_zones`, `get_effective_student_cap`, `resolve_zone_or_fallback`.
- [x] **Step 4:** Verify `tests/test_mod_loader.gd`, `tests/test_phase4_framework_modding.gd`, and `tests/test_phase5a_world_map_abydos.gd` remain PASS.

---

### Task 2: Upgrade `ZoneTransitionManager.gd` (Async Threaded Loading, Spawn Yaw & Safe Abort)

**Files:**
- Modify: `scripts/hub/ZoneTransitionManager.gd`
- Test: `tests/test_interactables.gd`, `tests/test_phase5_zone_framework.gd`

**Interfaces:**
- Produces: `enum TransitionState { IDLE, LOADING_ASYNC, SWAPPING, FADING_OUT }`, `transition_state: TransitionState`, `is_transitioning: bool`, `force_sync_transition: bool`, `async_fade_hold: float`, `async_fade_duration: float`, `signal transition_progress(target_scene_path: String, progress_ratio: float)`, `signal transition_failed(target_scene_path: String, reason: String)`, `register_spawn_transform(id: String, position: Vector3, yaw: float = 0.0) -> void`, `has_spawn_yaw(id: String) -> bool`, `get_spawn_yaw(id: String) -> float`.

- [x] **Step 1:** Add `TransitionState`, signals, `is_transitioning`, `force_sync_transition` (initialized from `DisplayServer.get_name() == "headless"`), and spawn yaw registry in `scripts/hub/ZoneTransitionManager.gd`.
- [x] **Step 2:** Update `transition_to()` with re-entrancy guard, `ResourceLoader.exists()` validation, sync branch (`force_sync_transition == true`), and async branch (`ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)` + `loading_screen.tscn` `MOUSE_FILTER_STOP`).
- [x] **Step 3:** Implement `_process(delta)` polling `ResourceLoader.load_threaded_get_status()`, smooth progress bar + `transition_progress`, `change_scene_to_packed()` without retaining `PackedScene` on `self`, fade-out (`MOUSE_FILTER_IGNORE` + tween cleanup), `_abort_transition(reason)`, and `_exit_tree()` / `NOTIFICATION_PREDELETE` teardown.
- [x] **Step 4:** Run `tests/test_interactables.gd` to confirm synchronous compatibility.

---

### Task 3: Upgrade `VisitorSpawner.gd` (Zone Cap) & `DoorPortal.gd` (`target_zone_id`)

**Files:**
- Modify: `scripts/hub/VisitorSpawner.gd`
- Modify: `scripts/hub/DoorPortal.gd`

**Interfaces:**
- Produces in `VisitorSpawner.gd`: `sync_from_settings(settings_manager: Object, zone_cap: int = 0) -> void`, `apply_zone_cap(zone_cap: int) -> void`.
- Produces in `DoorPortal.gd`: `signal portal_rejected(reason: String, target_zone_id: String)`, `@export var target_zone_id: String = ""`, `@export var travel_hours_override: float = -1.0`, `var hub_controller: Node = null`, `var mod_loader: Node = null`, `activate_portal(mod_loader_override: Node = null) -> bool` (keeping `func interact() -> void:` override compatible with `InteractableBase`).

- [x] **Step 1:** Add optional `zone_cap` to `VisitorSpawner.gd` (`mini(settings_cap, zone_cap)` when `zone_cap > 0`, clamped `>= 1`).
- [x] **Step 2:** Extend `DoorPortal.gd` to support `target_zone_id` (querying `WorldMapCatalog.get_zone_def()`, rejecting locked/missing zones without fallback, delegating to `HubSceneController.perform_zone_portal_transition()` when present or `ZoneTransitionManager` when standalone) while keeping `target_scene_path` backwards compatibility.
- [x] **Step 3:** Run `tests/test_interactables.gd` and `tests/test_office_and_crafting.gd`.

---

### Task 4: Scene `Marker3D` Contracts & De-hardcode Controllers

**Files:**
- Modify: `scenes/hub/zones/schale_building.tscn`
- Modify: `scenes/hub/zones/schale_office.tscn`
- Modify: `scenes/hub/zones/abydos_academy.tscn`
- Modify: `scenes/hub/zones/crafting_chamber.tscn`
- Modify: `scripts/hub/HubSceneController.gd`
- Modify: `scripts/ui/MainMenuController.gd`
- Modify: `scripts/ui/PhoneOSManager.gd`

**Interfaces:**
- Produces in `.tscn` zones: `SpawnPoints` (`Spawn_<id>` `Marker3D` children), `VisitorSpots` (`Spot_<nn>` `Marker3D` children preserving existing runtime positions/yaws), `DoorPortal.target_zone_id`.
- Produces in `HubSceneController.gd`: `@export var zone_id_override: String = ""`, `resolve_zone_visitor_ids(zone_def: Dictionary, current_day: int, time_of_day: String, save_mgr: Node, mod_loader: Node) -> Array[String]`, `perform_zone_portal_transition(target_zone_id: String, spawn_point_id: String = "", travel_hours_override: float = -1.0, mod_loader_override: Node = null) -> bool`, `show_portal_notice(message: String) -> void`.
- Produces in `MainMenuController.gd`: `resolve_zone_target_for_save(zone_id: String) -> Dictionary`.

- [x] **Step 1:** Add `SpawnPoints` and `VisitorSpots` `Marker3D` nodes (and `target_zone_id` on `DoorPortal`s) to `schale_building.tscn`, `schale_office.tscn`, `abydos_academy.tscn`, and `crafting_chamber.tscn` matching existing exact positions.
- [x] **Step 2:** Refactor `HubSceneController.gd` to read `_zone_def` from `WorldMapCatalog` (no hardcoded `is_abydos` / `spots = [...]` branches), apply `SpawnPoints` transform + yaw, read `VisitorSpots` + `max_active_students_cap` + `resolve_zone_visitor_ids()` hook, auto-discover `HubStationInteractable` / `DoorPortal` nodes, handle `bgm_track`, handle cross-zone save loads in `_on_hub_save_slot_loaded()`, and handle `perform_zone_portal_transition()` with curfew guard.
- [x] **Step 3:** Refactor `MainMenuController.gd` to resolve saved zones via `WorldMapCatalog.resolve_zone_or_fallback()`.
- [x] **Step 4:** Update `PhoneOSManager.gd` to pass `mod_loader` into `WorldMapCatalog`, filter Map pins via `get_world_map_zones()`, and rebuild pins cleanly when the visible zone list changes.
- [x] **Step 5:** Run `tests/test_hub_scene_flow.gd`, `tests/test_phase3b_hub_intimacy.gd`, `tests/test_phase4_framework_modding.gd`, and `tests/test_phase5a_world_map_abydos.gd`.

---

### Task 5: Baseline Performance Profiler & Report

**Files:**
- Create: `scripts/tools/ZonePerfBenchmark.gd`
- Create: `tests/bench_zone_baseline.gd`
- Create (output artifact): `docs/superpowers/benchmarks/zone-baseline.md`

**Interfaces:**
- Produces in `ZonePerfBenchmark.gd`:
  - `sample_zone(tree: SceneTree, zone_id: String, preset_name: String, warmup_frames: int = 8, sample_frames: int = 60) -> Dictionary`
  - `run_transition_leak_cycles(tree: SceneTree, cycle_zone_ids: Array[String], cycles: int = 3) -> Dictionary`
  - `format_markdown_report(samples: Array[Dictionary], cycle_report: Dictionary, metadata: Dictionary) -> String`

- [x] **Step 1:** Implement `scripts/tools/ZonePerfBenchmark.gd` (`sample_zone`, `run_transition_leak_cycles`, `format_markdown_report`).
- [x] **Step 2:** Implement `tests/bench_zone_baseline.gd` runner benchmarking `schale_building`, `schale_office`, `abydos_academy` at `LOW` and `MEDIUM` + 3-cycle transition leak check (`schale_building -> abydos_academy -> schale_office -> schale_building`), restoring Autoloads, asserting `max_orphans == 0` and `ram_delta_c1_to_c3_mb <= 10.0`, and writing `docs/superpowers/benchmarks/zone-baseline.md`.
- [x] **Step 3:** Run `godot --headless --path . -s res://tests/bench_zone_baseline.gd` and inspect `docs/superpowers/benchmarks/zone-baseline.md`.

---

### Task 6: Comprehensive Test Suite (`tests/test_phase5_zone_framework.gd`), Full Verification & Documentation

**Files:**
- Create: `tests/test_phase5_zone_framework.gd`
- Modify: `PROGRESS.md`

- [x] **Step 1:** Write `tests/test_phase5_zone_framework.gd` testing all Spec Section 7 criteria + all 5 Review Focus edge cases, asserting `OBJECT_ORPHAN_NODE_COUNT == 0` and restoring all Autoloads.
- [x] **Step 2:** Run `tests/test_phase5_zone_framework.gd`, then run ALL `tests/test_*.gd` (32/32 PASS), all 5 scene `--quit-after 60` smoke checks (`EXIT=0`, `0` real errors), and `tests/bench_zone_baseline.gd`.
- [x] **Step 3:** Update `PROGRESS.md` with Section 22 summarizing Sub-project 1 & baseline profiler metrics.
- [x] **Step 4:** Explicitly stage and commit Sub-project 1 files (excluding `student_interaction_overlay_test.tscn`, `ui_dialogue_top_blur.gdshader*`, and `HANDOFF.md`) and push to `origin/feat/phase5-zone-framework`.
