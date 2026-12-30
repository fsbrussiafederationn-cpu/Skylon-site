shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// One continuous strip of softly overlapping, camera-facing billows.
// Per-instance channels: birth / 16, texture offset, density, plume size.
uniform sampler2D relief : filter_linear_mipmap, repeat_enable;
uniform float age_clock;
uniform vec3 breeze;
uniform bool night;

varying vec4 life;
varying vec2 capsule;

void vertex() {
    float t = mod(age_clock - INSTANCE_CUSTOM.r * 16.0 + 16.0, 16.0);
    float seed = INSTANCE_CUSTOM.g;
    vec3 mid = MODEL_MATRIX[3].xyz;
    vec3 path = MODEL_MATRIX[0].xyz;
    vec3 to_eye = INV_VIEW_MATRIX[3].xyz - mid;
    float distance_to_eye = max(0.01, length(to_eye));
    vec3 view = to_eye / distance_to_eye;
    vec3 normal = cross(path, view);
    vec3 across = dot(normal, normal) > 0.00001 ? normalize(normal) : INV_VIEW_MATRIX[0].xyz;
    vec3 along = cross(view, across);
    float width = INSTANCE_CUSTOM.a * (0.32 + 3.2 * sqrt(t + 0.008) + 1.65 * t);
    width *= mix(0.76, 1.22, seed);
    width += min(5.0, distance_to_eye * 0.0016);
    float phase = dot(mid, vec3(0.124, 0.03, -0.087));
    vec3 swirl = vec3(sin(phase + t), cos(phase * 0.72), sin(phase * 1.6 - t));
    mid += breeze * t + vec3(0.0, 0.54 * t * t, 0.0) + swirl * (t * 0.64);
    vec3 world = mid + path * VERTEX.x + (along * VERTEX.x + across * VERTEX.y) * width * 2.0;
    float span = length(cross(path, view)) / max(0.001, width) * 0.5;
    capsule = vec2(span, width);
    float fade = (1.0 - smoothstep(0.34, 4.35, t)) * smoothstep(0.65, 6.0, distance_to_eye);
    life = vec4(t, seed, INSTANCE_CUSTOM.b * fade, span);
    POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
    if (t >= 4.35 || INSTANCE_CUSTOM.b < 0.001) {
        POSITION = vec4(2.0, 2.0, 2.0, 1.0);
    }
}

void fragment() {
    float t = life.x;
    vec2 p = UV * 2.0 - 1.0;
    float cap = max(0.0, abs(p.x) * (1.0 + capsule.x) - capsule.x);
    vec2 uv = vec2(p.x * (1.0 + min(life.w, 3.0)), p.y);
    vec3 n = texture(relief, uv * 0.14 + vec2(life.y, life.y * 3.7 + t * 0.037)).rgb;
    float detail = texture(relief, uv * 0.46 - vec2(life.y * 0.8, t * 0.033)).r;
    float cloud = mix(n.r, detail, 0.3);
    float edge = length(vec2(cap, p.y)) + (0.52 - cloud) * (0.14 + 0.77 * smoothstep(0.0, 0.8, t));
    float body = 1.0 - smoothstep(0.12, 0.96, edge);
    float light = clamp(0.49 + 0.38 * n.g + 0.28 * cloud - 0.34 * n.b - 0.14 * p.y, 0.0, 1.0);
    vec3 shade = mix(vec3(0.32, 0.38, 0.45), vec3(1.0, 0.985, 0.94), light);
    if (night) {
        shade *= vec3(0.5, 0.64, 0.78);
    }
    float hot = (1.0 - smoothstep(0.0, 0.19, t)) * body;
    ALBEDO = mix(shade, vec3(1.0, 0.65, 0.28), hot * 0.82);
    ALPHA = clamp(life.z * body * (0.45 + 0.76 * cloud) * (1.0 - 0.12 * t), 0.0, 0.94);
}
