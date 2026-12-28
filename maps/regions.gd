extends Node3D
## Static regional architecture. Instance buffers are shared by shape and
## sector, while flight collision looks up only the cells near a moving nose.
const Registry=preload("res://maps/registry.gd")
const NAMES=Registry.NAMES
const EXTRA=Registry.EXTRA
const Surface=preload("res://maps/surfaces.gdshader")
const GOLD=Color("f9bb62")
const DARK=Color("273443")
const IVORY=Color("ddd5be")
const STEEL=Color("738393")
const ORANGE=Color("c14f2d")
const POOL=Color("5bb8c9")
const Concrete=Color("656767")
const CELL:=300.
var strips:Array[Vector2]=[EXTRA[0],EXTRA[1]]
var region:=0
var features:Dictionary={}
var _ground
var _sun:DirectionalLight3D
var _render:ShaderMaterial
var _night:=-1.
var _boxes:Dictionary={}
var _batch:Dictionary={}
var _primitives:Array=[]
var _rng:=RandomNumberGenerator.new()
var _ceiling:=0.
var _runways:Array[MeshInstance3D]=[]
var _main_runway:MeshInstance3D
var _last_material:Material
var _last_dusk:=0.
var _roofs:=PackedVector2Array()
var _cable:=PackedVector3Array()
var _panels:=PackedVector3Array()
var landmarks
var ramp
var city

func roofs()->PackedVector2Array:
    return _roofs

func map_traffic()->PackedVector2Array:
    var markers:=PackedVector2Array()
    if not is_instance_valid(landmarks):return markers
    if region in [3,4]:
        var at:Vector3=landmarks.main.position
        markers.append(Vector2(at.x,at.z))
        if region==4:
            at=landmarks.secondary.position
            markers.append(Vector2(at.x,at.z))
    return markers

func is_apron(p:Vector3)->bool:
    if preload("res://airfield/logistics.gd").on_tarmac(p):return true
    if p.x>=32 and p.x<260 and absf(p.z-1380.)<=18:return true
    if absf(p.x-140.)<=14.5 and absf(p.z)<1405:return true
    if p.x>=32 and p.x<155:
        for z in [640,-230,-940,-1380]:
            if absf(p.z-z)<18:return true
    if p.x>=154.5 and p.x<=420.5:
        if absf(p.z-598.5)<=291.5 or absf(p.z-39.5)<=134.5 or absf(p.z+407.)<=257:return true
    for v in strips:
        var dx:=p.x-v.x
        var dz:=p.z-v.y
        if absf(dx-110.)<14. and absf(dz)<1410.:return true
        if absf(dx-165.)<71. and absf(dz)<465.:return true
        if dx>=32 and dx<=123:
            for z in [-1380,-1240,-940,-230,640,1240,1380]:
                if absf(dz-z)<=15.5:return true
    return false

static func thumbnail(index:int)->Texture2D:
    return Registry.card(index)

func on_strip(p:Vector3)->bool:
    for origin in strips:
        if absf(p.x-origin.x)<=32.5 and absf(p.z-origin.y)<=1530.:return true
    return false

func _cell(x:float,z:float)->Vector2i:
    return Vector2i(floori(x/CELL),floori(z/CELL))

func roof_height(p:Vector2)->float:
    var height:=-INF
    var cell:=_cell(p.x,p.y)
    if _boxes.has(cell):
        for shape:AABB in _boxes[cell]:
            if p.x>=shape.position.x and p.x<=shape.end.x and p.y>=shape.position.z and p.y<=shape.end.z:
                height=maxf(height,shape.end.y)
    return height

func hit_structure(before:Vector3,after:Vector3)->bool:
    if minf(before.y,after.y)>_ceiling:return false
    var prev:=_cell(before.x,before.z)
    var next:=_cell(after.x,after.z)
    var b:=before+Vector3.UP*1.6
    var a:=after+Vector3.UP*1.6
    if is_instance_valid(ramp) and ramp.contact(b,a)>=0:return true
    for z in range(mini(prev.y,next.y),maxi(prev.y,next.y)+1):
        for x in range(mini(prev.x,next.x),maxi(prev.x,next.x)+1):
            var id:=Vector2i(x,z)
            if _boxes.has(id):
                for shape:AABB in _boxes[id]:
                    if shape.intersects_segment(b,a)!=null or shape.has_point(a):return true
    return false

