extends RefCounted
## 将 V1 皮肤图集映射到一只小猫的外观节点。
##
## 模型的网格 UV 决定可绘制的纹素。每个部件通过各自的材质覆盖层
## 从同一张皮肤纹理采样。

## 正方形图集的边长，单位为像素。
const SIZE := 1024
const EDGE_TOLERANCE := 0.001
const OVERLAY_SHADER := preload("res://scenes/tools/cat_editor/cat_skin_overlay.gdshader")
## 小猫各个部件在图集中的固定矩形，以网格节点相对于外观节点的路径为键。
const LAYOUT := {
	"Body": Rect2i(0, 0, 512, 512),
	"Head": Rect2i(512, 0, 512, 512),
	"Tail": Rect2i(0, 512, 512, 256),
	"LeftEar": Rect2i(512, 512, 256, 256),
	"RightEar": Rect2i(768, 512, 256, 256),
	"LeftEye": Rect2i(0, 768, 128, 128),
	"RightEye": Rect2i(128, 768, 128, 128),
	"LeftEye/LeftHighlight": Rect2i(256, 768, 128, 128),
	"RightEye/RightHighlight": Rect2i(384, 768, 128, 128),
}

## 由 [method setup] 收集的网格实例、三角形顶点和图集坐标。
var parts: Array[Dictionary] = []
## 最近一次设置、文件操作或应用纹理时的本地化错误信息。
var last_error := ""
var _valid_pixels := PackedByteArray()
var _overlays: Dictionary = {}


## 将图集绑定到 [param visual]，并根据其网格 UV 构建像素遮罩。
## 验证新模型前，会清除旧绑定并移除原有的皮肤覆盖层。
func setup(visual: Node3D) -> Error:
	restore()
	parts.clear()
	_valid_pixels.clear()
	last_error = ""
	if visual == null:
		return _fail(ERR_UNCONFIGURED, "找不到小猫的外观节点。")
	var collected: Array[Dictionary] = []
	for path: String in LAYOUT:
		var mesh_instance := visual.get_node_or_null(NodePath(path)) as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			return _fail(ERR_INVALID_DATA, "找不到小猫部件 %s 的网格。" % path)
		var rect: Rect2i = LAYOUT[path]
		var part := _extract_part(mesh_instance, rect)
		if part.is_empty():
			return _fail(ERR_INVALID_DATA, "部件 %s 的网格或 UV 与 V1 皮肤格式不符。" % path)
		collected.append(part)
	parts = collected
	_valid_pixels.resize(SIZE * SIZE)
	for part in parts:
		var uvs: PackedVector2Array = part["uvs"]
		for index in range(0, uvs.size(), 3):
			_mark_triangle(uvs[index], uvs[index + 1], uvs[index + 2], part["rect"])
	return OK


## 创建与图集同尺寸的透明 [Image]，格式为 [constant Image.FORMAT_RGBA8]。
func create_image() -> Image:
	return Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)


## 当纹素（[param x]，[param y]）的中心位于皮肤 UV 三角形内时，返回 [code]true[/code]。
func is_valid_pixel(x: int, y: int) -> bool:
	if _valid_pixels.is_empty() or x < 0 or x >= SIZE or y < 0 or y >= SIZE:
		return false
	return _valid_pixels[y * SIZE + x] != 0


## 从 [param path] 读取与图集同尺寸的 PNG。
## 默认返回 RGBA8 副本，并将 UV 遮罩外的纹素清零。
## 将 [param normalize] 设为 [code]false[/code] 时，无需绑定模型即可解码。
## 失败时返回 [code]null[/code]，同时设置 [member last_error]。
func import_png(path: String, normalize: bool = true) -> Image:
	last_error = ""
	if normalize and _valid_pixels.is_empty():
		_fail(ERR_UNCONFIGURED, "请先设置小猫的贴图布局。")
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail(FileAccess.get_open_error(), "无法打开 PNG 文件。")
		return null
	var header := file.get_buffer(24)
	if header.size() != 24 or header.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) \
			or header.slice(12, 16).get_string_from_ascii() != "IHDR":
		_fail(ERR_FILE_UNRECOGNIZED, "请选择有效的 PNG 文件。")
		return null
	if _read_dimension(header, 16) != SIZE or _read_dimension(header, 20) != SIZE:
		_fail(ERR_INVALID_DATA, "皮肤 PNG 必须是 1024 × 1024 像素。")
		return null
	file.seek(0)
	var image := Image.new()
	var error := image.load_png_from_buffer(file.get_buffer(file.get_length()))
	if error != OK:
		_fail(error, "PNG 文件无法解码。")
		return null
	return _normalized_copy(image) if normalize else image


## 将 [param image] 的 RGBA8 副本应用 UV 遮罩后写入 [param path]。
## PNG 先写入目标目录中的临时文件，写完后再将临时文件重命名为目标文件。
func export_png(image: Image, path: String) -> Error:
	last_error = ""
	if _valid_pixels.is_empty():
		return _fail(ERR_UNCONFIGURED, "请先设置小猫的贴图布局。")
	if image == null or image.get_size() != Vector2i(SIZE, SIZE):
		return _fail(ERR_INVALID_DATA, "皮肤 PNG 必须是 1024 × 1024 像素。")
	if path.get_extension().to_lower() != "png":
		return _fail(ERR_INVALID_PARAMETER, "请选择以 .png 结尾的文件名。")
	var output := _normalized_copy(image)
	var temporary_path := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var error := output.save_png(temporary_path)
	if error == OK:
		error = DirAccess.rename_absolute(temporary_path, path)
	if error != OK:
		if FileAccess.file_exists(temporary_path):
			DirAccess.remove_absolute(temporary_path)
		return _fail(error, "无法保存 PNG。请检查目标目录的写入权限。")
	return OK


