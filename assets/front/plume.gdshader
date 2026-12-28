shader_type spatial;
render_mode unshaded, shadows_disabled, blend_mix, depth_draw_never;
uniform sampler2D flecks:repeat_enable, filter_linear_mipmap;
varying vec3 local;
varying float age;
varying float light;
void vertex(){
 float index=float(INSTANCE_ID);
 float t=fract(TIME*.116+index*.03448276);
 age=t;
 float theta=4.86*index+TIME*.28;
 vec3 radius=VERTEX*(1.46+4.2*t);
 radius*=1.+.134*sin(4.2*VERTEX.y+theta)+.08*sin(7.*VERTEX.x+theta*.56);
 local=VERTEX+vec3(theta*.08,.14*TIME,-theta*.17);
 light=dot(NORMAL,normalize(vec3(-.6,.68,.26)));
 VERTEX=radius+vec3(9.*t*t+.6*t,19.*t,1.75*t*t)
     +vec3(.69*sin(theta),0.,.61*cos(theta))*(1.+3.*t);
}
void fragment(){
 vec2 uv=local.xy+.38*local.z;
 float noise=.68*texture(flecks,uv*.27).r+.32*texture(flecks,uv*.79).r;
 float rim=clamp(dot(NORMAL,VIEW),.0,1.);
 float value=smoothstep(.12,.97,noise+.25*light);
 ALBEDO=mix(vec3(.066,.065,.061),vec3(.43,.42,.394),value*.66+age*.37);
 ALPHA=.82*smoothstep(.36,1.13,rim+(noise-.5)*.8)*(1.-smoothstep(.19,1.,age))*smoothstep(.0,.08,age);
}
