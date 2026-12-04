shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
varying vec3 wall_normal;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;wall_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
 float along=abs(wall_normal.x)>0.5?world_pos.z:world_pos.x;
 float t=fract(along/0.6);
 float edge=min(t,1.0-t)*0.6;
 float aa=max(fwidth(edge)*0.6,0.0002);
 float joint=1.0-smoothstep(0.001-aa,0.001+aa,edge);
 float upper=1.0-smoothstep(0.001,0.003,abs(world_pos.y-0.149));
 float lower=1.0-smoothstep(0.001,0.003,abs(world_pos.y-0.006));
 float variation=sin(floor(along/0.6)*17.23)*0.012;
 vec3 color=vec3(0.60,0.57,0.47)+variation;
 ALBEDO=mix(color,vec3(0.32,0.30,0.26),max(joint,max(upper,lower))*0.55);
 ROUGHNESS=mix(0.23,0.8,max(joint,upper));
 SPECULAR=0.5;
}