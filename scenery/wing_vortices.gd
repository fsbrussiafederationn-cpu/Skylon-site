extends MeshInstance3D
## Short wingtip condensation, separate from the long high-altitude exhaust
## trails. History follows the actual wing paths in world space. Draw both
## ribbons together, with a fixed mesh and a bounded vertex-uniform buffer.
const TIPS := [Vector3(6.51,2.65,4.43), Vector3(7.07,2.34,5.29), Vector3(5.80,3.16,-1.73)]
const COUNT := 32 # A little over half a second at 60 Hz
var _history:=PackedVector3Array()
var _alpha:=PackedFloat32Array()
var _points:=PackedVector4Array()
var _head:=0
var _length:=0
var _remaining:=0
var _gain:=0.
var _time:=0.
var _kind:=-1
var _last_position:=Vector3.ZERO
var _velocity:=Vector3.ZERO
var _forward:=Vector3.FORWARD
var _mat:ShaderMaterial

func _ready():
    hide()
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    gi_mode=GeometryInstance3D.GI_MODE_DISABLED
    _history.resize(2*COUNT)
    _alpha.resize(COUNT)
    _points.resize(2*COUNT)
    var vertices:=PackedVector3Array()
    var indices:=PackedInt32Array()
    for side in 2:
        for i in COUNT:
            var n:=vertices.size()
            # Vertex attributes encode width sign, age index and ribbon ID.
            vertices.append(Vector3(-1.,i,side))
            vertices.append(Vector3(1.,i,side))
            if i>0:indices.append_array(PackedInt32Array([n-2,n-1,n,n,n-1,n+1]))
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_INDEX]=indices
    var strip:=ArrayMesh.new()
    strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh=strip
    custom_aabb=AABB(Vector3.ONE*-580.,Vector3.ONE*1160.)
    _mat=ShaderMaterial.new()
    _mat.shader=preload("res://scenery/wing_vortices.gdshader")
    _mat.set_shader_parameter("grain",preload("res://terrain/grain.png"))
    material_override=_mat

func reset():
    hide()
    _length=0
    _remaining=0
    _gain=0.
    _kind=-1

func _notification(what):
    if what==NOTIFICATION_RESET_PHYSICS_INTERPOLATION:reset()

func advance(player,kind:int,dt:float,humid:float,night:float):
    if not player.airborne or dt>.1:
        if _kind>=0:reset()
        return
    if dt<=0.:return
    var pos:Vector3=player.position
    var velocity:Vector3=player.velocity
    var speed:float=player.speed
    var forward:Vector3=-player.basis.z
    # A checkpoint or scripted reposition must never leave a connecting line.
    var jump:Vector3=pos-_last_position-velocity*dt
    if _kind!=kind or jump.length_squared()>16. or forward.dot(_forward)<.9:
        reset()
        _kind=kind
        _velocity=velocity
    var turn:=absf((velocity-_velocity).dot(player.basis.y))/dt
    _velocity=velocity
    _last_position=pos
    _forward=forward
    var prop:=kind==2
    var flow:=smoothstep(34.,50.,speed) if prop else smoothstep(68.,145.,speed)
    var fast:=smoothstep(42.,65.,speed) if prop else smoothstep(105.,260.,speed)
    var load:=smoothstep(4.,24. if prop else 44.,turn)
    var target:=(.52*fast+.33*load+.23*humid)*flow*(.64 if prop else 1.)
    _gain=lerpf(_gain,minf(target,.92),1.-exp(-dt*(9. if target>_gain else 5.)))
    if _gain>.008:_remaining=COUNT
    elif _remaining>0:_remaining-=1
    if _remaining==0:
        if _length>0:
            _length=0
            hide()
        return
    _time+=dt
    var tip:Vector3=TIPS[kind]
    _head=(_head+1)%COUNT
    _length=mini(_length+1,COUNT)
    _alpha[_head]=_gain
    var pose:=global_transform
    _history[_head]=pose*Vector3(-tip.x,tip.y,tip.z)
    _history[_head+COUNT]=pose*tip
    if _length<2:return
    # The mesh is a child of the player. Local coordinates keep its leading
    # edges glued to the interpolated airframe, also on 120 Hz displays.
    var inv:=pose.inverse()
    for i in _length:
        var k:=posmod(_head-i,COUNT)
        for side in 2:
            var point:=inv*_history[k+side*COUNT]
            _points[i+side*COUNT]=Vector4(point.x,point.y,point.z,_alpha[k])
    _mat.set_shader_parameter("tips",_points)
    _mat.set_shader_parameter("last",_length-1)
    _mat.set_shader_parameter("air",Vector3(_time,night,.68 if prop else 1.))
    show()
