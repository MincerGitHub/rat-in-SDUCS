shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_position;
varying vec3 local_normal;
uniform float panel_size = 0.60;
uniform vec4 panel_color : source_color = vec4(0.69,0.68,0.63,1.0);
void vertex() {
 world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
 local_normal = NORMAL;
}
void fragment() {
 vec2 p = world_position.xz;
 vec2 panel_uv = fract(p / panel_size);
 vec2 edge = min(panel_uv,1.0-panel_uv)*panel_size;
 float edge_distance = min(edge.x,edge.y);
 float aa = max(fwidth(edge_distance)*0.7,0.00015);
 float seam = 1.0-smoothstep(0.0012-aa,0.0012+aa,edge_distance);
 float inset = smoothstep(0.012-aa,0.012+aa,edge_distance);
 // 6 mm hole pitch, 2 mm diameter. Border remains unperforated.
 vec2 hole_uv = fract(p/0.006)-0.5;
 float radius = length(hole_uv);
 float hole_aa = max(length(fwidth(p/0.006))*0.45,0.025);
 float holes = 1.0-smoothstep(0.167-hole_aa,0.167+hole_aa,radius);
 // Fade unresolved tiny holes to their average coverage to avoid moire at distance.
 float footprint = max(length(dFdx(p)),length(dFdy(p)));
 float resolved = 1.0-smoothstep(0.002,0.007,footprint);
 holes = mix(0.0876,holes,resolved)*inset;
 vec3 color = mix(panel_color.rgb+vec3(0.035),panel_color.rgb,inset);
 color = mix(color,vec3(0.12,0.12,0.105),holes*0.82);
 color = mix(color,vec3(0.25,0.25,0.23),seam*0.8);
 // Only the room-facing underside has the perforated finish.
 float underside = step(0.5,-local_normal.y);
 ALBEDO = mix(panel_color.rgb,color,underside);
 ROUGHNESS = 0.76;
 SPECULAR = 0.28;
}