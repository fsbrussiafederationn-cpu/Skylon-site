shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

// One painter for continuous ribbons, the end of a streak and soft points.
void fragment() {
    float x=UV.x;
    float k=abs(2.0*UV.y-1.0);
    float f=1.0-smoothstep(0.10,1.0,k);
    if (x > 5.5) {
        float s = clamp(x - 6.0, 0.0, 1.0);
        float jet = k / max(0.055, 0.91 - 0.86 * s);
        float core = exp(-jet * jet * 7.4);
        float pulses = 0.86 + cos(39.0 * s) * 0.14;
        f = (core * pulses * 1.5 + exp(-jet * jet * 2.1) * 0.35) * (1.0 - smoothstep(0.04, 1.0, s));
    } else if(x>3.5) {
        f*=1.0-smoothstep(0.0,1.0,x-4.0);
    } else if (x>1.5) {
        vec2 d=vec2(2.0*(x-2.0)-1.0, k);
        float r2=dot(d,d);
        f=(exp(-r2*6.0)*.62+exp(-r2*54.0)*1.38)*(1.0-smoothstep(.72,1.0,r2));
    }
    ALBEDO=COLOR.rgb;
    if (x > 5.5) {
        ALBEDO = mix(vec3(0.68, 0.85, 1.0), vec3(1.0, 0.37, 0.09), smoothstep(0.02, 0.6, x - 6.0));
    }
    ALPHA=min(1.,f*COLOR.a);
}
