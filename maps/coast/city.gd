extends RefCounted
## Meridian Bay. Blocks share the 236 m street grid baked into the survey.
## Major silhouettes, street dressing and palms are culled independently.
const Kit=preload("res://cockpit/shell.gd")
const Facade=preload("res://maps/coast/facade.gdshader")
const BAY=Vector2(3850,-2940)
const BANK=Vector2(7760,-1850)
const OLD=Vector2(8950,-5640)
const Y=Vector3.UP
const X=Vector3.RIGHT
const Z=Vector3.BACK
const CHALK=Color("f6ead6")
const INK=Color("253443")
const POOL=Color("35c9cf")
const PINK=Color("ff5289")
const BLUE=Color("60eef4")
const AMBER=Color("ffc466")
const SLAB=Color("82786c")
const METAL=Color("495561")
const GLASS=[Color("39758b"),Color("788ea1"),Color("668694"),Color("19394f"),Color("537e7f"),Color("779caa")]
const PASTEL=[Color("efdcc8"),Color("f49e86"),Color("a7ded9"),Color("efbb65"),Color("d9b5b4"),Color("f4d0aa")]
const ROOF=[Color("eadbc2"),Color("8199ab"),Color("bac2c8"),Color("cc996e"),Color("afb3ad")]
const MESH_SIZE=236.
var rng:=RandomNumberGenerator.new()
var r
var material:=ShaderMaterial.new()
var batches:Dictionary={}
var buildings:=0
var ruins:=0
var palms:=0
var lots:=0
var high:=0.
var _tree:Mesh
var _box:=BoxMesh.new()
var _drum:=CylinderMesh.new()

func build(world):
    r=world
    var started:=Time.get_ticks_msec()
    rng.seed=624719
    material.shader=Facade
    _drum.radial_segments=12
    _drum.rings=0
    _drum.height=1.
    _tree=_palm_mesh()
    for i in range(6,46):
        for j in range(-34,11):
            _quarter(i,j)
    _boardwalk()
    _harbour()
    _streets()
    _upload()
    print("[Meridian] blocks=",lots," buildings=",buildings," ruins=",ruins," palms=",palms," build_ms=",Time.get_ticks_msec()-started)

func _f(a:float,b:float)->float:return rng.randf_range(a,b)
func _tone(palette:Array)->Color:return palette[rng.randi_range(0,palette.size()-1)]

func _piece(p:Vector3,s:Vector3,c:Color,style:=.0,mesh:=0,angle:=Basis.IDENTITY):
    # The low-rise pieces and palms use smaller neighbourhood batches.
    var distant:=mesh!=2 and (s.y>31. or style>.49 and s.y>13. or s.x>145. or p.y>165.)
    var tile:=4720. if distant else 2360.
    var key:=Vector4i(floori(p.x/tile),floori(p.z/tile),mesh,int(distant))
    if not batches.has(key):batches[key]=[[],[]]
    var batch:Array=batches[key]
    batch[0].append(Transform3D(angle.scaled_local(s),p))
    batch[1].append(Color(c,style))

func _upload():
    var node:=Node3D.new()
    node.name="Meridian"
    r.add_child(node)
    for key:Vector4i in batches:
        var batch:Array=batches[key]
        var mm:=MultiMesh.new()
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.mesh=[_box,_drum,_tree][key.z]
        mm.use_colors=true
        mm.instance_count=batch[0].size()
        for i in mm.instance_count:
            mm.set_instance_transform(i,batch[0][i])
            mm.set_instance_color(i,batch[1][i])
        var obj:=MultiMeshInstance3D.new()
        obj.multimesh=mm
        obj.material_override=material
        obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        obj.visibility_range_end=29200. if key.w else 3350. if key.z==2 else 6200.
        obj.visibility_range_end_margin=260.
        node.add_child(obj)
    batches.clear()

