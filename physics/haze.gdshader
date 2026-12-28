shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
varying vec4 tint;

void vertex(){
    // One instanced quad per puff. No screen read, no full-screen pass.
    vec3 center = MODEL_MATRIX[3].xyz;
    vec2 spread = vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
    vec3 pos = center + INV_VIEW_MATRIX[0].xyz * VERTEX.x * spread.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y * spread.y;
    POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos,1.);
    tint = INSTANCE_CUSTOM;
}

void fragment(){
    vec2 p = UV*2.-1.;
    float d = dot(p,p);
    float edge = 1.-smoothstep(.06,.98,d);
    float soft = .8+.10*sin(p.x*11.+p.y*6.)+.06*sin(p.y*18.-p.x*4.);
    ALBEDO = tint.rgb;
    ALPHA = soft * edge*edge * tint.a;
}
