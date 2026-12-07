# scripts/tools/ZonePerfBenchmark.gd
class_name ZonePerfBenchmark
extends RefCounted

const WorldMapCatalogScript := preload("res://scripts/hub/WorldMapCatalog.gd")

const MAX_PROCESS_MS_BUDGET: float = 16.0
const TARGET_PROCESS_MS_GOOD: float = 8.0
const MAX_CYCLE_RAM_DELTA_MB: float = 15.0

func sample_zone(
	tree: SceneTree,
	zone_id: String,
	preset_name: String,
	warmup_frames: int = 15,
	sample_frames: int = 60
) -> Dictionary:
	var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(zone_id)
	if zdef.is_empty():
		return {"ok": false, "zone_id": zone_id, "preset": preset_name, "error": "UNKNOWN_ZONE"}
	var scene_path: String = str(zdef.get("scene_path", "")).strip_edges()
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return {"ok": false, "zone_id": zone_id, "preset": preset_name, "error": "MISSING_SCENE"}

	var settings_mgr: Node = tree.root.get_node_or_null("SettingsManager")
	if settings_mgr != null and settings_mgr.has_method(&"apply_graphics_preset"):
		settings_mgr.call(&"apply_graphics_preset", preset_name)

	var packed := load(scene_path) as PackedScene
	if packed == null:
		return {"ok": false, "zone_id": zone_id, "preset": preset_name, "error": "PACKED_LOAD_FAILED"}
	var inst := packed.instantiate()
	if inst == null:
		return {"ok": false, "zone_id": zone_id, "preset": preset_name, "error": "INSTANTIATE_FAILED"}

	tree.root.add_child(inst)
	for _w in range(maxi(1, warmup_frames)):
		await tree.process_frame

	var proc_sum_ms: float = 0.0
	var proc_peak_ms: float = 0.0
	var dt_sum_ms: float = 0.0
	var fps_sum: float = 0.0
	var draw_sum: float = 0.0
	var prim_sum: float = 0.0
	var n_samples: int = maxi(1, sample_frames)
	var is_headless: bool = (DisplayServer.get_name() == "headless")

	for _s in range(n_samples):
		var t0_usec: int = Time.get_ticks_usec()
		await tree.process_frame
		var wall_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
		var raw_proc_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		# In headless mode (no VSync wait), wall_ms accurately captures steady-state per-frame CPU work without stale 1s load spikes.
		var proc_ms: float = wall_ms if (is_headless or raw_proc_ms > maxf(50.0, wall_ms * 8.0)) else raw_proc_ms
		var fps: float = Performance.get_monitor(Performance.TIME_FPS)
		var draws: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims: float = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		proc_sum_ms += proc_ms
		proc_peak_ms = maxf(proc_peak_ms, proc_ms)
		dt_sum_ms += wall_ms
		fps_sum += fps
		draw_sum += draws
		prim_sum += prims

	var static_mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	var node_count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var spawned_count: int = 0
	if inst.has_method(&"get_spawned_visitors"):
		var sv: Variant = inst.call(&"get_spawned_visitors")
		if sv is Array:
			spawned_count = (sv as Array).size()

	var zone_cap: int = int(zdef.get("max_active_students_cap", 0))
	var effective_cap: int = WorldMapCatalogScript.get_effective_student_cap(zdef, settings_mgr)

	if inst.get_parent() != null:
		inst.get_parent().remove_child(inst)
	inst.free()
	await tree.process_frame
	await tree.process_frame

	var post_free_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	return {
		"ok": true,
		"zone_id": zone_id,
		"title": str(zdef.get("title", zone_id)),
		"preset": preset_name,
		"zone_cap": zone_cap,
		"effective_cap": effective_cap,
		"spawned_visitors": spawned_count,
		"process_ms_avg": proc_sum_ms / float(n_samples),
		"process_ms_peak": proc_peak_ms,
		"frame_dt_ms_avg": dt_sum_ms / float(n_samples),
		"fps_avg": fps_sum / float(n_samples),
		"static_mem_mb": static_mem_mb,
		"node_count": node_count,
		"draw_calls_avg": draw_sum / float(n_samples),
		"primitives_avg": prim_sum / float(n_samples),
		"post_free_orphans": post_free_orphans,
	}

