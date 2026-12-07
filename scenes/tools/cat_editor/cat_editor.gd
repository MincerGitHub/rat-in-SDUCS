extends CanvasLayer
## 可选的游戏内小猫皮肤编辑器，用于绘制和应用皮肤覆盖层。
##
## 将编辑器挂在与 [code]CatVisual[/code] 同级的位置，或设置 [member target_visual_path]。
## 每次打开编辑器时编辑一份草稿。应用后覆盖层保留在当前小猫实例上，
## 保存为 PNG 或预设后可在其他会话中再次载入。

## 应用草稿并恢复宿主场景状态后发出。
signal skin_applied
## 编辑会话结束时发出。丢弃草稿时，[param applied] 为 [code]false[/code]。
signal editor_closed(applied: bool)

const Atlas = preload("res://scenes/tools/cat_editor/cat_skin_atlas.gd")
const Brush = preload("res://scenes/tools/cat_editor/cat_skin_brush.gd")
const Presets = preload("res://scenes/tools/cat_editor/cat_skin_presets.gd")
const CatVisual = preload("res://scenes/characters/cat_visual.tscn")
const PROTOTYPE_SCRIPT_PATH := "res://scripts/systems/prototype_level.gd"
const HISTORY_LIMIT := 12
const PAINT_BATCH_SIZE := 8
const THUMBNAILS_PER_BATCH := 4
const FOCUS_POINT := Vector3(0.0, 0.30, -0.03)
const MIN_SCENE_ORBIT := 0.65
const WALL_MARGIN := 0.12

class PaintBatch:
	var result: Image

	func run(source: Image, view: Brush.View, stroke: Brush.Stroke, from: Vector2,
			points: PackedVector2Array, radius: float, color: Color, erase: bool) -> void:
		var image := source.duplicate() as Image
		var brush := Brush.new()
		var changed := false
		for point in points:
			var dirty := brush.paint_projected_segment(image, view, from, point, radius, color, erase, stroke)
			changed = changed or dirty.has_area()
			from = point
		if changed:
			result = image


class ThumbnailBatch:
	var start := 0
	var revision := 0
	var images: Array[Image] = []

	func run(files: PackedStringArray, directory: String) -> void:
		for file_name in files:
			images.append(Presets.load_thumbnail(file_name, directory))

## 相对于编辑器的目标节点路径。留空时查找同级的 [code]CatVisual[/code] 节点。
@export var target_visual_path: NodePath
## 启用后，可在宿主场景允许暂停时按 [kbd]F2[/kbd] 请求打开编辑器。
@export var open_with_f2 := true
## 启用后，场景就绪时自动请求打开编辑器。
@export var open_on_ready := false
## 启用时切换到专用场景摄像机，在游戏中的小猫身上预览草稿。
## 关闭时使用 [SubViewport] 中的小猫副本预览。
@export var use_scene_camera := true
## 随项目提供的 PNG 预设目录，打开编辑器时读取。留空时仅显示本地预设。
## 玩家导入和保存的预设写入 [code]user://cat_editor/presets/[/code]。
@export_dir var preset_directory := "res://assets/catskins"

@onready var panel: Control = $Panel
@onready var display: SubViewportContainer = %Preview
@onready var viewport: SubViewport = %Preview/Viewport
@onready var paint_surface: Control = %WorldView if use_scene_camera else display
@onready var camera: Camera3D = $SceneCamera if use_scene_camera else %Preview/Viewport/Camera
@onready var color_picker: ColorPickerButton = %Color
@onready var radius_slider: HSlider = %Radius
@onready var brush_button: Button = %Brush
@onready var erase_button: Button = %Erase
@onready var undo_button: Button = %Undo
@onready var redo_button: Button = %Redo
@onready var status: Label = %Status
@onready var open_file: FileDialog = $OpenFile
@onready var save_file: FileDialog = $SaveFile
@onready var confirm_close: ConfirmationDialog = $ConfirmClose
@onready var preset_list: ItemList = %PresetList
@onready var preset_empty: Label = %PresetEmpty
@onready var open_preset_file: FileDialog = $OpenPresetFile
@onready var preset_name_dialog: ConfirmationDialog = $PresetName
@onready var preset_name_text: LineEdit = %PresetNameText
@onready var preset_name_error: Label = %PresetNameError
@onready var preset_overwrite: ConfirmationDialog = $PresetOverwrite

