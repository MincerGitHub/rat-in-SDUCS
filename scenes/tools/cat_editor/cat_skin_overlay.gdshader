shader_type spatial;
// 深度由原网格写入，此材质只负责叠加皮肤颜色。
render_mode depth_draw_never;

uniform sampler2D skin_texture : source_color, filter_nearest, repeat_disable;
uniform vec2 tile_origin;
uniform vec2 tile_size;

void fragment() {
	// 将采样坐标限制在边缘纹素的中心以内，避免采到相邻部件的图集区域。
	vec2 texel = tile_origin + clamp(UV * tile_size, vec2(0.5), tile_size - vec2(0.5));
	vec4 coat = texture(skin_texture, texel / vec2(textureSize(skin_texture, 0)));
	ALBEDO = coat.rgb;
	ALPHA = coat.a;
}
