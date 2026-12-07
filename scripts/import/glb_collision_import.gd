@tool
extends EditorScenePostImport
## Bake mesh collisions into imported GLBs so every instance includes them.

func _post_import(scene: Node) -> Object:
	_add_collisions(scene, scene)
	return scene

func _add_collisions(node: Node, scene: Node) -> void:
	for child in node.get_children():
		_add_collisions(child, scene)
	if not node is MeshInstance3D:
		return
	var visual := node as MeshInstance3D
	if visual.mesh == null:
		return
	for child in visual.get_children():
		if child is PhysicsBody3D:
			return
	var shape := visual.mesh.create_trimesh_shape()
	if shape == null:
		push_error("Cannot generate GLB collision: " + str(scene.get_path_to(visual)))
		return
	var body := StaticBody3D.new()
	body.name = "ImportedCollision"
	# Animated NPCs use the project's character layer, not the world layer.
	body.collision_layer = 4 if visual.skin != null else 1
	body.collision_mask = 0
	visual.add_child(body)
	body.owner = scene
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	body.add_child(collision)
	collision.owner = scene