var _preview_atlas = Atlas.new()
var _target_atlas = Atlas.new()
@onready var _draft_atlas: Atlas = _target_atlas if use_scene_camera else _preview_atlas
var _brush = Brush.new()
var _presets = Presets.new()
var _preset_source_directory := ""
var _preset_files := PackedStringArray()
var _preset_revision := 0
var _thumbnail_next := 0
var _thumbnail_batch: ThumbnailBatch
var _thumbnail_task := -1
var _pending_preset_image: Image
var _pending_preset_name := ""
var _preview_visual: Node3D
var _target_visual: Node3D
var _bound_visual: Node3D
var _draft: Image
var _opening_image: Image
var _applied_image: Image
var _applied_texture: ImageTexture
var _preview_texture: ImageTexture
var _previous_camera: Camera3D
var _undo: Array[Image] = []
var _redo: Array[Image] = []
var _stroke: Brush.Stroke
var _stroke_view: Brush.View
var _stroke_points := PackedVector2Array()
var _stroke_radius := 0.0
var _stroke_color := Color.WHITE
var _stroke_erases := false
var _stroke_changed := false
var _previous_point := Vector2.ZERO
var _drawing := false
var _paint_batch: PaintBatch
var _paint_task := -1
var _texture_needs_update := false
var _orbiting := false
var _distance := 1.45
var _yaw := 0.72
var _pitch := 0.42
var _opened := false
var _owns_pause := false
var _saved_mouse_mode := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	display.visible = not use_scene_camera
	%WorldView.visible = use_scene_camera
	if not use_scene_camera:
		var background := StyleBoxFlat.new()
		background.bg_color = Color(0.065, 0.093, 0.101)
		panel.add_theme_stylebox_override(&"panel", background)
	paint_surface.gui_input.connect(_on_preview_input)
	brush_button.pressed.connect(_set_eraser.bind(false))
	erase_button.pressed.connect(_set_eraser.bind(true))
	undo_button.pressed.connect(_undo_edit)
	redo_button.pressed.connect(_redo_edit)
	%ResetView.pressed.connect(_reset_camera)
	%Clear.pressed.connect(clear_draft)
	%Import.pressed.connect(_show_import)
	%Export.pressed.connect(_show_export)
	%ImportPreset.pressed.connect(_show_preset_import)
	%ExportPreset.pressed.connect(_show_preset_export)
	%Apply.pressed.connect(apply_and_close)
	%Close.pressed.connect(request_close)
	open_file.file_selected.connect(import_to_cat)
	save_file.file_selected.connect(export_to_png)
	preset_list.item_selected.connect(_on_preset_selected)
	open_preset_file.file_selected.connect(_on_preset_file_selected)
	preset_name_dialog.dialog_hide_on_ok = false
	preset_name_dialog.get_ok_button().text = "保存预设"
	preset_name_dialog.get_cancel_button().text = "取消"
	preset_name_dialog.register_text_enter(preset_name_text)
	preset_name_dialog.confirmed.connect(_confirm_preset_name)
	preset_name_dialog.canceled.connect(_clear_pending_preset)
	preset_overwrite.get_ok_button().text = "覆盖"
	preset_overwrite.get_cancel_button().text = "返回改名"
	preset_overwrite.confirmed.connect(_confirm_preset_overwrite)
	preset_overwrite.canceled.connect(_resume_preset_name)
	confirm_close.get_ok_button().text = "应用并返回"
	confirm_close.get_cancel_button().text = "继续编辑"
	confirm_close.add_button("丢弃改动", true, &"discard")
	confirm_close.confirmed.connect(apply_and_close)
	confirm_close.custom_action.connect(_on_close_choice)
	_set_eraser(false)
	if open_on_ready:
		open_editor.call_deferred()


