shader_type spatial;
varying vec3 wp;
varying vec3 lp;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 p){return noise2(p)*0.55+noise2(p*2.1)*0.28+noise2(p*4.3)*0.17;}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;lp=VERTEX;}
void fragment(){
 vec2 p=wp.xz*13.0;
 vec2 warp=vec2(fbm(p*0.7),fbm(p*0.7+27.0));
 float field=fbm(p+warp*3.0);
 float distance=abs(field-0.50);
 float aa=max(fwidth(field),0.001);
 float veins=1.0-smoothstep(0.012-aa,0.031+aa,distance);
 float hair=1.0-smoothstep(0.006,0.019,abs(fbm(p*2.7+warp)-0.51));
 vec3 stone=mix(vec3(0.055,0.042,0.033),vec3(0.115,0.088,0.065),fbm(p*0.35));
 stone=mix(stone,vec3(0.32,0.25,0.15),veins*0.65);
 stone=mix(stone,vec3(0.29,0.26,0.21),hair*0.14);
 float edge=abs(fract(lp.x/0.6+0.5)-0.5)*0.6;
 float joint=1.0-smoothstep(0.0007,0.0018,edge);
 ALBEDO=mix(stone,vec3(0.035),joint*0.55);
 ROUGHNESS=0.10;
 SPECULAR=0.72;
}