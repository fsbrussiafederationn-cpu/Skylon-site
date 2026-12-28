shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D turbulence : repeat_enable,filter_linear_mipmap;
uniform float clock;
uniform float brightness;
void fragment(){
    vec2 flow=vec2(UV.x*.38,UV.y*.0083-clock*.135);
    float slope=UV2.x;
    float ripple=texture(turbulence,flow).r;
    float foam=texture(turbulence,flow*2.7+vec2(.04*ripple,clock*.063)).g;
    float bank=smoothstep(.64,.99,UV2.y+.17*foam);
    vec3 stream=mix(vec3(.088,.324,.416),vec3(.39,.651,.646),bank*.59+ripple*.56);
    float froth=smoothstep(.56,.91,ripple*.48+foam*.55+.29*slope+.22*bank);
    ALBEDO=mix(stream,vec3(.88,.94,.98),froth*.89+slope*.09)*brightness;
}
