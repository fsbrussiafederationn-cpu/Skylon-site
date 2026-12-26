shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled,world_vertex_coords;
#include "res://assets/pad/ground.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
void vertex(){
 VERTEX.y=ground_y(VERTEX.xz)+.058;
}
void fragment() {
 ALBEDO=vec3(.104,.154,.137);
 vec4 canopy=texture(atlas,UV,.7);
 ALPHA=canopy.a*COLOR.a*clamp(1.37-.58*canopy.g,.69,1.19);
}
