extends Node3D
## Deterministic local effect for the exterior camera. No timers or particles
## stay alive after a new sortie. All motion is driven by the replay clock.

const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float pulse;
uniform float wind;
uniform int style;
varying vec4 params;
void vertex(){
 params=INSTANCE_CUSTOM;
}
void fragment(){
 vec2 uv=UV*2.0-1.0;
 float r=dot(uv,uv);
 if(r>=1.) discard;
 vec2 p=uv*.32+params.xy;
 vec2 warp=vec2(texture(turbulence,p*.74+vec2(0.,wind*.04)).r,texture(turbulence,p*.84+vec2(.31,wind*.07)).r);
 p+=(warp-.5)*.154;
 float n=texture(turbulence,p).r;
 float wisps=texture(turbulence,p*2.3+vec2(params.z*.21,params.y)).r;
 float body=1.-r+(n-.52)*1.63+(wisps-.51)*.54;
 float alpha=smoothstep(.05,.73,body)*(1.-smoothstep(.52,1.,r));
 bool tongue=params.z>3.;
 float heat=params.z-(tongue?4.:0.);
 if(tongue){
  float edge=abs(uv.x+.27*(warp.y-.5)+.2*sin(wind*7.+params.x*42.+uv.y*3.));
  float point=.48+uv.y*.37+(n-.55)*.34;
  alpha*=1.-smoothstep(.0,.32,edge-point);
  heat+=.3*uv.y-.1-.32*edge;
 }
 float glow=clamp(heat+.72*(n-.52)+.27*(wisps-.52)-r*.51,0.,1.);
 vec3 smoke=mix(vec3(.049,.046,.048),vec3(.31,.3,.28),clamp(.19+1.24*(n-.35)+.12*uv.x-.08*uv.y,0.,1.));
 float shade=smoothstep(.22,.91,n*.7+warp.x*.3+uv.y*.14);
 smoke*=.74+.37*shade;
 smoke+=vec3(.31,.091,.012)*pulse*(1.-shade)*smoothstep(-.4,.74,uv.y);
 vec3 fire=mix(vec3(.44,.042,.008),vec3(1.,.315,.026),smoothstep(.05,.46,glow));
 fire=mix(fire,vec3(1.,.8,.18),smoothstep(.45,.86,glow));
 fire=mix(fire,vec3(1.,.99,.85),smoothstep(.87,1.,glow));
 if(style==1) fire=mix(fire,vec3(1.,.95,.68),glow*.23);
 if(style==2) fire.g*=.78+.22*glow;
 vec3 rgb=mix(smoke,fire,smoothstep(.01,.34,glow)*smoothstep(.0,.13,heat));
 if(heat<-.25) rgb=smoke*.72+vec3(.36,.29,.21);
 if(heat>2.) {
  rgb=vec3(1.,.36,.06);
  alpha=exp(-r*4.)*(1.-r);
 }
 ALBEDO=rgb;
 ALPHA=alpha*params.w;
}
"""
const GROUND_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform float time;
uniform int style;
void fragment(){
 vec2 uv=UV*2.-1.;
 float r=length(uv);
 float noise=texture(turbulence,uv*.86).r;
 float charred=(1.-smoothstep(.17,.8,r+(noise-.5)*.57))*.83*smoothstep(.0,.29,time);
 float hot=exp(-r*r*5.)*(1.71*exp(-time*3.)+.31+.037*sin(time*20.));
 float radius=1.-exp(-time*5.);
 float shock=exp(-abs(radius-r-.1)*32.)*(1.-smoothstep(.05,.52,time))*(.5+noise);
 float crack=texture(turbulence,uv*2.7).r;
 float spread=smoothstep(.35,.8,noise+.25*(crack-.5))*(1.-smoothstep(.22,.58,r));
 float ember=spread*float(style==2)*(.73+.24*sin(time*12.+crack*19.));
 float heat=hot+ember;
 ALBEDO=mix(vec3(.045,.037,.041),vec3(1.,.31,.04),clamp(heat,.0,1.));
 ALBEDO=mix(ALBEDO,vec3(.91,.82,.68),shock);
 ALPHA=clamp(max(max(charred,heat*.72),shock)*(1.-smoothstep(.78,1.,r)),0.,1.);
}
"""
const CLOUD_LIMIT:=168
const CHUNKS:=42
const SPARKS:=148

var _time:=-1.
var on_house:=false
var mark:=MeshInstance3D.new()
var _style:=0
var _fire_mat:=ShaderMaterial.new()
var _light:=OmniLight3D.new()
var _clouds:MultiMesh
var _bits:MultiMesh
var _streaks:MultiMesh
var _ground:=ShaderMaterial.new()
var _sprites:Array=[]
var _nonce:=PackedVector3Array()
var _view:=Basis.IDENTITY
var _turbulence:Texture2D

