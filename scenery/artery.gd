extends Node3D
## Single draw for the paired road and rail viaduct, one instanced pass per
## vehicle family. Terrain-following deck shared by cars, train and piers.
const TRACK:=647.
const ROAD:=692.
const STEP:=30.
const SAMPLES:=281
const HALF:=4200.
const EDGE:=8370.
const STEEL:=Color(.33,.352,.387)
const STONE:=Color(.49,.50,.485)
const CONCRETE:=Color(.6,.58,.54)
const LIGHT:=Color(1.,.823,.577,0.)
const PAINT:=[Color(.87,.86,.81),Color(.56,.066,.049),Color(.52,.675,.83),Color(.122,.19,.23),Color(.57,.56,.52),Color(.913,.77,.34)]
const GLASS:=Color(.11,.175,.228)
const MOTION:=preload("res://scenery/way.gdshader")
var heights:=PackedFloat32Array()
var _mat:ShaderMaterial
var _geo:SurfaceTool
var _terrain
var _body:Array[MultiMeshInstance3D]=[]
var _night:=-1.
var _time:=0.
var _last:=0.
var _primed:=false
var _stations:=0
var _lead:Array[Transform3D]=[Transform3D(),Transform3D(),Transform3D(),Transform3D()]
var _quality:=-1

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3):
    for v in [a,b,c,a,c,d]:
        _geo.add_vertex(v)

func _prism(mid:Vector3,size:Vector3,color:Color):
    var x:=Vector3.RIGHT*size.x
    var y:=Vector3.UP*size.y
    var z:=Vector3.BACK*size.z
    var p:=mid-size*.5
    _geo.set_uv(Vector2(-1,-1))
    _geo.set_color(color)
    _quad(p+y,p+x+y,p+x+y+z,p+y+z)
    _geo.set_color(color.darkened(.29))
    _quad(p,p+y,p+y+z,p+z)
    _quad(p+x,p+x+y,p+x+y+z,p+x+z)
    _geo.set_color(color.darkened(.15))
    _quad(p,p+x,p+x+y,p+y)
    _quad(p+z,p+x+z,p+x+y+z,p+y+z)
    _geo.set_color(color.darkened(.44))
    _quad(p,p+x,p+x+z,p+z)

func _begin():
    _geo=SurfaceTool.new()
    _geo.begin(Mesh.PRIMITIVE_TRIANGLES)
    _geo.set_material(_mat)
    _geo.set_color(STONE)
    _geo.set_uv(Vector2(-1,-1))

func _finish()->ArrayMesh:
    _geo.index()
    return _geo.commit()

func _deck(x:float,width:float,i:int):
    var a:=heights[i]
    var b:=heights[i+1]
    var z:=-HALF+STEP*i
    var k:=20000. if x==TRACK else 5000.
    var p:=Vector3(x-width,a,z)
    var q:=Vector3(x+width,b,z+STEP)
    var u:=Vector3(x+width,a,z)
    var v:=Vector3(x-width,b,z+STEP)
    _geo.set_color(Color.WHITE)
    for pt in [p,u,v,u,v,q]:
        _geo.set_uv(Vector2((pt.x-x)/width,k+pt.z))
        _geo.add_vertex(pt)
    var down:=Vector3.DOWN*2.
    _geo.set_uv(Vector2(-1,-1))
    _geo.set_color(STONE)
    _quad(p,v,v+down,p+down)
    _quad(u,q,q+down,u+down)
    _geo.set_color(STEEL)
    _quad(p+down,u+down,q+down,v+down)
    var y:=maxf(-15.,_terrain.ground_height(x,z))
    var h:=maxf(2.,a-y+1.)
    _prism(Vector3(x,a-h*.5-1.,z),Vector3(width*.58,h,2.4),STONE)
    _prism(Vector3(x,a-2.2,z),Vector3(width*1.76,1.3,3.),CONCRETE)
    if i%3==0:
        var lane:=x-width+.13 if x==TRACK else x
        _prism(Vector3(lane,a+4.,z),Vector3(.32,8.,.32),STEEL)
        var span:=width*.89
        var mid:=lane if x==ROAD else lane+span*.49
        _prism(Vector3(mid,a+8.,z),Vector3(span,.36,.38),STEEL)
        for side in [-1,1]:
            _prism(Vector3(mid+side*(span*.5-.4),a+7.86,z),Vector3(.95,.29,1.26),LIGHT)

