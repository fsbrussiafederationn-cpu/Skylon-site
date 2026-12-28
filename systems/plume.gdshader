shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D billow : filter_linear_mipmap,repeat_enable;
uniform sampler2D relief : filter_linear_mipmap,repeat_enable;
uniform float plume_time=0.;
varying vec4 tint;
void vertex(){
    tint=INSTANCE_CUSTOM;
    vec4 center=MODELVIEW_MATRIX*vec4(0.,0.,0.,1.);
    float sx=length(MODEL_MATRIX[0].xyz);
    float sy=length(MODEL_MATRIX[1].xyz);
    MODELVIEW_MATRIX=mat4(vec4(sx,0.,0.,0.),vec4(0.,sy,0.,0.),vec4(0.,0.,1.,0.),center);
}
void fragment(){
    vec2 p=UV*2.-1.;
    float d=length(p);
    if(tint.z>.85){
        ALBEDO=mix(vec3(1.,.51,.13),vec3(1.,.99,.86),1.-smoothstep(.06,.68,d));
        ALPHA=tint.w*(1.-smoothstep(.03,1.,d))*(1.-d*.65);
    }else if(tint.z>.8){
        // Convected density, precomputed directional shading and a second
        // smaller octave. Low-frequency motion stays coherent between lobes.
        float phase=plume_time*.045+tint.y;
        vec2 uv=UV-.5;
        vec2 curl=vec2(uv.y,-uv.x)*(.34-uv.y*.75);
        vec2 flow=vec2(tint.y,phase)+uv*.37;
        vec3 layer=texture(relief,flow+curl*.14).rgb;
        vec3 fold=texture(relief,uv*.78+flow*.71+curl*.23+vec2(.057*layer.x,.036*plume_time)).rgb;
        vec3 s=layer*.64+fold*.36;
        float fine=texture(billow,uv*1.35+flow*1.37+fold.rb*.12).r-.5;
        float shape=d+(s.r-.47)*.92+fine*.24;
        float rim=smoothstep(.33,.9,shape);
        float cover=(1.-smoothstep(.68,.996,shape))*(1.-smoothstep(.67,.94,s.r)*.26);
        float sun=clamp(s.g*.51+.22-uv.y*.77-uv.x*.39-s.b*.56+fine*.18,0.,1.);
        float high=smoothstep(.0,.034,tint.z-.81);
        vec3 shade=mix(vec3(.032,.030,.031),vec3(.12,.119,.125),high);
        vec3 edge=mix(vec3(.202,.19,.175),vec3(.39,.386,.385),high);
        vec3 color=mix(shade,edge,sun*sun);
        color+=vec3(.082,.069,.056)*rim*sun;
        float reflected=tint.x*(.72+uv.y+fine*.48)*(.34+.93*s.r);
        ALBEDO=color+vec3(.96,.27,.055)*reflected;
        ALPHA=cover*tint.w;
    }else{
        vec2 shift=vec2(tint.y,.033*plume_time+.53*tint.y);
        float n=texture(billow,UV*.53+shift).r;
        float whorl=texture(billow,UV*.94+vec2(-n*.15,.1*plume_time)+shift.yx).r;
        float curls=texture(billow,UV*1.97+shift*1.33+vec2(.13*whorl,.073*n)).r;
        float density=n*.55+whorl*.31+curls*.14;
        float edge=d+(density-.48)*.84;
        float a=1.-smoothstep(.5,.91,edge);
        float light=clamp(.65-UV.y*.5+whorl*.64-n*.6,0.,1.);
        vec3 coal=mix(vec3(.048,.043,.039),vec3(.36,.34,.32),light);
        vec3 dust=mix(vec3(.30,.245,.18),vec3(.72,.655,.53),light);
        coal=mix(coal,dust,tint.z);
        float heat=tint.x+(.50-density)*2.1-d*.39+(.48-curls)*.21;
        vec3 flame=mix(vec3(.44,.07,.008),vec3(1.,.32,.014),smoothstep(.12,.58,heat));
        flame=mix(flame,vec3(1.,.84,.28),smoothstep(.55,.9,heat));
        flame=mix(flame,vec3(1.,.992,.82),smoothstep(.86,1.14,heat));
        ALBEDO=mix(coal,flame,smoothstep(.03,.31,heat)*smoothstep(.0,.22,tint.x));
        ALPHA=a*tint.w;
    }
}
