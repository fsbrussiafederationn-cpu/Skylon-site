shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords;
#include "res://assets/pad/ground.gdshaderinc"
uniform bool camp=false;
uniform bool village=false;

// Не заращиваем дороги, воду, строения и стартовую площадку.
float clearing(vec2 p) {
 float v=max(abs(p.y+30.)-130.,0.);
 float dx=p.x-sign(p.y+30.)*(25.*(1.-cos(v*.008))+6.*(cos(v*.02)-1.));
 float d=min(abs(dx)-5.65,abs(dx-65.-9.*(1.-cos(v*.019)))-3.);
 if(dx>0. && dx<133.)d=min(d,abs(mod(p.y+102.-.28*dx+172.5,345.)-172.5)-3.);
 float river=abs(dx+67.+18.*sin(.026*p.y)+6.*sin(.054*p.y))-11.5-2.*sin(.049*p.y);
 d=min(d,river-1.6);
 if(village && p.x>7. && p.x<313. && p.y> -92. && p.y<24.)d=-1.;
 if(p.x>8. && p.x<42. && p.y> -127. && p.y< -112.)d=-1.;
 if(village && abs(p.x-67.)<1.6 && abs(p.y-650.)<2.)d=-1.;
 if(camp && p.y>608. && p.y<662.) {
  vec2 q=abs(p-vec2(67.,628.));
  d=min(d,max(abs(p.x-64.)-24.,q.y-18.));
  d=min(d,q.x-1.47);
 }
 return smoothstep(-.05,.64,d);
}

void vertex(){
 // Один квадрат 28 м повторяется вокруг камеры. Переносим весь пучок
 // целиком только там, где он уже плавно ушёл под землю.
 vec2 root=MODEL_MATRIX[3].xz;
 vec2 shift=28.*floor((CAMERA_POSITION_WORLD.xz-root)/28.+.5);
 vec2 p=root+shift;
 float ground=ground_y(p);
 float r=distance(vec3(p.x,ground,p.y),CAMERA_POSITION_WORLD);
 float fade=(1.-smoothstep(8.,13.9,r))*clearing(p);
 float ripple=sin(p.x*1.6+p.y*.47)+cos(p.y*1.4);
 fade*=.97+.29*ripple;
 VERTEX.xz+=shift;
 VERTEX.xz+=.53*VERTEX.y*(VERTEX.xz-p);
 VERTEX.y=VERTEX.y*fade-.023;
 VERTEX.x+=VERTEX.y*.12*sin(TIME*2.7+dot(p,vec2(.65,.97)));
 VERTEX.y+=ground;
 COLOR.rgb*=.897+.09*ripple;
 COLOR.rgb*=mix(vec3(.71,.81,.61),vec3(1.07,1.,.96),smoothstep(.0,.13,VERTEX.y-ground));
}
void fragment(){
 ALBEDO=COLOR.rgb;
}
