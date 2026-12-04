shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
varying vec3 wall_normal;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p);vec2 f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;wall_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
 vec2 p=abs(wall_normal.x)>0.5?world_pos.zy:world_pos.xy;
 float grain=(noise2(p*280.0)-0.5)*0.018;
 float mottling=(noise2(p*2.3)-0.5)*0.022;
 ALBEDO=vec3(0.79,0.79,0.78)+grain+mottling;
 ROUGHNESS=0.90;
 SPECULAR=0.0;
}