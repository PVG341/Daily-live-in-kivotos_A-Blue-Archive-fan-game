# scripts/tools/PreviewAssetScanner.gd
class_name PreviewAssetScanner
extends RefCounted

## Editor-only utility for scanning, filtering, deduplicating, loading, and ground-aligning
## external BA test .glb models from D:/This PC/Project/BA_model/tests/Assets.

const DEFAULT_DEV_ASSETS_DIR: String = "D:/This PC/Project/BA_model/tests/Assets"

const _GLTF_MAGIC: int = 0x46546C67
const _GLTF_JSON_CHUNK: int = 0x4E4F534A

static func is_path_allowed(rel_path: String) -> bool:
	var norm := rel_path.replace("\\", "/")
	var low := norm.to_lower()
	if "/effect/" in low or low.begins_with("effect/"):
		return false
	var fname := norm.get_file().to_lower()
	if fname.begins_with("ol_") or fname.begins_with("fx_"):
		return false
	return fname.ends_with(".glb")

static func inspect_glb_header(disk_path: String) -> Dictionary:
	var empty_res := {"valid": false, "has_mesh": false, "mesh_count": 0, "has_texture": false, "tex_count": 0}
	var f := FileAccess.open(disk_path, FileAccess.READ)
	if f == null:
		return empty_res
	var flen: int = f.get_length()
	if flen < 20:
		f.close()
		return empty_res
	var magic: int = f.get_32()
	var _version: int = f.get_32()
	var _total_len: int = f.get_32()
	if magic != _GLTF_MAGIC:
		f.close()
		return empty_res
	var chunk_len: int = f.get_32()
	var chunk_type: int = f.get_32()
	if chunk_type != _GLTF_JSON_CHUNK or chunk_len <= 0 or 20 + chunk_len > flen:
		f.close()
		return empty_res
	var json_bytes := f.get_buffer(chunk_len)
	f.close()

	var parsed: Variant = JSON.parse_string(json_bytes.get_string_from_utf8())
	if not (parsed is Dictionary):
		return empty_res
	var gltf := parsed as Dictionary

	var mesh_count: int = 0
	var meshes_v: Variant = gltf.get("meshes", [])
	if meshes_v is Array:
		for m in (meshes_v as Array):
			if m is Dictionary:
				var prims: Variant = (m as Dictionary).get("primitives", [])
				if prims is Array and not (prims as Array).is_empty():
					mesh_count += 1

	var tex_count: int = 0
	var imgs_v: Variant = gltf.get("images", [])
	if imgs_v is Array:
		tex_count = (imgs_v as Array).size()
	var mats_v: Variant = gltf.get("materials", [])
	if mats_v is Array and tex_count == 0:
		for mt in (mats_v as Array):
			if mt is Dictionary:
				var pbr: Variant = (mt as Dictionary).get("pbrMetallicRoughness", {})
				if pbr is Dictionary and (pbr as Dictionary).has("baseColorTexture"):
					tex_count += 1

	return {
		"valid": true,
		"has_mesh": mesh_count > 0,
		"mesh_count": mesh_count,
		"has_texture": tex_count > 0,
		"tex_count": tex_count,
	}

static func dedup_key(rel_path: String) -> String:
	var norm := rel_path.replace("\\", "/")
	var dir_path := norm.get_base_dir().to_lower()
	var dir_parts := dir_path.split("/", false)
	if not dir_parts.is_empty():
		var last_seg := dir_parts[dir_parts.size() - 1]
		if last_seg == "prefab" or last_seg == "fbx":
			dir_parts.remove_at(dir_parts.size() - 1)
	var cat_dir := "/".join(dir_parts)

	var stem := norm.get_file().get_basename().to_lower()
	if stem.ends_with("_mesh"):
		stem = stem.substr(0, stem.length() - 5)
	if stem.length() > 2 and stem[stem.length() - 2] == "_" and stem[stem.length() - 1].is_valid_int():
		stem = stem.substr(0, stem.length() - 2)
	stem = stem.replace("my_hotsprings_01_", "my_hotsprings_")
	if "_mx/cafe/hotsprings/" in norm.to_lower():
		return "hotsprings|%s" % stem
	return "%s|%s" % [cat_dir, stem]

static func _candidate_score(entry: Dictionary) -> int:
	var score: int = 0
	if bool(entry.get("has_texture", false)):
		score += 100
	score += int(entry.get("tex_count", 0)) * 5
	var low := str(entry.get("rel_path", "")).to_lower()
	if "/prefab/" in low:
		score += 10
	elif "/fbx/" in low:
		score += 5
	else:
		score += 2
	var stem := str(entry.get("name", "")).get_basename().to_lower()
	if not stem.ends_with("_mesh") and not (stem.length() > 2 and stem[stem.length() - 2] == "_" and stem[stem.length() - 1].is_valid_int()):
		score += 2
	return score

static func _collect_glb_rel_paths(base_dir: String, rel_prefix: String, out: Array[String]) -> void:
	var cur_dir := base_dir.path_join(rel_prefix) if not rel_prefix.is_empty() else base_dir
	for fname in DirAccess.get_files_at(cur_dir):
		var rel := rel_prefix.path_join(fname) if not rel_prefix.is_empty() else fname
		if rel.to_lower().ends_with(".glb"):
			out.append(rel.replace("\\", "/"))
	for sub in DirAccess.get_directories_at(cur_dir):
		if sub.begins_with(".") or sub.to_lower() == "effect":
			continue
		var sub_rel := rel_prefix.path_join(sub) if not rel_prefix.is_empty() else sub
		_collect_glb_rel_paths(base_dir, sub_rel, out)

