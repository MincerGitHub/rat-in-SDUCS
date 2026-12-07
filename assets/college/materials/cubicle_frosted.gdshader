shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 panel_position;
void vertex(){panel_position=VERTEX;}
float grain(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
void fragment(){
 float fine=grain(floor(panel_position*650.0));
 float soft=grain(floor(panel_position*120.0));
 ALBEDO=vec3(0.64,0.64,0.69)+(fine-0.5)*0.028+(soft-0.5)*0.012;
 ROUGHNESS=0.86+fine*0.10;
 SPECULAR=0.22;
 NORMAL_MAP=normalize(vec3((fine-0.5)*0.09,(soft-0.5)*0.09,1.0))*0.5+0.5;
 NORMAL_MAP_DEPTH=0.25;
}