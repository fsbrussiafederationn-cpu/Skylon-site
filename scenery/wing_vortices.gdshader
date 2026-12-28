shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
uniform vec4 tips[64]; // local XYZ, density at the emission point
uniform int last;
uniform vec3 air; // flight clock (freezes in photo mode), night, size
varying float distance_from_tip;

void vertex() {
    int side=int(VERTEX.z+0.5);
    int i=min(last,int(VERTEX.y+0.5));
    int offset=side*32;
    int index=offset+i;
    vec4 point=tips[index];
    vec3 pos=(MODELVIEW_MATRIX*vec4(point.xyz,1.)).xyz;
    vec3 dir=tips[offset+min(i+1,last)].xyz-tips[offset+max(i-1,0)].xyz;
    vec3 across=cross(mat3(MODELVIEW_MATRIX)*dir,pos);
    across*=inversesqrt(max(dot(across,across),0.000001));
    float age=float(i)/31.;
    float phase=air.x*3.1-age*14.+float(side)*2.65;
    float half_width=(.106+.61*age+.10*point.w)*air.z;
    float meander=age*(.13*sin(phase)+.055*cos(phase*1.72));
    distance_from_tip=length(point.xyz-tips[offset].xyz);
    UV=vec2(VERTEX.x,(air.x-age*.517)*.35+float(side)*.43);
    VERTEX=pos+across*(VERTEX.x*half_width+meander);
    COLOR.a=point.w*(1.-smoothstep(.015,1.,age))*(1.-.52*age);
}

void fragment() {
    float spread=smoothstep(.0,2.1,distance_from_tip);
    float n=texture(grain,vec2(UV.y,UV.x*.018)).r;
    float x=abs(UV.x+(n-.47)*.33)/mix(.26,1.,spread);
    float cloud=1.-smoothstep(.04,.64+.35*n,x);
    float core=1.-smoothstep(.0,.27+.16*n,x);
    ALBEDO=mix(vec3(.94,.976,1.),vec3(.27,.39,.56),air.y);
    ALPHA=COLOR.a*(.64*cloud+.36*core)*(.39+.84*n)*(.61+.39*spread);
}
