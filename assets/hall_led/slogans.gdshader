shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D slogans : source_color, filter_linear_mipmap, repeat_disable;
uniform float cycle_seconds = 15.0;
uniform vec3 led_color : source_color = vec3(1.0, 0.025, 0.015);
// Zero follows TIME; a nonnegative value permits deterministic visual checks.
uniform float preview_time = -1.0;

void fragment() {
	float clock_time = preview_time >= 0.0 ? preview_time : TIME;
	float phase = mod(clock_time, cycle_seconds);
	float index = mod(floor(clock_time / cycle_seconds), 3.0);
	// Hold the bilingual pair, then roll upward; the next pair enters below.
	float travel = smoothstep(cycle_seconds * 0.8, cycle_seconds, phase);
	float y = UV.y + travel;
	float row = index;
	if (y > 1.0) {
		y -= 1.0;
		row = mod(index + 1.0, 3.0);
	}
	vec2 pixel = vec2(UV.x * 3072.0, y * 330.0);
	vec2 cell = floor(pixel / 3.0);
	vec2 lookup = (cell * 3.0 + 1.5) / vec2(3072.0, 330.0);
	float glyph = texture(slogans, vec2(lookup.x, (lookup.y + row) / 3.0)).r;
	float distance_to_dot = length(fract(pixel / 3.0) - 0.5);
	float aa = max(fwidth(distance_to_dot), 0.04);
	float dots = 1.0 - smoothstep(0.32 - aa, 0.46 + aa, distance_to_dot);
	float resolved = 1.0 - smoothstep(0.65, 1.7, length(fwidth(pixel / 3.0)));
	float intensity = glyph * mix(0.72, dots, resolved);
	vec3 base = vec3(0.001, 0.001, 0.001);
	ALBEDO = base + led_color * intensity;
	EMISSION = led_color * intensity * 1.2;
}
