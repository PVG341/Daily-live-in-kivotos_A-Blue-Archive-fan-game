# tests/compile_shaders.gd
extends SceneTree

var _ran: bool = false

func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_compile_check()
	return false

func _run_compile_check() -> void:
	var paths: PackedStringArray = _find("res://shaders", "gdshader")
	if paths.is_empty():
		printerr("FAIL: No .gdshader files found under res://shaders")
		quit(1)
		return
	var ok_count: int = 0
	for path in paths:
		print("compiling ", path)
		var shader := load(path) as Shader
		if shader == null:
			printerr("FAIL: Failed to load shader: ", path)
			quit(1)
			return
		var uniforms: Array = shader.get_shader_uniform_list()
		if uniforms == null:
			printerr("FAIL: Uniform list returned null for: ", path)
			quit(1)
			return
		ok_count += 1
	print("Compiled %d shaders" % ok_count)
	quit(0)

func _find(dir_path: String, ext: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file_name in DirAccess.get_files_at(dir_path):
		if file_name.get_extension() == ext:
			found.append(dir_path.path_join(file_name))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			found.append_array(_find(dir_path.path_join(sub), ext))
	return found
