# scripts/core/ModLoader.gd
extends Node

signal mods_scanned(mod_count: int, conflict_count: int)

const PLACEHOLDER_NORMAL_MODEL: String = "res://assets/placeholders/placeholder_normal.glb"
const PLACEHOLDER_CHIBI_MODEL: String = "res://assets/placeholders/placeholder_chibi.glb"
const DEFAULT_MOD_SETTINGS_PATH: String = "user://mod_settings.json"

const ROLE_MAP: Dictionary = {
	"TANKER": StudentData.CombatRole.TANKER,
	"DAMAGE_DEALER": StudentData.CombatRole.DAMAGE_DEALER,
	"HEALER": StudentData.CombatRole.HEALER,
	"BUFFER": StudentData.CombatRole.BUFFER,
}

const SLOT_MAP: Dictionary = {
	"STRIKER": StudentData.SquadSlot.STRIKER,
	"SPECIAL": StudentData.SquadSlot.SPECIAL,
}

const RESERVED_ROOT_SUBDIRS: Array[String] = [
	"students",
	"packages",
	"furniture",
	"zones",
	"schedule",
	"economy",
	"shops",
	"quests",
	"models",
	"skins",
	"audio",
]

const VALID_SCHEDULE_SESSIONS: Array[String] = ["MORNING", "AFTERNOON", "EVENING", "NIGHT"]
const DEFAULT_FREQUENT_SESSIONS: Array[String] = ["MORNING", "AFTERNOON", "EVENING"]
const VALID_QUEST_REPEATABLES: Array[String] = ["DAILY", "WEEKLY", "ONCE"]
const VALID_QUEST_OBJECTIVES: Array[String] = [
	"DELIVER_ITEM",
	"COLLECT_PICKUP",
	"CLEAR_DUNGEON",
	"COOK_DISH",
	"TALK_TO_NPC",
]

var mod_root_dir: String = ""
var settings_path: String = DEFAULT_MOD_SETTINGS_PATH
var event_bus: Node = null

var loaded_mods: Array[Dictionary] = []
var loaded_students: Dictionary = {}
var loaded_furniture: Dictionary = {}
var loaded_zones: Dictionary = {}
var loaded_student_extras: Dictionary = {}
var loaded_schedule_rules: Array[Dictionary] = []
var loaded_economy_overrides: Dictionary = {}
var loaded_shops: Dictionary = {}
var loaded_quests: Dictionary = {}
var mod_conflicts: Array[Dictionary] = []
var mod_errors: Array[Dictionary] = []
var _mod_enabled_states: Dictionary = {}
var _mounted_pcks: Dictionary = {}
var _student_owners: Dictionary = {}
var _furniture_owners: Dictionary = {}
var _zone_owners: Dictionary = {}
var _quest_owners: Dictionary = {}
var _seen_mod_ids: Dictionary = {}

func _init() -> void:
	mod_root_dir = get_mod_root_dir()
	_load_mod_settings()

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		scan_and_load_mods()

func get_mod_root_dir() -> String:
	if OS.has_feature("editor"):
		return "res://mods"
	return OS.get_executable_path().get_base_dir().path_join("mods")

func scan_and_load_mods() -> Array[Dictionary]:
	loaded_mods.clear()
	loaded_students.clear()
	loaded_furniture.clear()
	loaded_zones.clear()
	loaded_student_extras.clear()
	loaded_schedule_rules.clear()
	loaded_economy_overrides.clear()
	loaded_shops.clear()
	loaded_quests.clear()
	mod_conflicts.clear()
	mod_errors.clear()
	_student_owners.clear()
	_furniture_owners.clear()
	_zone_owners.clear()
	_quest_owners.clear()
	_seen_mod_ids.clear()

	if mod_root_dir.is_empty():
		mod_root_dir = get_mod_root_dir()

	if not DirAccess.dir_exists_absolute(mod_root_dir):
		mods_scanned.emit(0, 0)
		return get_loaded_mods()

	var dir := DirAccess.open(mod_root_dir)
	if dir == null:
		mods_scanned.emit(0, 0)
		return get_loaded_mods()

	# Support flat layout if mod_root_dir directly contains mod_info.json / students / packages
	if _has_mod_contents(mod_root_dir):
		_load_single_mod(mod_root_dir, "default_mod")

	# Scan mod subdirectories
	var subdirs: PackedStringArray = dir.get_directories()
	subdirs.sort()
	for subdir_name in subdirs:
		if subdir_name.begins_with(".") or subdir_name in RESERVED_ROOT_SUBDIRS:
			continue
		var sub_path: String = mod_root_dir.path_join(subdir_name)
		if _has_mod_contents(sub_path) or _has_pck_files(sub_path):
			_load_single_mod(sub_path, subdir_name)

	# Scan top-level standalone .pck files directly inside mod_root_dir
	var root_files: PackedStringArray = dir.get_files()
	root_files.sort()
	for file_name in root_files:
		if file_name.to_lower().ends_with(".pck"):
			var pck_mod_id: String = file_name.get_basename()
			var full_pck_path: String = mod_root_dir.path_join(file_name)
			if not is_mod_enabled(pck_mod_id):
				loaded_mods.append({
					"id": pck_mod_id,
					"name": pck_mod_id,
					"version": "1.0.0",
					"author": "",
					"description": "",
					"path": full_pck_path,
					"enabled": false,
					"students": [],
					"packages": [],
				})
				continue
			if load_pck_package(full_pck_path):
				var pck_meta: Dictionary = {
					"id": pck_mod_id,
					"name": pck_mod_id,
					"version": "1.0.0",
					"author": "",
					"description": "",
					"path": full_pck_path,
					"enabled": true,
					"students": [],
					"packages": [full_pck_path],
				}
				loaded_mods.append(pck_meta)
				_emit_mod_loaded(pck_mod_id)

	mods_scanned.emit(loaded_mods.size(), mod_conflicts.size())
	return get_loaded_mods()

func parse_student_json(json_string: String) -> StudentData:
	var parsed = _parse_json_dict(json_string)
	if parsed == null:
		return null
	var data: Dictionary = parsed

	var student := StudentData.new()
	student.id = str(data.get("id", ""))
	student.student_name = str(data.get("student_name", ""))

	var role_str: String = str(data.get("role", "DAMAGE_DEALER")).strip_edges().to_upper()
	student.role = ROLE_MAP.get(role_str, StudentData.CombatRole.DAMAGE_DEALER)

	var slot_str: String = str(data.get("squad_slot", "STRIKER")).strip_edges().to_upper()
	student.squad_slot = SLOT_MAP.get(slot_str, StudentData.SquadSlot.STRIKER)

	var normal_path: String = str(data.get("normal_model_path", "")).strip_edges()
	student.normal_model_path = normal_path if not normal_path.is_empty() else PLACEHOLDER_NORMAL_MODEL

	var chibi_path: String = str(data.get("chibi_model_path", "")).strip_edges()
	student.chibi_model_path = chibi_path if not chibi_path.is_empty() else PLACEHOLDER_CHIBI_MODEL

	student.bond_level = int(data.get("bond_level", student.bond_level))
	student.bond_exp = int(data.get("bond_exp", student.bond_exp))
	student.base_hp = int(data.get("base_hp", student.base_hp))
	student.base_atk = int(data.get("base_atk", student.base_atk))
	student.base_def = int(data.get("base_def", student.base_def))
	student.base_speed = float(data.get("base_speed", student.base_speed))
	student.attack_range = float(data.get("attack_range", student.attack_range))
	student.attack_type = str(data.get("attack_type", student.attack_type))
	student.favorite_food = str(data.get("favorite_food", student.favorite_food))
	student.favorite_gift = str(data.get("favorite_gift", student.favorite_gift))

	if data.has("skills") and data["skills"] is Array:
		for skill_entry in data["skills"]:
			if skill_entry is Dictionary:
				student.skills.append(_parse_skill_dict(skill_entry))

	return student

func load_student_from_json(path: String) -> StudentData:
	var content := _read_text_file(path)
	if content.is_empty():
		return null
	return parse_student_json(content)

func resolve_model_path(path: String, is_chibi: bool = false) -> String:
	if not path.is_empty():
		if FileAccess.file_exists(path) or ResourceLoader.exists(path):
			return path
		if path.is_relative_path() and not mod_root_dir.is_empty():
			var mod_relative_path: String = mod_root_dir.path_join(path)
			if FileAccess.file_exists(mod_relative_path) or ResourceLoader.exists(mod_relative_path):
				return mod_relative_path
	return PLACEHOLDER_CHIBI_MODEL if is_chibi else PLACEHOLDER_NORMAL_MODEL

