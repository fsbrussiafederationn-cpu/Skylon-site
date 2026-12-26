// HeightMapShape3D uses a fixed diagonal across each four-metre square.
uniform highp sampler2D elevation : repeat_disable, filter_nearest;
float sample_y(ivec2 cell) {
 return texelFetch(elevation,clamp(cell,ivec2(0),ivec2(2048)),0).r*4.;
}
float ground_y(vec2 world_pos) {
 vec2 uv=world_pos*.25+vec2(1024.);
 ivec2 cell=ivec2(floor(uv));
 vec2 f=fract(uv);
 float a=sample_y(cell+ivec2(1,0));
 float b=sample_y(cell+ivec2(0,1));
 if(f.x+f.y<=1.) return (1.-f.x-f.y)*sample_y(cell)+a*f.x+b*f.y;
 return (f.x+f.y-1.)*sample_y(cell+ivec2(1))+(1.-f.y)*a+(1.-f.x)*b;
}