## 为 [member target_visual_path] 指定的小猫打开编辑会话，成功后暂停宿主场景。
## 已有会话或宿主场景暂不允许打开编辑器时，返回 [constant @GlobalScope.ERR_BUSY]。
## 找不到目标时，返回 [constant @GlobalScope.ERR_UNCONFIGURED]。
func open_editor() -> Error:
	if _opened or get_tree().paused:
		return ERR_BUSY
	var target := get_node_or_null(^"../CatVisual") if target_visual_path.is_empty() else get_node_or_null(target_visual_path)
	if not target is Node3D:
		push_warning("小猫编辑器找不到 CatVisual，请检查挂载位置或目标路径。")
		return ERR_UNCONFIGURED
	if not _can_open_for(target):
		return ERR_BUSY
	if target != _target_visual:
		_target_atlas.restore()
		_bound_visual = null
		_applied_image = null
		_applied_texture = null
	_target_visual = target
	var setup_error := _bind_target() if use_scene_camera else _ensure_preview()
	if setup_error != OK:
		push_warning(_draft_atlas.last_error)
		return setup_error
	_opening_image = _applied_image.duplicate() as Image if _applied_image != null else _draft_atlas.create_image()
	_draft = _opening_image.duplicate() as Image
	if use_scene_camera:
		_preview_texture = ImageTexture.create_from_image(_draft)
		var overlay_error: Error = _target_atlas.apply_texture(_preview_texture)
		if overlay_error != OK:
			push_warning(_target_atlas.last_error)
			_preview_texture = null
			return overlay_error
	else:
		_preview_texture.update(_draft)
	_undo.clear()
	_redo.clear()
	_texture_needs_update = false
	_refresh_history_buttons()
	status.text = "左键绘制  ·  右键旋转  ·  滚轮缩放"
	_preset_source_directory = preset_directory
	_presets.setup(_draft_atlas, _preset_source_directory)
	_opened = true
	_saved_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	_owns_pause = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	panel.show()
	if use_scene_camera:
		_previous_camera = get_viewport().get_camera_3d()
		if is_instance_valid(_previous_camera):
			camera.global_transform = _previous_camera.global_transform
		_reset_camera()
		camera.make_current()
	else:
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_refresh_presets()
	return OK


func _can_open_for(target: Node3D) -> bool:
	if target.get_parent().get_meta(&"cat_portal_in_transit", false):
		return false
	var scene := get_tree().current_scene
	var level_script: Script = scene.get_script() if scene != null else null
	if level_script == null or level_script.resource_path != PROTOTYPE_SCRIPT_PATH:
		return true
	# 倒数期间对局尚未开始，需通过开局灯牌的忙碌状态阻止编辑。
	var state := get_node_or_null(^"/root/GameState")
	var sign_node := scene.get_node_or_null(^"LevelGeometry/RooftopCatHouse/StartSign")
	var quiz: Node = scene.get("cage_quiz")
	return (
		state != null and not state.get("match_active")
		and sign_node != null and not sign_node.get("busy")
		and not scene.get("finished") and not scene.get("capturing")
		and quiz != null and not quiz.get("active")
	)


func _ensure_preview() -> Error:
	if is_instance_valid(_preview_visual):
		return OK
	var visual := CatVisual.instantiate() as Node3D
	viewport.add_child(visual)
	var result: Error = _preview_atlas.setup(visual)
	if result == OK:
		_preview_texture = ImageTexture.create_from_image(_preview_atlas.create_image())
		result = _preview_atlas.apply_texture(_preview_texture)
	if result != OK:
		visual.queue_free()
		return result
	_preview_visual = visual
	_reset_camera()
	return OK


func _bind_target() -> Error:
	if _bound_visual == _target_visual:
		return OK
	var result: Error = _target_atlas.setup(_target_visual)
	if result == OK:
		_bound_visual = _target_visual
	return result


