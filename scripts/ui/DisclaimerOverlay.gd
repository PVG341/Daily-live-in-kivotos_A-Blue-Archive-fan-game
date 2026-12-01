# scripts/ui/DisclaimerOverlay.gd
class_name DisclaimerOverlay
extends Control

signal disclaimer_accepted

static var session_acknowledged: bool = false

var is_open: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var accept_btn := find_child("AcceptButton", true, false) as Button
	if accept_btn != null and not accept_btn.pressed.is_connected(accept_disclaimer):
		accept_btn.pressed.connect(accept_disclaimer)
	if should_show_on_boot():
		show_overlay(false)
	else:
		is_open = false
		visible = false

func should_show_on_boot(force_test_show: bool = false) -> bool:
	if force_test_show:
		return true
	if DisplayServer.get_name() == "headless":
		return false
	return not session_acknowledged

func show_overlay(force_test_show: bool = false) -> bool:
	if not should_show_on_boot(force_test_show):
		is_open = false
		visible = false
		return false
	is_open = true
	visible = true
	return true

func accept_disclaimer() -> void:
	session_acknowledged = true
	is_open = false
	visible = false
	disclaimer_accepted.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not is_open or not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			accept_disclaimer()
			get_viewport().set_input_as_handled()
