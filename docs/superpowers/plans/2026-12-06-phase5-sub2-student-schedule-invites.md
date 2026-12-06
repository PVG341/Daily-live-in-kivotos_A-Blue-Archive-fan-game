# Phase 5 / Sub-project 2 — Student Schedule & MomoTalk Invites Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans or superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a pure-data student scheduling & single-location presence system (`StudentScheduleService` + `ModLoader` `schedule/*.json` + `SaveManager` persistence), replace Comfort-based visitor scaling with a 2-slot daytime rotation schedule, enforce a 2/day MomoTalk invite limit with a real 10-second hub countdown (pausing cleanly when modals/game pause), swap 3D shifts live on session transitions with HUD departure/arrival notices, and show today's schedule & invite status in `PhoneOS` (`CONTACTS`).

**Architecture:** `StudentScheduleService` (`RefCounted`) computes each student's unique location across `(day, time_of_day)` from `schedule_seed + week_index` (avoiding repeat shifts across consecutive weeks with absent-Sensei fairness) and layers 5 deterministic priority levels: MomoTalk invites (`ARRIVED` / `EN_ROUTE:SCHALE_OFFICE`) > multi-day events > frequent office visitors (moddable) > 21-slot weekly daytime office schedule > default school campus. `SaveManager` stores all 12 schedule/invite fields across Save/Load cleanly without inflating the save with 21-slot arrays. `HubSceneController` ticks `remaining_seconds` only while actively in Hub (`not _is_blocking_modal_open()` and unpaused) and handles shift swaps & missed-shift notes.

**Tech Stack:** Godot `4.7.2-stable`, GDScript 2.0, Jolt Physics 3D, PowerShell headless test runner.

**Spec:** `docs/superpowers/specs/2026-12-05-phase5-sub2-student-schedule-invites-design.md`

## Global Constraints & Pitfalls

- Godot 4.7 headless cache: in standalone `tests/*.gd`, do NOT use newly added `class_name StudentScheduleService` as a static type annotation; preload the script and type variables as `Variant` or `RefCounted`. Never use `:=` on `Dictionary.get()` or Variant returns.
- Variant safety (`lessons.md`): always check `typeof(x) == TYPE_OBJECT and is_instance_valid(x) and x is TargetType` before `is` on potentially freed Objects/Nodes.
- UI safety: use `CONNECT_DEFERRED` on dynamic buttons, keep `PhoneFrame <= (985, 595)` and `ContactsPanel` min width `<= 940`, clear dynamic boxes via `remove_child(ch); ch.free()`, and finish every suite with `OBJECT_ORPHAN_NODE_COUNT == 0`.
- Keep `VisitorSpawner.calculate_daily_visitors()` intact for `tests/test_office_and_crafting.gd`; add `apply_schedule_cap()`.
- Preserve excluded/private untracked files (`HANDOFF.md`, `docs/superpowers/specs/*.md`, `scenes/ui/student_interaction_overlay_test.tscn`, `shaders/ui_dialogue_top_blur.gdshader*`).

---

### Task 1: Extend `ModLoader.gd` & `ModManagerUI.gd` for Schedule Mods (`schedule/*.json`)

**Files:**
- Modify: `scripts/core/ModLoader.gd`
- Modify: `scripts/ui/ModManagerUI.gd`

**Interfaces:**
- Produces in `ModLoader.gd`: `"schedule"` in `RESERVED_ROOT_SUBDIRS`, `loaded_schedule_rules: Array[Dictionary]`, `get_loaded_schedule_rules() -> Array[Dictionary]`, `frequent_office_visitor` & `frequent_sessions` in `loaded_student_extras`, zero coupling to `StudentScheduleService`/`WorldMapCatalog`.
- Produces in `ModManagerUI.gd`: `"%d Lịch trình"` summary tag in mod cards when `schedule_rules` is non-empty.

- [x] **Step 1:** Add `"schedule"` to `RESERVED_ROOT_SUBDIRS`, `loaded_schedule_rules`, `get_loaded_schedule_rules()`, and update `_has_mod_contents()` & `_extract_student_extras()` in `scripts/core/ModLoader.gd`.
- [x] **Step 2:** Parse and validate `mods/<mod>/schedule/*.json` (`frequent_visitors` & `schedule_events`) in `_load_single_mod()`, logging malformed files or invalid entries into `mod_errors` without crashing valid rules.
- [x] **Step 3:** Update `scripts/ui/ModManagerUI.gd` to show `"%d Lịch trình"` when `schedule_rules` is non-empty.
- [x] **Step 4:** Verify `tests/test_mod_loader.gd` and `tests/test_phase4_framework_modding.gd` PASS.

---

### Task 2: Add Schedule & Invite Persistence to `SaveManager.gd`

**Files:**
- Modify: `scripts/core/SaveManager.gd`

**Interfaces:**
- Produces 12 persistent fields: `schedule_seed`, `office_met_last_week`, `office_met_current_week`, `office_attended_sessions`, `weekly_pool_snapshot`, `schedule_last_day`, `schedule_last_tod`, `active_schedule_events`, `pending_office_invites`, `daily_invites_used`, `daily_invites_day`, `missed_shift_notes`, plus `is_deserializing: bool`.
- Produces helpers: `get_remaining_daily_invites`, `record_daily_invite_used`, `add_pending_office_invite`, `prune_expired_office_invites`, `rollover_met_week_if_needed`, `record_office_met_students`, `record_office_session_attended`, `was_office_session_attended`, `add_missed_shift_note`, `consume_unread_missed_shift_notes`, `add_schedule_event`, `clear_schedule_events`.