func _register(pos:Vector3,dims:Vector3,marker:=true):
    if marker and dims.y>20 and dims.x>=12 and dims.z>=12:_roofs.append(Vector2(pos.x,pos.z))
    var shape:=AABB(pos-dims*.5,dims).grow(.6)
    var lo:=_cell(shape.position.x,shape.position.z)
    var hi:=_cell(shape.end.x,shape.end.z)
    _ceiling=maxf(_ceiling,shape.end.y)
    for k in range(lo.y,hi.y+1):
        for j in range(lo.x,hi.x+1):
            var key:=Vector2i(j,k)
            if not _boxes.has(key):_boxes[key]=[]
            _boxes[key].append(shape)

func setup(g):
    region=g.region
    _ground=g.ground_map
    _sun=g.world.get_node("Sun")
    _main_runway=g.world.get_node("Airfield/Runway")
    _rng.seed=74570+region
    _render=ShaderMaterial.new()
    _render.shader=Surface
    _render.set_shader_parameter("igneous",_ground.land.get_shader_parameter("flecks"))
    var cylinder:=CylinderMesh.new()
    cylinder.height=1.
    cylinder.radial_segments=9
    cylinder.rings=0
    var taper:=CylinderMesh.new()
    taper.height=1.
    taper.top_radius=0.
    taper.radial_segments=8
    taper.rings=0
    var peak:=CylinderMesh.new()
    peak.height=1.
    peak.top_radius=0.
    peak.radial_segments=4
    peak.rings=0
    var sphere:=SphereMesh.new()
    sphere.radial_segments=10
    sphere.rings=4
    _primitives=[BoxMesh.new(),cylinder,taper,peak,sphere]
    for i in 2:_strip(i)
    match region:
        0:_alpine()
        1:_polar()
        2:_desert()
        3:_archipelago()
        4:_coast()
    landmarks=preload("res://maps/landmarks.gd").new()
    add_child(landmarks)
    landmarks.build(self)
    preload("res://maps/districts.gd").new().build(self)
    _commit()
    _process(.6)

func _process(dt):
    if not _batch.is_empty():
        var cam:=get_viewport().get_camera_3d()
        if cam:_stream(Vector2(cam.position.x,cam.position.z))
    _last_dusk-=dt
    if _last_dusk>0.:return
    _last_dusk=.25
    if not is_instance_valid(_main_runway):return
    if _main_runway.material_override!=_last_material:
        _last_material=_main_runway.material_override
        for runway in _runways: runway.material_override=_last_material
    var dusk:=1.-smoothstep(.43,1.16,_sun.light_energy)
    if absf(dusk-_night)>.003:
        _render.set_shader_parameter("nocturnal",dusk)
        if city:city.material.set_shader_parameter("nocturnal",dusk)
        _night=dusk

func _height(x:float,z:float)->float:
    return _ground.ground_height(x,z)

func _rand(a:float,b:float)->float:
    return _rng.randf_range(a,b)

func _solid(p:Vector3,d:Vector3,tint:Color,style:=.0,kind:=0,rot:=Basis.IDENTITY):
    # Batch small objects separately so that cockpit detail need not be
    # drawn at 20 km, even with no occlusion culling on Android.
    var tree:=d.y<32. and d.x<32. and d.z<32. and style<.83
    var sector:=Vector4i(floori(p.x/5000.),floori(p.z/5000.),kind,int(tree))
    if not _batch.has(sector):_batch[sector]=[[],[]]
    var batch:Array=_batch[sector]
    batch[0].append(Transform3D(rot.scaled_local(d),p))
    batch[1].append(Color(tint,style))

func _beam(a:Vector3,b:Vector3,width:float,tint:Color,style:=0.):
    var delta:=b-a
    if delta.length_squared()<.001:return
    var up:=Vector3.UP if absf(delta.normalized().y)<.99 else Vector3.RIGHT
    _solid((a+b)*.5,Vector3(width,width,delta.length()),tint,style,0,Basis.looking_at(delta,up))

