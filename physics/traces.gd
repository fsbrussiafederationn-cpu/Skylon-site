extends RefCounted
## Two bounded batches for an optional coloured 3D flight path and tyre marks.
## Each piece is uploaded only once. Never allocates a Node per path sample.
const CAP:=144
var _head:=0
var _last:=Vector3.ZERO
var _age:=0.
var _used:=0
var _active:=false
var _mesh:MultiMeshInstance3D
var _line:=false

func _create(host:Node3D,line:bool):
    _line=line
    _mesh=MultiMeshInstance3D.new()
    _mesh.name="Trace" if line else "SkidMarks"
    var m:=MultiMesh.new()
    var mat:=StandardMaterial3D.new()
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.vertex_color_use_as_albedo=true
    mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    if line:
        var tube:=CylinderMesh.new()
        tube.top_radius=.5
        tube.bottom_radius=.5
        tube.height=1.
        tube.radial_segments=6
        tube.rings=0
        tube.cap_top=false
        tube.cap_bottom=false
        m.mesh=tube
    else:
        var panel:=PlaneMesh.new()
        panel.size=Vector2.ONE
        m.mesh=panel
    m.transform_format=MultiMesh.TRANSFORM_3D
    m.use_colors=true
    m.instance_count=CAP
    m.visible_instance_count=0
    _mesh.multimesh=m
    _mesh.material_override=mat
    _mesh.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    _mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    host.add_child(_mesh)

func _piece(frame:Transform3D,c:Color):
    var m:=_mesh.multimesh
    m.set_instance_transform(_head,frame)
    m.set_instance_color(_head,c)
    _head=(_head+1)%CAP
    _used=mini(CAP,_used+1)
    m.visible_instance_count=_used

func reset():
    _head=0
    _used=0
    _active=false
    _age=0.
    if is_instance_valid(_mesh):_mesh.multimesh.visible_instance_count=0

func split():
    _active=false

func path(host:Node3D,p,dt:float):
    if not is_instance_valid(_mesh):_create(host,true)
    var pos:Vector3=p.position+p.basis*Vector3(0.,2.2,9.)
    if not _active:
        _last=pos
        _active=true
        return
    _age+=dt
    if _age<.135:return
    var delta:=pos-_last
    var distance:=delta.length()
    if distance<1.:return
    _age=0.
    if distance<125.:
        var axis:=delta/distance
        var across:=axis.cross(Vector3.UP if absf(axis.y)<.96 else Vector3.RIGHT).normalized()
        var b:=Basis(across*.72,axis*(distance+.08),across.cross(axis)*.72)
        var hue:=lerpf(.53,.04,smoothstep(.35,2.95,p.speed/p.takeoff_speed))
        _piece(Transform3D(b,(pos+_last)*.5),Color.from_hsv(hue,.78,1.,.62))
    _last=pos

func runway(host:Node3D,p,k:int,snow:bool):
    if not is_instance_valid(_mesh):_create(host,false)
    var mid:Vector3=p.position+p.basis.z*float([2.187,2.571,-2.1995][k])
    mid.y=p.position.y+.025
    if not _active:
        _last=mid
        _active=true
        return
    var gap:=mid-_last
    var span:=gap.length()
    if span<.72:return
    if span<=12.:
        var forward:=gap/span
        var across:=forward.cross(Vector3.UP).normalized()
        var normal:=across.cross(forward)
        var b:=Basis(across*(.38 if snow else .25),normal,-forward*(span+.03))
        var tint:=Color("778da38a") if snow else Color("100f1277")
        for sign_ in [-1.,1.]:
            var displacement:Vector3=across*sign_*float([1.4,2.53,.99][k])
            _piece(Transform3D(b,(mid+_last)*.5+displacement),tint)
    _last=mid
