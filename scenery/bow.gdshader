shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;
uniform vec3 axis;
uniform float strength;
varying vec3 ray;
void vertex() {
    vec3 side = normalize(cross(axis,vec3(0.,1.,0.)));
    vec3 up = cross(side,axis);
    vec3 r=axis+(side*VERTEX.x+up*VERTEX.y)*2.69;
    ray = r;
    POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(CAMERA_POSITION_WORLD+r*19900.,1.);
}
void fragment() {
    float cosine=dot(normalize(ray),axis);
    vec3 delta=(cosine-vec3(.744,.757,.769))*119.;
    ALBEDO=exp(-delta*delta)*vec3(.314,.283,.245);
    ALPHA=strength*smoothstep(-.05,.17,ray.y);
}