func _station(z:float):
    var y:=at(z)
    _stations+=1
    for side in [-1,1]:
        var x:float=TRACK+9.4*side
        var floor_level:=maxf(y,maxf(at(z-47.),at(z+47.)))
        var base:=maxf(-14.,_terrain.ground_height(x,z))
        var dy:=maxf(1.,floor_level-base+2.)
        _prism(Vector3(x,floor_level-dy*.5+.7,z),Vector3(10.,dy,100.),CONCRETE)
        _prism(Vector3(x,floor_level+5.,z),Vector3(10.,.57,86.),Color(.204,.366,.452))
        for index in 6:
            _prism(Vector3(x,floor_level+2.7,z-39.+15.*index),Vector3(.57,4.6,.57),STEEL)
            _prism(Vector3(x,floor_level+4.5,z-39.+15.*index),Vector3(6.,.27,.85),LIGHT)
        _prism(Vector3(x,floor_level+2.1,z),Vector3(3.9,3.,17.),GLASS)

func setup(ground):
    _terrain=ground
    _mat=ShaderMaterial.new()
    _mat.shader=MOTION
    _mat.set_shader_parameter("tint",Vector3.ONE)
    var peak:=PackedFloat32Array()
    for i in SAMPLES:
        var top:=-8.
        for x in [643.,647.,651.,680.,692.,704.]:
            top=maxf(top,ground.ground_height(x,STEP*i-HALF))
        peak.append(top+5.)
    # Smooth a safe ceiling over every terrain sample with a bounded gradient.
    for i in range(1,SAMPLES):
        peak[i]=maxf(peak[i],peak[i-1]-STEP*.084)
    for i in range(SAMPLES-2,-1,-1):
        peak[i]=maxf(peak[i],peak[i+1]-STEP*.084)
    for i in SAMPLES:
        var y:=0.
        for j in range(-4,5):y+=peak[clampi(i+j,0,SAMPLES-1)]
        heights.append(y/9.+4.)
    _begin()
    for i in SAMPLES-1:
        _deck(TRACK,4.6,i)
        _deck(ROAD,12.,i)
    for z in [-3525.,680.,3615.]:_station(z)
    # A lit truss at each end hides the return point of the traffic streams.
    for sign_z in [-1.,1.]:
        var z:float=sign_z*(HALF-42.)
        var y:=at(z)
        for x in [TRACK,ROAD]:
            var span:=8. if x==TRACK else 15.
            for s in [-1.,1.]:
                _prism(Vector3(x+span*s,y+1,z),Vector3(5.,30.,110.),STONE)
            _prism(Vector3(x,y+15,z),Vector3(2.*span+4.,4.,110.),STEEL)
            _prism(Vector3(x,y+3.,z+sign_z*37.),Vector3(2.*span,25.,2.),GLASS)
            _prism(Vector3(x,y+12.6,z-sign_z*53.),Vector3(span*.85,.35,1.),LIGHT)
    var mesh:=MeshInstance3D.new()
    mesh.name="Viaduct"
    mesh.mesh=_finish()
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mesh)
    for kind in 4:
        _begin()
        _vehicle(kind)
        var multi:=MultiMesh.new()
        multi.transform_format=MultiMesh.TRANSFORM_3D
        multi.mesh=_finish()
        multi.instance_count=[24,16,12,8][kind]
        var node:=MultiMeshInstance3D.new()
        node.multimesh=multi
        node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        add_child(node)
        _body.append(node)
    _geo=null
    _move(1)