func run_transition_leak_cycles(
	tree: SceneTree,
	cycle_zone_ids: Array[String],
	cycles: int = 3
) -> Dictionary:
	var ztm: Node = tree.root.get_node_or_null("ZoneTransitionManager")
	if ztm == null or not ztm.has_method(&"transition_to"):
		return {"ok": false, "error": "NO_ZTM"}

	var orig_sync: bool = bool(ztm.get(&"force_sync_transition")) if &"force_sync_transition" in ztm else true
	if &"force_sync_transition" in ztm:
		ztm.set(&"force_sync_transition", true)

	var cycle_rows: Array[Dictionary] = []
	var max_orphans: int = 0
	var start_mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)

	for c in range(maxi(1, cycles)):
		for zid in cycle_zone_ids:
			var zdef: Dictionary = WorldMapCatalogScript.get_zone_def(zid)
			var sp: String = str(zdef.get("scene_path", "")).strip_edges()
			var def_spawn: String = str(zdef.get("default_spawn_id", "default"))
			if sp.is_empty():
				continue
			ztm.call(&"transition_to", sp, def_spawn, str(zdef.get("title", "")))
			await tree.process_frame
			await tree.process_frame
			var cur_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
			max_orphans = maxi(max_orphans, cur_orphans)
		var end_mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
		var end_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var end_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		max_orphans = maxi(max_orphans, end_orphans)
		cycle_rows.append({
			"cycle": c + 1,
			"static_mem_mb": end_mem_mb,
			"node_count": end_nodes,
			"orphan_count": end_orphans,
		})

	if tree.current_scene != null and is_instance_valid(tree.current_scene):
		tree.unload_current_scene()
	await tree.process_frame
	await tree.process_frame

	if &"force_sync_transition" in ztm:
		ztm.set(&"force_sync_transition", orig_sync)
	if ztm.has_method(&"clear_spawn_points"):
		ztm.call(&"clear_spawn_points")
	if &"pending_spawn_point_id" in ztm:
		ztm.set(&"pending_spawn_point_id", "")
	if &"current_scene_path" in ztm:
		ztm.set(&"current_scene_path", "")

	var final_mem_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / (1024.0 * 1024.0)
	var final_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	max_orphans = maxi(max_orphans, final_orphans)

	var c1_mem: float = float(cycle_rows[0]["static_mem_mb"]) if not cycle_rows.is_empty() else start_mem_mb
	var c_last_mem: float = float(cycle_rows[cycle_rows.size() - 1]["static_mem_mb"]) if not cycle_rows.is_empty() else final_mem_mb
	return {
		"ok": true,
		"cycles": cycle_rows,
		"start_mem_mb": start_mem_mb,
		"final_mem_mb": final_mem_mb,
		"ram_delta_c1_to_c3_mb": c_last_mem - c1_mem,
		"max_orphans": max_orphans,
		"final_orphans": final_orphans,
	}

