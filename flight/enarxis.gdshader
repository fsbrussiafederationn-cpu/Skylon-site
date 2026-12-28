shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
varying vec3 local;
void vertex(){local=VERTEX;}
float stripe(float pos,float w,float aa){return 1.-smoothstep(w,w+aa,abs(local.z-pos));}
void fragment(){
    vec3 n=normalize(NORMAL);
    float aa=max(fwidth(local.z),.001);
    float rim=pow(1.-clamp(abs(dot(n,VIEW)),0.,1.),2.);
    float bands=stripe(-1.27,.05,aa)+stripe(-1.105,.013,aa)+stripe(1.05,.034,aa);
    float rings=stripe(-1.45,.015,aa)+stripe(.74,.026,aa)+stripe(.8,.012,aa);
    vec3 enamel=mix(vec3(.067,.162,.102),vec3(.11,.25,.145),smoothstep(-2.,2.,-local.z));
    float angle=atan(local.y,local.x+.00001);
    float mark=abs(fract(angle*0.63662+.5)-.5);
    float arrow=(1.-smoothstep(.115,.139,mark))*stripe(-.52+mark*.95,.023,aa);
    arrow+=(1.-smoothstep(.115,.139,mark))*stripe(-.36+mark*.95,.023,aa);
    vec3 paint=mix(enamel,vec3(.014,.032,.026),smoothstep(.15,.26,length(local.xy)));
    paint=mix(paint,vec3(.12,.17,.15),rings);
    paint=mix(paint,vec3(.76,.49,.15),clamp(bands+arrow,0.,1.));
    float flare=smoothstep(2.04,2.095,local.z);
    ALBEDO=paint;
    EMISSION=paint*.55+vec3(.18,.22,.21)*rim+vec3(1.,.51,.13)*flare;
    METALLIC=.32+bands*.22;
    ROUGHNESS=.38-.08*bands;
}
