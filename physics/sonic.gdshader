shader_type spatial;
render_mode cull_disabled, blend_mix, unshaded, shadows_disabled, depth_draw_never;
uniform float strength=0.;
void fragment(){
    float rim = pow(1.-abs(dot(NORMAL,VIEW)),1.5);
    float axis = smoothstep(.01,.45,UV.y)*(1.-smoothstep(.53,1.,UV.y));
    float off = (sin(31.4159*UV.x+11.*UV.y)+sin(18.8496*UV.x-10.*UV.y))*.08;
    ALBEDO = vec3(.82,.89,.98);
    ALPHA = (.18 + .52*rim + off)*strength*axis;
}
