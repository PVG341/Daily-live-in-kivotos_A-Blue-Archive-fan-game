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
	"models",
	"skins",
	"audio",
]

const VALID_SCHEDULE_SESSIONS: Array[String] = ["MORNING", "AFTERNOON", "EVENING", "NIGHT"]
const DEFAULT_FREQUENT_SESSIONS: Array[String] = ["MORNING", "AFTERNOON", "EVENING"]

var mod_root_dir: String = ""
var settings_path: String = DEFAULT_MOD_SETTINGS_PATH
var event_bus: Node = null

var loaded_mods: Array[Dictionary] = []
var loaded_students: Dictionary = {}
var loaded_furniture: Dictionary = {}
var loaded_zones: Dictionary = {}
var loaded_student_extras: Dictionary = {}
var loaded_schedule_rules: Array[Dictionary] = []
var mod_conflicts: Array[Dictionary] = []
var mod_errors: Array[Dictionary] = []
var _mod_enabled_states: Dictionary = {}
var _mounted_pcks: Dictionary = {}
var _student_owners: Dictionary = {}
var _furniture_owners: Dictionary = {}
var _zone_owners: Dictionary = {}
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
	mod_conflicts.clear()
	mod_errors.clear()
	_student_owners.clear()
	_furniture_owners.clear()
	_zone_owners.clear()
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

	var bgm_dirs: Array[String] = []
	var mod_bgm_dir: String = mod_dir.path_join("audio/bgm")
	if DirAccess.dir_exists_absolute(mod_bgm_dir):
		bgm_dirs.append(mod_bgm_dir)

	mod_meta["students"] = loaded_student_ids
	mod_meta["furniture"] = loaded_furniture_ids
	mod_meta["zones"] = loaded_zone_ids
	mod_meta["schedule_rules"] = loaded_schedule_rule_ids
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
	var ses_res: Dictionary = _normalize_schedule_sessions(d.get("sessions", null), DEFAULT_FREQUENT_SESSIONS)
	if not bool(ses_res.get("ok", false)):
		return {"ok": false, "data": {}, "error": str(ses_res.get("error", ""))}
	return {
		"ok": true,
		"data": {
			"rule_type": "frequent_visitor",
			"student_id": sid,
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
