extends RefCounted
## Low draw-call scenery. Three batches per block, shared across every sortie.
const Kit=preload("res://cockpit/shell.gd")
const Y:=Vector3.UP
const X:=Vector3.RIGHT
const Z:=Vector3.BACK
const DARK:=Color("343b3c")
const GLASS:=Color("304854")
const PALE:=Color("c4c0ac")
const LINE:=Color("dab059")
const RED:=Color("ac502e")
var road=Kit.new()
var body=Kit.new()
var lamps=Kit.new()
var ruin=Kit.new()
var rng:=RandomNumberGenerator.new()
var steel:=Color("646e60")
var bounds:Array[AABB]=[]

func _foot(at:Vector3,w:float,h:float,d:float):
    bounds.append(AABB(at-Vector3(w/2,0,d/2),Vector3(w,h,d)))
    road.box(at+Y*.1,Vector3(w+5,.2,d+5),Color("393a36"))

func _arch(a:Vector3,width:float,d:float):
    _foot(a,width,25,d)
    var rx:=width*.5
    var e:=a+Y*6.
    body.box(e,Vector3(width,12,d),steel)
    var curve:PackedVector3Array=[]
    for j in 17:
        var angle:=PI*j/16.
        var q:=e+Vector3(rx*cos(angle),7.+14.*sin(angle),0)
        curve.append(q)
        if j==0:continue
        var p:=curve[j-1]
        var s:=Z*(d*.5)
        body.quad(p-s,p+s,q+s,q-s,steel.lightened(.11 if j%3 else .07))
        for t in [-1,1]:
            body.quad(p+s*t,q+s*t,Vector3(q.x,a.y,q.z)+s*t,Vector3(p.x,a.y,p.z)+s*t,steel.darkened(.17))
        for k in 6:
            var f:=s*(k*.4-1.)
            body.beam(p+f,q+f,.62,.55,steel.darkened(.33))
    var front:=a+Z*(d*.5)
    body.box(front+Y*9,Vector3(width*.79,18,1.3),DARK)
    for j in 8:
        var p:=front+X*((j-3.5)*width*.094)+Z
        body.box(p+Y*8.6,Vector3(width*.091,17,.4),steel.darkened(.27))
        body.box(p+Y*14.+Z*.3,Vector3(width*.071,2,.25),GLASS)
    body.box(front+Y*20,Vector3(width*.8,.7,3),PALE)
    lamps.box(front+Y*19+Z*1.3,Vector3(6,.65,.65),Color("ffc170"))
    for side in [-1,1]:
        body.box(front+X*side*rx*.84+Y*4,Vector3(1.,8,1.5),LINE)
    for i in 5:ruin.beam(a+Vector3(-rx,2,i*9-19),a+Vector3(rx*.25,8.+i,i*9-19),1,1,DARK)

func _tower(a:Vector3):
    _foot(a,14,54,14)
    body.box(a+Y*19,Vector3(12,38,12),PALE.darkened(.17))
    body.box(a+Y*21,Vector3(13,28,5),DARK)
    for h in range(5,37,5):
        body.box(a+Y*h,Vector3(5,2.4,12.4),GLASS)
    for h in [37,39,47,50]:
        body.box(a+Y*h,Vector3(25,1.3,25),RED if h==47 else DARK)
    body.box(a+Y*43,Vector3(21,8,21),GLASS)
    for j in [-10,-5,0,5,10]:
        for side in [-11,11]:
            body.box(a+Vector3(j,43,side),Vector3(.58,8,.35),PALE)
            body.box(a+Vector3(side,43,j),Vector3(.35,8,.58),PALE)
    body.box(a+Y*49,Vector3(19,3,19),PALE)
    body.tube(a+Y*50,a+Y*70,.52,.24,DARK)
    lamps.box(a+Y*70,Vector3(1.6,1.6,1.6),Color("ff341c"))
    for side in [-1,1]:
        lamps.box(a+Y*41+Z*side*10.6,Vector3(17,.38,.2),Color("eac173"))
    ruin.box(a+Y*6,Vector3(12,12,12),DARK)
    ruin.beam(a+Y*12,a+Vector3(24,1,16),7,8,Color("5a564d"))

func _hut(a:Vector3,tint:Color):
    _foot(a,55,14,22)
    body.box(a+Y*6.,Vector3(55,12,22),tint)
    for sign_x in [-1,1]:
        body.box(a+Y*13+Z*sign_x*5.7,Vector3(57,1,12.2),steel.darkened(.2),Basis(X,sign_x*.22))
        for i in range(-23,25,6):
            for h in [3.,8.]:
                body.box(a+Vector3(i,h,11.06*sign_x),Vector3(3.8,2.4,.3),GLASS)
    body.box(a+Vector3(1,2.7,11.4),Vector3(4.,5.4,.6),DARK)
    body.box(a+Vector3(1,6.1,13),Vector3(7,.5,4),RED)

