shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;
uniform sampler2D flecks:repeat_enable, filter_linear_mipmap;
varying vec3 pos;
varying float phase;
void vertex(){
 VERTEX.y+=.5;
 float h=VERTEX.y;
 float t=5.8*TIME+float(INSTANCE_ID)*4.179;
 float a=.12*sin(t+VERTEX.x+h*8.)+.23*sin(t*.71+h*14.);
 VERTEX.xz*=1.+a;
 VERTEX.x+=h*h*(.41+.34*sin(t*.74))+h*.34*sin(11.*h-t);
 VERTEX.z+=.34*h*cos(t*.62+10.*h);
 VERTEX.y*=1.+.23*cos(t)+.14*sin(t*.67);
 pos=VERTEX;
 phase=t;
}
void fragment(){
 vec2 uv=vec2(pos.x+.52*pos.z+.037*phase,pos.y-.14*phase);
 float flicker=texture(flecks,uv*vec2(.34,.26)).r+texture(flecks,.91*uv).r*.45;
 float heat=1.02-1.15*pos.y+flicker*.86-.53;
 vec3 yellow=vec3(1.,.51,.06);
 vec3 core=vec3(1.,.88,.42);
 vec3 flame=mix(vec3(.79,.055,.003),yellow,smoothstep(.55,.95,heat));
 ALBEDO=mix(flame,core,smoothstep(.85,1.29,heat));
 ALPHA=.43*smoothstep(.25,.68,heat)*smoothstep(.0,.68,abs(dot(NORMAL,VIEW)));
}
