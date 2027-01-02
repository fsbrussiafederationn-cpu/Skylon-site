shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform vec2 running = vec2(1.0);
uniform float intensity = 0.0;

void fragment() {
    float heat = smoothstep(.28,.92,intensity);
    float phase = TIME * TAU * 4. + UV2.y;
    float depth = UV.y;
    vec3 orange = vec3(1.,.37,.095);
    vec3 pale = vec3(1.,.80,.58);
    if(UV2.x < .5){
        float jets = .76+.24*cos(UV.x*TAU*12.);
        float ring = 1.-smoothstep(.0,.24,abs(depth-.70));
        float core = 1.-smoothstep(.05,.96,depth);
        ALBEDO = mix(orange,pale,core*heat*.88);
        ALPHA = intensity*(.38+.59*heat)*(.27+.6*core+.56*ring*jets)*(1.-smoothstep(.88,1.,depth));
    }else{
        float edge = smoothstep(.02,.85,abs(dot(normalize(NORMAL),VIEW)));
        float ripple = sin(phase-45.*depth+sin(UV.x*TAU*3.+phase));
        float alpha = intensity*edge*(1.-smoothstep(.0,.97,depth))*(1.+.055*ripple);
        if(UV2.x < 1.5){
            ALBEDO = mix(orange,vec3(.50,.40,.91),smoothstep(.0,.42,depth));
            ALPHA = alpha*(.08+.14*heat);
        }else{
            float bands = .5+.5*cos(depth*25.-.8);
            ALBEDO = mix(pale,vec3(.57,.74,1.),smoothstep(.0,.57,depth));
            ALPHA = alpha*heat*(.15+.16*bands*bands);
        }
    }
    ALPHA *= UV2.y < 0.0 ? running.x : running.y;
}
