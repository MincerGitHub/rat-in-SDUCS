@tool
extends Node3D
## Builds the restroom washbasins as a continuous counter with inset oval bowls.

const COUNTER_TOP := 0.92
const COUNTER_THICKNESS := 0.11
const BASIN_Z := 0.31
const BASIN_RX := 0.39
const BASIN_RZ := 0.32
const CERAMIC := Color(0.96, 0.96, 0.94, 1.0)
const STONE := Color(0.78, 0.78, 0.75, 1.0)
const STEEL := Color(0.58, 0.60, 0.61, 1.0)
const DARK_METAL := Color(0.18, 0.20, 0.21, 1.0)
const PROFILE: Array[Vector2] = [
	Vector2(0.42, 0.919),
	Vector2(0.409, 0.938),
	Vector2(0.385, 0.940),
	Vector2(0.36, 0.91),
	Vector2(0.33, 0.865),
	Vector2(0.29, 0.81),
	Vector2(0.23, 0.755),
	Vector2(0.16, 0.715),
	Vector2(0.085, 0.692),
	Vector2(0.035, 0.688),
]

func _ready() -> void:
	_clear_generated(self)
	var basins: Array[Node3D] = []
	for child in get_children():
		if child is Node3D and child.name.begins_with("Basin"):
			basins.append(child)
	if basins.is_empty():
		return
	basins.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.x < b.position.x)
	var left_edge := basins[0].position.x - 0.58
	var right_edge := basins[basins.size() - 1].position.x + 0.58
	_build_counter(basins, left_edge, right_edge)
	for index in range(basins.size()):
		_build_basin(basins[index], index)

func _clear_generated(node: Node) -> void:
	for child in node.get_children():
		if child.name.begins_with("NewFixture_") or child.name.begins_with("NewCounter_"):
			node.remove_child(child)
			child.free()

func _build_counter(basins: Array[Node3D], left_edge: float, right_edge: float) -> void:
	var width := right_edge - left_edge
	var center_x := (left_edge + right_edge) * 0.5
	var rear_z0 := -0.18
	var rear_z1 := BASIN_Z - BASIN_RZ - 0.025
	var front_z0 := BASIN_Z + BASIN_RZ + 0.025
	var front_z1 := 0.76
	_add_counter_box("NewCounter_Rear", Vector3(center_x, COUNTER_TOP - COUNTER_THICKNESS * 0.5, (rear_z0 + rear_z1) * 0.5), Vector3(width, COUNTER_THICKNESS, rear_z1 - rear_z0))
	_add_counter_box("NewCounter_Front", Vector3(center_x, COUNTER_TOP - COUNTER_THICKNESS * 0.5, (front_z0 + front_z1) * 0.5), Vector3(width, COUNTER_THICKNESS, front_z1 - front_z0))
	for index in range(basins.size()):
		var basin_x := basins[index].position.x
		var cell_left := left_edge if index == 0 else (basins[index - 1].position.x + basin_x) * 0.5
		var cell_right := right_edge if index == basins.size() - 1 else (basin_x + basins[index + 1].position.x) * 0.5
		var side_z_center := (rear_z1 + front_z0) * 0.5
		var side_depth := front_z0 - rear_z1
		if basin_x - BASIN_RX > cell_left:
			_add_counter_box("NewCounter_SideL_%d" % index, Vector3((cell_left + basin_x - BASIN_RX) * 0.5, COUNTER_TOP - COUNTER_THICKNESS * 0.5, side_z_center), Vector3(basin_x - BASIN_RX - cell_left, COUNTER_THICKNESS, side_depth))
		if basin_x + BASIN_RX < cell_right:
			_add_counter_box("NewCounter_SideR_%d" % index, Vector3((basin_x + BASIN_RX + cell_right) * 0.5, COUNTER_TOP - COUNTER_THICKNESS * 0.5, side_z_center), Vector3(cell_right - basin_x - BASIN_RX, COUNTER_THICKNESS, side_depth))
		_add_counter_corner_fill(index, basin_x)
	_add_counter_box("NewCounter_Apron", Vector3(center_x, 0.815, 0.73), Vector3(width, 0.21, 0.06))
	for index in range(basins.size()):
		var x := basins[index].position.x
		for side in [-1.0, 1.0]:
			var leg_x: float = x + float(side) * 0.30
			_add_cylinder("NewFixture_Leg_%d_%s" % [index, str(side)], Vector3(leg_x, 0.415, 0.48), 0.035, 0.77, STEEL, true)
			_add_counter_box("NewFixture_Foot_%d_%s" % [index, str(side)], Vector3(leg_x, 0.025, 0.48), Vector3(0.12, 0.035, 0.12), STEEL, true)
		_add_cylinder("NewFixture_DrainPipe_%d" % index, Vector3(x, 0.47, BASIN_Z), 0.022, 0.28, STEEL, true)
		_add_cylinder("NewFixture_Trap_%d" % index, Vector3(x, 0.32, BASIN_Z - 0.10), 0.019, 0.19, STEEL, true)
		_add_cylinder("NewFixture_TrapArm_%d" % index, Vector3(x, 0.23, BASIN_Z - 0.19), 0.019, 0.18, STEEL, true, PI * 0.5)

