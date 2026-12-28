shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D pavement : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D loam : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D shale : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D hillsky : source_color, repeat_enable, filter_linear_mipmap;
uniform bool enhanced=true;
uniform bool village=false;
uniform bool camp=false;
#include "res://assets/pad/ground.gdshaderinc"
varying vec2 world;
varying vec3 hill_normal;
varying vec2 relief;

float edge(float d, float aa) {
 return 1.0-smoothstep(-aa,aa,d);
}
void vertex() {
 world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
 ivec2 ij=ivec2(round(world*.25))+ivec2(1024);
 float y=sample_y(ij);
 float east=sample_y(ij+ivec2(1,0)),west=sample_y(ij-ivec2(1,0));
 float north=sample_y(ij-ivec2(0,1)),south=sample_y(ij+ivec2(0,1));
 hill_normal=normalize(vec3(west-east,8.,north-south));
 float concave=(east+west+north+south)*.25-y;
 VERTEX.y=y*(1.-smoothstep(1024.,1536.,max(abs(VERTEX.x),abs(VERTEX.z))));
 relief=vec2(VERTEX.y,concave);
}
void fragment() {
 vec2 p = world;
 float distance_m = length(vec3(p.x,relief.x,p.y)-CAMERA_POSITION_WORLD);
 float aa = max(.001,.58*length(fwidth(p)));
 // Дороги и берега совпадают с функциями в forest.gd.
 float v = max(abs(p.y+30.)-130.,0.);
 float road = sign(p.y+30.)*(25.*(1.-cos(v*.008))+6.*(cos(v*.02)-1.));
 float dx = p.x-road;
 float x = abs(dx);
 float dirt = abs(dx-65.-9.*(1.-cos(v*.019)));
 float junction = abs(mod(p.y+102.-.28*dx+172.5,345.)-172.5);
 float river = abs(dx+67.+18.*sin(.026*p.y)+6.*sin(.054*p.y))-11.5-2.*sin(.049*p.y);
 // Покрытия. Смешиваем масштабы и повороты для маскировки повторов.
 vec3 grain = texture(pavement,p*.31).rgb;
 vec3 tar = texture(pavement, mat2(vec2(.8,.6),vec2(-.6,.8))*p*.075).rgb;
 mat2 twist=mat2(vec2(.84,-.5426),vec2(.5426,.84));
 vec3 grass = texture(meadow,twist*p*.082).rgb;
 vec3 patch = texture(meadow,mat2(vec2(.6,.8),vec2(-.8,.6))*p*.009).rgb;
 vec3 detail = texture(meadow,p*.43,-.53).rgb;
 vec2 warp = vec2(grass.g-.39,grass.r-.37)+vec2(.53,-.42)*(patch.r-.42);
 vec2 natural=p+warp*.37;
 vec3 humus=texture(loam,twist*natural*.255,-.55).rgb;
 vec3 tuft=texture(moss,natural*.161,-.59).rgb;
 float zone=texture(meadow,p*.002).g;
 float rough = 2.4*(grass.g-.405)+.52*(detail.g-.405);
 // Сухие травы и тёмные островки мха. Зерно асфальта даёт резкие
 // детали вблизи, без второго набора текстур и повторов у горизонта.
 float soil_mask=smoothstep(.22,.48,grass.b*.64+detail.b*.36);
 float dry=smoothstep(.33,.51,patch.r*.54+zone*.26+grass.r*.20);
 vec3 ground=mix(vec3(.264,.342,.185),vec3(.47,.47,.262),dry);
 ground=mix(ground,vec3(.485,.418,.326),soil_mask);
 ground*=.96+.49*(grass.g-.40)+.63*(detail.g-.40)+1.16*(humus.g-.293);
 float clusters=sin(p.x*.066+sin(p.y*.075))+sin(p.y*.048+p.x*.018)+sin(p.x*.026-p.y*.02);
 float woods=smoothstep(-1.,.04,clusters+rough*2.9);
 float high=smoothstep(80.,290.,distance_m);
 vec3 hills=mix(vec3(.44,.505,.245),vec3(.236,.36,.176),woods)*(.67+.79*zone);
 ground=mix(ground,hills,high*.78);
 // Сухие травы на гребне, влажная земля и каменные выходы в оврагах.
 vec3 n=normalize(hill_normal);
 float slope=length(n.xz);
 float streambed=1.-smoothstep(-10.,.6,relief.x+rough*3.);
 float erosion=smoothstep(.22,.55,patch.g+.3*warp.y+.49*(grass.r-.39));
 float exposure=smoothstep(.26,.65,slope+rough*.36+(.39-detail.r)*.31+.41*(erosion-.5));
 float luma=dot(tuft,vec3(.29,.64,.07));
 vec3 turf=vec3(.234,.313,.191)*(.25+2.58*luma);
 turf+=.65*(tuft-vec3(luma));
 turf*=mix(vec3(1.,.98,.97),vec3(1.33,1.09,1.14),dry);
 ground=mix(ground,turf, .68*(1.-high*.74));
 float rain=smoothstep(.11,.57,humus.g+.32*erosion+.27*rough);
 vec3 dirt_wet=humus*vec3(.95,1.04,.968);
 ground=mix(ground,dirt_wet,clamp(streambed*.68+rain*.37+soil_mask*.54,.0,.93));
 vec3 stone=humus*(.74+.68*tuft.g+.16*rough);
 if(enhanced){
  vec3 rock=texture(shale,twist*(p*.103+relief.x*.029)+warp*.054,-.5).rgb;
  vec3 fleck=texture(shale,p*.027-relief.x*.005+warp*.085).rgb;
  vec3 outcrop=rock*vec3(.94,1.04,1.18)*(.72+fleck.g);
  stone=mix(stone,outcrop,.51+.38*erosion);
  ground*=clamp(.19+2.43*humus.g+.24*(detail.g-.4),.52,1.38);
 }
 ground=mix(ground,stone,exposure*.88);
 // Просёлок, колеи и пересечения.
 float track=min(dirt,max(junction,max(-dx,dx-131.)));
 float pieces=sin(.61*p.y)*.048+sin(.133*p.y)*.11+.18*rough;
 float ruts=edge(abs(track-1.+pieces)-.3,.22+aa);
 float bed=edge(track-2.27,.39+aa)*ruts;
 float dust=edge(abs(track-1.6+pieces)-.21,aa+.38);
 vec3 soil=vec3(.7,.538,.37) * (.40+.50*grain.g+.52*detail.g) * (.94+.07*rough-.24*bed+.13*dust);
 soil*=1.-.17*smoothstep(.33,.56,grass.r)*ruts;
 soil*=.33+2.17*humus.g;
 vec3 gravel=vec3(.72,.675,.594)*(.29+grain.r+.625*detail.r);
 float margin=rough*1.27+.32*pieces;
 ground=mix(ground,soil,edge(track-3.+margin,.46+aa)*(.98-.38*edge(track-.42+rough*.29,aa+.39)));
 // Вытоптанная тропинка от леса к настилу и вокруг палаток.
 if(camp && p.y>606. && p.y<665. && abs(p.x-64.)<28.){
  vec2 q=p-vec2(67.,628.);
  float path=abs(q.x+.34*sin(q.y*.74)+.18*sin(q.y*1.35));
  float entry=max(path-1.09,max(q.y-30.,-q.y-7.));
  float front=max(abs(q.y-6.3)-1.12,abs(q.x)-19.);
  front=min(front,max(abs(q.y+6.6)-1.28,abs(q.x)-19.));
  front=min(front,max(abs(q.x+14.7)-1.24,abs(q.y+3.)-12.));
  front=min(front,max(abs(q.x-9.)-1.42,abs(q.y+10.)-6.));
  float camp_yard=max(abs(q.y)-16.,abs(q.x+3.)-23.);
  float wear=camp_yard;
  float breakup=1.91*rough+2.25*(grain.r-.38);
  float marks=.89*edge(min(entry,front)+breakup,.73+aa);
  marks=max(marks,.48*edge(wear+breakup*2.,1.5+aa));
  vec3 dirt_path=gravel*vec3(.95,.83,.69)*(.56+1.18*grain.r);
  ground=mix(ground,dirt_path,marks);
 }
 // Пять улиц и поперечные переулки на поверхности земли.
 if(village && p.x>4. && p.x<310. && p.y> -102. && p.y<24.){
  float blend=smoothstep(49.,81.,p.x);
  float east=smoothstep(119.,138.,p.x);
  float cobbles=min(abs(p.y-9.-east*1.5),abs(p.y+13.));
  cobbles=min(cobbles,abs(p.y+mix(36.,34.,blend)+east*1.5));
  cobbles=min(cobbles,abs(p.y+mix(60.5,53.,blend)+east*5.5));
  float lane=min(max(abs(p.x-32.),-p.y-95.),max(abs(p.x-98.),-p.y-76.));
  float avenues=min(abs(p.x-160.),min(abs(p.x-220.),abs(p.x-282.)));
  lane=min(lane,max(avenues,-p.y-80.));
  float crossdist=max(cobbles,max(7.-p.x,p.x-302.));
  float backstreet=max(abs(p.y+80.),max(158.-p.x,p.x-284.));
  // Доводим диагональный просёлок до четвёртого переулка.
  float fork=max(abs(p.y+66.-7.5*smoothstep(126.,143.,p.x)),max(128.-p.x,p.x-143.));
  crossdist=min(crossdist,min(backstreet,fork));
  float market=max(abs(p.x-190.)-7.,abs(p.y+20.)-8.);
  float mill=max(abs(p.x-251.)-6.,abs(p.y+48.)-12.);
  float sh=max(p.y-13.,0.);
  float rd=max(min(lane-2.27,crossdist-1.42),sh-5.);
  rd=min(rd,min(market,mill));
  float rut=abs(lane-1.05+pieces*.51);
  float wheels=edge(min(rut,abs(crossdist-.85-pieces*.49))-.25,.12+aa);
  float shoulder=edge(rd+.84*margin,.34+aa);
  float dustgate=smoothstep(.04,.77,grain.g);
  vec3 sand=vec3(.764,.607,.403)*(.51+.57*grain.g+.43*detail.r+.26*rough);
  sand*=1.-.17*wheels+.08*dustgate-.09*edge(lane-.44,.32);
  ground=mix(ground,sand,shoulder*(1.-smoothstep(3.,7.,sh+rough)));
 }
 float stop=edge(junction-3.,aa+.84)*step(.0,dx);
 ground=mix(ground,gravel,edge(x-5.77+margin,.42+aa)*(1.-stop));
 // Река с песчаными берегами, тёмным фарватером и рябью.
 if(river<5.){
 vec2 wave=textureLod(pavement,vec2(p.x*.27,p.y*1.52+TIME*.09),clamp(log2(aa*770.),0.,9.)).rg;
 vec3 water=mix(vec3(.125,.295,.335),vec3(.28,.47,.435),smoothstep(-6.,1.,river+rough));
 water+=.011*sin(.37*p.y+.2*p.x)+.34*(wave.r-.38)+.021*rough;
 water=mix(water,vec3(.64,.79,.89),.53*pow(clamp(1.-CAMERA_POSITION_WORLD.y/max(distance_m,.01),0.,1.),4.));
 if(enhanced) {
  vec2 chop=textureLod(pavement,vec2(p.x*.095+p.y*.081+TIME*.049,p.y*.41-TIME*.089),clamp(log2(aa*440.),0.,9.)).gr;
  vec3 norm=normalize(vec3(.32*(chop.x-.36),1.,.51*(chop.y-.36)+.24*(wave.x-.39)));
  vec3 view_dir=normalize(vec3(p.x,0.,p.y)-CAMERA_POSITION_WORLD);
  vec3 mirror=reflect(view_dir,norm);
  vec2 polar=vec2(atan(mirror.z,mirror.x)/TAU+.5,acos(clamp(mirror.y,-1.,1.))/PI);
  vec3 mountains=textureLod(hillsky,polar,3.).rgb;
  float fres=clamp(1.+view_dir.y,0.,1.);
  float fade=1.-smoothstep(54.,128.,distance_m);
  water=mix(water,mountains,(.21+.53*fres*fres)*(.14+.86*fade));
  vec3 light=normalize(vec3(-.56,.75,.83));
  float shine=max(dot(mirror,light),.0);
  water+=vec3(.93,.89,.73)*(.4*pow(shine,55.)+.69*pow(shine,425.));
  water+=edge(abs(river+.12+rough*.47+.23*chop.y)-.035,aa+.08)*.23;
 }
 ground=mix(ground,soil*1.22,edge(river-2.6+rough*2.,.75+aa));
 ground=mix(ground,water,edge(river+rough*.5,.1+aa));
 }
 // Асфальт с потёртой разметкой и обочинами.
 vec3 base=(.42*grain+.58*tar)*vec3(.748,.785,.803);
 base*=1.-.10*edge(abs(abs(x-2.08)-.97)-.21,.28+aa);
 float seam=edge(abs(x-4.25+.085*rough)-.10,aa+.04);
 base *= 1.-.30*seam;
 base *= 1.-.073*edge(abs(abs(x-2.02)-.89)-.14,aa+.14);
 float broken=max(x-.082,abs(mod(p.y+4.,8.)-4.)-1.6);
 float lines=max(edge(broken,aa),edge(abs(x-3.98)-.079,aa)*(1.-stop));
 base=mix(base,vec3(.88,.87,.802)*(.25+1.39*grain.r+.12*detail.g),lines*(1.-smoothstep(.15,1.1,aa)));
 vec3 surface=mix(ground,base,edge(x-4.34+.18*rough,.09+aa));
 float cloud_shadow=smoothstep(.25,.55,zone);
 surface*=mix(vec3(.89,.93,.97),vec3(1.08,1.06,1.),cloud_shadow);
 // Боковое солнце и рассеянный свет в тени. Вогнутые поверхности темнее.
 vec3 sun=normalize(vec3(-.56,.86,.83));
 float local_sun=dot(n,sun)-sun.y;
 float shade=clamp(1.+local_sun*1.14-.54*clamp(relief.y,-.32,.81),.41,1.35);
 vec3 bounce=mix(vec3(.82,.93,1.11),vec3(1.05,1.,.945),smoothstep(.49,1.15,shade));
 surface*=shade*bounce;
 // Цвет дальней кромки согласован с туманом WorldEnvironment.
 surface=mix(surface,vec3(.675,.77,.82),smoothstep(330.,995.,distance_m));
 ALBEDO=surface;
}
