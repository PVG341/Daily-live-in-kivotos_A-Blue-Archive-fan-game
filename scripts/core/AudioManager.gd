# scripts/core/AudioManager.gd
extends Node

signal bgm_changed(track_id: String, is_playing: bool)
signal mod_tracks_rescanned(tracks: Array[Dictionary])

const BUILTIN_TRACKS: Array[Dictionary] = [
	{
		"id": "Constant Moderato",
		"title": "Schale Morning Breeze",
		"is_mod": false,
		"bpm": 108.0,
		"chord_root": 261.63,
		"notes": [261.63, 329.63, 392.00, 493.88, 440.00, 392.00, 329.63, 293.66],
	},
	{
		"id": "Unwelcome School",
		"title": "Afterschool Arcade",
		"is_mod": false,
		"bpm": 124.0,
		"chord_root": 293.66,
		"notes": [293.66, 349.23, 440.00, 523.25, 440.00, 392.00, 349.23, 329.63],
	},
	{
		"id": "Luminous Memory",
		"title": "Blue Sky Classroom",
		"is_mod": false,
		"bpm": 92.0,
		"chord_root": 220.00,
		"notes": [220.00, 261.63, 329.63, 392.00, 440.00, 392.00, 329.63, 261.63],
	},
]

const SFX_POOL_SIZE: int = 4

var current_track_id: String = ""
var is_bgm_playing: bool = false
var discovered_mod_tracks: Array[Dictionary] = []

var master_volume: float = 0.85
var bgm_volume: float = 0.70
var sfx_volume: float = 0.85

var _bgm_player: AudioStreamPlayer = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _bgm_cache: Dictionary = {}
var _sfx_cache: Dictionary = {}
var _audio_nodes_ready: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sync_from_settings_manager()
	scan_mod_bgm_tracks()

func _exit_tree() -> void:
	var settings_mgr := get_node_or_null("/root/SettingsManager")
	if settings_mgr != null and is_instance_valid(settings_mgr) and settings_mgr.has_signal(&"settings_changed"):
		if settings_mgr.is_connected(&"settings_changed", _sync_from_settings_manager):
			settings_mgr.disconnect(&"settings_changed", _sync_from_settings_manager)
	stop_bgm()
	_bgm_cache.clear()
	_sfx_cache.clear()
	_sfx_players.clear()
	_bgm_player = null
	_audio_nodes_ready = false

func _sync_from_settings_manager() -> void:
	if not is_inside_tree():
		return
	var settings_mgr := get_node_or_null("/root/SettingsManager")
	if settings_mgr == null:
		return
	if settings_mgr.has_signal(&"settings_changed") and not settings_mgr.is_connected(&"settings_changed", _sync_from_settings_manager):
		settings_mgr.connect(&"settings_changed", _sync_from_settings_manager)
	var m: float = float(settings_mgr.get(&"master_volume")) if &"master_volume" in settings_mgr else master_volume
	var b: float = float(settings_mgr.get(&"bgm_volume")) if &"bgm_volume" in settings_mgr else bgm_volume
	var s: float = float(settings_mgr.get(&"sfx_volume")) if &"sfx_volume" in settings_mgr else sfx_volume
	apply_volumes(m, b, s)

