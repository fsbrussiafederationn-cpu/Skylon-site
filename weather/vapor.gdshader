shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float flight_quality;
uniform vec3 air_tint=vec3(1.);
uniform vec4 air_veil=vec4(.0);

uniform sampler2D density : filter_linear_mipmap, repeat_disable;
varying vec4 light;
varying vec3 optical;
varying vec2 sun_axis;
uniform float layer_detail=-1.;
uniform float clock=-1.;
uniform float storm=0.;
uniform vec3 axis_sun= vec3(-.874432,.429103,-.226359);

void vertex() {
    float time_s=clock<.0?TIME:clock;
    // Orthographic projection of each ellipsoid. The screen-space axes stay
    // level through a roll so the banks continue to sit on the same slopes.
    vec3 radius = vec3(MODEL_MATRIX[0].x,MODEL_MATRIX[1].y,MODEL_MATRIX[2].z);
    vec3 center = MODEL_MATRIX[3].xyz;
    float phase = INSTANCE_CUSTOM.b * TAU;
    center.x += 317. * sin(time_s * (TAU/360.) + .3*sin(phase));
    center.z += 116. * sin(time_s * (TAU/180.) + phase);
    vec3 delta = CAMERA_POSITION_WORLD - center;
    float distance_m = max(length(delta),.001);
    vec3 n = delta/distance_m;
    vec3 pole = vec3(.0,1.,.0);
    vec3 ax = normalize(cross(pole,n)+vec3(.00001,.0,.0));
    vec3 ay = cross(n,ax);
    vec3 qx = ax*radius;
    vec3 qy = ay*radius;
    float rx = length(qx);
    float slope = dot(qx,qy)/max(.01,rx);
    float ry = sqrt(max(dot(qy,qy)-slope*slope,.0));
    vec3 screen_point = center + VERTEX.x*(ax*rx+ay*slope) + VERTEX.y*ay*ry;
    POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(screen_point,1.);
    float q = layer_detail<.0?flight_quality:layer_detail;
    float lod = round(INSTANCE_CUSTOM.a*4.);
    float far_m = 11500.+3900.*q;
    float transmission = (1.-smoothstep(.62*far_m,far_m,distance_m)) * INSTANCE_CUSTOM.g;
    // Seamlessly transfer optical depth to the interior mist.
    transmission *= smoothstep(.54,1.34,distance_m/rx);
    transmission *= 1.-smoothstep(.984,1.,abs(n.y));
    if (lod>q+1. || transmission<.005) POSITION=vec4(0.,0.,-2.,1.);
    float silver = pow(max(.0,-dot(n,axis_sun)),6.);
    light = vec4(transmission,n.y,silver,clamp(distance_m*.000047,.0,.88));
    sun_axis = vec2(dot(ax,axis_sun),-dot(ay,axis_sun));
    optical = vec3(UV,round(INSTANCE_CUSTOM.r*3.));
}

void fragment() {
    vec2 uv=optical.xy;
    vec2 atlas=vec2(uv.x,(uv.y+optical.z)*.25);
    float mass=texture(density,atlas).r;
    float q = layer_detail<.0?flight_quality:layer_detail;
    // Slower upper layers and rolling convection in storm weather.
    if(q>0.5){
        float t=clock<0.?TIME:clock;
        vec2 sw=vec2(uv.x+.011*sin(uv.y*11.+t*.047),uv.y+.012*cos(uv.x*9.+t*.072));
        float alt=texture(density,vec2(clamp(sw.x,0.,1.),(clamp(sw.y,0.,1.)+optical.z)*.25)).r;
        mass=mix(mass,alt,.47+storm*.5);
    }
    float scatter = .0;
    if (q>=1.) {
        vec2 shift=clamp(uv+sun_axis*vec2(.045,.16),.01,.99);
        float shade=texture(density,vec2(shift.x,.25*(shift.y+optical.z))).r;
        scatter=.45*(mass-shade);
    }
    if (q>=2.) {
        // Break up the density at cloud-scale lengths while leaving the edges clear.
        vec2 filaments = abs(mod(uv*vec2(2.3,1.8)+vec2(.1,.0),2.)-1.);
        float m=texture(density,vec2(filaments.x,(filaments.y+mod(optical.z+1.,4.))*.25)).r;
        scatter += (m-.38)*.17;
        mass += (m-.42)*mass*(1.-mass)*.38;
    }
    float high=clamp(.93-uv.y+.36*light.y+scatter+.23*(1.-mass),.0,1.);
    vec3 col=mix(vec3(.49,.589,.732),vec3(1.,.985,.944),high);
    col+=vec3(.27,.20,.14)*light.z*(1.-mass*.85);
    col*=mix(vec3(1.),vec3(.56,.647,.74),storm*(1.-high*.58));
    col+=.11*light.z*smoothstep(.03,.24,mass)*(1.-smoothstep(.26,.64,mass));
    ALBEDO=mix(col,vec3(.72,.790,.868),light.w)*air_tint;
    ALPHA=(mass+(1.-mass)*mass*0.52)*light.x*exp(-light.w*21000.*air_veil.a);
}
