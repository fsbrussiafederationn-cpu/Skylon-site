shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
global uniform float flight_quality;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform sampler2D cliff : repeat_enable,filter_linear_mipmap;
uniform sampler2D rock : repeat_enable,filter_linear_mipmap;
uniform sampler2D strata : repeat_enable,filter_linear_mipmap;
uniform int region=0;
uniform vec3 sunlight=vec3(-.875,.429,-.227);
uniform vec3 air_tint=vec3(1.);
uniform vec4 air_veil=vec4(.0);
uniform vec2 air_cover=vec2(.0);
varying highp vec3 land;
varying vec3 normal_world;
void vertex(){
    // Route UVs never reset as the local world is re-centred.
    land=vec3(UV.x,VERTEX.y,-UV.y);
    normal_world=MODEL_NORMAL_MATRIX*NORMAL;
}
float hash_cell(vec2 v){
    vec3 k=fract(vec3(v.xyx)*vec3(.1031,.103,.0973));
    k+=dot(k,k.yzx+33.33);
    return fract((k.x+k.y)*k.z);
}
void fragment(){
    vec2 p=land.xz;
    float dist=length(VERTEX);
    vec3 N=normalize(normal_world);
    float slope=1.-N.y;
    float n=texture(grain,p/3103.).r;
    float f=texture(grain,p.yx/686.).r;
    float grit=texture(grain,p/102.).r;
    // Large-scale glacial striations and smaller faults. Steep walls
    // use a separate projection so the material cannot stretch vertically.
    vec3 signed_w=N*N;
    signed_w*=signed_w;
    vec3 w=signed_w/max(.01,dot(signed_w,vec3(1.)));
    vec3 uvw=land/530.;
    float stone=texture(rock,p*vec2(.00067,.00088)).g;
    float grain_height=texture(strata,uvw.xz).g;
    float veins=grain_height;
    if(flight_quality>.5 && dist<25800.){
        float a=texture(cliff,uvw.zy*vec2(1.,-1.)).g;
        float b=texture(cliff,uvw.xy*vec2(1.,-1.)).g;
        veins=mix(grain_height,dot(w,vec3(a,grain_height,b)),1.-smoothstep(16900.,25800.,dist));
    }
    float broken=(stone-.31)*1.45+(veins-.43)*.74+(n-.5)*.8+(f-.5)*.57;
    float h=land.y+broken*272.;
    float bare=smoothstep(.046,.27,slope+broken*.093);
    float treeline=smoothstep(516.,1450.,h);
    vec3 base=vec3(.24,.347,.203);
    vec3 forest=vec3(.086,.181,.137);
    vec3 ridge=vec3(.467,.434,.397);
    if(region==1){base=vec3(.36,.43,.48);ridge=vec3(.34,.38,.43);forest=vec3(.195,.256,.298);}
    if(region==2){base=vec3(.65,.48,.323);ridge=vec3(.53,.307,.183);forest=vec3(.55,.345,.216);}
    if(region==3){base=vec3(.248,.429,.229);ridge=vec3(.33,.36,.25);forest=vec3(.067,.234,.135);}
    if(region==4){base=vec3(.304,.375,.227);ridge=vec3(.36,.34,.31);}
    float groves=smoothstep(.425,.563,n*.57+f*.42+grit*.14-.044+stone*.066);
    vec3 col=mix(base,forest,groves);
    col*=.59+n*.47+f*.24+grit*.126;
    // Irregular agricultural districts, tree lines and local roads.
    if(region==0 || region==4){
        vec2 parcels=mat2(vec2(.894,.448),vec2(-.448,.894))*p/vec2(330.,206.);
        vec2 cell=floor(parcels/7.);
        float district=hash_cell(cell);
        parcels.y+=floor(parcels.x)*.231;
        vec2 edge=abs(fract(parcels)-.5);
        float farm=hash_cell(floor(parcels));
        vec3 crops=mix(vec3(.179,.282,.15),vec3(.668,.555,.33),farm*farm);
        float border=smoothstep(.466,.499,max(edge.x,edge.y))*(1.-smoothstep(5200.,12500.,dist));
        crops=mix(crops,forest,border*.79);
        float weight=(1.-smoothstep(130.,470.,h))*(1.-bare)*smoothstep(.20,.75,district)*.85;
        col=mix(col,crops*(.74+.37*f),weight);
    }
    col=mix(col,ridge*(clamp(.97+broken*.72,.46,1.53)),max(treeline,bare));
    float snow=region==1?190.:1640.;
    float frost=smoothstep(snow-190.,snow+215.,h+f*145.)*(1.-smoothstep(.12,.48,slope-broken*.18));
    if(region!=0 && region!=1)frost=0.;
    frost=max(frost,air_cover.y*(1.-bare*.72));
    col=mix(col,vec3(.852,.892,.932)*(.89+grit*.17),frost);
    col*=.909+.181*grit;
    float light=dot(N,sunlight);
    float relief=clamp(.08+light*.92+broken*.13,.0,1.0);
    float occlusion=clamp(1.+broken*.19,.68,1.15);
    col*=mix(vec3(.417,.526,.71),vec3(1.38,1.316,1.248),relief)*occlusion;
    if(land.y<7.){
        vec3 water=mix(vec3(.036,.122,.191),vec3(.112,.413,.531),.33*n+.18*f+.34*smoothstep(-1.,7.,land.y));
        if(region==3)water=mix(vec3(.023,.16,.272),vec3(.03,.613,.637),.27*n+.29*f+.35*smoothstep(0.,7.,land.y));
        col=mix(col,water,1.-smoothstep(5.,7.,land.y));
    }else if(region!=1){
        col=mix(vec3(.54,.493,.344),col,smoothstep(7.,18.,land.y));
    }
    float shade=texture(grain,p/14800.).r;
    col*=.79+.24*smoothstep(.28,.65,shade);
    col*=1.-air_cover.x*.18;
    float haze=1.-exp(-.000042*max(0.,dist-1100.));
    vec3 sky=mix(vec3(.528,.657,.796),vec3(.70,.788,.886),smoothstep(9000.,36000.,dist));
    col=mix(col,sky,haze)*air_tint;
    col=mix(col,air_veil.rgb,1.-exp(-dist*air_veil.a));
    ALBEDO=col;
}