func _shell(p:Vector3,s:Vector3,c:Color,style:float,marker:=true,mesh:=0):
    var at:=p+Y*s.y*.5
    _piece(at,s,c,style,mesh)
    var bounds:=s*Vector3(.88,1,.88) if mesh==1 else s
    r._register(at,bounds,marker)
    buildings+=1

func _quarter(i:int,j:int):
    var cx:=i*MESH_SIZE+6.
    var cz:=j*MESH_SIZE+6.
    var at:=Vector2(cx,cz)
    var d:=at.distance_to(BAY)
    var e:=at.distance_to(BANK)
    var ruin:=at.distance_to(OLD)
    # Bridge approaches, stadium, neighbouring airfields and mission sites.
    if absf(cz+5100.)<169. and absf(cx-4640.)<1020.:return
    if absf(cz+2320.)<148. and absf(cx-5900.)<1950.:return
    if absf(cz-1970.)<390. and absf(cx-2960.)<430.:return
    if absf(cz+8250.)<665. and absf(cx-2250.)<695.:return
    var p:Vector3=r._site(cx,cz)
    if p.y<.1 or p.y>24.:return
    var lo:=p.y
    var hi:=p.y
    for x in [-96,96]:
        for z in [-96,96]:
            var floor_y:float=r._height(cx+x,cz+z)
            lo=minf(lo,floor_y)
            hi=maxf(hi,floor_y)
    if lo< -5. or hi-lo>6.:return
    var center:=maxf(0.,1.-d/1960.)
    var east:=maxf(0.,1.-e/1490.)
    var prime:=maxf(center,east)
    var broken:=ruin<1020.+_f(-148,135)
    var resort:=absf(cx-6230.-.25*cz-480.*cos(cz*.00044))<1230. or (cx>7580. and cz>570.)
    var park:=not broken and rng.randf()<.12 and prime<.72
    lots+=1
    var tone:=Color("748862") if park else Color("625e58") if broken else _tone([Color("bfb2a3"),Color("868f80"),Color("879b85"),Color("aab1af")])
    p.y=hi+.29
    var depth:=p.y-lo+1.7
    _piece(p-Y*depth*.5,Vector3(195,depth,195),tone,.4)
    if broken:
        _ruin(p)
        if i==38 and j== -24:r.features["Руины квартала"]=p
    elif park:
        _piece(p+Y*.12,Vector3(87,.3,23),CHALK)
        _piece(p+Y*.33,Vector3(82,.22,19),POOL,.9)
        for k in 6:_palm(p+Vector3(_f(-80,80),0,_f(26,84)*(-1 if k%2 else 1)))
    elif prime>.23 or (rng.randf()<.068 and minf(d,e)<3550):
        _skyscraper(p,prime,i==16 and j== -12)
    elif resort or (i>26 and j%5==1):
        _hotel(p)
        if i==35 and j==5:r.features["Пальмовый бульвар"]=p
    else:
        _suburb(p,prime)
    if not broken and (i%5==0 or resort or j%7==0):
        for edge in [-1,1]:
            _palm(p+Vector3(92*edge,0,_f(-83,83)))