## 完成尚未处理完的笔画，将草稿应用到目标小猫并关闭会话。
## 会话未打开或目标已失效时，返回 [constant @GlobalScope.ERR_UNCONFIGURED]。
func apply_and_close() -> Error:
	if not _opened or not is_instance_valid(_target_visual):
		return ERR_UNCONFIGURED
	_finish_stroke()
	var setup_result := _bind_target()
	if setup_result != OK:
		return _report_error(setup_result, _target_atlas.last_error)
	var texture := ImageTexture.create_from_image(_draft)
	var result: Error = _target_atlas.apply_texture(texture)
	if result != OK:
		return _report_error(result, _target_atlas.last_error)
	_applied_image = _draft.duplicate() as Image
	_applied_texture = texture
	_release_session()
	skin_applied.emit()
	editor_closed.emit(true)
	return OK


## 有未应用的改动时弹出选择框，否则直接关闭会话。
func request_close() -> void:
	if not _opened:
		return
	_finish_stroke()
	if _draft.get_data() != _opening_image.get_data():
		confirm_close.popup_centered()
	else:
		_discard_and_close()


func _on_close_choice(action: StringName) -> void:
	if action == &"discard":
		confirm_close.hide()
		_discard_and_close()


func _discard_and_close() -> void:
	if use_scene_camera:
		_target_atlas.restore(_applied_texture)
	_release_session()
	editor_closed.emit(false)


func _release_session() -> void:
	_opened = false
	_orbiting = false
	_cancel_stroke()
	panel.hide()
	open_file.hide()
	save_file.hide()
	confirm_close.hide()
	open_preset_file.hide()
	preset_name_dialog.hide()
	preset_overwrite.hide()
	_clear_pending_preset()
	_preset_revision += 1
	_preset_files.clear()
	preset_list.clear()
	if use_scene_camera:
		_restore_camera()
		_preview_texture = null
	else:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_undo.clear()
	_redo.clear()
	_draft = null
	_opening_image = null
	_release_pause()


func _restore_camera() -> void:
	if is_instance_valid(_previous_camera) and _previous_camera.is_inside_tree():
		if not is_instance_valid(camera) or not camera.is_inside_tree() or camera.is_current():
			_previous_camera.make_current()
	elif is_instance_valid(camera) and camera.is_inside_tree() and camera.is_current():
		camera.clear_current()
	_previous_camera = null


func _release_pause() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = _saved_mouse_mode
	if get_tree() != null:
		get_tree().paused = false


func _exit_tree() -> void:
	_cancel_stroke()
	if _thumbnail_task != -1:
		WorkerThreadPool.wait_for_task_completion(_thumbnail_task)
	if use_scene_camera and _opened:
		_restore_camera()
	_release_pause()
	_target_atlas.restore()


## 返回当前用于绘制的摄像机。会话未打开时返回 [code]null[/code]。
func get_preview_camera() -> Camera3D:
	return camera if _opened else null


## 返回草稿副本。会话未打开时返回 [code]null[/code]。
## 鼠标仍在绘制时，副本只包含已经合并到草稿中的绘制结果。
func get_draft_image() -> Image:
	if not _drawing:
		_finish_stroke()
	return _draft.duplicate() as Image if _draft != null else null


## 从 [param from] 到 [param to] 绘制一段可撤销的笔画。
## 起点、终点和 [param radius] 均以绘制摄像机所在视口的像素为单位。
## 返回图集中的受影响区域。没有像素发生变化时，返回空矩形。
func paint_preview_segment(from: Vector2, to: Vector2, radius: float, color: Color, erase: bool = false) -> Rect2i:
	if not _opened:
		return Rect2i()
	_finish_stroke()
	var next := _draft.duplicate() as Image
	var changed: Rect2i = _brush.paint_projected_segment(next, _project_paint_view(), from, to, radius, color, erase)
	if changed.has_area():
		_remember(_draft)
		_draft = next
		_texture_needs_update = true
	return changed


