# scripts/tools/ShaderPreviewStage.gd
class_name ShaderPreviewStage
extends Node3D

const CelShadingApplierScript := preload("res://scripts/core/CelShadingApplier.gd")
const HubLightingControllerScript := preload("res://scripts/hub/HubLightingController.gd")
const FurnitureMeshFactoryScript := preload("res://scripts/hub/FurnitureMeshFactory.gd")
const ModelAssetLoaderScript := preload("res://scripts/core/ModelAssetLoader.gd")

const _TOD_CYCLE: Array[String] = ["MORNING", "AFTERNOON", "EVENING", "NIGHT"]

var current_preset: String = "HIGH"
var current_tod: String = "MORNING"
var cel_enabled: bool = true

var world_env: WorldEnvironment = null
var dir_light: DirectionalLight3D = null
var lighting_controller: HubLightingControllerScript = null
var architecture_root: Node3D = null
var foliage_root: Node3D = null
var character_root: Node3D = null
var preview_camera: Camera3D = null
var _status_label: Label = null
var _built: bool = false

func _ready() -> void:
	_build_stage()
	apply_preview_state(current_preset, current_tod, cel_enabled, 0.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		match k:
			KEY_1:
				apply_preview_state("LOW", current_tod, cel_enabled)
			KEY_2:
				apply_preview_state("MEDIUM", current_tod, cel_enabled)
			KEY_3:
				apply_preview_state("HIGH", current_tod, cel_enabled)
			KEY_T:
				var idx: int = _TOD_CYCLE.find(current_tod)
				var next_tod: String = _TOD_CYCLE[(idx + 1) % _TOD_CYCLE.size()]
				apply_preview_state(current_preset, next_tod, cel_enabled)
			KEY_C:
				apply_preview_state(current_preset, current_tod, not cel_enabled)

func _build_stage() -> void:
	if _built:
		return
	_built = true

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	world_env.environment = env
	add_child(world_env)

	dir_light = DirectionalLight3D.new()
	dir_light.name = "DirectionalLight3D"
	dir_light.shadow_enabled = true
	add_child(dir_light)

	lighting_controller = HubLightingControllerScript.new()
	lighting_controller.name = "HubLightingController"
	add_child(lighting_controller)
	lighting_controller.bind_scene(self)

	_build_architecture()
	_build_foliage()
	_build_character()

	preview_camera = Camera3D.new()
	preview_camera.name = "PreviewCamera"
	preview_camera.fov = 44.0
	preview_camera.far = 450.0
	add_child(preview_camera)
	preview_camera.look_at_from_position(Vector3(3.4, 2.35, 7.6), Vector3(-0.35, 1.15, -1.2), Vector3.UP)
	preview_camera.current = true

	var hud := CanvasLayer.new()
	hud.name = "PreviewHUD"
	add_child(hud)
	_status_label = Label.new()
	_status_label.position = Vector2(18.0, 14.0)
	_status_label.add_theme_font_size_override(&"font_size", 16)
	hud.add_child(_status_label)

func _build_architecture() -> void:
	architecture_root = Node3D.new()
	architecture_root.name = "ArchitectureRoot"
	add_child(architecture_root)

	var mat_stone := StandardMaterial3D.new()
	mat_stone.albedo_color = Color(0.84, 0.82, 0.78)
	var mat_walkway := StandardMaterial3D.new()
	mat_walkway.albedo_color = Color(0.70, 0.74, 0.80)
	var mat_cream := StandardMaterial3D.new()
	mat_cream.albedo_color = Color(0.95, 0.92, 0.86)
	var mat_kivotos_blue := StandardMaterial3D.new()
	mat_kivotos_blue.albedo_color = Color(0.18, 0.56, 0.88)

	var ground := CSGBox3D.new()
	ground.name = "CourtyardFloor"
	ground.size = Vector3(44.0, 0.3, 44.0)
	ground.position = Vector3(0.0, -0.15, -2.0)
	ground.material = mat_stone
	architecture_root.add_child(ground)

	var walkway := CSGBox3D.new()
	walkway.name = "StoneWalkway"
	walkway.size = Vector3(4.2, 0.04, 18.0)
	walkway.position = Vector3(-0.4, 0.02, 1.0)
	walkway.material = mat_walkway
	architecture_root.add_child(walkway)

	var arch_l := CSGBox3D.new()
	arch_l.name = "ArchPillar_L"
	arch_l.size = Vector3(0.9, 3.6, 0.9)
	arch_l.position = Vector3(-2.6, 1.8, -3.4)
	arch_l.material = mat_cream
	architecture_root.add_child(arch_l)

	var arch_r := CSGBox3D.new()
	arch_r.name = "ArchPillar_R"
	arch_r.size = Vector3(0.9, 3.6, 0.9)
	arch_r.position = Vector3(1.8, 1.8, -3.4)
	arch_r.material = mat_cream
	architecture_root.add_child(arch_r)

	var arch_top := CSGBox3D.new()
	arch_top.name = "ArchLintel"
	arch_top.size = Vector3(5.8, 0.75, 1.05)
	arch_top.position = Vector3(-0.4, 3.85, -3.4)
	arch_top.material = mat_kivotos_blue
	architecture_root.add_child(arch_top)

	var cyl_p := CSGCylinder3D.new()
	cyl_p.name = "AccentColumn"
	cyl_p.radius = 0.38
	cyl_p.height = 3.2
	cyl_p.position = Vector3(-4.2, 1.6, -2.6)
	cyl_p.material = mat_cream
	architecture_root.add_child(cyl_p)

	var distant_tower := CSGBox3D.new()
	distant_tower.name = "DistantHorizonBlock"
	distant_tower.size = Vector3(16.0, 9.0, 6.0)
	distant_tower.position = Vector3(-12.0, 4.5, -62.0)
	distant_tower.material = mat_cream
	architecture_root.add_child(distant_tower)

	var glass_mi := MeshInstance3D.new()
	glass_mi.name = "TranslucentGlassPane"
	var glass_box := BoxMesh.new()
	glass_box.size = Vector3(1.4, 2.2, 0.08)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.45, 0.80, 0.98, 0.38)
	glass_box.material = glass_mat
	glass_mi.mesh = glass_box
	glass_mi.position = Vector3(3.1, 1.1, -2.2)
	architecture_root.add_child(glass_mi)

	var neon_mi := MeshInstance3D.new()
	neon_mi.name = "EmissiveSignBar"
	var neon_box := BoxMesh.new()
	neon_box.size = Vector3(3.2, 0.22, 0.14)
	var neon_mat := StandardMaterial3D.new()
	neon_mat.albedo_color = Color(0.32, 0.92, 1.0)
	neon_mat.emission_enabled = true
	neon_mat.emission = Color(0.32, 0.92, 1.0)
	neon_mat.emission_energy_multiplier = 2.4
	neon_box.material = neon_mat
	neon_mi.mesh = neon_box
	neon_mi.position = Vector3(-0.4, 3.85, -2.85)
	architecture_root.add_child(neon_mi)

	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.46, 0.30, 0.19)
	var trunk_mi := MeshInstance3D.new()
	trunk_mi.name = "StylizedTreeTrunk"
	var trunk_cyl := CylinderMesh.new()
	trunk_cyl.top_radius = 0.22
	trunk_cyl.bottom_radius = 0.34
	trunk_cyl.height = 2.1
	trunk_cyl.material = bark_mat
	trunk_mi.mesh = trunk_cyl
	trunk_mi.position = Vector3(2.35, 1.05, -0.4)
	architecture_root.add_child(trunk_mi)

