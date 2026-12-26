shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
 ALBEDO=vec3(.038,.062,.051);
 ALPHA=texture(atlas,UV,1.3).a*COLOR.a;
}
