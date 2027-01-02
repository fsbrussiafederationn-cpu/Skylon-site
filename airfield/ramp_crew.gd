extends Node3D
## Tiny apron vignette. One vehicle, two articulated figures and one shared
## set of props. The scene owns no currency, save data or game timers.
const Kit=preload("res://cockpit/shell.gd")
const Art=preload("res://flight/comet.gd")
const Wing=preload("res://flight/wing_display.gd")
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const INK:=Color("15232c")
const DARK:=Color("283d48")
const TIRE:=Color("141a1e")
const PALE:=Color("eae8d9")
const STEEL:=Color("92a1a1")
const AMBER:=Color("ed9b25")
const FLAME:=Color("fd652c")
const CYAN:=Color("598da1")
const SIDES:=[-1.,1.]
const BAYS:=[Vector3(-.84,1.79,1.18),Vector3(0,1.79,1.18),Vector3(.84,1.79,1.18),
    Vector3(-.84,2.4,1.18),Vector3(0,2.4,1.18),Vector3(.84,2.4,1.18)]
const SWIVEL:=Vector3(0,2.58,4.14)
const FOLDED:=Vector3(0,3.54,-2.14)
const PARK:=Vector3(-3.7,0,14.4)

var _paint=StandardMaterial3D.new()
var truck:Node3D
var cargo:MultiMesh
var _cargo_mix:=PackedByteArray([0,0,0,0,0,0,0])
var _truck_stores=preload("res://flight/store_batch.gd").new()
var _mobile_key:=-1
var mobile:=MeshInstance3D.new()
var _arm:Node3D
var _slider:Node3D
var _cord:Node3D
var _cap:Node3D
var _cart:Node3D
var _lamp:Node3D
var crew:Array[Node3D]=[]
var _legs:Array[Node3D]=[]
var _arms:Array[Node3D]=[]
var _shadows:Array[Node3D]=[]
var _side:=1.
var _distance:=27.

func _piece(k,title:String,parent:Node,at:=Vector3.ZERO)->Node3D:
    var node=k.finished(parent,title,_paint)
    node.position=at
    return node

func _parts():
    # The lower part of the cab uses the existing airfield lorry silhouette.
    var tray:=Kit.new()
    tray.box(Vector3(0,1.46,1.28),Vector3(2.84,.18,6.56),INK)
    for i in 12:
        var z:=-1.85+i*.55
        tray.box(Vector3(0,1.56,z),Vector3(2.74,.06,.5),STEEL)
    for s in SIDES:
        tray.box(Vector3(1.39*s,1.51,1.26),Vector3(.085,.28,6.47),AMBER)
        tray.box(Vector3(1.37*s,2.1,-3.93),Vector3(.15,.43,.22),DARK)
        tray.box(Vector3(s*1.35,1.9,-4.06),Vector3(.3,.06,.08),STEEL)
        for z in [-1.76,3.28]:
            tray.box(Vector3(1.32*s,1.97,z),Vector3(.144,.86,.12),DARK)
        for j in 7:
            tray.box(Vector3(1.442*s,1.56,-1.69+j*.9),Vector3(.03,.094,.36),PALE)
        tray.tube(Vector3(.99*s,1.46,-1.79),Vector3(.99*s,2.79,-1.79),.082,.082,INK,7)
    tray.box(Vector3(0,1.87,-1.82),Vector3(2.78,.51,.18),DARK)
    tray.tube(Vector3(0,1.57,4.14),Vector3(0,2.4,4.14),.56,.43,AMBER,12)
    tray.tube(SWIVEL-Y*.21,SWIVEL+Y*.1,.47,.47,DARK,12)
    tray.box(Vector3(0,1.55,4.77),Vector3(2.73,.32,.12),DARK)
    for i in 7:
        tray.box(Vector3(-1.12+.365*i,1.55,4.84),Vector3(.18,.31,.035),AMBER,Basis(Z,-.42))
    for j in 4:
        tray.box(Vector3(0,1.02+j*.133,-4.836),Vector3(.97,.057,.044),STEEL)
    _piece(tray,"Deck",truck)
    var beacon:=Kit.new()
    beacon.box(Vector3.ZERO,Vector3(.38,.21,.23),Color("ffb13f"))
    _lamp=_piece(beacon,"Beacon",truck,Vector3(.3,3.06,-3.36))
    var outer:=Kit.new()
    outer.box(-Z*.5,Vector3(.36,.43,1.),AMBER)
    outer.box(-Z*.88,Vector3(.4,.51,.11),DARK)
    outer.box(Vector3(0,.239,-.45),Vector3(.09,.055,.61),INK)
    for s in SIDES:
        outer.box(Vector3(.183*s,0,-.44),Vector3(.009,.16,.51),PALE)
    _arm=_piece(outer,"Boom",self)
    var inner:=Kit.new()
    inner.box(-Z*.5,Vector3(.21,.25,1.),STEEL)
    inner.box(-Z*.86,Vector3(.23,.27,.15),AMBER)
    _slider=_piece(inner,"Slider",self)
    var wire:=Kit.new()
    wire.box(-Z*.5,Vector3(.036,.036,1.),INK)
    _cord=_piece(wire,"Ribbon",self)
    var end:=Kit.new()
    end.tube(-X*.2,X*.2,.2,.2,AMBER,8)
    end.tube(-X*.21,X*.21,.086,.086,INK)
    _cap=_piece(end,"Tip",self)
    var trolley:=Kit.new()
    trolley.box(Y*.33,Vector3(.78,.21,2.61),AMBER)
    for side in SIDES:
        trolley.box(Vector3(.35*side,.49,0),Vector3(.07,.2,2.58),DARK)
        for z in [-.93,.93]:
            var a:=Vector3(.36*side,.146,z)
            trolley.tube(a-X*.077,a+X*.077,.147,.147,TIRE)
    _cart=_piece(trolley,"Dolly",self)

