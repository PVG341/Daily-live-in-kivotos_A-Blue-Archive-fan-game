# scripts/core/ModelAssetLoader.gd
class_name ModelAssetLoader
extends RefCounted

## Dual-source GLB loader with PackedScene RAM cache (0 orphan nodes), combat pre-warming,
## editor-only fallback to developer's external BA_model folder, and safe clean-repo fallback.

const EDITOR_DEV_CHIBI_DIR: String = "D:/This PC/Project/BA_model/chibi Models"
const MOD_PACK_MODELS_RES_DIR: String = "res://mods/ba_chibi_pack/models"
const MOD_GENERIC_MODELS_RES_DIR: String = "res://mods/models"

const LOOPING_ANIMATIONS: Array[String] = [
	"Cafe_Idle",
	"Cafe_Walk",
	"Normal_Idle",
	"Stand_Idle",
	"Move_Ing",
	"Formation_Idle",
	"Victory_End",
]

const STUDENT_SKIN_GLB_MAP: Dictionary = {
	"hoshino": {
		"default": "Hoshino.glb",
		"casual": "Hoshino (Swimsuit).glb",
		"tactical": "Hoshino (Battle).glb",
	},
	"shiroko": {
		"default": "Shiroko.glb",
		"casual": "Shiroko (Riding).glb",
		"tactical": "Shiroko (Swimsuit).glb",
	},
	"serika": {
		"default": "Serika.glb",
		"casual": "Serika (New Year).glb",
		"tactical": "Serika (Swimsuit).glb",
	},
	"hanae": {
		"default": "Hanae.glb",
		"casual": "Hanae (Christmas).glb",
		"tactical": "Hanae.glb",
	},
	"hibiki": {
		"default": "Hibiki.glb",
		"casual": "Hibiki (Cheerleader).glb",
		"tactical": "Hibiki.glb",
	},
	"serina": {
		"default": "Serina.glb",
		"casual": "Serina (Christmas).glb",
		"tactical": "Serina.glb",
	},
	"nonomi": {
		"default": "Nonomi.glb",
		"casual": "Nonomi (Swimsuit).glb",
		"tactical": "Nonomi.glb",
	},
	"ayane": {
		"default": "Ayane.glb",
		"casual": "Ayane (Swimsuit).glb",
		"tactical": "Ayane.glb",
	},
	"yuuka": {
		"default": "Yuuka.glb",
		"casual": "Yuuka (Sportswear).glb",
		"tactical": "Yuuka (Pajama).glb",
	},
	"kazusa": {
		"default": "Kazusa.glb",
		"casual": "Kazusa (Band).glb",
		"tactical": "Kazusa.glb",
	},
	"hina": {
		"default": "Hina.glb",
		"casual": "Hina (Swimsuit).glb",
		"tactical": "Hina (Dress).glb",
	},
	"haruna": {
		"default": "Haruna.glb",
		"casual": "Haruna (Sportswear).glb",
		"tactical": "Haruna (New Year).glb",
	},
	"arona": {
		"default": "Arona.glb",
		"casual": "Arona.glb",
	},
	"plana": {
		"default": "Plana.glb",
		"tactical": "Plana.glb",
	},
}

const ENEMY_GLB_MAP: Dictionary = {
	"GRUNT": "Mutsuki.glb",
	"ELITE": "Kayoko.glb",
	"SHIELD_HEAVY": "Haruka.glb",
	"SNIPER": "Aru.glb",
	"THIRD_PARTY": "Neru.glb",
	"HIDDEN_BOSS": "Hina.glb",
	"BOSS": "Shiroko＊Terror.glb",
}

const META_CACHE_KEY: StringName = &"_schale_glb_packed_cache"

