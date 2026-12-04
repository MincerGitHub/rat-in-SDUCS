extends Node3D

func _ready() -> void:
	for ceiling in $Ceilings.get_children():
		if ceiling is MeshInstance3D and ceiling.get_child_count() == 0:
			ceiling.create_trimesh_collision()
	# A low cabinet preserves the original hiding interaction beside the corridor.
	for part in [Vector4(-38, 0.65, 3.75, 0), Vector4(-38.8, 0.65, 3.1, 1), Vector4(-37.2, 0.65, 3.1, 1), Vector4(-38, 1.3, 3.1, 2)]:
		var body := StaticBody3D.new()
		body.position = Vector3(part.x, part.y, part.z)
		var size := Vector3(1.8, 1.3, 0.12) if part.w == 0 else (Vector3(0.12, 1.3, 1.4) if part.w == 1 else Vector3(1.8, 0.12, 1.4))
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mesh.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.28, 0.19, 0.12)
		mesh.material_override = material
		body.add_child(mesh)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