func _skyscraper(p:Vector3,density:float,spire:bool):
    var height:=_f(75,153)+_f(100.,268.)*density
    if spire:height=441.
    var width:=_f(62.,104.)
    var facade:=_tone(GLASS)
    var neon:=_tone([PINK,AMBER,BLUE])
    var main:=p-X*17.
    var podium:=_f(11.,23.)
    var style:=.766 if neon==BLUE else .722 if neon==PINK else .66
    var shape:=rng.randi_range(0,3) if not spire else 1
    _shell(p,Vector3(149,podium,147),_tone(ROOF),.56,false)
    _piece(p+Y*(podium+.8),Vector3(150,1.6,148),Color("b1b1b3"))
    main+=Y*(podium+1.6)
    var drum:=int(shape==2)
    if drum:style=.627
    var depth:=width if drum else width*.83
    _shell(main,Vector3(width,height,depth),facade,style,true,drum)
    var top:=main+Y*height
    var cap:=width
    if shape==1 or shape==2:
        for tier in (3 if spire else 1):
            _piece(top+Y*.85,Vector3(cap+1.,1.7,depth+1.),neon,.98,drum)
            cap*=.73
            depth*=.76
            var y:=height*.139
            _shell(top,Vector3(cap,y,depth),facade.lightened(.11),.627 if drum else .68,false,drum)
            top+=Y*y
    if shape==0 or shape==3:
        # Projecting white cornices and a vertical shaft give southern towers
        # a very different silhouette from the setback crowns across the bay.
        var edge:=X*(width*.5+3.)
        _piece(main-edge+Y*height*.43,Vector3(6.,height*.86,depth*.77),Color("abc2c4"),.57)
        _piece(main-edge+Y*height*.85,Vector3(8.,1.5,depth*.79),neon,.98)
        for tier in range(1,6 if shape==0 else 4):
            _piece(main+Y*height*(tier*.155),Vector3(width+6.,2.8,depth+6.),Color("c5cecc"))
    if shape==2:
        for tier in range(1,5):
            _piece(main+Y*height*(tier*.20),Vector3(width+3.,2.2,depth+3.),CHALK,.14,1)
    if shape==3:
        for sign_x in [-1.,1.]:
            _piece(main+Vector3(sign_x*(width*.5+1.),height*.5,0),Vector3(4.,height+4.,11),CHALK)
    _piece(top+Y*1.35,Vector3(cap+1.,2.7,depth+1.),neon,.98,drum)
    _piece(top+Y*2.85,Vector3(cap,.36,depth),Color("757e84"),.11,drum)
    _shell(top+Y*2.7,Vector3(cap*.51,8.,depth*.51),METAL,.13,false,drum)
    if top.y>high:
        high=top.y
        r.features["Шпиль"]=p
    if spire or height>244.:
        var spire_h:=78. if spire else 28.
        _piece(top+Y*(10.+spire_h*.5),Vector3(2.,spire_h,2.),INK)
        _piece(top+Y*(10.+spire_h),Vector3(3.,3.,3.),PINK,.99)
        r._register(top+Y*(10.+spire_h*.5),Vector3(2,spire_h,2),false)
    if width<79.:
        var annex:=Vector3(54.,podium+1.6,0.)
        _shell(p+annex,Vector3(29.,height*.43,87.),CHALK,.55,false)
        _piece(p+annex+Y*(height*.43+.65),Vector3(30.,1.3,88.),neon,.96)
    else:
        _piece(p+Vector3(58.,podium+2.,0.),Vector3(25.,1.,93.),POOL,.895)

func _hotel(p:Vector3):
    var h:=_f(25.,81.)
    var accent:=_tone([BLUE,PINK,AMBER])
    var plaster:=_tone(PASTEL)
    var base:=p-Z*38.
    if rng.randf()<.36:
        # Stepped apartments with a courtyard pool.
        for sign_x in [-1,1]:
            var origin:Vector3=p+X*sign_x*58.
            var floors:=h*(1. if sign_x==1 else 1.6)
            _shell(origin,Vector3(53.,floors,128.),plaster,.54,sign_x==1)
            _piece(origin+Y*(floors+1.),Vector3(54.,2.,129.),Color("dad7c5"))
            for k in range(1,5):
                _piece(origin+Y*(floors*k*.197),Vector3(59.,1.37,132.),CHALK)
        _piece(p+Y*.23,Vector3(41.,.65,109.),POOL,.88)
        return
    _shell(base,Vector3(143,h,64),plaster,.54)
    _piece(base+Y*(h+.85),Vector3(148,1.7,65),CHALK)
    _piece(base+Y*(h+2.6),Vector3(147,1.85,64),accent,.964)
    _piece(base+Y*(h+3.68),Vector3(146.,.5,63.),Color("b9a79c"))
    _piece(base+Y*(h+7.),Vector3(51.,7.,37.),Color("9bafa9"),.51)
    _shell(p+Vector3(-56,0,38),Vector3(32,h*.46,85),plaster,.55,false)
    _piece(p+Vector3(16,.21,39),Vector3(95,.54,57),CHALK,.2)
    _piece(p+Vector3(16,.65,39),Vector3(88,.5,49),POOL,.899)
    for k in [-1,1]:
        _piece(base+Vector3(k*57,h*.52,32.4),Vector3(5.,h*1.04,3.),accent,.985)
        _palm(p+Vector3(k*39.+16.,0.,78.))

