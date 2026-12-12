extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func tick(count: int) -> void:
	for i in range(count):
		await physics_frame

func run() -> void:
	root.get_node("GameState").begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await tick(4)
	var teacher: CharacterBody3D = game.get_node("Teacher")
	teacher.set_physics_process(false)
	game.get_node("LevelGeometry/PoliceCheckpoint").set_physics_process(false)
	game.cat.set_physics_process(false)
	var lounge: Node3D = game.get_node("LevelGeometry/走廊/EastCorridorLounge")
	var tables := 0
	var green := 0
	var brown := 0
	var chairs_face_table := true
	var mesh_grounded := true
	var no_mesh_collision := true
	var bounded := true
	var faces := 0
	for group in lounge.get_children():
		for object in group.get_children():
			if object.name == "WhiteTable":
				tables += 1
			else:
				green += int(str(object.name).begins_with("Green"))
				brown += int(str(object.name).begins_with("Brown"))
				var toward_table: Vector3 = group.global_position-object.global_position
				chairs_face_table = chairs_face_table and object.global_basis.x.dot(toward_table.normalized()) > 0.99
			for mesh in object.find_children("*","MeshInstance3D",true,false):
				var bounds: AABB = mesh.global_transform * mesh.get_aabb()
				mesh_grounded = mesh_grounded and bounds.position.y > -0.01 and bounds.position.y < 0.02
				bounded = bounded and bounds.position.z > -3.92 and bounds.end.z < -0.9
				faces += mesh.mesh.get_faces().size()/3
			for collision in object.find_children("*","CollisionShape3D",true,false):
				no_mesh_collision = no_mesh_collision and (collision.shape is BoxShape3D or collision.shape is CylinderShape3D)
	check(lounge.get_child_count() == 4,"four seating groups placed beneath east corridor displays")
	check(tables == 4 and green == 6 and brown == 6,"four white tables with six green and six brown chairs")
	check(chairs_face_table,"all chairs face their table")
	check(mesh_grounded,"all visible furniture bases rest on floor")
	check(bounded,"furniture stays inside wall edge and clear of central aisle")
	check(faces < 80000,"source geometry stays below 80000 triangles")
	check(no_mesh_collision,"all furniture uses simple collision shapes")
	var space := game.get_world_3d().direct_space_state
	var solid_tables := true
	var solid_chairs := true
	for group in lounge.get_children():
		for object in group.get_children():
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(object.global_position+Vector3(0,1.2,0),object.global_position+Vector3(0,0.05,0),1))
			if object.name == "WhiteTable":
				solid_tables = solid_tables and not hit.is_empty() and hit.collider == object
			else:
				solid_chairs = solid_chairs and not hit.is_empty() and hit.collider == object
	check(solid_tables,"all tables have solid tops")
	check(solid_chairs,"all chairs have solid seats")
	for z in [0.7,-0.6]:
		var a: Vector2i = teacher.cell_from_world(Vector3(18,0,z))
		var b: Vector2i = teacher.cell_from_world(Vector3(43,0,z))
		check(not teacher.grid.get_id_path(a,b).is_empty(),"assistant route remains reachable at z=" + str(z))
	for name in ["WoodDoor_03","WoodDoor_04_Left","WoodDoor_04_Right"]:
		var door: Node3D = game.get_node("LevelGeometry/WoodDoors/"+name)
		door.set_open(true)
	await tick(35)
	teacher.refresh_door_navigation()
	for name in ["WoodDoor_03","WoodDoor_04_Left","WoodDoor_04_Right"]:
		var door: Node3D = game.get_node("LevelGeometry/WoodDoors/"+name)
		var outside := door.global_position + Vector3(0,0,2.0)
		var inside := door.global_position - Vector3(0,0,2.0)
		var a: Vector2i = teacher.find_open_cell(teacher.cell_from_world(outside))
		var b: Vector2i = teacher.find_open_cell(teacher.cell_from_world(inside))
		var path = teacher.grid.get_id_path(a,b)
		if door.locked:
			check(path.is_empty(),"locked classroom door remains blocked: " + name)
		else:
			check(not path.is_empty(),"seating leaves classroom approach clear: " + name)
	var cat: CharacterBody3D = game.cat
	cat.global_position = Vector3(18,0.05,0.7)
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = -PI/2
	cat.visual.rotation.y = -PI/2
	cat.update_model_collision(-PI/2)
	cat.set_physics_process(true)
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	for i in range(470):
		await physics_frame
		if cat.global_position.x > 42.8:
			break
	key.pressed = false
	Input.parse_input_event(key)
	check(cat.global_position.x > 42.8 and absf(cat.global_position.y) < 0.1,"cat walks past all four seating groups")
	print("CORRIDOR_LOUNGE_RESULT checks=",checks," failures=",failures," triangles=",faces)
	# Let door tweens and temporary audio finish cleanup before stopping the tree.
	game.queue_free()
	await process_frame
	await process_frame
	call_deferred("quit", failures)
