extends RefCounted
## Compact illustrations inside the actual aircraft mesh. Each number is one
## surface, created once while the workshop cutaway is open. No scene per bolt.
const Detail=preload("res://cockpit/shell.gd")
const Fleet=preload("res://fleet/catalog.gd")
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const STEEL:=Color(.88,.88,.88)
const DARK:=Color(.47,.47,.47)
const LIGHT:=Color.WHITE
const SHADE:=Color(.67,.67,.67)
var id:int
var wing:float
var length_m:float
var u:float
var pivot:Vector3
var rotor:bool
var prop:bool
var wide:bool
var front:Vector3
var anchors:=PackedVector3Array()

func _init(kind:int):
    id=kind
    wing=Fleet.SPAN[id]
    length_m=Fleet.LENGTH[id]
    u=clampf(length_m*.053,.43,1.22)
    rotor=Fleet.rotor(id)
    prop=Fleet.prop(id)
    wide=id in [15,16]
    pivot=Y*(Fleet.HEIGHT[id]*(.49 if rotor else .45))
    front=pivot-Z*length_m*(.29 if wide else .18 if prop else .255)
    anchors.resize(6)

func build(index:int):
    var kit:=Detail.new()
    match index:
        0:_tanks(kit)
        1:_drive(kit)
        2:_radio(kit)
        3:_seat(kit)
        4:_battery(kit)
        5:_motors(kit)
    return kit

func _tanks(k):
    var offset:=minf(wing*.105,u*1.52) if not rotor else .48*u
    var radius:=minf(u*.42,offset*.59)
    for side in [-1.,1.]:
        var center:Vector3=pivot+X*side*offset-Y*.15*u+Z*.013*length_m
        var unit:=Z*(.082*length_m if not rotor else .056*length_m)
        if not rotor and not prop:unit-=X*side*offset*.24
        k.tube(center-unit,center+unit,radius*.91,radius,STEEL,12)
        k.tube(center+unit,center+unit*1.17,radius,radius*.6,SHADE,12)
        k.tube(center-unit,center-unit*1.24,radius*.91,radius*.38,LIGHT,12)
        for t in [-.73,0.,.78]:
            var p:Vector3=center+unit*t
            k.tube(p-unit*.045,p+unit*.045,radius*1.049,radius*1.049,DARK,12)
        var port:=center+Y*radius*.91
        k.tube(port,port+Y*radius*.38,radius*.28,radius*.28,LIGHT,8)
        k.tube(port,Vector3(0.,port.y,port.z),u*.055,u*.055,DARK,6)
        anchors[0]=center

func _drive(k):
    var c:=pivot+Z*length_m*.085-Y*.08*u
    for side in [-1.,1.]:
        var joint:Vector3=c+X*side*wing*(.048 if rotor else .278)+Z*length_m*(.024 if prop else .036)
        var end:Vector3=joint+X*side*wing*(.014 if rotor else .075)+Z*length_m*.039
        k.tube(c,joint,u*.068,u*.068,STEEL)
        k.tube(c.lerp(joint,.44),c.lerp(joint,.88),u*.103,u*.103,LIGHT)
        k.tube(joint,end,u*.068,u*.068,LIGHT)
        k.tube(joint-Y*u*.12,joint+Y*u*.12,u*.14,u*.14,SHADE)
        k.beam(end-Z*u*.23,end+Z*u*.29,u*.12,u*.1,STEEL)
        k.tube(c+X*u*.15*side,c+Z*length_m*.294+X*side*u*.068,u*.064,u*.04,SHADE,6)
        anchors[1]=joint

func _radio(k):
    var p:=front-Z*u*1.67 if not prop else pivot+Z*u*2.98
    if wide:p=front-Z*u*1.21
    anchors[2]=p
    k.box(p,u*Vector3(.66,.53,.76),SHADE)
    for i in 4:
        k.box(p+Z*(i-1.5)*u*.177,u*Vector3(.71,.55,.062),STEEL)
    for n in [-1.,1.]:
        var side:Vector3=p+X*n*u*.35
        k.box(side,u*Vector3(.06,.3,.54),DARK)
        for d in [-1.,1.]:
            var top:Vector3=side+Z*u*d*.14
            k.tube(top,top+X*n*u*.063,u*.071,u*.071,LIGHT)
    k.tube(p+Y*.23*u,p+Y*.46*u,u*.15,u*.09,LIGHT)

