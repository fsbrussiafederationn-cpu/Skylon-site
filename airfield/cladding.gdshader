shader_type spatial;
render_mode cull_back;
global uniform float flight_quality;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
varying vec3 surface;
varying vec3 wall;
void vertex() {
    surface = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz - vec3(185.,0.,1380.);
    wall = normalize((MODEL_MATRIX * vec4(NORMAL,0.)).xyz);
}
void fragment() {
    vec3 coated = COLOR.rgb;
    vec2 uv = vec2(abs(wall.x)>.7 ? surface.z : surface.x,abs(wall.y)>.7 ? surface.z : surface.y);
    vec3 patina = texture(grain,uv*vec2(.45,.079)).rgb-.5;
    float groove = abs(fract(uv.x*3.1)-.5);
    float seam = (1.-smoothstep(.028,.065,groove))*(1.-smoothstep(.08,.51,fwidth(uv.x)*3.1));
    float high = smoothstep(.5,1.9,flight_quality);
    float soil = smoothstep(.1,2.7,surface.y+patina.x*.42);
    float section = clamp((abs(surface.z)-24.1)*1.8,0.,1.);
    float skylight = exp(-.125*abs(surface.x));
    float rail = max(0.,1.-abs(surface.y-9.83));
    float window_band = max(0.,1.-abs(surface.y-7.9)*.39);
    float strips = .5+.5*cos((surface.x-4.77)*.716);
    float soft_ao = (.71+.29*soil)*(1.-.33*rail*section);
    float occlusion = .84+.16*strips+.25*skylight;
    float gloss = 0.;
    vec3 lit = vec3(.0);
    if (surface.y>6.8 && surface.y<9.21 && section>.05 && coated.b>coated.r+.13 && coated.b>.52) {
        gloss = 1.;
        float glare = .20+.6*smoothstep(7.,9.,surface.y);
        lit = vec3(.22,.38,.53)*(.35+glare+.26*strips+.38*patina.y);
    }
    lit += coated * vec3(1.,.86,.70) * (skylight*.20+strips*.17*window_band);
    coated *= (1.-seam*.22*section*high) * (1.+.18*patina.r+.11*patina.g) * occlusion;
    if (!OUTPUT_IS_SRGB) {
        coated = pow(coated,vec3(2.2));
        lit = pow(lit,vec3(2.2));
    }
    ALBEDO = coated * soft_ao;
    EMISSION = lit;
    METALLIC = mix(.13,.25,gloss);
    ROUGHNESS = mix(.65+patina.b*.21,.19,gloss);
}
