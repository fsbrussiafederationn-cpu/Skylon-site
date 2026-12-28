shader_type canvas_item;
render_mode unshaded;
uniform sampler2D capture : hint_screen_texture, filter_linear, repeat_disable;
uniform int effect = 0;
uniform float ev = 0.0;
void fragment(){
    vec3 rgb = textureLod(capture, SCREEN_UV, 0.0).rgb * exp2(ev);
    float v = dot(rgb,vec3(.2126,.7152,.0722));
    if(effect==1) rgb = vec3(smoothstep(.04,.94,v));
    if(effect==2) rgb = mix(vec3(v),rgb,0.64)*vec3(1.13,1.02,.86)+vec3(.026,.01,.0);
    if(effect==3) rgb = mix(vec3(v),rgb,1.18)*vec3(.89,1.04,1.14)+vec3(.0,.017,.024);
    if(effect==4) rgb = mix(vec3(.01,.05,.12),vec3(1.0,.76,.38),smoothstep(.15,.83,v));
    COLOR = vec4(rgb,1.0);
}
