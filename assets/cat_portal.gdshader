shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec2 portal_pos;
void vertex() { portal_pos = VERTEX.xy; }
void fragment() {
 vec2 p = (portal_pos - vec2(0.0, 1.3)) / 1.4;
 float r = length(p);
 float a = atan(p.y, p.x);
 float flow = a * 0.35 + r * 3.3 - TIME * 0.7;
 float wave = sin(flow * 3.0 + sin(p.x * 5.0 + TIME) + cos(p.y * 4.0 - TIME * 0.8));
 vec3 rainbow = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + flow + wave * 1.4 + TIME * 0.25);
 float ribbons = pow(0.5 + 0.5 * sin(r * 24.0 - a * 3.0 - TIME * 2.8), 12.0);
 vec3 col = mix(vec3(0.08, 0.015, 0.22), rainbow, 0.78) + ribbons * vec3(0.28, 0.35, 0.45);
 ALBEDO = col;
 EMISSION = col * 0.65;
 ROUGHNESS = 1.0;
}