func _add_counter_corner_fill(index: int, basin_x: float) -> void:
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(64):
		var points: Array[Vector3] = []
		for step in [segment, segment + 1]:
			var angle := TAU * float(step) / 64.0
			var cx := cos(angle)
			var sz := sin(angle)
			var divisor := maxf(absf(cx), absf(sz))
			points.append(Vector3(basin_x + BASIN_RX * cx / divisor, COUNTER_TOP, BASIN_Z + (BASIN_RZ + 0.025) * sz / divisor))
			points.append(Vector3(basin_x + 0.399 * cx, COUNTER_TOP, BASIN_Z + 0.399 * BASIN_RZ / BASIN_RX * sz))
		for vertex_index in [0, 3, 1, 0, 2, 3]:
			surface_tool.set_normal(Vector3.UP)
			surface_tool.add_vertex(points[vertex_index])
	var fill := MeshInstance3D.new()
	fill.name = "NewCounter_CornerFill_%d" % index
	fill.mesh = surface_tool.commit()
	fill.material_override = _stone_material()
	add_child(fill)
	fill.owner = self

var _stone: ShaderMaterial

func _stone_material() -> ShaderMaterial:
	if _stone == null:
		var shader := Shader.new()
		shader.code = """shader_type spatial;
varying vec3 stone_position;
void vertex() { stone_position = VERTEX; }
void fragment() {
	vec3 cell = floor(stone_position * 340.0);
	float grain = fract(sin(dot(cell, vec3(12.9898,78.233,37.719))) * 43758.5453);
	float fleck = smoothstep(0.84, 0.96, grain);
	ALBEDO = mix(vec3(0.79,0.78,0.74), vec3(0.39,0.38,0.35), fleck * 0.48);
	ROUGHNESS = 0.58;
}
"""
		_stone = ShaderMaterial.new()
		_stone.shader = shader
	return _stone

func _build_basin(basin: Node3D, index: int) -> void:
	for child in basin.get_children():
		if child.name.begins_with("NewFixture_"):
			basin.remove_child(child)
			child.free()
	for part_name in ["Pedestal", "BackDeck", "BowlBottom", "FrontRim", "LeftRim", "RightRim", "Drain", "TapStem", "TapSpout", "TapOutlet", "TapLever", "RoundBowl", "RoundBowlCollision"]:
		var old_part := basin.get_node_or_null(part_name)
		if old_part != null:
			basin.remove_child(old_part)
			old_part.free()
	var ceramic := StandardMaterial3D.new()
	ceramic.albedo_color = CERAMIC
	ceramic.roughness = 0.20
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 48
	for ring in range(PROFILE.size() - 1):
		var outer := PROFILE[ring]
		var inner := PROFILE[ring + 1]
		for segment in range(SEGMENTS):
			var a0 := TAU * float(segment) / SEGMENTS
			var a1 := TAU * float(segment + 1) / SEGMENTS
			var p00 := Vector3(cos(a0) * outer.x, outer.y, sin(a0) * outer.x * (BASIN_RZ / BASIN_RX))
			var p01 := Vector3(cos(a1) * outer.x, outer.y, sin(a1) * outer.x * (BASIN_RZ / BASIN_RX))
			var p10 := Vector3(cos(a0) * inner.x, inner.y, sin(a0) * inner.x * (BASIN_RZ / BASIN_RX))
			var p11 := Vector3(cos(a1) * inner.x, inner.y, sin(a1) * inner.x * (BASIN_RZ / BASIN_RX))
			surface_tool.add_vertex(p00)
			surface_tool.add_vertex(p11)
			surface_tool.add_vertex(p10)
			surface_tool.add_vertex(p00)
			surface_tool.add_vertex(p01)
			surface_tool.add_vertex(p11)
	surface_tool.generate_normals()
	var bowl := MeshInstance3D.new()
	bowl.name = "NewFixture_Bowl_%d" % index
	bowl.mesh = surface_tool.commit()
	bowl.material_override = ceramic
	bowl.position.z = BASIN_Z
	basin.add_child(bowl)
	bowl.owner = self
	var body := StaticBody3D.new()
	body.name = "NewFixture_BowlCollision_%d" % index
	body.collision_layer = 1
	body.collision_mask = 0
	basin.add_child(body)
	body.owner = self
	var collision := CollisionShape3D.new()
	collision.shape = bowl.mesh.create_trimesh_shape()
	collision.position = bowl.position
	body.add_child(collision)
	collision.owner = self
	_add_cylinder_to_basin(basin, "NewFixture_Drain_%d" % index, Vector3(0, 0.697, BASIN_Z), 0.043, 0.009, DARK_METAL)
	_add_cylinder_to_basin(basin, "NewFixture_DrainRim_%d" % index, Vector3(0, 0.693, BASIN_Z), 0.052, 0.008, STEEL)
	_add_cylinder_to_basin(basin, "NewFixture_Overflow_%d" % index, Vector3(0, 0.865, BASIN_Z - 0.272), 0.019, 0.006, Color(0.035, 0.035, 0.035), PI * 0.28)
	_build_faucet(basin, index)

