shader_type spatial;
render_mode cull_disabled;
varying vec3 wall;
varying vec3 tint;
varying float facade;
void vertex(){
    vec3 sz=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
    wall=VERTEX*sz;
    tint=COLOR.rgb;
    facade=1.-abs(NORMAL.y);
}
void fragment(){
    vec3 col=tint;
    if(facade>.5){
        vec2 uv=vec2(wall.x+wall.z,wall.y);
        vec2 cell=fract(uv/vec2(5.,4.));
        float w=step(.16,cell.x)*step(.26,cell.y)*step(cell.y,.80);
        col=mix(col,vec3(.135,.22,.29),w*.75);
        EMISSION=.16*w*step(.85,fract(sin(dot(floor(uv/vec2(5.,4.)),vec2(38.,12.)))*848.))*vec3(1.,.61,.26);
    }
    ALBEDO=col;
    ROUGHNESS=.68;
}