func load_pck_package(path: String) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	if _mounted_pcks.has(path):
		return true
	var ok: bool = ProjectSettings.load_resource_pack(path)
	if ok:
		_mounted_pcks[path] = true
	return ok

func get_loaded_mods() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for mod_meta in loaded_mods:
		copy.append(mod_meta.duplicate(true))
	return copy

func get_enabled_mods() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for mod_meta in loaded_mods:
		if bool(mod_meta.get("enabled", true)):
			copy.append(mod_meta.duplicate(true))
	return copy

func set_mod_enabled(mod_id: String, enabled: bool) -> void:
	if mod_id.is_empty():
		return
	_mod_enabled_states[mod_id] = enabled
	for mod_meta in loaded_mods:
		if str(mod_meta.get("id", "")) == mod_id:
			mod_meta["enabled"] = enabled
	_save_mod_settings()

func is_mod_enabled(mod_id: String) -> bool:
	return bool(_mod_enabled_states.get(mod_id, true))

func get_mod_conflicts() -> Array[Dictionary]:
	return mod_conflicts.duplicate(true)

func get_mod_errors() -> Array[Dictionary]:
	return mod_errors.duplicate(true)

func get_loaded_furniture() -> Dictionary:
	return loaded_furniture.duplicate(true)

func get_loaded_zones() -> Dictionary:
	return loaded_zones.duplicate(true)

func get_loaded_schedule_rules() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for rule in loaded_schedule_rules:
		copy.append(rule.duplicate(true))
	return copy

func get_loaded_economy_overrides() -> Dictionary:
	return loaded_economy_overrides.duplicate(true)

func get_loaded_shops() -> Dictionary:
	return loaded_shops.duplicate(true)

func get_loaded_quests() -> Dictionary:
	return loaded_quests.duplicate(true)

func get_student_extra(student_id: String) -> Dictionary:
	var val: Variant = loaded_student_extras.get(student_id, {})
	return (val as Dictionary).duplicate(true) if val is Dictionary else {}

func get_mod_bgm_dirs() -> Array[String]:
	var dirs: Array[String] = []
	for mod_meta in loaded_mods:
		if not bool(mod_meta.get("enabled", true)):
			continue
		var bgm_list: Variant = mod_meta.get("bgm_dirs", [])
		if bgm_list is Array:
			for raw_dir in bgm_list:
				var d: String = str(raw_dir)
				if not d.is_empty() and not dirs.has(d):
					dirs.append(d)
	return dirs

func reload_mods() -> Array[Dictionary]:
	var result: Array[Dictionary] = scan_and_load_mods()
	if is_inside_tree():
		var audio_mgr := get_node_or_null("/root/AudioManager")
		if audio_mgr != null:
			if audio_mgr.has_method(&"refresh_bgm_tracks"):
				audio_mgr.call(&"refresh_bgm_tracks")
			elif audio_mgr.has_method(&"scan_mod_bgm_tracks"):
				audio_mgr.call(&"scan_mod_bgm_tracks")
	return result

func open_mods_folder_in_os() -> bool:
	if mod_root_dir.is_empty():
		mod_root_dir = get_mod_root_dir()
	if not DirAccess.dir_exists_absolute(mod_root_dir):
		var err: Error = DirAccess.make_dir_recursive_absolute(mod_root_dir)
		if err != OK:
			return false
	if DisplayServer.get_name() == "headless":
		return DirAccess.dir_exists_absolute(mod_root_dir)
	var abs_path: String = ProjectSettings.globalize_path(mod_root_dir)
	OS.shell_open(abs_path)
	return true

