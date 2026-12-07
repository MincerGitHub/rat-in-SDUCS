extends RefCounted
## Cover the original west-room clipping, turning, diagonal corners and clearances.
var checks: Array[Dictionary] = []
var wall_overlaps := 0

func check(ok: bool, message: String) -> void:
	checks.append({"passed": ok, "check": message})
	print("PASS " if ok else "FAIL ", message)

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func overlaps_wall(cat: CharacterBody3D) -> bool:
	for part_name in ["Body", "Head"]:
		var mesh: MeshInstance3D = cat.visual.get_node(part_name)
		var shape := BoxShape3D.new()
		shape.size = mesh.mesh.size
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = mesh.global_transform
		query.collision_mask = 1
		query.exclude = [cat.get_rid()]
		for hit in cat.get_world_3d().direct_space_state.intersect_shape(query, 12):
			var path := str(hit.collider.get_path())
			if path.contains("/Walls/") or path.contains("/WoodDoors/"):
				return true
	return false

func walk(tree: SceneTree, cat: CharacterBody3D, keys: Array, frames: int) -> void:
	for code in keys:
		key(code, true)
	for i in range(frames):
		await tree.physics_frame
		if overlaps_wall(cat):
			wall_overlaps += 1
	for code in keys:
		key(code, false)

func place(cat: CharacterBody3D, position: Vector3, yaw: float) -> void:
	cat.global_position = position
	cat.velocity = Vector3.ZERO
	cat.rotation = Vector3.ZERO
	cat.camera_pivot.rotation.y = 0
	cat.visual.rotation.y = yaw
	cat.update_model_collision(yaw)

func box(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	body.position = pos
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

func run(tree: SceneTree) -> Dictionary:
	var previous := tree.current_scene
	if is_instance_valid(previous):
		previous.queue_free()
		await tree.process_frame
	var state := tree.root.get_node("GameState")
	state.begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	tree.root.add_child(game)
	tree.current_scene = game
	await tree.physics_frame
	await tree.physics_frame
	game.get_node("Teacher").set_physics_process(false)
	var cat: CharacterBody3D = game.get_node("Cat")
	wall_overlaps = 0
	place(cat, Vector3(-61, 0.05, 0.3), PI)
	await walk(tree, cat, [KEY_S], 70)
	check(cat.global_position.z < 0.64, "head stops in front of original west-room wall")
	check(wall_overlaps == 0, "head and body never enter wall while pushing straight")
	var before_turn := cat.global_position
	await walk(tree, cat, [KEY_A], 75)
	check(cat.global_position.distance_to(before_turn) > 0.5, "cat can turn and slide away from wall")
	check(wall_overlaps == 0, "turning beside wall does not swing head through it")

	place(cat, Vector3(-62.8, 0.05, 0.25), -PI * 0.75)
	await walk(tree, cat, [KEY_D, KEY_S], 140)
	check(wall_overlaps == 0, "diagonal approach to room corner keeps visual body outside")
	# Reverse direction at the corner to exercise swept rotation on the spot.
	await walk(tree, cat, [KEY_A, KEY_W], 75)
	check(wall_overlaps == 0, "reversing direction at corner does not clip head")

	place(cat, Vector3(-53.25, 0.05, 0), PI)
	await walk(tree, cat, [KEY_S], 130)
	check(cat.global_position.z > 6.5, "lab entrance remains passable with head collision")
	check(wall_overlaps == 0, "walking through lab entrance has no wall overlap")

	# Low desk representative of hiding clearance, isolated below the main level.
	var desk := Node3D.new()
	desk.name = "CollisionTestDesk"
	game.add_child(desk)
	desk.position = Vector3(0, -10, 0)
	box(desk, Vector3(0,-0.1,0), Vector3(4,0.2,6))
	box(desk, Vector3(0,0.72,0), Vector3(2,0.12,1.5))
	box(desk, Vector3(-0.9,0.33,0), Vector3(0.1,0.66,1.4))
	box(desk, Vector3(0.9,0.33,0), Vector3(0.1,0.66,1.4))
	await tree.physics_frame
	place(cat, Vector3(0,-9.95,1.6), 0)
	await walk(tree, cat, [KEY_W], 28)
	check(cat.global_position.z < 0.75 and cat.global_position.z > -0.75, "cat fits under low desk")
	check(cat.is_hidden_from_teacher(), "desk hiding still works")
	await walk(tree, cat, [KEY_W], 38)
	check(cat.global_position.z < -1.2, "cat can leave low desk without getting stuck")

	# Sideways pressure plus jumps must not pass a wall or slip into its corner.
	place(cat, Vector3(-61,0.05,0.2), PI)
	key(KEY_S,true)
	key(KEY_D,true)
	for i in range(4):
		key(KEY_SPACE,true)
		await tree.physics_frame
		key(KEY_SPACE,false)
		for frame in range(32):
			await tree.physics_frame
			if overlaps_wall(cat):
				wall_overlaps += 1
	key(KEY_S,false)
	key(KEY_D,false)
	check(wall_overlaps == 0, "jumping diagonally at room wall keeps head and body outside")
	var failures: Array = []
	for entry in checks:
		if not entry.passed:
			failures.append(entry.check)
	game.end_game(false,"碰撞检查结束")
	game.return_home("碰撞检查结束")
	await tree.process_frame
	await tree.process_frame
	return {"total":checks.size(),"passed":checks.size()-failures.size(),"failures":failures}