static func scan_dev_assets(base_dir: String = DEFAULT_DEV_ASSETS_DIR, require_editor: bool = true) -> Array[Dictionary]:
	if require_editor and not OS.has_feature("editor"):
		return []
	if base_dir.is_empty() or not DirAccess.dir_exists_absolute(base_dir):
		return []

	var raw_rels: Array[String] = []
	_collect_glb_rel_paths(base_dir, "", raw_rels)

	var buckets: Dictionary = {}
	for rel in raw_rels:
		if not is_path_allowed(rel):
			continue
		var full_path := base_dir.path_join(rel)
		var info := inspect_glb_header(full_path)
		if not bool(info.get("valid", false)) or not bool(info.get("has_mesh", false)):
			continue
		var entry := {
			"path": full_path,
			"rel_path": rel,
			"name": rel.get_file(),
			"has_texture": bool(info.get("has_texture", false)),
			"tex_count": int(info.get("tex_count", 0)),
			"mesh_count": int(info.get("mesh_count", 0)),
		}
		var key := dedup_key(rel)
		if not buckets.has(key):
			buckets[key] = entry
		else:
			var cur_best := buckets[key] as Dictionary
			if _candidate_score(entry) > _candidate_score(cur_best):
				buckets[key] = entry

	var results: Array[Dictionary] = []
	for k in buckets.keys():
		results.append(buckets[k] as Dictionary)
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("rel_path", "")) < str(b.get("rel_path", ""))
	)
	return results

static func strip_outline_and_fx_meshes(root_node: Node) -> int:
	var removed: int = 0
	var to_remove: Array[Node] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur != root_node:
			var low := str(cur.name).to_lower()
			if low.begins_with("ol_") or low.begins_with("fx_"):
				to_remove.append(cur)
				continue
		for ch in cur.get_children():
			stack.append(ch)
	for n in to_remove:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
			removed += 1
	return removed

static func load_glb_instance(disk_path: String, strip_ol_children: bool = true) -> Node3D:
	if disk_path.is_empty() or not FileAccess.file_exists(disk_path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(disk_path, state) != OK:
		return null
	var generated := doc.generate_scene(state)
	if generated == null:
		return null

	var wrapper := Node3D.new()
	wrapper.name = disk_path.get_file().get_basename()
	wrapper.add_child(generated)
	if strip_ol_children:
		strip_outline_and_fx_meshes(wrapper)

	if not _has_any_mesh(wrapper):
		wrapper.free()
		return null
	return wrapper

static func _has_any_mesh(node: Node) -> bool:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			return true
		for ch in cur.get_children():
			stack.append(ch)
	return false

static func is_likely_z_up_hotsprings(rel_path: String, wrapper: Node3D) -> bool:
	var low := rel_path.replace("\\", "/").to_lower()
	if "woodenbathtub" in low and "/fbx/" in low and "my_hotsprings_woodenbathtub" in low:
		return false
	if "_mx/cafe/hotsprings/" in low and not low.ends_with("hotspringsbg.glb"):
		var raw_aabb := compute_combined_aabb(wrapper)
		# Detect Max Z-up exports (tall Z / zero Z base or negative Y base).
		if absf(raw_aabb.position.z) < 0.05 or raw_aabb.position.z < -0.15:
			return true
	return false

static func compute_combined_aabb(root_node: Node3D) -> AABB:
	var has_aabb: bool = false
	var combined := AABB()
	var inv_root: Transform3D = root_node.global_transform.affine_inverse() if root_node.is_inside_tree() else _local_chain_to(root_node, root_node).affine_inverse()
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null and mi.visible:
				var local_aabb: AABB = mi.mesh.get_aabb()
				var xform: Transform3D = (inv_root * mi.global_transform) if root_node.is_inside_tree() and mi.is_inside_tree() else _local_chain_to(mi, root_node)
				for idx in range(8):
					var corner: Vector3 = xform * local_aabb.get_endpoint(idx)
					if not has_aabb:
						combined = AABB(corner, Vector3.ZERO)
						has_aabb = true
					else:
						combined = combined.expand(corner)
	return combined

static func _local_chain_to(node: Node3D, stop_at: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != stop_at:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform

static func align_node_to_ground(wrapper: Node3D, z_up_fix: bool = false, center_xz: bool = true, target_y: float = 0.0) -> AABB:
	if wrapper == null or wrapper.get_child_count() == 0:
		return AABB()
	var inner := wrapper.get_child(0) as Node3D
	if inner != null:
		inner.position = Vector3.ZERO
		inner.rotation_degrees = Vector3(-90.0, 0.0, 0.0) if z_up_fix else Vector3.ZERO
	var aabb := compute_combined_aabb(wrapper)
	if inner != null:
		var dx: float = -(aabb.position.x + aabb.size.x * 0.5) if center_xz else 0.0
		var dz: float = -(aabb.position.z + aabb.size.z * 0.5) if center_xz else 0.0
		var dy: float = target_y - aabb.position.y
		inner.position = Vector3(dx, dy, dz)
	return compute_combined_aabb(wrapper)