func _load_single_mod(mod_dir: String, fallback_id: String) -> Dictionary:
	var info: Dictionary = {}
	var mod_local_errors: Array[Dictionary] = []
	var mod_local_conflicts: Array[Dictionary] = []
	var info_path: String = mod_dir.path_join("mod_info.json")
	if FileAccess.file_exists(info_path):
		var raw_info := _read_text_file(info_path)
		var parsed_info = _parse_json_dict(raw_info)
		if parsed_info is Dictionary:
			info = parsed_info
		else:
			var info_err := {
				"mod_id": fallback_id,
				"file": "mod_info.json",
				"reason": "mod_info.json không đúng định dạng JSON Object",
			}
			mod_errors.append(info_err)
			mod_local_errors.append(info_err)

	var mod_id: String = str(info.get("id", fallback_id)).strip_edges()
	if mod_id.is_empty():
		mod_id = fallback_id

	var enabled: bool = is_mod_enabled(mod_id)
	var mod_meta: Dictionary = {
		"id": mod_id,
		"name": str(info.get("name", mod_id)),
		"version": str(info.get("version", "1.0.0")),
		"author": str(info.get("author", "")),
		"description": str(info.get("description", "")),
		"path": mod_dir,
		"enabled": enabled,
		"students": [],
		"furniture": [],
		"zones": [],
		"schedule_rules": [],
		"economy": [],
		"shops": [],
		"quests": [],
		"packages": [],
		"bgm_dirs": [],
		"errors": mod_local_errors,
		"conflicts": mod_local_conflicts,
	}

	if not enabled:
		loaded_mods.append(mod_meta)
		return mod_meta

	if _seen_mod_ids.has(mod_id):
		var dup_conf := {
			"type": "DUPLICATE_MOD_ID",
			"id": mod_id,
			"existing_path": str(_seen_mod_ids[mod_id]),
			"path": mod_dir,
		}
		mod_conflicts.append(dup_conf)
		mod_local_conflicts.append(dup_conf)
	else:
		_seen_mod_ids[mod_id] = mod_dir

	var loaded_packages: Array[String] = []
	var packages_dir: String = mod_dir.path_join("packages")
	if DirAccess.dir_exists_absolute(packages_dir):
		loaded_packages.append_array(_load_pcks_in_dir(packages_dir))
	loaded_packages.append_array(_load_pcks_in_dir(mod_dir))

	var loaded_student_ids: Array[String] = []
	var students_dir: String = mod_dir.path_join("students")
	if DirAccess.dir_exists_absolute(students_dir):
		var sdir := DirAccess.open(students_dir)
		if sdir != null:
			var student_files: PackedStringArray = sdir.get_files()
			student_files.sort()
			for file_name in student_files:
				if file_name.to_lower().ends_with(".json"):
					var raw_student_json: String = _read_text_file(students_dir.path_join(file_name))
					var parsed_sd: Variant = _parse_json_dict(raw_student_json)
					if not (parsed_sd is Dictionary) or str((parsed_sd as Dictionary).get("id", "")).strip_edges().is_empty():
						var s_err := {
							"mod_id": mod_id,
							"file": "students/%s" % file_name,
							"reason": "JSON học sinh không hợp lệ hoặc thiếu trường 'id'",
						}
						mod_errors.append(s_err)
						mod_local_errors.append(s_err)
						continue
					var student := parse_student_json(raw_student_json)
					if student != null and not student.id.is_empty():
						if student.normal_model_path.is_relative_path() and student.normal_model_path != PLACEHOLDER_NORMAL_MODEL:
							var local_norm: String = mod_dir.path_join(student.normal_model_path)
							if FileAccess.file_exists(local_norm):
								student.normal_model_path = local_norm
						if student.chibi_model_path.is_relative_path() and student.chibi_model_path != PLACEHOLDER_CHIBI_MODEL:
							var local_chibi: String = mod_dir.path_join(student.chibi_model_path)
							if FileAccess.file_exists(local_chibi):
								student.chibi_model_path = local_chibi
						if _student_owners.has(student.id):
							var s_conf := {
								"type": "STUDENT_ID_OVERRIDE",
								"id": student.id,
								"existing_mod": str(_student_owners[student.id]),
								"overriding_mod": mod_id,
							}
							mod_conflicts.append(s_conf)
							mod_local_conflicts.append(s_conf)
						_student_owners[student.id] = mod_id
						loaded_students[student.id] = student
						loaded_student_ids.append(student.id)
						loaded_student_extras[student.id] = _extract_student_extras(parsed_sd as Dictionary, mod_dir)

	var loaded_furniture_ids: Array[String] = []
	var furniture_dir: String = mod_dir.path_join("furniture")
	if DirAccess.dir_exists_absolute(furniture_dir):
		var fdir := DirAccess.open(furniture_dir)
		if fdir != null:
			var f_files: PackedStringArray = fdir.get_files()
			f_files.sort()
			for f_name in f_files:
				if f_name.to_lower().ends_with(".json"):
					var raw_f_json: String = _read_text_file(furniture_dir.path_join(f_name))
					var parsed_f: Variant = _parse_json_dict(raw_f_json)
					if not (parsed_f is Dictionary) or str((parsed_f as Dictionary).get("id", "")).strip_edges().is_empty():
						var f_err := {
							"mod_id": mod_id,
							"file": "furniture/%s" % f_name,
							"reason": "JSON nội thất không hợp lệ hoặc thiếu trường 'id'",
						}
						mod_errors.append(f_err)
						mod_local_errors.append(f_err)
						continue
					var f_entry: Dictionary = _normalize_furniture_dict(parsed_f as Dictionary, mod_id, mod_dir)
					var fid: String = str(f_entry.get("id", ""))
					if _furniture_owners.has(fid):
						var f_conf := {
							"type": "FURNITURE_ID_OVERRIDE",
							"id": fid,
							"existing_mod": str(_furniture_owners[fid]),
							"overriding_mod": mod_id,
						}
						mod_conflicts.append(f_conf)
						mod_local_conflicts.append(f_conf)
					_furniture_owners[fid] = mod_id
					loaded_furniture[fid] = f_entry
					loaded_furniture_ids.append(fid)

	var loaded_zone_ids: Array[String] = []
	var zones_dir: String = mod_dir.path_join("zones")
	if DirAccess.dir_exists_absolute(zones_dir):
		var zdir := DirAccess.open(zones_dir)
		if zdir != null:
			var z_files: PackedStringArray = zdir.get_files()
			z_files.sort()
			for z_name in z_files:
				if z_name.to_lower().ends_with(".json"):
					var raw_z_json: String = _read_text_file(zones_dir.path_join(z_name))
					var parsed_z: Variant = _parse_json_dict(raw_z_json)
					if not (parsed_z is Dictionary):
						var z_err := {
							"mod_id": mod_id,
							"file": "zones/%s" % z_name,
							"reason": "JSON khu vực không hợp lệ (không phải JSON Object)",
						}
						mod_errors.append(z_err)
						mod_local_errors.append(z_err)
						continue
					var val_res: Dictionary = _parse_and_validate_zone_dict(parsed_z as Dictionary, mod_id, mod_dir)
					if not bool(val_res.get("ok", false)):
						var z_verr := {
							"mod_id": mod_id,
							"file": "zones/%s" % z_name,
							"reason": str(val_res.get("error", "JSON khu vực sai kiểu dữ liệu")),
						}
						mod_errors.append(z_verr)
						mod_local_errors.append(z_verr)
						continue
					var z_entry: Dictionary = val_res.get("data", {}) as Dictionary
					var zid: String = str(z_entry.get("zone_id", ""))
					if _zone_owners.has(zid):
						var z_conf := {
							"type": "ZONE_ID_OVERRIDE",
							"id": zid,
							"existing_mod": str(_zone_owners[zid]),
							"overriding_mod": mod_id,
						}
						mod_conflicts.append(z_conf)
						mod_local_conflicts.append(z_conf)
					_zone_owners[zid] = mod_id
					loaded_zones[zid] = z_entry
					loaded_zone_ids.append(zid)

	var loaded_economy_keys: Array[String] = []
	var loaded_schedule_rule_ids: Array[String] = []
	var schedule_dir: String = mod_dir.path_join("schedule")
	if DirAccess.dir_exists_absolute(schedule_dir):
		var scdir := DirAccess.open(schedule_dir)
		if scdir != null:
			var sc_files: PackedStringArray = scdir.get_files()
			sc_files.sort()
			for sc_name in sc_files:
				if sc_name.to_lower().ends_with(".json"):
					var rel_sc_file: String = "schedule/%s" % sc_name
					var raw_sc_json: String = _read_text_file(schedule_dir.path_join(sc_name))
					var parsed_sc: Variant = _parse_json_dict(raw_sc_json)
					if not (parsed_sc is Dictionary):
						var sc_err := {
							"mod_id": mod_id,
							"file": rel_sc_file,
							"reason": "JSON lịch trình không hợp lệ (không phải JSON Object)",
						}
						mod_errors.append(sc_err)
						mod_local_errors.append(sc_err)
						continue
					var sc_dict := parsed_sc as Dictionary
					if sc_dict.has("frequent_visitors"):
						var fv_var: Variant = sc_dict["frequent_visitors"]
						if not (fv_var is Array):
							var fv_type_err := {
								"mod_id": mod_id,
								"file": rel_sc_file,
								"reason": "Trường 'frequent_visitors' phải là mảng Array",
							}
							mod_errors.append(fv_type_err)
							mod_local_errors.append(fv_type_err)
						else:
							for raw_fv in (fv_var as Array):
								var fv_res: Dictionary = _parse_frequent_visitor_rule(raw_fv, mod_id, rel_sc_file)
								if bool(fv_res.get("ok", false)):
									var rule_d: Dictionary = fv_res.get("data", {}) as Dictionary
									loaded_schedule_rules.append(rule_d)
									loaded_schedule_rule_ids.append("freq:%s" % str(rule_d.get("student_id", "")))
								else:
									var fv_item_err := {
										"mod_id": mod_id,
										"file": rel_sc_file,
										"reason": str(fv_res.get("error", "Mục 'frequent_visitors' không hợp lệ")),
									}
									mod_errors.append(fv_item_err)
									mod_local_errors.append(fv_item_err)
					if sc_dict.has("schedule_events"):
						var ev_var: Variant = sc_dict["schedule_events"]
						if not (ev_var is Array):
							var ev_type_err := {
								"mod_id": mod_id,
								"file": rel_sc_file,
								"reason": "Trường 'schedule_events' phải là mảng Array",
							}
							mod_errors.append(ev_type_err)
							mod_local_errors.append(ev_type_err)
						else:
							for ev_idx in range((ev_var as Array).size()):
								var ev_res: Dictionary = _parse_schedule_event_rule((ev_var as Array)[ev_idx], mod_id, rel_sc_file, ev_idx)
								if bool(ev_res.get("ok", false)):
									var ev_d: Dictionary = ev_res.get("data", {}) as Dictionary
									loaded_schedule_rules.append(ev_d)
									loaded_schedule_rule_ids.append("event:%s" % str(ev_d.get("event_id", "")))
								else:
									var ev_item_err := {
										"mod_id": mod_id,
										"file": rel_sc_file,
										"reason": str(ev_res.get("error", "Mục 'schedule_events' không hợp lệ")),
									}
									mod_errors.append(ev_item_err)
									mod_local_errors.append(ev_item_err)
					if sc_dict.has("penalty_enforcer"):
						var sc_pe_res: Dictionary = _parse_penalty_enforcer_dict(sc_dict["penalty_enforcer"], mod_id, rel_sc_file)
						if bool(sc_pe_res.get("ok", false)):
							loaded_economy_overrides["penalty_enforcer"] = sc_pe_res.get("data", {})
							if not loaded_economy_keys.has("penalty_enforcer"):
								loaded_economy_keys.append("penalty_enforcer")
						else:
							var sc_pe_err := {
								"mod_id": mod_id,
								"file": rel_sc_file,
								"reason": str(sc_pe_res.get("error", "Mục 'penalty_enforcer' không hợp lệ")),
							}
							mod_errors.append(sc_pe_err)
							mod_local_errors.append(sc_pe_err)

	var economy_dir: String = mod_dir.path_join("economy")
	if DirAccess.dir_exists_absolute(economy_dir):
		var edir := DirAccess.open(economy_dir)
		if edir != null:
			var e_files: PackedStringArray = edir.get_files()
			e_files.sort()
			for e_name in e_files:
				if e_name.to_lower().ends_with(".json"):
					var rel_e_file: String = "economy/%s" % e_name
					var raw_e_json: String = _read_text_file(economy_dir.path_join(e_name))
					var parsed_e: Variant = _parse_json_dict(raw_e_json)
					if not (parsed_e is Dictionary):
						var e_err := {
							"mod_id": mod_id,
							"file": rel_e_file,
							"reason": "JSON kinh tế không hợp lệ (không phải JSON Object)",
						}
						mod_errors.append(e_err)
						mod_local_errors.append(e_err)
						continue
					var ec_dict := parsed_e as Dictionary
					if ec_dict.has("penalty_enforcer"):
						var pe_res: Dictionary = _parse_penalty_enforcer_dict(ec_dict["penalty_enforcer"], mod_id, rel_e_file)
						if bool(pe_res.get("ok", false)):
							loaded_economy_overrides["penalty_enforcer"] = pe_res.get("data", {})
							if not loaded_economy_keys.has("penalty_enforcer"):
								loaded_economy_keys.append("penalty_enforcer")
						else:
							var pe_err := {
								"mod_id": mod_id,
								"file": rel_e_file,
								"reason": str(pe_res.get("error", "Mục 'penalty_enforcer' không hợp lệ")),
							}
							mod_errors.append(pe_err)
							mod_local_errors.append(pe_err)
					if ec_dict.has("dining_venues"):
						var dv_var: Variant = ec_dict["dining_venues"]
						if not (dv_var is Dictionary):
							var dv_type_err := {
								"mod_id": mod_id,
								"file": rel_e_file,
								"reason": "Trường 'dining_venues' phải là JSON Object",
							}
							mod_errors.append(dv_type_err)
							mod_local_errors.append(dv_type_err)
						else:
							var dv_dict := dv_var as Dictionary
							if not loaded_economy_overrides.has("dining_venues") or not (loaded_economy_overrides["dining_venues"] is Dictionary):
								loaded_economy_overrides["dining_venues"] = {}
							var dest_venues := loaded_economy_overrides["dining_venues"] as Dictionary
							var vkeys: Array = dv_dict.keys()
							vkeys.sort()
							for vk in vkeys:
								var vres: Dictionary = _parse_dining_venue_dict(str(vk), dv_dict[vk], mod_id, rel_e_file)
								if bool(vres.get("ok", false)):
									var vdata: Dictionary = vres.get("data", {}) as Dictionary
									var vid: String = str(vres.get("venue_id", ""))
									dest_venues[vid] = vdata
									var vtag: String = "venue:%s" % vid
									if not loaded_economy_keys.has(vtag):
										loaded_economy_keys.append(vtag)
								else:
									var v_err := {
										"mod_id": mod_id,
										"file": rel_e_file,
										"reason": str(vres.get("error", "Cấu hình dining_venues không hợp lệ")),
									}
									mod_errors.append(v_err)
									mod_local_errors.append(v_err)

	var loaded_shop_ids: Array[String] = []
	var shops_dir: String = mod_dir.path_join("shops")
	if DirAccess.dir_exists_absolute(shops_dir):
		var shdir := DirAccess.open(shops_dir)
		if shdir != null:
			var sh_files: PackedStringArray = shdir.get_files()
			sh_files.sort()
			for sh_name in sh_files:
				if sh_name.to_lower().ends_with(".json"):
					var rel_sh_file: String = "shops/%s" % sh_name
					var raw_sh_json: String = _read_text_file(shops_dir.path_join(sh_name))
					var parsed_sh: Variant = _parse_json_dict(raw_sh_json)
					if not (parsed_sh is Dictionary):
						var sh_err := {
							"mod_id": mod_id,
							"file": rel_sh_file,
							"reason": "JSON cửa hàng không hợp lệ (không phải JSON Object)",
						}
						mod_errors.append(sh_err)
						mod_local_errors.append(sh_err)
						continue
					var sres: Dictionary = _parse_shop_file_dict(parsed_sh as Dictionary, mod_id, mod_dir, rel_sh_file)
					if not bool(sres.get("ok", false)):
						var sh_verr := {
							"mod_id": mod_id,
							"file": rel_sh_file,
							"reason": str(sres.get("error", "Dữ liệu cửa hàng không hợp lệ")),
						}
						mod_errors.append(sh_verr)
						mod_local_errors.append(sh_verr)
						continue
					var sdata: Dictionary = sres.get("data", {}) as Dictionary
					var sid_key: String = str(sdata.get("shop_id", ""))
					if not loaded_shops.has(sid_key) or not (loaded_shops[sid_key] is Dictionary):
						loaded_shops[sid_key] = {
							"shop_id": sid_key,
							"name": str(sdata.get("name", "")),
							"greeting": str(sdata.get("greeting", "")),
							"zone_id": str(sdata.get("zone_id", "")),
							"ui_theme": {},
							"items": [],
							"mod_ids": [mod_id],
						}
					var target_shop := loaded_shops[sid_key] as Dictionary
					if not str(sdata.get("name", "")).is_empty():
						target_shop["name"] = str(sdata.get("name", ""))
					if not str(sdata.get("greeting", "")).is_empty():
						target_shop["greeting"] = str(sdata.get("greeting", ""))
					if not str(sdata.get("zone_id", "")).is_empty():
						target_shop["zone_id"] = str(sdata.get("zone_id", ""))
					var new_ui_var: Variant = sdata.get("ui_theme", {})
					if new_ui_var is Dictionary and not (new_ui_var as Dictionary).is_empty():
						var cur_ui: Dictionary = (target_shop.get("ui_theme", {}) as Dictionary).duplicate(true) if (target_shop.get("ui_theme", {}) is Dictionary) else {}
						for tk in (new_ui_var as Dictionary).keys():
							cur_ui[str(tk)] = (new_ui_var as Dictionary)[tk]
						target_shop["ui_theme"] = cur_ui
					var m_list: Array = target_shop.get("mod_ids", []) if target_shop.get("mod_ids", []) is Array else []
					if not m_list.has(mod_id):
						m_list.append(mod_id)
					target_shop["mod_ids"] = m_list
					var existing_items: Array = target_shop.get("items", []) if target_shop.get("items", []) is Array else []
					var new_items: Variant = sdata.get("items", [])
					if new_items is Array:
						for nit in (new_items as Array):
							if not (nit is Dictionary):
								continue
							var nid: String = str((nit as Dictionary).get("id", ""))
							var replaced: bool = false
							for ei in range(existing_items.size()):
								if existing_items[ei] is Dictionary and str((existing_items[ei] as Dictionary).get("id", "")) == nid:
									existing_items[ei] = (nit as Dictionary).duplicate(true)
									replaced = true
									break
							if not replaced:
								existing_items.append((nit as Dictionary).duplicate(true))
					target_shop["items"] = existing_items
					if not loaded_shop_ids.has(sid_key):
						loaded_shop_ids.append(sid_key)

	var loaded_quest_ids: Array[String] = []
	var quests_dir: String = mod_dir.path_join("quests")
	if DirAccess.dir_exists_absolute(quests_dir):
		var qdir := DirAccess.open(quests_dir)
		if qdir != null:
			var q_files: PackedStringArray = qdir.get_files()
			q_files.sort()
			for q_name in q_files:
				if q_name.to_lower().ends_with(".json"):
					var rel_q_file: String = "quests/%s" % q_name
					var raw_q_json: String = _read_text_file(quests_dir.path_join(q_name))
					var parsed_q: Variant = _parse_json_dict(raw_q_json)
					if not (parsed_q is Dictionary):
						var q_err := {
							"mod_id": mod_id,
							"file": rel_q_file,
							"reason": "JSON nhiệm vụ không hợp lệ (không phải JSON Object)",
						}
						mod_errors.append(q_err)
						mod_local_errors.append(q_err)
						continue
					var qd_root := parsed_q as Dictionary
					var q_entries: Array = []
					if qd_root.has("quests"):
						if not (qd_root["quests"] is Array):
							var qt_err := {
								"mod_id": mod_id,
								"file": rel_q_file,
								"reason": "Trường 'quests' phải là mảng Array",
							}
							mod_errors.append(qt_err)
							mod_local_errors.append(qt_err)
							continue
						q_entries = qd_root["quests"] as Array
					else:
						q_entries = [qd_root]
					for raw_qe in q_entries:
						var qres: Dictionary = _parse_quest_dict(raw_qe, mod_id, rel_q_file)
						if not bool(qres.get("ok", false)):
							var q_verr := {
								"mod_id": mod_id,
								"file": rel_q_file,
								"reason": str(qres.get("error", "Dữ liệu nhiệm vụ không hợp lệ")),
							}
							mod_errors.append(q_verr)
							mod_local_errors.append(q_verr)
							continue
						var qdata: Dictionary = qres.get("data", {}) as Dictionary
						var qid: String = str(qdata.get("quest_id", ""))
						if _quest_owners.has(qid):
							var q_conf := {
								"type": "QUEST_ID_OVERRIDE",
								"id": qid,
								"existing_mod": str(_quest_owners[qid]),
								"overriding_mod": mod_id,
							}
							mod_conflicts.append(q_conf)
							mod_local_conflicts.append(q_conf)
						_quest_owners[qid] = mod_id
						loaded_quests[qid] = qdata
						loaded_quest_ids.append(qid)

	var bgm_dirs: Array[String] = []
	var mod_bgm_dir: String = mod_dir.path_join("audio/bgm")
	if DirAccess.dir_exists_absolute(mod_bgm_dir):
		bgm_dirs.append(mod_bgm_dir)

	mod_meta["students"] = loaded_student_ids
	mod_meta["furniture"] = loaded_furniture_ids
	mod_meta["zones"] = loaded_zone_ids
	mod_meta["schedule_rules"] = loaded_schedule_rule_ids
	mod_meta["economy"] = loaded_economy_keys
	mod_meta["shops"] = loaded_shop_ids
	mod_meta["quests"] = loaded_quest_ids
	mod_meta["packages"] = loaded_packages
	mod_meta["bgm_dirs"] = bgm_dirs
	mod_meta["errors"] = mod_local_errors
	mod_meta["conflicts"] = mod_local_conflicts
	loaded_mods.append(mod_meta)
	_emit_mod_loaded(mod_id)
	return mod_meta