## Fallback cache only when no SceneTree MainLoop exists; active runs store cache in SceneTree.root metadata.
static var _fallback_cache: Dictionary = {}
## Locks D:/ disk probe strictly to Editor/Dev runs unless overridden in tests.
static var allow_editor_dev_dir: bool = true
## Test toggle to verify zero-error Proxy fallback on a clean GitHub checkout without mods/.
static var simulate_clean_repo: bool = false

static func _get_cache_dict(create_if_missing: bool = true) -> Dictionary:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var root_win: Window = (ml as SceneTree).root
		if root_win.has_meta(META_CACHE_KEY):
			var existing: Variant = root_win.get_meta(META_CACHE_KEY)
			if existing is Dictionary:
				return existing as Dictionary
		if not create_if_missing:
			return {}
		var created: Dictionary = {}
		root_win.set_meta(META_CACHE_KEY, created)
		return created
	return _fallback_cache

static func get_student_glb_filename(student_id: String, skin_id: String = "default", student_name_hint: String = "") -> String:
	var clean_id: String = student_id.strip_edges().to_lower()
	var clean_skin: String = skin_id.strip_edges().to_lower()
	if clean_skin.is_empty():
		clean_skin = "default"
	if STUDENT_SKIN_GLB_MAP.has(clean_id):
		var map: Dictionary = STUDENT_SKIN_GLB_MAP[clean_id]
		if map.has(clean_skin):
			return str(map[clean_skin])
		return str(map.get("default", ""))
	if not student_name_hint.strip_edges().is_empty():
		return "%s.glb" % student_name_hint.strip_edges()
	if not clean_id.is_empty():
		return "%s.glb" % clean_id.capitalize()
	return ""

static func get_enemy_glb_filename(enemy_type: String, is_boss: bool = false) -> String:
	if is_boss:
		return str(ENEMY_GLB_MAP.get("BOSS", "Shiroko＊Terror.glb"))
	var key: String = enemy_type.strip_edges().to_upper()
	if ENEMY_GLB_MAP.has(key):
		return str(ENEMY_GLB_MAP[key])
	return str(ENEMY_GLB_MAP.get("GRUNT", "Mutsuki.glb"))

static func resolve_glb_path(filename: String) -> String:
	if simulate_clean_repo or filename.strip_edges().is_empty():
		return ""
	var clean_name: String = filename.strip_edges()

	# 1. Explicit full or res:// path passed directly
	if clean_name.begins_with("res://") or clean_name.contains(":/") or clean_name.begins_with("/"):
		if clean_name.begins_with("res://"):
			if ResourceLoader.exists(clean_name) or FileAccess.file_exists(clean_name):
				return clean_name
		elif FileAccess.file_exists(clean_name):
			return clean_name
		return ""

	# 2. Primary bundled/pck mod locations (res://mods/ba_chibi_pack/models & res://mods/models)
	for res_dir in [MOD_PACK_MODELS_RES_DIR, MOD_GENERIC_MODELS_RES_DIR]:
		var candidate_res: String = "%s/%s" % [res_dir, clean_name]
		if ResourceLoader.exists(candidate_res) or FileAccess.file_exists(candidate_res):
			return candidate_res

	# 3. Exported build relative external mods/ directory (<game_dir>/mods/...)
	if not OS.has_feature("editor"):
		var exe_dir: String = OS.get_executable_path().get_base_dir()
		for rel_dir in ["mods/ba_chibi_pack/models", "mods/models"]:
			var ext_path: String = exe_dir.path_join(rel_dir).path_join(clean_name)
			if FileAccess.file_exists(ext_path):
				return ext_path

	# 4. Editor/Dev-only secondary lookup in developer's local chibi library
	# Locked out of exported .exe builds so missing D:/ drives (DVD/sleeping HDD) never hang Windows I/O.
	if OS.has_feature("editor") and allow_editor_dev_dir:
		var dev_path: String = EDITOR_DEV_CHIBI_DIR.path_join(clean_name)
		if FileAccess.file_exists(dev_path):
			return dev_path

	return ""

