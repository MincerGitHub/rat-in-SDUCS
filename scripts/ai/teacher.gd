extends CharacterBody3D

signal caught

var cat: CharacterBody3D

@export_category("教师行为参数")
@export var patrol_speed: float = 1.8
@export var patrol_route_path: NodePath = NodePath("../PatrolRoute")
@export var investigate_speed: float = 2.5
@export var chase_speed: float = 4.0
@export var vision_range: float = 9.0
@export var catch_distance: float = 0.8
@export var lost_sight_time: float = 3.0
@export var wait_at_destination: float = 2.5
@export var path_rebuild_interval: float = 0.25

const NAV_ORIGIN := Vector2(-76, -32)
const NAV_SIZE := Vector2i(304, 128)
const NAV_STEP := 0.5

var grid := AStarGrid2D.new()
var points: Array[Vector3] = [Vector3(-12, 0, 0), Vector3(-4, 0, 0), Vector3(4, 0, 0), Vector3(12, 0, 0)]
var patrol_index := 0
var state := "巡逻"
var destination := Vector3.ZERO
var path: Array[Vector2i] = []
var path_index := 0
var path_timer := 0.0
var wait_timer := 0.0
var lost_timer := 0.0
var facing := Vector3.LEFT
var label: Label3D
var last_seen := Vector3.ZERO
var visited_traces: Array[Node3D] = []
var capture_grace_left := 0.0

func resume_after_escape(safe_seconds: float) -> void:
	capture_grace_left = safe_seconds
	state = "巡逻"
	patrol_index = (patrol_index + 1) % points.size()
	destination = points[patrol_index]
	path.clear()
	path_index = 0
	path_timer = 0.0
	wait_timer = 0.0
	lost_timer = 0.0
	velocity = Vector3.ZERO
	set_physics_process(true)

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.7
	collider.shape = capsule
	collider.position.y = 0.85
	add_child(collider)
	label = Label3D.new()
	label.position.y = 2.0
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	cat = get_parent().get_node("Cat")
	await get_tree().physics_frame
	build_navigation()
	build_patrol_route()
	destination = points[0]

func build_navigation() -> void:
	grid.region = Rect2i(Vector2i.ZERO, NAV_SIZE)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 1.5, 0.65)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	for x in range(NAV_SIZE.x):
		for z in range(NAV_SIZE.y):
			var pos := world_from_cell(Vector2i(x, z))
			query.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, 0.85, pos.z))
			var floor_ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.3, pos - Vector3.UP * 0.5, 1)
			if get_world_3d().direct_space_state.intersect_ray(floor_ray).is_empty() or not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				grid.set_point_solid(Vector2i(x, z))

func build_patrol_route() -> void:
	var route := get_node_or_null(patrol_route_path)
	if route == null:
		return
	var reachable: Array[Vector3] = []
	var start_cell := find_open_cell(cell_from_world(global_position))
	for child in route.get_children():
		if not child is Marker3D:
			continue
		var cell := find_open_cell(cell_from_world(child.global_position))
		if grid.is_point_solid(cell) or grid.get_id_path(start_cell, cell).is_empty():
			push_warning("Skipping unreachable assistant patrol marker: " + str(child.name))
			continue
		# Use the reachable cell center so a prop cannot hide the final target.
		reachable.append(world_from_cell(cell))
	if not reachable.is_empty():
		points = reachable
		patrol_index = 0

func world_from_cell(cell: Vector2i) -> Vector3:
	return Vector3(NAV_ORIGIN.x + (cell.x + 0.5) * NAV_STEP, 0, NAV_ORIGIN.y + (cell.y + 0.5) * NAV_STEP)

func cell_from_world(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(int((pos.x - NAV_ORIGIN.x) / NAV_STEP), 0, NAV_SIZE.x - 1), clampi(int((pos.z - NAV_ORIGIN.y) / NAV_STEP), 0, NAV_SIZE.y - 1))

