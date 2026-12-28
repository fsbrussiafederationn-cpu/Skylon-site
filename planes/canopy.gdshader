shader_type spatial;
render_mode cull_back, specular_schlick_ggx, depth_draw_never;

uniform vec3 glass_tint : source_color = vec3(.24,.43,.55);

uniform vec3 hinge;
uniform bool vintage=false;
uniform float opened=0.;
void vertex() {
    if(vintage){
        VERTEX.yz+=vec2(.074,.455)*smoothstep(.0,1.,opened);
    } else if(VERTEX.z<hinge.z+.31 && VERTEX.y>2.9 && abs(VERTEX.x)<.72) {
        float a=smoothstep(.0,1.,opened)*.76;
        mat2 r=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
        VERTEX.yz=hinge.yz+r*(VERTEX.yz-hinge.yz);
        NORMAL.yz=r*NORMAL.yz;
    }
}

void fragment(){
    vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW,NORMAL);
    float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
    float horizon = 1.-smoothstep(.0,.13,abs(reflected.y-.055));
    float high = smoothstep(-.06,.25,reflected.y);
    // Keep a readable horizon in the transparent hangar preview where no
    // panorama is present. The scene's actual sky contributes specular too.
    vec3 sky = mix(vec3(.045,.07,.092),vec3(.18,.29,.43),high);
    ALBEDO = glass_tint * .6;
    EMISSION = sky * (.35+.50*rim) + vec3(.39,.46,.54)*horizon*(.31+.35*rim);
    ROUGHNESS = .105;
    METALLIC = .38;
    SPECULAR = .71;
    ALPHA = (vintage ? .29 : .4) + .42*rim;
}
