shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float strength;
uniform float clock;
uniform vec3 tint;
uniform vec2 motion;
uniform sampler2D flecks:filter_linear_mipmap,repeat_enable;
varying vec3 looking;
void vertex(){
    POSITION=vec4(VERTEX.xy,0.,1.);
    looking=(INV_VIEW_MATRIX*vec4(VERTEX.x/PROJECTION_MATRIX[0].x,VERTEX.y/PROJECTION_MATRIX[1].y,-1.,0.)).xyz;
}
void fragment(){
    vec3 ray=normalize(looking);
    vec2 st=(ray.xy*vec2(.65,.39)+ray.z*.23);
    st+=CAMERA_POSITION_WORLD.xy*.00089+CAMERA_POSITION_WORLD.z*.00093;
    float roll=texture(flecks,st*.83+vec2(clock*.013,0.)).r;
    float fur=texture(flecks,st*3.1+motion*clock*.006+roll*.17).r;
    ALBEDO=tint*(.68+.21*roll+.13*fur+ray.y*.1);
    ALPHA=strength*clamp(.65+.4*roll+.21*fur,.0,1.);
}
