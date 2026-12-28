shader_type spatial;
render_mode cull_disabled,depth_draw_never,unshaded;
uniform sampler2D grain : filter_linear,repeat_enable;
varying float phase;
void vertex(){
    phase=float(INSTANCE_ID)*.51;
    mat4 world=mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
    MODELVIEW_MATRIX=VIEW_MATRIX*world;
    VERTEX.xy+=vec2(4.*sin(TIME*.9+phase),11.*sin(TIME*1.35+phase));
}
void fragment(){
    vec2 delta=UV-.5;
    float n=texture(grain,UV*.28+vec2(phase,TIME*.11)).r;
    float body=smoothstep(.0,.24,.25-dot(delta,delta));
    ALBEDO=vec3(.8,.95,.97);
    ALPHA=body*n*.6;
}
