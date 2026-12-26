shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform bool birch=false;
varying vec3 stem;
varying vec3 tone;
varying float offset;
void vertex() {
 vec2 base=MODEL_MATRIX[3].xz;
 float a=sin(dot(base,vec2(.325,.853)));
 float b=cos(dot(base,vec2(1.17,.668)));
 float rot=a*1.63;
 stem=VERTEX;
 offset=a*4.;
 vec2 radial=mat2(vec2(cos(rot),sin(rot)),vec2(-sin(rot),cos(rot)))*VERTEX.xz;
 VERTEX.xz=radial+vec2(a,b)*VERTEX.y*.052;
 float light=dot(radial/max(.12,length(radial)),vec2(-.19,.25));
 tone=COLOR.rgb*mix(vec3(.49,.54,.42),vec3(1.,1.,.98),smoothstep(.02,1.05,VERTEX.y))*(.96+light);
}
float rng(vec2 p) {
 vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
 q+=dot(q,q.yzx+33.33);
 return fract((q.x+q.y)*q.z);
}
void fragment() {
 float u=atan(stem.z,stem.x)/TAU+.5;
 float v=stem.y+offset;
 vec3 photo=texture(grain,vec2(u,v*.56),-.59).rgb;
 vec2 raw=photo.rg;
 float ridges=raw.g;
 float flecks=texture(grain,vec2(u,v*.61)).g;
 float relief=clamp(.17+1.07*ridges+.96*flecks,.39,1.32);
 vec2 bark=vec2(u*51.,v*3.6);
 bark.x+=sin(v*18.+.4*sin(u*113.))*.39+.86*ridges;
 bark.y+=rng(vec2(floor(bark.x),offset));
 vec2 cell_id=floor(bark);
 float fissure=smoothstep(.35,.5,abs(fract(bark.x)-.5))*smoothstep(.08,.33,fract(bark.y));
 float chips=rng(cell_id);
 float depth=relief*(.88+.20*chips)*(1.-fissure*.23);
 if(birch){
  vec2 grid=vec2(u*8.6,v*27.+.7*photo.r);
  grid.y+=1.2*sin(12.56637*u)+.62*sin(37.70*u)+.77*ridges;
  grid.x+=rng(vec2(floor(grid.y),offset));
  vec2 mark=abs(fract(grid)-.5);
  float mask=1.-smoothstep(.25,.48,mark.x+mark.y);
  float cuts=mask*smoothstep(.48,.73,rng(floor(grid)));
  float strips=smoothstep(.68,.92,rng(floor(grid*vec2(.55,.38))))*(.37+flecks);
  float plate=smoothstep(.5,.91,chips+.06*flecks)*(1.-smoothstep(.5,1.8,stem.y));
  depth=(1.-cuts*.78)*(1.-strips*.55)*(.67+.39*relief)*(1.-plate*.69);
 }
 vec3 base=birch ? vec3(1.04,.986,1.026) : vec3(.54)+1.2*photo;
 ALBEDO=tone*base*depth;
}
