shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D gravel : repeat_enable,filter_linear_mipmap;
uniform float burn=0.;
uniform float scorch=0.;
uniform vec2 event_at=vec2(0.);
varying vec3 at;
void vertex(){at=VERTEX;}
void fragment(){
    vec2 p=at.xz;
    float grit=texture(gravel,p*.046).r;
    float blotch=texture(gravel,p*.006).g;
    float small=texture(gravel,p*.23).r;
    vec2 rim=vec2(240.,175.)-abs(p);
    float edge=1.-smoothstep(.0,24.,min(rim.x,rim.y)+blotch*14.-5.);
    float v=.56+grit*.28+blotch*.31+small*.17;
    vec3 pavement=COLOR.rgb*v;
    float edge_mud=smoothstep(.04,.37,edge)*.6;
    pavement=mix(pavement,vec3(.26,.253,.22)*v,edge_mud);
    float fire=1.-smoothstep(3.,74.,length(p-event_at)+blotch*32.);
    float stain=smoothstep(.07,.53,blotch)*scorch*(1.-smoothstep(20.,154.,length(p-event_at)));
    ALBEDO=pavement*(1.-scorch*.13-fire*scorch*.56-.18*stain);
    float glow=1.-smoothstep(0.,172.,length(p-event_at));
    EMISSION=vec3(1.,.44,.08)*glow*glow*burn*1.44;
    ROUGHNESS=.89;
}
