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
 // White raised-floor style panels: 600 mm squares, 4 mm dark seams.
 vec2 room_grid=world_pos.xz/0.60;
 vec2 room_uv=fract(room_grid);
 vec2 room_edge=min(room_uv,1.0-room_uv)*0.60;
 float room_distance=min(room_edge.x,room_edge.y);
 float room_aa=max(fwidth(room_distance)*0.65,0.00025);
 float room_face=smoothstep(0.002-room_aa,0.002+room_aa,room_distance);
 // Short randomly oriented gray fibers, filtered out when subpixel.
 vec2 chips=world_pos.xz*140.0;
 vec2 cell=floor(chips);
 vec2 local=fract(chips)-0.5;
 float angle=hash(cell+17.0)*6.283185;
 vec2 direction=vec2(cos(angle),sin(angle));
 float along=dot(local,direction);
 float across=dot(local,vec2(-direction.y,direction.x));
 float chip_aa=max(length(fwidth(chips))*0.3,0.025);
 float fleck=(1.0-smoothstep(0.035-chip_aa,0.07+chip_aa,abs(across)))*(1.0-smoothstep(0.15,0.36,abs(along)));
 fleck*=step(0.25,hash(cell+31.0));
 float resolved=1.0-smoothstep(1.0,3.0,length(fwidth(chips)));
 fleck=mix(0.045,fleck,resolved);
 float panel_variation=(hash(floor(room_grid))-0.5)*0.015;
 vec3 white_panel=vec3(0.87,0.875,0.88)+panel_variation-fleck*0.48;
 white_panel+=(noise2(world_pos.xz*90.0)-0.5)*0.012;
 vec3 room_color=mix(vec3(0.055,0.06,0.065),white_panel,room_face);
 ALBEDO=mix(room_color,tiled,hall);
 ROUGHNESS=mix(mix(0.92,0.52,room_face),mix(0.95,0.07,face),hall);
 SPECULAR=mix(0.28,0.78,hall);

 // Restroom ceramic tiles: cool gray glaze, narrow charcoal grout.
 float restroom=region(world_pos.xz,vec4(-62.079281,-15.51982,-45.884686,-4.048649));
 vec2 bath_grid=world_pos.xz/0.60;
 vec2 bath_cell=floor(bath_grid);
 vec2 bath_uv=fract(bath_grid);
 vec2 bath_edge=min(bath_uv,1.0-bath_uv)*0.60;
 float bath_distance=min(bath_edge.x,bath_edge.y);
 float bath_aa=max(fwidth(bath_distance),0.0004);
 float bath_face=smoothstep(0.0015-bath_aa,0.0035+bath_aa,bath_distance);
 float bath_variation=(hash(bath_cell)-0.5)*0.035;
 float bath_cloud=(noise2(world_pos.xz*5.0)-0.5)*0.012;
 vec3 bath_gray=vec3(0.55,0.56,0.58)+bath_variation+bath_cloud;
 vec3 bath_color=mix(vec3(0.075,0.08,0.085),bath_gray,bath_face);
 ALBEDO=mix(ALBEDO,bath_color,restroom);
 ROUGHNESS=mix(ROUGHNESS,mix(0.9,0.26,bath_face),restroom);
 SPECULAR=mix(SPECULAR,0.65,restroom);

}