func _extract_student_extras(data: Dictionary, mod_dir: String) -> Dictionary:
	var extras: Dictionary = {}
	var copy_keys: Array[String] = [
		"club",
		"school",
		"weapon_class",
		"greetings",
		"talk_lines",
		"headpat_reactions",
		"cheek_pinch_reactions",
		"gift_reactions",
		"feed_reactions",
		"farewell_line",
		"momotalk_threads",
		"bond_quests",
		"body_color",
		"accent_color",
		"halo_color",
	]
	for k in copy_keys:
		if data.has(k):
			var v: Variant = data[k]
			extras[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
	if data.has("frequent_office_visitor") and data["frequent_office_visitor"] is bool:
		extras["frequent_office_visitor"] = bool(data["frequent_office_visitor"])
	if data.has("frequent_sessions") and data["frequent_sessions"] is Array:
		var ses_res: Dictionary = _normalize_schedule_sessions(data["frequent_sessions"], DEFAULT_FREQUENT_SESSIONS)
		if bool(ses_res.get("ok", false)):
			extras["frequent_sessions"] = ses_res.get("sessions", DEFAULT_FREQUENT_SESSIONS.duplicate())
	if data.has("skins") and data["skins"] is Array:
		var resolved_skins: Array = []
		for raw_skin in (data["skins"] as Array):
			if raw_skin is Dictionary:
				var skin_copy: Dictionary = (raw_skin as Dictionary).duplicate(true)
				var glb_rel: String = str(skin_copy.get("glb_file", "")).strip_edges()
				if not glb_rel.is_empty() and glb_rel.is_relative_path():
					skin_copy["glb_file"] = mod_dir.path_join(glb_rel)
				resolved_skins.append(skin_copy)
		extras["skins"] = resolved_skins
	return extras

func _normalize_furniture_dict(raw: Dictionary, mod_id: String, mod_dir: String) -> Dictionary:
	var fid: String = str(raw.get("id", "")).strip_edges()
	var gsize: Vector2i = Vector2i(1, 1)
	var raw_gs: Variant = raw.get("grid_size", [1, 1])
	if raw_gs is Array and (raw_gs as Array).size() >= 2:
		gsize = Vector2i(maxi(1, int((raw_gs as Array)[0])), maxi(1, int((raw_gs as Array)[1])))
	elif raw_gs is Dictionary:
		var gdict := raw_gs as Dictionary
		gsize = Vector2i(maxi(1, int(gdict.get("x", 1))), maxi(1, int(gdict.get("y", 1))))
	elif raw_gs is Vector2i:
		gsize = Vector2i(maxi(1, (raw_gs as Vector2i).x), maxi(1, (raw_gs as Vector2i).y))

	var mats_clean: Dictionary = {}
	var raw_mats: Variant = raw.get("craft_materials", {})
	if raw_mats is Dictionary:
		for mk in (raw_mats as Dictionary):
			var mq: int = maxi(0, int((raw_mats as Dictionary)[mk]))
			if mq > 0 and not str(mk).is_empty():
				mats_clean[str(mk)] = mq

	var raw_model: String = str(raw.get("model_path", "")).strip_edges()
	var resolved_model: String = "mods/furniture/%s.glb" % fid
	if not raw_model.is_empty():
		resolved_model = mod_dir.path_join(raw_model) if raw_model.is_relative_path() else raw_model

	return {
		"id": fid,
		"name": str(raw.get("name", fid.capitalize())),
		"grid_size": gsize,
		"comfort_points": maxi(0, int(raw.get("comfort_points", 80))),
		"craft_materials": mats_clean,
		"price": maxi(0, int(raw.get("price", 400))),
		"description": str(raw.get("description", "Nội thất tùy chỉnh từ Mod (%s)." % mod_id)),
		"model_path": resolved_model,
		"mod_id": mod_id,
		"is_mod": true,
	}

func _parse_and_validate_zone_dict(raw: Dictionary, mod_id: String, mod_dir: String) -> Dictionary:
	if not raw.has("zone_id") or not (raw["zone_id"] is String):
		return {"ok": false, "data": {}, "error": "Thiếu trường chuỗi 'zone_id'"}
	var zid: String = str(raw["zone_id"]).strip_edges().to_lower()
	if zid.is_empty():
		return {"ok": false, "data": {}, "error": "Trường 'zone_id' không được để trống"}

	var out: Dictionary = {
		"zone_id": zid,
		"mod_id": mod_id,
		"is_mod": true,
	}

	var str_keys: Array[String] = [
		"district_id", "district_name", "school_id", "zone_kind",
		"parent_zone_id", "title", "subtitle", "scene_path",
		"default_spawn_id", "bgm_track",
	]
	for sk in str_keys:
		if raw.has(sk):
			if not (raw[sk] is String):
				return {"ok": false, "data": {}, "error": "Trường '%s' phải là chuỗi String" % sk}
			var sval: String = str(raw[sk]).strip_edges()
			if sk == "district_id" or sk == "school_id":
				sval = sval.to_upper()
			elif sk == "zone_kind":
				sval = sval.to_upper()
				if not sval.is_empty() and not (sval in ["OFFICE", "ACADEMY", "SUB_ZONE"]):
					return {"ok": false, "data": {}, "error": "Trường 'zone_kind' không hợp lệ: %s" % sval}
			elif sk == "parent_zone_id":
				sval = sval.to_lower()
			elif sk == "scene_path":
				if not sval.is_empty() and sval.is_relative_path() and not sval.begins_with("res://") and not sval.begins_with("user://"):
					var local_sc: String = mod_dir.path_join(sval)
					if FileAccess.file_exists(local_sc):
						sval = local_sc
			out[sk] = sval

	for bk in ["unlocked", "is_office_zone", "show_on_world_map"]:
		if raw.has(bk):
			if not (raw[bk] is bool):
				return {"ok": false, "data": {}, "error": "Trường '%s' phải là kiểu boolean" % bk}
			out[bk] = bool(raw[bk])

	for ik in ["max_active_students_cap", "default_comfort_fallback"]:
		if raw.has(ik):
			var iv: Variant = raw[ik]
			if not (iv is int or iv is float):
				return {"ok": false, "data": {}, "error": "Trường '%s' phải là số nguyên" % ik}
			out[ik] = int(iv)

	if raw.has("travel_hours_cross_district"):
		var tv: Variant = raw["travel_hours_cross_district"]
		if not (tv is int or tv is float):
			return {"ok": false, "data": {}, "error": "Trường 'travel_hours_cross_district' phải là số"}
		out["travel_hours_cross_district"] = maxf(0.0, float(tv))

	if raw.has("pin_position"):
		var pv: Variant = raw["pin_position"]
		if pv is Vector2:
			var pv2 := pv as Vector2
			out["pin_position"] = Vector2(clampf(pv2.x, 0.0, 1.0), clampf(pv2.y, 0.0, 1.0))
		elif pv is Array and (pv as Array).size() >= 2:
			var parr := pv as Array
			if not ((parr[0] is int or parr[0] is float) and (parr[1] is int or parr[1] is float)):
				return {"ok": false, "data": {}, "error": "Trường 'pin_position' mảng phải chứa 2 số [x, y]"}
			out["pin_position"] = Vector2(clampf(float(parr[0]), 0.0, 1.0), clampf(float(parr[1]), 0.0, 1.0))
		elif pv is Dictionary and (pv as Dictionary).has("x") and (pv as Dictionary).has("y"):
			var pdict := pv as Dictionary
			if not ((pdict["x"] is int or pdict["x"] is float) and (pdict["y"] is int or pdict["y"] is float)):
				return {"ok": false, "data": {}, "error": "Trường 'pin_position' object x/y phải là số"}
			out["pin_position"] = Vector2(clampf(float(pdict["x"]), 0.0, 1.0), clampf(float(pdict["y"]), 0.0, 1.0))
		else:
			return {"ok": false, "data": {}, "error": "Trường 'pin_position' không đúng định dạng [x, y]"}

	if raw.has("accent_color"):
		var cv: Variant = raw["accent_color"]
		if cv is Color:
			out["accent_color"] = cv
		elif cv is String:
			var cs: String = str(cv).strip_edges()
			if not Color.html_is_valid(cs):
				return {"ok": false, "data": {}, "error": "Chuỗi màu 'accent_color' không hợp lệ: %s" % cs}
			out["accent_color"] = Color.html(cs)
		elif cv is Array and (cv as Array).size() >= 3:
			var carr := cv as Array
			for idx in range(mini(4, carr.size())):
				if not (carr[idx] is int or carr[idx] is float):
					return {"ok": false, "data": {}, "error": "Mảng màu 'accent_color' phải chứa các số"}
			var alpha_v: float = float(carr[3]) if carr.size() >= 4 else 1.0
			out["accent_color"] = Color(float(carr[0]), float(carr[1]), float(carr[2]), alpha_v)
		else:
			return {"ok": false, "data": {}, "error": "Trường 'accent_color' phải là hex '#RRGGBB' hoặc mảng RGBA"}

	if raw.has("spawn_points"):
		var spv: Variant = raw["spawn_points"]
		if not (spv is Array):
			return {"ok": false, "data": {}, "error": "Trường 'spawn_points' phải là mảng Array"}
		var clean_spawns: Array[Dictionary] = []
		for item in (spv as Array):
			if not (item is Dictionary):
				return {"ok": false, "data": {}, "error": "Mỗi phần tử 'spawn_points' phải là Dictionary"}
			var sp_dict := item as Dictionary
			if not sp_dict.has("id") or not (sp_dict["id"] is String):
				return {"ok": false, "data": {}, "error": "Mỗi điểm spawn trong 'spawn_points' phải có trường 'id' String"}
			var sp_id: String = str(sp_dict["id"]).strip_edges()
			if sp_id.is_empty():
				return {"ok": false, "data": {}, "error": "Điểm spawn trong 'spawn_points' có 'id' rỗng"}
			if sp_dict.has("label") and not (sp_dict["label"] is String):
				return {"ok": false, "data": {}, "error": "Trường 'label' của spawn_point '%s' phải là String" % sp_id}
			clean_spawns.append({
				"id": sp_id,
				"label": str(sp_dict.get("label", sp_id)),
			})
		out["spawn_points"] = clean_spawns

	for ak in ["unlock_students_on_visit", "shop_ids", "exclusive_item_ids", "daily_pickup_ids"]:
		if raw.has(ak):
			var av: Variant = raw[ak]
			if not (av is Array):
				return {"ok": false, "data": {}, "error": "Trường '%s' phải là mảng chuỗi Array" % ak}
			var clean_arr: Array[String] = []
			for elem in (av as Array):
				if not (elem is String):
					return {"ok": false, "data": {}, "error": "Mọi phần tử trong '%s' phải là String" % ak}
				var se: String = str(elem).strip_edges()
				if not se.is_empty():
					clean_arr.append(se)
			out[ak] = clean_arr

	return {"ok": true, "data": out, "error": ""}

func _normalize_schedule_sessions(raw_sessions: Variant, fallback_sessions: Array[String]) -> Dictionary:
	if raw_sessions == null:
		return {"ok": true, "sessions": fallback_sessions.duplicate()}
	if not (raw_sessions is Array):
		return {"ok": false, "sessions": [], "error": "Trường 'sessions' phải là mảng Array"}
	var out: Array[String] = []
	for raw_s in (raw_sessions as Array):
		if not (raw_s is String):
			return {"ok": false, "sessions": [], "error": "Mỗi phần tử trong 'sessions' phải là String"}
		var clean_s: String = str(raw_s).strip_edges().to_upper()
		if not VALID_SCHEDULE_SESSIONS.has(clean_s):
			return {"ok": false, "sessions": [], "error": "Tên buổi không hợp lệ trong 'sessions': %s" % clean_s}
		if not out.has(clean_s):
			out.append(clean_s)
	if out.is_empty():
		out = fallback_sessions.duplicate()
	return {"ok": true, "sessions": out}

func _normalize_schedule_target_location(raw_loc: String) -> String:
	var trimmed: String = raw_loc.strip_edges()
	if trimmed.is_empty():
		return "SCHALE_OFFICE"
	var up: String = trimmed.to_upper()
	if up == "SCHALE_OFFICE":
		return "SCHALE_OFFICE"
	if up.begins_with("HOME_CAMPUS:"):
		return "HOME_CAMPUS:" + up.substr(12).strip_edges()
	return trimmed.to_lower()

func _parse_frequent_visitor_rule(raw: Variant, mod_id: String, rel_file: String) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "data": {}, "error": "Mỗi phần tử 'frequent_visitors' phải là Dictionary"}
	var d := raw as Dictionary
	if not d.has("student_id") or not (d["student_id"] is String):
		return {"ok": false, "data": {}, "error": "Mục 'frequent_visitors' thiếu trường chuỗi 'student_id'"}
	var sid: String = str(d["student_id"]).strip_edges().to_lower()
	if sid.is_empty():
		return {"ok": false, "data": {}, "error": "Mục 'frequent_visitors' có 'student_id' rỗng"}
	var enabled_flag: bool = true
	if d.has("enabled"):
		if not (d["enabled"] is bool):
			return {"ok": false, "data": {}, "error": "Trường 'enabled' cho '%s' phải là boolean" % sid}
		enabled_flag = bool(d["enabled"])
	if not enabled_flag:
		return {
			"ok": true,
			"data": {
				"rule_type": "frequent_visitor",
				"student_id": sid,
				"enabled": false,
				"override_sessions": false,
				"sessions": [],
				"mod_id": mod_id,
				"source_file": rel_file,
			},
			"error": "",
		}
	var override_sessions: bool = (d.has("sessions") and d["sessions"] is Array and not (d["sessions"] as Array).is_empty())
	var ses_res: Dictionary = _normalize_schedule_sessions(d.get("sessions", null), DEFAULT_FREQUENT_SESSIONS)
	if not bool(ses_res.get("ok", false)):
		return {"ok": false, "data": {}, "error": str(ses_res.get("error", ""))}
	return {
		"ok": true,
		"data": {
			"rule_type": "frequent_visitor",
			"student_id": sid,
			"enabled": true,
			"override_sessions": override_sessions,
			"sessions": ses_res.get("sessions", DEFAULT_FREQUENT_SESSIONS.duplicate()),
			"mod_id": mod_id,
			"source_file": rel_file,
		},
		"error": "",
	}

