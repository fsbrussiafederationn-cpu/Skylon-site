shader_type spatial;
render_mode fog_disabled, ambient_light_disabled, specular_disabled, cull_back;
global uniform float flight_quality;
uniform int zone=0;
uniform vec3 air_tint=vec3(1.);
uniform vec4 air_veil=vec4(.0);
uniform vec2 air_cover=vec2(.0);
uniform vec3 front=vec3(.0);

uniform sampler2D district : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D biomes : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D flecks : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock : filter_linear_mipmap, repeat_enable;
uniform sampler2D cavity : filter_linear_mipmap, repeat_enable;
uniform sampler2D strata : filter_linear_mipmap, repeat_enable;
uniform sampler2D strata_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff : filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_ao : filter_linear_mipmap, repeat_enable;
uniform vec3 sunlight=vec3(-.875,.429,-.227);
varying vec3 pos;
varying vec3 face;

vec3 triplanar(sampler2D tex,vec3 p,vec3 w) {
    return texture(tex,p.zy).rgb*w.x + texture(tex,p.xz).rgb*w.y + texture(tex,p.xy).rgb*w.z;
}

// Transform the two components of each relief gradient back to world
// coordinates before blending. In these UVs v increases upwards on walls.
vec3 bump(sampler2D tex,vec3 p,vec3 w,vec3 n) {
    vec2 x=texture(tex,p.zy).rg*2.-1.;
    vec2 y=texture(tex,p.xz).rg*2.-1.;
    vec2 z=texture(tex,p.xy).rg*2.-1.;
    vec3 grad=vec3(0.,-x.y,x.x)*w.x + vec3(y.x,0.,-y.y)*w.y + vec3(z.x,-z.y,0.)*w.z;
    return grad-n*dot(grad,n);
}
const vec3 HAZE = vec3(.61,.735,.87);
void vertex(){
    face = MODEL_NORMAL_MATRIX * NORMAL;
    pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec2 mirrored = 15000.0-abs(mod(pos.xz+15000.0,60000.0)-30000.0);
    vec2 uv = (mirrored / 30000.0 + 0.5) * (2000.0/2001.0) + (0.5/2001.0);
    if(zone>0) uv=mirrored*(1./30020.)+.5;
    vec3 surface = texture(biomes,uv).rgb;
    float dist=distance(CAMERA_POSITION_WORLD,pos);
    float distance_out=max(abs(pos.x),abs(pos.z))-15000.;
    float fade=smoothstep(0.,2600.,distance_out);
    vec3 n=dot(face,face)>.001 ? normalize(face) : vec3(0.,1.,0.);
    // A ridge can have a near-horizontal averaged vertex normal above a
    // nearly vertical triangle. Steer that projection back onto the wall.
    vec3 plane=cross(dFdx(pos),dFdy(pos));
    plane*=inversesqrt(max(1.e-15,dot(plane,plane)));
    if(dot(plane,n)<0.)plane=-plane;
    float fold=(1.-smoothstep(.24,.84,abs(plane.y)))*smoothstep(.03,.57,n.y-abs(plane.y));
    n=normalize(mix(n,plane,.83*fold));
    vec3 w=n*n;
    w*=w;
    w/=dot(w,vec3(1.));
    float brush=texture(flecks, pos.zx*.00087).r-.5;
    float stone=smoothstep(430.,1390.,pos.y+brush*420.);
    float grit=texture(flecks, pos.xz*.052).r-.5;
    float facets=0.;
    // Keep the aerial survey for grass, sand and urban ground only.
    // Fade the last traces out entirely on cliffs, including in HD.
    float steep=1.-smoothstep(.70,.977,n.y+brush*.07);
    if(zone==2) {
        float valley=smoothstep(30.,180.,pos.y)*smoothstep(.015,.42,1.-abs(plane.y));
        steep=max(steep,valley*.74);
    }
    if(flight_quality>.5 && steep<.999){
        vec2 strike=mat2(vec2(.804,.595),vec2(-.595,.804))*pos.xz*.00185;
        facets=texture(rock,strike).g-.313;
        if(flight_quality>1.5) facets+=.62*(texture(cavity,pos.zx*.0086).r-.838);
    }
    // Reuse the full relief atlas for smooth lighting outside the original survey.
    float far_snow=smoothstep(1240.,2400.,pos.y+brush*370.+facets*320.);
    vec3 tint=mix(vec3(.21,.265,.245),vec3(.87,.899,.91),far_snow);
    vec3 distant=tint;
    if(zone==2) distant=vec3(.69,.46,.29);
    if(zone==1) distant=vec3(.66,.735,.81);
    if(zone==4) distant=vec3(.255,.298,.26);
    if(zone==3) distant=mix(vec3(.63,.53,.32),vec3(.12,.32,.16),smoothstep(-12.,28.,pos.y));
    if(distance_out>0.) {
        vec3 relief=texture(district,pos.xz/60000.+.5).rgb;
        float value=dot(relief,vec3(.28,.55,.17));
        float illumination=mix(clamp(value*3.1+.36,.28,1.26),.81,smoothstep(14700.,16000.,distance_out));
        vec3 tint_outer=distant*illumination;
        if(zone==0) {
            float treeline=smoothstep(830.,1570.,pos.y+brush*920.);
            vec3 meadow=mix(vec3(.10,.169,.069),vec3(.195,.232,.111),.5+brush);
            vec3 hill=mix(meadow,vec3(.307,.295,.259),treeline);
            float lightness=clamp(value*4.3+.36,.26,1.30);
            tint_outer=mix(hill,vec3(.75,.82,.85),far_snow)*lightness;
        }
        surface=mix(surface,tint_outer,fade*.978);
    }
    float snow=smoothstep(.57,.87,surface.b);
    surface*=clamp(1.+((.60*grit+facets*(.63+.58*stone))*(1.-snow*.4)+brush*.26),.55,1.52);
    if(steep>.001) {
        // World-space metre scales shared by every tile and rock instance.
        // Broad fractures span the cliff, then a smaller layer breaks up repeats.
        vec3 p=pos*(1./258.);
        vec2 warp=vec2(p.x+p.z*.41,p.z-p.y*.66);
        float variation=textureLod(flecks,warp*.32,3.8).r-.5;
        p+=vec3(.125,-.156,.128)*variation;
        p.y+=.062*textureLod(flecks,warp*.58,2.9).r;
        vec3 q=pos*vec3(.0147,.0147,-.0147)+variation*vec3(-.25,.18,-.21);
        vec3 mineral=triplanar(strata,p,w);
        float fissures=0.;
        if(dist<8500.)fissures=(triplanar(cliff,q,w).g-.54)*(1.-smoothstep(4700.,8500.,dist));
        vec3 normal=n;
        float ao=1.;
        float close=1.-smoothstep(1800.,5200.,dist);
        float micro=0.;
        if(flight_quality>.5 && dist<8500.) {
            vec3 grad=bump(strata_n,p,w,n);
            if(dist<5200.) {
                vec3 fine=pos*vec3(-.064,.064,.064)+vec3(.15,.43,.72);
                micro=(triplanar(rock,fine,w).g-.313)*close;
                if(flight_quality>1.5){
                    grad+=bump(cliff_n,q,w,n)*vec3(.62,.62,-.62)*close;
                    ao=mix(1.,triplanar(cliff_ao,q,w).r,close);
                    if(flight_quality>2.5 && dist<1050.)
                        micro+=(triplanar(cliff,pos*.153,w).g-.54)*.6*(1.-smoothstep(340.,1050.,dist));
                }
            }
            normal=normalize(n+grad*2.40*(1.-smoothstep(4700.,8500.,dist)));
        }
        float value=dot(mineral,vec3(.28,.55,.17));
        float vein=clamp(1.+(value-.32)*1.24+variation*.87+micro*1.64+fissures*.59,.28,1.54);
        float warmth=smoothstep(-.19,.24,variation+(mineral.r-mineral.b)*.73-.154);
        vec3 bedrock=mix(vec3(.461,.468,.49),vec3(.72,.64,.542),warmth);
        if(zone==2) bedrock=mix(vec3(.49,.27,.189),vec3(.726,.49,.332),warmth);
        if(zone==1) bedrock=mix(vec3(.342,.405,.48),vec3(.627,.671,.706),warmth);
        if(zone==3) bedrock=mix(vec3(.245,.264,.259),vec3(.50,.46,.388),warmth);
        float frost=zone==1 ? .91 : (zone==0 ? smoothstep(1430.,2370.,pos.y+variation*710.) : 0.);
        float cap=smoothstep(.4,.8,normal.y+variation*.40+micro*.20)*frost;
        float sun=max(0.,dot(normal,sunlight));
        float sky=.45+.50*max(normal.y,0.);
        float indirect=.216+.068*dot(normal,vec3(.38,.75,.53));
        vec3 light=vec3(.55,.65,.82)*sky+vec3(1.,.945,.84)*indirect+vec3(1.05,.858,.628)*sun;
        vec3 wall=mix(bedrock*vein,vec3(.82,.899,.996)*(.74+.29*vein),cap);
        // The large-scale survey contributes shadow only, never sharp details.
        float shelter=1.;
        if(distance_out<2600. && flight_quality>.5) {
            vec3 broad=textureLod(biomes,uv,2.7).rgb;
            float luma=dot(broad,vec3(.25,.55,.2));
            shelter=mix(.72+.42*smoothstep(.13,.74,luma),1.,fade);
        }
        wall*=light*clamp(ao*.76+.33,.50,1.065)*shelter;
        wall=wall/(1.+max(wall-.70,vec3(0.))*.65);
        surface=mix(surface,wall,steep);
    }
    surface*=mix(.28,1.,COLOR.r);
    if(zone==4 && pos.y<31.) {
        // Asphalt and inset park squares, aligned to the city blocks.
        vec2 building=mod(pos.xz+112.,236.)-118.;
        float street=max(abs(building.x),abs(building.y));
        float blocks=1.-smoothstep(3960.,5270.,max(abs(pos.x-5410.),abs(pos.z+2980.)));
        blocks*=smoothstep(-2.,3.,pos.y);
        float lane=smoothstep(98.,104.,street);
        float garden=step(.73,fract(sin(dot(mod(floor((pos.xz+112.)/236.),43.),vec2(23.73,71.29)))*17.19));
        vec3 paving=mix(vec3(.36,.364,.34),vec3(.24,.313,.22),garden);
        float contact=smoothstep(34.,105.,max(abs(building.x-26.),abs(building.y-15.)));
        paving*=.62+.38*contact;
        vec3 avenue=vec3(.178,.18,.195);
        if(flight_quality>1.5 && dist<2850.){
            float divider=smoothstep(116.,117.75,street);
            avenue+=vec3(.25,.219,.16)*divider*(1.-smoothstep(670.,2750.,dist));
        }
        surface=mix(surface,mix(paving,avenue,lane)*(1.+brush*.18+grit*.15),blocks*.87);
    }
    // Slow projected cloud shadows, shared with the water material.
    if(flight_quality>.5){
        vec2 wind=vec2(317.*sin(TIME*.01745329),116.*sin(TIME*.03490658));
        vec2 sun_shift=vec2(.65,.17)*max(0.,2600.-pos.y);
        float bank=texture(flecks,(pos.xz-wind-sun_shift)*vec2(.000051,.000103)).r;
        surface*=mix(vec3(1.),vec3(.69,.75,.81),smoothstep(.42,.72,bank)*(1.-smoothstep(2300.,3850.,pos.y)));
    }
    float fog=1.-exp(-dist*.000046-.127*(1.-exp(-dist*.00047)));
    if (air_cover.y>.0) {
        float mantle=smoothstep(.17,.95,stone+brush*.93+.27);
        surface=mix(surface,vec3(.81,.856,.90)*(.66+surface.g*.39+facets*.1),mantle*air_cover.y);
    }
    if(air_cover.x>.0){
        float boundary=pos.x-.21*pos.z-front.x+brush*151.;
        float rain=air_cover.x-front.y*smoothstep(-580.,290.,boundary);
        surface*=1.-.22*rain;
    }
    vec3 dry=mix(surface,HAZE,fog)*air_tint;
    if(front.z>.0){
        float valley=(1.-smoothstep(8.,389.,pos.y+brush*83.))*front.z;
        dry=mix(dry,vec3(.867,.779,.73),valley*.72*smoothstep(84.,1300.,dist));
    }
    if (air_veil.a>.0) dry=mix(dry,air_veil.rgb,1.-exp(-dist*air_veil.a));
    ALBEDO=dry;
}
// Ground and cliffs are lit in the fragment stage. Only apply the
// moving near shadows from the trees, buildings and aircraft.
void light() {
    DIFFUSE_LIGHT += mix(vec3(.44,.55,.69),vec3(1.),ATTENUATION);
}
