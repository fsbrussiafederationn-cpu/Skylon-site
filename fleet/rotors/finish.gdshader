shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform bool blue=false;
varying vec3 p;
varying vec3 facing;

void vertex(){
    p=VERTEX;
    facing=NORMAL;
}

void fragment(){
    vec3 paint=COLOR.rgb;
    float glass=step(.4,COLOR.a)*(1.-step(.6,COLOR.a));
    float lamp=step(.6,COLOR.a);
    // Rivets and access panels disappear below their useful screen size.
    vec2 grid=vec2(p.z*1.52+.17,(abs(facing.y)>.68 ? p.x : p.y)*1.79+.02);
    vec2 aa=clamp(fwidth(grid),vec2(.001),vec2(.48));
    float panel=0.;
    if(COLOR.a>.18 && COLOR.a<.32){
        float band=p.z*.96+p.y*.46+sin(p.x*3.6+p.z*1.6)+.25*sin(p.z*5.+p.y*6.);
        float d=sin(band*2.6)+sin(p.y*6.7+p.x*2.1-p.z*1.3);
        float layer=smoothstep(.15,.26,d);
        vec3 hue=blue?vec3(.65,.74,.82):vec3(.70,.77,.71);
        paint*=mix(vec3(1.09),hue,layer);
        float line=abs(p.z-(blue?5.4:4.7));
        paint=mix(paint,blue?vec3(.93,.34,.15):vec3(.98,.68,.26),.90*(1.-smoothstep(.20,.23,line)));
        paint=mix(paint,vec3(.89,.88,.69),1.-smoothstep(.013,.032,abs(line-.33)));
        vec2 uv=abs(fract(grid+.5)-.5);
        vec2 groove=1.-smoothstep(vec2(0.),aa+.009,uv);
        float seam=max(groove.x,groove.y);
        float inlay=length(vec2(uv.x-.042,abs(fract(grid.y*4.+.5)-.5)*.25));
        float rivet=1.-smoothstep(.005,.024+aa.x*.42,inlay);
        panel=(.155*seam-.26*rivet)*(1.-smoothstep(.033,.13,max(aa.x,aa.y)));
        float belly=smoothstep(.15,2.4,p.y);
        paint*=mix(.67,1.08,belly)*(1.-panel);
    }
    vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
    float rim=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
    vec3 sky=mix(vec3(.019,.046,.069),vec3(.16,.29,.45),smoothstep(-.28,.65,ray.y));
    sky+=vec3(.43,.45,.53)*(1.-smoothstep(0.,.135,abs(ray.y-.043)));
    sky+=vec3(.079,.081,.090)*smoothstep(.09,.95,abs(ray.x));
    ALBEDO=mix(paint,vec3(.07,.12,.17),glass);
    EMISSION=glass*sky*(.83+rim*.64)+lamp*paint*.75;
    ROUGHNESS=mix(.53+.33*panel,.095,glass);
    METALLIC=mix(.15,.42,glass);
    SPECULAR=mix(.41,.72,glass);
}
