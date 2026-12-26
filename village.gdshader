shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 house_center;
uniform bool house=false;
// Глубина навеса над крыльцом.
uniform float porch_depth=0.;
uniform vec3 chimney;
uniform vec4 cuts[16];
uniform int cut_count=0;
varying float haze;
varying vec3 location;

void vertex() {
 location=VERTEX-house_center;
 haze=.68 * smoothstep(82.,880.,distance(CAMERA_POSITION_WORLD,VERTEX));
}

float seam(float x,float w){
 float d=abs(fract(x+.5)-.5);
 float aa=max(fwidth(x)*.66,.0001);
 return (1.-smoothstep(w-aa,w+aa,d))*(1.-smoothstep(.15,.55,aa));
}

// Тень от карниза и навеса. Сторона света та же, что у теней на земле.
// Для маленьких домов не нужна отдельная карта теней на каждый фасад.
vec3 light_house(vec3 p){
 vec3 a=abs(p);
 float inside=(1.-smoothstep(5.23,5.38,a.x))*(1.-smoothstep(3.84,4.03,a.z));
 float wall=1.-smoothstep(3.34,3.54,p.y);
 float bottom=1.-smoothstep(.0,.68,p.y);
 float eave=smoothstep(2.40,2.88,p.y);
 float trim=smoothstep(3.1,3.46,p.y);
 float porch=0.;
 if(p.z>1.3 && porch_depth>0.){
  float t=max(0.,3.18-p.y);
  vec2 hit=p.xz+t*vec2(-.5,.75);
  porch=(1.-smoothstep(1.95,2.19,abs(hit.x)))*(1.-smoothstep(3.99+porch_depth,4.27+porch_depth,hit.y))*smoothstep(3.89,4.04,hit.y);
 }
 float shade=wall*max(max(eave*.34+trim*.08,porch*.42),bottom*.30);
 vec3 light=mix(vec3(1.04,1.,.945),vec3(.86,.95,1.08),shade*2.)*(1.-shade);
 if(inside>0. && p.y<3.41){
  // Аналитическая проекция южных окон и двери на пол. Проёмы
  // соответствуют размерам из _facade(). На мебель тень тоже попадает.
  float depth=(4.-p.z)/.75;
  float x=abs(p.x-.5*depth);
  float h=p.y+depth;
  float door=(1.-smoothstep(.98,1.14,x))*(1.-smoothstep(2.65,2.79,h));
  float window=(1.-smoothstep(.98,1.11,abs(x-3.27)))*smoothstep(.9,1.04,h)*(1.-smoothstep(2.45,2.61,h));
  float sun=(door+window)*(1.-porch);
  float falloff=smoothstep(.35,2.9,p.y);
  float opening=max(smoothstep(1.6,4.,a.z),smoothstep(3.,5.4,a.x));
  vec3 bounced=vec3(.67,.70,.76)*(.86+.18*opening-.17*falloff);
  if(p.y<.10){
   vec2 under=abs(p.xz-vec2(3.45,-.48))-vec2(1.1,1.05);
   float dark=max(1.-smoothstep(.0,.74,max(under.x,under.y)),smoothstep(.81,1.,max(a.x/5.4,a.z/4.)));
   bounced*=1.-.53*dark;
  }
  light=mix(light,bounced+sun*vec3(.65,.58,.41),inside);
 }
 return light;
}

