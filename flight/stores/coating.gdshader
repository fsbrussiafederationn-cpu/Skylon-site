shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

// Pre-baked single surface. The colour channel is a finish index, shared
// by close-up cameras, wing racks, the crane and the in-flight pool.
uniform vec4 hull : source_color;
uniform vec4 flight : source_color;
uniform vec4 nose : source_color;
uniform vec4 band : source_color;
uniform float span;
varying vec3 local;
varying flat float finish_id;

void vertex() {
    local=VERTEX;
    finish_id=round(COLOR.r*10.);
}

float bar(float x,float at,float extent,float aa) {
    return 1.-smoothstep(extent,extent+aa,abs(x-at));
}
void fragment() {
    float z=(local.z-2.10)/span+1.;
    float aa=max(.00065,fwidth(z)*.64);
    float detail=1.-smoothstep(.012,.065,aa);
    vec3 graphite=vec3(.039,.052,.064);
    vec3 titanium=vec3(.39,.415,.426);
    vec3 ceramic=vec3(.89,.88,.8);
    vec3 paint=hull.rgb;
    float metal=.17,rough=.44;
    if(finish_id<.5) {
        float tape=bar(z,.293,.009,aa)+bar(z,.331,.0025,aa)+bar(z,.724,.006,aa);
        float joins=bar(z,.371,.002,aa)+bar(z,.623,.0019,aa)+bar(z,.899,.0018,aa);
        float line=1.-smoothstep(.005,.011+aa,abs(local.y-.041));
        float hatch=bar(z,.52,.082,aa)*line;
        float mark=step(.49,fract(z*55.))*bar(z,.374,.043,aa)*line;
        paint=mix(paint,graphite,clamp((joins*.54+mark*.75+hatch*.48)*detail,.0,.92));
        paint=mix(paint,band.rgb,clamp(tape*detail,.0,1.));
    } else if(finish_id<1.5) {
        paint=flight.rgb;
    } else if(finish_id<2.5) {
        paint=titanium;
        metal=.69;
        rough=.32;
    } else if(finish_id<3.5) {
        paint=band.rgb;
    } else if(finish_id<4.5) {
        paint=nose.rgb;
        rough=.35;
    } else if(finish_id<5.5) {
        paint=vec3(.024,.068,.084);
        rough=.135;
        metal=.52;
    } else if(finish_id<6.5) {
        paint=vec3(.031,.024,.021);
        metal=.5;
    } else if(finish_id<7.5) {
        paint=graphite;
        metal=.4;
    } else {
        paint=ceramic;
    }
    float edge=pow(1.-clamp(abs(dot(normalize(NORMAL),VIEW)),0.,1.),3.);
    ALBEDO=paint;
    EMISSION=paint*.21+vec3(.085,.132,.16)*edge;
    METALLIC=metal;
    ROUGHNESS=rough;
}
