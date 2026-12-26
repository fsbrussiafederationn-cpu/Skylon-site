shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 house_center;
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

void fragment(){
 vec2 p=UV;
 float kind=UV2.x;
 float g=texture(grain,p*.25).g;
 float s=texture(grain,p*.066).g;
 float t=.56+.72*g+.38*s;
 // Непрямой свет приглушён у пола и под выступами крыши.
 vec3 local=abs(location);
 if(kind<4.5){
   float room=(1.-smoothstep(5.2,5.43,local.x))*(1.-smoothstep(3.77,4.07,local.z));
   float shadow=1.-smoothstep(3.43,3.8,local.y);
   float eaves=.19*smoothstep(2.42,3.35,local.y);
   float contacts=.19*(1.-smoothstep(0.,.86,local.y));
   float sunpool=.09*(1.-smoothstep(1.0,1.63,local.x)) * smoothstep(.5,3.97,local.z);
   t*=1.-(room*.17+eaves+contacts-sunpool)*shadow;
 }
 if(kind>.5 && kind<1.5){
   // Weatherboard with staggered cuts.
   float row=p.y*4.5;
   float knot=texture(grain,p*vec2(.13,1.3)).r;
   float groove=seam(row,.037);
   t*=.69+.66*knot+fract(row)*.15;
   t*=1.-.44*groove-.28*seam(.23*p.x+floor(row)*.37,.0045);
 }else if(kind>1.5 && kind<2.5){
   float row=p.y*3.3;
   float col=p.x*3.65+floor(row)*.5;
   float ridge=cos(6.283*col);
   t*=.89+ridge*.083+.18*fract(row)-.33*seam(row,.04)-.14*seam(col,.056);
 }else if(kind>2.5 && kind<3.5){
   float row=p.y*6.2;
   float col=p.x*2.7+floor(row)*.5;
   float joint=max(seam(row,.046),seam(col,.027));
   t*=1.+joint*.37+.067*sin(473.2*floor(col)+42.*floor(row));
 }else if(kind>3.5){
   float fold=p.x*3.85;
   float mip=1.-smoothstep(.15,.55,fwidth(fold));
   t*=.94+.14*cos(fold*6.283)*mip-.24*seam(fold,.058)-.14*seam(p.y*.54,.008);
 }
 vec3 painted=COLOR.rgb*t;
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