func _build_foliage() -> void:
	foliage_root = Node3D.new()
	foliage_root.name = "FoliageRoot"
	add_child(foliage_root)

	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.28, 0.64, 0.32)

	var canopy_specs: Array[Dictionary] = [
		{"name": "TreeLeaf_Center", "r": 0.95, "pos": Vector3(2.35, 2.35, -0.4)},
		{"name": "TreeLeaf_Left", "r": 0.72, "pos": Vector3(1.75, 2.08, -0.15)},
		{"name": "TreeLeaf_Right", "r": 0.68, "pos": Vector3(2.92, 2.12, -0.60)},
		{"name": "TreeLeaf_Crown", "r": 0.64, "pos": Vector3(2.38, 2.95, -0.35)},
	]
	for spec in canopy_specs:
		var mi := MeshInstance3D.new()
		mi.name = str(spec["name"])
		var sph := SphereMesh.new()
		sph.radius = float(spec["r"])
		sph.height = float(spec["r"]) * 2.0
		sph.radial_segments = 24
		sph.rings = 16
		sph.material = leaf_mat
		mi.mesh = sph
		mi.position = spec["pos"] as Vector3
		mi.add_to_group(&"foliage")
		mi.set_meta(&"is_foliage", true)
		mi.set_meta(&"foliage_root_color", Color(0.15, 0.42, 0.24))
		mi.set_meta(&"foliage_tip_color", Color(0.62, 0.88, 0.36))
		foliage_root.add_child(mi)

	var grass_left := _build_grass_patch_mesh(Vector3(-2.6, 0.0, 1.3), 18, 2.4, 2.2)
	grass_left.name = "GrassPatch_Left"
	foliage_root.add_child(grass_left)

	var grass_right := _build_grass_patch_mesh(Vector3(2.2, 0.0, 1.6), 16, 2.2, 2.0)
	grass_right.name = "GrassPatch_Right"
	foliage_root.add_child(grass_right)

	var hedge := CSGBox3D.new()
	hedge.name = "HedgeRow_Preview"
	hedge.size = Vector3(4.0, 1.15, 0.95)
	hedge.position = Vector3(-4.6, 0.575, 0.6)
	var hedge_mat := StandardMaterial3D.new()
	hedge_mat.albedo_color = Color(0.22, 0.50, 0.28)
	hedge.material = hedge_mat
	foliage_root.add_child(hedge)

	var ficus := FurnitureMeshFactoryScript.build_furniture_node("potted_ficus", Vector2i(1, 1), false)
	ficus.position = Vector3(1.15, 0.0, -2.0)
	foliage_root.add_child(ficus)

