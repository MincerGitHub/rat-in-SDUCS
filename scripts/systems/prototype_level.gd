extends Node3D

const COLLEGE_SPAWNS := ["Spawn_A", "Spawn_B", "Spawn_C", "Spawn_D"]
const CHEW_SECONDS := 2.0

var cat: CharacterBody3D
var objectives := {}
var game_state: Node
var current_target := ""
var hold_time := 0.0
var chew_noise_timer := 0.0
var result_label: Label
var result_detail: Label
var cage_quiz: Node3D
var captured_transform := Transform3D.IDENTITY
var captured_visual_rotation := Vector3.ZERO
var captured_physics_enabled := true
var geometry_process_mode := Node.PROCESS_MODE_INHERIT
var result_overlay: Control
var result_button: Button
var finished := false
var capturing := false
var capture_camera: Camera3D
var capture_lift_tween: Tween
var hiding_entrance := Vector3(-12, 0, 6.4)
var hiding_inside := Vector3(-12, 0, 7.4)
var spawn_markers: Array[Marker3D] = []
var spawn_colors := [Color("#3b82f6"), Color("#ef4444"), Color("#22c55e"), Color("#eab308")]
var return_offsets := [Vector3(1.8, -0.08, 0), Vector3(0, -0.08, 1.8), Vector3(0, -0.08, 1.8), Vector3(0, -0.08, 1.8)]
var return_pads: Array[StaticBody3D] = []

@onready var task_panel: PanelContainer = $HUD/TaskPanel
@onready var mp_bar: ProgressBar = $HUD/MPBarRoot/MPPanel/Layout/Bar
@onready var mp_label: Label = $HUD/MPBarRoot/MPPanel/Layout/MPLabel

func _ready() -> void:
	game_state = get_node("/root/GameState")
	cat = $Cat
	var progress := ProgressBar.new()
	progress.name = "ChewProgress"
	progress.custom_minimum_size = Vector2(132, 14)
	progress.max_value = CHEW_SECONDS
	progress.step = 0.01
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#172735")
	background.border_color = Color("#bfd6e8")
	background.set_border_width_all(1)
	background.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#ffae63")
	fill.set_corner_radius_all(5)
	progress.add_theme_stylebox_override("background", background)
	progress.add_theme_stylebox_override("fill", fill)
	$HUD.add_child(progress)
	progress.hide()
	mp_bar.max_value = cat.MAX_MP
	mp_bar.value = cat.mp
	mp_label.text = "MP %d / %d" % [ceili(cat.mp), int(cat.MAX_MP)]
	cat.mp_changed.connect(func(current: float, maximum: float):
		mp_bar.value = current
		mp_label.text = "MP %d / %d" % [ceili(current), int(maximum)]
	)
	for marker_name in COLLEGE_SPAWNS:
		spawn_markers.append($LevelGeometry.get_node(marker_name))
	cat.global_position = Vector3(6.48, 4.4, 16.6)
	cat.camera_pivot.rotation.y = PI
	$LevelGeometry/RooftopCatHouse/StartSign.game_started.connect(_on_game_started)
	$Teacher.global_position = $LevelGeometry/TeacherSpawn.global_position
	hiding_entrance = $LevelGeometry/HideEntrance.global_position
	hiding_inside = $LevelGeometry/HideInside.global_position
	for key in ["cable", "mouse", "bell"]:
		objectives[key] = $Objectives.get_node(key)
		if game_state.completed.has(key):
			objectives[key].visible = false
			objectives[key].collision_layer = 0
	$Objectives/Exit.visible = false
	$Objectives/Exit.collision_layer = 0
	build_return_pads()
	build_result_ui()
	cat.interact_pressed.connect(interact)
	cat.noise_made.connect(func(location: Vector3, radius: float):
		emit_noise(location, radius)
	)
	cage_quiz = preload("res://scenes/objects/quiz_cage.tscn").instantiate()
	add_child(cage_quiz)
	cage_quiz.escaped.connect(escape_cage)
	cage_quiz.escape_taunt_requested.connect(func():
		cat.play_escape_taunt(cage_quiz.global_position + Vector3(0.15, 0.08, 1.65))
	)
	cat.escape_taunt_finished.connect(cage_quiz.finish_escape_taunt)
	cage_quiz.failed.connect(func(reason: String): end_game(false, reason))
	$Teacher.caught.connect(capture_cat)
	$Teacher/TeacherVisual.capture_grabbed.connect(lift_captured_cat)
	$Teacher/TeacherVisual.capture_finished.connect(begin_cage_quiz)
	update_task_panel()
	$Teacher.set_physics_process(game_state.match_active)
	task_panel.visible = game_state.match_active

func _on_game_started() -> void:
	$Teacher.set_physics_process(true)
	task_panel.show()
	update_task_panel()

