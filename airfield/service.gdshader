shader_type spatial;
render_mode cull_back, specular_disabled;
uniform sampler2D grain : source_color,filter_linear_mipmap,repeat_enable;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
    vec2 p=local.xz+local.y;
    float small=texture(grain,p*.31).r;
    float patch=texture(grain,p*.038).r;
    float indoor=smoothstep(-1.,8.,local.x)*smoothstep(0.,2.,min(22.-abs(local.z),18.-local.y));
    float edge=clamp(min(22.-abs(local.z),55.-local.x)*.18,.38,1.);
    float shade=mix(1.,.52*edge,indoor);
    float tyre=smoothstep(.35,1.2,abs(abs(local.z)-2.4)+patch*.4);
    shade*=mix(.78+.22*tyre,1.,smoothstep(.0,.32,local.y));
    ALBEDO=COLOR.rgb*(.62+small*.4+patch*.47)*shade;
    EMISSION=COLOR.rgb*.07*indoor;
}
