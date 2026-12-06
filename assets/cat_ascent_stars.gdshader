shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
void fragment() {
 vec2 uv = UV;
 vec3 col = mix(vec3(0.003,0.005,0.025),vec3(0.035,0.008,0.085),uv.y);
 float cloud = sin(uv.x*9.0+sin(uv.y*7.0+TIME*0.12))*sin(uv.y*8.0-uv.x*3.0);
 col += vec3(0.045,0.012,0.09)*pow(max(cloud,0.0),2.0);
 for(int i=0;i<3;i++) {
  float layer=float(i);
  vec2 p=uv*vec2(85.0,55.0)*(1.0+layer*0.6)+vec2(0.0,-TIME*(12.0+layer*8.0));
  vec2 cell=floor(p); vec2 f=fract(p)-0.5;
  float h=hash21(cell+layer*47.0);
  float star=(1.0-smoothstep(0.015,0.075,length(f)))*step(0.88,h);
  star *= 0.65+0.35*sin(TIME*1.7+h*40.0);
  col += star*mix(vec3(0.42,0.65,1.0),vec3(1.0,0.85,0.9),h);
 }
 ALBEDO=col;
}