func build_return_pads() -> void:
	for index in game_state.active_spawns:
		var pad := StaticBody3D.new()
		pad.name = "ReturnPad_%d" % index
		pad.position = spawn_markers[index].global_position + return_offsets[index]
		add_child(pad)
		var marker := spawn_markers[index]
		var badge := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.8
		cylinder.bottom_radius = 0.8
		cylinder.height = 0.05
		var badge_material := StandardMaterial3D.new()
		badge_material.albedo_color = spawn_colors[index]
		cylinder.material = badge_material
		badge.mesh = cylinder
		badge.position = marker.global_position + Vector3(0, -0.02, 0)
		add_child(badge)
		var mesh := MeshInstance3D.new()
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(1.5, 0.05, 1.5)
		var material := StandardMaterial3D.new()
		material.albedo_color = spawn_colors[index]
		box_mesh.material = material
		mesh.mesh = box_mesh
		pad.add_child(mesh)
		var label := Label3D.new()
		label.text = "站上色块返回猫窝"
		label.position.y = 0.8
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		pad.add_child(label)
		return_pads.append(pad)

func build_result_ui() -> void:
	result_overlay = Control.new()
	result_overlay.name = "ResultOverlay"
	result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.visible = false
	$HUD.add_child(result_overlay)
	var background := ColorRect.new()
	background.color = Color(0, 0, 0, 0.75)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.add_child(background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_overlay.add_child(center)
	var layout := VBoxContainer.new()
	center.add_child(layout)
	result_label = Label.new()
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 36)
	layout.add_child(result_label)
	result_detail = Label.new()
	result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_detail.custom_minimum_size.x = 420
	layout.add_child(result_detail)
	result_button = Button.new()
	result_button.text = "返回猫窝"
	result_button.custom_minimum_size = Vector2(180, 48)
	result_button.pressed.connect(func(): return_home("结算返回"))
	layout.add_child(result_button)

func update_task_panel() -> void:
	for key in objectives:
		var checkbox: CheckBox = task_panel.get_node("Tasks/" + key)
		checkbox.set_pressed_no_signal(game_state.completed.has(key))

func _process(delta: float) -> void:
	var progress: ProgressBar = $HUD/ChewProgress
	progress.hide()
	if not game_state.match_active or finished or capturing or cage_quiz.active:
		hold_time = 0.0
		chew_noise_timer = 0.0
		return
	for pad in return_pads:
		if Vector2(cat.global_position.x - pad.global_position.x, cat.global_position.z - pad.global_position.z).length() < 1.0:
			return_home("色块返回")
			return
	if cat.hiding:
		current_target = "hiding"
		hold_time = 0.0
		chew_noise_timer = 0.0
		return
	current_target = ""
	var closest := 1.6
	for key in objectives:
		if game_state.completed.has(key):
			continue
		var p: Vector3 = objectives[key].global_position
		var distance := Vector2(p.x - cat.global_position.x, p.z - cat.global_position.z).length()
		if distance < closest:
			closest = distance
			current_target = key
	if Vector2(cat.global_position.x - hiding_entrance.x, cat.global_position.z - hiding_entrance.z).length() < 1.0 and current_target == "":
		current_target = "hiding"
	if current_target == "cable" and Input.is_physical_key_pressed(KEY_E):
		hold_time += delta
		chew_noise_timer -= delta
		if chew_noise_timer <= 0:
			play_sound(preload("res://assets/audio/chew.wav"), cat.global_position)
			emit_noise(cat.global_position, 4.5)
			chew_noise_timer = 0.7
		progress.value = hold_time
		if hold_time >= CHEW_SECONDS:
			complete_objective("cable")
		else:
			var camera := get_viewport().get_camera_3d()
			var point: Vector3 = objectives["cable"].global_position + Vector3.UP * 0.45
			progress.position = camera.unproject_position(point) - Vector2(progress.size.x * 0.5, progress.size.y)
			progress.visible = not camera.is_position_behind(point)
	else:
		hold_time = 0.0
		chew_noise_timer = 0.0
		progress.value = 0.0
	if game_state.completed.size() == 3:
		end_game(true)

func interact() -> void:
	if not game_state.match_active or finished or capturing or cage_quiz.active:
		return
	if current_target == "hiding":
		cat.hiding = not cat.hiding
		cat.global_position = hiding_inside if cat.hiding else hiding_entrance
		cat.velocity = Vector3.ZERO
	elif current_target in ["mouse", "bell"]:
		complete_objective(current_target)

func complete_objective(key: String) -> void:
	if not game_state.match_active or finished or capturing or cage_quiz.active or game_state.completed.has(key):
		return
	game_state.complete_objective(key)
	var object: Node3D = objectives[key]
	emit_noise(object.global_position, 9.0 if key == "bell" else 5.0)
	var sound: AudioStream = preload("res://assets/audio/bell.wav") if key == "bell" else (preload("res://assets/audio/chew.wav") if key == "cable" else preload("res://assets/audio/pickup.wav"))
	play_sound(sound, object.global_position)
	object.visible = false
	object.collision_layer = 0
	var trace := box($Objectives, "Trace", Vector3(0.4, 0.06, 0.4), Vector3(object.position.x, 0.05, object.position.z), Color.ORANGE_RED)
	trace.collision_layer = 0
	trace.add_to_group("traces")
	update_task_panel()

