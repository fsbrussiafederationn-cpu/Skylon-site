extends Node3D
## Pooled, unlit navigation lights and mission actors. No colliders,
## lights or viewport copies. All mesh geometry is in metres.
const ORANGE:=Color("ff9939")
const BLUE:=Color("7fe9ff")
const RED:=Color("ed563a")
const WHITE:=Color("e1f4ff")
var _paints:Dictionary={}
var ring:MeshInstance3D
var next:MeshInstance3D
var beacon:Node3D
var raft:Node3D
var crate:Node3D
var drops:=0.
var _current:Vector3
var _dir:Vector3
var _flash:float=0.
var leader:Node3D
var mates:Array[Node3D]=[]
var racecar:Node3D
var _has_goal:=false
var _is_raft:=false
var _spinning:=false
var _gate_only:=false

func _piece(parent:Node3D,mesh:Mesh,at:Vector3,tint:Color)->MeshInstance3D:
    if not _paints.has(tint):
        var mat:=StandardMaterial3D.new()
        mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.albedo_color=tint
        _paints[tint]=mat
    var m:=MeshInstance3D.new()
    m.mesh=mesh
    m.material_override=_paints[tint]
    m.position=at
    m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(m)
    return m

func _box(parent:Node3D,dims:Vector3,at:Vector3,tint:Color)->MeshInstance3D:
    var mesh:=BoxMesh.new()
    mesh.size=dims
    return _piece(parent,mesh,at,tint)

func _hoop(parent:Node3D,tint:Color,inner:float,outer:float)->MeshInstance3D:
    var t:=TorusMesh.new()
    t.outer_radius=outer
    t.inner_radius=inner
    t.ring_segments=6
    t.rings=48
    return _piece(parent,t,Vector3.ZERO,tint)

func build(g,id:int,has_leader:bool,racing:bool,has_route:bool):
    if has_leader:
        leader=_airliner() if id==29 else _wing(g)
        if id==27 or id==30:
            for i in 2:mates.append(_wing(g))
    if racing:racecar=_wing(g)
    if not has_route:return
    ring=_hoop(self,ORANGE,1.,1.029)
    next=_hoop(self,BLUE,1.,1.016)
    beacon=Node3D.new()
    add_child(beacon)
    _box(beacon,Vector3(19,1,19),Vector3(.0,.5,.0),ORANGE)
    _hoop(beacon,WHITE,66.,71.)
    _hoop(beacon,RED,104.,112.)
    _box(beacon,Vector3(10,700,10),Vector3(0,350,0),ORANGE)
    raft=Node3D.new()
    add_child(raft)
    _hoop(raft,ORANGE,7.,12.)
    _box(raft,Vector3(14,3,14),Vector3(0,1.3,0),RED)
    _box(raft,Vector3(1,19,1),Vector3(-6,10,0),WHITE)
    _box(raft,Vector3(9,5,1),Vector3(-2,17,0),ORANGE)
    crate=Node3D.new()
    add_child(crate)
    _box(crate,Vector3(8,6,8),Vector3.ZERO,RED)
    _box(crate,Vector3(2,7,9),Vector3.ZERO,WHITE)
    var chute:=SphereMesh.new()
    chute.radius=12.
    chute.height=10.
    chute.is_hemisphere=true
    chute.radial_segments=12
    chute.rings=4
    _piece(crate,chute,Vector3(0,21,0),ORANGE)
    for sign_x in [-1,1]:
        var rope:=_box(crate,Vector3(.46,20,.46),Vector3(sign_x*7.,12,0),WHITE)
        rope.rotation.z=-sign_x*.33
    crate.hide()
    disable()

func _wing(g)->Node3D:
    var plane:Node3D=g._bot(g.kind)
    add_child(plane)
    plane.set_flying(true)
    return plane

func _airliner()->Node3D:
    # Fictional twin-engine commuter, broad silhouette and a two-tone tail.
    var p:=Node3D.new()
    add_child(p)
    var fuselage:=SphereMesh.new()
    fuselage.radius=2.2
    fuselage.height=34.
    fuselage.rings=9
    fuselage.radial_segments=14
    _piece(p,fuselage,Vector3.ZERO,WHITE).rotation.x=PI*.5
    _box(p,Vector3(4.5,.65,21),Vector3(0,.35,-.4),Color("2d4d70"))
    _box(p,Vector3(.65,5.9,3.8),Vector3(0,2.25,13),ORANGE).rotation.x=.42
    _box(p,Vector3(13,.5,2.6),Vector3(0,1.12,12),WHITE)
    for k in [-1.,1.]:
        _box(p,Vector3(17,.61,4),Vector3(k*8.,-.44,.7),WHITE).rotation.y=-k*.28
        _box(p,Vector3(.65,.76,4),Vector3(k*16.,-.44,3.),ORANGE)
        var engine:=CylinderMesh.new()
        engine.top_radius=1.
        engine.bottom_radius=.89
        engine.height=3.8
        engine.radial_segments=12
        _piece(p,engine,Vector3(k*6.,-1.6,-1.7),Color("45698d")).rotation.x=PI*.5
    return p

func disable():
    _has_goal=false
    if not ring:return
    ring.hide()
    next.hide()
    beacon.hide()
    raft.hide()

func gate(mesh:MeshInstance3D,point:Vector3,dir:Vector3,radius:float):
    var basis3:=Basis.looking_at(dir,Vector3.UP)*Basis(Vector3.RIGHT,PI*.5)
    mesh.transform=Transform3D(basis3.scaled(Vector3.ONE*radius),point)
    mesh.reset_physics_interpolation()
    mesh.show()

func mark(action:String,center:Vector3,dir:Vector3,base:float,radius:float):
    disable()
    if not ring:return
    _has_goal=true
    _gate_only=action in ["gate","narrow","missed","storm"]
    _is_raft=action in ["find","drift"]
    _current=center
    _dir=dir
    if _gate_only:
        gate(ring,center,dir,radius)
    else:
        _current.y=base+1.6
        beacon.position=_current
        beacon.reset_physics_interpolation()
        beacon.show()
        raft.position=_current+Vector3.UP*2.
        raft.reset_physics_interpolation()
        raft.visible=_is_raft
        _spinning=action!="drop"
        ring.position=_current
        ring.basis=Basis.IDENTITY
        ring.show()

func update_fx(dt:float,target:Vector3,reveal:bool):
    if not ring:return
    if _has_goal and not _gate_only:
        _flash=fmod(_flash+dt*.66,1.)
        ring.visible=reveal
        beacon.visible=reveal
        raft.visible=reveal and _is_raft
        ring.position.x=target.x
        ring.position.z=target.z
        raft.position.x=target.x
        raft.position.z=target.z
        beacon.position.x=target.x
        beacon.position.z=target.z
        ring.scale=Vector3.ONE*(138.+260.*_flash)
        if _spinning:beacon.rotation.y+=dt
    if drops>0.:
        drops-=dt
        crate.position.y=maxf(_current.y+4.,crate.position.y-38.*dt)
        crate.rotate_y(dt*.33)
        if drops<=0.:crate.hide()

func release(pos:Vector3):
    if not crate:return
    drops=2.35
    crate.position=pos+Vector3.DOWN*24.
    crate.reset_physics_interpolation()
    crate.show()
