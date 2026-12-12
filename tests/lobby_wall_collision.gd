extends SceneTree

var failures := 0
var checks := 0
var game: Node3D
var wall: MeshInstance3D
var cat: CharacterBody3D

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func extent_in_wall() -> bool:
	var bounds: AABB = wall.global_transform * wall.get_aabb()
	for collider in [cat.body_collision,cat.head_collision]:
		var half: Vector3 = collider.shape.size*0.5
		var center: Vector3 = collider.global_position
		var axes: Basis = collider.global_basis
		var extent: float = absf(axes.x.x)*half.x+absf(axes.y.x)*half.y+absf(axes.z.x)*half.z
		if center.x-extent < bounds.end.x-0.003 and center.x+extent > bounds.position.x+0.003:
			return true
	return false

func push_at(z: float, from_east: bool = false, jump: bool = false, diagonal: bool = false) -> bool:
	cat.global_position = Vector3(10.95 if from_east else 8.25,0.05,z)
	cat.velocity = Vector3.ZERO
	var yaw := PI/2 if from_east else -PI/2
	cat.camera_pivot.rotation.y = yaw
	cat.visual.rotation.y = yaw
	cat.update_model_collision(yaw)
	await physics_frame
	await physics_frame
	key(KEY_SHIFT,jump)
	key(KEY_W,true)
	key(KEY_D,diagonal)
	if jump:
		cat.velocity.y = 4.0
	var penetrated := false
	for i in range(65):
		await physics_frame
		penetrated = penetrated or extent_in_wall()
	key(KEY_W,false)
	key(KEY_D,false)
	key(KEY_SHIFT,false)
	await physics_frame
	return not penetrated and (cat.global_position.x > 10.0 if from_east else cat.global_position.x < 9.4)

func run() -> void:
	root.get_node("GameState").begin_match()
	game = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	await physics_frame
	game.get_node("Teacher").set_physics_process(false)
	game.get_node("LevelGeometry/PoliceCheckpoint").set_physics_process(false)
	cat = game.cat
	wall = game.get_node("LevelGeometry/Walls/@MeshInstance3D@369")
	var collision: CollisionShape3D = wall.get_child(0).get_child(0)
	check(collision.shape.size.is_equal_approx(wall.mesh.size),"TV wall collision matches full visible wall")
	var space := game.get_world_3d().direct_space_state
	for z in [6.8,8.3,10.5,11.5,13.15,14.5,16.0]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(8,0.35,z),Vector3(11,0.35,z),1))
		check(not hit.is_empty() and absf(hit.position.x-9.616757)<0.005,"solid wall at z="+str(z))
	for z in [6.8,8.3,13.15,16.0]:
		check(await push_at(z),"cat cannot walk through wall at z="+str(z))
	check(await push_at(8.3,true),"wall also blocks approach from opposite side")
	check(await push_at(8.3,false,true),"sprint and jump do not penetrate wall")
	check(await push_at(6.8,false,false,true),"diagonal movement and turning do not penetrate wall")
	var teacher: CharacterBody3D = game.get_node("Teacher")
	var solid := true
	for z in [6.8,8.3,13.15,16.0]:
		solid = solid and teacher.grid.is_point_solid(teacher.cell_from_world(Vector3(9.72,0,z)))
	check(solid,"assistant navigation sees full TV wall")
	# Stay on the lobby side and walk along the wall to ensure it is not oversized.
	cat.global_position = Vector3(8.75,0.05,7.3)
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = PI
	cat.visual.rotation.y = PI
	cat.update_model_collision(PI)
	key(KEY_W,true)
	for i in range(100):
		await physics_frame
	key(KEY_W,false)
	check(cat.global_position.z>12.5 and absf(cat.global_position.y)<0.1,"cat can still walk alongside wall")
	print("LOBBY_WALL_RESULT checks=",checks," failures=",failures)
	game.queue_free()
	await process_frame
	await process_frame
	call_deferred("quit",failures)