## 将 [param texture] 显示在已绑定小猫的基础材质之上。
## 若任一部件的材质覆盖层已被其他功能占用，则返回 [constant @GlobalScope.ERR_ALREADY_IN_USE]。
func apply_texture(texture: Texture2D) -> Error:
	last_error = ""
	if parts.is_empty():
		return _fail(ERR_UNCONFIGURED, "请先设置小猫的贴图布局。")
	if texture == null or texture.get_size() != Vector2(SIZE, SIZE):
		return _fail(ERR_INVALID_DATA, "皮肤纹理必须是 1024 × 1024 像素。")
	# 安装覆盖层前先检查所有部件，发生冲突时保留整只小猫的现有外观。
	for part in parts:
		var mesh_instance: MeshInstance3D = part["mesh"]
		if not is_instance_valid(mesh_instance):
			return _fail(ERR_UNCONFIGURED, "目标小猫已离开场景。")
		if mesh_instance.material_overlay != null and mesh_instance.material_overlay != _overlays.get(mesh_instance):
			return _fail(ERR_ALREADY_IN_USE, "部件 %s 已有其他材质覆盖层。" % mesh_instance.name)
	for part in parts:
		var mesh_instance: MeshInstance3D = part["mesh"]
		var rect: Rect2i = part["rect"]
		var material: ShaderMaterial = _overlays.get(mesh_instance)
		if material == null:
			material = ShaderMaterial.new()
			material.shader = OVERLAY_SHADER
			material.set_shader_parameter("tile_origin", Vector2(rect.position))
			material.set_shader_parameter("tile_size", Vector2(rect.size))
			_overlays[mesh_instance] = material
		material.set_shader_parameter("skin_texture", texture)
		mesh_instance.material_overlay = material
	return OK


## 将仍由此图集管理的覆盖层设为 [param texture]。
## 传入 [code]null[/code] 时移除这些覆盖层并清空相关记录。
func restore(texture: Texture2D = null) -> void:
	for mesh_instance in _overlays:
		if is_instance_valid(mesh_instance) and mesh_instance.material_overlay == _overlays[mesh_instance]:
			if texture == null:
				mesh_instance.material_overlay = null
			else:
				_overlays[mesh_instance].set_shader_parameter("skin_texture", texture)
	if texture == null:
		_overlays.clear()


func _extract_part(mesh_instance: MeshInstance3D, rect: Rect2i) -> Dictionary:
	var mesh := mesh_instance.mesh
	if not (mesh is BoxMesh or mesh is PrismMesh) or mesh.get_surface_count() != 1:
		return {}
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var triangle_vertices := PackedVector3Array()
	var atlas_uvs := PackedVector2Array()
	if vertices.is_empty() or uvs.size() != vertices.size() or indices.is_empty() or indices.size() % 3 != 0:
		return {}
	for index in indices:
		var uv := uvs[index].clamp(Vector2.ZERO, Vector2.ONE)
		triangle_vertices.append(vertices[index])
		atlas_uvs.append(Vector2(rect.position) + uv * Vector2(rect.size))
	return {"mesh": mesh_instance, "rect": rect, "vertices": triangle_vertices, "uvs": atlas_uvs}


func _mark_triangle(a: Vector2, b: Vector2, c: Vector2, rect: Rect2i) -> void:
	var first_row := maxi(rect.position.y, ceili(minf(a.y, minf(b.y, c.y)) - 0.5 - EDGE_TOLERANCE))
	var last_row := mini(rect.end.y - 1, floori(maxf(a.y, maxf(b.y, c.y)) - 0.5 + EDGE_TOLERANCE))
	var corners := [a, b, c]
	for y in range(first_row, last_row + 1):
		var center_y := y + 0.5
		var left := INF
		var right := -INF
		for index in range(3):
			var start: Vector2 = corners[index]
			var end: Vector2 = corners[(index + 1) % 3]
			if absf(end.y - start.y) <= EDGE_TOLERANCE:
				if absf(center_y - start.y) <= EDGE_TOLERANCE:
					left = minf(left, minf(start.x, end.x))
					right = maxf(right, maxf(start.x, end.x))
			elif center_y >= minf(start.y, end.y) - EDGE_TOLERANCE and center_y <= maxf(start.y, end.y) + EDGE_TOLERANCE:
				var x := lerpf(start.x, end.x, (center_y - start.y) / (end.y - start.y))
				left = minf(left, x)
				right = maxf(right, x)
		if left <= right:
			var first_column := maxi(rect.position.x, ceili(left - 0.5 - EDGE_TOLERANCE))
			var last_column := mini(rect.end.x - 1, floori(right - 0.5 + EDGE_TOLERANCE))
			for x in range(first_column, last_column + 1):
				_valid_pixels[y * SIZE + x] = 1


func _normalized_copy(source: Image) -> Image:
	var image: Image = source.duplicate()
	image.convert(Image.FORMAT_RGBA8)
	image.clear_mipmaps()
	var pixels := image.get_data()
	for pixel in range(_valid_pixels.size()):
		if _valid_pixels[pixel] == 0:
			var index := pixel * 4
			pixels[index] = 0
			pixels[index + 1] = 0
			pixels[index + 2] = 0
			pixels[index + 3] = 0
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels)


func _read_dimension(header: PackedByteArray, offset: int) -> int:
	return (header[offset] << 24) | (header[offset + 1] << 16) | (header[offset + 2] << 8) | header[offset + 3]


func _fail(code: Error, message: String) -> Error:
	last_error = message
	return code