func _parse_schedule_event_rule(raw: Variant, mod_id: String, rel_file: String, idx: int) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "data": {}, "error": "Mỗi phần tử 'schedule_events' phải là Dictionary"}
	var d := raw as Dictionary
	if not d.has("student_id") or not (d["student_id"] is String):
		return {"ok": false, "data": {}, "error": "Mục 'schedule_events' thiếu trường chuỗi 'student_id'"}
	var sid: String = str(d["student_id"]).strip_edges().to_lower()
	if sid.is_empty():
		return {"ok": false, "data": {}, "error": "Mục 'schedule_events' có 'student_id' rỗng"}
	if not d.has("start_day"):
		return {"ok": false, "data": {}, "error": "Mục 'schedule_events' cho '%s' thiếu 'start_day'" % sid}
	var sd_var: Variant = d["start_day"]
	if not (sd_var is int or sd_var is float):
		return {"ok": false, "data": {}, "error": "Trường 'start_day' cho '%s' phải là số nguyên" % sid}
	var start_day: int = int(sd_var)
	if start_day < 1:
		return {"ok": false, "data": {}, "error": "Trường 'start_day' cho '%s' phải >= 1" % sid}
	var end_day: int = start_day
	if d.has("end_day"):
		var ed_var: Variant = d["end_day"]
		if not (ed_var is int or ed_var is float):
			return {"ok": false, "data": {}, "error": "Trường 'end_day' cho '%s' phải là số nguyên" % sid}
		end_day = int(ed_var)
		if end_day < start_day:
			return {"ok": false, "data": {}, "error": "Trường 'end_day' (%d) < 'start_day' (%d) cho '%s'" % [end_day, start_day, sid]}
	var loc_str: String = "SCHALE_OFFICE"
	if d.has("target_location"):
		if not (d["target_location"] is String):
			return {"ok": false, "data": {}, "error": "Trường 'target_location' cho '%s' phải là String" % sid}
		loc_str = _normalize_schedule_target_location(str(d["target_location"]))
	var empty_arr: Array[String] = []
	var ses_res: Dictionary = _normalize_schedule_sessions(d.get("sessions", null), empty_arr)
	if not bool(ses_res.get("ok", false)):
		return {"ok": false, "data": {}, "error": str(ses_res.get("error", ""))}
	var ev_id: String = str(d.get("event_id", "%s_%s_%d_%d" % [mod_id, sid, start_day, idx])).strip_edges()
	if ev_id.is_empty():
		ev_id = "%s_%s_%d_%d" % [mod_id, sid, start_day, idx]
	return {
		"ok": true,
		"data": {
			"rule_type": "schedule_event",
			"event_id": ev_id,
			"student_id": sid,
			"target_location": loc_str,
			"start_day": start_day,
			"end_day": end_day,
			"sessions": ses_res.get("sessions", empty_arr),
			"note": str(d.get("note", "")),
			"mod_id": mod_id,
			"source_file": rel_file,
		},
		"error": "",
	}

