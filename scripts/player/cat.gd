extends CharacterBody3D

signal noise_made(location: Vector3, radius: float)
signal interact_pressed

var camera_pivot: Node3D
var visual: Node3D
var camera: Camera3D
var footstep_timer := 0.0
var controls_enabled := true
var sneaking := false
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
	visual = $CatVisual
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
		camera_pivot.rotation.x = clamp(camera_pivot.rotation.x - event.relative.y * 0.003, deg_to_rad(-55), deg_to_rad(20))

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	var input := Vector2.ZERO
	if controls_enabled and not hiding:
		input = Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized()
	sneaking = controls_enabled and Input.is_physical_key_pressed(KEY_SHIFT)
	var direction := camera_pivot.global_basis * Vector3(input.x, 0, input.y)
	direction.y = 0
	direction = direction.normalized()
	var speed := 1.5 if sneaking else 3.5
	velocity.x = move_toward(velocity.x, direction.x * speed, 14.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 14.0 * delta)
	if direction.length() > 0.1:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-direction.x, -direction.z), 12 * delta)
		if is_on_floor():
			footstep_timer -= delta
			if footstep_timer <= 0:
				noise_made.emit(global_position, 1.0 if sneaking else 3.0)
				footstep_timer = 0.65 if sneaking else 0.4
	move_and_slide()