func _ready() -> void:
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    var noise:=FastNoiseLite.new()
    noise.seed=541
    noise.frequency=.056
    noise.fractal_octaves=5
    noise.fractal_gain=.55
    var image:=noise.get_seamless_image(192,192)
    image.generate_mipmaps()
    _turbulence=ImageTexture.create_from_image(image)
    _light.position=Vector3.UP*2.3
    _light.shadow_enabled=false
    _light.omni_range=12.
    _light.omni_attenuation=1.35
    add_child(_light)
    var mat:=_fire_mat
    mat.shader=Shader.new()
    mat.shader.code=CLOUD_SHADER
    mat.set_shader_parameter("turbulence",_turbulence)
    var quad:=QuadMesh.new()
    quad.size=Vector2(2,2)
    _clouds=_batch(quad,mat,CLOUD_LIMIT,true)
    var debris:=StandardMaterial3D.new()
    debris.cull_mode=BaseMaterial3D.CULL_DISABLED
    debris.vertex_color_use_as_albedo=true
    debris.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    # Ragged, folded bodywork instead of a cloud of identical boxes.
    var torn:=SurfaceTool.new()
    torn.begin(Mesh.PRIMITIVE_TRIANGLES)
    var edges:=[Vector3(-.6,.27,-.32),Vector3(-.36,.1,-.28),Vector3(-.18,-.22,-.58),
         Vector3(.38,0.,-.42),Vector3(.51,.42,.33),Vector3(.13,.29,.45),
         Vector3(-.14,.24,.28),Vector3(-.54,.01,.46)]
    for j in edges.size():
        torn.set_color(Color.WHITE*(1.-(j%3)*.125))
        torn.add_vertex(Vector3.ZERO)
        torn.add_vertex(edges[j])
        torn.add_vertex(edges[(j+1)%edges.size()])
    _bits=_batch(torn.commit(),debris,CHUNKS,false)
    var sparks:=debris.duplicate() as StandardMaterial3D
    var ramp:=Gradient.new()
    ramp.offsets=PackedFloat32Array([0.,.09,.24,.52,1.])
    ramp.colors=PackedColorArray([Color(1.,1.,.95,1.),Color(1.,1.,.96,.97),Color(1.,.68,.22,.52),Color(1.,.4,.09,.16),Color(1.,.2,.03,.0)])
    var trail:=GradientTexture2D.new()
    trail.gradient=ramp
    trail.fill=GradientTexture2D.FILL_RADIAL
    trail.fill_from=Vector2(.5,.5)
    trail.fill_to=Vector2(1.,.5)
    trail.width=32
    trail.height=64
    sparks.albedo_texture=trail
    sparks.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    sparks.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
    sparks.render_priority=1
    _streaks=_batch(QuadMesh.new(),sparks,SPARKS,false)
    var plane:=PlaneMesh.new()
    plane.size=Vector2(15.,16.)
    mark.mesh=plane
    mark.position.y=.045
    mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _ground.shader=Shader.new()
    _ground.shader.code=GROUND_SHADER
    _ground.render_priority=-2
    _ground.set_shader_parameter("turbulence",_turbulence)
    mark.material_override=_ground
    add_child(mark)
    var rng:=RandomNumberGenerator.new()
    rng.seed=19774
    for i in 192:
        _nonce.append(Vector3(rng.randf(),rng.randf(),rng.randf()))
    clear()

func _batch(mesh:Mesh,mat:Material,count:int,custom:bool) -> MultiMesh:
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.use_custom_data=custom
    mm.use_colors=not custom
    mm.mesh=mesh
    mm.instance_count=count
    mm.visible_instance_count=0
    var layer:=MultiMeshInstance3D.new()
    layer.multimesh=mm
    layer.material_override=mat
    layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(layer)
    return mm

func clear() -> void:
    _time=-1.
    _sprites.clear()
    visible=false

func play(at:Vector3, variant:int=0, house:=false) -> void:
    on_house=house
    mark.visible=not house
    _style=clampi(variant,0,2)
    _ground.set_shader_parameter("style",_style)
    _fire_mat.set_shader_parameter("style",_style)
    _light.light_color=[Color("ffb365"),Color("ffce79"),Color("ff7524")][_style]
    global_position=at
    _time=0.
    visible=true
    tick(0.)