func _person(i:int):
    var figure:=Node3D.new()
    add_child(figure)
    crew.append(figure)
    var uniform:=FLAME if i==0 else Color("bacc36")
    var vest:=Kit.new()
    vest.ellipsoid(Y*1.12,Vector3(.252,.38,.175),uniform,Basis.IDENTITY,8)
    vest.box(Y*1.08,Vector3(.48,.09,.35),PALE)
    vest.box(Y*.901,Vector3(.433,.14,.289),INK)
    for s in SIDES:
        vest.box(Vector3(.13*s,1.28,.136),Vector3(.061,.32,.032),PALE)
        vest.box(Vector3(.13*s,1.28,-.136),Vector3(.061,.32,.032),PALE)
    vest.ellipsoid(Y*1.616,Vector3(.15,.186,.155),DARK)
    vest.box(Vector3(0,1.62,-.13),Vector3(.232,.105,.069),CYAN)
    vest.ellipsoid(Y*1.75,Vector3(.18,.122,.18),PALE)
    vest.tube(Y*1.69,Y*1.737,.199,.193,PALE,10)
    _piece(vest,"Crew",figure)
    for sign_x in SIDES:
        var leg:=Kit.new()
        leg.tube(Vector3(0,-.76,0),Vector3.ZERO,.088,.119,DARK,7)
        leg.box(Vector3(0,-.78,-.047),Vector3(.18,.145,.29),TIRE)
        leg.tube(-Y*.66,-Y*.58,.105,.105,PALE,7)
        _legs.append(_piece(leg,"Stride",figure,Vector3(.117*sign_x,.861,0)))
        var sleeve:=Kit.new()
        sleeve.tube(Vector3.ZERO,-Y*.293,.09,.078,uniform,7)
        sleeve.tube(-Y*.293,Vector3(0,-.557,-.131),.079,.062,DARK,7)
        sleeve.ellipsoid(Vector3(0,-.588,-.144),Vector3(.08,.095,.07),INK,Basis.IDENTITY,6)
        _arms.append(_piece(sleeve,"Gesture",figure,Vector3(.277*sign_x,1.38,0)))
    var shadow:=Kit.new()
    shadow.tube(Y*.01,Y*.022,.39,.39,Color("3c4849"),10)
    _shadows.append(_piece(shadow,"Shade",self))

func build(services):
    name="Turnaround"
    _paint.vertex_color_use_as_albedo=true
    _paint.vertex_color_is_srgb=true
    _paint.roughness=.77
    truck=services._vehicle("ApronLorry",Color("465a49"),4)
    truck.reparent(self,false)
    truck.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    truck.rotation.y=PI*.5
    _parts()
    for i in 2:_person(i)
    _truck_stores.init_pool(Wing.COUNT)
    truck.add_child(_truck_stores)
    cargo=_truck_stores.multimesh
    mobile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mobile)
    visible=false

func prepare(wing):
    _truck_stores.pair(wing.primary,wing.alternate)
    # The next empty rail is at the back of the truck, even after a
    # one-sided loss. The two batches keep their own populated prefixes.
    for i in wing.capacity:
        var key:int=wing.key_at(wing.capacity-1-i)
        var secondary:bool=wing.alternate!=0 and key==wing.alternate
        var batch:MultiMesh=_truck_stores.extra.multimesh if secondary else cargo
        var n:int=_cargo_mix[i] if secondary else i-_cargo_mix[i]
        batch.set_instance_transform(n,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*Wing.SCALE),BAYS[i]))
        _cargo_mix[i+1]=_cargo_mix[i]+int(secondary)

func _lift(key:int):
    if key==_mobile_key:return
    _mobile_key=key
    mobile.mesh=Art.shape(key)
    mobile.material_override=Art.enamel(key)

func _link(node:Node3D,a:Vector3,b:Vector3):
    var d:=b-a
    if d.length_squared()<.0001:
        node.hide()
        return
    node.show()
    var axis:=Basis.looking_at(d,Vector3.UP if absf(d.normalized().y)<.998 else X)
    axis.z*=d.length()
    node.transform=Transform3D(axis,a)

func _worker(i:int,at:Vector3,face:Vector3,stride:float,gesture:float):
    var actor:=crew[i]
    var flat:=Vector3(face.x-at.x,0.,face.z-at.z)
    if flat.length_squared()>.001:actor.basis=Basis.looking_at(flat,Y)
    actor.position=at+Y*absf(stride)*.043
    _shadows[i].position=at
    for j in 2:
        var stroke:float=stride*SIDES[j]
        _legs[2*i+j].rotation.x=stroke*.52
        _arms[2*i+j].rotation.x=-stroke*.47+gesture*(1.17+.19*j)
        _arms[2*i+j].rotation.z=SIDES[j]*(.12+gesture*.21)
