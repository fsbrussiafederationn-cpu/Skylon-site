shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 tint;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
void fragment() {
    float x=abs(2.*UV.x-1.);
    float m=texture(grain,UV*vec2(.28,.023)).r;
    ALBEDO=tint*(.84+.24*m);
    ALPHA=COLOR.a*(1.-smoothstep(.01,.62+.55*m,x))*(.31+.8*m);
}
