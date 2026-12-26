shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

// A separate, camera-local backdrop. All colour comes from the in-game panorama.
uniform sampler2D hills : source_color, repeat_enable, filter_linear;
void vertex() {
 POSITION=vec4(VERTEX.xy,-0.999,1.0);
}
void fragment() {
 vec2 uv=SCREEN_UV;
 vec2 p=uv-vec2(.707,.385);
 p.x*=VIEWPORT_SIZE.x/VIEWPORT_SIZE.y;
 vec2 look=vec2(.512,.324)+p*vec2(.15,.295);
 vec3 plate=texture(hills,look).rgb;
 float luma=dot(plate,vec3(.21,.72,.07));
 vec3 base=mix(vec3(.05,.115,.145),vec3(.78,.89,.93),smoothstep(.06,.87,luma));
 base=mix(base,plate,.17);
 float light=exp(-length((p-vec2(-.28,.085))*vec2(.84,1.36))*2.45);
 base+=light*vec3(.55,.28,.05);
 base=mix(base,vec3(.07,.14,.155),.22*smoothstep(.22,.88,length(p)));
 // Fade the valley into the bottom controls, keep a bright rim behind the rotors.
 base=mix(base,vec3(.025,.065,.078),smoothstep(.47,.86,uv.y)*.96);
 base=mix(base,vec3(.039,.095,.105),.54*(1.-smoothstep(.0,.32,uv.y)));
 float edge=smoothstep(.18,.65,uv.x)*(1.-.52*smoothstep(.81,1.23,uv.x));
 base=mix(vec3(.038,.081,.093),base,.06+.94*edge);
 ALBEDO=base;
}