func _puff(p:Vector3,size:float,angle:float,seed:float,heat:float,alpha:float,stretch:=1.) -> void:
    if on_house:
        # Дым поднимается, огонь открывает вид на разрушенную стену.
        alpha*=1.-smoothstep(.85,2.1,_time)
        p.y-=.91*exp(-_time*.9)
    if alpha<.012 or size<.01:return
    var b:=_view*Basis(Vector3.BACK,angle)
    b.x*=size
    b.y*=size*stretch
    _sprites.append([p.dot(_view.z),Transform3D(b,p),Color(fposmod(seed,1.),fposmod(seed*7.7+.13*_time,1.),heat,clampf(alpha,0,1))])

func _sort_puffs(a:Array,b:Array) -> bool:
    return a[0]<b[0]

func _fire(t:float) -> void:
    # Dust expands along the road ahead of the darker smoke.
    if t<1.3:
        for i in 18:
            var v:=_nonce[i]
            var d:=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/18.+v.z*.19)
            var p:=d*(1.-exp(-t*3.))*(6.5+v.y*2.)
            p.y=.29+.58*t
            _puff(p,(.91+v.z)*(.48+t),v.x*TAU,v.y,-1.,.64*(1.-smoothstep(.24,1.25,t)),.7)
    if t<.48:
        _puff(Vector3.UP*1.6+_view.z*2.,3.8+t*4.,0.,.11,2.1,.38*(1.-smoothstep(.03,.46,t)))
    if t<.24:_puff(Vector3.UP*2.,1.1+t*20.,0.,.11,1.63,1.-smoothstep(.045,.19,t))
    # Fireball lobes lift and cool, forming the first smoke plume.
    for i in 15:
        var v:=_nonce[22+i]
        var age:=t-v.z*.095
        if age<0.:continue
        var f:=1.-exp(-age*5.)
        var width:float=[1.,.74,.87][_style]
        var p:=Vector3.RIGHT.rotated(Vector3.UP,2.4*i)*f*(.65+v.y*2.3)*width
        p.y=1.38+v.y*1.35+age*(2.5+v.z*1.7)/width
        p+=Vector3(-1.,0.,-.45)*age*age*1.32
        var cool:float=[.93,.77,1.36][_style]
        var heat:=1.31-smoothstep(.15,cool,age+.33*v.x)*1.31
        var size:=(.47+f*1.28+age*.49)*(.8+v.x*.53)*width
        _puff(p,size,v.y*6.+age*(v.x-.5),v.z,heat,1.-smoothstep(.87,2.23,age))
    # Several distinct streaks of rolling dust follow an arcing spray of sparks.
    if t<1.38:
        var rays:int=[6,9,4][_style]
        for i in rays:
            var v:=_nonce[i+113]
            var d:=Vector3.RIGHT.rotated(Vector3.UP,i*TAU/rays+.08*v.x)
            for j in 5:
                var age:=t-.041*j
                if age<0.:continue
                var speed:float=8.+7.*v.y
                var drift:float=1.-exp(-age*2.24)
                var p:=d*drift*speed*.52
                p.y=1.4+age*(4.+v.z*7.-7.9*age)
                if p.y<.03:continue
                var haze:=1.-smoothstep(.28+.33*v.x,1.36,t)
                var glow:=maxf(0.,1.22-.21*j-1.42*age)
                _puff(p,(.21+.53*age+.055*j)*(.65+.5*v.y),age+v.x,v.y+.13*j,glow,haze*.86)
    if _style==2:
        # Red paint leaves scattered, wind-blown tongues of fire.
        for i in 12:
            var v:=_nonce[i+135]
            var d:=Vector3.RIGHT.rotated(Vector3.UP,i*2.399+v.z*.6)
            var pos:=d*(1.85+v.y*3.45)*(1.-exp(-t*4.8))
            _puff(pos+Vector3.UP*.43,1.3,0.,v.x,2.15,.42+.14*sin(t*16.+i))
            for j in 3:
                var age:=fposmod(v.z+j*.333+t*(1.17+.27*v.x),1.)
                var p:=pos+Vector3(-age*age*.66+.1*sin(age*12.),.22+age*1.52,-.22*age)
                _puff(p,(.45+.44*v.x)*(1.-age*.52),.1+age*.49,v.z,5.25-age*.87,1.-smoothstep(.55,1.,age),1.25+age*.77)
    # Subsequent puffs drift sideways so the wreck remains visible from above.
    for i in 25:
        var v:=_nonce[48+i]
        var age:=fposmod(t-.094*i-.2,2.35)
        if age>t-.15:continue
        var p:=Vector3(1.9*(v.x-.5),1.8+3.99*age,3.8*(v.y-.5))
        p.x-=age*age*1.17+.54*sin(3.*age+v.y)
        p.z+=.43*sin(v.x*TAU+age*2.)-.46*age*age
        var size:=(.98+age*1.05)*(.78+.46*v.z)
        var alpha:=smoothstep(.07,.55,age)*(1.-smoothstep(1.24,2.32,age))
        _puff(p,size,6.*v.y+age*.37,v.x,maxf(0.,.38-age*.61),alpha*.96)
    # Short-lived tongues of flame between panels of the wreck.
    for i in (18 if _style==1 else 28):
        var v:=_nonce[i+82]
        var age:=fposmod(t*1.13+v.x,1.)
        var p:=Vector3(2.85*(v.z-.5),1.01+age*(2.84+v.x),5.12*(v.y-.5))
        p.x+=.27*sin(t*8.+v.z*13.)-age*.45
        var size:=(.49+.69*v.x)*(1.13-age*.52)
        var heat:=5.14-.76*age+.11*sin(t*14.+v.x*9.)
        if _style==2:heat+=.11
        _puff(p,size,v.z*.86-.43,v.x,heat,1.-smoothstep(.46,1.,age),1.+.85*age)

