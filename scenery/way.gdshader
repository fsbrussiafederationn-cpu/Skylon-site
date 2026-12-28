shader_type spatial;
render_mode cull_disabled,unshaded;
uniform vec3 tint;
uniform float lamps;
void fragment(){
    vec3 col=COLOR.rgb;
    if (UV.y>=0.) {
        float x=abs(UV.x);
        if (UV.y>12000.) {
            // fasteners and striped sleepers, pair of burnished rails
            col=mix(vec3(.24,.23,.21),vec3(.11,.105,.1),step(.46,fract(UV.y*.76)));
            col=mix(col,vec3(.54,.55,.57),1.-smoothstep(.028,.052,abs(x-.17)));
            col=mix(col,vec3(.5,.46,.39),smoothstep(.64,.99,x));
        } else {
            // Two carriageways with painted outer edges and dashed dividers.
            col=vec3(.19,.205,.226);
            float paint=1.-smoothstep(.011,.026,abs(x-.889));
            paint+=step(.55,fract(UV.y*.079))*(1.-smoothstep(.009,.021,abs(x-.5)));
            col+=vec3(.5,.51,.51)*paint;
            col=mix(col,vec3(.66,.59,.36),1.-smoothstep(.054,.084,x));
        }
    }
    ALBEDO=col*tint+col*(1.-COLOR.a)*lamps*1.14;
}
