shader_type spatial;
varying vec3 p;
uniform vec2 wood_offset=vec2(0.0);
uniform float board_seed=0.0;
float hash(vec2 v){return fract(sin(dot(v,vec2(127.1,311.7)))*43758.5453);}
float n(vec2 v){vec2 i=floor(v);vec2 f=fract(v);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 v){return n(v)*0.55+n(v*2.07)*0.27+n(v*4.13)*0.12+n(v*8.31)*0.06;}
void vertex(){p=VERTEX;}
void fragment(){
 vec2 q=p.xy+wood_offset;
 q.x+=board_seed*1.71;
 float bend=(fbm(vec2(q.x*3.0,q.y*0.85))-0.5)*0.075;
 vec2 knot=q-vec2(floor(q.x)+0.42,0.78+0.4*sin(board_seed*3.0));
 float influence=exp(-dot(knot*vec2(5.0,1.9),knot*vec2(5.0,1.9)));
 float x=q.x+bend+influence*0.035*sin(atan(knot.y,knot.x));
 float broad=fbm(vec2(x*14.0,q.y*0.65));
 float fibers=fbm(vec2(x*150.0,q.y*4.0));
 float pores=smoothstep(0.67,0.85,n(vec2(x*360.0,q.y*26.0)));
 float rings=n(vec2(length(knot*vec2(4.0,1.0))*55.0,board_seed));
 vec3 color=mix(vec3(0.19,0.072,0.033),vec3(0.32,0.145,0.073),broad);
 color*=0.91+fibers*0.17;
 color-=pores*vec3(0.018,0.012,0.007);
 color*=1.0-influence*(0.05+0.09*rings);
 ALBEDO=color;
 ROUGHNESS=0.34+fibers*0.09;
 SPECULAR=0.38;
}