func apply_volumes(master: float, bgm: float, sfx: float) -> void:
	master_volume = clampf(master, 0.0, 1.0)
	bgm_volume = clampf(bgm, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	if _bgm_player != null and is_instance_valid(_bgm_player):
		_bgm_player.volume_db = _gain_to_db(master_volume * bgm_volume)
	var sfx_db: float = _gain_to_db(master_volume * sfx_volume)
	for p in _sfx_players:
		if p != null and is_instance_valid(p):
			p.volume_db = sfx_db

func _gain_to_db(linear_gain: float) -> float:
	if linear_gain <= 0.001:
		return -80.0
	return linear_to_db(maxf(0.0001, linear_gain))

func get_default_mod_bgm_dir() -> String:
	if OS.has_feature("editor"):
		return "res://mods/audio/bgm"
	return OS.get_executable_path().get_base_dir().path_join("mods/audio/bgm")

func scan_mod_bgm_tracks(custom_dir: String = "") -> Array[Dictionary]:
	discovered_mod_tracks.clear()
	var scan_dirs: Array[String] = []
	if not custom_dir.strip_edges().is_empty():
		scan_dirs.append(custom_dir.strip_edges())
	else:
		scan_dirs.append(get_default_mod_bgm_dir())
		if OS.has_feature("editor"):
			scan_dirs.append("res://mods/ba_chibi_pack/audio/bgm")
		if is_inside_tree():
			var mod_loader := get_node_or_null("/root/ModLoader")
			if mod_loader != null and mod_loader.has_method(&"get_mod_bgm_dirs"):
				var mod_dirs: Variant = mod_loader.call(&"get_mod_bgm_dirs")
				if mod_dirs is Array:
					for md in mod_dirs:
						var s: String = str(md)
						if not s.is_empty() and not scan_dirs.has(s):
							scan_dirs.append(s)

	var seen_paths: Dictionary = {}
	for raw_dir in scan_dirs:
		if raw_dir.is_empty():
			continue
		var dir := DirAccess.open(raw_dir)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir():
				var ext: String = fname.get_extension().to_lower()
				if ext in ["ogg", "mp3", "wav"]:
					var full_path: String = raw_dir.path_join(fname)
					if not seen_paths.has(full_path):
						seen_paths[full_path] = true
						discovered_mod_tracks.append({
							"id": "mod:" + fname,
							"title": fname.get_basename(),
							"path": full_path,
							"is_mod": true,
						})
			fname = dir.get_next()
		dir.list_dir_end()

	discovered_mod_tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("title", "")) < str(b.get("title", ""))
	)
	mod_tracks_rescanned.emit(discovered_mod_tracks.duplicate(true))
	return discovered_mod_tracks.duplicate(true)

func refresh_bgm_tracks() -> Array[Dictionary]:
	return scan_mod_bgm_tracks()

func get_all_bgm_tracks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in BUILTIN_TRACKS:
		out.append({
			"id": str(t.get("id", "")),
			"title": str(t.get("title", "")),
			"is_mod": false,
		})
	for mt in discovered_mod_tracks:
		out.append(mt.duplicate(true))
	return out

func get_track_display_title(track_id: String) -> String:
	for t in BUILTIN_TRACKS:
		if str(t.get("id", "")) == track_id:
			return "%s (%s)" % [track_id, str(t.get("title", ""))]
	for mt in discovered_mod_tracks:
		if str(mt.get("id", "")) == track_id:
			return "%s [Mod]" % str(mt.get("title", track_id))
	return track_id

func play_bgm(track_id: String) -> bool:
	var clean_id: String = track_id.strip_edges()
	if clean_id.is_empty():
		return false
	var mod_entry: Dictionary = _find_mod_track(clean_id)
	var builtin_entry: Dictionary = _find_builtin_track(clean_id)
	if mod_entry.is_empty() and builtin_entry.is_empty():
		return false

	current_track_id = clean_id
	is_bgm_playing = true

	if DisplayServer.get_name() == "headless":
		bgm_changed.emit(current_track_id, true)
		return true

	_ensure_audio_nodes()
	var stream: AudioStream = null
	if not mod_entry.is_empty():
		stream = _load_external_audio_stream(str(mod_entry.get("path", "")))
	if stream == null and not builtin_entry.is_empty():
		stream = _get_or_build_builtin_bgm_stream(builtin_entry)
	elif stream == null and not BUILTIN_TRACKS.is_empty():
		stream = _get_or_build_builtin_bgm_stream(BUILTIN_TRACKS[0])

	if _bgm_player != null and is_instance_valid(_bgm_player) and stream != null:
		if _bgm_player.stream != stream:
			_bgm_player.stream = stream
			_bgm_player.play()
		elif not _bgm_player.playing:
			_bgm_player.play()
		_bgm_player.volume_db = _gain_to_db(master_volume * bgm_volume)

	bgm_changed.emit(current_track_id, true)
	return true

