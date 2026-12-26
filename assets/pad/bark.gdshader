shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 stem;
varying vec3 tone;

void vertex() {
 stem=VERTEX;
 tone=COLOR.rgb*mix(vec3(.67,.75,.72),vec3(1.13,1.08,1.),smoothstep(0.,.77,VERTEX.y));
}
void fragment() {
 float u=atan(stem.z,stem.x)/TAU+.5;
 float v=stem.y;
 float ridges=texture(grain,vec2(u,v*.135)).g;
 float flecks=texture(grain,vec2(u,v*.59)).g;
 ALBEDO=tone*clamp(.05+ridges*1.55+flecks*.82,.48,1.6);
}