func _parse_penalty_enforcer_dict(raw: Variant, mod_id: String, rel_file: String) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "data": {}, "error": "Mục 'penalty_enforcer' phải là JSON Object"}
	var d := raw as Dictionary
	if not d.has("student_id") or not (d["student_id"] is String):
		return {"ok": false, "data": {}, "error": "Mục 'penalty_enforcer' thiếu trường chuỗi 'student_id'"}
	var sid: String = str(d["student_id"]).strip_edges().to_lower()
	if sid.is_empty():
		return {"ok": false, "data": {}, "error": "Mục 'penalty_enforcer' có 'student_id' rỗng"}
	if d.has("display_name") and not (d["display_name"] is String):
		return {"ok": false, "data": {}, "error": "Trường 'display_name' trong 'penalty_enforcer' phải là String"}
	if d.has("penalty_message") and not (d["penalty_message"] is String):
		return {"ok": false, "data": {}, "error": "Trường 'penalty_message' trong 'penalty_enforcer' phải là String"}
	var dname: String = str(d.get("display_name", "")).strip_edges()
	var pmsg: String = str(d.get("penalty_message", "")).strip_edges()
	return {
		"ok": true,
		"data": {
			"student_id": sid,
			"display_name": dname,
			"penalty_message": pmsg,
			"mod_id": mod_id,
			"source_file": rel_file,
		},
		"error": "",
	}

