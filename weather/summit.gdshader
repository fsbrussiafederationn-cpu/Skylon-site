shader_type sky;
render_mode disable_fog;

uniform sampler2D summit : source_color, filter_linear, repeat_enable;
const vec3 SUN = vec3(-.874432,.429103,-.226359);

void sky() {
    // Match the source panorama's 52 degree sun to the light and baked
    // mountain relief (25.4 degrees), keeping a level horizon around the valley.
    vec3 d = normalize(EYEDIR);
    float u = .25 + atan(d.x,-d.z+.000001) / TAU;
    float t = acos(clamp(d.y,0.,1.)) * (2./PI);
    float side = dot(d.xz,vec2(-.96809,-.25061)) * inversesqrt(max(.002,dot(d.xz,d.xz)));
    float solar_band = smoothstep(.23,.99,side);
    float optical = smoothstep(0.,.718,t) - smoothstep(.718,1.,t);
    float v = t-optical*(.301*solar_band+.082*(1.-solar_band));
    vec3 photo = textureLod(summit, vec2(u,clamp(v,.001,.999)), 0.).rgb;
    // Richer upper sky and a warm, softly scattered aureole.
    vec3 c = (photo-vec3(.69,.75,.80))*vec3(1.16,1.14,1.10)+vec3(.644,.718,.806);
    float sun = max(0.,1.-dot(d,SUN));
    c += vec3(.12,.059,.011)/(1.+sun*16.);
    c += vec3(.107,.064,.03)/(1.+sun*500.);
    c += vec3(.026,.017,0.)*smoothstep(.77,1.,photo.r);
    vec3 haze = mix(vec3(.734,.815,.873),vec3(.899,.844,.77),solar_band*.71);
    c = mix(haze,c,smoothstep(-.012,.22,d.y));
    // The below-horizon half is only visible in reflections. Give the
    // canopy a darker ground reference instead of repeating a bright horizon.
    c = mix(c,vec3(.19,.254,.283),smoothstep(.06,.68,-d.y));
    COLOR = max(c,vec3(.0));
}
