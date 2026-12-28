shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform bool selected=false;
void fragment() {
    // The workshop key light varies by aircraft. Give the parts a fixed,
    // restrained study light so the selected material never clips to white.
    vec3 n=normalize(NORMAL);
    float diffuse=clamp(dot(n,normalize(vec3(-.32,.82,.39)))*.5+.5,0.,1.);
    float edge=pow(1.-clamp(abs(dot(VIEW,n)),0.,1.),2.);
    float relief=COLOR.r;
    vec3 low=selected ? vec3(.38,.17,.07) : vec3(.129,.18,.22);
    vec3 high=selected ? vec3(1.,.79,.45) : vec3(.48,.58,.64);
    ALBEDO=mix(low,high,diffuse)*relief+vec3(.11)*edge;
}
