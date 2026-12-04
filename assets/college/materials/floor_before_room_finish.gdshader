shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
uniform vec4 original_color : source_color = vec4(0.851,0.824,0.722,1.0);
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise2(vec2 p) {
 vec2 i=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
float region(vec2 p, vec4 bounds) {
 return step(bounds.x,p.x)*step(bounds.y,p.y)*step(p.x,bounds.z)*step(p.y,bounds.w);
}
void vertex() { world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
 vec2 plan=world_pos.xz/((150.0-0.2)/1110.0)+vec2(640,380);
 // Main cross-hall and open public lobby, including the strip previously left bare.
 float hall=region(plan,vec4(90,350,1190,420));
 hall=max(hall,region(plan,vec4(220,420,255,650)));
 hall=max(hall,region(plan,vec4(175,650,255,690)));
 hall=max(hall,region(plan,vec4(1020,420,1055,650)));
 hall=max(hall,region(plan,vec4(1020,650,1100,690)));
 hall=max(hall,region(plan,vec4(255,420,295,505)));
 hall=max(hall,region(plan,vec4(982,420,1020,505)));
 hall=max(hall,region(plan,vec4(531,420,742,505)));
 // Large, subtly varied polished ivory-gray tiles with fine dark grout.
 vec2 grid=world_pos.xz/1.2;
 vec2 tile=floor(grid);
 vec2 uv=fract(grid);
 vec2 edge=min(uv,1.0-uv)*1.2;
 float distance_to_edge=min(edge.x,edge.y);
 float aa=max(fwidth(distance_to_edge),0.0005);
 float face=smoothstep(0.003-aa,0.003+aa,distance_to_edge);
 float seed=hash(tile);
 vec2 stone=world_pos.xz*7.0+vec2(seed*21.0,hash(tile+17.0)*21.0);
 float variation=(noise2(stone)-0.5)*0.025+(seed-0.5)*0.025;
 vec3 porcelain=vec3(0.77,0.75,0.70)+variation;
 vec3 tiled=mix(vec3(0.40,0.39,0.37),porcelain,face);
 ALBEDO=mix(original_color.rgb,tiled,hall);
 ROUGHNESS=mix(0.85,mix(0.95,0.07,face),hall);
 SPECULAR=mix(0.35,0.78,hall);
}