extends RefCounted
## 将视口中的笔画映射到小猫皮肤图集内可见的纹素。
##
## 视图会缓存投影后的三角形和可能遮挡它们的三角形。
## 相机和绘制目标网格的变换保持不变时，可以复用缓存。

const EDGE_EPSILON := 0.000001
const DEPTH_EPSILON := 0.0001
const ANTIALIAS_WIDTH := 0.5
const VISIBLE := 1
const OCCLUDED := 2


## 一个朝向相机的网格三角形，保存其视口位置、图集坐标和相机空间深度。
class ProjectedTriangle:
	var mesh_id := 0
	var convex_mesh := false
	var screen := PackedVector2Array()
	var uv := PackedVector2Array()
	var depth := Vector3.ZERO
	var inverse_depth := Vector3.ZERO
	var screen_area_inverse := 0.0
	var uv_area_inverse := 0.0
	var screen_bounds := Rect2()
	var atlas_bounds := Rect2i()
	var uv_bounds := Rect2i()
	var nearest_depth := 0.0
	var farthest_depth := 0.0


## 一份投影快照，用于在同一网格上绘制多个线段。
class View:
	var bounds := Rect2()
	var orthogonal := false
	var triangles: Array[ProjectedTriangle] = []
	var occluders: Array[Array] = []


## 保存一次笔画开始前的图像以及各纹素的最大覆盖率。
class Stroke:
	var before: Image
	var coverage := PackedByteArray()
	var occlusion_view: View
	var occlusion: Array[PackedByteArray] = []


## 用 [param image] 的快照开启一次笔画。同一笔画的连续线段应复用返回的状态，
## 让重叠采样只按最大覆盖率混合一次。
func begin_stroke(image: Image) -> Stroke:
	var stroke := Stroke.new()
	stroke.before = image.duplicate() as Image
	stroke.coverage.resize(image.get_width() * image.get_height())
	return stroke


## 将图集部件 [param parts] 投影到 [param camera] 的视口内。
## 相机或可见网格的几何状态发生变化时，需要重新生成视图。
func prepare_view(camera: Camera3D, parts: Array[Dictionary]) -> View:
	var view := View.new()
	view.bounds = camera.get_viewport().get_visible_rect()
	view.orthogonal = camera.projection == Camera3D.PROJECTION_ORTHOGONAL
	view.triangles = _project_triangles(camera, parts, view.bounds)
	for triangle in view.triangles:
		view.occluders.append(_occluders_for(triangle, view.triangles))
	return view


## 投影网格并绘制一个线段。坐标约定和返回值见 [method paint_projected_segment]。
func paint_segment(
		image: Image, camera: Camera3D, parts: Array[Dictionary],
		from: Vector2, to: Vector2, radius: float, color: Color, erase: bool = false,
		stroke: Stroke = null
) -> Rect2i:
	return paint_projected_segment(image, prepare_view(camera, parts), from, to, radius, color, erase, stroke)


## 使用预先生成的 [param view] 绘制到 [param image]。
## [param from]、[param to] 和 [param radius] 均以视口像素为单位。
## 启用 [param erase] 时，笔刷按 [param color] 的 Alpha 降低原有 Alpha。
## 返回图集像素坐标中的改动范围。纹素均未改变时，返回空的 [Rect2i]。
func paint_projected_segment(
		image: Image, view: View, from: Vector2, to: Vector2, radius: float,
		color: Color, erase: bool = false, stroke: Stroke = null
) -> Rect2i:
	if radius <= 0.0 or color.a <= 0.0:
		return Rect2i()

	var border := radius + ANTIALIAS_WIDTH
	var brush_bounds := Rect2(from, Vector2.ZERO).expand(to).grow(border)
	brush_bounds = brush_bounds.intersection(view.bounds)
	if not brush_bounds.has_area():
		return Rect2i()

	var visited := PackedByteArray()
	if stroke == null:
		visited.resize(image.get_width() * image.get_height())
	elif stroke.occlusion_view != view:
		stroke.occlusion_view = view
		stroke.occlusion.clear()
		stroke.occlusion.resize(view.triangles.size())
	var dirty := Rect2i()
	for index in view.triangles.size():
		var triangle := view.triangles[index]
		if not triangle.screen_bounds.intersects(brush_bounds, true):
			continue
		var occluders: Array[ProjectedTriangle] = view.occluders[index]
		var occlusion := PackedByteArray()
		if stroke != null and not occluders.is_empty():
			occlusion = stroke.occlusion[index]
			if occlusion.is_empty():
				occlusion.resize(triangle.uv_bounds.get_area())
		var changed := _paint_triangle(
			triangle, occluders, image, visited, brush_bounds, from, to,
			radius, color, erase, view.orthogonal, stroke, occlusion
		)
		if not occlusion.is_empty():
			stroke.occlusion[index] = occlusion
		if changed.has_area():
			dirty = dirty.merge(changed) if dirty.has_area() else changed
	return dirty


