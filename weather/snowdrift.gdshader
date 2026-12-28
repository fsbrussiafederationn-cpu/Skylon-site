shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock;
uniform float density;
uniform vec2 breeze=vec2(.9,-.35);
uniform vec2 runway=vec2(0.);
varying float strength;
void vertex(){
    // Horizontal wisps start in world space and fade out before recycling.
    vec4 seed=INSTANCE_CUSTOM;
    vec2 lateral=vec2(-breeze.y,breeze.x);
    vec2 eye=CAMERA_POSITION_WORLD.xz;
    vec2 p=mod((seed.xy-.5)*378.+breeze*clock*(13.+9.*seed.z)-eye+90.,180.)-90.;
    float wave=.5+.5*sin(p.x*.095+p.y*.053+clock*2.+seed.z*50.);
    float spread=.38+1.6*seed.a;
    vec2 q=eye+p+(UV.x-.5)*breeze*(6.+seed.z*18.)+(UV.y-.5)*spread*lateral;
    float lift=.22+.4*seed.z+.21*wave;
    vec3 pos=vec3(q.x,lift,q.y);
    POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(pos,1.);
    strength=density*(1.-smoothstep(52.,89.,length(p)))*(.08+.27*wave);
    strength*=1.-smoothstep(29.,53.,abs(q.x-runway.x));
    strength*=1.-smoothstep(1370.,1520.,abs(q.y-runway.y));
}
void fragment(){
    vec2 delta=UV*2.-1.;
    ALBEDO=vec3(.91,.935,.997);
    ALPHA=strength*(1.-smoothstep(.0,.94,dot(delta,delta)));
}
