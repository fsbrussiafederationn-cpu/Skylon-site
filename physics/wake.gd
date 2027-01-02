extends Node3D
## Event-driven translucent effects. Nothing drawn when dormant. All tyre
## wisps share a billboard batch with a bounded 12/24 instance ring.
const HAZE=preload("res://physics/haze.gdshader")
const SONIC=preload("res://physics/sonic.gdshader")
var _g
var _mist:MultiMeshInstance3D
var _cone:MeshInstance3D
var _cone_mat:ShaderMaterial
var _fx:AudioStreamPlayer
var travel:=-1.
var _shock_origin:=Vector3.ZERO
var _speed:=330.
var arrived:=0
var _age:=PackedFloat32Array()
var _puffs:=PackedVector3Array()
var _offset:=PackedVector3Array()
var _wet:=PackedFloat32Array()
var _gain:=PackedFloat32Array()
var _index:=0
var _left:=0.
var _period:=0.
var _count:=0
var _pairs:=0
var _k:=0

func setup(g):
    _g=g
    _k=g.kind
    _count=12 if g.effective_quality<2 else 24
    _pairs=3 if _count==12 else 5
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF

func _build_smoke():
    for i in _count:
        _age.append(2.)
        _puffs.append(Vector3.ZERO)
        _offset.append(Vector3.ZERO)
        _wet.append(0.)
        _gain.append(0.)
    _mist=MultiMeshInstance3D.new()
    var m:=MultiMesh.new()
    m.transform_format=MultiMesh.TRANSFORM_3D
    m.use_custom_data=true
    m.instance_count=_count
    var quad:=QuadMesh.new()
    quad.size=Vector2.ONE
    m.mesh=quad
    var shader:=ShaderMaterial.new()
    shader.shader=HAZE
    _mist.material_override=shader
    _mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _mist.multimesh=m
    _mist.hide()
    add_child(_mist)

func _puff(p,side:float,strength:float,wetness:float,distance:float):
    if not _mist:_build_smoke()
    var width:float=[1.29,2.13,1.52][_k]
    var offset:=Vector3(side*width,.28,[2.19,2.55,-2.19][_k]+distance)
    _age[_index]=0.
    _puffs[_index]=p.position+p.basis*offset
    _puffs[_index].y=p.position.y+.26
    _offset[_index]=p.basis*Vector3(side*(2.+.34*cos(_index)),2.9+sin(_index*2.7),2.+maxf(.0,p.speed)*.06)
    _gain[_index]=strength
    _wet[_index]=wetness
    _index=(_index+1)%_count
    _left=1.38

func touchdown(p,wind:Vector3,sink:float,wetness:float):
    if p.speed<8.:return
    var gain:=clampf(.42+sink*.06,.4,.87)*smoothstep(8.,39.,p.speed)
    for i in _pairs:
        for side in [-1.,1.]:
            _puff(p,side,gain*(1.-.085*i),wetness,i*.86)
            _offset[posmod(_index-1,_count)] += wind*.17

func _smoke_step(p,wind:Vector3,dt:float,wetness:float):
    if not p.airborne and wetness>.18 and p.speed>14.:
        _period-=dt
        if _period<=0.:
            _period=.12 if _count==12 else .068
            for side in [-1.,1.]:
                _puff(p,side,wetness*smoothstep(14.,42.,p.speed),wetness,1.)
    if _left<=0.:return
    _left=maxf(0.,_left-dt)
    _mist.visible=_left>0.
    var m:=_mist.multimesh
    var n:=0
    var center:=Vector3.ZERO
    for i in _count:
        if _age[i]>1.35:continue
        _age[i]+=dt
        var age:=_age[i]
        var damp:=_wet[i]
        var pos:=_puffs[i]+_offset[i]*age+wind*age*(.07*age)
        pos.y-=damp*age*age*3.1
        var radius:float=(1.68+age*7.)*(1.-damp*.6)*_gain[i]*1.7
        var alpha:=_gain[i]*(1.-smoothstep(.02,1.32-damp,age))
        if alpha<=.001:continue
        var col:=Color(.67,.68,.69,alpha).lerp(Color(.69,.85,.98,alpha),damp*1.7)
        m.set_instance_transform(n,Transform3D(Basis.from_scale(Vector3(radius,radius*.76,1.)),pos))
        m.set_instance_custom_data(n,col)
        center+=pos
        n+=1
    m.visible_instance_count=n
    if n==0:
        _mist.hide()
    else:
        _mist.custom_aabb=AABB(center/n-Vector3(98.,32.,98.),Vector3(196.,64.,196.))