func play_sound(stream: AudioStream, location: Vector3, volume: float = -5.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	player.global_position = location
	player.finished.connect(player.queue_free)
	player.play()

func emit_noise(location: Vector3, radius: float) -> void:
	$Teacher.hear(location, radius)

func capture_cat() -> void:
	if not game_state.match_active or finished or capturing or cage_quiz.active or $Teacher.capture_grace_left > 0:
		return
	capturing = true
	captured_transform = cat.global_transform
	captured_visual_rotation = cat.visual.rotation
	captured_physics_enabled = cat.is_physics_processing()
	geometry_process_mode = $LevelGeometry.process_mode
	current_target = ""
	hold_time = 0.0
	chew_noise_timer = 0.0
	cat.hiding = false
	cat.controls_enabled = false
	cat.velocity = Vector3.ZERO
	cat.set_physics_process(false)
	$Teacher.set_physics_process(false)
	$LevelGeometry.process_mode = Node.PROCESS_MODE_DISABLED
	$Teacher.velocity = Vector3.ZERO
	var offset: Vector3 = cat.global_position - $Teacher.global_position
	if Vector2(offset.x, offset.z).length() > 0.01:
		$Teacher.rotation.y = atan2(-offset.x, -offset.z)
	task_panel.hide()
	$Teacher.label.hide()
	$Objectives.hide()
	show_capture_camera()
	$Teacher/TeacherVisual.play_capture()

func show_capture_camera() -> void:
	if capture_camera == null:
		capture_camera = Camera3D.new()
		capture_camera.name = "CaptureCamera"
		capture_camera.fov = 48
		add_child(capture_camera)
	var teacher: CharacterBody3D = $Teacher
	var forward := -teacher.global_basis.z
	var right := teacher.global_basis.x
	var focus := teacher.global_position + forward * 0.35 + Vector3.UP * 0.8
	var best_position := focus + Vector3.UP
	var best_distance := 0.0
	for side in [-1.0, 1.0]:
		var candidate: Vector3 = teacher.global_position + forward * 1.2 + right * side * 2.25 + Vector3.UP * 1.45
		var query := PhysicsRayQueryParameters3D.create(focus, candidate, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			candidate = hit.position + hit.normal * 0.15
		var distance := candidate.distance_to(focus)
		if distance > best_distance:
			best_distance = distance
			best_position = candidate
	capture_camera.global_position = best_position
	capture_camera.look_at(focus)
	capture_camera.make_current()

func lift_captured_cat() -> void:
	if not capturing or finished:
		return
	cat.visual.rotation = Vector3.ZERO
	capture_lift_tween = create_tween().set_parallel(true)
	capture_lift_tween.tween_property(cat, "global_position", $Teacher.to_global(Vector3(0, 0.64, -0.45)), 0.18)
	capture_lift_tween.tween_property(cat, "rotation:y", $Teacher.rotation.y + PI * 0.5, 0.18)

func begin_cage_quiz() -> void:
	if not capturing or finished:
		return
	capturing = false
	cat.global_position = cage_quiz.get_node("Prisoner").global_position
	cat.rotation = Vector3.ZERO
	cat.visual.rotation = Vector3.ZERO
	cage_quiz.start()

func escape_cage() -> void:
	cat.global_transform = captured_transform
	cat.visual.rotation = captured_visual_rotation
	cat.velocity = Vector3.ZERO
	cat.controls_enabled = true
	cat.set_physics_process(captured_physics_enabled)
	cat.camera.make_current()
	cage_quiz.hide()
	$LevelGeometry.process_mode = geometry_process_mode
	$Teacher.resume_after_escape(5.0)
	$Teacher.label.show()
	$Objectives.show()
	task_panel.show()
	update_task_panel()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func end_game(won: bool, reason: String = "") -> void:
	if finished:
		return
	finished = true
	capturing = false
	$Teacher/TeacherVisual.cancel_capture()
	if capture_lift_tween:
		capture_lift_tween.kill()
	cage_quiz.active = false
	cage_quiz.overlay.hide()
	cat.set_physics_process(false)
	$LevelGeometry.process_mode = Node.PROCESS_MODE_DISABLED
	cat.controls_enabled = false
	$Teacher.set_physics_process(false)
	game_state.finish_match("完成任务" if won else reason)
	result_detail.text = "三个任务全部完成！" if won else "Game Over\n" + reason
	result_label.text = "成功" if won else "失败"
	task_panel.visible = false
	result_overlay.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	result_button.grab_focus()

func return_home(_reason: String) -> void:
	if capturing or cage_quiz.active:
		return
	if not finished:
		game_state.leave_classroom()
	if finished:
		get_tree().reload_current_scene()
		return
	cat.global_position = Vector3(6.48, 4.4, 16.6)
	cat.velocity = Vector3.ZERO
	cat.camera_pivot.rotation.y = PI


func box(parent: Node3D, object_name: String, size: Vector3, pos: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = object_name
	parent.add_child(body)
	body.position = pos
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	shape.material = material
	mesh.mesh = shape
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var collider := BoxShape3D.new()
	collider.size = size
	collision.shape = collider
	body.add_child(collision)
	return body
