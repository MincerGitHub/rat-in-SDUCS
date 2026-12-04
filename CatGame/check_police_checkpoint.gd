extends SceneTree
func _initialize():call_deferred("check")
func check():
	var scene=load("res://scenes/floor.tscn").instantiate()
	root.add_child(scene)
	root.size=Vector2i(1000,650)
	scene.set_character_mode(false)
	var player=scene.player
	var checkpoint=scene.get_node("PoliceCheckpoint")
	for i in range(5):await physics_frame
	var barrier=checkpoint.get_node("InvisibleCorridorBarrier")
	for z in [-3.65,0.6,4.9]:
		for y in [0.05,1.5]:
			for side in [-1,1]:
				var start=Transform3D(Basis.IDENTITY,Vector3(14.5+side*1.8,y,z))
				var hit=KinematicCollision3D.new()
				assert(player.test_move(start,Vector3(-side*4.0,0,0),hit),"Barrier must block passage including jumping")
				assert(hit.get_collider()==barrier or hit.get_collider()==checkpoint.get_node("Officer/OfficerBody"),"Must collide with the actual invisible wall")
	player.position=Vector3(11.4,0.05,1.1)
	player.active=true
	for i in range(60):await physics_frame
	assert(checkpoint.reacting,"Police must react to nearby player")
	var head=checkpoint.skeleton.find_bone("head")
	var pose_before=checkpoint.skeleton.get_bone_pose_rotation(head)
	for i in range(12):await physics_frame
	assert(not pose_before.is_equal_approx(checkpoint.skeleton.get_bone_pose_rotation(head)),"Refusal animation must advance")
	for step in range(65):
		player.position=Vector3(11.4,0.05,-3.2+7.0*float(step)/60.0)
		player.velocity.z=7.0
		await physics_frame
		if step>25:assert(absf(checkpoint.officer.position.z-player.position.z)<0.65,"Officer must keep ahead of sprinting player")
	player.velocity=Vector3.ZERO
	assert(checkpoint.skeleton.has_node("DetailedHandR"),"Detailed articulated hand must be built")
	player.position.z=3.5
	for i in range(180):await physics_frame
	assert(checkpoint.officer.position.z>2.8,"Police must move across corridor to block player")
	player.model.visible=false
	scene.camera.position=Vector3(11.25,1.55,3.9)
	scene.camera.look_at(checkpoint.officer.position+Vector3(0,1,0))
	for i in range(40):await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://police_checkpoint_preview.jpg",0.9)
	player.position=Vector3(0,0.05,0)
	for i in range(60):await physics_frame
	assert(not checkpoint.reacting,"Police must return to idle when player leaves")
	for i in range(180):await physics_frame
	assert(checkpoint.walk_blend<0.01,"Legs must settle when officer stops")
	player.position=Vector3(12,0.05,0)
	await physics_frame
	await physics_frame
	player.position=Vector3(16,0.05,0)
	await physics_frame
	await physics_frame
	assert(player.position.x<=13.271,"Swept backstop must reject large-step crossing")
	assert(checkpoint.officer.has_node("OfficerBody/OfficerCapsule"),"Officer requires real body collision")
	print("PASS: idle legs, officer collision and large-step crossing guard")
	print("PASS: 12 bidirectional collision/jump checks; approach reaction; lateral pursuit; gesture animation; idle reset")
	quit()