func _parse_dining_venue_dict(raw_vid: String, raw: Variant, mod_id: String, rel_file: String) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "venue_id": "", "data": {}, "error": "Cấu hình quán ăn '%s' phải là JSON Object" % raw_vid}
	var vid: String = raw_vid.strip_edges().to_lower()
	if vid == "shiba_seki_ramen":
		vid = "shiba_ramen"
	elif vid == "trinity_tea_sweets":
		vid = "trinity_sweets_cafe"
	elif vid == "gehenna_spice_market":
		vid = "gehenna_gourmet_stall"
	if vid.is_empty():
		return {"ok": false, "venue_id": "", "data": {}, "error": "Khóa quán ăn trong 'dining_venues' không được rỗng"}
	var d := raw as Dictionary
	var schools: Array[String] = []
	if d.has("preferred_schools"):
		if not (d["preferred_schools"] is Array):
			return {"ok": false, "venue_id": vid, "data": {}, "error": "'preferred_schools' của '%s' phải là mảng Array" % vid}
		for s in (d["preferred_schools"] as Array):
			schools.append(str(s).strip_edges().to_upper())
	var clubs: Array[String] = []
	if d.has("preferred_clubs"):
		if not (d["preferred_clubs"] is Array):
			return {"ok": false, "venue_id": vid, "data": {}, "error": "'preferred_clubs' của '%s' phải là mảng Array" % vid}
		for c in (d["preferred_clubs"] as Array):
			clubs.append(str(c).strip_edges())
	var foods: Array[String] = []
	if d.has("preferred_foods"):
		if not (d["preferred_foods"] is Array):
			return {"ok": false, "venue_id": vid, "data": {}, "error": "'preferred_foods' của '%s' phải là mảng Array" % vid}
		for f in (d["preferred_foods"] as Array):
			foods.append(str(f).strip_edges().to_lower())
	return {
		"ok": true,
		"venue_id": vid,
		"data": {
			"venue_name": str(d.get("venue_name", vid)),
			"preferred_schools": schools,
			"preferred_clubs": clubs,
			"preferred_foods": foods,
			"bonus_bond_exp": maxi(0, int(d.get("bonus_bond_exp", 15))),
			"bonus_atk_mult": maxf(0.0, float(d.get("bonus_atk_mult", 0.0))),
			"bonus_hp_mult": maxf(0.0, float(d.get("bonus_hp_mult", 0.0))),
			"bonus_def_mult": maxf(0.0, float(d.get("bonus_def_mult", 0.0))),
			"flavor_note": str(d.get("flavor_note", "")),
			"mod_id": mod_id,
			"source_file": rel_file,
		},
		"error": "",
	}

func _parse_shop_file_dict(raw: Dictionary, mod_id: String, mod_dir: String, rel_file: String) -> Dictionary:
	if not raw.has("shop_id") or not (raw["shop_id"] is String):
		return {"ok": false, "data": {}, "error": "Thiếu trường chuỗi 'shop_id'"}
	var sid: String = str(raw["shop_id"]).strip_edges().to_lower()
	if sid == "shiba_seki_ramen":
		sid = "shiba_ramen"
	elif sid == "trinity_sweets_cafe":
		sid = "trinity_tea_sweets"
	elif sid == "gehenna_gourmet_stall":
		sid = "gehenna_spice_market"
	if sid.is_empty():
		return {"ok": false, "data": {}, "error": "Trường 'shop_id' không được rỗng"}
	for sk in ["name", "greeting", "zone_id"]:
		if raw.has(sk) and not (raw[sk] is String):
			return {"ok": false, "data": {}, "error": "Trường '%s' trong '%s' phải là String" % [sk, sid]}
	var clean_ui_theme: Dictionary = {}
	if raw.has("ui_theme"):
		if not (raw["ui_theme"] is Dictionary):
			return {"ok": false, "data": {}, "error": "Khối 'ui_theme' của '%s' phải là JSON Object" % sid}
		var ui_raw := raw["ui_theme"] as Dictionary
		var ui_str_keys: Array[String] = [
			"theme_resource_path", "accent_color", "panel_bg_color",
			"header_bg_color", "title_color", "badge_text",
			"header_title", "header_subtitle", "clerk_greeting",
			"banner_texture_path",
		]
		var color_keys: Array[String] = ["accent_color", "panel_bg_color", "header_bg_color", "title_color"]
		for uk in ui_str_keys:
			if ui_raw.has(uk):
				if not (ui_raw[uk] is String):
					return {"ok": false, "data": {}, "error": "Trường 'ui_theme.%s' của '%s' phải là String" % [uk, sid]}
				var uval: String = str(ui_raw[uk]).strip_edges()
				if color_keys.has(uk) and not uval.is_empty() and not Color.html_is_valid(uval):
					return {"ok": false, "data": {}, "error": "Màu 'ui_theme.%s' không hợp lệ: %s" % [uk, uval]}
				if (uk == "theme_resource_path" or uk == "banner_texture_path") and not uval.is_empty():
					if uval.is_relative_path() and not uval.begins_with("res://") and not uval.begins_with("user://"):
						var resolved_asset: String = mod_dir.path_join(uval)
						if FileAccess.file_exists(resolved_asset):
							uval = resolved_asset
				clean_ui_theme[uk] = uval
	var clean_items: Array[Dictionary] = []
	if raw.has("items"):
		if not (raw["items"] is Array):
			return {"ok": false, "data": {}, "error": "Trường 'items' của cửa hàng '%s' phải là mảng Array" % sid}
		for raw_it in (raw["items"] as Array):
			if not (raw_it is Dictionary):
				return {"ok": false, "data": {}, "error": "Mỗi phần tử trong 'items' phải là Dictionary"}
			var it := raw_it as Dictionary
			if not it.has("id") or not (it["id"] is String) or str(it["id"]).strip_edges().is_empty():
				return {"ok": false, "data": {}, "error": "Mỗi vật phẩm trong 'items' phải có trường chuỗi 'id' hợp lệ"}
			if not it.has("price") or not (it["price"] is int or it["price"] is float) or float(it["price"]) < 0.0:
				return {"ok": false, "data": {}, "error": "Vật phẩm '%s' phải có 'price' là số >= 0" % str(it["id"])}
			var iid: String = str(it["id"]).strip_edges()
			var cat: String = str(it.get("category", "MATERIAL")).strip_edges().to_upper()
			if cat.is_empty():
				cat = "MATERIAL"
			var excl: String = str(it.get("exclusive_school", "")).strip_edges().to_upper()
			var item_out: Dictionary = {
				"id": iid,
				"name": str(it.get("name", iid.replace("_", " ").capitalize())),
				"category": cat,
				"price": int(it["price"]),
				"description": str(it.get("description", "Vật phẩm cửa hàng từ Mod (%s)." % mod_id)),
				"exclusive_school": excl,
				"shop_ids": [sid],
				"mod_id": mod_id,
				"is_mod": true,
				"source_file": rel_file,
			}
			if it.has("bond_bonus") and (it["bond_bonus"] is int or it["bond_bonus"] is float):
				item_out["bond_bonus"] = maxi(0, int(it["bond_bonus"]))
			if it.has("buff") and it["buff"] is Dictionary:
				item_out["buff"] = (it["buff"] as Dictionary).duplicate(true)
			clean_items.append(item_out)
	return {
		"ok": true,
		"data": {
			"shop_id": sid,
			"name": str(raw.get("name", "")).strip_edges(),
			"greeting": str(raw.get("greeting", "")).strip_edges(),
			"zone_id": str(raw.get("zone_id", "")).strip_edges().to_lower(),
			"ui_theme": clean_ui_theme,
			"items": clean_items,
		},
		"error": "",
	}