func _project_triangles(
		camera: Camera3D, parts: Array[Dictionary], view_bounds: Rect2
) -> Array[ProjectedTriangle]:
	var projected: Array[ProjectedTriangle] = []
	var world_to_camera := camera.get_camera_transform().affine_inverse()
	for part in parts:
		var mesh: MeshInstance3D = part["mesh"]
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree():
			continue
		if (mesh.layers & camera.cull_mask) == 0:
			continue
		var vertices: PackedVector3Array = part["vertices"]
		var uvs: PackedVector2Array = part["uvs"]
		var atlas_bounds: Rect2i = part["rect"]
		var convex_mesh := mesh.mesh is BoxMesh or mesh.mesh is PrismMesh
		var mesh_id := mesh.get_instance_id()
		var mesh_transform := mesh.global_transform
		var winding := signf(mesh_transform.basis.determinant())
		for index in range(0, vertices.size(), 3):
			var a := mesh_transform * vertices[index]
			var b := mesh_transform * vertices[index + 1]
			var c := mesh_transform * vertices[index + 2]
			var depth := Vector3(
				-(world_to_camera * a).z, -(world_to_camera * b).z, -(world_to_camera * c).z
			)
			# 预览相机在模型外环绕。略过超出近裁剪面限制的三角形，避免预览中出现镜像。
			if minf(depth.x, minf(depth.y, depth.z)) < camera.near:
				continue
			var screen := PackedVector2Array([
				camera.unproject_position(a), camera.unproject_position(b),
				camera.unproject_position(c)
			])
			var screen_bounds := Rect2(screen[0], Vector2.ZERO).expand(screen[1]).expand(screen[2])
			if not screen_bounds.intersects(view_bounds, true):
				continue
			var uv := uvs.slice(index, index + 3)
			var screen_area := (screen[1] - screen[0]).cross(screen[2] - screen[0])
			var uv_area := (uv[1] - uv[0]).cross(uv[2] - uv[0])
			# Godot 的正面三角形在视口坐标中按顺时针排列。
			if screen_area * winding <= EDGE_EPSILON or absf(uv_area) <= EDGE_EPSILON:
				continue
			var triangle := ProjectedTriangle.new()
			triangle.mesh_id = mesh_id
			triangle.convex_mesh = convex_mesh
			triangle.screen = screen
			triangle.uv = uv
			triangle.depth = depth
			triangle.inverse_depth = Vector3.ONE / depth
			triangle.screen_area_inverse = 1.0 / screen_area
			triangle.uv_area_inverse = 1.0 / uv_area
			triangle.screen_bounds = screen_bounds.grow(EDGE_EPSILON)
			triangle.atlas_bounds = atlas_bounds
			var uv_min := Vector2i(uv[0].min(uv[1]).min(uv[2]).floor())
			var uv_max := Vector2i(uv[0].max(uv[1]).max(uv[2]).ceil())
			triangle.uv_bounds = Rect2i(uv_min, uv_max - uv_min).intersection(atlas_bounds)
			triangle.nearest_depth = minf(depth.x, minf(depth.y, depth.z))
			triangle.farthest_depth = maxf(depth.x, maxf(depth.y, depth.z))
			projected.append(triangle)
	return projected