func _suburb(p:Vector3,density:float):
    var hue:=_tone(PASTEL)
    var count:=rng.randi_range(2,4)
    for k in count:
        var q:=p+Vector3(-47.+94.*(k%2),0,-47.+94.*floorf(k*.5))
        var size:=Vector3(_f(40,77),_f(14,62)+density*74.,_f(40,76))
        _shell(q,size,hue.lerp(_tone(ROOF),_f(.0,.95)),.56,k==0)
        if rng.randf()>.4:
            _piece(q+Y*(size.y+.77),Vector3(size.x+2,1.54,size.z+2),_tone(ROOF))
            _piece(q+Y*(size.y+3.),Vector3(size.x*.37,3.,size.z*.54),METAL)
    if count<4:_palm(p+Vector3(42.,0.,45.))

func _ruin(p:Vector3):
    ruins+=1
    # Concrete lift core, offset fragments, exposed floor plates and columns.
    var shell:=p+Vector3(_f(-19,13),0,_f(-14,18))
    var storeys:=rng.randi_range(3,10)
    var y:=storeys*6.8
    var flip:=1. if ruins%3==0 else -1.
    shell.x=p.x+flip*(shell.x-p.x)
    var intact:=shell+X*flip*28.
    var color:=SLAB.darkened(_f(0.,.26))
    _shell(intact,Vector3(32,y+_f(3.,16.),66),color,.807)
    _shell(shell+Vector3(1,0,-23),Vector3(24,y*.65,20),color,.815,false)
    var lost:=rng.randi_range(1,storeys-1)
    for k in storeys:
        var fractured:=k>lost
        var span:=_f(24,43) if fractured else _f(60,73)
        var at:=shell+Vector3((14.-span*.5)*flip,4.6+k*6.8,0.)
        var size:=Vector3(span,1.1,_f(42,59) if fractured else 66.)
        _piece(at,size,SLAB.lightened(.14))
        r._register(at,size,false)
        if k==lost or k==storeys-1:
            var corner:=at+Vector3((-span*.5+3.)*flip,0,size.z*.5-5.)
            _piece(corner+Y*2.7,Vector3(13,.91,9.),SLAB,.0,0,Basis(Z,-.61))
    for k in 5:
        var column:=shell+Vector3(-42*(k%2)*flip,0,(k%3-1)*25)
        var height:=lost*6.8+5. if k%2 else y+2.
        _shell(column,Vector3(2.4,height,2.4),color,.22,false)
        _piece(column+Y*(height+2.),Vector3(.32,4.8,.32),INK)
    # A secondary broken tenement with a sloping roof slab.
    var flank:=p+Vector3(70.*flip,0.,_f(-51.,51.))
    var rise:=_f(18.,51.)
    _shell(flank,Vector3(23.,rise,33.),Color("ac9b8a"),.809,false)
    var lid:=flank+Y*(rise+.9)
    _piece(lid,Vector3(34.,2.5,43.),SLAB,.23,0,Basis(X,.411))
    _piece(lid+Vector3(0,8.,-15.),Vector3(19.,3.,5.),INK)
    for k in 14:
        var fragment:=p+Vector3(_f(-81.,81.),0,_f(-84.,84.))
        if absf(fragment.z-shell.z)<35.:fragment.z=p.z+67.
        var size:=Vector3(_f(7.,23.),_f(2.,11.),_f(10.,28.))
        _piece(fragment,size,_tone([SLAB,INK,color]),0.,0,Basis(Y,_f(0.,PI))*Basis(X,_f(-.83,1.11)))
        r._register(fragment,size*.86,false)