func _yard(a:Vector3):
    for j in 4:
        for i in 4:
            var tint:Color=[RED,Color("405b64"),Color("87795c"),steel][rng.randi()%4]
            var h:=4. if i%2 else 7.8
            var p:=a+Vector3(17*i,h*.5,6*j)
            body.box(p,Vector3(15,h,5),tint)
            for u in [-7,6]:body.box(p+X*u,Vector3(.4,h+.1,5.25),tint.darkened(.35))

func _park(a:Vector3):
    for j in 6:
        var p:=a+X*j*10.
        road.box(p+Y*.15+X*5,Vector3(.23,.04,22),PALE)
        road.box(p+Y*.18,Vector3(5,.1,14),DARK)
        body.box(p+Y*3,Vector3(4.5,4.,9),steel)
        body.box(p+Y*2.7+Z*6.,Vector3(4.4,3.8,3.),Color("625e4a"))
        body.box(p+Y*3.4+Z*7.5,Vector3(4,1,.25),GLASS)
        for k in [-3.,2.,6.]:
            body.tube(p+Vector3(-2.4,1.1,k),p+Vector3(2.4,1.1,k),1.1,1.1,DARK,6)

func _shelter(at:Vector3):
    _foot(at,30,11,45)
    var canvas:=steel.lerp(Color("666a43"),.48)
    body.box(at+Y*3,Vector3(28,6,43),canvas.darkened(.22))
    for side in [-1,1]:
        body.box(at+X*side*7.1+Y*8,Vector3(15.7,.64,45),canvas,Basis(Z,-side*.33))
        for bar in range(-20,21,10):
            var p:=at+Vector3(0,0,bar)
            body.beam(p+Y*10.65,p+X*side*16,.22,.35,PALE)
            body.beam(p+X*side*13+Y*6,p+X*side*16,.26,.29,DARK)
        body.box(at+Z*side*21.58+Y*2.7,Vector3(9,5.5,.4),DARK)
        body.box(at+Z*side*21.8+Y*5.55,Vector3(10,.5,.9),canvas.lightened(.18))
        var edge:Vector3=at+Z*side*21.44
        body.quad(edge-X*14+Y*5.8,edge+X*14+Y*5.8,edge+Y*10.6,edge-X*.08+Y*10.6,canvas)
    ruin.beam(at+Z*21,at-Z*21+Y*3,5.,2.,DARK)

