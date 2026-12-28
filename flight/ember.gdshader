shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

// One painter for continuous ribbons, the end of a streak and soft points.
void fragment() {
    float x=UV.x;
    float k=abs(2.0*UV.y-1.0);
    float f=1.0-smoothstep(0.10,1.0,k);
    if(x>3.5) {
        f*=1.0-smoothstep(0.0,1.0,x-4.0);
    } else if (x>1.5) {
        vec2 d=vec2(2.0*(x-2.0)-1.0, k);
        float r2=dot(d,d);
        f=(exp(-r2*6.0)*.62+exp(-r2*54.0)*1.38)*(1.0-smoothstep(.72,1.0,r2));
    }
    ALBEDO=COLOR.rgb;
    ALPHA=min(1.,f*COLOR.a);
}