## 将草稿覆盖层清空为透明。此操作可撤销。
func clear_draft() -> void:
	if _opened:
		_replace_draft(_draft_atlas.create_image())
		status.text = "涂层已清空，可撤销。"


## 用 [param path] 指定的 V1 图集 PNG 替换草稿。此操作可撤销。
## 调用 [method apply_and_close] 将草稿应用到小猫。
func import_to_cat(path: String) -> Error:
	if not _opened:
		return ERR_UNCONFIGURED
	var image: Image = _draft_atlas.import_png(path)
	if image == null:
		return _report_error(ERR_INVALID_DATA, _draft_atlas.last_error)
	_replace_draft(image)
	status.text = "已导入 %s" % path.get_file()
	return OK


## 完成尚未处理完的笔画，再将草稿写入 [param path] 指定的 PNG 文件。
func export_to_png(path: String) -> Error:
	if not _opened:
		return ERR_UNCONFIGURED
	_finish_stroke()
	var result: Error = _draft_atlas.export_png(_draft, path)
	if result != OK:
		return _report_error(result, _draft_atlas.last_error)
	status.text = "已导出 %s" % path.get_file()
	return OK


## 将当前草稿以 [param name] 保存到本地预设库。
## 同名时返回 [constant @GlobalScope.ERR_ALREADY_EXISTS]。将 [param overwrite]
## 设为 [code]true[/code] 可覆盖已有预设。
func export_to_preset(name: String, overwrite: bool = false) -> Error:
	if not _opened:
		return ERR_UNCONFIGURED
	_finish_stroke()
	return _save_preset(name, _draft, overwrite)


## 校验 [param path] 指定的 PNG，并以 [param name] 存入预设库。当前草稿保持原样。
## 同名时返回 [constant @GlobalScope.ERR_ALREADY_EXISTS]。将 [param overwrite]
## 设为 [code]true[/code] 可覆盖已有预设。
func import_to_preset(path: String, name: String, overwrite: bool = false) -> Error:
	if not _opened:
		return ERR_UNCONFIGURED
	var image: Image = _draft_atlas.import_png(path)
	if image == null:
		return _report_error(ERR_INVALID_DATA, _draft_atlas.last_error)
	return _save_preset(name, image, overwrite)


## 将预设的可编辑副本载入草稿。此操作可撤销。
## [param file_name] 为预设库中的文件名，须包含 PNG 扩展名。
func load_preset(file_name: String) -> Error:
	if not _opened:
		return ERR_UNCONFIGURED
	var image: Image = _presets.load_preset(file_name)
	if image == null:
		return _report_error(ERR_INVALID_DATA, _presets.last_error)
	_replace_draft(image)
	status.text = "已载入预设 %s" % file_name.get_basename()
	return OK


func _save_preset(name: String, image: Image, overwrite: bool) -> Error:
	var result: Error = _presets.save_preset(name, image, overwrite)
	if result != OK:
		return _report_error(result, _presets.last_error)
	_refresh_presets()
	status.text = "已保存预设 %s" % name.strip_edges().trim_suffix(".png")
	return OK


func _refresh_presets() -> void:
	_preset_files = _presets.list_presets()
	_preset_revision += 1
	_thumbnail_next = 0
	preset_list.clear()
	for file_name in _preset_files:
		var index := preset_list.add_item(file_name.get_basename())
		preset_list.set_item_metadata(index, file_name)
	preset_empty.visible = _preset_files.is_empty()
	preset_list.visible = not _preset_files.is_empty()
	preset_empty.text = "还没有预设" if _presets.last_error.is_empty() else _presets.last_error