func _paint_triangle(
		triangle: ProjectedTriangle, occluders: Array[ProjectedTriangle],
		image: Image, visited: PackedByteArray, brush_bounds: Rect2,
		from: Vector2, to: Vector2, radius: float, color: Color, erase: bool, orthogonal: bool,
		stroke: Stroke, occlusion: PackedByteArray
) -> Rect2i:
	var pixels := _brush_uv_bounds(triangle, brush_bounds, orthogonal)
	if not pixels.has_area():
		return Rect2i()
	pixels = pixels.intersection(triangle.uv_bounds).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var left := pixels.end.x
	var top := pixels.end.y
	var right := pixels.position.x - 1
	var bottom := pixels.position.y - 1
	var atlas_width := image.get_width()
	var uv_a := triangle.uv[0]
	var uv_edge_b := triangle.uv[1] - uv_a
	var uv_edge_c := triangle.uv[2] - uv_a
	var uv_step_b := uv_edge_c.y * triangle.uv_area_inverse
	var uv_step_c := -uv_edge_b.y * triangle.uv_area_inverse
	var uv_step := Vector3(-uv_step_b - uv_step_c, uv_step_b, uv_step_c)
	var screen_a := triangle.screen[0]
	var screen_edge_b := triangle.screen[1] - screen_a
	var screen_edge_c := triangle.screen[2] - screen_a
	var travel := to - from
	var inverse_travel_squared := 1.0 / maxf(travel.length_squared(), EDGE_EPSILON)
	var outer_radius := radius + ANTIALIAS_WIDTH
	var outer_squared := outer_radius * outer_radius
	var inner_radius := maxf(0.0, radius - ANTIALIAS_WIDTH)
	var inner_squared := inner_radius * inner_radius
	var has_stroke := stroke != null
	var stroke_coverage := stroke.coverage if has_stroke else PackedByteArray()
	var stroke_source: Image = stroke.before if has_stroke else null
	var has_occlusion_cache := not occlusion.is_empty()
	var has_occluders := not occluders.is_empty()
	var cache_bounds := triangle.uv_bounds
	for y in range(pixels.position.y, pixels.end.y):
		var row_origin := Vector2(pixels.position.x + 0.5, y + 0.5)
		var row_weights := _barycentric(row_origin - uv_a, uv_edge_b, uv_edge_c, triangle.uv_area_inverse)
		# 先按三角形边界裁切扫描行，再逐个访问 UV 纹素。
		var row_start := 0
		var row_end := pixels.size.x
		for axis in 3:
			if uv_step[axis] > 0.0:
				row_start = maxi(row_start, floori((-EDGE_EPSILON - row_weights[axis]) / uv_step[axis]))
			elif uv_step[axis] < 0.0:
				row_end = mini(row_end, ceili((-EDGE_EPSILON - row_weights[axis]) / uv_step[axis]) + 1)
			elif row_weights[axis] < -EDGE_EPSILON:
				row_end = 0
				break
		for x in range(pixels.position.x + row_start, pixels.position.x + row_end):
			var index := y * atlas_width + x
			var previous_coverage := stroke_coverage[index] if has_stroke else visited[index]
			if previous_coverage == 255 or (not has_stroke and previous_coverage != 0):
				continue
			var cache_index := (y - cache_bounds.position.y) * cache_bounds.size.x + x - cache_bounds.position.x
			var visibility := occlusion[cache_index] if has_occlusion_cache else 0
			if visibility == OCCLUDED:
				continue
			var point := Vector2(x + 0.5, y + 0.5)
			var weights := _barycentric(
				point - uv_a, uv_edge_b, uv_edge_c, triangle.uv_area_inverse
			)
			if minf(weights.x, minf(weights.y, weights.z)) < -EDGE_EPSILON:
				continue
			var depth := weights.dot(triangle.depth)
			# 透视投影时，用深度修正 UV 重心坐标的权重。
			var screen_weights := weights if orthogonal else (weights * triangle.depth) / depth
			var screen_point := screen_a + screen_edge_b * screen_weights.y + screen_edge_c * screen_weights.z
			if not brush_bounds.has_point(screen_point):
				continue
			var travel_fraction := clampf((screen_point - from).dot(travel) * inverse_travel_squared, 0.0, 1.0)
			var distance_squared := screen_point.distance_squared_to(from + travel * travel_fraction)
			if distance_squared >= outer_squared:
				continue
			if has_occluders and visibility != VISIBLE:
				var hidden := _is_occluded(screen_point, depth, occluders, orthogonal)
				if has_occlusion_cache:
					occlusion[cache_index] = OCCLUDED if hidden else VISIBLE
				if hidden:
					continue
			var coverage := 1.0 if distance_squared <= inner_squared else outer_radius - sqrt(distance_squared)
			var previous: Color
			var base: Color
			if has_stroke:
				# 记录最大覆盖率，防止同一笔画重复混合同一个 UV 采样点。
				var amount := clampi(roundi(coverage * 255.0), 0, 255)
				if amount <= previous_coverage:
					continue
				stroke_coverage[index] = amount
				coverage = float(amount) / 255.0
				base = stroke_source.get_pixel(x, y)
				previous = base if previous_coverage == 0 else image.get_pixel(x, y)
			else:
				visited[index] = 1
				previous = image.get_pixel(x, y)
				base = previous
			var pixel := _blend(base, color, coverage, erase)
			if pixel == previous:
				continue
			image.set_pixel(x, y, pixel)
			left = mini(left, x)
			top = mini(top, y)
			right = maxi(right, x)
			bottom = maxi(bottom, y)
	if has_stroke:
		stroke.coverage = stroke_coverage
	if right < left:
		return Rect2i()
	return Rect2i(left, top, right - left + 1, bottom - top + 1)


