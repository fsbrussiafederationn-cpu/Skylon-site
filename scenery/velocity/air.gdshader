shader_type canvas_item;
render_mode unshaded,blend_mix;
uniform vec4 flow;
uniform float phase;
uniform vec2 dimensions;
void vertex(){
    vec2 dir=COLOR.rg-.5;
    float seed=COLOR.b;
    float size=COLOR.a;
    float age=fract(phase*(.75+floor(seed*13.)/32.)+size*5.);
    vec2 p=dir*(.57+.27*size);
    vec2 shift=p*flow.z+flow.xy;
    vec2 tangent=shift*dimensions;
    vec2 ortho=vec2(-tangent.y,tangent.x)/max(.001,length(tangent));
    float stretch=(.055+size*.25)*(.34+flow.w);
    float drift=(age-.22)*(.57+.46*age);
    vec2 pos=.5+p+shift*(drift+(UV.x-.5)*stretch);
    VERTEX=pos*dimensions+ortho*(UV.y-.5)*(1.3+seed*3.)*max(.95,dimensions.y/730.);
    float exposure=smoothstep(.0,.32,age)*(1.-smoothstep(.66,1.,age));
    float rim=smoothstep(.44,.67,max(abs(pos.x-.5),abs(pos.y-.5))*2.);
    COLOR=vec4(.84,.923,1.,(.11+.21*seed)*exposure*flow.w*rim);
}
void fragment(){
    vec2 line=UV*2.-1.;
    COLOR.a*=max(0.,1.-line.x*line.x)*(1.-smoothstep(.0,1.,abs(line.y)));
}
