shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float snow = 0.;
uniform float amount = 0.;
uniform float time_s = 0.;
uniform vec3 travel = vec3(.0);
varying float alpha;
void vertex() {
    vec3 seed=INSTANCE_CUSTOM.xyz;
    vec3 down=mix(vec3(3.,-17.,-.7),vec3(.67,-2.,-.3),snow);
    vec3 rel=down-travel;
    vec3 shift=vec3(sin(time_s*.9+seed.y*59.),0.,sin(time_s*.64+seed.x*48.));
    // Camera-centred world space tile. Feather edges so a wrapped flake
    // can't pop at a turn. Per-drop fall rate and drift avoid uniform sheets.
    vec3 pos=mod(seed*47.+down*time_s*(.84+.3*seed.z)+shift*snow-CAMERA_POSITION_WORLD,36.)-18.;
    vec3 p=(VIEW_MATRIX*vec4(pos,.0)).xyz;
    float depth=-p.z;
    vec3 drift=(VIEW_MATRIX*vec4(rel,.0)).xyz;
    vec2 screen=drift.xy+drift.z*p.xy/max(.1,depth);
    vec2 dir=normalize(screen+vec2(.0001,.0001));
    float speed=length(screen);
    float radius=(.4+INSTANCE_CUSTOM.a)*max(.014,.0026*depth);
    float flake=radius*(1.+snow*1.75);
    vec2 off=vec2(dir.y,-dir.x)*VERTEX.x*flake;
    off+=dir*VERTEX.y*(flake+min(1.05,speed*.013)*mix(1.,.34,snow));
    POSITION=PROJECTION_MATRIX*vec4(p+vec3(off,.0),1.);
    float d=length(pos);
    alpha=smoothstep(1.6,4.,depth)*(1.-smoothstep(11.,18.,d));
    alpha*=amount*mix(.57,.91,snow)*(.52+.48*INSTANCE_CUSTOM.a);
    alpha*=smoothstep(.0,1.,CAMERA_POSITION_WORLD.y+pos.y);
    // Shelter in the departure hangar during taxi.
    vec3 local=abs(CAMERA_POSITION_WORLD+pos-vec3(220.5,.0,1380.));
    if (local.x<36. && local.z<24. && local.y<(19.75-.22*local.z)) alpha=.0;
}
void fragment() {
    vec2 q=UV*2.-1.;
    ALBEDO=mix(vec3(.74,.87,.96),vec3(.97,.98,1.),snow);
    ALPHA=alpha*(1.-smoothstep(.05,1.,dot(q,q)));
}