func _build_grass_patch_mesh(origin_pos: Vector3, clump_count: int, spread_x: float, spread_z: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(origin_pos.x * 131.0 + origin_pos.z * 37.0)) + 42

	for c in range(clump_count):
		var cx: float = rng.randf_range(-spread_x * 0.5, spread_x * 0.5)
		var cz: float = rng.randf_range(-spread_z * 0.5, spread_z * 0.5)
		for b in range(5):
			var angle: float = rng.randf_range(0.0, TAU)
			var base_off := Vector3(cos(angle) * 0.09, 0.0, sin(angle) * 0.09)
			var right_dir := Vector3(cos(angle + PI * 0.5), 0.0, sin(angle + PI * 0.5))
			var lean_dir := Vector3(cos(angle), 0.0, sin(angle))
			var h_max: float = rng.randf_range(0.55, 0.95)
			var base_w: float = rng.randf_range(0.055, 0.085)
			var segs: int = 3
			var norm := (Vector3.UP * 0.72 + lean_dir * 0.28).normalized()

			for s in range(segs):
				var t0: float = float(s) / float(segs)
				var t1: float = float(s + 1) / float(segs)
				var w0: float = base_w * (1.0 - t0)
				var w1: float = base_w * (1.0 - t1)
				var c0 := Vector3(cx, 0.0, cz) + base_off + Vector3(0.0, t0 * h_max, 0.0) + lean_dir * (t0 * t0 * 0.14)
				var c1 := Vector3(cx, 0.0, cz) + base_off + Vector3(0.0, t1 * h_max, 0.0) + lean_dir * (t1 * t1 * 0.14)

				var p0l := c0 - right_dir * w0
				var p0r := c0 + right_dir * w0
				var p1l := c1 - right_dir * w1
				var p1r := c1 + right_dir * w1

				st.set_normal(norm)
				st.add_vertex(p0l)
				st.set_normal(norm)
				st.add_vertex(p0r)
				st.set_normal(norm)
				st.add_vertex(p1r)

				if w1 > 0.0005:
					st.set_normal(norm)
					st.add_vertex(p0l)
					st.set_normal(norm)
					st.add_vertex(p1r)
					st.set_normal(norm)
					st.add_vertex(p1l)

	var mesh := st.commit()
	var grass_mat := StandardMaterial3D.new()
	grass_mat.albedo_color = Color(0.24, 0.62, 0.28)
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, grass_mat)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = origin_pos
	mi.add_to_group(&"foliage")
	mi.set_meta(&"is_foliage", true)
	mi.set_meta(&"foliage_root_color", Color(0.14, 0.42, 0.24))
	mi.set_meta(&"foliage_tip_color", Color(0.66, 0.90, 0.36))
	return mi

