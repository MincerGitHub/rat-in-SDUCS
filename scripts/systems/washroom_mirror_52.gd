extends StaticBody3D

var reflection_view: SubViewport
var reflection_camera: Camera3D
var surface: MeshInstance3D
const WIDTH := 3.75
const HEIGHT := 0.96

func _ready() -> void:
	reflection_view = SubViewport.new()
	reflection_view.size = Vector2i(1024, 265)
	reflection_view.world_3d = get_world_3d()
	reflection_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(reflection_view)
	reflection_camera = Camera3D.new()
	reflection_view.add_child(reflection_camera)
	reflection_camera.current = true
	reflection_camera.cull_mask = 524287
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, cull_disabled; uniform sampler2D reflection_tex : source_color, filter_linear; void fragment() { ALBEDO = texture(reflection_tex, vec2(1.0-UV.x, UV.y)).rgb; }"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("reflection_tex", reflection_view.get_texture())
	surface = get_node("Glass")
	var quad := QuadMesh.new()
	quad.size = Vector2(WIDTH - 0.04, HEIGHT)
	surface.mesh = quad
	surface.rotation.y = PI
	surface.position.z = -0.018
	surface.layers = 1 << 19
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(_delta: float) -> void:
	var viewer := get_viewport().get_camera_3d()
	if viewer == null:
		return
	viewer.set_cull_mask_value(20, true)
	var plane := surface.position
	var eye := to_local(viewer.global_position)
	var distance := plane.z - eye.z
	if distance <= 0.05 or eye.distance_to(plane) > 18.0:
		reflection_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	reflection_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Reflect the viewer through this axis-aligned mirror, then use an
	# off-axis frustum whose near plane matches the physical glass.
	reflection_camera.global_transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(eye.x, eye.y, plane.z + distance))
	reflection_camera.set_frustum(HEIGHT, Vector2(plane.x-eye.x, plane.y-eye.y), distance, maxf(distance + 60.0, 80.0))
