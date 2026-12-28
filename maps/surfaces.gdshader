shader_type spatial;
render_mode cull_back, specular_disabled;
global uniform float flight_quality;
uniform float nocturnal=0.;
uniform sampler2D igneous : filter_linear_mipmap,repeat_enable;
varying vec3 world_p;
varying vec3 n;
void vertex() {
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
    vec3 paint=COLOR.rgb;
    float style=COLOR.a;
    vec3 glow=vec3(0.);
    if(style>.83){
        // Aerodrome edge markers, beacons and luminous tower crowns.
        glow=paint*(.17+1.15*nocturnal);
    }else if(style>.79) {
        vec2 st=(world_p.xz+vec2(9660.,8610.))*.003;
        float ash=texture(igneous,st+TIME*vec2(.004,.003)).r;
        float vein=texture(igneous,st*3.+vec2(ash*.16,-TIME*.013)).r;
        float cracks=1.-smoothstep(.0,.11,abs(mix(ash,vein,.38)-.5));
        float hot=clamp(.65*ash+.5*cracks,0.,1.)*(1.-smoothstep(1.05,1.66,length(st)+.08*ash));
        paint=vec3(.113,.071,.058);
        glow=mix(vec3(.23,.015,.00),vec3(1.,.092,.0),smoothstep(.16,.53,hot))*hot+vec3(.61,.47,.02)*smoothstep(.63,.98,hot);
    }else if(style>.57 && abs(n.y)<.2){
        // Distant facades become a continuous, filtered band.
        vec2 p=vec2(dot(world_p.xz,vec2(n.z,-n.x))*.251,world_p.y*.278);
        vec2 tile=fract(p);
        vec2 tick=max(fwidth(p),vec2(.004));
        vec2 bars=smoothstep(.03-tick,.17+tick,tile)*smoothstep(.0-tick,.11+tick,1.-tile);
        float fill=mix(bars.x*bars.y,.61,smoothstep(.27,1.3,max(tick.x,tick.y)));
        float offices=fract(sin(dot(mod(floor(p),193.),vec2(4.713,6.418)))*142.58);
        float panel=mix(smoothstep(.40,.49,offices),.5,smoothstep(.32,.90,max(tick.x,tick.y)));
        float glow_floor=smoothstep(0.,6.,world_p.y);
        vec3 reflection=vec3(.11,.18,.23)+.1*smoothstep(11.,144.,world_p.y);
        float floor_band=smoothstep(.04,.22,fract(world_p.y*.049))*smoothstep(.0,.1,1.-fract(world_p.y*.049));
        float glare=smoothstep(.24,.76,dot(n,normalize(vec3(.63,.08,-.88))));
        reflection+=vec3(.31,.41,.54)*glare;
        paint=mix(paint,reflection,fill*.72);
        paint*=.80+.20*mix(floor_band,.75,smoothstep(.12,1.,tick.y));
        paint*=.69+.31*smoothstep(0.,172.,world_p.y);
        glow=mix(vec3(.74,.87,1.),vec3(1.,.693,.30),COLOR.b)*nocturnal*fill*panel*glow_floor;
    }else if(style>.49){
        // Worn stone with staggered joints, fading to relief colour at range.
        vec2 st=vec2(dot(world_p.xz,vec2(n.z,-n.x))*.36,world_p.y*.63);
        st.x+=mod(floor(st.y),2.)*.5;
        float wear=texture(igneous,(world_p.xz+world_p.y*.4)*.042).r;
        vec2 groove=min(fract(st),1.-fract(st));
        float block=smoothstep(0.,.071,min(groove.x,groove.y));
        paint*=.58+.58*wear;
        paint*=1.-.33*(1.-block)*(1.-smoothstep(110.,550.,distance(CAMERA_POSITION_WORLD,world_p)));
    }else if(style>.28){
        // Brushed metal roofs and stonework.
        paint*=.86+.11*cos(.6*world_p.y+.13*world_p.z);
    }
    if(flight_quality>.5){
        // Use the terrain cloud projection so building faces and roofs
        // change light at the same time as the streets underneath.
        vec2 drift=vec2(317.*sin(TIME*.01745329),116.*sin(TIME*.03490658));
        vec2 cast_offset=vec2(.65,.17)*max(0.,2600.-world_p.y);
        float coverage=texture(igneous,(world_p.xz-drift-cast_offset)*vec2(.000051,.000103)).r;
        paint*=mix(vec3(1.),vec3(.69,.75,.81),smoothstep(.42,.72,coverage)*(1.-nocturnal));
    }
    ALBEDO=paint;
    EMISSION=glow;
}
