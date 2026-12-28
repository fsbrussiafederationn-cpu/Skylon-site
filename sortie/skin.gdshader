shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_back;
uniform sampler2D fabric:source_color,repeat_enable,filter_linear_mipmap;
uniform float span=12.;
uniform float blend=0.73;
varying vec3 local;
varying vec3 normal3;
void vertex(){
    local=VERTEX;
    normal3=NORMAL;
}
void fragment(){
    vec3 n=abs(normalize(normal3));
    vec2 p=n.y>max(n.x,n.z)?local.xz:(n.z>n.x?local.xy:local.zy);
    vec4 c=texture(fabric,p/span+vec2(.5));
    ALBEDO=c.rgb;
    METALLIC=.28;
    ROUGHNESS=.49;
    ALPHA=c.a*blend;
}
