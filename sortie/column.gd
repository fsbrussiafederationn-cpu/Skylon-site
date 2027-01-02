extends RefCounted
## One batch per class, plus a shared aerial and gun carriage. The parked
## chassis never spins. All of these draws are culled for distant outposts.
const Kit=preload("res://cockpit/shell.gd")
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const DARK:=Color("232728")
const TYRE:=Color("141718")
const OLIVE:=Color("626847")
const GLASS:=Color("263944")
const DUST:=Color("9b9775")
const RED:=Color("ae4732")
const PALE:=Color("e7d6a8")

static func batch(root:Node3D,mat:Material,kind:int,count:int)->MultiMesh:
    var k:=Kit.new()
    if kind==4:_turret(k)
    elif kind==5:_dish(k)
    elif kind==2:
        _truck(k)
    elif kind==3:
        _ruin(k)
    else:
        _tracks(k,kind)
        if kind==0:_tank(k)
        else:k.tube(Y*1.67,Y*1.92,1.66,1.55,DARK,10)
    var name_:String=["Tread","Radar","Transport","Burned","Turret","Aerial"][kind]
    var sample:MeshInstance3D=k.finished(root,name_+"Template",mat)
    var draw:=MultiMeshInstance3D.new()
    var m:=MultiMesh.new()
    m.transform_format=MultiMesh.TRANSFORM_3D
    m.use_colors=true
    m.mesh=sample.mesh
    m.instance_count=count
    m.visible_instance_count=0
    sample.free()
    draw.multimesh=m
    draw.material_override=mat
    draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    draw.name=name_
    root.add_child(draw)
    return m

static func _tracks(k,model:int):
    var armor:=OLIVE if model==0 else Color("697566")
    k.box(Y*.92,Vector3(2.94,1.08,6.45),armor)
    k.box(Vector3(0,1.01,3.33),Vector3(2.18,.42,.27),armor.darkened(.22))
    for j in 9:
        k.box(Vector3(.204*j-.81,1.01,3.48),Vector3(.11,.35,.08),DARK)
    for j in 3:
        for i in [-1,1]:
            k.box(Vector3(1.13*i,1.04,-3.62+j*.17),Vector3(.73,.18,.22),DUST,Basis(X,-.47))
    k.box(Y*1.5,Vector3(3.92,.34,6.78),armor.darkened(.05))
    k.box(Vector3(0,1.19,-3.29),Vector3(3.15,.52,1.16),armor,Basis(X,-.47))
    for j in 5:k.box(Vector3(0,1.72,1.76+j*.27),Vector3(2.1,.12,.13),DARK)
    for side in [-1,1]:
        var a:Vector3=X*1.55*side
        k.box(a+Y*.63,Vector3(.88,1.19,6.23),TYRE)
        for z in [-3.15,3.15]:
            for n in 6:k.box(a+Y*(.09+.21*n)+Z*z,Vector3(.908,.124,.133),DARK)
        k.box(a+Vector3(.02*side,1.62,3.19),Vector3(.78,.32,.49),armor.darkened(.12))
        k.box(a+Vector3(0.,1.62,3.49),Vector3(.35,.17,.1),RED)
        for i in 7:
            var w:=a+Vector3(0,.57,-2.61+i*.87)
            k.tube(w,w+X*.5*side,.426,.426,DARK,8)
            k.tube(w+X*.5*side,w+X*.55*side,.266,.24,armor,7)
        for i in 6:k.box(a+Vector3(.44*side,1.22,-2.64+i*1.05),Vector3(.16,.76,.98),DUST if (i+side)%3==0 else armor)
        k.box(a+Vector3(0,1.5,-3.43),Vector3(.38,.17,.1),PALE)
        k.box(a+Vector3(0,1.3,3.4),Vector3(.2,.14,.08),RED)

