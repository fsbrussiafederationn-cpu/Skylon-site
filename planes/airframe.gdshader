shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D livery : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D finish : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool detail = false;
uniform bool fabric = false;

// Shared across the body and articulated surfaces. Local-space markings
// move with the hinges. No extra passes, geometry, or world projections.
uniform int pattern = 0;
uniform int aircraft_type = 0;
uniform int finish_type = 0;
uniform vec3 enamel : source_color;
uniform vec3 accent : source_color;
uniform bool registration = false;
uniform sampler2D marking : filter_linear_mipmap,repeat_disable;
uniform vec4 tone_body : source_color=vec4(0.);
uniform vec4 tone_tail : source_color=vec4(0.);
uniform vec4 tone_wing : source_color=vec4(0.);
uniform vec4 wear=vec4(0.);
uniform float grime=0.;
uniform float compare_line=0.;
uniform sampler2D decal : source_color,filter_linear,repeat_disable;
uniform bool callsign=false;
uniform int crest=0;
varying vec3 local_point;
varying vec3 view_side;
vec3 parts(vec3 base, vec3 view_dir) {
    vec3 p=local_point;
    float x=abs(p.x);
    bool tail=p.z>(fabric?1.77:5.82);
    bool wing=x>(fabric?.70:(aircraft_type==0?1.93:2.39));
    vec4 paint=tail?tone_tail:(wing?tone_wing:tone_body);
    float scuff=tail?wear.w:(wing?(p.x<0.?wear.y:wear.z):wear.x);
    float lum=dot(base,vec3(.299,.587,.114));
    base=mix(base,paint.rgb*(.55+lum*.88),paint.a*.86*smoothstep(.022,.21,lum));
    if(callsign && x<(fabric?.81:.91) && sign(p.x)*dot(view_side,view_dir)>.12) {
        vec2 center=aircraft_type==0?vec2(-3.6,3.126):(aircraft_type==1?vec2(-4.37,2.91):vec2(-.08,1.95));
        vec2 uv=(p.zy-center)*vec2(-sign(p.x),-1.)/(fabric?vec2(1.43,.30):vec2(1.86,.34));
        if(max(abs(uv.x),abs(uv.y))<.5) {
            vec4 patch=texture(decal,(uv+.5)*vec2(1.,.43));
            base=mix(base,patch.rgb,patch.a);
        }
    }
    if(crest>0) {
        vec2 uv;
        if(crest==1) {
            vec2 center=aircraft_type==0?vec2(4.96,2.87):(aircraft_type==1?vec2(4.96,3.8):vec2(2.61,-1.7));
            uv=(vec2(x,p.z)-center)/(fabric?vec2(1.45,.85):vec2(1.75,1.05));
        } else {
            vec2 center;
            if(crest==2) center=aircraft_type==0?vec2(7.5,4.27):(aircraft_type==1?vec2(6.31,3.15):vec2(2.42,3.23));
            else center=aircraft_type==0?vec2(-6.48,2.75):(aircraft_type==1?vec2(-7.18,2.47):vec2(-2.39,1.91));
            uv=(p.zy-center)*vec2(-sign(p.x),-1.)/(fabric?vec2(.73,.40):vec2(1.22,.72));
        }
        if(max(abs(uv.x),abs(uv.y))<.5) {
            vec4 patch=texture(decal,vec2(.5,.735)+uv*vec2(.42,.52));
            base=mix(base,patch.rgb,patch.a);
        }
    }
    if(scuff+grime>.0) {
        vec2 cell=floor((p.xy+p.z*vec2(.33,.51))*64.);
        float seed=fract(52.982*fract(dot(cell,vec2(.06711,.005837))));
        float mud=smoothstep(.12,.85,seed)*clamp((fabric?2.54:3.)-p.y,.22,1.);
        base=mix(base,vec3(.233,.147,.089),mud*grime*.72);
        base=mix(base,vec3(.071,.064,.058),scuff*(.36+.5*seed));
    }
    return base;
}

void vertex() {
    local_point = VERTEX;
    view_side = normalize(MODELVIEW_MATRIX[0].xyz);
}

