shader_type canvas_item;
render_mode unshaded;
uniform vec3 exposure = vec3(0.0);
void fragment(){
    vec2 p = (UV - vec2(.5)) * vec2(1.64,1.21);
    float edge = smoothstep(.08,.84,dot(p,p));
    float tunnel = exposure.x * (.32 + .65 * edge);
    float red = exposure.y * (.31 + .57 * edge);
    vec3 ink = mix(vec3(.006,.009,.014),vec3(.39,.009,.004),red / max(.001,red+tunnel));
    COLOR = vec4(ink,max(tunnel + red,exposure.z));
}