func stop_bgm() -> void:
	is_bgm_playing = false
	if _bgm_player != null and is_instance_valid(_bgm_player) and _bgm_player.playing:
		_bgm_player.stop()
	bgm_changed.emit(current_track_id, false)

func play_sfx(sfx_id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var clean_id: String = sfx_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return
	_ensure_audio_nodes()
	if _sfx_players.is_empty():
		return
	var stream: AudioStreamWAV = _get_or_build_sfx_stream(clean_id)
	if stream == null:
		return
	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor % _sfx_players.size()]
	_sfx_cursor += 1
	if player != null and is_instance_valid(player):
		player.stream = stream
		player.volume_db = _gain_to_db(master_volume * sfx_volume)
		player.play()

func _ensure_audio_nodes() -> void:
	if _audio_nodes_ready:
		return
	_audio_nodes_ready = true
	if _bgm_player == null or not is_instance_valid(_bgm_player):
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.name = "BGMPlayer"
		_bgm_player.volume_db = _gain_to_db(master_volume * bgm_volume)
		add_child(_bgm_player)
	if _sfx_players.is_empty():
		for i in range(SFX_POOL_SIZE):
			var p := AudioStreamPlayer.new()
			p.name = "HubSFXPlayer_%d" % i
			p.volume_db = _gain_to_db(master_volume * sfx_volume)
			add_child(p)
			_sfx_players.append(p)

func _find_builtin_track(track_id: String) -> Dictionary:
	for entry in BUILTIN_TRACKS:
		if str(entry.get("id", "")) == track_id:
			return entry
	return {}

func _find_mod_track(track_id: String) -> Dictionary:
	for entry in discovered_mod_tracks:
		if str(entry.get("id", "")) == track_id or str(entry.get("title", "")) == track_id:
			return entry
	return {}

func _load_external_audio_stream(file_path: String) -> AudioStream:
	if file_path.is_empty():
		return null
	if _bgm_cache.has(file_path) and _bgm_cache[file_path] is AudioStream:
		return _bgm_cache[file_path] as AudioStream
	var ext: String = file_path.get_extension().to_lower()
	var loaded: AudioStream = null
	if ext == "ogg":
		var ogg := AudioStreamOggVorbis.load_from_file(file_path)
		if ogg != null:
			ogg.loop = true
			loaded = ogg
	elif ext == "mp3":
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(file_path)
		if not bytes.is_empty():
			var mp3 := AudioStreamMP3.new()
			mp3.data = bytes
			mp3.loop = true
			loaded = mp3
	elif ext == "wav":
		var wav := AudioStreamWAV.load_from_file(file_path)
		if wav != null:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loaded = wav
	if loaded != null:
		_bgm_cache[file_path] = loaded
	return loaded