vec3 repaint(vec3 original) {
    vec3 p = local_point;
    float x = abs(p.x);
    vec3 tone = original;
    if (pattern > 0) {
        float lightness = dot(original,vec3(.29,.57,.14));
        float a = fabric ? p.y - p.z*.12 - 1.94 : x - p.z*.29;
        float line = 0.;
        if(pattern==1) {
            line = 1.-step(.095,abs(abs(a) - (fabric ? .18 : 1.57)));
            line += step(fabric ? .15 : 5.32, fabric ? a : x);
        } else if(pattern==2) {
            line = step(.67,fract((fabric ? p.z : x) * 1.7)) * step(fabric ? .2 : 3.8, fabric ? p.z : x);
            line += 1. - step(fabric ? .08 : .33, abs(a));
        } else if(pattern==3) {
            vec2 grid = floor(vec2(x+p.y*1.4,p.z)*3.1);
            line=step(.73,fract((grid.x*7.+grid.y*13.)*.136))*0.77;
        } else {
            line = 1.-step(.11,abs(abs(a)-(fabric ? .32 : 1.08)));
            line += step(fabric ? 1.14 : 4.65,x) + step(fabric ? p.z : p.z+6.,-1.6);
        }
        vec3 pigment = mix(enamel,accent,clamp(line,0.,1.));
        // Preserve the artist's panel contrast, rivets and recessed trim.
        float gain = clamp(.52 + lightness * (fabric ? 1.1 : 1.45),.51,1.22);
        tone = mix(original, pigment * gain, .91*smoothstep(.018,.18,lightness));
    }
    if (registration) {
        vec2 side = aircraft_type==0 ? vec2(-4.83,2.52) : (aircraft_type==1 ? vec2(-5.65,2.72) : vec2(-1.75,1.84));
        vec2 uv = (p.zy-side) / (fabric ? vec2(.93,.59) : vec2(1.09,.64));
        uv *= vec2(-sign(p.x),-1.);
        if (x>.98) {
            uv=(p.xz-vec2(sign(p.x)*3.8,fabric ? -1.7 : (aircraft_type==0 ? 2.45 : 3.33)))/vec2(1.7,1.);
        }
        if(max(abs(uv.x),abs(uv.y))<.5) {
            float digit=texture(marking,uv+.5).r;
            tone = mix(vec3(.048,.062,.083),vec3(.96,.96,.93),digit);
        }
    }
    return tone;
}

// Reconstruct the UV frame per pixel. The split hinged meshes use their
// original UVs but do not store tangent arrays. This works on mirrored shells
// too, and fades perturbation on very small or degenerate islands.
vec3 panel_normal(vec3 n, vec3 point, vec2 uv, vec2 delta) {
    vec3 ex = dFdx(point);
    vec3 ey = dFdy(point);
    vec2 ux = dFdx(uv);
    vec2 uy = dFdy(uv);
    vec3 a = cross(ey,n);
    vec3 b = cross(n,ex);
    vec3 t = a*ux.x + b*uy.x;
    vec3 u = a*ux.y + b*uy.y;
    float inv = inversesqrt(max(1e-14,max(dot(t,t),dot(u,u))));
    return normalize(n + (delta.x*t - delta.y*u)*inv);
}

void fragment() {
    vec3 base = texture(livery,UV).rgb;
    float metal = fabric ? 0.02 : 0.10;
    float rough = fabric ? 0.64 : 0.54;
    if (detail) {
        vec3 packed_map = texture(finish,UV).rgb;
        vec2 perturbation = packed_map.xy*2.-1.;
        NORMAL = panel_normal(NORMAL, VERTEX, UV, perturbation * (fabric ? 0.64 : 1.05));
        // Blue encodes the artist's metal/roughness as a single finish mask.
        float exposed = smoothstep(0.19,0.84,packed_map.b);
        metal = fabric ? 0.02 : mix(0.07,0.65,exposed);
        rough = fabric ? 0.64 : mix(0.57,0.31,exposed);
        rough += min(.16,dot(perturbation,perturbation)*.3);
    }
    if(SCREEN_UV.x>=compare_line) {
        if(pattern>0 || registration) base=repaint(base);
        base=parts(base,VIEW);
    }
    if(SCREEN_UV.x>=compare_line && finish_type==1) rough=.88;
    else if(SCREEN_UV.x>=compare_line && finish_type==2) { rough=.23; metal=max(.36,metal); }
    ALBEDO = base * (fabric ? vec3(1.) : vec3(.92,.93,.95));
    ROUGHNESS = rough;
    METALLIC = metal;
    SPECULAR = fabric ? .25 : .42;
}
