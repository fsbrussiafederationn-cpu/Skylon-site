shader_type sky;
render_mode disable_fog;
uniform sampler2D hills : source_color, repeat_enable, filter_linear;
// Match the far edge of the playfield. Reframe the panorama so the
// photographed valley floor never appears above the rendered ground.
void sky(){
 float h=EYEDIR.y;
 vec2 uv=SKY_COORDS;
 uv.y-=.036*(1.-smoothstep(.0,.48,h));
 vec3 plate=texture(hills,uv).rgb;
 float ridge=smoothstep(-.008,.175,h);
 vec3 air=vec3(.69,.777,.827);
 COLOR=mix(air,plate, ridge*(.78+.22*smoothstep(.04,.44,h)));
}
