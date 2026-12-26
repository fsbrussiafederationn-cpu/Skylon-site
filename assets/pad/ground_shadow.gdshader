shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;
#include "res://assets/pad/ground.gdshaderinc"
void vertex(){
 VERTEX.y = ground_y(VERTEX.xz)+.05;
}
void fragment(){
 ALBEDO=vec3(.055,.078,.073);
 ALPHA=COLOR.a;
}
