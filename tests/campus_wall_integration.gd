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

func walk(cat: CharacterBody3D, start: Vector3, target: Vector3, yaw: float) -> bool:
	cat.global_position = start
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = yaw
	cat.visual.rotation.y = yaw
	cat.update_model_collision(yaw)
	cat.set_physics_process(true)
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.physical_keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	for i in range(520):
		await physics_frame
		if Vector2(cat.global_position.x-target.x,cat.global_position.z-target.z).length() < 0.18:
			break
	event.pressed = false
	Input.parse_input_event(event)
	print("WALL_WALK_END start=",start," end=",cat.global_position," target=",target," controls=",cat.controls_enabled)
	var reached := Vector2(cat.global_position.x-target.x,cat.global_position.z-target.z).length() < 0.25 and absf(cat.global_position.y) < 0.1
	cat.set_physics_process(false)
	return reached

func run() -> void:
	root.get_node("GameState").begin_match()
	var game: Node3D = load("res://scenes/levels/prototype.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await tick(4)
	game.get_node("Teacher").set_physics_process(false)
	# Decorated east wing is beyond the existing police checkpoint. Isolate its
	# traversal from the checkpoint script that clamps teleported test players.
	game.get_node("LevelGeometry/PoliceCheckpoint").set_physics_process(false)
	var details: Node3D = game.get_node("LevelGeometry/CampusWallDetails")
	var feature_count := 0
	var complete := true
	var above_floor := true
	for group in details.get_children():
		feature_count += group.get_child_count()
		for feature in group.get_children():
			var art: MeshInstance3D = feature.get_node("Artwork")
			complete = complete and art.mesh != null and art.mesh.material != null and art.mesh.material.albedo_texture != null
			above_floor = above_floor and feature.global_position.y - art.mesh.size.y*0.5 > 0.2
	check(details.get_child_count() == 6 and feature_count == 34,"six regions contain 34 wall features including photographed escape indicators")
	var signs_preserved := details.get_node("DoorSigns").get_child_count() == 4
	for plate in details.get_node("DoorSigns").get_children():
		signs_preserved = signs_preserved and plate.global_position.x > 0
	var photographed_west_exits := ["WoodDoor_15Exit", "WoodDoor_17Exit", "WestLowExit"]
	for indicator in details.get_node("ExitSigns").get_children():
		signs_preserved = signs_preserved and (indicator.global_position.x >= 0 or str(indicator.name) in photographed_west_exits)
	for indicator_name in photographed_west_exits:
		signs_preserved = signs_preserved and details.has_node("ExitSigns/" + indicator_name)
	check(signs_preserved, "west room plates stay handed off while photographed escape indicators are restored")
	check(complete,"all artwork meshes and textures resolve")
	check(above_floor,"all artwork stays above floor and traversal space")
	check(details.find_children("*","CollisionObject3D",true,false).is_empty(),"wall details introduce no new collision bodies")
	check(details.find_children("*","SubViewport",true,false).is_empty(),"wall details add no rendering viewports")
	var no_shadows := true
	for mesh in details.find_children("*","MeshInstance3D",true,false):
		no_shadows = no_shadows and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(no_shadows,"decorative wall meshes do not add shadow passes")
	check(details.get_node("EastCorridor/CollegeIntroduction").global_basis.z.z > 0.99,"east display wall faces corridor")
	check(details.get_node("WestCorridor/ManagementAndHonors").global_basis.z.z < -0.99,"west display wall faces corridor")
	check(details.get_node("Lobby/CollegeTV").global_basis.z.x < -0.99,"lobby TV faces west into hall")
	check(details.get_node("DutyRoom/DutyRoomPlate").global_basis.z.x > 0.99,"duty room plate faces hall")
	var unchanged_leaf_parent := true
	for plate in details.get_node("DoorSigns").get_children():
		unchanged_leaf_parent = unchanged_leaf_parent and not str(plate.get_path()).contains("WoodDoors")
	check(unchanged_leaf_parent,"room plates remain separate from moving door leaves")
	var door: Node3D = game.get_node("LevelGeometry/WoodDoors/WoodDoor_03")
	door.set_open(true)
	await tick(35)
	check(door.opened and not door.moving,"classroom door still opens")
	door.set_open(false)
	await tick(35)
	check(not door.opened and not door.moving,"classroom door still closes")
	check(await walk(game.cat,Vector3(18,0.05,0.7),Vector3(42,0,0.7),-PI/2),"cat can traverse decorated east corridor")
	check(await walk(game.cat,Vector3(-12,0.05,4.1),Vector3(-42,0,4.1),PI/2),"cat can traverse decorated west corridor")
	print("CAMPUS_WALL_RESULT checks=",checks," failures=",failures)
	quit(failures)
