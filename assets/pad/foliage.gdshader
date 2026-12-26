shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform bool woodland=false;
varying float haze;
varying vec3 tint;
void vertex() {
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float d=distance(CAMERA_POSITION_WORLD,p);
 haze=.15*smoothstep(18.,364.,d);
 vec2 base=MODEL_MATRIX[3].xz;
 float h=VERTEX.y;
 float sway=smoothstep(1.7,10.,h)*(1.-smoothstep(41.,78.,d));
 float a=sin(dot(base,vec2(.325,.853)));
 float b=cos(dot(base,vec2(1.17,.668)));
 float rot=a*1.63;
 // Одинаковое вращение для коры, скелета ветвей и кроны.
 vec2 radial=mat2(vec2(cos(rot),sin(rot)),vec2(-sin(rot),cos(rot)))*VERTEX.xz;
 float crown=smoothstep(1.,9.,h);
 vec2 tilt=mat2(vec2(cos(rot),sin(rot)),vec2(-sin(rot),cos(rot)))*NORMAL.xz;
 vec3 across=normalize(mat3(MODEL_MATRIX)*vec3(tilt.x,NORMAL.y,tilt.y));
 vec3 eye=normalize(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz-vec3(0.,6.1,0.));
 // Уводим вглубь кроны плоскости, развёрнутые ребром к камере.
 float edge=smoothstep(.04,.44,abs(dot(eye,across)));
 radial*=mix(1.,.46+.54*edge,smoothstep(.92,1.66,length(radial)));
 float spread=1.+(.14*b-.12*a*crown)*smoothstep(.15,1.2,length(radial));
 VERTEX.xz=radial*spread+vec2(a,b)*h*.052;
 VERTEX.x+=.056*sway*sin(TIME*1.72+p.z*.8+p.x*.21);
 // Локальные высоты не меняются при подъёме на холм.
 float sun=clamp(dot(radial,vec2(-.04,.061)),-.12,.14);
 tint=mix(vec3(.86,.95,1.04),vec3(1.15,1.06,1.),b*.5+.5)
    *mix(vec3(.79,.86,1.),vec3(1.10,1.07,1.06),crown)*(1.+sun);
}
void fragment() {
 vec4 t=texture(atlas,UV,-.78);
 if(t.a<.45)discard;
 if(!woodland && UV.x<.5 && UV.y<.084 && abs(UV.x-.24)>max(.002,.68*UV.y-.006+.008*t.g))discard;
 vec3 leaves=t.rgb*COLOR.rgb*tint;
 if(woodland && UV.y<.5 && UV.x<.5)leaves*=vec3(.92,.86,.83);
 leaves=mix(leaves,vec3(dot(leaves,vec3(.26,.64,.1))),woodland?.20:.23);
 ALBEDO=mix(leaves,vec3(.61,.71,.79),haze);
}
