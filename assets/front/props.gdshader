shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tint : source_color, filter_linear_mipmap;
varying float shade;
void vertex() {
 vec3 n=normalize(mat3(MODEL_MATRIX)*NORMAL);
 shade=(.75+.1*n.y+.42*max(dot(n,normalize(vec3(-.56,.86,.83))),0.))*(.62+.38*smoothstep(-.02,.35,VERTEX.y));
}
void fragment() {
 ALBEDO=texture(tint,UV).rgb*shade;
}
