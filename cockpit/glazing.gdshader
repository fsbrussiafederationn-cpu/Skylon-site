shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, blend_mix;
uniform vec3 tint=vec3(.65,.82,.96);
uniform float night=0.;
uniform float stress=0.;
uniform vec3 sun;
uniform int tier;
uniform vec4 weather; // rain, frost, motion phase, relative airspeed
uniform float visor=0.;
uniform float open_amount=0.;
varying vec3 local_dir;
varying vec3 dir;
void vertex() {
    local_dir=VERTEX;
    dir=mat3(MODEL_MATRIX)*VERTEX;
}
void fragment(){
    float rim=1.-abs(dot(normalize(VIEW),NORMAL));
    float glare=pow(max(dot(normalize(dir),sun),0.),15.);
    float bloom=pow(glare,4.);
    float radial=length(SCREEN_UV-.5)*1.43;
    vec3 rgb=mix(tint,vec3(1.,.86,.68),glare);
    float density=.021+.082*rim+.061*glare+.095*bloom;
    if(tier>0){
        vec2 p=UV*vec2(4.,2.);
        float arc=length(p-vec2(2.,.09));
        float marks=pow(max(0.,cos(arc*176.)),14.);
        marks*=pow(max(0.,cos(p.x*11.+arc*28.)),4.);
        density+=marks*(.038+.13*glare);
        float glint=1.-smoothstep(.0,.018,abs(arc-.78));
        density+=glint*(.08+.07*glare);
        float ghost=1.-smoothstep(.0,.06,abs(p.x-1.6));
        ghost*=1.-smoothstep(.0,.02,abs(p.y-.52));
        density+=ghost*.042;
    }
    if(tier>=2 && weather.x+weather.y>0.001){
        // Generated on the canopy UVs so the film stays put under free look.
        vec2 cell=UV*vec2(98.,49.);
        float seed=fract(52.982*fract(dot(floor(cell),vec2(.06711,.005837))));
        vec2 d=fract(cell)-.5;
        float age=fract(seed*17.+weather.z);
        d.x+=.51*(seed-.5);
        d.y+=(age-.5)*(.35+weather.w*.42);
        d.y*=1.-.56*weather.w;
        float radius=length(d);
        float f=1.-smoothstep(.069,.10,radius);
        float edge=smoothstep(.04,.08,radius);
        float life=smoothstep(.0,.25,age)*(1.-smoothstep(.53,1.,age));
        density+=weather.x*(.10+.23*edge)*f*life;
        float frost=smoothstep(.79,1.22,radial+seed*.29);
        density+=weather.y*frost*.37;
    }
    density*=1.-open_amount;
    vec3 n=normalize(local_dir);
    float edge=mix(.92,.066,visor);
    float mask=smoothstep(edge-.003,edge+.003,n.y)*(1.-smoothstep(.501,.509,abs(n.x)))*step(.45,-n.z);
    density+=mask*(.46+.33*(1.-smoothstep(.003,.012,abs(n.y-edge))));
    rgb=mix(rgb,vec3(.039,.066,.081),mask);
    float g=stress*smoothstep(.04,1.05,radial);
    ALBEDO=mix(rgb,vec3(.003,.005,.009),clamp(g*6.,0.,1.));
    ALPHA=clamp(density*(1.-night*.63)+.91*g,0.,.94);
}
