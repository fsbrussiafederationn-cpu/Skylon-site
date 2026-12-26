shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// R and G contain two seamless fabric masks. B carries surface grain.
uniform sampler2D thread : filter_linear_mipmap,repeat_enable;
uniform vec3 phase=vec3(0.);
uniform float contact=0.;
varying vec3 p;
varying vec3 n;
void vertex() {
 p=VERTEX;
 n=NORMAL;
}
void fragment() {
 vec3 N=normalize(NORMAL);
 if(dot(VIEW,N)<0.) N=-N;
 vec3 sunlight=mat3(VIEW_MATRIX)*vec3(-.374,.743,.555);
 vec3 L=normalize(sunlight+vec3(-.20,.27,.11));
 float nl=dot(N,L);
 float rim=1.-clamp(dot(N,VIEW),0.,1.);
 vec3 H=normalize(VIEW+L);
 float glint=max(dot(N,H),0.);
 float kind=UV.x;
 vec3 dye=COLOR.rgb;
 vec3 w=n*n;
 w*=w;
 w/=max(.001,w.x+w.y+w.z);
 vec3 a=p*.0033+phase;
 vec3 grain=texture(thread,a.xy).rgb*w.z+texture(thread,a.yz).rgb*w.x+texture(thread,a.xz).rgb*w.y;
 vec2 fine=vec2(p.x-p.y*.48+p.z*.23,p.z+p.y*.85+p.x*.15);
 vec3 detail=texture(thread,fine*.011).rgb;
 float lint=grain.b*.6+detail.b*.4-.5;
 float spec=.08;
 if(kind>1.5 && kind<2.5) {
  // Irregular woodland pattern and a woven highlight on the crests.
  vec3 print_ink=mix(vec3(.32,.33,.23),vec3(.46,.421,.296),smoothstep(.42,.46,grain.r));
  print_ink=mix(print_ink,vec3(.233,.261,.183),smoothstep(.56,.60,grain.g));
  print_ink=mix(print_ink,vec3(.168,.163,.125),smoothstep(.665,.70,grain.r));
  print_ink=mix(print_ink,vec3(.58,.538,.401),smoothstep(.766,.81,grain.g));
  dye=print_ink*(dye.r*1.35);
  spec=.035;
 }
 if(kind>2.5 && kind<3.5) {
  // A sparse capillary tint, cool veins, pores and freckles.
  float vein=1.-smoothstep(.0,.045,abs(grain.r*.72+.28*detail.r-.41));
  float freckles=smoothstep(.70,.81,grain.b)*smoothstep(.52,.61,detail.g);
  dye*=vec3(1.+.085*(grain.g-.4),1.,1.);
  dye=mix(dye,vec3(.258,.38,.35),vein*.133*smoothstep(.42,.69,grain.g));
  float pore=texture(thread,fine*.0025).b-.5;
  float muscle=sin(p.x*.22+p.z*.045+grain.g*.95);
  float crease=1.-smoothstep(.0,.16,abs(muscle));
  dye*=1.+lint*.16-freckles*.28+pore*.17-crease*.061*(1.-smoothstep(55.,136.,p.z));
  dye+=vec3(.040,.024,.021)*(grain.g+detail.r-1.)*2.;
  dye*=1.-.068*(1.-smoothstep(.3,1.,abs(grain.r-.5)*8.));
  dye+=vec3(.102,.034,.022)*smoothstep(-.5,.4,-nl);
  vec2 spot=vec2(p.x,p.z-133.);
  float occlusion=1.-smoothstep(.0,48.,length((spot+vec2(-7.,9.))*vec2(.73,1.)));
  float center=1.-smoothstep(.0,6.,length(spot));
  dye*=1.-contact*(.23*occlusion+.17*center);
  spec=.093;
 } else {
  vec2 weave=fine*vec2(2.2,3.8);
  vec2 antialias=1.-smoothstep(vec2(.82),vec2(3.14),fwidth(weave));
  vec2 strand=sin(weave)*antialias;
  dye*=1.+.096*strand.x*strand.y+.071*strand.y+lint*.39+.123*(detail.g-.5)+.09*(grain.g-.5);
  if(kind>4.5){
    float seam=sin(p.z*3.14159265*.57);
    float wave=sin(atan(p.y,p.x)*58.);
    float thick=smoothstep(.22,.77,wave);
    float band=1.-smoothstep(.15,.83,abs(p.z-41.));
    band+=1.-smoothstep(.15,.83,abs(p.z-27.));
    dye*=1.+.091*thick+.064*seam;
    dye+=vec3(.16,.155,.13)*band*thick;
  }
 }
 if(kind<.5) spec=.32;
 float bounce=.50+.45*max(.0,nl+.13)+.10*N.y;
 vec3 sun=vec3(1.05,1.,.945);
 vec3 sky=vec3(.78,.89,1.)*max(0.,N.y)*.091;
 vec3 sheen=vec3(.83,.88,.94)*spec*(.34*pow(rim,2.)+.56*pow(glint,26.)+.16*pow(glint,5.));
 ALBEDO=dye*(bounce*sun+sky)+sheen*(1.+lint);
}
