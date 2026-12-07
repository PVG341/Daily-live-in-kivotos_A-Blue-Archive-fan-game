# tests/bench_zone_baseline.gd
extends SceneTree

const BenchmarkScript := preload("res://scripts/tools/ZonePerfBenchmark.gd")
const REPORT_PATH := "res://docs/superpowers/benchmarks/zone-baseline.md"

var _ran: bool = false

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_benchmark()
	return false

func _run_benchmark() -> void:
	var settings_mgr: Node = root.get_node_or_null("SettingsManager")
	var save_mgr: Node = root.get_node_or_null("SaveManager")
	var dcm: Node = root.get_node_or_null("DayCycleManager")
	var ztm: Node = root.get_node_or_null("ZoneTransitionManager")
	if settings_mgr == null or save_mgr == null or dcm == null or ztm == null:
		printerr("FAIL: Required autoloads missing for ZonePerfBenchmark")
		quit(1)
		return

	var orig_settings: Dictionary = settings_mgr.call(&"to_dict") as Dictionary
	var orig_zone: String = str(save_mgr.get(&"current_zone")) if &"current_zone" in save_mgr else "schale_building"
	var orig_comfort: int = int(save_mgr.get(&"office_comfort_score")) if &"office_comfort_score" in save_mgr else 500
	var orig_sync: bool = bool(ztm.get(&"force_sync_transition")) if &"force_sync_transition" in ztm else true

	save_mgr.call(&"reset_to_new_game")
	dcm.call(&"reset_cycle")
	save_mgr.set(&"office_comfort_score", 2000)

	var bench: Variant = BenchmarkScript.new()
	var sample_frames: int = 60
	var warmup_frames: int = 15

	var samples: Array[Dictionary] = []
	for zid in ["schale_building", "schale_office", "abydos_academy", "millennium_tower", "trinity_campus", "gehenna_district"]:
		for preset in ["LOW", "MEDIUM"]:
			var res: Dictionary = await bench.sample_zone(self, zid, preset, warmup_frames, sample_frames)
			samples.append(res)

	var cycle_zones: Array[String] = [
		"schale_building",
		"abydos_academy",
		"millennium_tower",
		"trinity_campus",
		"gehenna_district",
		"schale_building",
	]
	var cycle_res: Dictionary = await bench.run_transition_leak_cycles(self, cycle_zones, 3)

	# Restore autoloads cleanly
	settings_mgr.call(&"from_dict", orig_settings)
	save_mgr.call(&"reset_to_new_game")
	save_mgr.set(&"current_zone", orig_zone)
	save_mgr.set(&"office_comfort_score", orig_comfort)
	dcm.call(&"reset_cycle")
	if &"force_sync_transition" in ztm:
		ztm.set(&"force_sync_transition", orig_sync)

	var report_md: String = bench.format_markdown_report(samples, cycle_res, {
		"display_mode": DisplayServer.get_name(),
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"cycle_label": "schale_building -> abydos_academy -> millennium_tower -> trinity_campus -> gehenna_district -> schale_building",
	})

	var report_dir: String = REPORT_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(report_dir):
		DirAccess.make_dir_recursive_absolute(report_dir)
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if f == null:
		printerr("FAIL: Could not write benchmark report to %s" % REPORT_PATH)
		quit(1)
		return
	f.store_string(report_md)
	f.close()

	await process_frame
	await process_frame
	var final_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ram_delta: float = float(cycle_res.get("ram_delta_c1_to_c3_mb", 999.0))
	var max_orphans: int = int(cycle_res.get("max_orphans", 999))

	var all_samples_ok: bool = true
	for s in samples:
		if not bool(s.get("ok", false)) or int(s.get("post_free_orphans", 1)) != 0 or float(s.get("process_ms_avg", 999.0)) > BenchmarkScript.MAX_PROCESS_MS_BUDGET:
			all_samples_ok = false
			break

	if not all_samples_ok or max_orphans != 0 or final_orphans != 0 or ram_delta > BenchmarkScript.MAX_CYCLE_RAM_DELTA_MB:
		printerr("FAIL: Benchmark threshold violated (samples_ok=%s, max_orphans=%d, final_orphans=%d, ram_delta=%.2f MB)" % [
			str(all_samples_ok), max_orphans, final_orphans, ram_delta
		])
		quit(1)
		return

	print("PASS: bench_zone_baseline (ram_delta=%.2f MB, orphans=0, zones=6, report=%s)" % [ram_delta, REPORT_PATH])
	quit(0)
