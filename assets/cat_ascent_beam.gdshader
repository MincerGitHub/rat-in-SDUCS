shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 beam_color : source_color = vec4(0.5,0.2,1.0,1.0);
void fragment() {
 float fade = pow(max(sin(UV.y * 3.14159265),0.0), 1.4);
 ALBEDO = beam_color.rgb;
 ALPHA = fade * 0.045;
}