func _fragments(t:float) -> void:
    var visible_sparks:=0
    var burst:int=[91,117,60][_style]
    for i in CHUNKS+SPARKS:
        var v:=_nonce[i]
        var dir:=Vector3.RIGHT.rotated(Vector3.UP,i*2.399)
        var speed:=3.+14.*v.x
        var u:=3.2+v.y*12.
        var age:=t
        if i>=CHUNKS:
            if i>=CHUNKS+burst:
                if on_house and t>1.3:continue
                age=fposmod(t+v.x*1.3,1.3)
                speed*=.53 if _style==2 else .32
                u=4.+5.*v.z
            elif t>.87:continue
            var fade:=1.-smoothstep(.18+.21*v.y,.5+.36*v.y,age)
            if fade<.02:continue
            var p:=dir*(.77+speed*age)+Vector3.UP*(1.6+age*(u-9.8*age))
            if p.y<.03:continue
            var vel:=dir*speed+Vector3.UP*(u-age*19.6)
            var across:=_view.z.cross(vel).normalized()
            var b:=Basis(across*(.14+.16*v.z),vel*(.032+.13*v.x)*fade,_view.z)
            _streaks.set_instance_transform(visible_sparks,Transform3D(b,p))
            _streaks.set_instance_color(visible_sparks,Color(1.,.59+.4*v.x,.3,fade))
            visible_sparks+=1
        else:
            var land:=(u+sqrt(u*u+39.2*1.35))/19.6
            var a:=minf(t,land)
            var p:=dir*(.85+speed*.49*a)+Vector3.UP*(1.41+a*(u-9.8*a))
            var b:=Basis(dir,0.5+9.*a)*Basis(Vector3.UP,13.*a*v.x)
            var size:=.095+.37*v.z*v.z
            if t>land:
                var bounce:=minf(t-land,.31+.34*v.x)
                p+=dir*bounce*(1.3+v.y)
                p.y=.069+maxf(0.,bounce*(.31+.34*v.x-bounce)*5.5)
                b=Basis(Vector3.UP,8.*v.y+bounce*2.)*Basis(Vector3.RIGHT,p.y-.069)
            b=b.scaled_local(Vector3(size,.067,size*(.21+v.x)))
            _bits.set_instance_transform(i,Transform3D(b,p))
            _bits.set_instance_color(i,Color(.11+.12*v.x+exp(-t*6.)*.56,.087+.08*v.x,.068+.099*v.x))
    _bits.visible_instance_count=0 if on_house else CHUNKS
    _streaks.visible_instance_count=visible_sparks

func tick(delta:float) -> void:
    if _time<0.:return
    _time+=delta
    var camera:=get_viewport().get_camera_3d()
    if camera:_view=camera.global_basis.orthonormalized()
    _sprites.clear()
    var flicker:float=1.+.11*sin(_time*23.6)+.14*sin(_time*16.1)
    var flash:float=18.*exp(-_time*8.)+4.*exp(-_time*2.)
    _light.light_energy=flash+flicker*(2.5 if _style==2 else 1.41)
    _fire_mat.set_shader_parameter("wind",_time)
    _fire_mat.set_shader_parameter("pulse",exp(-_time*1.3)+flicker*.15)
    _fire(_time)
    _sprites.sort_custom(_sort_puffs)
    for i in _sprites.size():
        _clouds.set_instance_transform(i,_sprites[i][1])
        _clouds.set_instance_custom_data(i,_sprites[i][2])
    _clouds.visible_instance_count=_sprites.size()
    _fragments(_time)
    _ground.set_shader_parameter("time",_time)
