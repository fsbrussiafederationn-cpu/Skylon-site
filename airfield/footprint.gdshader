shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// A single bounded quad per stand, independent of cascaded shadows.
void fragment() {
    vec2 p = (UV - vec2(.5)) * vec2(20.,26.);
    float x = abs(p.x);
    float body = length((p - vec2(.0,.3)) * vec2(.45,.088));
    float wing = max(x*.133,abs(p.y - .54*x + .45)*.34);
    float tail = max(x*.22,abs(p.y - 7. + .1*x)*.52);
    float shape = min(min(body,wing),tail);
    float feet = min(length(vec2(x-1.55,p.y-2.1)),length(p+vec2(.0,3.68)));
    ALBEDO = vec3(.016,.024,.044);
    ALPHA = .44*(1.-smoothstep(.39,1.2,shape))+.38*(1.-smoothstep(.1,.76,feet));
}