func _build_faucet(basin: Node3D, index: int) -> void:
	_add_cylinder_to_basin(basin, "NewFixture_TapBase_%d" % index, Vector3(0, 0.934, -0.070), 0.058, 0.025, STEEL)
	var surface_tool := SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for step in range(25):
		var t := float(step) / 24.0
		var u := 1.0 - t
		var p := u*u*u*Vector3(0,0.94,-0.07) + 3*u*u*t*Vector3(0,1.22,-0.07) + 3*u*t*t*Vector3(0,1.18,0.20) + t*t*t*Vector3(0,1.09,0.20)
		var tangent := (3*u*u*Vector3(0,0.28,0) + 6*u*t*Vector3(0,-0.04,0.27) + 3*t*t*Vector3(0,-0.09,0)).normalized()
		var across := Vector3.RIGHT.cross(tangent).normalized()
		var radius := lerpf(0.043, 0.025, t)
		var ring := PackedVector3Array()
		for side in range(20):
			var angle := TAU * float(side) / 20.0
			ring.append(p + radius * (cos(angle)*Vector3.RIGHT + sin(angle)*across))
		rings.append(ring)
	for step in range(24):
		for side in range(20):
			var next := (side + 1) % 20
			for vertex in [rings[step][side], rings[step+1][next], rings[step+1][side], rings[step][side], rings[step][next], rings[step+1][next]]:
				surface_tool.add_vertex(vertex)
	surface_tool.generate_normals()
	var faucet := MeshInstance3D.new()
	faucet.name = "NewFixture_CurvedTap_%d" % index
	faucet.mesh = surface_tool.commit()
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = STEEL
	chrome.metallic = 0.85
	chrome.roughness = 0.20
	chrome.cull_mode = BaseMaterial3D.CULL_DISABLED
	faucet.material_override = chrome
	basin.add_child(faucet)
	faucet.owner = self
	_add_cylinder_to_basin(basin, "NewFixture_TapLever_%d" % index, Vector3(0, 1.154, -0.075), 0.013, 0.14, STEEL, -PI * 0.38)
	_add_cylinder_to_basin(basin, "NewFixture_Aerator_%d" % index, Vector3(0, 1.085, 0.20), 0.023, 0.012, DARK_METAL)

func _add_counter_box(part_name: String, part_position: Vector3, size: Vector3, color: Color = STONE, with_collision: bool = true) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.78
	var mesh := BoxMesh.new()
	mesh.size = size
	if color == STONE:
		mesh.surface_set_material(0, _stone_material())
	else:
		mesh.surface_set_material(0, material)
	var visual := MeshInstance3D.new()
	visual.name = part_name
	visual.mesh = mesh
	visual.position = part_position
	add_child(visual)
	visual.owner = self
	if with_collision:
		var body := StaticBody3D.new()
		body.name = part_name + "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		add_child(body)
		body.owner = self
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = part_position
		body.add_child(shape)
		shape.owner = self

func _add_cylinder(part_name: String, part_position: Vector3, radius: float, height: float, color: Color, with_collision: bool = false, angle_x: float = 0.0) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.82
	material.roughness = 0.24
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.surface_set_material(0, material)
	var visual := MeshInstance3D.new()
	visual.name = part_name
	visual.mesh = mesh
	visual.position = part_position
	visual.rotation.x = angle_x
	add_child(visual)
	visual.owner = self
	if with_collision:
		var body := StaticBody3D.new()
		body.name = part_name + "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		add_child(body)
		body.owner = self
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = radius
		cylinder.height = height
		shape.shape = cylinder
		shape.position = part_position
		shape.rotation.x = angle_x
		body.add_child(shape)
		shape.owner = self

func _add_cylinder_to_basin(basin: Node3D, part_name: String, part_position: Vector3, radius: float, height: float, color: Color, angle_x: float = 0.0) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.82
	material.roughness = 0.24
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.surface_set_material(0, material)
	var visual := MeshInstance3D.new()
	visual.name = part_name
	visual.mesh = mesh
	visual.position = part_position
	visual.rotation.x = angle_x
	basin.add_child(visual)
	visual.owner = self