void fragment(){
 vec2 p=UV;
 float kind=UV2.x;
 float g=texture(grain,p*.25).g;
 float s=texture(grain,p*.091+house_center.xz*.19).g;
 float t=.56+.72*g+.38*s;
 vec3 light=vec3(1.);
 if(house && location.y<3.54){
   light=light_house(location);
 }else if(!house){
   // Обветренные доски и камни у самой земли.
   t*=.75+.25*smoothstep(.0,.72,location.y);
 }
 if(kind>.5 && kind<1.5){
   // Стыки досок видны вблизи и постепенно исчезают на дальнем плане.
   float row=p.y*4.5;
   float knot=texture(grain,p*vec2(.13,1.3)).r;
   float groove=seam(row,.037);
   float mip=1.-smoothstep(.2,.8,fwidth(row));
   t*=.695+.77*knot+mip*((fract(row)-.5)*.15+.09*sin(floor(row)*9.7));
   t*=1.-.44*groove-.28*seam(.23*p.x+floor(row)*.37,.0045);
 }else if(kind>1.5 && kind<2.5){
   float row=p.y*3.3;
   float col=p.x*3.65+floor(row)*.5;
   float ridge=cos(6.283*col);
   float mip=1.-smoothstep(.25,.68,fwidth(row));
   t*=.965+mip*(ridge*.083+.15*(fract(row)-.5))-.31*seam(row,.04)-.12*seam(col,.056);
 }else if(kind>2.5 && kind<3.5){
   float row=p.y*6.2;
   float col=p.x*2.7+floor(row)*.5;
   float joint=max(seam(row,.046),seam(col,.027));
   t*=1.+joint*.37+.067*sin(473.2*floor(col)+42.*floor(row));
 }else if(kind>3.5 && kind<4.5){
   float fold=p.x*3.85;
   float mip=1.-smoothstep(.15,.55,fwidth(fold));
   t*=.94+.14*cos(fold*6.283)*mip-.24*seam(fold,.058)-.14*seam(p.y*.54,.008);
 }
 vec3 painted=COLOR.rgb;
 if(kind>4.5){
   // Тканый ковёр. Крупный ромб, мелкая кайма и вытертая середина.
   vec2 a=abs(location.xz);
   float band=max(a.x, a.y-.92);
   float diamond=abs(a.x*.83+a.y*.51-.79);
   float braid=seam((a.x+a.y)*3.3,.14)*smoothstep(1.06,1.1,band);
   float motif=max(braid,max(1.-smoothstep(.027,.047,diamond),1.-smoothstep(.02,.04,abs(diamond-.115))));
   painted=mix(painted,vec3(.96,.75,.49),motif*.87);
   t*=1.-.25*seam((location.x+location.z)*4.,.04);
 }
 if(house && (abs(kind-2.)<.1 || abs(kind-4.)<.1)){
   // Короткая тень дымохода на наклонной кровле и подтёки вдоль ската.
   vec3 d=location-chimney;
   vec2 sun=vec2(-.5,.75);
   vec2 dist=d.xz+sun*clamp(-dot(d.xz,sun)/dot(sun,sun),0.,max(0.,-d.y));
   t*=.59+.41*smoothstep(.15,.32,dot(dist,dist));
   float wear=texture(grain,p*vec2(.34,.037)+house_center.zx*.07).g;
   painted=mix(painted,vec3(.23,.20,.16),smoothstep(.399,.51,wear)*.45);
   t*=.60+.58*s+.51*g;
 }
 painted*=light*t;
 // Шероховатый край в локальных координатах не плавает при движении камеры.
 if (cut_count>0){
  float gap=2.;
  for(int i=0;i<16;++i){
   if(i>=cut_count)break;
   vec3 q=location-cuts[i].xyz;
   float d2=dot(q,q);
   if(d2>4.)continue;
   vec3 cell=floor(location*vec3(6.,7.,6.));
   vec3 seed=fract(cell*vec3(.1031,.103,.0973));
   seed+=dot(seed,seed.yzx+33.33);
   float chip=fract((seed.x+seed.y)*seed.z)-.5;
   gap=min(gap,sqrt(d2)-cuts[i].w+.235*chip+.085*(g-.4));
  }
  if(gap<0.)discard;
  float charred=smoothstep(.04,.77,gap+.35*(s-.35));
  painted=mix(vec3(.03,.022,.018)+painted*.14,painted,charred);
  vec3 core=vec3(.6,.41,.26)*(.55+g*.85);
  painted=mix(core,painted,smoothstep(.038,.107,gap));
 }
 ALBEDO=mix(painted,vec3(.62,.67,.67),haze);
}
