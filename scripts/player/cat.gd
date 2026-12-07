extends CharacterBody3D

signal noise_made(location: Vector3, radius: float)
signal paw_step_made(landing: bool)
signal mp_changed(current: float, maximum: float)
signal interact_pressed
signal escape_taunt_finished

const NORMAL_SPEED := 3.5
const SPRINT_SPEED := 6.0
const MAX_MP := 100.0
const SPRINT_DRAIN_RATE := 28.0
const MP_REGEN_RATE := 18.0

var escape_taunting := false
var escape_taunt_tween: Tween
var escape_taunt_audio: AudioStreamPlayer

var body_collision: CollisionShape3D
var head_collision: CollisionShape3D
var body_collision_rest := Transform3D.IDENTITY
var head_collision_rest := Transform3D.IDENTITY

var camera_pivot: Node3D
var visual: Node3D
var camera: Camera3D
const PAW_SOUNDS := [
	preload("res://assets/audio/cat_paw_1.wav"),
	preload("res://assets/audio/cat_paw_2.wav"),
	preload("res://assets/audio/cat_paw_3.wav"),
]
const PAW_SPACING := [0.48, 0.60, 0.48, 0.72]
var paw_audio: AudioStreamPlayer3D
var paw_distance := 0.0
var paw_index := 0
var paw_sample := -1
var footstep_timer := 0.0
var controls_enabled := true
var sprint_exhausted := false
var mp := MAX_MP
var hiding := false

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.22
	capsule.height = 0.5
	collision.shape = capsule
	collision.position.y = 0.25
	add_child(collision)
	paw_audio = AudioStreamPlayer3D.new()
	paw_audio.name = "PawFootsteps"
	paw_audio.position.y = 0.03
	paw_audio.unit_size = 5.0
	paw_audio.max_distance = 16.0
	add_child(paw_audio)
	# Match the visible body and head; the small upright capsule still handles feet.
	body_collision = CollisionShape3D.new()
	body_collision.name = "BodyCollision"
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(0.37, 0.34, 0.57)
	body_collision.shape = body_shape
	body_collision.position = Vector3(0, 0.28, 0)
	add_child(body_collision)
	body_collision_rest = body_collision.transform
	head_collision = CollisionShape3D.new()
	head_collision.name = "HeadCollision"
	var head_shape := BoxShape3D.new()
	head_shape.size = Vector3(0.34, 0.31, 0.32)
	head_collision.shape = head_shape
	head_collision.position = Vector3(0, 0.38, -0.34)
	add_child(head_collision)
	head_collision_rest = head_collision.transform
	visual = $CatVisual
	escape_taunt_audio = AudioStreamPlayer.new()
	escape_taunt_audio.name = "EscapeTauntSound"
	escape_taunt_audio.stream = preload("res://assets/audio/escape_taunt.wav")
	escape_taunt_audio.volume_db = -8.0
	add_child(escape_taunt_audio)
	camera_pivot = Node3D.new()
	camera_pivot.position.y = 0.45
	add_child(camera_pivot)
	var boom := SpringArm3D.new()
	boom.spring_length = 3.5
	boom.margin = 0.12
	boom.collision_mask = 1
	boom.add_excluded_object(get_rid())
	camera_pivot.add_child(boom)
	camera = Camera3D.new()
	camera.current = true
	boom.add_child(camera)
	camera_pivot.rotation.x = deg_to_rad(-18)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func play_escape_taunt(exit_position: Vector3) -> void:
	if escape_taunting:
		return
	escape_taunting = true
	var base_visual := visual.transform
	var head := visual.get_node("Head") as Node3D
	var tail := visual.get_node("Tail") as Node3D
	var base_head := head.transform
	var base_tail := tail.transform
	escape_taunt_tween = create_tween()
	escape_taunt_tween.set_trans(Tween.TRANS_SINE)
	# Hop through the open gate, turn back and flick the tail four times.
	escape_taunt_tween.tween_property(self, "global_position", exit_position, 0.32)
	escape_taunt_tween.parallel().tween_property(visual, "rotation:y", PI - 0.3, 0.32)
	escape_taunt_tween.parallel().tween_property(visual, "position:y", base_visual.origin.y + 0.24, 0.16)
	escape_taunt_tween.tween_property(visual, "position:y", base_visual.origin.y, 0.14)
	escape_taunt_tween.tween_callback(escape_taunt_audio.play)
	escape_taunt_tween.tween_property(head, "rotation:x", head.rotation.x - 0.18, 0.12)
	for i in range(4):
		var side := -1.0 if i % 2 == 0 else 1.0
		escape_taunt_tween.tween_property(tail, "rotation:y", side * 0.7, 0.14)
		escape_taunt_tween.parallel().tween_property(visual, "rotation:y", PI + side * 0.25, 0.14)
		escape_taunt_tween.parallel().tween_property(visual, "rotation:z", side * 0.09, 0.14)
		escape_taunt_tween.parallel().tween_property(head, "rotation:z", side * 0.12, 0.14)
	escape_taunt_tween.tween_interval(0.26)
	escape_taunt_tween.tween_property(visual, "transform", base_visual, 0.2)
	escape_taunt_tween.parallel().tween_property(head, "transform", base_head, 0.2)
	escape_taunt_tween.parallel().tween_property(tail, "transform", base_tail, 0.2)
	escape_taunt_tween.tween_callback(func():
		visual.transform = base_visual
		head.transform = base_head
		tail.transform = base_tail
		escape_taunting = false
		escape_taunt_finished.emit()
	)

