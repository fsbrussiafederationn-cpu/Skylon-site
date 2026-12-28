shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform float strength;
uniform float clock;
uniform float speed;
uniform vec2 down;
uniform vec3 tint;
varying float weight;
varying float amount;
void vertex(){
    vec3 seed=INSTANCE_CUSTOM.xyz;
    float v=fract(clock*(.25+.28*seed.x)+seed.y);
    vec2 center=seed.xy*2.-1.;
    weight=(1.-smoothstep(.51,1.,v))*smoothstep(.0,.13,v);
    float r=(.007+.019*seed.z)*weight;
    vec2 aspect=vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.);
    vec2 displacement=mix(down,normalize(center+vec2(.001,.0)),speed);
    center+=v*v*(.1+seed.x*.26+speed*.43)*displacement*aspect;
    vec2 dir=normalize(displacement+vec2(.0,.0001));
    float stretch=1.+v*(1.4+speed*3.);
    vec2 side=vec2(-dir.y,dir.x);
    vec2 corner=(VERTEX.x*side+VERTEX.y*dir*stretch)*r*aspect;
    POSITION=vec4(center+corner,0.,1.);
    amount=weight*strength;
}
void fragment(){
    vec2 q=UV*2.-1.;
    float r=length(q);
    float shine=1.-smoothstep(.09,.42,length(q-vec2(-.28,-.45)));
    float rim=smoothstep(.59,.82,r)*(1.-smoothstep(.82,.99,r));
    ALBEDO=mix(tint*.35,vec3(.9,.95,1.),clamp(shine+max(q.y,0.)*rim,0.,1.));
    ALPHA=amount*(.10*(1.-smoothstep(.51,1.,r))+.33*rim+.52*shine);
}
