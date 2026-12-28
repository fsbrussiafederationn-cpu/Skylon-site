shader_type spatial;
render_mode cull_back, specular_disabled;
uniform float nocturnal=0.;
global uniform float flight_quality;
varying vec3 world_p;
varying vec3 local_p;
varying vec3 size;
varying vec3 n;

void vertex() {
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    local_p=VERTEX+vec3(.5);
    size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
}

float hash(vec2 p) {
    vec3 v=fract(p.xyx*vec3(.104,.185,.309));
    v+=dot(v,v.zxy+31.7);
    return fract((v.x+v.z)*v.y);
}

void fragment() {
    float tag=COLOR.a;
    vec3 paint=COLOR.rgb;
    vec3 light=vec3(0.);
    float d=distance(world_p,CAMERA_POSITION_WORLD);
    // Warm traced cornices are legible at night without point lights.
    if(tag>.92){
        light=paint*(.28+1.24*nocturnal);
    }else if(tag>.85){
        // Turquoise pools set into terrace decks.
        vec2 st=world_p.xz*.72;
        float ripples=sin(st.x+sin(st.y+TIME))*cos(st.y*2.+TIME*.8);
        paint*=.86+.12*ripples;
        light=paint*(.24+.32*nocturnal);
    }else if(tag>.49){
        bool broken=tag>.784;
        bool hotel=tag<.61;
        vec3 view_dir=normalize(CAMERA_POSITION_WORLD-world_p);
        if(n.y<.3){
            vec2 st=vec2(dot(world_p.xz,vec2(n.z,-n.x)),world_p.y);
            if(tag>.616 && tag<.64)st.x=atan(local_p.x-.5,local_p.z-.5)*size.x*.5;
            vec2 p=st*vec2(hotel?.18:.253,.28);
            vec2 pixel=max(fwidth(p),vec2(.001));
            float fade=smoothstep(.35,1.3,max(pixel.x,pixel.y));
            vec2 fractile=fract(p);
            vec2 frame=smoothstep(.012-pixel,.085+pixel,fractile)*smoothstep(.012-pixel,.09+pixel,1.-fractile);
            float rows=hotel ? smoothstep(.22,.31,fractile.y) : 1.;
            float glass=mix(frame.x*frame.y*rows,hotel?.55:.75,fade);
            float lit=hash(floor(p));
            float sky=clamp(.17+.55*local_p.y+.58*view_dir.y,.0,1.);
            vec3 mirror=mix(vec3(.159,.196,.24),vec3(.71,.831,.87),sky);
            float glint=pow(max(0.,dot(reflect(-view_dir,n),vec3(-.875,.429,-.227))),24.);
            mirror+=vec3(.96,.72,.44)*glint;
            mirror*=vec3(.86,.87,.94)+.32*(paint-.32);
            mirror*=.75+.39*mix(lit,.54,fade);
            paint=mix(paint,mirror,glass*(broken?.41:.94));
            paint*=.52+.48*smoothstep(-5.,95.,world_p.y);
            if(broken){
                paint*=.86+.27*lit;
                paint*=.84+.25*abs(fract(st.y*.028+st.x*.002)-.5);
            }else{
                float rooms=mix(smoothstep(.62,.68,lit),.265,fade);
                light=mix(vec3(.34,.75,.98),vec3(1.,.699,.39),step(.81,lit))*glass*rooms*nocturnal;
                if(tag>.70){
                    float strip=smoothstep(.455,.492,abs(local_p.x-.5))*smoothstep(.44,.492,abs(local_p.z-.5));
                    vec3 neon=tag>.746?vec3(.19,.91,1.):vec3(1.,.17,.48);
                    light+=neon*strip*(nocturnal+.14);
                }
            }
        }else if(n.y>.5){
            vec2 edge=min(local_p.xz,1.-local_p.xz)*size.xz;
            float lip=min(edge.x,edge.y);
            paint*=mix(1.16,.71,smoothstep(.4,2.,lip));
            if(broken)paint*=.43;
            if(flight_quality>.5 && d<3500.){
                vec2 grids=fract(world_p.xz*.12);
                paint*=.91+.09*smoothstep(.0,.08,min(grids.x,grids.y));
            }
        }
    }else if(tag>.34 && n.y>.55){
        // Contact shadow in the paved setback around each building.
        float edge=max(abs(local_p.x-.5),abs(local_p.z-.5));
        paint*=.69+.38*smoothstep(.21,.5,edge);
    }
    ALBEDO=paint;
    EMISSION=light;
}
