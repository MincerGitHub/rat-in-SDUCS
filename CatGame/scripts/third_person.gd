extends CharacterBody3D

var active := true
var yaw := PI / 2.0
var pitch := -0.20
var pivot: Node3D
var arm: SpringArm3D
var camera: Camera3D
var model: Node3D
var left_leg: MeshInstance3D
var right_leg: MeshInstance3D
var stride := 0.0
const SPAWN := Vector3(0, 0.15, 0)

func _ready() -> void:
	name = "PreviewCharacter"
	position = SPAWN
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.75
	collider.shape = capsule
	collider.position.y = 0.875
	add_child(collider)
	model = Node3D.new()
	add_child(model)
	model.rotation.y = yaw
	part("Body",Vector3(0,1.12,0),Vector3(0.48,0.60,0.28),Color("397bc9"))
	part("Head",Vector3(0,1.61,0),Vector3(0.30,0.32,0.28),Color("e6bb96"))
	part("Face",Vector3(0,1.62,-0.15),Vector3(0.22,0.08,0.03),Color("243547"))
	part("LeftArm",Vector3(-0.32,1.10,0),Vector3(0.15,0.56,0.17),Color("397bc9"))
	part("RightArm",Vector3(0.32,1.10,0),Vector3(0.15,0.56,0.17),Color("397bc9"))
	left_leg = part("LeftLeg",Vector3(-0.14,0.43,0),Vector3(0.19,0.78,0.22),Color("263747"))
	right_leg = part("RightLeg",Vector3(0.14,0.43,0),Vector3(0.19,0.78,0.22),Color("263747"))
	pivot = Node3D.new()
	pivot.position.y = 1.35
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.spring_length = 3.2
	arm.margin = 0.18
	var probe := SphereShape3D.new()
	probe.radius = 0.16
	arm.shape = probe
	arm.add_excluded_object(get_rid())
	pivot.add_child(arm)
	camera = Camera3D.new()
	camera.near = 0.05
	camera.fov = 68
	arm.add_child(camera)
	camera.current = true
	update_orbit()

func part(title: String,pos: Vector3,size: Vector3,color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	instance.material_override = mat
	model.add_child(instance)
	return instance

func update_orbit() -> void:
	pivot.rotation = Vector3(pitch,yaw,0)

func orbit(relative: Vector2) -> void:
	yaw -= relative.x * 0.003
	pitch = clampf(pitch-relative.y*0.003,-0.48,0.12)
	update_orbit()

func reset_camera() -> void:
	yaw = model.rotation.y
	pitch = -0.20
	arm.spring_length = 3.2
	update_orbit()
	camera.transform = Transform3D.IDENTITY
	camera.position.z = arm.spring_length
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.make_current()

func respawn() -> void:
	position = SPAWN
	velocity = Vector3.ZERO
	model.rotation.y = PI / 2.0
	reset_camera()

func _physics_process(delta: float) -> void:
	var move := Vector2.ZERO
	if active:
		move.x = float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
		move.y = float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))
	var direction := Vector3(move.x,0,move.y).normalized().rotated(Vector3.UP,yaw)
	var speed := 7.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.0
	velocity.x = move_toward(velocity.x,direction.x*speed,delta*24)
	velocity.z = move_toward(velocity.z,direction.z*speed,delta*24)
	if not is_on_floor(): velocity.y -= 18.0*delta
	elif active and Input.is_physical_key_pressed(KEY_SPACE): velocity.y = 5.0
	else: velocity.y = 0
	move_and_slide()
	if direction.length_squared() > 0.01:
		model.rotation.y = lerp_angle(model.rotation.y,atan2(-direction.x,-direction.z),minf(1,delta*12))
		stride += delta*speed*2.5
		left_leg.rotation.x = sin(stride)*0.32
		right_leg.rotation.x = -sin(stride)*0.32
	else:
		left_leg.rotation.x = 0
		right_leg.rotation.x = 0
	if position.y < -12: respawn()