func _seat(k):
    var p:=front+Y*(.37*u)
    anchors[3]=p
    var tilt:=Basis(X,.19)
    for j in (2 if id in [0,3,4,13] else 1):
        var seat:=p+(Z*1.05+Y*.12)*u*j
        k.box(seat-Y*.44*u,u*Vector3(.77,.21,.85),SHADE)
        k.box(seat+Z*.33*u,u*Vector3(.78,1.09,.22),STEEL,tilt)
        k.box(seat+(Y*.58+Z*.44)*u,u*Vector3(.41,.34,.26),LIGHT,tilt)
        for side in [-1.,1.]:
            var rail:Vector3=seat+X*side*.389*u
            k.beam(rail-Y*.39*u-Z*.43*u,rail+Y*.06*u+Z*.21*u,u*.086,u*.119,LIGHT)
            k.beam(rail-Y*.39*u+Z*.23*u,rail+Y*.58*u+Z*.42*u,u*.096,u*.117,DARK)
    k.box(p-(Z*.46+Y*.12)*u,u*Vector3(.76,.39,.15),DARK,Basis(X,-.24))
    k.beam(p-Z*.55*u-Y*.24*u,p-Z*.19*u+Y*.44*u,.092*u,.081*u,STEEL)

func _battery(k):
    var p:=pivot-Z*length_m*(.128 if not prop else .06)-Y*.04*u
    anchors[4]=p
    k.box(p-Y*u*.22,u*Vector3(.88,.16,1.04),DARK)
    for j in 3:
        var cell:=p+Z*(j-1)*.32*u
        k.box(cell,u*Vector3(.72,.49,.254),STEEL)
        k.box(cell+Y*u*.23,u*Vector3(.77,.087,.257),SHADE)
        for side in [-1.,1.]:
            var point:Vector3=cell+X*side*u*.26+Y*u*.24
            k.tube(point,point+Y*u*.11,.07*u,.07*u,LIGHT,6)
    for side in [-1.,1.]:
        var lead:Vector3=p+X*side*u*.26+Y*.35*u
        k.tube(lead-Z*.32*u,lead+Z*.32*u,.036*u,.036*u,DARK,6)

func _motors(k):
    var count:=4 if id==15 else 2 if rotor or id in [0,1,11,12,13,16] else 1
    var step:float=wing*(.165 if wide else .089 if rotor else .158)
    if id==16:step=wing*.249
    for n in count:
        var p:=pivot+X*(float(n)-.5*(count-1.))*step
        if prop:
            p-=Z*length_m*(.172 if id==15 else .137 if id==16 else .356)
            if id==16:p+=Y*1.38
            _radial(k,p)
        else:
            p+=Z*length_m*(.038 if rotor else .219 if id!=14 else .126)
            p+=Y*u*(.58 if rotor else -.17)
            _jet(k,p,rotor)
        anchors[5]=p

func _radial(k,p:Vector3):
    var u0:=u*(1.13 if wide else 1.28)
    k.tube(p-Z*u0*.54,p+Z*u0*.47,.226*u0,.292*u0,STEEL,12)
    for i in 9:
        var dir:=X.rotated(Z,i*TAU/9.)
        k.tube(p+dir*.24*u0,p+dir*.478*u0,u0*.14,u0*.14,SHADE,6)
        k.tube(p+dir*.414*u0,p+dir*.565*u0,u0*.158,u0*.158,LIGHT,6)
    k.tube(p-Z*u0*.51,p-Z*u0*.24,u0*.23,u0*.49,STEEL,12)
    k.tube(p+Z*u0*.225,p+Z*u0*.285,u0*.46,u0*.46,DARK,12)

func _jet(k,p:Vector3,compact:bool):
    var r:=u*(.387 if compact else .546)
    var axis:=Z*length_m*(.074 if compact else .128)
    k.tube(p-axis,p-axis*.37,r*.85,r,STEEL,16)
    k.tube(p-axis*.37,p+axis*.19,r,r*.75,SHADE,16)
    k.tube(p+axis*.19,p+axis*.54,r*.75,r*.91,STEEL,16)
    k.tube(p+axis*.54,p+axis,r*.91,r*.61,SHADE,16)
    for j in 9:
        var q:float=[-.996,-.83,-.636,-.398,-.31,.15,.43,.587,.94][j]
        var d:float=r*[.916,.99,1.,1.061,1.026,.834,.948,.941,.736][j]
        k.tube(p+axis*q,p+axis*(q+.043),d,d,LIGHT if j%2==0 else DARK,16)
    var face:=p-axis*1.01
    k.tube(face,face-axis*.113,r*.421,r*.12,LIGHT,10)
    for i in 12:
        var dir:=X.rotated(Z,i*TAU/12.)
        k.beam(face+dir*.22*r,face+dir.rotated(Z,.21)*r*.81,.095*u,.055*u,DARK)
        k.tube(p+axis*.56+dir*.91*r,p+axis*.97+dir*.637*r,.029*u,.021*u,STEEL,5)