func format_markdown_report(
	samples: Array[Dictionary],
	cycle_report: Dictionary,
	metadata: Dictionary = {}
) -> String:
	var lines: PackedStringArray = [
		"# Báo cáo Đo Hiệu năng Gốc Hub Zones (Baseline Profiler)",
		"",
		"* **Ngày đo:** %s" % str(metadata.get("timestamp", Time.get_datetime_string_from_system(false, true))),
		"* **Chế độ chạy:** %s" % str(metadata.get("display_mode", DisplayServer.get_name())),
		"* **Engine:** Godot %s" % Engine.get_version_info().get("string", "4.7.2"),
		"* **Ngân sách mục tiêu (Spec §5.5):** `TIME_PROCESS <= %.1f ms` (tốt `<= %.1f ms`), `Orphan Nodes == 0`, chênh lệch Static RAM vòng 1 → vòng 3 `<= %.1f MB`." % [MAX_PROCESS_MS_BUDGET, TARGET_PROCESS_MS_GOOD, MAX_CYCLE_RAM_DELTA_MB],
		"",
		"## 1. Số đo từng Zone theo Preset (`LOW` & `MEDIUM`)",
		"",
		"| Zone | Preset | Cap (Zone / Eff) | Visitors | `TIME_PROCESS` Avg (ms) | `TIME_PROCESS` Peak (ms) | FPS Avg | Static RAM (MB) | Nodes | Draw Calls | Primitives | Post-Free Orphans |",
		"|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
	]

	for s in samples:
		if not bool(s.get("ok", false)):
			lines.append("| `%s` | %s | — | — | ERROR: %s | — | — | — | — | — | — | — |" % [
				str(s.get("zone_id", "?")),
				str(s.get("preset", "?")),
				str(s.get("error", "UNKNOWN")),
			])
			continue
		lines.append("| `%s` | `%s` | %d / %d | %d | %.3f | %.3f | %.1f | %.2f | %d | %.1f | %.0f | %d |" % [
			str(s.get("zone_id", "")),
			str(s.get("preset", "")),
			int(s.get("zone_cap", 0)),
			int(s.get("effective_cap", 0)),
			int(s.get("spawned_visitors", 0)),
			float(s.get("process_ms_avg", 0.0)),
			float(s.get("process_ms_peak", 0.0)),
			float(s.get("fps_avg", 0.0)),
			float(s.get("static_mem_mb", 0.0)),
			int(s.get("node_count", 0)),
			float(s.get("draw_calls_avg", 0.0)),
			float(s.get("primitives_avg", 0.0)),
			int(s.get("post_free_orphans", 0)),
		])

	var cycle_label: String = str(metadata.get("cycle_label", cycle_report.get("route", "schale_building → abydos_academy → schale_office → schale_building")))
	lines.append("")
	lines.append("## 2. Chu kỳ Chuyển cảnh Lặp lại (`%s` × 3)" % cycle_label)
	lines.append("")
	if not bool(cycle_report.get("ok", false)):
		lines.append("* **Lỗi:** %s" % str(cycle_report.get("error", "UNKNOWN")))
	else:
		lines.append("* **Static RAM trước chu kỳ:** `%.2f MB`" % float(cycle_report.get("start_mem_mb", 0.0)))
		lines.append("* **Static RAM sau khi dọn scene cuối:** `%.2f MB`" % float(cycle_report.get("final_mem_mb", 0.0)))
		lines.append("* **Chênh lệch Static RAM (Cuối vòng 1 → Cuối vòng 3):** `%.2f MB` (ngưỡng `<= %.1f MB`)" % [
			float(cycle_report.get("ram_delta_c1_to_c3_mb", 0.0)),
			MAX_CYCLE_RAM_DELTA_MB,
		])
		lines.append("* **Max Orphan Nodes toàn chu kỳ:** `%d` (bắt buộc `== 0`)" % int(cycle_report.get("max_orphans", -1)))
		lines.append("")
		lines.append("| Vòng | Static RAM Cuối vòng (MB) | Node Count | Orphan Nodes |")
		lines.append("|---:|---:|---:|---:|")
		var crows: Variant = cycle_report.get("cycles", [])
		if crows is Array:
			for cr in (crows as Array):
				if cr is Dictionary:
					lines.append("| %d | %.2f | %d | %d |" % [
						int(cr.get("cycle", 0)),
						float(cr.get("static_mem_mb", 0.0)),
						int(cr.get("node_count", 0)),
						int(cr.get("orphan_count", 0)),
					])

	lines.append("")
	lines.append("## 3. Ghi chú Môi trường Đo")
	lines.append("")
	lines.append("* Ở chế độ `--headless`, GPU không rasterize nên `Draw Calls` và `Primitives` bằng `0`; chạy `godot -s tests/bench_zone_baseline.gd` trên máy có cửa sổ đồ họa để bổ sung số đo GPU/FPS thực địa.")
	lines.append("* Trần học sinh mỗi zone đã chuẩn hóa trong `WorldMapCatalog`: `schale_building = 8`, `schale_office = 6`, `abydos_academy = 5`, `millennium_tower = 5`, `trinity_campus = 5`, `gehenna_district = 5`, kết hợp `mini(SettingsManager.max_active_students, zone_cap)`.")
	lines.append("")
	return "\n".join(lines)
