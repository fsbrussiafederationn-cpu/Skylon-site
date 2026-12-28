shader_type spatial;
render_mode cull_back, specular_disabled;
uniform sampler2D gravel : filter_linear_mipmap,repeat_enable;
varying vec3 world;
// The pavement shares one continuous world projection and precisely meets
// the runway at y=.12. Paint the markings here to avoid depth fighting.
void vertex(){ world=VERTEX; }
float line(float d,float w,float aa){return 1.-smoothstep(w,w+aa,abs(d));}
void fragment(){
    vec2 p=world.xz;
    float aa=clamp(length(fwidth(p))*.57,.012,1.3);
    vec2 tile=mod(p+7.5,15.)-7.5;
    float cut=1.-smoothstep(.0,.04+aa,min(7.5-abs(tile.x),7.5-abs(tile.y)));
    float dust=texture(gravel,.095*p).g;
    float blend=texture(gravel,.0037*p).g;
    float mottling=texture(gravel,.033*floor(p/15.)).g;
    vec3 surface=COLOR.rgb*(.54+.48*dust+.31*blend+.22*mottling-.20*cut);
    float lane=0.;
    float edge=0.;
    float wheel=0.;
    vec3 gold=vec3(.99,.74,.19);
    vec3 white=vec3(.91,.935,.91);
    if(p.x<0.){
        float link=min(min(abs(abs(p.y)-1380.),abs(p.y+940.)),min(abs(p.y+230.),abs(p.y-640.)));
        float d=min(abs(p.x+165.),p.x> -165. ? link:900.);
        lane=line(d,.19,aa);
        edge=line(d-16.,.23,aa);
        wheel=1.-smoothstep(.25,2.4,abs(d-3.));
        if(p.x< -165. && p.x> -301. && p.y> -778. && p.y<24.){
            float bay=mod(p.y+778.,133.)-66.5;
            lane=max(lane,line(bay,.24,aa));
            edge=max(edge,line(abs(bay)-58.,.20,aa));
            if(p.x< -265.)edge=max(edge,line(abs(p.x+287.)-3.,.24,aa));
        }
    }else{
        float d=min(abs(p.x-474.),p.y< -688. ? abs(p.x-230.) : 999.);
        if(p.y< -688.)d=min(d,abs(p.y+1316.));
        if(p.y>958. && p.x<474.)d=min(d,abs(p.y-1003.));
        lane=line(d,.20,aa);
        wheel=1.-smoothstep(.35,2.2,abs(d-3.));
        edge=line(d-17.,.19,aa);
        if(p.x>230. && p.x<344. && p.y< -712. && p.y> -1262.)
            lane=max(lane,line(mod(p.y+1262.,110.)-55.,.21,aa));
        if(p.x>474. && p.y>785. && p.y<1065.){
            vec2 h=vec2(p.x-520.,mod(p.y-785.,70.)-35.);
            float r=length(h);
            surface=mix(surface,vec3(.148,.235,.262)*(.87+dust*.27),1.-smoothstep(25.,25.+aa,r));
            edge=max(edge,line(r-24.,.39,aa));
            lane=max(lane,line(r-17.5,1.10,aa));
            float crossbar=max(abs(h.y)-1.5,abs(h.x)-7.);
            float vertical=max(abs(abs(h.x)-6.)-1.6,abs(h.y)-9.);
            edge=max(edge,1.-smoothstep(.0,aa,min(vertical,crossbar)));
            if(h.x< -25.)lane=max(lane,line(h.y,.24,aa));
        }
    }
    float strength=1.-smoothstep(.23,1.3,aa);
    surface*=1.-wheel*.19;
    surface=mix(surface,gold,lane*(.30+strength*.7));
    surface=mix(surface,white,edge*(.25+strength*.75));
    ALBEDO=surface;
    ROUGHNESS=.96;
}