func _build_cone():
    var mesh:=CylinderMesh.new()
    mesh.top_radius=1.8
    mesh.bottom_radius=12.
    mesh.height=8.
    mesh.cap_top=false
    mesh.cap_bottom=false
    mesh.radial_segments=24
    mesh.rings=2
    _cone_mat=ShaderMaterial.new()
    _cone_mat.shader=SONIC
    _cone=MeshInstance3D.new()
    _cone.mesh=mesh
    _cone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _cone.material_override=_cone_mat
    _cone.hide()
    add_child(_cone)

func _impulse()->AudioStreamWAV:
    # Deterministic two-part thud with a short, band-limited noise tail.
    var pcm:=PackedByteArray()
    var n:=9600
    pcm.resize(n*2)
    var rng:=RandomNumberGenerator.new()
    rng.seed=14318
    var noise:=0.
    for i in n:
        var t:=float(i)/16000.
        noise=lerpf(noise,rng.randf_range(-1.,1.),.19)
        var a:=maxf(0.,t-.061)
        var hit:=sin(TAU*(87.*t-60.*t*t))*exp(-t*16.)+.63*sin(TAU*62.*a)*exp(-a*9.)
        var sample:float=(.57*hit+noise*exp(-t*7.))*smoothstep(0.,.002,t)*(1.-smoothstep(.4,.6,t))
        pcm.encode_s16(i*2,roundi(clampf(sample,-1.,1.)*21000.))
    var wav:=AudioStreamWAV.new()
    wav.mix_rate=16000
    wav.format=AudioStreamWAV.FORMAT_16_BITS
    wav.data=pcm
    return wav

func crossed(origin:Vector3,speed:float):
    _shock_origin=origin
    travel=0.
    _speed=speed

func arrival(dt:float,listener:Vector3,cockpit:bool):
    if travel<0.:return
    travel+=dt*_speed
    if travel>15000. or cockpit:
        travel=-1.
    elif listener.distance_squared_to(_shock_origin)<=travel*travel:
        travel=-1.
        arrived+=1
        boom()

func boom():
    if _g.mix_values[5]<.01:return
    if not _fx:
        _fx=AudioStreamPlayer.new()
        _fx.stream=_impulse()
        add_child(_fx)
    _fx.volume_db=linear_to_db(.57*_g.mix_values[5])
    _fx.play()

func update_effects(p,wind:Vector3,dt:float,shock:float,wetness:float,cross:float):
    _smoke_step(p,wind,dt,wetness)
    if travel>=0.:
        var ear:Vector3=_g.camera.position if _g is Node and _g.get("camera") else p.position
        arrival(dt,ear,_g is Node and _g.get("distance_mode")==2)
    if shock>0. and p.airborne and _k!=2:
        if not _cone:_build_cone()
        var age:=1.-shock
        var radius:=.82+age*.63
        var origin:Vector3=p.position+p.basis*Vector3(cross*.015,2.28,1.6+age*6.)
        var dir:Basis=p.basis*Basis(Vector3.RIGHT,-PI*.5)
        _cone.transform=Transform3D(dir.scaled_local(Vector3(radius,1.,radius)),origin)
        var humidity:float=[.49,.72,.56,.52,.94,1.,1.,1.,.75,.58][clampi(_g.weather,0,9)]
        if _g.region==2:humidity*=.28
        _cone_mat.set_shader_parameter("strength",shock*smoothstep(0.,.135,age)*minf(1.,humidity+.44*wetness))
        _cone.visible=true
    elif _cone:_cone.hide()
