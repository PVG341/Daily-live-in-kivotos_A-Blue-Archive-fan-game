# scripts/ui/ClerkInteractionOverlay.gd
class_name ClerkInteractionOverlay
extends Control

signal overlay_opened()
signal overlay_closed()
signal shop_requested()
signal farewell_started()

var is_open: bool = false
var is_closing_farewell: bool = false
var walk_away_distance: float = 3.8
var current_clerk: Node = null
var current_sensei: Node = null
var last_clerk_type: String = "ANGEL24_CLERK"

var _speaker_name: String = "Sora — Angel 24"
var _farewell_timer: float = 0.0
var _static_wired: bool = false

func _ready() -> void:
	visible = false
	_wire_buttons()

func open_for_clerk(clerk_npc: Node, sensei_ref: Node = null) -> bool:
	if clerk_npc == null or not is_instance_valid(clerk_npc):
		return false
	_wire_buttons()
	current_clerk = clerk_npc
	current_sensei = sensei_ref
	is_open = true
	is_closing_farewell = false
	_farewell_timer = 0.0
	visible = true

	last_clerk_type = str(clerk_npc.call(&"get_interaction_type")) if clerk_npc.has_method(&"get_interaction_type") else "ANGEL24_CLERK"
	_speaker_name = str(clerk_npc.call(&"get_clerk_display_name")) if clerk_npc.has_method(&"get_clerk_display_name") else "Sora — Angel 24"
	var header_text: String = str(clerk_npc.call(&"get_header_title")) if clerk_npc.has_method(&"get_header_title") else "SORA  •  ANGEL 24 (TẦNG 1)"
	var shop_btn_text: String = str(clerk_npc.call(&"get_shop_button_text")) if clerk_npc.has_method(&"get_shop_button_text") else "🛒 Mua hàng (Cửa hàng Tiếp tế)"

	var header_lbl := find_child("HeaderLabel", true, false) as Label
	if header_lbl != null:
		header_lbl.text = header_text
	var shop_btn := find_child("OpenShopButton", true, false) as Button
	if shop_btn != null:
		shop_btn.text = shop_btn_text

	var tod: String = "MORNING"
	var dcm := get_node_or_null("/root/DayCycleManager") if is_inside_tree() else null
	if dcm != null and dcm.has_method(&"get_time_of_day"):
		tod = str(dcm.call(&"get_time_of_day"))
	var greet: String = str(clerk_npc.call(&"get_greeting_line", tod)) if clerk_npc.has_method(&"get_greeting_line") else "Chào mừng Sensei!"
	_set_dialogue(_speaker_name, greet)
	_update_dropdown_screen_position()
	overlay_opened.emit()
	return true

func close_overlay() -> void:
	if not is_open:
		return
	is_open = false
	is_closing_farewell = false
	visible = false
	current_clerk = null
	current_sensei = null
	overlay_closed.emit()

func trigger_talk() -> String:
	if not is_open or current_clerk == null or not is_instance_valid(current_clerk):
		return ""
	var line: String = str(current_clerk.call(&"get_next_chat_line")) if current_clerk.has_method(&"get_next_chat_line") else "Hôm nay có nhiều món mới lắm ạ!"
	if current_clerk.has_method(&"play_reaction"):
		current_clerk.call(&"play_reaction")
	_set_dialogue(_speaker_name, line)
	return line

func trigger_open_shop() -> void:
	if not is_open:
		return
	close_overlay()
	shop_requested.emit()

func trigger_leave() -> void:
	if not is_open or is_closing_farewell:
		return
	is_closing_farewell = true
	_farewell_timer = 0.72
	var bye: String = str(current_clerk.call(&"get_farewell_line")) if (current_clerk != null and is_instance_valid(current_clerk) and current_clerk.has_method(&"get_farewell_line")) else "Hẹn gặp lại Sensei!"
	_set_dialogue(_speaker_name, bye)
	var panel := find_child("DropdownAnchorPanel", true, false) as Control
	if panel != null:
		panel.visible = false
	farewell_started.emit()

func _process(delta: float) -> void:
	if not is_open:
		return
	if is_closing_farewell:
		_farewell_timer -= delta
		if _farewell_timer <= 0.0:
			close_overlay()
		return
	_update_dropdown_screen_position()
	if current_sensei != null and is_instance_valid(current_sensei) and current_clerk != null and is_instance_valid(current_clerk):
		var s3 := current_sensei as Node3D
		var c3 := current_clerk as Node3D
		if s3 != null and c3 != null:
			var sp: Vector3 = s3.global_position if s3.is_inside_tree() else s3.position
			var cp: Vector3 = c3.global_position if c3.is_inside_tree() else c3.position
			if Vector2(sp.x - cp.x, sp.z - cp.z).length() > walk_away_distance:
				close_overlay()

func _set_dialogue(speaker: String, line: String) -> void:
	var spk := find_child("ClerkNameLabel", true, false) as Label
	var txt := find_child("DialogueTextLabel", true, false) as Label
	if spk != null:
		spk.text = speaker
	if txt != null:
		txt.text = line

func _update_dropdown_screen_position() -> void:
	var panel := find_child("DropdownAnchorPanel", true, false) as PanelContainer
	if panel == null:
		return
	panel.visible = not is_closing_farewell
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null and current_clerk != null and is_instance_valid(current_clerk) and current_clerk is Node3D and vp != null:
		var c3 := current_clerk as Node3D
		var anchor: Vector3 = (c3.global_position if c3.is_inside_tree() else c3.position) + Vector3(0.0, 1.05, 0.0)
		var cam_fwd: Vector3 = -cam.global_transform.basis.z
		if (anchor - cam.global_position).dot(cam_fwd) > 0.1:
			var sp: Vector2 = cam.unproject_position(anchor)
			var vp_rect := vp.get_visible_rect().size
			var psize := panel.size
			if psize.x < 180.0:
				psize = Vector2(280.0, 210.0)
			panel.position = Vector2(
				clampf(sp.x + 84.0, 16.0, maxf(16.0, vp_rect.x - psize.x - 20.0)),
				clampf(sp.y - 70.0, 16.0, maxf(16.0, vp_rect.y - psize.y - 160.0))
			)

func _wire_buttons() -> void:
	if _static_wired:
		return
	_static_wired = true
	var talk_btn := find_child("TalkClerkButton", true, false) as Button
	if talk_btn != null:
		talk_btn.pressed.connect(trigger_talk)
	var shop_btn := find_child("OpenShopButton", true, false) as Button
	if shop_btn != null:
		shop_btn.pressed.connect(trigger_open_shop)
	var leave_btn := find_child("LeaveClerkButton", true, false) as Button
	if leave_btn != null:
		leave_btn.pressed.connect(trigger_leave)