func build(parent:Node3D,id:int,region:int,surface:Material,bulb:Material,temporary:=false):
    var groups:=[]
    rng.seed=273+id
    steel=[Color("636d59"),Color("77888d"),Color("998266"),Color("5b7469"),Color("626d71")][region]
    road.box(-Y*1.46,Vector3(480.,3.,350.),Color("787770"))
    for i in range(-11,12):
        for j in range(-8,9):
            road.box(Vector3(i*20,0.,j*20),Vector3(19.88,.17,19.88),Color("8b8b7f").darkened(rng.randf_range(.04,.135)))
    var asphalt:=Color("4e5251")
    road.box(Y*.03,Vector3(478,.25,28),asphalt)
    road.box(Y*.03,Vector3(28,.29,349),asphalt)
    for k in range(-220,221,16):
        if abs(k)>17:road.box(Vector3(k,.19,0),Vector3(7.,.04,.5),PALE)
    for i in range(-158,159,13):
        if abs(i)>14:road.box(Vector3(0,.21,i),Vector3(.5,.04,6),LINE)
    for sign_x in [-1,1]:
        for j in [-1,1]:
            road.box(Vector3(128*sign_x,1.3,171*j),Vector3(218,2.6,.6),steel)
            road.box(Vector3(236*sign_x,1.3,94*j),Vector3(.6,2.6,154),steel)
            for k in 11:
                road.box(Vector3((21+k*21)*sign_x,2.,171*j),Vector3(.9,4,1.),DARK)
            for k in 5:
                var p:=Vector3((33+k*43)*sign_x,0,163*j)
                body.tube(p,p+Y*13,.35,.27,DARK,6)
                lamps.box(p+Y*13,Vector3(3,1,1.7),Color("ffc06e"))
    var offsets:=[0,24,16,8]
    var off:float=offsets[id]
    for i in 4:
        var x:float=[-174.,-72.,72.,174.][i]
        if temporary:
            for j in [-1,1]:
                for z in [-115,-49]:_shelter(Vector3(x+j*19,0,z))
        else:_arch(Vector3(x,0,-94+(off if (id+i)%2==1 else 0.)),79,93)
        for side in [-1,1]:
            road.box(Vector3(x+side*35,.15,-36),Vector3(.55,.08,39),LINE)
    groups.append(body.finished(parent,"Hangars",surface))
    body=Kit.new()
    if temporary:
        var a:=Vector3(62,0,52)
        _foot(a,14,34,14)
        body.box(a+Y*3.,Vector3(12,6,14),steel)
        body.tube(a+Y*6,a+Y*34,.5,.21,DARK,6)
        for corner in [X,-X,Z,-Z]:
            body.beam(a+corner*12.,a+Y*28,.13,.13,PALE)
        lamps.box(a+Y*34,Vector3(1.,1.,1.),RED)
        ruin.box(a+Y*1.6,Vector3(12,3,14),DARK)
    else:_tower(Vector3(51+off,0,52))
    for j in 3:
        _hut(Vector3(-185+j*68,0,126-off),PALE.darkened(.155*j))
    groups.append(body.finished(parent,"Tower",surface))
    body=Kit.new()
    _yard(Vector3(122,0,80+off))
    _yard(Vector3(122,0,38))
    _park(Vector3(-204,0,51))
    _park(Vector3(-123,0,51))
    for i in 3:
        var at:=Vector3(40+i*26,0,129)
        body.tube(at,at+Y*13.,10.,10.,PALE,12)
        body.tube(at+Y*12.,at+Y*13.,10.4,10.4,RED,12)
        body.tube(at+Y*13.,at+Y*17.,10.,1.,steel,12)
    for k in range(-189,201,23):
        if absi(k)<24:continue
        for sign_z in [-1,1]:
            road.box(Vector3(k,.19,sign_z*12),Vector3(22.9,.05,.33),PALE.darkened(.3))
    # A dirt verge with gaps at the gates, service gates and ramps up to the apron.
    for sign_x in [-1,1]:
        for side in [-1,1]:
            for part in 6:
                var pos:=Vector3(sign_x*(38.+32.*part),-.3,side*(188.+rng.randf_range(-4,4)))
                var tone:=Color("585344").lerp(steel,.52)
                road.ellipsoid(pos,Vector3(26,3.+rng.randf()*3.,13.),tone,Basis.IDENTITY,8)
            var key:=Vector3(sign_x*28,0,side*160)
            body.box(key+Y*2.7,Vector3(12,5.4,8),steel)
            body.box(key+Y*3.4,Vector3(12.1,1.8,8.1),GLASS)
            body.box(key+Y*5.6,Vector3(13,.45,9),PALE)
            for k in 6:
                var pt:=Vector3(sign_x*233.,1.4,side*(25.+25.*k))
                road.box(pt,Vector3(3.,2.8,18.),Color("847e68"))
                road.box(pt+Y*1.41,Vector3(3.1,.23,18.),RED.darkened(.13))
        road.box(Vector3(0,.01,sign_x*219),Vector3(26,.14,90),asphalt.lightened(.11))
        for j in 3:
            var pad:=Vector3(90.+j*48.,.16,sign_x*145.)
            for k in range(-2,3):road.box(pad+X*k*2.,Vector3(.51,.035,6.),LINE,Basis(Y,.42))
    for j in 2:
        for i in 12:
            var a:=Vector3(39+(i%6)*17.,.11,37.+j*68.+floori(i/6.)*22.)
            ruin.box(a+Y*1.2,Vector3(7,3.8,11),Color("45413b"),Basis(Vector3(.5,.2,1).normalized(),rng.randf_range(-1.,1.)))
            var b:=Vector3(-204+i*9,2,43+j*14.)
            ruin.box(b,Vector3(6,5,11),DARK,Basis(Y,rng.randf_range(-.4,.4)))
    for i in 34:
        var a:=Vector3(rng.randf_range(92.,203.),.12,rng.randf_range(37.,113.))
        ruin.box(a+Y*1.2,Vector3(14,3,6),Color("64584d"),Basis(Vector3(.6,.25,.6).normalized(),rng.randf_range(-1.,1.)))
    var bases:=bounds.duplicate()
    for b:AABB in bases:
        var center:=b.get_center()
        for i in 20:
            var tint:=DARK.lightened(rng.randf_range(0,.19))
            var pt:=Vector3(center.x+rng.randf_range(-.55,.55)*b.size.x,1.,center.z+rng.randf_range(-.54,.54)*b.size.z)
            ruin.box(pt,Vector3(9+rng.randf()*13,2+rng.randf()*4,7),tint,Basis(Vector3(1,1,.7).normalized(),rng.randf_range(-.7,.7)))
    var slab:=ShaderMaterial.new()
    slab.shader=preload("res://systems/slab.gdshader")
    slab.set_shader_parameter("gravel",preload("res://terrain/grain.png"))
    road.finished(parent,"Apron",slab)
    groups.append(body.finished(parent,"Yard",surface))
    for part in groups:part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    var lights=lamps.finished(parent,"Beacon",bulb)
    var broken=ruin.finished(parent,"Ruins",surface)
    broken.hide()
    return [groups,lights,broken,bounds,slab]
