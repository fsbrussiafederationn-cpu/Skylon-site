shader_type spatial;
render_mode cull_back;
// All markings are evaluated in local metres rather than projected onto
// a 3 km on-screen bitmap. Filter each axis separately at grazing angles.
global uniform float flight_quality;
uniform vec2 air_cover=vec2(.0);

uniform sampler2D markings : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D aggregate : filter_linear_mipmap, repeat_enable;
varying vec2 p;
void vertex() {
    p = VERTEX.xz;
    POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
    POSITION.z += POSITION.w * 0.00000026;
}
float bar(float d, float half_size, float pixel) {
    return clamp((half_size - abs(d)) / pixel + .5, 0., 1.) * min(1.,2.*half_size/pixel);
}
float repeat_line(float x, float spacing) {
    return abs(fract(x / spacing + .5) - .5) * spacing;
}
float box_mark(vec2 d, vec2 extent, vec2 pixel) {
    return bar(d.x, extent.x, pixel.x) * bar(d.y, extent.y, pixel.y);
}
// Longitudinal scale makes both numbers legible in a shallow approach.
float designator(vec2 q, vec2 aa) {
    float x = q.x;
    float y = q.y;
    bool right = x > 0.;
    x -= right ? 8. : -8.;
    bool northbound = p.y > 0.;
    float cap = bar(abs(y)-17.,2.,aa.y);
    float middle = bar(y,1.8,aa.y);
    float h = max(cap,middle)*bar(x,5.25,aa.x);
    float vert = bar(y,17.,aa.y);
    float left_leg = bar(x+3.75,1.5,aa.x)*vert;
    float right_leg = bar(x-3.75,1.5,aa.x)*vert;
    if (northbound) {
        if (right) return max(h,max(left_leg,right_leg*step(0.,y))); // 6
        return max(h,right_leg); // 3
    }
    if (right) return max(h,max(left_leg,right_leg)); // 8
    return max(bar(x,1.8,aa.x)*bar(y,19.,aa.y),box_mark(vec2(x+2.6,y+14.),vec2(2.6,2.1),aa)); // 1
}
float blocks(vec2 a, vec2 aa) {
    float lateral = repeat_line(a.x-11.,3.);
    float pair = bar(lateral,.84,aa.x)*bar(a.x-12.5,2.85,aa.x);
    float group = bar(lateral,.84,aa.x)*bar(a.x-14.,4.35,aa.x);
    float single = bar(a.x-11.,.84,aa.x);
    float paint = group*bar(a.y-1350.,12.5,aa.y);
    paint = max(paint,box_mark(a-vec2(13.4,1194.),vec2(3.3,24.),aa));
    paint = max(paint,pair*bar(abs(a.y-971.)-75.,12.5,aa.y));
    return max(paint,single*bar(abs(a.y-679.5)-72.5,12.5,aa.y));
}
void fragment() {
    vec2 a = abs(p);
    vec2 aa = max(fwidth(p),vec2(.004));
    float range_m = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz + vec3(p.x,.12,p.y));
    float fade = smoothstep(410.,900.,range_m);
    vec3 base = texture(markings,UV).rgb;
    float shoulder = max(smoothstep(27.4,27.7,a.x), smoothstep(1499.8,1500.2,a.y));
    vec3 chips = texture(aggregate,p*.085).rgb - .5;
    float band = texture(aggregate,p*vec2(.14,.004)).r-.5;
    float patch = texture(aggregate,p*vec2(.009,.005)).g-.5;
    vec3 fine = vec3(0.);
    float stripe = 0.;
    float streak = 0.;
    if (flight_quality > .5) {
        fine = texture(aggregate,p*.61).rgb-.5;
        stripe = texture(aggregate,p*vec2(.72,.006)).b-.5;
        streak = texture(aggregate,p*vec2(.048,.011)).g-.5;
    }
    vec3 asphalt = mix(vec3(.266,.276,.290),vec3(.39,.376,.34),shoulder);
    float white = bar(a.x-26.6,.47,aa.x)*step(a.y,1500.);
    float center = bar(repeat_line(p.y+1330.,65.),17.5,aa.y)*bar(a.x,.55,aa.x)*step(a.y,1352.);
    white = max(max(white,center),blocks(a,aa));
    white = max(white,box_mark(a-vec2(0.,1499.),vec2(27.,.72),aa));
    float keys = bar(repeat_line(a.x-3.,3.36),.99,aa.x)*bar(a.x-13.08,11.72,aa.x);
    white = max(white,keys*bar(a.y-1463.,24.5,aa.y));
    if (a.y > 1378. && a.y < 1433.) white = max(white,designator(vec2(p.x*sign(p.y),a.y-1406.),aa));
    // The departure spur is tangent to the centreline at z = +1348 m.
    vec2 d = vec2(p.x-32.,a.y-1348.);
    float turn = abs(length(d)-32.);
    float exitline = bar(turn,.21,dot(aa,abs(d))/max(1.,length(d))+.003)*step(0.,d.y)*step(p.x,32.);
    float cross_z = min(abs(p.y-640.),min(abs(p.y+230.),abs(p.y+940.)));
    float curve = length(vec2(p.x-43.,cross_z-43.))-43.;
    exitline = max(exitline,bar(curve,.21,aa.x+aa.y*.6)*step(cross_z,43.));
    float width = .30*patch+.43*streak;
    float skid = 1.-smoothstep(1.1,4.6,abs(a.x-4.9+width));
    float touchdown = smoothstep(665.,1060.,a.y)*(1.-smoothstep(1160.,1340.,a.y));
    float rubber = skid*(.12+touchdown*.73)*clamp(.65+band*2.85+stripe*1.72+streak*1.7,.0,1.15);
    float joint = bar(repeat_line(a.x,5.45),.026,aa.x) * (1.-shoulder);
    float surface = 1.+chips.r*.22+fine.r*.51+band*.33+patch*.47;
    float dry = 1. - .35*joint;
    float pigment = clamp(.87+fine.b*.72+chips.b*.46+.23*band,.35,.98);
    float caution = step(27.6,a.x)*step(a.x,32.25)*step(1450.,a.y)*bar(repeat_line(a.y-a.x,6.),.54,aa.x+aa.y);
    vec3 color = asphalt * surface * dry;
    color = mix(color,vec3(.95,.71,.22),max(exitline,caution)*pigment);
    color = mix(color,vec3(.81,.81,.78),white*pigment);
    color *= 1.-rubber*.62;
    if (flight_quality > 1.5) {
        // Embedded steel studs, paired lenses and a recessed black gasket.
        vec2 at = vec2(p.x-.88,repeat_line(p.y,15.));
        float r = length(at);
        float fp = max(aa.x,aa.y);
        float lamp = step(a.y,1351.)*(1.-smoothstep(70.,185.,range_m));
        color = mix(color,vec3(.10,.11,.13),bar(r,.195,fp)*lamp);
        color = mix(color,vec3(.41,.44,.47),bar(r,.158,fp)*lamp);
        color = mix(color,vec3(.15,.16,.17),box_mark(at,vec2(.125,.065),aa)*lamp);
        EMISSION = vec3(.87,.75,.53) * lamp * box_mark(vec2(abs(at.x)-.068,at.y),vec2(.037,.045),aa);
        NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(fine.g*.054,0.,fine.b*.054,0.)).xyz);
    }
    if (!OUTPUT_IS_SRGB) color = pow(max(color,vec3(.0)),vec3(2.2));
    ALBEDO = mix(color,base,fade);
    ROUGHNESS = clamp(.82+fine.g*.14-.16*rubber-.08*white,.53,.93);
    SPECULAR = .23;
    if (air_cover.x>.0) {
        float water=smoothstep(.0,.35,air_cover.x)*smoothstep(-.12,.16,patch+.41*band-.07*streak+.57*air_cover.x-.35);
        ROUGHNESS=mix(ROUGHNESS,.115,water);
        SPECULAR+=.44*water;
        ALBEDO*=1.-.27*water;
        EMISSION+=vec3(.37,.45,.53)*water*pow(1.-clamp(dot(NORMAL,VIEW),.0,1.),3.);
    }
    if (air_cover.y>.0)
        ALBEDO=mix(ALBEDO,vec3(.804,.87,.91),air_cover.y*smoothstep(18.,31.,a.x+patch*11.));
}