func _get_or_build_builtin_bgm_stream(track_def: Dictionary) -> AudioStreamWAV:
	var tid: String = str(track_def.get("id", "default"))
	if _bgm_cache.has(tid) and _bgm_cache[tid] is AudioStreamWAV:
		return _bgm_cache[tid] as AudioStreamWAV

	var mix_rate: int = 22050
	var bpm: float = float(track_def.get("bpm", 104.0))
	var root_freq: float = float(track_def.get("chord_root", 261.63))
	var notes: Array = track_def.get("notes", [261.63, 329.63, 392.0, 329.63])
	var note_dur: float = 60.0 / maxf(60.0, bpm)
	var loop_sec: float = note_dur * float(maxi(1, notes.size()))
	var sample_count: int = maxi(4096, int(round(loop_sec * float(mix_rate))))

	var data := PackedByteArray()
	data.resize(sample_count * 2)

	var pad_phase_1: float = 0.0
	var pad_phase_2: float = 0.0
	var lead_phase: float = 0.0
	var bass_freq: float = root_freq * 0.5
	var fifth_freq: float = bass_freq * 1.4983

	for i in range(sample_count):
		var t_sec: float = float(i) / float(mix_rate)
		var step_idx: int = mini(notes.size() - 1, int(floor(t_sec / note_dur)))
		var step_local: float = fposmod(t_sec, note_dur) / note_dur
		var lead_freq: float = float(notes[step_idx])

		pad_phase_1 += TAU * bass_freq / float(mix_rate)
		pad_phase_2 += TAU * fifth_freq / float(mix_rate)
		lead_phase += TAU * lead_freq / float(mix_rate)

		# Smooth bell envelope per note + seamless pad underneath
		var note_env: float = sin(minf(step_local * 8.0, 1.0) * PI * 0.5) * pow(maxf(0.0, 1.0 - step_local * 0.85), 1.6)
		var pad: float = (sin(pad_phase_1) * 0.16 + sin(pad_phase_2) * 0.10)
		var chime: float = (sin(lead_phase) * 0.72 + sin(lead_phase * 2.0) * 0.18) * 0.28 * note_env
		var mix_val: float = clampf(pad + chime, -0.85, 0.85)
		var sample_i16: int = clampi(int(round(mix_val * 18000.0)), -32767, 32767)
		data[i * 2] = sample_i16 & 0xFF
		data[i * 2 + 1] = (sample_i16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = sample_count
	wav.data = data
	_bgm_cache[tid] = wav
	return wav

func _get_or_build_sfx_stream(sfx_id: String) -> AudioStreamWAV:
	if _sfx_cache.has(sfx_id) and _sfx_cache[sfx_id] is AudioStreamWAV:
		return _sfx_cache[sfx_id] as AudioStreamWAV

	var f0: float = 680.0
	var f1: float = 840.0
	var dur: float = 0.08
	match sfx_id:
		"ui_click":
			f0 = 720.0; f1 = 880.0; dur = 0.05
		"buy":
			f0 = 587.3; f1 = 1046.5; dur = 0.14
		"craft":
			f0 = 440.0; f1 = 880.0; dur = 0.20
		"place_furniture":
			f0 = 330.0; f1 = 523.2; dur = 0.12
		"remove_furniture":
			f0 = 523.2; f1 = 293.6; dur = 0.11
		"rotate":
			f0 = 520.0; f1 = 620.0; dur = 0.06
		"headpat":
			f0 = 660.0; f1 = 987.7; dur = 0.13
		"cheek_pinch":
			f0 = 480.0; f1 = 380.0; dur = 0.10
		"checkin":
			f0 = 523.2; f1 = 1174.6; dur = 0.24
		"sleep_chime":
			f0 = 440.0; f1 = 659.2; dur = 0.28
		"curfew_alert":
			f0 = 880.0; f1 = 587.3; dur = 0.26
		"momotalk":
			f0 = 784.0; f1 = 1046.5; dur = 0.10
		"ap_drink":
			f0 = 493.8; f1 = 987.7; dur = 0.18

	var mix_rate: int = 22050
	var sample_count: int = maxi(64, int(round(dur * float(mix_rate))))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase: float = 0.0
	for i in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(mix_rate)
		var env: float = (1.0 - t) * (1.0 - t)
		var tone: float = sin(phase) * 0.8 + sin(phase * 2.0) * 0.15
		var sample_i16: int = clampi(int(round(tone * env * 20000.0)), -32767, 32767)
		data[i * 2] = sample_i16 & 0xFF
		data[i * 2 + 1] = (sample_i16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	_sfx_cache[sfx_id] = wav
	return wav
