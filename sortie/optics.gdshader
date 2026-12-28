shader_type canvas_item;
render_mode unshaded;
uniform int optics=0;
uniform bool twin=false;
uniform sampler2D other_eye:filter_linear,repeat_disable;
void fragment(){
    vec2 p=UV;
    bool right=twin && p.x>=0.5;
    if(twin){p.x=fract(p.x*2.0);}
    vec2 c=p-vec2(0.5);
    float edge=dot(c,c);
    if(twin){p+=c*edge*0.24;}
    vec3 rgb=right?texture(other_eye,p).rgb:texture(TEXTURE,p).rgb;
    float lum=dot(rgb,vec3(.2126,.7152,.0722));
    if(optics==1){
        float scan=.97+.027*cos(FRAGCOORD.y*3.14159);
        rgb=vec3(.41,.97,.56)*sqrt(clamp(lum*1.58,0.,1.))*scan*(1.12-edge);
    }
    if(optics==2){
        float thermal=smoothstep(.04,.93,lum*.55+max(0.,rgb.r-rgb.b)*1.48);
        rgb=mix(vec3(.051,.082,.135),vec3(.86,.91,.92),thermal);
    }
    if(twin){
        rgb*=1.-smoothstep(.2,.323,edge);
        if(p.x<0. || p.x>1. || p.y<0. || p.y>1.)rgb=vec3(.0);
    }
    COLOR=vec4(rgb,1.);
}
