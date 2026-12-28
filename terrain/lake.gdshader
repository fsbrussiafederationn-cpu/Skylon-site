shader_type spatial;
render_mode unshaded,cull_back;
global uniform float flight_quality;
uniform int zone=0;
uniform vec3 air_tint=vec3(1.);
uniform vec4 air_veil=vec4(.0);
uniform vec2 air_cover=vec2(.0);
uniform float polar=0.;

uniform sampler2D waves : filter_linear_mipmap,repeat_enable;
uniform sampler2D clouds : source_color,filter_linear,repeat_enable;
uniform sampler2D bed : filter_linear_mipmap,repeat_disable;
uniform sampler2D ridges : filter_linear,repeat_enable;
varying vec3 pos;
void vertex(){
    pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment(){
    vec2 u = pos.xz*.003;
    vec2 n = vec2(texture(waves,u+vec2(TIME*.006,TIME*.002)).r,texture(waves,u.yx*vec2(4.,1.8)-TIME*.004).r)-.5;
    float depth=texture(bed,(pos.xz+vec2(5000.,6000.))/vec2(5000.,12500.)).r*60.-6.;
    if(zone>0) {
        vec2 texcoord=pos.xz*(1./30060.)+.5;
        depth=texture(bed,texcoord).r*127.5-6.;
        depth=mix(depth,112.,smoothstep(15000.,17200.,max(abs(pos.x),abs(pos.z))));
    }
    float shade = texture(waves,u*.08).r-.5;
    if(flight_quality>1.5) {
        n+=vec2(.95,.62)*(texture(waves,pos.xz*vec2(.032,.21)-.013*TIME).r-.5);
    }
    vec3 N = normalize(vec3(n.x*.062,1.,n.y*.082));
    vec3 eye = normalize(CAMERA_POSITION_WORLD-pos);
    vec3 R = reflect(-eye,N);
    float v = clamp(acos(clamp(R.y,0.,1.))*2./PI,0.,.999);
    float a=atan(R.x,-R.z+.00001)/TAU;
    vec3 sky = textureLod(clouds,vec2(.25+a,v),0.).rgb;
    // The highest ridge in each direction is baked at nine points on
    // the lake, interpolated as the viewing position moves along it.
    vec2 ridge=texture(ridges,vec2(a,clamp(.5+pos.z/9000.,.056,.944))).rg;
    float horizon=smoothstep(ridge.r-.060,ridge.r+.070,R.y);
    vec3 mountain=mix(vec3(.095,.175,.185),vec3(.46,.555,.643),ridge.g*.63+R.y*.72);
    vec3 reflection=mix(mountain,sky,zone>0 ? smoothstep(.01,.17,R.y) : horizon);
    float bed_depth=max(0.,depth+n.x*.6+shade*3.);
    vec3 lake=mix(vec3(.16,.535,.495),vec3(.038,.365,.382),smoothstep(.2,12.,bed_depth));
    lake=mix(lake,vec3(.016,.197,.282),smoothstep(8.,49.,bed_depth));
    if(zone==1) lake=mix(vec3(.29,.64,.74),vec3(.047,.16,.28),smoothstep(2.,39.,bed_depth));
    if(zone==2) lake=mix(vec3(.33,.48,.28),vec3(.09,.26,.23),smoothstep(3.,21.,bed_depth));
    if(zone==3) lake=mix(mix(vec3(.31,.91,.79),vec3(.054,.69,.76),smoothstep(.2,19.,bed_depth)),vec3(.01,.18,.39),smoothstep(20.,96.,bed_depth+shade*40.));
    if(zone==4) lake=mix(vec3(.15,.359,.37),vec3(.036,.235,.284),smoothstep(2.,64.,bed_depth));
    lake*=1.+shade*.42+.075*n.y;
    float glint=pow(max(dot(R,vec3(-.875,.429,-.227)),0.),625.);
    float fresnel=1.-clamp(dot(N,eye),0.,1.);
    float silver=.115+.68*fresnel*fresnel*fresnel;
    vec3 water=mix(lake,reflection,silver)+glint*vec3(.92,.785,.58);
    if(flight_quality>.5){
        vec2 wind=vec2(317.*sin(TIME*.01745329),116.*sin(TIME*.03490658));
        vec2 sun_shift=vec2(.65,.17)*max(0.,2600.-pos.y);
        float bank=texture(waves,(pos.xz-wind-sun_shift)*vec2(.000051,.000103)).r;
        water*=mix(vec3(1.),vec3(.69,.75,.81),smoothstep(.42,.72,bank)*(1.-smoothstep(2300.,3850.,pos.y)));
    }
    if(zone==1) {
        float glacier=texture(waves,pos.xz*.00019).r;
        float pack=1.-smoothstep(13.,29.,depth+glacier*13.+shade*24.);
        water=mix(water,vec3(.69,.837,.889)+vec3(.10*shade+glacier*.06),pack);
    }
    // Thin pale ripples on shelves, fading into the shore.
    float line=1.-smoothstep(.02,.60,abs(depth+.90*n.y-.47));
    if(air_cover.x>.0) {
        vec2 droplets=texture(waves,u*8.+TIME*.28).rg;
        water+=vec3(.13,.14,.15)*air_cover.x*smoothstep(.68,.85,droplets.x)*droplets.y;
    }
    ALBEDO=mix(water,vec3(.60,.78,.75),line*clamp(.21+.90*n.x,.0,.53));
    ALBEDO*=air_tint;
    if(polar>.01) {
        float shimmer=.58+.27*n.x+.26*shade;
        float curtain=smoothstep(.04,.31,R.y)*(1.-smoothstep(.38,.73,R.y));
        float north=smoothstep(.05,.81,-R.z)*smoothstep(-5000.,8600.,-pos.z);
        vec3 aurora=mix(vec3(.026,.231,.166),vec3(.094,.065,.217),R.y);
        ALBEDO+=aurora*curtain*polar*shimmer*north;
    }
    if (air_veil.a>.0)
        ALBEDO=mix(ALBEDO,air_veil.rgb,1.-exp(-distance(CAMERA_POSITION_WORLD,pos)*air_veil.a));
}
