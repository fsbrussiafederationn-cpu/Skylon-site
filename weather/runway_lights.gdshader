shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;

uniform float brightness = 0.;
uniform float mist = .00003;
uniform float time_s = 0.;
varying vec3 lamp;
varying float strength;
void vertex() {
    vec3 loc = MODEL_MATRIX[3].xyz;
    float dist = distance(CAMERA_POSITION_WORLD,loc);
    // Airfield approach, centreline, edge and taxi lamps share one draw call.
    // Preserve a small visible footprint when viewed at a grazing angle.
    float size = (.87+dist*.016)*INSTANCE_CUSTOM.a;
    vec3 p = (VIEW_MATRIX*vec4(loc,1.)).xyz;
    POSITION = PROJECTION_MATRIX*vec4(p+vec3(VERTEX.xy*size,.0),1.);
    lamp = INSTANCE_CUSTOM.rgb;
    if (loc.y>30.) {
        float beacon=pow(.5+.5*cos(time_s*3.1),6.);
        lamp *= .19+beacon*1.6;
    }
    if(abs(loc.z)>1500.) {
        // Successive pulses travel in from each runway approach.
        float guide=fract(time_s*.8+(abs(loc.z)-1500.)/450.);
        lamp *= .11+.9*smoothstep(.72,.99,guide);
    }
    strength = brightness*exp(-dist*mist*.8)*(1.-smoothstep(4200.,8500.,dist));
}

void fragment() {
    vec2 offset=UV*2.-1.;
    float q = dot(offset,offset);
    float core=smoothstep(.0,.13,max(.0,.13-q));
    float glow=pow(max(.0,1.-q),3.)*.28;
    ALBEDO=lamp;
    ALPHA=strength*(core+glow);
}
