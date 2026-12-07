extends Node3D

const DoorController = preload("res://scripts/systems/cubicle_door.gd")

func _ready() -> void:
	for child in get_children():
		if not child is MeshInstance3D or not String(child.name).begins_with("Stall") or not String(child.name).ends_with("Door"):
			continue
		var prefix := String(child.name).trim_suffix("Door")
		var hinge := get_node_or_null(prefix + "Hinge0") as Node3D
		if hinge == null:
			continue
		var controller := DoorController.new()
		controller.name = prefix + "Pivot"
		controller.position = Vector3(child.position.x, 0.0, hinge.position.z)
		controller.closed_center = child.global_position
		add_child(controller)
		child.reparent(controller, true)
		for suffix in ["Lock", "Handle"]:
			var fitting := get_node_or_null(prefix + suffix)
			if fitting != null:
				fitting.reparent(controller, true)