static func get_or_load_packed_glb(resolved_path: String, apply_toon: bool = true) -> PackedScene:
	if simulate_clean_repo or resolved_path.is_empty():
		return null
	var cache: Dictionary = _get_cache_dict(true)
	var cache_key: String = "%s|toon=%s" % [resolved_path, str(apply_toon)]
	if cache.has(cache_key):
		var cached: Variant = cache[cache_key]
		if cached is PackedScene:
			return cached as PackedScene

	var loaded_root: Node = null
	if resolved_path.begins_with("res://") and ResourceLoader.exists(resolved_path):
		var res_scene := ResourceLoader.load(resolved_path) as PackedScene
		if res_scene != null:
			loaded_root = res_scene.instantiate()

	if loaded_root == null:
		var disk_path: String = ProjectSettings.globalize_path(resolved_path) if resolved_path.begins_with("res://") else resolved_path
		if not FileAccess.file_exists(disk_path):
			return null
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err: Error = doc.append_from_file(disk_path, state)
		if err != OK:
			return null
		loaded_root = doc.generate_scene(state)

	if loaded_root == null:
		return null

	loaded_root.scene_file_path = ""
	var wrapper := Node3D.new()
	wrapper.name = "ChibiGLBRoot"
	wrapper.add_child(loaded_root)
	_normalize_loaded_model(wrapper, loaded_root, apply_toon)
	_assign_owner_recursive(wrapper, wrapper)

	var packed := PackedScene.new()
	var pack_err: Error = packed.pack(wrapper)
	wrapper.free()
	if pack_err != OK:
		return null

	cache[cache_key] = packed
	return packed

static func instantiate_by_filename(filename: String, apply_toon: bool = true) -> Node3D:
	var resolved: String = resolve_glb_path(filename)
	if resolved.is_empty():
		return null
	var packed: PackedScene = get_or_load_packed_glb(resolved, apply_toon)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	return inst

static func instantiate_student_model(
	student_id: String,
	skin_id: String = "default",
	student_name_hint: String = "",
	explicit_path: String = ""
) -> Node3D:
	if simulate_clean_repo:
		return null
	var apply_toon: bool = _should_apply_toon()
	if not explicit_path.is_empty() and explicit_path != "res://assets/placeholders/placeholder_normal.glb" and explicit_path != "res://assets/placeholders/placeholder_chibi.glb":
		var exp_inst: Node3D = instantiate_by_filename(explicit_path, apply_toon)
		if exp_inst != null:
			return exp_inst
	var fname: String = get_student_glb_filename(student_id, skin_id, student_name_hint)
	var inst: Node3D = instantiate_by_filename(fname, apply_toon)
	if inst == null and skin_id != "default":
		var default_fname: String = get_student_glb_filename(student_id, "default", student_name_hint)
		inst = instantiate_by_filename(default_fname, apply_toon)
	return inst

static func instantiate_enemy_model(enemy_type: String, is_boss: bool = false) -> Node3D:
	if simulate_clean_repo:
		return null
	var fname: String = get_enemy_glb_filename(enemy_type, is_boss)
	return instantiate_by_filename(fname, _should_apply_toon())

static func prewarm_student_list(student_ids: Array, save_mgr: Node = null) -> int:
	if simulate_clean_repo:
		return 0
	var warmed: int = 0
	var toon: bool = _should_apply_toon()
	for raw_id in student_ids:
		var sid: String = str(raw_id)
		if sid.is_empty():
			continue
		var skin_id: String = "default"
		if save_mgr != null and save_mgr.has_method(&"get_student_skin"):
			skin_id = str(save_mgr.call(&"get_student_skin", sid))
		var fname: String = get_student_glb_filename(sid, skin_id)
		var resolved: String = resolve_glb_path(fname)
		if resolved.is_empty() and skin_id != "default":
			resolved = resolve_glb_path(get_student_glb_filename(sid, "default"))
		if not resolved.is_empty() and get_or_load_packed_glb(resolved, toon) != null:
			warmed += 1
	return warmed