func find_open_cell(cell: Vector2i) -> Vector2i:
	if not grid.is_point_solid(cell):
		return cell
	for radius in range(1, 8):
		for x in range(-radius, radius + 1):
			for z in range(-radius, radius + 1):
				var candidate := cell + Vector2i(x, z)
				if grid.is_in_boundsv(candidate) and not grid.is_point_solid(candidate):
					return candidate
	return cell

func hear(location: Vector3, radius: float) -> void:
	if capture_grace_left > 0 or state == "追逐" or global_position.distance_to(location) > radius:
		return
	state = "调查声音"
	destination = location
	wait_timer = 0
	path_timer = 0

func can_see(target: Vector3, require_facing: bool = true) -> bool:
	var start := global_position + Vector3.UP * 1.3
	var offset := target - start
	if offset.length() > vision_range:
		return false
	var horizontal := Vector3(offset.x, 0, offset.z).normalized()
	if require_facing and facing.dot(horizontal) < 0.25:
		return false
	var query := PhysicsRayQueryParameters3D.create(start, target, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _physics_process(delta: float) -> void:
	if not grid.is_in_boundsv(Vector2i.ZERO):
		return
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	capture_grace_left = maxf(0.0, capture_grace_left - delta)
	var sees_cat: bool = capture_grace_left <= 0 and not cat.is_hidden_from_teacher() and can_see(cat.global_position + Vector3.UP * 0.35)
	if sees_cat:
		state = "追逐"
		last_seen = cat.global_position
		lost_timer = lost_sight_time
	elif state == "追逐":
		lost_timer -= delta
		if lost_timer <= 0:
			state = "搜索"
			destination = last_seen
			wait_timer = 0
	if state == "追逐":
		destination = last_seen
		if not cat.is_hidden_from_teacher() and global_position.distance_to(cat.global_position) < catch_distance and can_see(cat.global_position + Vector3.UP * 0.3, false):
			caught.emit()
			set_physics_process(false)
			return
	elif state == "巡逻":
		for trace in get_tree().get_nodes_in_group("traces"):
			if trace not in visited_traces and can_see(trace.global_position + Vector3.UP * 0.2):
				visited_traces.append(trace)
				state = "调查痕迹"
				destination = trace.global_position
				path_timer = 0
				break
	label.text = "助教 · " + state
	var target_flat := Vector2(destination.x - global_position.x, destination.z - global_position.z)
	if target_flat.length() < 0.7:
		velocity.x = 0
		velocity.z = 0
		if state != "追逐":
			wait_timer += delta
			if wait_timer >= wait_at_destination:
				state = "巡逻"
				patrol_index = (patrol_index + 1) % points.size()
				destination = points[patrol_index]
				wait_timer = 0
				path_timer = 0
	else:
		path_timer -= delta
		if path_timer <= 0:
			var start_cell := find_open_cell(cell_from_world(global_position))
			var end_cell := find_open_cell(cell_from_world(destination))
			path.assign(grid.get_id_path(start_cell, end_cell))
			path_index = 1 if path.size() > 1 else 0
			path_timer = path_rebuild_interval
		# Consume reached waypoints between replans; higher speed must not
		# oscillate around path[1] for the rest of the rebuild interval.
		while path_index < path.size():
			var waypoint := world_from_cell(path[path_index])
			if Vector2(waypoint.x - global_position.x, waypoint.z - global_position.z).length() > 0.12:
				break
			path_index += 1
		var next := global_position if path.is_empty() else destination
		if path_index < path.size():
			next = world_from_cell(path[path_index])
		var dir := Vector3(next.x - global_position.x, 0, next.z - global_position.z).normalized()
		if dir.length() > 0.1:
			facing = dir
			rotation.y = atan2(-facing.x, -facing.z)
		var speed := patrol_speed
		if state == "调查声音" or state == "调查痕迹" or state == "搜索":
			speed = investigate_speed
		elif state == "追逐":
			speed = chase_speed
		speed = minf(speed, Vector2(next.x - global_position.x, next.z - global_position.z).length() / maxf(delta, 0.001))
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	move_and_slide()
