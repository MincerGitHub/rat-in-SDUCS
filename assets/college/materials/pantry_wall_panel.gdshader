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
 // Test a point towards the visible side of the wall, so shared walls
 // retain painted plaster on their corridor / adjacent-room faces.
 vec3 inside = world_pos + normalize(wall_normal) * 0.16;
 float restroom = step(-62.07928,inside.x)*step(inside.x,-45.88469)
                 *step(-15.51449,inside.z)*step(inside.z,-4.048649)
                 *(1.0-step(0.5,abs(wall_normal.y)));
 if(restroom > 0.5) {
   vec2 tile_size = vec2(0.60,0.45);
   vec2 grid = p / tile_size;
   vec2 cell = floor(grid);
   vec2 uv = fract(grid);
   vec2 edge = min(uv,1.0-uv)*tile_size;
   float d = min(edge.x,edge.y);
   float aa = max(fwidth(d),0.0003);
   float face = smoothstep(0.0011-aa,0.0011+aa,d);
   vec2 q = uv*vec2(3.1,2.4)+vec2(hash(cell)*19.0,hash(cell+7.0)*23.0);
   vec2 warp = vec2(noise2(q*1.4),noise2(q*1.4+19.7));
   float cloud = noise2(q+warp*1.8);
   float vein = 1.0-smoothstep(0.015,0.055,abs(noise2(q*2.0+warp)-0.5));
   vec3 porcelain = vec3(0.72,0.715,0.67)
      +(cloud-0.5)*0.065-vein*0.013+(hash(cell)-0.5)*0.012;
   ALBEDO = mix(vec3(0.39,0.385,0.36),porcelain,face);
   ROUGHNESS = mix(0.86,0.24,face);
   SPECULAR = mix(0.15,0.55,face);
 }

 // Pantry containing the drinking-water dispenser: full-height vertical panels.
 float pantry = step(-62.07928,inside.x)*step(inside.x,-58.84036)
              *step(-7.017658,inside.z)*step(inside.z,-4.048649)
              *(1.0-step(0.5,abs(wall_normal.y)));
 if(pantry > 0.5) {
   float u = (p.x + 0.12) / 0.60;
   float edge = min(fract(u),1.0-fract(u))*0.60;
   float aa = max(fwidth(edge),0.00025);
   float face = smoothstep(0.0008-aa,0.0008+aa,edge);
   float bevel = smoothstep(0.001,0.004,edge);
   float variation = (hash(vec2(floor(u),3.7))-0.5)*0.008;
   float fine_grain = (noise2(p*190.0)-0.5)*0.003;
   vec3 panel = vec3(0.64,0.76,0.88)+variation+fine_grain;
   ALBEDO = mix(vec3(0.53,0.55,0.59),panel,face);
   ALBEDO *= mix(0.985,1.0,bevel);
   ROUGHNESS = mix(0.67,0.34,face);
   SPECULAR = 0.45;
 }
}
