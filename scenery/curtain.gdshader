shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_add;
uniform float strength;
uniform float polar;
uniform float reduced;
uniform float clock;
varying float shine;
void vertex(){
    float u=UV.x;
    float t=.127*clock;
    float wave=sin(u*18.+.4*sin(u*55.+t)+t);
    vec3 offset=VERTEX;
    offset.y+=1220.*wave + 410.*sin(28.*u+3.*t)+675.*cos(11.*u-.33*t);
    offset.z+=1150.*cos(32.*u+.28*t);
    // Whiter core during brief northward brightening, with additional
    // undulation where the rays run into the second curtain.
    float fold=polar*sin(u*62.+t*.73)*sin(u*5.-t*.32);
    offset.y+=fold*680.;
    offset.x+=fold*350.;
    shine=.58+.34*sin(45.*u+t*.23)+.1*wave;
    POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(CAMERA_POSITION_WORLD+offset,1.);
    if (reduced>.5 && COLOR.r<.5) POSITION=vec4(.0,.0,-2.,1.);
}
void fragment(){
    float u=UV.x;
    float v=UV.y;
    float t=clock*.07;
    float flow=u*260.+.9*sin(u*27.-t)+.34*sin(u*54.+1.8*t)+t;
    float filament=.83+.11*sin(flow*2.7)+.095*cos(flow*4.8+.77*t)+.06*sin(flow*9.1);
    float band=smoothstep(.00,.09,v)*(1.-smoothstep(.11,.97,v));
    vec3 base=mix(vec3(.027,.97,.55),vec3(.09,.68,.85),smoothstep(.2,.6,u));
    ALBEDO=mix(base,vec3(.56,.25,.97),smoothstep(.11,.74,v));
    float flare=pow(max(0.,sin(4.5*u+t*.62)),6.)*polar;
    ALBEDO=mix(ALBEDO,vec3(.62,.95,.8),.44*flare*(1.-v));
    ALPHA=band*shine*strength*filament*(1.+.5*flare)*smoothstep(0.,.16,u)*(1.-smoothstep(.85,1.,u));
}
