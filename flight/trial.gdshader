shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color;
uniform bool finish = false;

void fragment() {
    float wave = .5 + .5 * cos(TAU * (UV.x * 2.0 - TIME * .55));
    float glow = wave * wave;
    glow *= glow;
    vec3 surface = mix(tint.rgb * .96, vec3(1.), .40 * glow);
    if (finish) {
        float checks = step(.5, fract(UV.x * 40.0));
        surface = mix(surface, vec3(.12,.15,.19), checks * .85);
    }
    vec3 bright_edge = mix(tint.rgb, vec3(1.), .86);
    ALBEDO = UV.y > 1.5 ? surface : (UV.y > .5 ? bright_edge : vec3(.09,.13,.18));
}
