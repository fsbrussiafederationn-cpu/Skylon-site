shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D brick : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D mud : source_color,repeat_enable, filter_linear_mipmap;
uniform sampler2D bark : source_color,repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex(){world=VERTEX;}
void fragment(){
 float dist=distance(CAMERA_POSITION_WORLD,world);
 vec3 dirt=texture(mud,UV*.37).rgb;
 vec3 clay=texture(brick,UV*.29).rgb;
 vec3 timber=texture(bark,UV*vec2(.5,.31)).rgb;
 vec3 color=COLOR.rgb;
 if(COLOR.a<.2){
  float soot=.5+.5*sin(world.x*.61+world.z*.29+1.6*dirt.r+.74*world.y);
  vec3 wall=mix(clay,vec3(dot(clay,vec3(.32,.44,.24))),.54);
  color*=mix(wall,vec3(.15,.125,.11),.47*smoothstep(.46,.93,soot))*(.64+.81*soot+.6*dirt.r);
 }
 else if(COLOR.a<.52)color*=dirt*2.17;
 else if(COLOR.a<.82)color*=timber*2.61;
 else color*=.72+.91*dirt.g;
 ALBEDO=mix(color,vec3(.675,.77,.82),smoothstep(230.,720.,dist));
}