func _block(pos:Vector3,d:Vector3,tint:Color,style:=0.):
    _solid(pos,d,tint,style)
    _register(pos,d)

# Major silhouettes and the collision index are complete at launch.
# Send nearby dressing to the driver in small groups ahead of the visible range.
var _near:Array[Vector4i]=[]
var _eye:=Vector2.INF

func _commit():
    for key:Vector4i in _batch.keys():
        if key.w==0:_upload_sector(key)

func _stream(eye:Vector2):
    if _batch.is_empty():return
    if eye.distance_squared_to(_eye)>300.*300.:
        _eye=eye
        _near.clear()
        for key:Vector4i in _batch:
            var delta:Vector2=(Vector2(key.x+.5,key.y+.5)*5000.-eye).abs()-Vector2(2500,2500)
            if delta.max(Vector2.ZERO).length_squared()<7400.*7400.:_near.append(key)
        _near.sort_custom(func(a,b):
            var origin:=eye/5000.-Vector2(.5,.5)
            return Vector2(a.x,a.y).distance_squared_to(origin)>Vector2(b.x,b.y).distance_squared_to(origin))
    var budget:=700
    for i in mini(_near.size(),3):
        var key:Vector4i=_near.pop_back()
        budget-=_batch[key][0].size()
        _upload_sector(key)
        if budget<=0:break

func _upload_sector(key:Vector4i):
    var batch:Array=_batch[key]
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.use_colors=true
    mm.mesh=_primitives[key.z]
    mm.instance_count=batch[0].size()
    for i in mm.instance_count:
        mm.set_instance_transform(i,batch[0][i])
        mm.set_instance_color(i,batch[1][i])
    var node:=MultiMeshInstance3D.new()
    node.multimesh=mm
    node.material_override=_render
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if key.w==1:
        node.visibility_range_end=5200.
        node.visibility_range_end_margin=300.
    add_child(node)
    _batch.erase(key)

func _strip(index:int):
    var p:=Vector3(strips[index].x,0.,strips[index].y)
    var runway:=MeshInstance3D.new()
    runway.position=p
    runway.mesh=_main_runway.mesh
    runway.material_override=_main_runway.material_override
    runway.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(runway)
    _runways.append(runway)
    var body:=StaticBody3D.new()
    var collider:=CollisionShape3D.new()
    var surface:=BoxShape3D.new()
    surface.size=Vector3(65,1,3060)
    collider.shape=surface
    collider.position.y=-.38
    body.add_child(collider)
    runway.add_child(body)
    features[Registry.FIELDS[region][index]]=p
    _solid(p+Vector3(110,-.2,0),Vector3(28,.55,2820),Concrete)
    _solid(p+Vector3(110,.094,0),Vector3(.34,.012,2784),GOLD)
    _solid(p+Vector3(165,-.18,0),Vector3(142,.50,930),Concrete)
    for at in [-1380,-1240,-940,-230,640,1240,1380]:
        _solid(p+Vector3(65,-.13,at),Vector3(75,.44,31),Concrete)
        _solid(p+Vector3(65,.10,at),Vector3(86,.016,.43),GOLD)
    for z in range(-1500,1501,60):
        for dx in [-31,31]:
            _solid(p+Vector3(dx,.7,z),Vector3(1.6,.9,1.6),Color("b6eeff"),.95)
        _solid(p+Vector3(98,.42,clampi(z,-1380,1380)),Vector3(.9,.48,.9),Color("377bc7"),.95)
    var accent:Color=[Color("e88034"),Color("3990bd")][index]
    for direction in [-1,1]:
        for dx in range(-27,28,3):
            _solid(p+Vector3(dx,.52,1500*direction),Vector3(1.7,.6,1.7),Color("76e298"),.97)
        var a:=p+Vector3(208,0,320*direction)
        _block(a+Vector3.UP*10,Vector3(66,20,76),STEEL,.41)
        _solid(a+Vector3.UP*21,Vector3(69,2,79),accent)
        _solid(a+Vector3(-33.15,8,0),Vector3(.4,16,56),DARK)
        for z in range(-28,29,8):
            _solid(a+Vector3(-33.4,8,z),Vector3(.36,16,.20),STEEL)
    # Radio tower, service pumps and tanks.
    var tower:=p+Vector3(172,0,-140)
    _block(tower+Vector3.UP*18,Vector3(13,36,13),IVORY)
    _block(tower+Vector3.UP*40,Vector3(24,8,24),DARK,.65)
    _solid(tower+Vector3.UP*45,Vector3(25,2,25),accent)
    _beam(tower+Vector3.UP*45,tower+Vector3.UP*58,.6,STEEL)
    _solid(tower+Vector3.UP*58,Vector3(1.5,1.5,1.5),Color("ff3936"),1.)
    for j in 3:
        var tank:=p+Vector3(230,0,100+j*36)
        _solid(tank+Vector3.UP*10,Vector3(29,20,29),IVORY,.12,1)
        _solid(tank+Vector3.UP*15,Vector3(29.5,3,29.5),accent,0.,1)
        _register(tank+Vector3.UP*10,Vector3(27,20,27))
    for j in 4:
        var pad:=p+Vector3(165,.14,60*j-56)
        _solid(pad,Vector3(31,.08,31),accent,.1,1)
        _solid(pad+Vector3.UP*.08,Vector3(28,.11,28),Concrete,.1,1)
        _solid(pad+Vector3.UP*.16,Vector3(14,.05,2),IVORY)
        for dx in [-6,6]:
            _solid(pad+Vector3(dx,.16,0),Vector3(2,.05,13),IVORY)

