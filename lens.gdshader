shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D camera : hint_screen_texture, repeat_disable, filter_linear;
uniform float distortion = 0.0;
uniform bool thermal=false;
uniform bool basic=false;
uniform float flow = 0.0;
uniform float noise_level = 0.0;

float random(vec2 p) {
 vec3 q = fract(vec3(p.x,p.y,p.x)*.1031);
 q += dot(q,q.yzx+33.33);
 return fract((q.x+q.y)*q.z);
}
void fragment() {
 vec2 uv=SCREEN_UV;
 vec2 r=uv-.5;
 float d2=dot(r, r)*2.;
 // Compensate for the barrel projection around the outer corners.
 vec2 q=.5+r*(1.+distortion*d2)/(1.+distortion);
 float scan=0.;
 if (noise_level>.0) {
  float tick=floor(TIME*24.);
  float strip=random(vec2(floor(q.y*42.),tick));
  scan=step(.94-.28*noise_level,strip)*noise_level;
  q.x+=scan*(strip-.92)*.24;
  scan+=random(vec2(floor(q.y*400.),tick))*.32*noise_level;
 }
 if(thermal && basic) q=(floor(q*vec2(640.,360.))+.5)/vec2(640.,360.);
 vec3 rgb=texture(camera,q).rgb;
 if(thermal){
  float temp=smoothstep(.15,.55,min(rgb.r,rgb.b)-rgb.g);
  float grey=dot(rgb,vec3(.3,.55,.15));
  float ambient=.06+.46*(1.-smoothstep(.06,.91,grey));
  rgb=mix(vec3(ambient*.89,ambient,ambient*1.03),vec3(1.,.992,.933),temp);
 }
 // Short radial exposure only in the periphery, preserving centre detail.
 if(flow>.005 && d2>.115) {
  vec2 stepv=r*smoothstep(.115,.84,d2)*flow*.012;
  rgb=rgb*.5+.25*(texture(camera,q-stepv).rgb+texture(camera,q+stepv).rgb);
 }
 if(noise_level>.0) {
  float salt=random(floor(q*vec2(880.,460.))+floor(TIME*30.));
  rgb=mix(rgb,vec3(salt),clamp(scan*.85+noise_level*.21,0.,1.));
 }
 COLOR=vec4(rgb,1.);
}
