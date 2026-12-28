shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;
uniform vec3 axis;
uniform vec3 tint;
uniform float strength;
uniform float clock;
uniform float altitude;
varying vec3 ray;
void vertex() {
    vec3 side = normalize(cross(axis,vec3(0.,1.,0.)));
    vec3 up = cross(side,axis);
    vec3 r=axis+(side*VERTEX.x+up*VERTEX.y)*1.46;
    ray = r;
    POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(CAMERA_POSITION_WORLD+r*27400.,1.);
}
void fragment() {
    vec2 p=(UV-.5)*1.46;
    float r=length(p);
    vec2 q=p/(r+.00001);
    float a=atan(q.x,q.y+.00001);
    float shafts=.45+.21*sin(a*22.+sin(13.*a+clock*.12)*3.+clock*.36)+.18*sin(a*49.+clock*.18)+.22*cos(a*107.+clock*.41);
    float rays = (.28+.42*max(q.y,0.))*smoothstep(.013,.07,r)*(1.-smoothstep(.04,.67,r))*max(shafts,0.);
    float halo = .26/(1.+r*r*50.)+.51/(1.+r*r*1430.);
    // The scattering disc, diffraction cross and partial ice-crystal halo are all sky-depth geometry.
    float crosslight=.105/(1.+abs(p.y)*465.)+.039/(1.+abs(p.x)*890.);
    float ice = altitude*.18*exp(-abs(r-.402)*109.);
    ALBEDO=tint*(halo+.19*rays+crosslight*(1.-smoothstep(.16,.61,r))) + ice*mix(vec3(1.,.51,.3),vec3(.44,.8,1.),smoothstep(.39,.412,r));
    ALPHA=strength*smoothstep(-.044,.06,ray.y)*(1.-smoothstep(.58,.73,r));
}
