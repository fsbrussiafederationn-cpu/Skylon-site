shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying vec2 variety;
void vertex() {
    variety=INSTANCE_CUSTOM.xy;
}
void fragment() {
    vec2 p=UV*2.-1.;
    float r=length(p);
    float tooth=sin(p.x*27.+variety.x*2.)*cos(p.y*18.-p.x*7.);
    float d=r+tooth*.059;
    float rim=(1.-smoothstep(.032,.128,abs(d-.405)))*(.61+.32*tooth);
    vec3 coal=mix(vec3(.015,.014,.017),vec3(.18,.15,.13),smoothstep(.39,.82,d));
    ALBEDO=mix(coal,vec3(.73,.71,.64),rim);
    ALPHA=(1.-smoothstep(.43,.92,d))*variety.y;
}
