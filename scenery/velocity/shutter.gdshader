shader_type canvas_item;
render_mode unshaded;
uniform vec4 flow;
uniform vec4 down;
void fragment(){
    vec2 p=UV-.5;
    float ground=smoothstep(-.05,.44,dot(2.*p,down.xy)+down.z);
    float strength=smoothstep(.18,.526,length(p))*flow.w*(.42+ground*(.29+.29*down.w));
    if(strength>.032){
        vec2 shift=(p*flow.z+flow.xy)*(.024*strength);
        vec2 half_texel=TEXTURE_PIXEL_SIZE*.5;
        vec4 a=texture(TEXTURE,clamp(UV-shift,half_texel,1.-half_texel));
        vec4 b=texture(TEXTURE,clamp(UV+shift,half_texel,1.-half_texel));
        // Preserve fine aircraft detail in the centre and the entire HUD.
        vec3 streak=(a.rgb+b.rgb)*.5;
        COLOR.rgb=mix(COLOR.rgb,streak,.61*smoothstep(.025,.50,strength));
        COLOR.rgb*=1.-.078*strength;
    }
}
