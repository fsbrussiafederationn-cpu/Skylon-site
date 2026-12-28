shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;
varying float fade;
void vertex(){
    vec3 eye = (MODELVIEW_MATRIX * vec4(VERTEX,1.)).xyz;
    fade = 1. - smoothstep(125.,550.,length(eye));
}
void fragment(){
    vec2 p = UV * vec2(41.,10.);
    vec2 grid = vec2(p.x+p.y, p.x-p.y);
    vec2 d = abs(fract(grid)-.5);
    float aa = clamp(fwidth(grid.x),.02,.36);
    float wire = 1. - smoothstep(.032,.032+aa,min(d.x,d.y));
    ALBEDO = vec3(.064,.091,.114);
    ALPHA = fade * (.075 + .69*wire*.05/(.05+aa));
}