func _vehicle(k:int):
    if k==3:
        _prism(Vector3(0,1.8,0),Vector3(3.3,3.4,19.65),Color(.84,.80,.72))
        _prism(Vector3(0,2.3,0),Vector3(3.34,1.14,19.69),Color(.18,.33,.41,.42))
        _prism(Vector3(0,1.4,0),Vector3(3.37,.52,19.72),Color(.73,.09,.06))
        _prism(Vector3(0,3.6,.8),Vector3(2.4,.43,11.),STEEL)
        for side in [-1,1]:
            _prism(Vector3(1.7*side,2.3,0),Vector3(.09,1.19,.57),STEEL)
            _prism(Vector3(side,1.,-9.85),Vector3(.57,.41,.19),LIGHT)
        return
    var size:=Vector3(2.5,1.4,5.1) if k!=2 else Vector3(3.2,2.6,11.3)
    _prism(Vector3(0,.1+size.y*.5,0),size,[PAINT[0],PAINT[1],PAINT[2]][k])
    if k!=2:
        _prism(Vector3(0,1.61,.12),Vector3(2.32,.74,2.8),GLASS)
        _prism(Vector3(0,2.,.12),Vector3(2.15,.12,1.91),PAINT[k])
    else:
        _prism(Vector3(0,2.9,-4.5),Vector3(3.16,1.5,2.25),GLASS)
        _prism(Vector3(0,3.3,1.35),Vector3(3.22,1.97,8.52),PAINT[0])
    for side in [-1,1]:
        _prism(Vector3(.85*side,1.,-size.z*.5),Vector3(.57,.42,.18),LIGHT)
        _prism(Vector3(.85*side,1.,size.z*.5),Vector3(.52,.42,.18),Color(1.,.059,.02,0.))

func at(z:float)->float:
    var d:=clampf((z+HALF)/STEP,0.,SAMPLES-1.)
    var i:=mini(SAMPLES-2,int(d))
    return lerpf(heights[i],heights[i+1],d-i)

func pose(x:float,z:float,d:float)->Transform3D:
    var slope:=(at(z+5.)-at(z-5.))*.1
    return Transform3D(Basis.looking_at(Vector3(0,slope*d,d),Vector3.UP),Vector3(x,at(z),z))

var density:=1
func _move(tier:int):
    for k in _body.size():
        var m:MultiMesh=_body[k].multimesh
        var n:=m.instance_count
        if k<3:
            if _quality!=tier:
                m.visible_instance_count=clampi(roundi(n*([.28,.75,1.][density])*(1. if tier>=1 else .58)),1,n)
            n=m.visible_instance_count
            for i in n:
                var sign_z:=-1.+2.*float(i%2)
                var slot:float=(i/2)*2.*EDGE/n if k==0 else ((i/2)*2.+float(k==1))*EDGE/16.
                var dist:=fposmod(slot+_time*(37. if k==0 else 23.)+37.*sin(4.5*i+k*1.3),EDGE)
                var lane:=ROAD+sign_z*(3.25 if k==0 else 8.25)
                var xf:=pose(lane,sign_z*(dist-EDGE*.5),sign_z)
                m.set_instance_transform(i,xf)
                if i==0:_lead[k]=xf
        else:
            var lead:=fposmod(_time*52.+3110.,EDGE)
            for i in n:
                var z:=fposmod(lead-20.2*i,EDGE)-EDGE*.5
                var xf:=pose(TRACK,z,1.)
                m.set_instance_transform(i,xf)
                if i==0:_lead[k]=xf
    _quality=tier

func advance(dt:float,eye:Vector3,tier:int,night:float):
    _time+=dt
    var dist:float=Vector2(eye.x-670.,maxf(absf(eye.z)-HALF,0.)).length()
    visible=dist<[5600.,8200.,11200.,14400.][tier]
    if not visible:return
    if absf(_night-night)>.01:
        _night=night
        _mat.set_shader_parameter("tint",Vector3.ONE.lerp(Vector3(.17,.24,.35),night))
        _mat.set_shader_parameter("lamps",night)
    var close:=dist<2300.
    if _time-_last>(.041 if close else .17) or tier!=_quality:
        _last=_time
        _move(tier)
