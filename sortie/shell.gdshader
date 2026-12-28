shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;
void fragment(){
    vec3 n=normalize(NORMAL);
    float edge=pow(1.-clamp(abs(dot(n,VIEW)),0.,1.),2.5);
    float light=dot(n,normalize(vec3(.25,.9,.42)))*.5+.5;
    ALBEDO=mix(vec3(.28,.4,.48),vec3(.78,.89,.98),.43*light+.56*edge);
    ALPHA=.12+light*.135+edge*.39;
}
