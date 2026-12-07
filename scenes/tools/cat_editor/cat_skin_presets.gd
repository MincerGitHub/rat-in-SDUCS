extends RefCounted
## 合并随项目提供的皮肤与本地保存的 PNG 预设。
##
## 同名时优先载入本地预设。[method save_preset] 只写入用户数据目录，
## 因此项目中的皮肤可作为每个玩家的初始预设。

const Atlas = preload("res://scenes/tools/cat_editor/cat_skin_atlas.gd")
## 用户预设的写入目录，首次列出或保存预设时按需创建。
const DIRECTORY := "user://cat_editor/presets/"
## 缩略图的宽度和高度，单位为像素。
const THUMBNAIL_SIZE := 40
const INVALID_NAME_CHARACTERS := "<>:\"/\\|?*"
const RESERVED_NAMES := ["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"]
const RESERVED_PORT_NUMBERS := "123456789¹²³"

## 最近一次列出、载入或保存预设失败时的错误消息。操作成功后为空。
var last_error := ""
var _atlas: RefCounted
var _bundled_directory := ""


## 接收已初始化的 [param atlas]，用于校验和规范化皮肤图像。
## [param bundled_directory] 指定随项目提供的 PNG 目录，留空时只使用用户预设。
func setup(atlas: RefCounted, bundled_directory: String = "") -> void:
	_atlas = atlas
	_bundled_directory = bundled_directory


## 返回带扩展名的 PNG 文件名，按自然顺序排列，排序时忽略大小写。
## 本地目录发生错误时，仍可通过 [member last_error] 查询原因。
func list_presets() -> PackedStringArray:
	last_error = ""
	var by_name: Dictionary[String, String] = {}
	var bundled := _read_files(DirAccess.open(_bundled_directory)) if not _bundled_directory.is_empty() else PackedStringArray()
	for source in [bundled, _list_user_files()]:
		for file_name: String in source:
			if _valid_png_filename(file_name):
				by_name[file_name.to_lower()] = file_name
	var presets: Array[String] = []
	presets.assign(by_name.values())
	presets.sort_custom(func(first: String, second: String) -> bool:
		var order := first.naturalnocasecmp_to(second)
		return first < second if order == 0 else order < 0
	)
	return PackedStringArray(presets)


## 根据带扩展名的 [param file_name] 载入并规范化 [Image]。
## 失败时返回 [code]null[/code]，并设置 [member last_error]。
func load_preset(file_name: String) -> Image:
	last_error = ""
	if _atlas == null:
		_fail(ERR_UNCONFIGURED, "请先打开小猫编辑器。")
		return null
	if not _valid_png_filename(file_name):
		_fail(ERR_INVALID_PARAMETER, "预设文件名无效。")
		return null
	var path := _resolve_path(file_name, _bundled_directory)
	if path.is_empty():
		_fail(ERR_FILE_NOT_FOUND, "找不到预设「%s」。" % file_name.get_basename())
		return null
	var image: Image = _atlas.import_png(path)
	if image == null:
		last_error = _atlas.last_error
	return image


## 将 [param image] 保存为名为 [param name] 的预设，名称可带 [code].png[/code] 后缀。
## 比较名称时忽略大小写。发生重名且 [param overwrite] 为 [code]false[/code] 时，
## 返回 [constant @GlobalScope.ERR_ALREADY_EXISTS]。
## 覆盖随项目提供的预设时，会在用户目录保存一个优先载入的同名副本。
func save_preset(name: String, image: Image, overwrite: bool = false) -> Error:
	last_error = ""
	if _atlas == null:
		return _fail(ERR_UNCONFIGURED, "请先打开小猫编辑器。")
	var stem := name.strip_edges()
	if stem.to_lower().ends_with(".png"):
		stem = stem.left(stem.length() - 4).strip_edges()
	if not _valid_stem(stem):
		return _fail(ERR_INVALID_PARAMETER, "请输入有效的预设名称，避免路径符号和系统保留名称。")
	var file_name := stem + ".png"
	var presets := list_presets()
	if not last_error.is_empty():
		return ERR_CANT_OPEN
	var existing := _matching_file(file_name, presets)
	if not existing.is_empty():
		if not overwrite:
			return _fail(ERR_ALREADY_EXISTS, "已存在名为「%s」的预设。" % existing.get_basename())
		file_name = existing
	var result: Error = _atlas.export_png(image, DIRECTORY.path_join(file_name))
	if result != OK:
		last_error = _atlas.last_error
	return result


## 从 [param file_name] 读取 RGBA8 缩略图，供预设列表在后台加载。
## 使用独立的解码器，可传入与 [method setup] 相同的 [param bundled_directory]。
## 失败时返回 [code]null[/code]。
static func load_thumbnail(file_name: String, bundled_directory: String = "") -> Image:
	if not _valid_png_filename(file_name):
		return null
	var path := _resolve_path(file_name, bundled_directory)
	if path.is_empty():
		return null
	var decoder := Atlas.new()
	var image := decoder.import_png(path, false)
	if image != null:
		image.convert(Image.FORMAT_RGBA8)
		image.resize(THUMBNAIL_SIZE, THUMBNAIL_SIZE, Image.INTERPOLATE_BILINEAR)
	return image


func _list_user_files() -> PackedStringArray:
	if _ensure_directory() != OK:
		return PackedStringArray()
	var directory := DirAccess.open(DIRECTORY)
	if directory == null:
		_fail(DirAccess.get_open_error(), "无法读取用户预设目录。")
	return _read_files(directory)


func _ensure_directory() -> Error:
	if DirAccess.dir_exists_absolute(DIRECTORY):
		return OK
	var result := DirAccess.make_dir_recursive_absolute(DIRECTORY)
	if result != OK and not DirAccess.dir_exists_absolute(DIRECTORY):
		return _fail(result, "无法创建预设目录。")
	return OK


static func _read_files(directory: DirAccess) -> PackedStringArray:
	if directory == null:
		return PackedStringArray()
	directory.include_hidden = true
	return directory.get_files()


static func _resolve_path(file_name: String, bundled_directory: String) -> String:
	for directory: String in [DIRECTORY, bundled_directory]:
		if directory.is_empty():
			continue
		# 使用磁盘上的实际名称，避免在 Windows 上以错误的大小写打开文件。
		var matching := _matching_file(file_name, _read_files(DirAccess.open(directory)))
		if not matching.is_empty():
			return directory.path_join(matching)
	return ""


static func _matching_file(file_name: String, presets: PackedStringArray) -> String:
	if presets.has(file_name):
		return file_name
	for existing in presets:
		if existing.nocasecmp_to(file_name) == 0:
			return existing
	return ""


static func _valid_png_filename(file_name: String) -> bool:
	return file_name.get_extension().to_lower() == "png" and _valid_stem(file_name.left(file_name.length() - 4))


static func _valid_stem(stem: String) -> bool:
	if stem.is_empty() or stem.ends_with(".") or stem != stem.strip_edges():
		return false
	for index in stem.length():
		var code := stem.unicode_at(index)
		if code < 32 or INVALID_NAME_CHARACTERS.contains(stem[index]):
			return false
	# 在 Windows 上，即使加了扩展名，设备保留名称也不能用作文件名。
	var device_name := stem.get_slice(".", 0).strip_edges().to_upper()
	if device_name in RESERVED_NAMES:
		return false
	if device_name.length() == 4 and (device_name.begins_with("COM") or device_name.begins_with("LPT")):
		return not RESERVED_PORT_NUMBERS.contains(device_name[3])
	return true


func _fail(code: Error, message: String) -> Error:
	last_error = message
	return code