func _palm_mesh()->ArrayMesh:
    var k:=Kit.new()
    var crown:=Vector3(1.75,16,0.)
    var joint:=Vector3(1.,8.,.1)
    k.tube(-Y,joint,.79,.53,Color("94704c"),5,false)
    k.tube(joint,crown,.53,.42,Color("9d7450"),5,false)
    for i in 9:
        var branch:=X.rotated(Y,2.4*i)
        var broad:=branch.cross(Y)*1.44
        var stem:=crown+branch*3.7+Y*(1.3+i*.25)
        var tip:=crown+branch*(10.-i*.48)+Y*(-4.+i*1.04)
        var right:=stem+broad
        var left:=stem-broad
        var middle:=stem+Y*.71
        var leaf:Color=[Color("3c773e"),Color("539144"),Color("79a83e")][i%3]
        k.cap(crown,right,middle,Y,leaf)
        k.cap(crown,middle,left,Y,leaf.lightened(.09))
        k.cap(middle,right,tip,Y,leaf)
        k.cap(middle,tip,left,Y,leaf.darkened(.07))
        # The underside needs to stay visible from street level.
        k.cap(crown,left,right,-Y,leaf.darkened(.18))
        k.cap(right,left,tip,-Y,leaf.darkened(.2))
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=k.v
    arrays[Mesh.ARRAY_NORMAL]=k.n
    arrays[Mesh.ARRAY_COLOR]=k.c
    arrays[Mesh.ARRAY_INDEX]=k.ix
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    return mesh

func _palm(p:Vector3):
    palms+=1
    _piece(p,Vector3.ONE*_f(.76,1.49),Color.WHITE,0.,2,Basis(Y,_f(.0,TAU)))

