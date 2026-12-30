shader_type canvas_item;
render_mode unshaded;

// A low-cost cloud deck for the opening tracking shot. Red is height,
// green is preintegrated sun exposure and blue is a finer turbulence field.
uniform sampler2D field : filter_linear_mipmap,repeat_enable;
uniform vec3 sight;
uniform vec3 across;
uniform vec3 above;
uniform float time_s;
uniform vec4 left;
uniform vec4 right;
uniform float inv_aspect;

// The tinted halo is drawn under the opaque 3D airframe, sharing the
// existing sky pass. Both axes are projections of the actual nozzles.
vec3 jet(vec4 anchor, vec2 st) {
    vec2 scl=vec2(1.,inv_aspect);
    vec2 shaft=anchor.zw*scl;
    vec2 uv=(st-anchor.xy)*scl;
    float t=dot(uv,shaft)/max(.0001,dot(shaft,shaft));
    float off=length(uv-t*shaft);
    float decay=(1.-smoothstep(.0,1.04,t))*smoothstep(-.125,.03,t);
    float core=off/(.014+.008*t*t);
    float wave=.93+.07*sin(29.*t-20.*time_s);
    float hot=exp2(-core*core*2.7)*decay*wave;
    float rim=exp2(-core*core*.44)*decay;
    return vec3(1.,.32,.081)*rim*.54+vec3(1.,1.,.94)*hot*.87;
}

void fragment(){
    vec2 a=UV*2.-1.;
    vec3 ray=normalize(sight+a.x*across-a.y*above);
    vec3 sun=normalize(vec3(.325,.066,.96));
    float glow=max(0.,dot(ray,sun));
    float half_sun=pow(glow,12.);
    float scatter=pow(glow,64.);
    float air=smoothstep(-.008,.46,ray.y);
    vec3 amber=mix(vec3(.991,.591,.36),vec3(1.,.76,.50),half_sun);
    vec3 sky=mix(amber,vec3(.202,.229,.351),sqrt(air));
    vec2 wisps=ray.xz/max(.09,ray.y+.18)*vec2(.048,.116);
    float cirrus=texture(field,wisps+vec2(.026,.034)*time_s).b;
    sky+=vec3(.15,.115,.098)*(cirrus-.42)*smoothstep(.0,.11,ray.y);
    float radius=distance(ray,sun);
    sky+=vec3(1.,.83,.56)*(.085*scatter+.125*pow(glow,510.)+.8*(1.-smoothstep(.012,.017,radius)));

    // Intersect a shallow cloud sea in world space. Displace a second
    // sample along the ray so that close billows have parallax.
    float depression=max(.026,-ray.y+.037);
    vec2 travel=vec2(.14,-.066*time_s);
    vec2 plane=ray.xz*.107/depression;
    vec2 uv=plane+travel;
    vec3 far_layer=texture(field,uv).rgb;
    uv-=plane*(far_layer.x-.4)*.26;
    vec3 layer=texture(field,uv).rgb;
    vec3 folds=texture(field,uv*2.7+vec2(.097,.263)).rgb;
    float height=mix(layer.r,far_layer.r,.27)+folds.r*.14;
    float light=layer.g*.53+far_layer.g*.25+folds.g*.22;
    float crest=smoothstep(.15,.67,height);
    vec3 shade=mix(vec3(.208,.174,.26),vec3(.515,.315,.35),light);
    vec3 fire=mix(vec3(.86,.43,.273),vec3(1.,.796,.627),light);
    vec3 clouds=mix(shade,fire,crest*light+.11);
    clouds+=vec3(.148,.089,.056)*(folds.b-.54)*light;
    float haze=exp(-depression*6.4);
    clouds=mix(clouds,amber,haze*.93);
    clouds+=vec3(.15,.075,.023)*half_sun*(.45+.4*light)*haze;
    vec3 col=mix(sky,clouds,1.-smoothstep(-.073,-.015,ray.y));
    col+=vec3(.072,.048,.019)*scatter;
    col*=1.-.134*dot(a,a);
    float top=1.-smoothstep(.0,.38,UV.y);
    col=mix(col,vec3(.135,.085,.146),top*.50*smoothstep(2.72,3.98,time_s));
    col+=jet(right,UV)+jet(left,UV);
    COLOR=vec4(col,1.);
}
