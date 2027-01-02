shader_type spatial;
render_mode cull_disabled;
uniform float settle : hint_range(0.0,1.0) = 0.0;
uniform vec3 downwind;
void vertex() {
    // The lines stay at the harness until the fabric folds behind the pilot.
    float u = smoothstep(0.53, 5.38, VERTEX.y);
    float v = settle * settle;
    float fold = sin(VERTEX.x * 6.0 + VERTEX.z * 2.4);
    vec3 fabric = vec3(VERTEX.x * 0.57, 0.14 + 0.12 * fold + 0.125 * (VERTEX.y - 5.4), VERTEX.z * 0.81);
    vec3 packed = mix(vec3(VERTEX.x * .85, 0.04, VERTEX.z), downwind + fabric, u);
    VERTEX = mix(VERTEX, packed, v) + vec3(0.,-0.8,1.6) * (settle-v) * u;
}
void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = .91;
}