- [x] **Step 1:** Add constants, `is_deserializing`, the 12 fields, helper methods, full serialization/deserialization (with Phase 4/5A legacy save fallbacks), and `reset_to_new_game()` randomization in `scripts/core/SaveManager.gd`.
- [x] **Step 2:** Verify `tests/test_save_load.gd` PASS.

---

### Task 3: Create `StudentScheduleService.gd` & Add `VisitorSpawner.apply_schedule_cap()`

**Files:**
- Create: `scripts/hub/StudentScheduleService.gd`
- Modify: `scripts/hub/VisitorSpawner.gd`

**Interfaces:**
- Produces in `StudentScheduleService.gd`: `get_student_location()`, `get_zone_students()`, `get_day_office_schedule()`, `get_weekly_base_table()`, `get_student_home_location()`, `can_invite_student()`, `submit_office_invite()`.
- Produces in `VisitorSpawner.gd`: `apply_schedule_cap(zone_students: Dictionary) -> Dictionary` enforcing `invited_arrived > event_locked > frequent > scheduled > home_default`.

- [x] **Step 1:** Implement `scripts/hub/StudentScheduleService.gd` (deterministic seed mixing, `weekly_pool_snapshot` freeze without mutating on future-week peeks, Group A/B anti-repeat & absent-Sensei fairness, all-daytime frequent exclusion, 5-layer single-location evaluation, mascot `arona`/`plana` exclusion, and invite validation/submission).
- [x] **Step 2:** Add `apply_schedule_cap()` to `scripts/hub/VisitorSpawner.gd` while keeping `calculate_daily_visitors()` unchanged.
- [x] **Step 3:** Verify `tests/test_office_and_crafting.gd` PASS.

---

### Task 4: Integrate Schedule, 10s Countdown, Shift Swaps & Missed Notes in `HubSceneController.gd`

**Files:**
- Modify: `scripts/hub/HubSceneController.gd`

**Interfaces:**
- Produces: `invite_arrival_delay_override`, `last_shift_notification`, `resolve_zone_visitor_ids()` backed by `StudentScheduleService`, `sync_schedule_clock()`, `step_invite_timers(delta)`, deferred shift swap when dialogue overlays are open, HUD departure/arrival notices, and unread `missed_shift_notes` digest.

- [x] **Step 1:** Wire `StudentScheduleService` into `resolve_zone_visitor_ids()` and `refresh_office_visitors()` (recording `office_attended_sessions` and `scheduled ∩ active_spawns` met students, removing Comfort overflow gift rewards, updating `PhoneOS` true office presence).
- [x] **Step 2:** Implement `sync_schedule_clock()`, `step_invite_timers(delta)`, `_execute_shift_refresh()`, `_show_unread_missed_shift_notes()`, rest-sofa voluntary-sleep suppression, `is_deserializing` guard, and deferred overlay-close flush.

---

### Task 5: Update `momotalk_contacts_panel.tscn` & `PhoneOSManager.gd`

**Files:**
- Modify: `scenes/ui/panels/momotalk_contacts_panel.tscn`
- Modify: `scripts/ui/PhoneOSManager.gd`

**Interfaces:**
- Produces in `momotalk_contacts_panel.tscn`: `ScheduleSummaryBar` (`TodayScheduleLabel`, `DailyInvitesLabel`) sized within locked `PhoneFrame (960×580)` bounds.
- Produces in `PhoneOSManager.gd`: live today's schedule banner, remaining invites (`X/2`), 4-state `InviteOfficeButton`, `[Đang tới]` badge in contacts list, `refresh_invite_status_ui()`, and validation in `request_invite_student()`.

- [x] **Step 1:** Add `ScheduleSummaryBar` (`TodayScheduleLabel` + `DailyInvitesLabel`) and clip settings to `scenes/ui/panels/momotalk_contacts_panel.tscn`.
- [x] **Step 2:** Update `scripts/ui/PhoneOSManager.gd` (`_build_contacts_ui`, `_refresh_contacts_panel`, `refresh_invite_status_ui`, `request_invite_student`) while calling `_queue_phone_frame_bounds()`.

---

### Task 6: Update Affected Tests, Write `tests/test_phase5_student_schedule.gd`, Full Verification & Push

**Files:**
- Modify: `tests/test_phase3b_hub_intimacy.gd`
- Modify: `tests/test_phase5a_world_map_abydos.gd`
- Modify: `tests/test_phase5_zone_framework.gd`
- Create: `tests/test_phase5_student_schedule.gd`
- Modify: `PROGRESS.md`

- [x] **Step 1:** Update affected schedule/comfort assertions in `tests/test_phase3b_hub_intimacy.gd`, `tests/test_phase5a_world_map_abydos.gd`, and `tests/test_phase5_zone_framework.gd` per Spec §7 while keeping 100% of interaction, close-up, MomoTalk, Roster, zone contract, and portal assertions intact.
- [x] **Step 2:** Write `tests/test_phase5_student_schedule.gd` covering all 6 Spec §7 test scenarios, `OBJECT_ORPHAN_NODE_COUNT == 0`, and full Autoload restoration.
- [x] **Step 3:** Run `tests/test_phase5_student_schedule.gd` + targeted suites, then run ALL `tests/test_*.gd` (33/33 PASS), 5-scene `--quit-after 60` smoke checks (`EXIT=0`), and `tests/bench_zone_baseline.gd`.
- [x] **Step 4:** Append Section 23 to `PROGRESS.md`, check all `- [x] **Step` boxes in this plan, commit explicitly (excluding private untracked files), and push to `origin/feat/phase5-zone-framework`.
