shader_type spatial;
render_mode cull_back, specular_disabled;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    vec2 lane=abs(mod(p.xz-6.,236.)-118.);
    float axis=min(lane.x,lane.y);
    float along=lane.x<lane.y?p.z:p.x;
    float horizon=1.-smoothstep(600.,2600.,distance(p,CAMERA_POSITION_WORLD));
    float dash=smoothstep(.42,.58,fract(along*.071))*(1.-smoothstep(.19,.62,abs(axis-5.8)));
    float stop=smoothstep(12.,17.,max(lane.x,lane.y));
    vec3 pavement=mix(vec3(.155,.169,.188),vec3(.69,.715,.697),dash*stop*horizon);
    pavement=mix(pavement,vec3(.79,.61,.35),(1.-smoothstep(.17,.61,axis))*stop*horizon);
    pavement=mix(pavement,vec3(.515,.517,.50),smoothstep(10.61,11.31,axis));
    ALBEDO=pavement;
}
