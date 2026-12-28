shader_type spatial;
render_mode cull_back;
global uniform float flight_quality;
uniform vec2 air_cover=vec2(.0);

uniform sampler2D markings : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D aggregate : filter_linear_mipmap, repeat_enable;
varying vec2 plane;
void vertex() {
    plane = VERTEX.xz;
    POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
    POSITION.z += POSITION.w * 0.00000026;
}
float bar(float d, float half_size, float pixel) {
    return clamp((half_size - abs(d)) / pixel + .5, 0., 1.) * min(1.,2.*half_size/pixel);
}
float repeat_line(float x, float spacing) {
    return abs(fract(x / spacing + .5) - .5) * spacing;
}
void fragment() {
    vec2 p = plane;
    vec2 aa = max(fwidth(p),vec2(.004));
    vec4 paint = texture(markings,UV);
    vec3 grain = texture(aggregate,p*.082).rgb - .5;
    float wear = texture(aggregate,p*vec2(.07,.006)).g-.5;
    float patch = texture(aggregate,p*vec2(.008,.003)).r-.5;
    vec3 chip = vec3(.0);
    if (flight_quality > .5) chip = texture(aggregate,p*.71).rgb-.5;
    vec2 slab = abs(fract(p/6.25)-.5)*6.25;
    float joint = max(bar(slab.x,.019,aa.x),bar(slab.y,.019,aa.y));
    float tone = 1.+grain.r*.31+grain.b*.08+wear*.33+patch*.47+chip.b*.51;
    vec3 color = paint.rgb*tone;
    float proximity = 1.-smoothstep(335.,790.,distance(CAMERA_POSITION_WORLD,vec3(p.x,.12,p.y)));
    // Exact paint in the five spurs and north-south taxiway, including the
    // pair of solid and dashed bars at each crossing.
    if (proximity>0. && p.x<150.) {
        float dz = min(abs(abs(p.y)-1380.),min(abs(p.y-640.),min(abs(p.y+230.),abs(p.y+940.))));
        float centerline = bar(p.x-140.,.22,aa.x)*step(abs(p.y),1380.);
        float guide = bar(dz,.21,aa.y)*step(p.x,140.);
        vec2 arc = vec2(p.x-101.,dz-39.);
        float branch = bar(length(arc)-39.,.23,dot(aa,abs(arc))/max(1.,length(arc))+.004);
        branch *= step(101.,p.x)*step(dz,39.)*step(abs(p.y),1380.);
        vec2 lead = vec2(p.x-43.,dz-43.);
        float second = bar(length(lead)-43.,.22,max(aa.x,aa.y))*step(p.x,43.)*step(dz,43.)*step(abs(p.y),1300.);
        float edge = bar(abs(dz-16.6)-.31,.1,aa.y)*step(p.x,100.);
        float dashed = bar(abs(p.x-75.5)-.5,.18,aa.x)*bar(repeat_line(dz,2.),.57,aa.y);
        float hold = max(bar(abs(p.x-77.5)-.5,.18,aa.x),dashed)*bar(dz,16.,aa.y);
        float signal = max(max(centerline,guide),max(max(branch,second),max(edge,hold)));
        float surface = 1. - .31*joint;
        float print_ink = clamp(.88+.43*chip.g+.47*grain.b,.53,1.);
        float seam = bar(abs(dz-2.85+.22*wear),.35,.49)*smoothstep(32.,58.,p.x);
        vec3 asphalt = vec3(.274,.283,.297)*surface*tone*(1.-.24*seam);
        vec3 mark = vec3(.98,.69,.15);
        if (!OUTPUT_IS_SRGB) {
            asphalt = pow(max(asphalt,vec3(0.)),vec3(2.2));
            mark = pow(mark,vec3(2.2));
        }
        color = mix(color,mix(asphalt,mark,signal*print_ink),proximity*(1.-smoothstep(146.,150.,p.x)));
    }
    ALBEDO = color;
    ROUGHNESS = .81+grain.g*.11;
    SPECULAR = .25;
    if (air_cover.x>.0) {
        // Water pools persist in the darkest hollows as the concrete dries.
        float basin=patch+.44*wear+.08*grain.r-.15*joint;
        float rim=.32-.64*air_cover.x;
        float water=smoothstep(.0,.32,air_cover.x)*smoothstep(rim-.046,rim+.142,basin);
        ROUGHNESS=mix(ROUGHNESS,.13,water);
        SPECULAR+=.41*water;
        ALBEDO*=1.-.24*water;
        EMISSION=vec3(.37,.45,.53)*water*pow(1.-clamp(dot(NORMAL,VIEW),.0,1.),3.);
    }
    if (flight_quality>1.5)
        NORMAL = normalize(NORMAL+(VIEW_MATRIX*vec4(chip.r*.058,0.,chip.g*.058,0.)).xyz);
    ALPHA = paint.a;
    ALPHA_SCISSOR_THRESHOLD = .38;
}