func _site(x:float,z:float)->Vector3:
    return Vector3(x,_height(x,z),z)

func _cabin(p:Vector3,w:float,tint:Color,roof:Color):
    _block(p+Vector3.UP*(w*.12),Vector3(w,w*.75,w*.64),tint,.65)
    for sign_x in [-1,1]:
        _solid(p+Vector3(w*.275*sign_x,w*.605,0),Vector3(.63*w,.052*w,.76*w),roof,.30,0,Basis(Vector3.BACK,-.44*sign_x))
    _solid(p+Vector3(.28*w,.73*w,.15*w),Vector3(1,w*.26,1),tint)

func _beacon(p:Vector3):
    for i in 6:
        var w:=16.-i
        _solid(p+Vector3.UP*(i*8+4),Vector3(w,8,w),ORANGE if i%2 else IVORY,0.,1)
    _register(p+Vector3.UP*24,Vector3(11,48,11))
    _solid(p+Vector3.UP*49,Vector3(18,2,18),DARK,0.,1)
    _solid(p+Vector3.UP*53,Vector3(10,6,10),GOLD,.93,1)
    _solid(p+Vector3.UP*58,Vector3(16,6,16),ORANGE,.0,2)

func _ship(x:float,z:float,ice:=false):
    var p:=Vector3(x,-12,z)
    var d:=Vector3(36,16,134)
    _block(p+Vector3.UP*3,d,ORANGE if ice else DARK)
    _solid(p+Vector3(0,5,-70),Vector3(35,12,52),ORANGE if ice else DARK,0.,1)
    _block(p+Vector3(0,20,36),Vector3(31,18,31),IVORY,.67)
    _solid(p+Vector3(0,31,35),Vector3(35,5,36),STEEL,.72)
    _solid(p+Vector3(0,36,47),Vector3(12,10,8),DARK)
    _beam(p+Vector3(0,33,30),p+Vector3(0,48,30),1,IVORY)
    _solid(p+Vector3(0,49,30),Vector3(2,2,2),GOLD,.98)
    if ice:
        _solid(p+Vector3(0,12,-23),Vector3(32,2,32),GOLD,0.,1)
        _beam(p+Vector3(12,11,0),p+Vector3(22,25,-20),2,IVORY)
    else:
        for i in 5:
            for j in 4:
                var height:=_rng.randi_range(1,3)*4.
                _solid(p+Vector3((i-2)*6,11+height*.5,-54+18*j),Vector3(5.8,height,17),[ORANGE,STEEL,IVORY,POOL][(j+4*i)%4],.34)

