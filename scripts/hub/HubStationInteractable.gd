# scripts/hub/HubStationInteractable.gd
class_name HubStationInteractable
extends InteractableBase

signal station_activated(station_type: String, station: Node)

@export var station_type: String = "ANGEL24_SHOP"
@export var payload_id: String = ""

func _init() -> void:
	interaction_prompt = "[E] Tương tác"

func get_interaction_type() -> String:
	return station_type

func interact() -> void:
	station_activated.emit(station_type, self)
