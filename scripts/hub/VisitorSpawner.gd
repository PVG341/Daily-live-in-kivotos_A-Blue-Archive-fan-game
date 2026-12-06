# scripts/hub/VisitorSpawner.gd
class_name VisitorSpawner
extends RefCounted

const COMFORT_PER_VISITOR: int = 250
const BONUS_GIFT_PER_OVERFLOW: float = 0.15

## Hard cap on simultaneously spawned 3D student NPCs to protect framerate on low-end PCs.
var max_active_students: int = 5

## Syncs max_active_students from SettingsManager and optional per-zone cap.
func sync_from_settings(settings_manager: Object, zone_cap: int = 0) -> void:
	if settings_manager != null and typeof(settings_manager) == TYPE_OBJECT and is_instance_valid(settings_manager) and "max_active_students" in settings_manager:
		max_active_students = maxi(1, int(settings_manager.max_active_students))
	apply_zone_cap(zone_cap)

func apply_zone_cap(zone_cap: int) -> void:
	if zone_cap > 0:
		max_active_students = maxi(1, mini(max_active_students, zone_cap))

## Splits desired daily visitors into FPS-capped active_spawns, overflow_queue, and bonus_gift_multiplier.
func calculate_daily_visitors(
	unlocked_students: Array[String],
	comfort_score: int,
	day_offset: int = 0,
	priority_students: Array[String] = []
) -> Dictionary:
	var active_spawns: Array[String] = []
	var overflow_queue: Array[String] = []

	if unlocked_students.is_empty():
		return {
			"active_spawns": active_spawns,
			"overflow_queue": overflow_queue,
			"bonus_gift_multiplier": 1.0,
		}

	var count: int = unlocked_students.size()
	var start_idx: int = posmod(day_offset, count) if day_offset != 0 else 0
	var desired_count: int = clampi(
		1 + int(maxi(0, comfort_score) / COMFORT_PER_VISITOR),
		1,
		count
	)
	var cap: int = maxi(1, max_active_students)
	var active_count: int = mini(desired_count, cap)

	for pid in priority_students:
		var clean_pid: String = str(pid)
		if unlocked_students.has(clean_pid) and not active_spawns.has(clean_pid) and active_spawns.size() < cap:
			active_spawns.append(clean_pid)

	var total_desired_seen: int = active_spawns.size()
	for i in range(count):
		var student_id: String = unlocked_students[(start_idx + i) % count]
		if active_spawns.has(student_id):
			continue
		if active_spawns.size() < active_count:
			active_spawns.append(student_id)
			total_desired_seen += 1
		elif total_desired_seen < desired_count:
			overflow_queue.append(student_id)
			total_desired_seen += 1
		else:
			break

	var bonus_gift_multiplier: float = 1.0 + float(overflow_queue.size()) * BONUS_GIFT_PER_OVERFLOW
	return {
		"active_spawns": active_spawns,
		"overflow_queue": overflow_queue,
		"bonus_gift_multiplier": bonus_gift_multiplier,
	}

## Schedule-driven priority capping: invited_arrived > event_locked > frequent > scheduled > home_default.
func apply_schedule_cap(zone_students: Dictionary) -> Dictionary:
	var cap: int = maxi(1, max_active_students)
	var active_spawns: Array[String] = []
	var overflow_queue: Array[String] = []
	var seen: Dictionary = {}

	var ordered_buckets: Array[String] = [
		"invited_arrived",
		"event_locked",
		"frequent",
		"scheduled",
		"home_default",
		"all_present",
	]
	for bucket_key in ordered_buckets:
		var arr_var: Variant = zone_students.get(bucket_key, [])
		if not (arr_var is Array):
			continue
		for raw_sid in (arr_var as Array):
			var sid: String = str(raw_sid).strip_edges().to_lower()
			if sid.is_empty() or seen.has(sid):
				continue
			seen[sid] = true
			if active_spawns.size() < cap:
				active_spawns.append(sid)
			else:
				overflow_queue.append(sid)

	return {
		"active_spawns": active_spawns,
		"overflow_queue": overflow_queue,
		"bonus_gift_multiplier": 1.0,
	}