func _alpine():
    var village:=_site(2980,-372)
    features["Сен-Мориц"]=village
    for i in 7:
        for j in 6:
            if i==3 or j==3:continue
            var p:=_site(village.x+61*(i-3)+_rand(-7,7),village.z+70*(j-3)+_rand(-8,8))
            _cabin(p,_rand(24,38),IVORY,[ORANGE,STEEL,DARK][i%3])
    _cabin(village,39.,IVORY,ORANGE)
    _block(village+Vector3(19,15,0),Vector3(13,47,13),IVORY,.66)
    _solid(village+Vector3(19,50,0),Vector3(23,26,23),STEEL,.32,3)
    # Alpine gondola follows actual ridge heights. Pylons raise their cable
    # above local maxima instead of cutting through the rising cliff.
    var prev:=Vector3.ZERO
    for i in 20:
        var x:=3440.+158*i
        var base:=_site(x,-1700)
        var top:=base
        for j in range(-90,91,20):
            top.y=maxf(top.y,_height(x+j,-1700))
        top.y+=42.
        _cable.append(top)
        _block((top+base)*.5,Vector3(5,top.y-base.y,5),STEEL)
        _solid(top,Vector3(8,3,33),DARK)
        if i>0:
            for j in [-12,12]:
                var off:Vector3=Vector3.BACK*j
                _beam(prev+off,top+off,1.1,DARK)
        if i==0 or i==19:_cabin(base,46,IVORY,DARK)
        prev=top
    features["Канатка"]=prev
    _ship(-1880,-2020)
    features["Паром"]=Vector3(-1880,-12,-2020)
    var dock:=Vector3(-870,-9,-1670)
    _block(dock,Vector3(386,4,20),Concrete)
    for i in 10:
        _solid(dock+Vector3(180-i*40,-25,0),Vector3(5,49,18),STEEL)
    _beacon(dock+Vector3(-183,2,0))
    features["Причал"]=dock

func _polar():
    var base:=_site(1180,-820)
    features["Полярная"]=base
    for j in 2:
        for i in 5:
            var p:=_site(base.x+i*58,base.z+j*120)
            _cabin(p,42.,ORANGE,IVORY)
            for x in [-16,16]:
                _solid(p+Vector3(x,23,0),Vector3(3,4,30),ORANGE)
    for i in 3:
        var p:=_site(base.x+i*112,base.z-98)
        _block(p+Vector3.UP*14,Vector3(34,40,34),ORANGE)
        _solid(p+Vector3.UP*47,Vector3(59,59,59),Color("e1e9ee"),.1,4)
        _register(p+Vector3.UP*47,Vector3(43,54,43))
    var largest:=0.
    for i in 480:
        var p:=_site(_rand(-3000,3500),_rand(-13700,-3920))
        if p.y> -31 or absf(p.x)<520:continue
        if absf(p.x-1800)<570 and absf(p.z+5080)<570:continue
        var w:=_rand(37,192)
        var h:=w*_rand(.02,.07)
        p.y=-12
        _solid(p,Vector3(w,h,w*.66),Color("c2dfe9"),.0,1,Basis(Vector3.UP,_rand(0,PI)))
        if i%8==0:
            h=w*_rand(.55,1.32)
            _solid(p,Vector3(w,h,w*.7),Color("98d0e7"),.1,1,Basis(Vector3.BACK,.24))
            _register(p,Vector3(.66*w,h,.54*w))
            for j in 4:
                _solid(p+Vector3(w*_rand(-.27,.27),h*.55,0),Vector3(w*.61,h*_rand(.34,.95),w*.68),Color("e3f7fa"),.1,2,Basis(Vector3.BACK,_rand(-.33,.33)))
            if h>largest:
                features["Айсберг"]=p
                largest=h
    for i in range(-9800,-3500,100):
        if _height(60,i)< -30:
            _ship(60,i,true)
            features["Ледокол"]=Vector3(60,-12,i)
            break

