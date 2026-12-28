shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;
uniform float pulse;
void fragment(){
    float x=abs(UV.x*2.-1.);
    ALBEDO=vec3(.72,.79,1.)*mix(.7,1.,UV.y);
    ALPHA=pulse*(.24*exp(-3.2*x)+1.-smoothstep(.0,.12,x))*(1.-smoothstep(.9,1.,UV.y));
}