func _update_thumbnails() -> void:
	if _thumbnail_task != -1:
		if not WorkerThreadPool.is_task_completed(_thumbnail_task):
			return
		WorkerThreadPool.wait_for_task_completion(_thumbnail_task)
		_thumbnail_task = -1
		# 后台解码期间列表可能已刷新，只将缩略图写回同一版本的列表。
		if _opened and _thumbnail_batch.revision == _preset_revision:
			for offset in _thumbnail_batch.images.size():
				var image := _thumbnail_batch.images[offset]
				if image != null:
					preset_list.set_item_icon(_thumbnail_batch.start + offset, ImageTexture.create_from_image(image))
		_thumbnail_batch = null
	if not _opened or _thumbnail_next >= _preset_files.size():
		return
	var end := mini(_thumbnail_next + THUMBNAILS_PER_BATCH, _preset_files.size())
	_thumbnail_batch = ThumbnailBatch.new()
	_thumbnail_batch.start = _thumbnail_next
	_thumbnail_batch.revision = _preset_revision
	var files := _preset_files.slice(_thumbnail_next, end)
	_thumbnail_task = WorkerThreadPool.add_task(_thumbnail_batch.run.bind(files, _preset_source_directory))
	_thumbnail_next = end


func _on_preset_selected(index: int) -> void:
	load_preset(preset_list.get_item_metadata(index))


func _replace_draft(image: Image) -> void:
	_finish_stroke()
	if _draft.get_data() == image.get_data():
		return
	_remember(_draft)
	_draft = image
	_texture_needs_update = true


func _remember(before: Image) -> void:
	_undo.append(before)
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_refresh_history_buttons()


func _undo_edit() -> void:
	_finish_stroke()
	if _undo.is_empty():
		return
	_redo.append(_draft)
	_draft = _undo.pop_back()
	_texture_needs_update = true
	_refresh_history_buttons()


func _redo_edit() -> void:
	_finish_stroke()
	if _redo.is_empty():
		return
	_undo.append(_draft)
	_draft = _redo.pop_back()
	_texture_needs_update = true
	_refresh_history_buttons()


func _refresh_history_buttons() -> void:
	undo_button.disabled = _undo.is_empty()
	redo_button.disabled = _redo.is_empty()


func _show_import() -> void:
	_finish_stroke()
	open_file.popup_centered_ratio(0.72)


func _show_export() -> void:
	_finish_stroke()
	save_file.current_file = "cat-skin.png"
	save_file.popup_centered_ratio(0.72)


func _show_preset_import() -> void:
	_finish_stroke()
	open_preset_file.popup_centered_ratio(0.72)


func _show_preset_export() -> void:
	_finish_stroke()
	_open_preset_name(_draft, "小猫皮肤", "导出到预设")


func _on_preset_file_selected(path: String) -> void:
	if not _opened:
		return
	# 在文件选择回调中先关闭当前独占弹窗，再打开命名弹窗。
	open_preset_file.hide()
	var image: Image = _draft_atlas.import_png(path)
	if image == null:
		_report_error(ERR_INVALID_DATA, _draft_atlas.last_error)
		return
	_open_preset_name(image, path.get_file().get_basename(), "导入到预设")


func _open_preset_name(image: Image, suggested_name: String, title: String) -> void:
	_pending_preset_image = image
	_pending_preset_name = ""
	preset_name_text.text = suggested_name
	preset_name_dialog.title = title
	_show_preset_name()


func _show_preset_name(error: String = "") -> void:
	preset_name_error.text = error
	preset_name_error.visible = not error.is_empty()
	preset_name_dialog.popup_centered(Vector2i(380, 132))
	preset_name_text.grab_focus()
	preset_name_text.select_all()


func _confirm_preset_name() -> void:
	if not _opened or _pending_preset_image == null:
		return
	_pending_preset_name = preset_name_text.text.strip_edges()
	var result := _save_preset(_pending_preset_name, _pending_preset_image, false)
	if result == ERR_ALREADY_EXISTS:
		preset_name_dialog.hide()
		preset_overwrite.dialog_text = "预设「%s」已存在。要覆盖它吗？" % _pending_preset_name
		preset_overwrite.popup_centered()
		preset_overwrite.get_cancel_button().grab_focus()
	elif result == OK:
		preset_name_dialog.hide()
		_clear_pending_preset()
	else:
		preset_name_error.text = _presets.last_error
		preset_name_error.show()


