shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying float haze;
void vertex() {
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float d=distance(CAMERA_POSITION_WORLD,p);
 haze=0.16*smoothstep(30.,440.,d);
 // Не даём двум метрам нижнего ствола двигаться вместе с кроной.
 float sway=smoothstep(2.,11.,p.y)*(1.-smoothstep(36.,74.,d));
 float a=sin(dot(MODEL_MATRIX[3].xz,vec2(.325,.853)))*.77;
 VERTEX.xz=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*VERTEX.xz;
 VERTEX.x+=.043*sway*sin(TIME*1.72+p.z*.8+p.x*.21);
}
void fragment() {
 vec4 t=texture(atlas,UV);
 if(t.a<.47)discard;
 ALBEDO=mix(t.rgb*COLOR.rgb,vec3(.69,.75,.77),haze);
}