static func prewarm_combat_models(
	striker_ids: Array,
	special_ids: Array = [],
	include_enemies: bool = true,
	save_mgr: Node = null
) -> int:
	if simulate_clean_repo:
		return 0
	var warmed: int = prewarm_student_list(striker_ids, save_mgr)
	warmed += prewarm_student_list(special_ids, save_mgr)
	if include_enemies:
		var toon: bool = _should_apply_toon()
		var seen_files: Dictionary = {}
		for etype in ENEMY_GLB_MAP:
			var fname: String = str(ENEMY_GLB_MAP[etype])
			if seen_files.has(fname):
				continue
			seen_files[fname] = true
			var resolved: String = resolve_glb_path(fname)
			if not resolved.is_empty() and get_or_load_packed_glb(resolved, toon) != null:
				warmed += 1
	return warmed

static func is_filename_cached(filename: String) -> bool:
	var resolved: String = resolve_glb_path(filename)
	if resolved.is_empty():
		return false
	var cache: Dictionary = _get_cache_dict(false)
	for key in cache.keys():
		if str(key).begins_with(resolved + "|"):
			return true
	return false

static func get_cache_size() -> int:
	return _get_cache_dict(false).size()

static func clear_cache() -> void:
	_fallback_cache.clear()
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var root_win: Window = (ml as SceneTree).root
		if root_win.has_meta(META_CACHE_KEY):
			var d: Variant = root_win.get_meta(META_CACHE_KEY)
			if d is Dictionary:
				(d as Dictionary).clear()
			root_win.remove_meta(META_CACHE_KEY)

static func _should_apply_toon() -> bool:
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		var sm := loop.root.get_node_or_null("SettingsManager")
		if sm != null and &"bloom_enabled" in sm:
			return true
	return true

static func _normalize_loaded_model(wrapper: Node3D, loaded_root: Node, apply_toon: bool) -> void:
	if loaded_root is Node3D:
		var r3d := loaded_root as Node3D
		r3d.position = Vector3.ZERO
		# Verify eye bone faces +Z in local coordinates; rotate PI if reversed (-Z).
		var skel := loaded_root.find_child("Skeleton3D", true, false) as Skeleton3D
		if skel != null:
			var eye_idx: int = skel.find_bone("Bip001 eye_L")
			if eye_idx < 0:
				eye_idx = skel.find_bone("Bip001 Head")
			if eye_idx >= 0:
				var eye_z: float = skel.get_bone_global_pose(eye_idx).origin.z
				if eye_z < -0.02:
					r3d.rotation.y = PI

	var stack: Array[Node] = [wrapper]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if cur is AnimationPlayer:
			var ap := cur as AnimationPlayer
			for anim_name in LOOPING_ANIMATIONS:
				if ap.has_animation(anim_name):
					var anim: Animation = ap.get_animation(anim_name)
					if anim != null:
						anim.loop_mode = Animation.LOOP_LINEAR
		elif cur is MeshInstance3D and apply_toon:
			var mi := cur as MeshInstance3D
			if mi.mesh != null and not mi.name.begins_with("Mouth_"):
				for s in range(mi.mesh.get_surface_count()):
					var mat: Material = mi.get_active_material(s)
					if mat is BaseMaterial3D:
						var bm := mat as BaseMaterial3D
						if bm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and bm.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
							var dup := bm.duplicate() as BaseMaterial3D
							dup.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
							dup.specular_mode = BaseMaterial3D.SPECULAR_TOON
							dup.roughness = maxf(dup.roughness, 0.75)
							mi.set_surface_override_material(s, dup)

static func _assign_owner_recursive(node: Node, owner_root: Node) -> void:
	node.scene_file_path = ""
	for ch in node.get_children():
		ch.scene_file_path = ""
		ch.owner = owner_root
		_assign_owner_recursive(ch, owner_root)
