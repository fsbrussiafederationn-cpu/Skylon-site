shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D patina : repeat_enable, filter_linear_mipmap;
uniform bool wreck = false;

varying vec3 local;
varying vec3 n;
varying vec3 sight;
varying float ground;
varying vec2 tile;

void vertex() {
 local=VERTEX;
 n=mat3(MODEL_MATRIX)*NORMAL;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 sight=CAMERA_POSITION_WORLD-p;
 ground=p.y;
 // Fabric and scratches stay fixed on each plate, including rotating wheel hubs.
 vec3 a=abs(NORMAL);
 tile = a.y>a.x && a.y>a.z ? VERTEX.xz : (a.x>a.z ? VERTEX.zy : VERTEX.xy);
}
void fragment() {
 vec3 N=normalize(n);
 vec3 V=normalize(sight);
 vec3 R=reflect(-V,N);
 vec3 sun=normalize(vec3(.39,.80,.46));
 float facing=max(0.,dot(N,V));
 float ndl=dot(N,sun);
 float lit=clamp(ndl,0.,1.);
 float rim=pow(1.-facing,3.);
 float highlight=max(0.,dot(sun,R));
 float broad=texture(patina,(local.xz+local.y*vec2(.21,1.))*.19).r;
 float fleck=texture(patina,tile*.78).r;
 float grain=texture(patina,tile*3.47).r;
 float soil=1.-smoothstep(.10,.99,ground+(fleck-.5)*.49);
 float zone=COLOR.a;
 vec2 edge_dist=min(UV,vec2(1.)-UV);
 vec2 dx=max(fwidth(UV),vec2(.0001));
 vec2 screen=edge_dist/dx;
 float edge=(1.-smoothstep(.2,1.65,min(screen.x,screen.y)))*(1.-smoothstep(.03,.25,max(dx.x,dx.y)));
 vec3 base=COLOR.rgb;
 float fine=grain-.5;
 float rough=.08;
 float spec=.12;
 if(wreck) {
  base*=.68+.54*fleck+.22*fine;
  spec=.035;
 } else if(zone<.12) {
  // Satin bodywork with two soft-edged layers of mottled paint.
  float cloud=broad+.26*(fleck-.5);
  vec3 camo=mix(vec3(.60,.66,.68),vec3(.95,.97,.94),smoothstep(.37,.40,cloud));
  camo=mix(camo,vec3(1.05,1.00,.84),smoothstep(.58,.61,cloud));
  base*=camo*(.91+.14*grain+.07*fleck);
 } else if(zone<.29) {
  // The tarp has a woven grain and wrinkles below each hoop.
  float fold=cos(local.z*6.586+2.38+fleck*.65);
  fold+=.34*cos(local.z*17.+local.y*1.7+.7*fleck);
  base*=.88+.08*fold+.105*fleck+.11*fine;
  spec=.034;
 } else if(zone<.49) {
  base*=.86+.25*grain;
  spec=.036;
  rough=.15;
 } else if(zone<.66) {
  base*=.86+.22*fleck+.22*fine;
  spec=.27;
 } else {
  spec=.09;
 }
 float ao=mix(.54,1.,smoothstep(.08,.98,ground));
 float fill=.76+.12*N.y+.06*max(0.,-ndl);
 vec3 diffuse=base*(vec3(.93,.99,1.06)*fill+vec3(1.,.945,.84)*.37*lit);
 vec3 shade=ao*diffuse;
 float sky=smoothstep(-.25,.25,R.y+.08*(fleck-.5));
 shade+=vec3(.80,.91,1.)*(.30+.7*sky)*(rim*rough+spec*pow(highlight,20.));
 shade+=edge*(.023+.085*max(.0,N.y)+.07*grain)*(.46+.54*lit);
 shade=mix(shade,vec3(.32,.259,.175)*(.71+.42*grain),soil*.31);
 if(!wreck && zone>.67 && zone<.88) {
  float skyline=R.y+.04*(fleck-.5)-.12*texture(patina,vec2(R.x,R.z)*.54).r;
  float reflection=smoothstep(-.025,.075,skyline);
  vec3 window=mix(vec3(.105,.158,.183)+vec3(.10,.16,.17)*(.5+.5*R.y),vec3(.28,.39,.45)+.13*R.y,reflection);
  float glare=pow(highlight,52.);
  shade=mix(window,vec3(.65,.76,.82),.25*rim)+.58*glare+fine*.017;
  shade*=.64+.36*smoothstep(.015,.07,min(edge_dist.x,edge_dist.y));
 } else if(!wreck && zone>.88) {
  shade=mix(shade,base*1.1,.78);
  shade+=vec3(.16,.12,.08)*(1.-smoothstep(.05,.45,length(UV-.5)));
 }
 ALBEDO=shade;
}
