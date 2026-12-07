shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D ad_0 : source_color, filter_linear_mipmap;
uniform sampler2D ad_1 : source_color, filter_linear_mipmap;
uniform sampler2D ad_2 : source_color, filter_linear_mipmap;
uniform sampler2D ad_3 : source_color, filter_linear_mipmap;
uniform sampler2D ad_4 : source_color, filter_linear_mipmap;
uniform float hold_seconds = 5.0;
uniform float slide_seconds = 1.2;
// Negative means automatic playback; nonnegative values allow inspecting a frame.
uniform float preview_time = -1.0;
vec3 poster(float index, vec2 uv) {
	if (index < 0.5) return texture(ad_0, uv).rgb;
	if (index < 1.5) return texture(ad_1, uv).rgb;
	if (index < 2.5) return texture(ad_2, uv).rgb;
	if (index < 3.5) return texture(ad_3, uv).rgb;
	return texture(ad_4, uv).rgb;
}
void fragment() {
	float duration = hold_seconds + slide_seconds;
	float t = preview_time >= 0.0 ? preview_time : TIME;
	float index = mod(floor(t / duration), 5.0);
	float progress = smoothstep(0.0, 1.0, clamp((mod(t, duration) - hold_seconds) / slide_seconds, 0.0, 1.0));
	vec2 uv = UV + vec2(progress, 0.0);
	ALBEDO = uv.x <= 1.0 ? poster(index, uv) : poster(mod(index + 1.0, 5.0), uv - vec2(1.0, 0.0));
}