func _build_character() -> void:
	character_root = Node3D.new()
	character_root.name = "CharacterRoot"
	character_root.position = Vector3(-0.7, 0.0, 0.55)
	character_root.rotation_degrees = Vector3(0.0, 22.0, 0.0)
	add_child(character_root)

	var hoshino := ModelAssetLoaderScript.instantiate_student_model("hoshino", "default", "HoshinoPreview")
	if hoshino != null:
		hoshino.scale = Vector3.ONE * 1.15
		character_root.add_child(hoshino)
		var ap := _find_anim_player(hoshino)
		if ap != null:
			var target_anim := _pick_idle_anim(ap)
			if not target_anim.is_empty():
				ap.play(target_anim)
				ap.seek(0.25, true)
				ap.speed_scale = 0.0
	else:
		var fallback := MeshInstance3D.new()
		fallback.name = "HoshinoFallback"
		var cap := CapsuleMesh.new()
		cap.radius = 0.25
		cap.height = 1.1
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.96, 0.72, 0.82)
		cap.material = cmat
		fallback.mesh = cap
		fallback.position = Vector3(0.0, 0.55, 0.0)
		character_root.add_child(fallback)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func _pick_idle_anim(ap: AnimationPlayer) -> String:
	for anim_id in ap.get_animation_list():
		if str(anim_id).ends_with("Cafe_Idle"):
			return str(anim_id)
	var list := ap.get_animation_list()
	return str(list[0]) if not list.is_empty() else ""

class _PreviewSettingsProxy extends Node:
	var active_preset: String = "HIGH"
	var bloom_enabled: bool = true
	var dof_enabled: bool = true
	var shadow_tier: int = 3

func apply_preview_state(preset: String, tod: String = "MORNING", cel_on: bool = true, wind_time_offset: float = 0.0) -> void:
	current_preset = preset.strip_edges().to_upper()
	if not (current_preset in ["LOW", "MEDIUM", "HIGH"]):
		current_preset = "HIGH"
	current_tod = tod.strip_edges().to_upper()
	if not (current_tod in _TOD_CYCLE):
		current_tod = "MORNING"
	cel_enabled = cel_on

	if lighting_controller != null and is_instance_valid(lighting_controller):
		lighting_controller.apply_time_of_day(current_tod, true)

	var sm := _PreviewSettingsProxy.new()
	sm.active_preset = current_preset
	sm.bloom_enabled = current_preset != "LOW"
	sm.dof_enabled = current_preset == "HIGH"
	sm.shadow_tier = 0 if current_preset == "LOW" else (3 if current_preset == "HIGH" else 2)
	CelShadingApplierScript.apply_environment_settings(world_env, dir_light, sm, false)
	sm.free()
	CelShadingApplierScript.apply_to_environment_subtree(architecture_root, cel_enabled, current_preset)
	CelShadingApplierScript.apply_to_environment_subtree(foliage_root, cel_enabled, current_preset)
	CelShadingApplierScript.apply_to_subtree(character_root, cel_enabled, cel_enabled and current_preset != "LOW", current_preset)

	if cel_enabled and foliage_root != null:
		_set_wind_offset_recursive(foliage_root, wind_time_offset)

	if _status_label != null and is_instance_valid(_status_label):
		_status_label.text = "[1/2/3] Preset: %s  |  [T] Time: %s  |  [C] Cel: %s" % [
			current_preset,
			current_tod,
			"ON" if cel_enabled else "OFF",
		]

func _set_wind_offset_recursive(node: Node, offset: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_surface_override_material(s)
				if mat is ShaderMaterial:
					var smat := mat as ShaderMaterial
					if smat.shader == CelShadingApplierScript.FOLIAGE_SHADER:
						smat.set_shader_parameter(&"wind_time_offset", offset)
	elif node is CSGPrimitive3D:
		var cmat: Variant = (node as CSGPrimitive3D).get(&"material")
		if cmat is ShaderMaterial and (cmat as ShaderMaterial).shader == CelShadingApplierScript.FOLIAGE_SHADER:
			(cmat as ShaderMaterial).set_shader_parameter(&"wind_time_offset", offset)
	for ch in node.get_children():
		_set_wind_offset_recursive(ch, offset)