func _parse_quest_dict(raw: Variant, mod_id: String, rel_file: String) -> Dictionary:
	if not (raw is Dictionary):
		return {"ok": false, "data": {}, "error": "Mỗi nhiệm vụ phải là JSON Object"}
	var d := raw as Dictionary
	if not d.has("quest_id") or not (d["quest_id"] is String) or str(d["quest_id"]).strip_edges().is_empty():
		return {"ok": false, "data": {}, "error": "Thiếu trường chuỗi 'quest_id'"}
	var qid: String = str(d["quest_id"]).strip_edges()
	if not d.has("giver_npc_id") or not (d["giver_npc_id"] is String) or str(d["giver_npc_id"]).strip_edges().is_empty():
		return {"ok": false, "data": {}, "error": "Nhiệm vụ '%s' thiếu trường chuỗi 'giver_npc_id'" % qid}
	if not d.has("title") or not (d["title"] is String) or str(d["title"]).strip_edges().is_empty():
		return {"ok": false, "data": {}, "error": "Nhiệm vụ '%s' thiếu trường chuỗi 'title'" % qid}
	if not d.has("objective_type") or not (d["objective_type"] is String):
		return {"ok": false, "data": {}, "error": "Nhiệm vụ '%s' thiếu 'objective_type'" % qid}
	var obj_type: String = str(d["objective_type"]).strip_edges().to_upper()
	if not VALID_QUEST_OBJECTIVES.has(obj_type):
		return {"ok": false, "data": {}, "error": "Nhiệm vụ '%s' có 'objective_type' không hợp lệ: %s" % [qid, obj_type]}
	var rep: String = str(d.get("repeatable", "DAILY")).strip_edges().to_upper()
	if not VALID_QUEST_REPEATABLES.has(rep):
		return {"ok": false, "data": {}, "error": "Nhiệm vụ '%s' có 'repeatable' không hợp lệ: %s" % [qid, rep]}
	var tcount: int = 1
	if d.has("target_count"):
		var tcv: Variant = d["target_count"]
		if not (tcv is int or tcv is float) or int(tcv) < 1:
			return {"ok": false, "data": {}, "error": "Nhiệm vụ '%s' có 'target_count' phải là số nguyên >= 1" % qid}
		tcount = int(tcv)
	var clean_rewards: Dictionary = {
		"credits": 0,
		"items": {},
		"bond_student_id": "",
		"bond_exp": 0,
	}
	if d.has("rewards"):
		if not (d["rewards"] is Dictionary):
			return {"ok": false, "data": {}, "error": "Trường 'rewards' của nhiệm vụ '%s' phải là Dictionary" % qid}
		var rw := d["rewards"] as Dictionary
		clean_rewards["credits"] = maxi(0, int(rw.get("credits", 0)))
		clean_rewards["bond_student_id"] = str(rw.get("bond_student_id", "")).strip_edges().to_lower()
		clean_rewards["bond_exp"] = maxi(0, int(rw.get("bond_exp", 0)))
		var clean_ritems: Dictionary = {}
		if rw.has("items") and rw["items"] is Dictionary:
			for raw_rk in (rw["items"] as Dictionary).keys():
				var rkid: String = str(raw_rk).strip_edges()
				var rkq: int = maxi(0, int((rw["items"] as Dictionary)[raw_rk]))
				if not rkid.is_empty() and rkq > 0:
					clean_ritems[rkid] = rkq
		clean_rewards["items"] = clean_ritems

	return {
		"ok": true,
		"data": {
			"quest_id": qid,
			"zone_id": str(d.get("zone_id", "")).strip_edges().to_lower(),
			"giver_npc_id": str(d["giver_npc_id"]).strip_edges().to_lower(),
			"title": str(d["title"]).strip_edges(),
			"description": str(d.get("description", "")).strip_edges(),
			"repeatable": rep,
			"objective_type": obj_type,
			"target_id": str(d.get("target_id", "*")).strip_edges(),
			"target_count": tcount,
			"rewards": clean_rewards,
			"mod_id": mod_id,
			"is_mod": true,
			"source_file": rel_file,
		},
		"error": "",
	}

func _load_pcks_in_dir(dir_path: String) -> Array[String]:
	var loaded: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return loaded
	var files: PackedStringArray = dir.get_files()
	files.sort()
	for file_name in files:
		if file_name.to_lower().ends_with(".pck"):
			var full_path: String = dir_path.path_join(file_name)
			if load_pck_package(full_path):
				loaded.append(full_path)
	return loaded

func _has_mod_contents(dir_path: String) -> bool:
	return (
		FileAccess.file_exists(dir_path.path_join("mod_info.json"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("students"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("furniture"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("zones"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("schedule"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("economy"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("shops"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("quests"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("audio/bgm"))
		or DirAccess.dir_exists_absolute(dir_path.path_join("packages"))
	)

func _has_pck_files(dir_path: String) -> bool:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return false
	for file_name in dir.get_files():
		if file_name.to_lower().ends_with(".pck"):
			return true
	return false

func _parse_skill_dict(skill_dict: Dictionary) -> SkillData:
	var skill := SkillData.new()
	skill.id = str(skill_dict.get("id", ""))
	skill.name = str(skill_dict.get("name", ""))
	skill.cost = int(skill_dict.get("cost", skill.cost))
	skill.cooldown = float(skill_dict.get("cooldown", skill.cooldown))
	skill.aoe_radius = float(skill_dict.get("aoe_radius", skill.aoe_radius))
	skill.effect_type = str(skill_dict.get("effect_type", ""))
	return skill

func _parse_json_dict(json_string: String) -> Variant:
	if json_string.strip_edges().is_empty():
		return null
	var json := JSON.new()
	var err := json.parse(json_string)
	if err != OK:
		return null
	if json.data is Dictionary:
		return json.data
	return null

func _read_text_file(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var content := file.get_as_text()
	file.close()
	return content

func _load_mod_settings() -> void:
	if settings_path.is_empty() or not FileAccess.file_exists(settings_path):
		return
	var parsed = _parse_json_dict(_read_text_file(settings_path))
	if parsed is Dictionary:
		for key in parsed:
			_mod_enabled_states[str(key)] = bool(parsed[key])

func _save_mod_settings() -> void:
	if settings_path.is_empty():
		return
	var dir_path := settings_path.get_base_dir()
	if not dir_path.is_empty() and not DirAccess.dir_exists_absolute(dir_path):
		var mk_err := DirAccess.make_dir_recursive_absolute(dir_path)
		if mk_err != OK:
			return
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_mod_enabled_states, "\t"))
	file.close()

func _get_event_bus() -> Node:
	if event_bus != null:
		return event_bus
	if is_inside_tree():
		return get_node_or_null("/root/EventBus")
	var loop := Engine.get_main_loop() as SceneTree
	if loop and loop.root:
		return loop.root.get_node_or_null("EventBus")
	return null

func _emit_mod_loaded(mod_id: String) -> void:
	var bus := _get_event_bus()
	if bus and bus.has_signal("mod_loaded"):
		bus.mod_loaded.emit(mod_id)