func _harbour():
    # A viaduct from the original cargo pier to the mainland.
    var jetty:=Vector3(10420,28.,6581.)
    var land:Vector3=r._site(9670.,4200.)
    for j in 17:
        var a:=jetty.lerp(land,j/17.)
        var b:=jetty.lerp(land,(j+1.)/17.)
        var axes:=Basis.looking_at(b-a,Y)
        _piece((a+b)*.5,Vector3(37.,7.,a.distance_to(b)+.01),METAL,.1,0,axes)
        _piece((a+b)*.5+Y*4.,Vector3(1.4,.42,a.distance_to(b)),AMBER,.97,0,axes)
        for slice in 5:
            var sample:=a.lerp(b,(slice+.5)/5.)
            r._register(sample,Vector3(39.,7.,(a.z-b.z)/5.),false)
        if j%2==0:
            var height:=a.y+21.
            _shell(a-Y*height,Vector3(13.,height,12.),METAL,.13,false)
    var at:=Vector3(11020,-9.,5700.)
    r.features["Марина"]=at
    # Promenade projects from the viaduct and steps down to the marina.
    _shell(at+Vector3(-317,-17,0),Vector3(714,17,32),SLAB,.33,false)
    var pier_head:=Vector3(10443,-9.,5700.)
    var access:=jetty.lerp(land,(6581.-5700.)/(6581.-4200.))+Y*3.
    _piece((pier_head+access)*.5,Vector3(14.,2.,pier_head.distance_to(access)),SLAB,.2,0,Basis.looking_at(pier_head-access,Y))
    for j in 12:
        var sample:=pier_head.lerp(access,(j+.5)/12.)
        r._register(sample,Vector3((pier_head.x-access.x)/12.,5.,14.),false)
    for k in range(-2,3):
        var pier:=at+X*(k*124.-260.)
        _piece(pier-Y*2.,Vector3(11,2,389),CHALK)
        for j in [-1,1]:
            for t in 4:
                var a:=pier+Vector3(j*17.,-3.,46.+t*40.)
                _piece(a,Vector3(9.,6.,31.),CHALK,0.,1)
                _piece(a+Y*4.,Vector3(7.,2.8,13.),POOL,.7)
                _piece(a+Y*15.,Vector3(.51,31.,.5),CHALK)
                r._register(a,Vector3(8,10,26),false)
    # Cruise ship with tiered promenade decks, funnels and lifeboats.
    var vessel:=Vector3(11155,-11.5,5890.)
    _shell(vessel-Y*7.,Vector3(57.,21.,335.),INK,.16,true,1)
    for j in 5:
        var center:=vessel+Vector3(0,12.+j*8,j*4.)
        var length:=281.-j*25.
        _shell(center,Vector3(46.-j*1.8,7.8,length),CHALK,.58,false)
        _piece(center+Y*8.,Vector3(49.-j*1.8,.88,length+.5),CHALK)
    for k in [-1,1]:
        _shell(vessel+Vector3(0.,52.,15.+k*21.),Vector3(19,22,17),PINK,.16,false,1)
        for j in 10:
            _piece(vessel+Vector3(k*24.,27.,-102.+j*21.),Vector3(5.,4.,15.),AMBER,.04,1)
    # Connect the three warehouses and the original container quay.
    _shell(Vector3(10215.,-20.,7040.),Vector3(78.,32.,756.),METAL,.15,false)
    for j in 3:
        var dock:=Vector3(10050.,-9.,6800.+j*261)
        _shell(dock-Y*12.,Vector3(336.,32.,221.),METAL,.17,false)
        _shell(dock+Y*20.,Vector3(118.,51.,179.),_tone(ROOF),.55)
        for k in 3:
            _shell(dock+Vector3(101.,20.,-66.+k*62.),Vector3(52.,32.,52.),CHALK,.22,false,1)

func _streets():
    # Follow the same terrain triangles as the flight model. Cheap city-wide
    # distant streets are in the terrain shader, with near markings here.
    var road:=Kit.new()
    for north in [true,false]:
        for lane in ([8,11,14,18,24,29,33,36,39,42] if north else [-30,-26,-20,-16,-12,-6,-2,2,6,9]):
            var mid:float=236.*lane+124.
            var start:=-7900. if north else 1320.
            var end:=2500. if north else 10650.
            var axis:=Z if north else X
            var side:=X if north else Z
            var from:=side*mid+axis*start
            var previous:Vector3=r._site(from.x,from.z)
            for k in range(1,ceili((end-start)/52.)):
                var to:=from+axis*(k*52.)
                var point:Vector3=r._site(to.x,to.z)
                if minf(previous.y,point.y)>0. and absf(previous.y-point.y)<1.9 and point.y<16.:
                    var dir:=side*-12. if north else side*12.
                    road.quad(previous-dir+Y*.36,previous+dir+Y*.36,point+dir+Y*.36,point-dir+Y*.36,Color.WHITE)
                previous=point
    var shader:=ShaderMaterial.new()
    shader.shader=preload("res://maps/coast/roads.gdshader")
    var ribbon:=road.finished(r,"PalmAvenues",shader)
    ribbon.visibility_range_end=10200.