func _brush_uv_bounds(triangle: ProjectedTriangle, brush: Rect2, orthogonal: bool) -> Rect2i:
	# 先在屏幕空间裁切。即使猫的某个部件占据大半个图集矩形，
	# 小笔刷也只需访问笔画附近的纹素。
	var corners := PackedVector2Array([
		brush.position, Vector2(brush.end.x, brush.position.y),
		brush.end, Vector2(brush.position.x, brush.end.y)
	])
	var outlines := Geometry2D.intersect_polygons(triangle.screen, corners)
	if outlines.is_empty():
		return Rect2i()
	var lower := Vector2(INF, INF)
	var upper := Vector2(-INF, -INF)
	for outline in outlines:
		for point in outline:
			var weights := _screen_weights(triangle, point)
			if not orthogonal:
				weights *= triangle.inverse_depth
				weights /= weights.x + weights.y + weights.z
			var uv := _weighted_point(triangle.uv, weights)
			lower = lower.min(uv)
			upper = upper.max(uv)
	var start := Vector2i(lower.floor())
	var end := Vector2i(upper.ceil())
	return Rect2i(start, end - start).intersection(triangle.atlas_bounds)


func _occluders_for(
		current: ProjectedTriangle, triangles: Array[ProjectedTriangle]
) -> Array[ProjectedTriangle]:
	var occluders: Array[ProjectedTriangle] = []
	for triangle in triangles:
		if triangle == current or triangle.nearest_depth >= current.farthest_depth:
			continue
		# 封闭凸部件的两个正面不会相互遮挡。
		if current.convex_mesh and current.mesh_id == triangle.mesh_id:
			continue
		if current.screen_bounds.intersects(triangle.screen_bounds, true):
			occluders.append(triangle)
	return occluders


func _is_occluded(
		point: Vector2, depth: float, occluders: Array[ProjectedTriangle], orthogonal: bool
) -> bool:
	for triangle in occluders:
		if not triangle.screen_bounds.has_point(point):
			continue
		var weights := _screen_weights(triangle, point)
		if minf(weights.x, minf(weights.y, weights.z)) < -EDGE_EPSILON:
			continue
		var other_depth := weights.dot(triangle.depth) if orthogonal else 1.0 / weights.dot(triangle.inverse_depth)
		if other_depth < depth - DEPTH_EPSILON:
			return true
	return false


func _screen_weights(triangle: ProjectedTriangle, point: Vector2) -> Vector3:
	var origin := triangle.screen[0]
	return _barycentric(
		point - origin, triangle.screen[1] - origin, triangle.screen[2] - origin,
		triangle.screen_area_inverse
	)


func _barycentric(relative: Vector2, edge_b: Vector2, edge_c: Vector2, inverse_area: float) -> Vector3:
	var b := relative.cross(edge_c) * inverse_area
	var c := edge_b.cross(relative) * inverse_area
	return Vector3(1.0 - b - c, b, c)


func _weighted_point(points: PackedVector2Array, weights: Vector3) -> Vector2:
	return points[0] * weights.x + points[1] * weights.y + points[2] * weights.z


func _blend(previous: Color, brush: Color, coverage: float, erase: bool) -> Color:
	var weight := brush.a * coverage
	var remaining := previous.a * (1.0 - weight)
	if erase:
		if remaining < 0.5 / 255.0:
			return Color(0.0, 0.0, 0.0, 0.0)
		return Color(previous.r, previous.g, previous.b, remaining)
	var opacity := weight + remaining
	return Color(
		(brush.r * weight + previous.r * remaining) / opacity,
		(brush.g * weight + previous.g * remaining) / opacity,
		(brush.b * weight + previous.b * remaining) / opacity,
		opacity
	)