func _confirm_preset_overwrite() -> void:
	if not _opened or _pending_preset_image == null:
		return
	preset_overwrite.hide()
	var result := _save_preset(_pending_preset_name, _pending_preset_image, true)
	if result == OK:
		_clear_pending_preset()
	else:
		_show_preset_name(_presets.last_error)


func _resume_preset_name() -> void:
	if _opened and _pending_preset_image != null:
		preset_overwrite.hide()
		_show_preset_name()


func _clear_pending_preset() -> void:
	_pending_preset_image = null
	_pending_preset_name = ""


func _report_error(result: Error, detail: String) -> Error:
	status.text = detail if not detail.is_empty() else error_string(result)
	return result


func _set_eraser(erase: bool) -> void:
	brush_button.set_pressed_no_signal(not erase)
	erase_button.set_pressed_no_signal(erase)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if not _opened:
		if open_with_f2 and event.keycode == KEY_F2 and open_editor() == OK:
			get_viewport().set_input_as_handled()
		return
	if (open_file.visible or save_file.visible or confirm_close.visible or color_picker.get_popup().visible
			or open_preset_file.visible or preset_name_dialog.visible or preset_overwrite.visible):
		return
	match event.keycode:
		KEY_ESCAPE:
			request_close()
		KEY_Z when event.ctrl_pressed:
			if event.shift_pressed:
				_redo_edit()
			else:
				_undo_edit()
		KEY_Y when event.ctrl_pressed:
			_redo_edit()
		_:
			return
	get_viewport().set_input_as_handled()


func _on_preview_input(event: InputEvent) -> void:
	if not _opened:
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed and not _orbiting:
					_begin_stroke(_viewport_point(event.position))
				elif _drawing:
					_queue_stroke_point(_viewport_point(event.position))
					_drawing = false
			MOUSE_BUTTON_RIGHT:
				_drawing = false
				_orbiting = event.pressed
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_drawing = false
					var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14
					_distance = clampf(_distance * factor, 0.72, 2.2 if use_scene_camera else 3.2)
					_update_camera()
			_:
				return
		paint_surface.accept_event()
	elif event is InputEventMouseMotion:
		if _orbiting:
			_yaw -= event.relative.x * 0.009
			_pitch = clampf(_pitch + event.relative.y * 0.009, 0.1 if use_scene_camera else -1.4, 1.4)
			_update_camera()
		elif _drawing:
			_queue_stroke_point(_viewport_point(event.position))
		paint_surface.accept_event()


func _viewport_point(point: Vector2) -> Vector2:
	if use_scene_camera:
		return paint_surface.get_global_transform_with_canvas() * point
	return point * Vector2(viewport.size) / display.size


func _project_paint_view() -> Brush.View:
	var view := _brush.prepare_view(camera, _draft_atlas.parts)
	if use_scene_camera:
		var bounds := paint_surface.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, paint_surface.size)
		view.bounds = view.bounds.intersection(bounds)
	return view


func _begin_stroke(point: Vector2) -> void:
	_finish_stroke()
	_stroke = _brush.begin_stroke(_draft)
	_stroke_view = _project_paint_view()
	_stroke_radius = radius_slider.value
	_stroke_color = color_picker.color
	_stroke_erases = erase_button.button_pressed
	_previous_point = point
	_stroke_points.append(point)
	_drawing = true


func _queue_stroke_point(point: Vector2) -> void:
	var count := _stroke_points.size()
	var last := _stroke_points[count - 1] if count > 0 else _previous_point
	if last == point:
		return
	if count > 0:
		var before := _stroke_points[count - 2] if count > 1 else _previous_point
		var nearest := Geometry2D.get_closest_point_to_segment(last, before, point)
		# 拐点到替代线段的距离不超过半个像素时，可将两段合并。
		if before != last and nearest.distance_squared_to(last) <= 0.25:
			_stroke_points[count - 1] = point
			return
	_stroke_points.append(point)


