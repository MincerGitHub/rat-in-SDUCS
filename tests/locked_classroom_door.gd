extends SceneTree
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		failures += 1

func tick(n: int) -> void:
	for i in range(n):
		await physics_frame

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func approach(cat: CharacterBody3D, door: Node3D, inside: bool) -> void:
	var yaw := PI if inside else 0.0
	cat.global_position = door.global_position + Vector3(0,0.05,-1.4 if inside else 1.4)
	cat.rotation = Vector3.ZERO
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = yaw
	cat.visual.rotation.y = yaw
	cat.update_model_collision(yaw)
	cat.set_physics_process(true)

func run() -> void:
	root.get_node("GameState").begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await tick(4)
	var teacher: CharacterBody3D = game.get_node("Teacher")
	teacher.set_physics_process(false)
	game.get_node("LevelGeometry/PoliceCheckpoint").set_physics_process(false)
	var cat: CharacterBody3D = game.cat
	var door: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_04_Left")
	var entry: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_03")
	var neighbor: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_04_Right")
	check(door.locked and not door.opened,"classroom east door is locked in saved scene")
	var details: Node3D = game.get_node("LevelGeometry/CampusWallDetails")
	var no_markers := true
	for prefix in ["WoodDoor_03","WoodDoor_19"]:
		for group in ["DoorSigns","ExitSigns"]:
			for n in details.get_node(group).get_children():
				no_markers = no_markers and not str(n.name).begins_with(prefix)
	check(no_markers,"both photographed doorways have no plaques, exit signs or plans")
	check(details.has_node("DoorSigns/WoodDoor_05Plate") and details.has_node("ExitSigns/WoodDoor_05Exit") and details.has_node("DoorSigns/WoodDoor_20Plate"),"other east corridor signs remain")
	door.toggle()
	door.set_open(true)
	teacher.global_position = door.global_position + Vector3(0,0,-1)
	check(not door.request_open(teacher) and not door.opened,"toggle, direct open and assistant open requests all respect lock")
	var leaf_rids: Array[RID] = teacher.openable_leaf_rids()
	var excluded_locked := false
	for rid in teacher.leaf_owners:
		if teacher.leaf_owners[rid] == door:
			excluded_locked = excluded_locked or leaf_rids.has(rid)
	check(not excluded_locked,"locked door remains an obstacle in planning grid")
	entry.set_open(true)
	neighbor.set_open(true)
	await tick(35)
	teacher.refresh_door_navigation()
	check(entry.opened and neighbor.opened,"classroom entrance and neighboring classroom door still open")
	var a: Vector2i = teacher.find_open_cell(teacher.cell_from_world(door.global_position + Vector3(0,0,-1.8)))
	var b: Vector2i = teacher.find_open_cell(teacher.cell_from_world(door.global_position + Vector3(0,0,1.8)))
	check(teacher.grid.get_id_path(a,b).is_empty() and teacher.door_grid.get_id_path(a,b).is_empty(),"classroom bypass into east corridor is unreachable")
	for inside in [true,false]:
		approach(cat,door,inside)
		game.current_target = ""
		await tick(3)
		key(KEY_E,true)
		await tick(1)
		key(KEY_E,false)
		await tick(35)
		check(not door.opened,"E cannot open locked door from " + ("classroom" if inside else "corridor"))
		key(KEY_SHIFT,true)
		key(KEY_W,true)
		cat.velocity.y = 4.0
		for i in range(90):
			await physics_frame
		key(KEY_W,false)
		key(KEY_SHIFT,false)
		var blocked: bool = cat.global_position.z < door.global_position.z - 0.35 if inside else cat.global_position.z > door.global_position.z + 0.35
		check(blocked,"cat sprint and jump stay on " + ("classroom" if inside else "corridor") + " side")
		check(is_zero_approx(door.get_node("LeftLeaf").rotation.y) and is_zero_approx(door.get_node("RightLeaf").rotation.y),"both locked door leaves remain closed")
	# Walk into the same classroom using the photographed, unlocked entrance.
	approach(cat,entry,false)
	key(KEY_W,true)
	for i in range(80):
		await physics_frame
	key(KEY_W,false)
	check(cat.global_position.z < entry.global_position.z - 0.8,"photographed entrance still lets cat enter classroom")
	cat.set_physics_process(false)
	print("LOCKED_CLASSROOM_RESULT checks=",checks," failures=",failures)
	game.queue_free()
	await process_frame
	await process_frame
	call_deferred("quit",failures)
