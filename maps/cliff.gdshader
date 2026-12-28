shader_type spatial;
render_mode cull_back, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
    vec2 uv=vec2(dot(local.xz,vec2(.79,.71)),local.y*.48);
    vec3 n=texture(grain,uv*.009).rgb;
    float fine=texture(grain,uv*.047+n.gb*.11).r;
    float streak=texture(grain,uv*vec2(.031,.005)).r;
    ALBEDO=COLOR.rgb*clamp(.24+n.r*.67+fine*.47+streak*.39,.3,1.18);
    ROUGHNESS=.86;
}