static func _tank(k):
    k.tube(Y*1.63,Y*1.96,1.56,1.56,DARK,9)
    k.tube(Y*1.79,Y*2.7,1.96,1.34,OLIVE,8)
    k.box(Vector3(0,2.38,-1.27),Vector3(1.05,.51,1.35),OLIVE.darkened(.2))
    k.tube(Vector3(0,2.38,-1.64),Vector3(0,2.79,-7.12),.18,.133,OLIVE.darkened(.24),8)
    k.tube(Vector3(0,2.72,-6.41),Vector3(0,2.79,-7.19),.19,.17,DARK,8)
    k.tube(Vector3(.64,2.65,.43),Vector3(.64,2.95,.43),.48,.46,DARK,8)
    k.box(Vector3(-.72,2.77,-.33),Vector3(.56,.4,.32),GLASS)
    k.tube(Vector3(1,2.34,1),Vector3(1.08,4.14,1.46),.044,.012,DARK,4)
    for s in [-1,1]:
        k.box(Vector3(s*1.38,2.23,.7),Vector3(.57,.53,1.96),OLIVE.darkened(.15))
        k.box(Vector3(s*1.673,2.23,.48),Vector3(.04,.48,.23),PALE)

static func _turret(k):
    k.tube(Y*1.86,Y*2.84,1.55,1.19,OLIVE,10)
    k.box(Vector3(0,2.95,.52),Vector3(1.8,1.13,1.38),OLIVE.darkened(.2))
    k.tube(Y*3.14,Y*4.97,.16,.13,DARK,7)
    k.box(Vector3(0.,2.85,-.71),Vector3(.77,.57,.53),OLIVE)
    k.box(Vector3(0.,2.9,-1.02),Vector3(.58,.22,.11),GLASS)
    for i in 5:k.box(Vector3(.29*i-.58,2.9,1.224),Vector3(.11,.64,.04),DARK)
    for side in [-1,1]:
        var p:=Vector3(side*1.46,2.6,-.45)
        k.box(p,Vector3(.62,.85,2.64),OLIVE,Basis(X,.72))
        for dx in [-.14,.14]:
            k.tube(p+X*dx,p+Vector3(dx,2.09,-2.35),.12,.08,DARK,6)

static func _dish(k):
    var b:=Basis(X,.32)
    k.tube(Y*4.83,Y*5.18,.36,.33,OLIVE,8)
    k.box(Y*5.19,Vector3(3.61,1.65,.224),Color("455854"),b)
    k.box(Y*5.19-b.z*.122,Vector3(3.45,1.51,.05),Color("263535"),b)
    for i in 7:
        k.box(Y*5.19+b.z*.141+X*(i*.55-1.65),Vector3(.048,1.63,.092),DUST,b)
        k.box(Y*5.19-b.z*.169+X*(i*.55-1.65),Vector3(.035,1.49,.032),DARK,b)
    for s in [-1,1]:
        k.box(Y*5.19+b.y*.744*s-b.z*.176,Vector3(3.57,.063,.071),OLIVE,b)
        k.beam(Y*4.62,Y*5.19+b.z*.2+X*1.33*s,.13,.09,DARK)

static func _truck(k):
    k.box(Vector3(0,.85,0),Vector3(2.6,.47,7.56),DARK)
    k.box(Vector3(0,1.42,-2.61),Vector3(2.68,1.28,2.55),OLIVE)
    k.box(Vector3(0,2.23,-2.41),Vector3(2.54,.8,1.81),GLASS)
    k.box(Vector3(0,2.69,-2.41),Vector3(2.76,.18,2.),OLIVE)
    k.box(Vector3(0,1.4,-3.91),Vector3(1.65,.64,.08),TYRE)
    k.box(Vector3(0,1.79,1.42),Vector3(2.74,1.43,5.25),OLIVE.darkened(.2))
    for side in [-1,1]:
        k.box(Vector3(side*1.06,1.33,-3.94),Vector3(.34,.27,.15),PALE)
        k.box(Vector3(side*.74,2.55,1.42),Vector3(1.56,.66,5.18),DUST,Basis(Z,-side*.25))
        for i in [-2.57,1.38,2.84]:
            var a:=Vector3(side*.91,.66,i)
            k.tube(a,a+X*side*.66,.63,.63,TYRE,9)
            k.tube(a+X*side*.65,a+X*side*.7,.35,.32,DUST.darkened(.43),7)

static func _ruin(k):
    k.box(Y*.48,Vector3(3.68,.92,6.35),DARK)
    k.box(Y*1.09,Vector3(2.1,1.4,2.45),Color("393231"),Basis(Z,.28))
    for s in [-1,1]:
        k.box(Vector3(s*1.6,.68,0),Vector3(.58,.88,6.17),TYRE)
        k.box(Vector3(s*2.3,.28,1.),Vector3(1.5,.2,2.),DARK,Basis(Y,.51*s))
