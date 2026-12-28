shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
uniform float edge_x=0.;
uniform float clock=0.;
uniform vec2 strength=vec2(0.);
varying vec3 uvw;
varying vec3 relative;
varying float alpha;
void vertex() {
    // One instance per cloud cell or wave front, in world space.
    vec3 anchor=MODEL_MATRIX[3].xyz;
    float id=INSTANCE_CUSTOM.x;
    float layer=INSTANCE_CUSTOM.y;
    float h=UV.y;
    float far_i=layer*420.;
    vec3 p;
    if(id>.5) {
        float z=(UV.x-.5)*41000.;
        float undulation=96.*sin((UV.x-.5)*2.-clock*.32);
        float top=mix(1660.,690.,strength.y);
        float upwind=185.*h;
        p=vec3(edge_x+.21*z-far_i+undulation-upwind,-38.+(1.-h)*top,z);
        uvw=vec3(z*.00051,h,id);
        alpha=clamp(strength.x+strength.y,0.,1.)*(1.-layer*.15);
    }else{
        vec3 delta=CAMERA_POSITION_WORLD-anchor;
        vec2 lateral=normalize(delta.zx*vec2(1.,-1.)+vec2(.0001));
        p=anchor+vec3(lateral.x,0.,lateral.y)*(UV.x-.5)*2420.;
        p.x-=h*228.;
        p.y=mix(anchor.y+20.,-45.,h);
        uvw=vec3(UV.x,h,id);
        alpha=strength.x;
    }
    relative=p-CAMERA_POSITION_WORLD;
    POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
}
void fragment() {
    vec2 p=uvw.xy;
    float flow=clock*.018;
    float haze=texture(grain,p*vec2(.76,.42)+vec2(flow,-flow)).r;
    float streak=texture(grain,vec2(p.x*3.4+.12*p.y+.13*haze,p.y*.19-flow*2.)).g;
    float wall=step(.5,uvw.z);
    float bounds=mix(smoothstep(.0,.3,p.x)*(1.-smoothstep(.62,1.,p.x)),1.,wall);
    float beginning=mix(.0,.07,wall)+wall*(.43*haze+.06*sin(3.2*p.x-clock*.17));
    float body=smoothstep(beginning,beginning+.26,p.y);
    float distance_m=length(relative);
    float distance_fade=smoothstep(80.,1010.,distance_m)*(1.-smoothstep(10200.,18200.,distance_m));
    vec3 tint=mix(vec3(.47,.537,.619),vec3(.685,.47,.288),strength.y);
    ALBEDO=tint*(.8+.28*haze+.10*streak);
    ALPHA=clamp(bounds*body*distance_fade*alpha*(.22+.61*haze+.36*streak)*mix(.53,.87,strength.y),.0,.95);
}
