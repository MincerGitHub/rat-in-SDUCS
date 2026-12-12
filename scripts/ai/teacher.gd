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
# A second grid plans through doors the assistant can open. Physical movement
# still respects their collision until opening actually clears the doorway.
var door_grid := AStarGrid2D.new()
var navigation_shape := BoxShape3D.new()
var doors: Array[Node3D] = []
var leaf_owners := {}
var dirty_door_regions := {}
var navigation_revision := 0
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

func register_doors() -> void:
	for door in get_tree().get_nodes_in_group("interactive_wood_doors"):
		if not get_parent().is_ancestor_of(door) or doors.has(door):
			continue
		# The interaction group also contains single-leaf cubicle doors.
		# Only double-leaf doors implement this navigation contract.
		if not door.has_signal("navigation_changed") or not door.has_method("navigation_bounds") or not door.has_method("request_open"):
			continue
		if not door.has_node("LeftLeaf") or not door.has_node("RightLeaf"):
			continue
		doors.append(door)
		door.navigation_changed.connect(_on_door_navigation_changed)
		for leaf_name in ["LeftLeaf", "RightLeaf"]:
			var pending: Array[Node] = [door.get_node(leaf_name)]
			while not pending.is_empty():
				var node: Node = pending.pop_back()
				if node is CollisionObject3D:
					leaf_owners[node.get_rid()] = door
				for child in node.get_children():
					pending.append(child)

func openable_leaf_rids() -> Array[RID]:
	var result: Array[RID] = []
	for rid in leaf_owners:
		var door: Node3D = leaf_owners[rid]
		if not door.locked and (not door.opened or door.moving):
			result.append(rid)
	return result

func build_navigation() -> void:
	register_doors()
	navigation_shape.size = Vector3(0.65, 1.5, 0.65)
	for navigation in [grid, door_grid]:
		navigation.region = Rect2i(Vector2i.ZERO, NAV_SIZE)
		navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		navigation.update()
	var exclusions := openable_leaf_rids()
	for x in range(NAV_SIZE.x):
		for z in range(NAV_SIZE.y):
			sample_navigation_cell(Vector2i(x, z), exclusions)

func navigation_query(cell: Vector2i) -> PhysicsShapeQueryParameters3D:
	var pos := world_from_cell(cell)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = navigation_shape
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, 0.85, pos.z))
	return query

func sample_navigation_cell(cell: Vector2i, exclusions: Array[RID]) -> void:
	var pos := world_from_cell(cell)
	var space := get_world_3d().direct_space_state
	var floor_ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.3, pos - Vector3.UP * 0.5, 1)
	var blocked := space.intersect_ray(floor_ray).is_empty()
	var planning_blocked := blocked
	if not blocked:
		var query := navigation_query(cell)
		blocked = not space.intersect_shape(query, 1).is_empty()
		planning_blocked = blocked
		if blocked and not exclusions.is_empty():
			query.exclude = exclusions
			planning_blocked = not space.intersect_shape(query, 1).is_empty()
	grid.set_point_solid(cell, blocked)
	door_grid.set_point_solid(cell, planning_blocked)

func _on_door_navigation_changed(door: Node3D) -> void:
	# Queue work for a physics tick after the door's collision transforms move.
	dirty_door_regions[door.get_instance_id()] = door.navigation_bounds()

func refresh_door_navigation() -> void:
	if dirty_door_regions.is_empty():
		return
	var exclusions := openable_leaf_rids()
	for bounds in dirty_door_regions.values():
		var first := cell_from_world(bounds.position)
		var last := cell_from_world(bounds.end)
		for x in range(first.x, last.x + 1):
			for z in range(first.y, last.y + 1):
				sample_navigation_cell(Vector2i(x, z), exclusions)
	dirty_door_regions.clear()
	navigation_revision += 1
	path.clear()
	path_index = 0
	path_timer = 0.0

func plan_path(start_cell: Vector2i, end_cell: Vector2i) -> Array[Vector2i]:
	var physical: Array[Vector2i] = grid.get_id_path(start_cell, end_cell)
	var through_doors: Array[Vector2i] = door_grid.get_id_path(start_cell, end_cell)
	if physical.is_empty() or (not through_doors.is_empty() and through_doors.size() + 4 < physical.size()):
		return through_doors
	return physical

func open_door_on_path() -> bool:
	for index in range(path_index, mini(path.size(), path_index + 6)):
		var cell := path[index]
		if not grid.is_point_solid(cell):
			continue
		# Identify the actual door leaf occupying this part of the planned route.
		for hit in get_world_3d().direct_space_state.intersect_shape(navigation_query(cell), 16):
			var door: Node3D = leaf_owners.get(hit.rid)
			if door == null or door.locked or (door.opened and not door.moving):
				continue
			if door.request_open(self):
				label.text = "助教 · 开门"
				return true
	return false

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
		if grid.is_point_solid(cell) or door_grid.get_id_path(start_cell, cell).is_empty():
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
	refresh_door_navigation()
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
			path.assign(plan_path(start_cell, end_cell))
			path_index = 1 if path.size() > 1 else 0
			path_timer = path_rebuild_interval
		# Consume reached waypoints between replans; higher speed must not
		# oscillate around path[1] for the rest of the rebuild interval.
		while path_index < path.size():
			var waypoint := world_from_cell(path[path_index])
			if Vector2(waypoint.x - global_position.x, waypoint.z - global_position.z).length() > 0.12:
				break
			path_index += 1
		if open_door_on_path():
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			return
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
