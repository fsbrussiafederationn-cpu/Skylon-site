shader_type sky;
render_mode disable_fog;

uniform sampler2D summit : source_color, filter_linear, repeat_enable;
const vec3 SUN = vec3(-.874432,.429103,-.226359);

// Render twilight from the sky direction to keep the horizon level during rolls.
uniform vec4 phases; // Dawn, sunset, night, overcast
uniform vec3 horizon;
uniform float charge;
uniform float fog_bank;
float hash(vec2 p) {
    vec3 n=fract(p.xyx*vec3(.1031,.1030,.0973));
    n+=dot(n,n.yzx+33.33);
    return fract((n.x+n.y)*n.z);
}
void sky() {
    // Match the source panorama's 52 degree sun to the light and baked
    // mountain relief (25.4 degrees), keeping a level horizon around the valley.
    vec3 d = normalize(EYEDIR);
    float u = .25 + atan(d.x,-d.z+.000001) / TAU;
    float t = acos(clamp(d.y,0.,1.)) * (2./PI);
    float side = dot(d.xz,vec2(-.96809,-.25061)) * inversesqrt(max(.002,dot(d.xz,d.xz)));
    float solar_band = smoothstep(.23,.99,side);
    float optical = smoothstep(0.,.718,t) - smoothstep(.718,1.,t);
    float v = t-optical*(.301*solar_band+.082*(1.-solar_band));
    vec3 photo = textureLod(summit, vec2(u,clamp(v,.001,.999)), 0.).rgb;
    // Richer upper sky and a warm, softly scattered aureole.
    vec3 c = (photo-vec3(.69,.75,.80))*vec3(1.16,1.14,1.10)+vec3(.644,.718,.806);
    float sun = max(0.,1.-dot(d,SUN));
    c += vec3(.12,.059,.011)/(1.+sun*16.);
    c += vec3(.107,.064,.03)/(1.+sun*500.);
    c += vec3(.026,.017,0.)*smoothstep(.77,1.,photo.r);
    vec3 haze = mix(vec3(.734,.815,.873),vec3(.899,.844,.77),solar_band*.71);
    c = mix(haze,c,smoothstep(-.012,.22,d.y));
    // The below-horizon half is only visible in reflections. Give the
    // canopy a darker ground reference instead of repeating a bright horizon.
    c = mix(c,vec3(.19,.254,.283),smoothstep(.06,.68,-d.y));
    float height=clamp(d.y,.0,1.);
    float clouds=clamp((photo.r-.31)*1.58,.0,1.)*smoothstep(.0,.032,sun);
    float edge=exp(-height*4.3);
    vec3 base=c;
    float twilight=phases.x+phases.y;
    if (twilight>.0) {
        float dusk=phases.y/max(.0001,twilight);
        float solar=clamp(mix(-side,side,dusk),.0,1.);
        vec3 gold=mix(vec3(1.,.794,.554),vec3(1.,.484,.224),dusk);
        vec3 upper=mix(vec3(.157,.306,.53),vec3(.11,.136,.273),dusk);
        vec3 lit=mix(upper,mix(vec3(.763,.55,.555),gold,solar),edge);
        lit+=mix(vec3(.25,.264,.316),gold*.43,smoothstep(.04,.41,edge))*clouds;
        vec3 dir=mix(vec3(.966,.124,.234),vec3(-.962,.121,-.24),dusk);
        float delta=max(.0,1.-dot(normalize(dir),d));
        lit+=gold*(.367/(1.+31.*delta)+.363/(1.+212.*delta));
        lit+=vec3(.94,.9,.763)*(1.-smoothstep(.00017,.00024,delta));
        c=c*(1.-twilight)+lit*twilight;
    }
    if (phases.z>.0) {
        vec3 deep=mix(vec3(.014,.028,.093),vec3(.126,.201,.30),edge)+clouds*vec3(.053,.081,.099);
        vec2 st=d.xz*(119./(max(.0,d.y)+.72));
        float r=hash(floor(st));
        float star=1.-smoothstep(.02,.15,length(fract(st)-.5));
        float points=star*smoothstep(.959,1.,r)*(1.-clouds)*smoothstep(.04,.51,d.y);
        float moon=max(.0,1.-dot(normalize(vec3(.44,.55,-.77)),d));
        deep+=vec3(.79,.90,1.)*(points+.21/(1.+55.*moon)+.24/(1.+763.*moon));
        // Crescent-tinted disc, softly mottled maria and subdued galactic dust.
        vec3 axis=normalize(vec3(.44,.55,-.77));
        vec3 east=normalize(cross(axis,vec3(0.,1.,0.)));
        vec2 uv=vec2(dot(east,d),dot(cross(east,axis),d))/.028;
        float crater=textureLod(summit,uv*.32+vec2(.12,.25),0.).r;
        float gradient=clamp(.65+.45*uv.x,0.,1.);
        deep+=vec3(.84,.9,1.)*(.46+.47*crater+.18*gradient)*(1.-smoothstep(.00035,.00042,moon));
        float lane=abs(dot(d,normalize(vec3(.35,.15,-1.)))+.062*(clouds-.5));
        float dust=textureLod(summit,st*.007,0.).r;
        deep+=vec3(.101,.123,.184)*exp(-9.*lane)*smoothstep(.05,.4,d.y)*(1.-clouds)*dust;
        deep+=points*max(.0,.996-r)*6.*vec3(.96,.43,.13);
        c+=phases.z*(deep-base);
    }
    if (phases.w>.0) {
        vec2 f=d.xz/(height+.16);
        float a=textureLod(summit,vec2(f.x*.16+.3,clamp(f.y*.124+.56,.0,.969)),0.).r;
        vec3 layer=horizon*(.5+.27*a+.31*clouds+.135*edge);
        layer+=vec3(.177,.19,.238)*charge*(.48+a);
        c=mix(c,layer,phases.w);
    }
    c=mix(c,horizon,fog_bank*(1.-smoothstep(.012,.65,height)));
    COLOR = max(c,vec3(.0));
}