func _palm(p:Vector3):
    var top:=p+Vector3(_rand(-4,4),_rand(12,23),1.)
    _beam(p+Vector3.DOWN,top,1.7,Color("755534"))
    for j in 6:
        var dir:=Vector3.RIGHT.rotated(Vector3.UP,j*TAU/6.+_rand(-.2,.2))
        _solid(top+dir*4.,Vector3(10,1.8,3.8),Color("487332").lerp(Color("61853d"),_rand(.0,1.)),.0,4,Basis.looking_at(dir.cross(Vector3.UP),Vector3.UP))

func _bridge(x:float,y:float,z:float,span:float):
    var base:=Vector3(x,y,z)
    features["Виадук"]=base
    _block(base,Vector3(span,9,49),Concrete)
    # Segmented approaches keep vehicles visually connected to the banks.
    for sign_x in [-1,1]:
        var foot:=base+Vector3(span*.5*sign_x,0,0)
        var shore:=_site(foot.x+800.*sign_x,z)
        var prev:=foot
        for step in range(1,17):
            var point:=foot.lerp(shore,step/16.)
            var middle:=(point+prev)*.5
            var delta:=point-prev
            _solid(middle,Vector3(delta.length()+.4,9,49),Concrete,.0,0,Basis(Vector3.BACK,atan(delta.y/delta.x)))
            _register(middle,Vector3(absf(delta.x),10,49))
            if step%3==1:
                var bottom:=_site(prev.x,prev.z)
                if prev.y>bottom.y:_block((prev+bottom)*.5,Vector3(14,prev.y-bottom.y+3.,37),STEEL)
            prev=point
    for dz in [-21,21]:
        _solid(base+Vector3(0,5,dz),Vector3(span,2,1.6),GOLD,.92)
        var prev:=Vector3.ZERO
        for i in range(-15,16):
            var point:=base+Vector3(span*i/30.,0,dz)
            var deck:=point
            point.y+=24.+pow(absf(i/10.),2)*130. if absi(i)<=10 else 154.-(absi(i)-10)*27.
            if absi(i)==10:
                _block(Vector3(point.x,(point.y-150.)*.5,point.z),Vector3(21,point.y+160.,13),ORANGE)
                _solid(point+Vector3.UP*10,Vector3(4,4,4),Color("ff4940"),.94)
            _beam(deck,point,1.6,STEEL)
            if i> -15:_beam(prev,point,4.,ORANGE)
            prev=point

func _desert():
    for i in 3:
        var base:=_site(2130+490*i,1720+320*i)
        var w:=520.-98.*i
        if i==0:features["Пирамиды"]=base
        _solid(base,Vector3(w,w*.93,w),Color("d4a15f"),.44,3)
        _solid(base+Vector3.UP*(w*.44),Vector3(w*.12,w*.11,w*.12),GOLD,.39,3)
        for j in 6:
            var width:=w*.64*(1.-(j+1.)/6.)
            if width>0.:_register(base+Vector3.UP*(j+.5)*w*.078,Vector3(width,w*.078,width))
    features["Оазис"]=Vector3(4800,-12,-5600)
    for i in 640:
        var p:=_site(_rand(2990,6520),_rand(-6680,-4460))
        if p.y> -10 and p.y<19:_palm(p)
    var hub:=_site(1750,-1720)
    features["Гелиос"]=hub
    _block(hub+Vector3.UP*91,Vector3(24,209,24),IVORY)
    _solid(hub+Vector3.UP*203,Vector3(39,30,39),GOLD,.95,1)
    for ring in range(1,7):
        for i in ring*11:
            var offset:=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/(ring*11.))*ring*49
            var p:=_site(hub.x+offset.x,hub.z+offset.z)
            _solid(p+Vector3.UP*8,Vector3(2,16,2),DARK)
            _panels.append(p+Vector3.UP*16)
    var z:=-2200.
    var x:=-8050.-1720.*sin(.00058*z)-310.*cos(.00155*z)
    var y:=maxf(_height(x+940,z),_height(x-940,z))
    _bridge(x,maxf(130,y+4),z,1950.)

