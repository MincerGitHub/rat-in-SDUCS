extends Node3D

@onready var camera: Camera3D = $Camera3D
var top_view := false
var third_person := true
var roof_visible := true
var player: CharacterBody3D
var controls: Label

func _ready() -> void:
	roof_visible = $Ceilings.visible
	# Give the existing roof collision so the follow camera stays below it.
	for ceiling in $Ceilings.get_children():
		if ceiling is MeshInstance3D and ceiling.get_child_count() == 0:
			ceiling.create_trimesh_collision()
	player = CharacterBody3D.new()
	player.set_script(load("res://scripts/third_person.gd"))
	add_child(player)
	for child in get_children():
		if child is CanvasLayer:
			for item in child.get_children():
				if item is Label: controls = item
	set_character_mode(true)

func set_character_mode(enabled: bool) -> void:
	third_person = enabled
	player.active = enabled
	if enabled:
		top_view = false
		player.reset_camera()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		reset_view()
	update_controls()

func update_controls() -> void:
	if controls:
		controls.text = "CATGAME  /  THIRD PERSON" if third_person else "CATGAME  /  BUILDING OVERVIEW"
		controls.text += "\n150 m building length  |  4 m floor height\n\nWASD Move  |  Shift Run  |  Space Jump  |  E Open/Close Door\nMouse Look  |  Wheel Distance  |  Esc Release mouse\nV Character / Overview  |  Tab Plan  |  R Roof  |  F Reset"

func reset_view() -> void:
	top_view = false
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.position = Vector3(0,115,111)
	camera.look_at(Vector3(0,0,12))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_V: set_character_mode(not third_person)
			KEY_F:
				if third_person: player.respawn()
				else: reset_view()
			KEY_R:
				roof_visible = not roof_visible
				$Ceilings.visible = roof_visible
			KEY_TAB:
				if third_person: set_character_mode(false)
				top_view = not top_view
				if top_view:
					camera.projection = Camera3D.PROJECTION_ORTHOGONAL
					camera.size = 180
					camera.position = Vector3(0,144,12)
					camera.rotation = Vector3(-PI/2,0,0)
				else: reset_view()
	if event is InputEventMouseButton:
		if third_person and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif not third_person and event.button_index == MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var step := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			if third_person: player.arm.spring_length = clampf(player.arm.spring_length+step*0.3,1.2,5.0)
			elif top_view: camera.size = clampf(camera.size+step*4,20,300)
			else: camera.position += camera.global_basis.z*step*3
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if third_person: player.orbit(event.relative)
		elif not top_view:
			camera.rotation.y -= event.relative.x*0.003
			camera.rotation.x = clampf(camera.rotation.x-event.relative.y*0.003,-1.55,1.55)

func _process(delta: float) -> void:
	if third_person: return
	var movement := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): movement.z -= 1
	if Input.is_physical_key_pressed(KEY_S): movement.z += 1
	if Input.is_physical_key_pressed(KEY_A): movement.x -= 1
	if Input.is_physical_key_pressed(KEY_D): movement.x += 1
	var direction := camera.global_basis*movement
	if Input.is_physical_key_pressed(KEY_E): direction.y += 1
	if Input.is_physical_key_pressed(KEY_Q): direction.y -= 1
	camera.position += direction.limit_length()*delta*(30 if Input.is_physical_key_pressed(KEY_SHIFT) else 12)