func _boardwalk():
    # Follow the river bank, including its eroded indentations. Find a point
    # on the actual shoreline for every walkway station so the route won't
    # sit above the water when the channel curves.
    for side in [-1,1]:
        var last:=Vector3.ZERO
        for z in range(-7420,2470,35):
            var x:=6230.+.25*z+480.*cos(z*.00044)
            var lo:=0.
            var hi:=972.
            for j in 8:
                var sample:float=(lo+hi)*.5
                if r._height(x+sample*side,z)<-6.:lo=sample
                else:hi=sample
            var point:=Vector3(x+hi*side,-4.,z)
            # Existing bridges cross this walkway overhead.
            if last!=Vector3.ZERO:
                var delta:=point-last
                var axes:=Basis.looking_at(delta,Y)
                var mid:=(last+point)*.5
                _piece(mid-Y*6.,Vector3(18.,12.,delta.length()+4.),Color("bbad94"),0.,0,axes)
                _piece(mid-X*side*6.8+Y*.46,Vector3(1.,1.,delta.length()+1.),AMBER,.99,0,axes)
                r._register(mid-Y*5.,Vector3(absf(delta.x)+9.,10.,delta.z),false)
            last=point
            if absf(z+5100.)<80. or absf(z+2320.)<90.:continue
            _palm(point+X*side*3.)
            if rng.randf()<.22:
                var kiosk:Vector3=r._site(point.x+34.*side,point.z)
                if kiosk.y>=-5.:
                    _shell(kiosk-Y*4.,Vector3(15,9,13),_tone(PASTEL),.56,false)
                    _piece(kiosk+Y*5.45,Vector3(19.,1.,16.),_tone([AMBER,CHALK,POOL]))
    # Observation wheel at the end of a pier. Its collision follows the
    # rim instead of sealing off the entire rectangle around the landmark.
    var hub:=Vector3(6690,105,730)
    var channel:=6230.+.25*hub.z+480.*cos(hub.z*.00044)
    hub.x=channel+374.
    var radius:=92.
    _shell(Vector3(hub.x,-33.,hub.z),Vector3(67.,38.,222.),METAL,.22,false)
    var pier_end:=hub.x+40.
    while pier_end<hub.x+520. and r._height(pier_end,hub.z)< -1.:pier_end+=8.
    var span:=pier_end-hub.x
    _shell(Vector3(hub.x+span*.5,-13.,hub.z),Vector3(span,18.,24.),SLAB,.08,false)
    _piece(Vector3(hub.x+span*.5,-3.,hub.z),Vector3(span,1.3,1.),AMBER,.98)
    for k in [-1,1]:
        var booth:=Vector3(hub.x+17.,5.,hub.z+86.*k)
        _shell(booth,Vector3(19,8,21),CHALK,.55,false)
        _piece(booth+Y*8.6,Vector3(21.,1.4,22.),PINK,.99)
    for j in 6:
        var boat:=Vector3(hub.x-61.,-11.,hub.z+(j-3)*34.)
        _piece(boat,Vector3(15,6,24),_tone([CHALK,POOL,AMBER]),.13,1)
        _piece(boat+Y*3.1,Vector3(8.,3.,15.),CHALK)
        _piece(boat+Y*12.,Vector3(.58,21.,.58),CHALK)
        r._register(boat,Vector3(13.,12.,21.),false)
    for side in [-1,1]:
        var ring:Vector3=hub+X*side*8.
        for leg in [-1,1]:
            var foot:=Vector3(hub.x+22.*side,5.,hub.z+leg*63.)
            r._beam(foot,ring,6.,CHALK)
        for j in 36:
            var u:=Y.rotated(X,j*TAU/36.)
            var v:=Y.rotated(X,(j+1)*TAU/36.)
            r._beam(ring+u*radius,ring+v*radius,2.1,PINK if side==1 else BLUE,.98)
            if j%2==0:
                r._beam(hub,ring+u*radius,1.2,CHALK)
                if side==1:
                    _piece(hub+u*radius,Vector3(22.,7.,6.),Color("7eabb4"),.55)
                    _piece(hub+u*radius+Y*4.,Vector3(24.,1.5,7.),AMBER,.98)
            if side==1:
                var mid:=hub+radius*(u+v)*.5
                r._register(mid,Vector3(19.,absf(u.y-v.y)*radius+4.,absf(u.z-v.z)*radius+4.),false)
    _piece(hub,Vector3(21,27,21),CHALK,.1,1,Basis(Z,PI*.5))
    r._register(hub,Vector3(27,21,21),false)
