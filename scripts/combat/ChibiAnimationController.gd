# scripts/combat/ChibiAnimationController.gd
class_name ChibiAnimationController
extends Node

const LOCOMOTION_CLIPS: Array[String] = [
	"Normal_Idle",
	"Stand_Idle",
	"Move_Ing",
	"Cafe_Idle",
	"Cafe_Walk",
	"Formation_Idle",
]

var anim_player: AnimationPlayer = null
var _is_hub_mode: bool = false
var _is_dead: bool = false
var _is_victory: bool = false
var _override_timer: float = 0.0
var _current_clip: String = ""

func _ready() -> void:
	bind_model(get_parent())

func _process(delta: float) -> void:
	if _is_dead or _is_victory:
		return
	if _override_timer > 0.0:
		_override_timer = maxf(0.0, _override_timer - delta)
		if _override_timer <= 0.0 and _is_hub_mode:
			play_hub_idle()

func bind_model(model_root: Node) -> void:
	if anim_player != null and is_instance_valid(anim_player):
		if anim_player.animation_finished.is_connected(_on_animation_finished):
			anim_player.animation_finished.disconnect(_on_animation_finished)
	anim_player = null
	if model_root == null or not is_instance_valid(model_root):
		return
	anim_player = model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_player != null and not anim_player.animation_finished.is_connected(_on_animation_finished):
		anim_player.animation_finished.connect(_on_animation_finished)

func _exit_tree() -> void:
	if anim_player != null and is_instance_valid(anim_player):
		if anim_player.animation_finished.is_connected(_on_animation_finished):
			anim_player.animation_finished.disconnect(_on_animation_finished)
	anim_player = null

func has_clip(clip_name: String) -> bool:
	return anim_player != null and is_instance_valid(anim_player) and anim_player.has_animation(clip_name)

func get_current_clip() -> String:
	return _current_clip

func play_hub_idle() -> void:
	_is_hub_mode = true
	_is_dead = false
	_is_victory = false
	_override_timer = 0.0
	_play_first_available(["Cafe_Idle", "Formation_Idle", "Normal_Idle", "Stand_Idle"], 0.25, true)

func play_reaction() -> void:
	if anim_player == null or not is_instance_valid(anim_player):
		return
	_is_hub_mode = true
	var chosen: String = _pick_first_available(["Cafe_Reaction", "Rearrange_Reaction", "Victory_Start", "Formation_Pickup"])
	if not chosen.is_empty():
		var clip_len: float = anim_player.get_animation(chosen).length
		_override_timer = maxf(0.8, minf(clip_len, 2.8))
		_play_clip(chosen, 0.15, false)

func play_pinch_reaction() -> void:
	if anim_player == null or not is_instance_valid(anim_player):
		return
	_is_hub_mode = true
	var chosen: String = _pick_first_available(["Formation_Pickup", "Cafe_Reaction", "Rearrange_Reaction"])
	if not chosen.is_empty():
		var clip_len: float = anim_player.get_animation(chosen).length
		_override_timer = clampf(clip_len, 0.85, 1.45)
		_play_clip(chosen, 0.12, false)

func update_combat_locomotion(is_moving: bool) -> void:
	_is_hub_mode = false
	if _is_dead or _is_victory or _override_timer > 0.0:
		return
	if is_moving:
		_play_first_available(["Move_Ing", "Cafe_Walk", "Normal_Idle"], 0.12, false)
	else:
		_play_first_available(["Normal_Idle", "Stand_Idle", "Cafe_Idle"], 0.15, false)

func trigger_attack() -> void:
	_is_hub_mode = false
	if _is_dead or _is_victory:
		return
	# Don't interrupt EX skill if one is already playing
	if _override_timer > 0.50:
		return
	var chosen: String = _pick_first_available(["Normal_Attack_Ing", "Normal_Attack_Start", "Stand_Attack_Ing", "Stand_Attack_Start"])
	if not chosen.is_empty():
		_override_timer = 0.42
		_play_clip(chosen, 0.08, true)

func trigger_ex_skill() -> void:
	_is_hub_mode = false
	if _is_dead or _is_victory:
		return
	var chosen: String = _pick_first_available(["Exs", "Exs_Cutin", "Normal_Callsign", "Stand_Callsign", "Public01"])
	if not chosen.is_empty():
		var clip_len: float = anim_player.get_animation(chosen).length
		_override_timer = clampf(clip_len, 0.8, 1.8)
		_play_clip(chosen, 0.10, true)

func trigger_death() -> void:
	_is_dead = true
	_override_timer = 0.0
	var chosen: String = _pick_first_available(["Vital_Death", "Vital_Dying_Ing", "Vital_Retreat"])
	if not chosen.is_empty():
		_play_clip(chosen, 0.10, true)

func reset_alive() -> void:
	_is_dead = false
	_is_victory = false
	_override_timer = 0.0
	update_combat_locomotion(false)

func trigger_victory() -> void:
	if _is_dead:
		return
	_is_victory = true
	_override_timer = 0.0
	var chosen: String = _pick_first_available(["Victory_Start", "Victory_End", "Cafe_Reaction"])
	if not chosen.is_empty():
		_play_clip(chosen, 0.18, false)

func _on_animation_finished(anim_name: StringName) -> void:
	if _is_dead:
		return
	if _is_victory and String(anim_name) == "Victory_Start" and has_clip("Victory_End"):
		_play_clip("Victory_End", 0.18, false)
		return
	if _is_hub_mode and String(anim_name) != "Cafe_Idle":
		_override_timer = 0.0
		play_hub_idle()

func _pick_first_available(candidates: Array[String]) -> String:
	if anim_player == null or not is_instance_valid(anim_player):
		return ""
	for c in candidates:
		if anim_player.has_animation(c):
			return c
	return ""

func _play_first_available(candidates: Array[String], blend: float, restart_if_same: bool) -> void:
	var chosen: String = _pick_first_available(candidates)
	if not chosen.is_empty():
		_play_clip(chosen, blend, restart_if_same)

func _play_clip(clip_name: String, blend: float, restart_if_same: bool) -> void:
	if anim_player == null or not is_instance_valid(anim_player) or not anim_player.has_animation(clip_name):
		return
	if not restart_if_same and _current_clip == clip_name and anim_player.is_playing():
		return
	_current_clip = clip_name
	anim_player.play(clip_name, blend)