func is_hidden_from_teacher() -> bool:
	if hiding:
		return true
	var start := global_position + Vector3.UP * 0.35
	var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.UP * 0.55, 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		elif controls_enabled and event.physical_keycode == KEY_E:
			interact_pressed.emit()
		elif controls_enabled and not hiding and event.physical_keycode == KEY_SPACE and is_on_floor():
			velocity.y = 4.0
			noise_made.emit(global_position, 3.0)
	if controls_enabled and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_pivot.rotate_y(-event.relative.x * 0.003)
		camera_pivot.rotation.x = clamp(camera_pivot.rotation.x - event.relative.y * 0.003, deg_to_rad(-55), deg_to_rad(85))

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	var input := Vector2.ZERO
	if controls_enabled and not hiding:
		input = Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized()
	var shift_pressed := Input.is_physical_key_pressed(KEY_SHIFT)
	if not shift_pressed:
		sprint_exhausted = false
	var sprinting := shift_pressed and not sprint_exhausted and input != Vector2.ZERO and mp > 0.0
	var direction := camera_pivot.global_basis * Vector3(input.x, 0, input.y)
	direction.y = 0
	direction = direction.normalized()
	var speed := SPRINT_SPEED if sprinting else NORMAL_SPEED
	velocity.x = move_toward(velocity.x, direction.x * speed, 14.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 14.0 * delta)
	if direction.length() > 0.1:
		turn_toward_movement(atan2(-direction.x, -direction.z), delta)
	update_model_collision(visual.rotation.y)
	var was_grounded := is_on_floor()
	var before_move := global_position
	move_and_slide()
	var distance_moved := Vector2(global_position.x - before_move.x, global_position.z - before_move.z).length()
	var previous_mp := mp
	if sprinting and distance_moved > 0.005:
		mp = maxf(0.0, mp - SPRINT_DRAIN_RATE * delta)
		if mp == 0.0:
			sprint_exhausted = true
			var horizontal := Vector2(velocity.x, velocity.z).limit_length(NORMAL_SPEED)
			velocity.x = horizontal.x
			velocity.z = horizontal.y
	else:
		mp = minf(MAX_MP, mp + MP_REGEN_RATE * delta)
	if mp != previous_mp:
		mp_changed.emit(mp, MAX_MP)
	if not controls_enabled or hiding:
		paw_distance = 0.0
		footstep_timer = 0.0
		return
	if is_on_floor() and not was_grounded:
		play_paw_step(true)
		paw_distance = 0.0
	elif is_on_floor() and distance_moved > 0.005:
		paw_distance += distance_moved
		var spacing: float = PAW_SPACING[paw_index % PAW_SPACING.size()]
		if paw_distance >= spacing:
			paw_distance -= spacing
			play_paw_step(false)
		footstep_timer -= delta
		if footstep_timer <= 0:
			noise_made.emit(global_position, 3.0)
			footstep_timer = 0.4
	else:
		paw_distance = 0.0
		footstep_timer = 0.0

func update_model_collision(yaw: float) -> void:
	var turn := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	body_collision.transform = turn * body_collision_rest
	head_collision.transform = turn * head_collision_rest

func turn_toward_movement(target_yaw: float, delta: float) -> void:
	var requested := lerp_angle(visual.rotation.y, target_yaw, minf(12.0 * delta, 1.0))
	var start_yaw := visual.rotation.y
	var turn_delta := angle_difference(start_yaw, requested)
	var steps := maxi(1, ceili(absf(turn_delta) / 0.06))
	# Swept rotation: test small angles so the nose cannot swing through a corner.
	for step in range(1, steps + 1):
		var candidate := start_yaw + turn_delta * float(step) / float(steps)
		if not model_turn_is_clear(candidate):
			break
		visual.rotation.y = candidate

func model_turn_is_clear(yaw: float) -> bool:
	var turn := global_transform * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.shape = body_collision.shape
	query.transform = turn * body_collision_rest
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	query.shape = head_collision.shape
	query.transform = turn * head_collision_rest
	return space.intersect_shape(query, 1).is_empty()

func play_paw_step(landing: bool) -> void:
	# Choose another short pad sound to avoid a repeating boot-like sample.
	paw_sample = (paw_sample + randi_range(1, PAW_SOUNDS.size() - 1)) % PAW_SOUNDS.size()
	paw_audio.stream = PAW_SOUNDS[paw_sample]
	paw_audio.pitch_scale = randf_range(0.94, 1.09)
	paw_audio.volume_db = -11.0 if landing else -15.0
	paw_audio.play()
	paw_index += 1
	paw_step_made.emit(landing)
