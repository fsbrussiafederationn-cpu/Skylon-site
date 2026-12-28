shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 sun = vec3(.7,.5,.5);
uniform vec3 status_left;
uniform vec3 status_right;
uniform float adapt=0.;
uniform float blacklight=0.0;
uniform vec3 accent=vec3(.27,.98,.79);
varying vec3 object_pos;
varying vec3 shade;
void vertex() {
    object_pos=VERTEX;
    vec3 n=normalize(mat3(MODEL_MATRIX)*NORMAL);
    vec3 local=normalize(mat3(MODELVIEW_MATRIX)*NORMAL);
    vec3 dir=-normalize((MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz);
    float dp=max(0.,dot(n,sun));
    float spec=pow(max(0.,dot(local,dir)),5.);
    float edge=pow(max(0.,1.-abs(dot(local,dir))),3.);
    vec3 lit=vec3(.59,.66,.76)+vec3(.28,.29,.31)*max(0.,n.y)+vec3(.63,.59,.56)*dp;
    vec3 flood=accent*vec3(.44,.48,.54)+vec3(.16,.18,.22)+vec3(.18,.25,.32)*dp;
    float occlusion=.72+.28*clamp((VERTEX.y+.85)*1.6,0.,1.);
    shade=COLOR.rgb*mix(lit,flood,blacklight)*occlusion+vec3(.067,.074,.08)*(edge+.12*spec)*(1.-blacklight*.75);
    if(COLOR.a<.90) shade=COLOR.a<.50?status_left:status_right;
}
void fragment(){
    vec2 grid=floor((object_pos.xy+object_pos.z*vec2(.37,.84))*380.);
    float noise=fract(52.982*fract(dot(grid,vec2(.06711,.005837))));
    ALBEDO=shade*(.94+.23*adapt)*(.94+.12*noise);
}