func _archipelago():
    var p:=Vector3(-9660,1375,-8610)
    features["Кальдера"]=p
    _solid(p,Vector3(1100,4,1090),Color("fb531b"),.805,1)
    for i in 32:
        var s:=_rand(23,150)
        _solid(p+Vector3(_rand(-361,361),1,_rand(-402,402)),Vector3(s,s*.17,s*.54),Color("3c2826"),.2,1,Basis(Vector3.UP,_rand(.0,PI)))
    _register(p,Vector3(660,3,670))
    var light:=_site(9900,-7800)
    for i in 1200:
        var a:=_rand(0,TAU)
        var r:=_rand(.68,1.04)
        var point:=_site(7000+cos(a)*3750*r,-7000+sin(a)*2780*r)
        if point.x>9400 and point.z< -7500 and point.y>light.y:light=point
        if point.y> -7 and point.y<35:_palm(point)
    _beacon(light)
    features["Маяк"]=light
    features["Атолл"]=Vector3(7000,-12,-7000)
    for i in 16:
        var yacht:=Vector3(_rand(5550,8450),-12,_rand(-8010,-5700))
        _solid(yacht,Vector3(9,7,30),IVORY,.0,4)
        _beam(yacht,yacht+Vector3.UP*34,.7,DARK)
        _solid(yacht+Vector3(0,19,4),Vector3(2,28,18),GOLD if i%4==0 else IVORY,.0,3)
    var rig:=Vector3(4200,33,-690)
    features["Платформа"]=rig
    _block(rig,Vector3(147,10,129),STEEL)
    for dx in [-57,57]:
        for dz in [-45,45]:
            _block(rig+Vector3(dx,-29,dz),Vector3(21,56,21),ORANGE)
            _beam(rig+Vector3(dx*.42,0,dz*.51),rig+Vector3(0,146,0),6,GOLD)
    _solid(rig+Vector3.UP*145,Vector3(17,9,17),ORANGE,.96)
    _block(rig+Vector3(49,25,0),Vector3(32,42,90),IVORY,.68)
    _ship(4750,-690)

func _coast():
    var zbridge:=-2320.
    var xbridge:=6230.+.25*zbridge+480.*cos(zbridge*.00044)
    _bridge(xbridge,102.,zbridge,1970.)
    city=preload("res://maps/coast/city.gd").new()
    city.build(self)
    var arena:=_site(2960,1970)
    features["Арена"]=arena
    _solid(arena,Vector3(520,25,440),DARK)
    _solid(arena+Vector3.UP*13,Vector3(214,1,132),Color("457748"))
    _solid(arena+Vector3.UP*14,Vector3(2,.25,132),IVORY)
    for i in 28:
        var a:=TAU*i/28.
        var segment:=arena+Vector3(207*cos(a),0,164*sin(a))
        var basis:=Basis(Vector3.UP,-a)
        _solid(segment+Vector3.UP*26,Vector3(89,66,54),IVORY,.64,0,basis)
        _solid(segment+Vector3.UP*62,Vector3(114,8,56),POOL,.98,0,basis)
        _register(segment+Vector3.UP*26,Vector3(61,74,63))
    for i in [-1,1]:
        for j in [-1,1]:
            var lamp:=arena+Vector3(165*i,0,116*j)
            _beam(lamp,lamp+Vector3.UP*91,4,STEEL)
            _solid(lamp+Vector3.UP*91,Vector3(28,16,6),IVORY,.95)
    var quay:=Vector3(10420,7,7020)
    features["Порт"]=quay
    _block(quay,Vector3(416,50,878),DARK)
    for i in 6:
        var p:=quay+Vector3(160,20,130*i-330)
        _block(p+Vector3.UP*45,Vector3(14,101,17),GOLD)
        _solid(p+Vector3(47,93,0),Vector3(189,11,16),GOLD)
        _beam(p+Vector3(132,93,0),p+Vector3(132,41,0),1.2,DARK)
        for j in 8:
            _solid(p+Vector3(-38*j-23,12,0),Vector3(27,14,100),[ORANGE,IVORY,POOL][(i+j)%3],.38)
    _ship(10688,7110)
