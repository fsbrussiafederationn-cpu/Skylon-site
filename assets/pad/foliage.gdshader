shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying float haze;
varying vec3 tint;
void vertex() {
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float d=distance(CAMERA_POSITION_WORLD,p);
 haze=.15*smoothstep(18.,364.,d);
 // Не даём двум метрам нижнего ствола двигаться вместе с кроной.
 float sway=smoothstep(2.,11.,p.y)*(1.-smoothstep(36.,74.,d));
 float a=sin(dot(MODEL_MATRIX[3].xz,vec2(.325,.853)))*.77;
 VERTEX.xz=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*VERTEX.xz;
 // Различия пород и окраски зависят от места на карте, а не от кадра.
 float crown=smoothstep(1.,10.,p.y);
 tint=mix(vec3(.91,.97,.98),vec3(1.08,1.04,1.11),a*.59+.5)
    *mix(vec3(.83,.9,1.01),vec3(1.13,1.05,1.07),crown);
 VERTEX.x+=.043*sway*sin(TIME*1.72+p.z*.8+p.x*.21);
}
void fragment() {
 vec4 t=texture(atlas,UV);
 if(t.a<.47)discard;
 // На атласе верх хвойного дерева обрезан прямой линией.
 // Сводим силуэт к верхушке, сохраняя рваный контур ветвей.
 if(UV.x<.5 && UV.y<.084 && abs(UV.x-.24)>max(.002,.68*UV.y-.006+.008*t.g))discard;
 vec3 leaves=t.rgb*COLOR.rgb*tint;
 leaves=mix(leaves,vec3(dot(leaves,vec3(.26,.64,.1))),.23);
 ALBEDO=mix(leaves,vec3(.61,.71,.79),haze);
}