func _send_paint_batch(limit: int) -> void:
	var points := _stroke_points.slice(0, limit)
	_stroke_points = _stroke_points.slice(limit)
	_paint_batch = PaintBatch.new()
	# 后台线程绘制在独立图像上，渲染仍可读取上一份已完成的草稿。
	var task := _paint_batch.run.bind(_draft, _stroke_view, _stroke, _previous_point, points,
			_stroke_radius, _stroke_color, _stroke_erases)
	_paint_task = WorkerThreadPool.add_task(task)
	_previous_point = points[points.size() - 1]


func _receive_paint_batch() -> void:
	if _paint_task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_paint_task)
	_paint_task = -1
	if _paint_batch.result != null:
		_draft = _paint_batch.result
		_texture_needs_update = true
		_stroke_changed = true
	_paint_batch = null


func _finish_stroke() -> void:
	if _stroke == null:
		return
	# 先处理完队列中的笔画，再让调用方读取或替换草稿。
	_drawing = false
	_receive_paint_batch()
	if not _stroke_points.is_empty():
		_send_paint_batch(_stroke_points.size())
		_receive_paint_batch()
	_commit_stroke()


func _commit_stroke() -> void:
	if _stroke_changed:
		_remember(_stroke.before)
	_stroke = null
	_stroke_view = null
	_stroke_changed = false


func _cancel_stroke() -> void:
	if _paint_task != -1:
		WorkerThreadPool.wait_for_task_completion(_paint_task)
		_paint_task = -1
	_paint_batch = null
	_stroke_points.clear()
	_stroke = null
	_stroke_view = null
	_stroke_changed = false
	_drawing = false


func _process(_delta: float) -> void:
	_update_thumbnails()
	if not _opened:
		return
	if not is_instance_valid(_target_visual):
		_discard_and_close()
		return
	if _drawing and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drawing = false
	if _orbiting and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_orbiting = false
	if _paint_task != -1 and WorkerThreadPool.is_task_completed(_paint_task):
		_receive_paint_batch()
	if _stroke != null and _paint_task == -1:
		if not _stroke_points.is_empty():
			_send_paint_batch(mini(PAINT_BATCH_SIZE, _stroke_points.size()))
		elif not _drawing:
			_commit_stroke()
	if _texture_needs_update:
		_preview_texture.update(_draft)
		_texture_needs_update = false


func _reset_camera() -> void:
	_distance = 1.45
	_yaw = 0.72
	_pitch = 0.42
	_update_camera(true)


func _update_camera(reset: bool = false) -> void:
	if use_scene_camera:
		var focus := _target_visual.to_global(FOCUS_POINT)
		var position := _scene_orbit_position(focus, _yaw)
		if position == Vector3.INF and reset:
			for turn in [-PI / 3.0, PI / 3.0, -2.0 * PI / 3.0, 2.0 * PI / 3.0, PI]:
				position = _scene_orbit_position(focus, _yaw + turn)
				if position != Vector3.INF:
					_yaw += turn
					break
		if position == Vector3.INF:
			return
		var right := (focus - position).normalized().cross(Vector3.UP).normalized()
		camera.look_at_from_position(position, focus + right * position.distance_to(focus) * 0.12)
		return
	camera.position = FOCUS_POINT + _orbit_direction(_yaw) * _distance
	camera.look_at(FOCUS_POINT)


func _scene_orbit_position(focus: Vector3, yaw: float) -> Vector3:
	var direction := _target_visual.global_basis.orthonormalized() * _orbit_direction(yaw)
	var position := focus + direction * _distance
	var query := PhysicsRayQueryParameters3D.create(focus, position, 1)
	var hit := _target_visual.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return position
	var wall: Vector3 = hit["position"]
	var clearance := focus.distance_to(wall) - WALL_MARGIN
	return focus + direction * clearance if clearance >= MIN_SCENE_ORBIT else Vector3.INF


func _orbit_direction(yaw: float) -> Vector3:
	return Vector3(sin(yaw) * cos(_pitch), sin(_pitch), -cos(yaw) * cos(_pitch))
