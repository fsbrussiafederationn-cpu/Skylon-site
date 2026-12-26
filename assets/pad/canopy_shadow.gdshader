shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
 ALBEDO=vec3(.104,.154,.137);
 vec4 canopy=texture(atlas,UV,.7);
 ALPHA=canopy.a*COLOR.a*clamp(1.20-.79*canopy.g,.58,1.);
}
